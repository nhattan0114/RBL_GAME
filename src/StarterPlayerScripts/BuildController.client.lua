-- Đặt công trình theo lưới và đặt lính với bóng mờ (xanh = được, đỏ = không), chọn và điều quân.
-- Đây chỉ là bản xem trước: server luôn kiểm tra lại mọi yêu cầu.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local BuildingConfig = require(ReplicatedStorage.Configs.BuildingConfig)
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local ClientBus = require(ReplicatedStorage.Shared.ClientBus)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local UnitConfig = require(ReplicatedStorage.Configs.UnitConfig)

local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GameState = ReplicatedStorage:WaitForChild("GameState")
local Assets = ReplicatedStorage:WaitForChild("Assets")
local buildingsFolder = workspace:WaitForChild("Buildings")
local alliesFolder = workspace:WaitForChild("Allies")
local keep = workspace:WaitForChild("Keep")
local ground = workspace:WaitForChild("Map"):WaitForChild("Ground")

local GOOD = Color3.fromRGB(90, 220, 110)
local BAD = Color3.fromRGB(235, 70, 60)
local GOLD = Color3.fromRGB(255, 215, 90)
local RAY_LENGTH = 2000
local UNIT_PICK_RADIUS = 2.4

local mode, modeName = "None", nil
local rotation = 0
local ghost, ghostHighlight = nil, nil
local pointer = nil -- vị trí chạm gần nhất trên thiết bị cảm ứng
local holding = false
local lastPlacedKey = nil
local selected = nil

local rangeRing = Instance.new("Part")
rangeRing.Name = "RangeRing"
rangeRing.Shape = Enum.PartType.Cylinder
rangeRing.Anchored = true
rangeRing.CanCollide = false
rangeRing.CanQuery = false
rangeRing.CanTouch = false
rangeRing.CastShadow = false
rangeRing.Material = Enum.Material.Neon
rangeRing.Transparency = 0.82

local selectionHighlight = Instance.new("Highlight")
selectionHighlight.FillTransparency = 0.8
selectionHighlight.FillColor = Color3.fromRGB(255, 255, 255)
selectionHighlight.OutlineColor = Color3.fromRGB(255, 215, 90)

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { ground }

local buildingParams = RaycastParams.new()
buildingParams.FilterType = Enum.RaycastFilterType.Include
buildingParams.FilterDescendantsInstances = { buildingsFolder }

---------------------------------------------------------------- Ô đã bị chiếm

local occupied = {} -- [khóa ô] = tên loại công trình
local occupiedDirty = true

local function rebuildOccupied()
	table.clear(occupied)
	for _, model in ipairs(buildingsFolder:GetChildren()) do
		local config = BuildingConfig.Types[model:GetAttribute("Type")]
		if config then
			local position = model:GetPivot().Position
			local cx, cz = GridUtil.OriginFromPoint(position.X, position.Z, config.size)
			for _, cell in ipairs(GridUtil.CellsOf(cx, cz, config.size)) do
				occupied[GridUtil.Key(cell.x, cell.z)] = model:GetAttribute("Type")
			end
		end
	end
end

local function markDirty()
	occupiedDirty = true
end
buildingsFolder.ChildAdded:Connect(markDirty)
buildingsFolder.ChildRemoved:Connect(markDirty)

---------------------------------------------------------------- Chuột / chạm

local function screenRay()
	local position = pointer or UserInputService:GetMouseLocation()
	return workspace.CurrentCamera:ViewportPointToRay(position.X, position.Y)
end

local function castFromScreen(params)
	local ray = screenRay()
	return workspace:Raycast(ray.Origin, ray.Direction * RAY_LENGTH, params)
end

local function groundPoint()
	local hit = castFromScreen(groundParams)
	return hit and hit.Position
end

local function buildingUnderPointer()
	local hit = castFromScreen(buildingParams)
	local model = hit and hit.Instance
	while model and model.Parent ~= buildingsFolder do
		model = model.Parent
	end
	return model
end

-- Lính của mình gần con trỏ nhất, tính ở độ cao ngang ngực (lính không chặn tia chuột).
local function unitUnderPointer()
	local ray = screenRay()
	if ray.Direction.Y >= -0.01 then
		return nil
	end
	local point = ray.Origin + ray.Direction * ((2.5 - ray.Origin.Y) / ray.Direction.Y)
	local best, bestDistance = nil, UNIT_PICK_RADIUS
	for _, model in ipairs(alliesFolder:GetChildren()) do
		if model:GetAttribute("OwnerId") == player.UserId and model.PrimaryPart then
			local offset = model.PrimaryPart.Position - point
			local distance = math.sqrt(offset.X * offset.X + offset.Z * offset.Z)
			if distance < bestDistance then
				best, bestDistance = model, distance
			end
		end
	end
	return best
end

local function showRing(position, radius, color)
	rangeRing.Size = Vector3.new(0.2, radius * 2, radius * 2)
	rangeRing.CFrame = CFrame.new(position.X, 0.25, position.Z) * CFrame.Angles(0, 0, math.rad(90))
	rangeRing.Color = color
	rangeRing.Parent = workspace
end

---------------------------------------------------------------- Chế độ

local function currentGold()
	local stats = player:FindFirstChild("leaderstats")
	local gold = stats and stats:FindFirstChild("Gold")
	return gold and gold.Value or 0
end

local function canPlace(cx, cz, config)
	if config.replaces and occupied[GridUtil.Key(cx, cz)] == config.replaces then
		return currentGold() >= BuildingConfig.ConversionCost(BuildingConfig.Types[config.replaces])
	end
	if currentGold() < config.levels[1].cost then
		return false
	end
	for _, cell in ipairs(GridUtil.CellsOf(cx, cz, config.size)) do
		if not GridUtil.IsBuildable(cell.x, cell.z) or occupied[GridUtil.Key(cell.x, cell.z)] then
			return false
		end
	end
	return true
end

-- Có thể cho quân đứng ở điểm này không.
local function canStand(point)
	local cx, cz = GridUtil.ToCell(point.X, point.Z)
	local half = GameConfig.BUILD_HALF_CELLS
	return math.abs(cx) <= half and math.abs(cz) <= half
		and not GridUtil.IsKeepCell(cx, cz) and not occupied[GridUtil.Key(cx, cz)]
end

local function canRecruit(point)
	local config = UnitConfig.Types[modeName]
	local level = keep:GetAttribute("Level") or 1
	return canStand(point) and currentGold() >= config.cost
		and (not config.elite or level >= GameConfig.ELITE_CASTLE_LEVEL)
		and (player:GetAttribute("ArmyCount") or 0) < GameConfig.Castle[level].armyCap
end

local function selectModel(model)
	if selected == model then
		return
	end
	selected = model
	selectionHighlight.Adornee = model
	selectionHighlight.Parent = model and workspace or nil
	ClientBus.SelectionChanged:Fire(model)
end

local function createGhost(prefab)
	ghost = prefab:Clone()
	ghost.Name = "Ghost"
	for _, item in ipairs(ghost:GetDescendants()) do
		if item:IsA("BasePart") then
			item.CanCollide = false
			item.CanQuery = false
			item.CastShadow = false
			item.Transparency = math.max(item.Transparency, 0.45)
		end
	end
	ghostHighlight = Instance.new("Highlight")
	ghostHighlight.FillTransparency = 0.45
	ghostHighlight.Parent = ghost
end

local function setMode(newMode, name)
	mode, modeName = newMode, name
	lastPlacedKey = nil
	holding = false
	pointer = nil
	rangeRing.Parent = nil
	if ghost then
		ghost:Destroy()
		ghost, ghostHighlight = nil, nil
	end
	if newMode == "Build" then
		selectModel(nil)
		createGhost(Assets:WaitForChild("Buildings"):WaitForChild(name))
	elseif newMode == "Recruit" then
		selectModel(nil)
		createGhost(Assets:WaitForChild("Units"):WaitForChild("Ally_" .. name))
	end
	ClientBus.ModeChanged:Fire(newMode, name)
end

local function tryPlace()
	local point = groundPoint()
	if not point then
		return
	end
	local config = BuildingConfig.Types[modeName]
	local cx, cz = GridUtil.OriginFromPoint(point.X, point.Z, config.size)
	local key = GridUtil.Key(cx, cz)
	if key == lastPlacedKey then
		return
	end
	lastPlacedKey = key
	-- Khi kéo chuột thì bỏ qua ô không hợp lệ; khi bấm thì để server trả lý do.
	if holding and not canPlace(cx, cz, config) then
		return
	end
	Remotes.PlaceBuilding:FireServer(modeName, cx, cz, rotation)
end

-- Mua lính: mỗi ô một lính khi giữ và kéo chuột.
local function tryRecruit()
	local point = groundPoint()
	if not point then
		return
	end
	local key = GridUtil.Key(GridUtil.ToCell(point.X, point.Z))
	if key == lastPlacedKey then
		return
	end
	lastPlacedKey = key
	if holding and not canRecruit(point) then
		return
	end
	Remotes.BuyUnit:FireServer(modeName, point)
end

local function ownCommander()
	for _, model in ipairs(alliesFolder:GetChildren()) do
		if model:GetAttribute("UnitType") == "Commander" and model:GetAttribute("OwnerId") == player.UserId then
			return model
		end
	end
	return nil
end

local function giveOrder(point)
	if modeName == "Rally" then
		Remotes.RallyArmy:FireServer(point)
		return
	end
	local model = selected
	if modeName == "Commander" then
		model = ownCommander()
	end
	if model then
		Remotes.MoveUnit:FireServer(model, point)
	else
		ClientBus.Notify:Fire("Chỉ huy đang hồi sinh", true)
	end
end

local function primaryAction()
	if mode == "Build" or mode == "Recruit" then
		local act = mode == "Build" and tryPlace or tryRecruit
		lastPlacedKey = nil
		holding = false
		act()
		holding = true
	elseif mode == "Order" then
		local point = groundPoint()
		if point then
			giveOrder(point)
			setMode("None")
		end
	else
		selectModel(unitUnderPointer() or buildingUnderPointer())
	end
end

-- Bấm lại đúng mục đang chọn thì hủy.
local function toggleMode(newMode)
	return function(name)
		if mode == newMode and modeName == name then
			setMode("None")
		else
			setMode(newMode, name)
		end
	end
end
ClientBus.BuildRequested:Connect(toggleMode("Build"))
ClientBus.UnitRequested:Connect(toggleMode("Recruit"))
ClientBus.OrderRequested:Connect(toggleMode("Order"))

---------------------------------------------------------------- Phím tắt

local function isPlaying()
	local phase = GameState:GetAttribute("Phase")
	return phase == "Build" or phase == "Wave"
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not isPlaying() then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		pointer = nil
		primaryAction()
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.X then
		setMode("None")
		selectModel(nil)
	elseif input.KeyCode == Enum.KeyCode.R then
		rotation = (rotation + 1) % 4
	elseif input.KeyCode == Enum.KeyCode.C then
		ClientBus.OrderRequested:Fire("Commander")
	elseif input.KeyCode == Enum.KeyCode.T then
		ClientBus.OrderRequested:Fire("Rally")
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		holding = false
	end
end)

UserInputService.TouchTapInWorld:Connect(function(position, processed)
	if processed or not isPlaying() then
		return
	end
	pointer = position
	primaryAction()
	holding = false
end)

-- Hết trận thì thoát chế độ xây.
GameState:GetAttributeChangedSignal("Phase"):Connect(function()
	if not isPlaying() then
		setMode("None")
		selectModel(nil)
	end
end)

---------------------------------------------------------------- Cập nhật mỗi khung hình

local function updateBuildGhost()
	local point = groundPoint()
	if not point then
		ghost.Parent = nil
		rangeRing.Parent = nil
		return
	end
	local config = BuildingConfig.Types[modeName]
	local cx, cz = GridUtil.OriginFromPoint(point.X, point.Z, config.size)
	local center = GridUtil.CenterOf(cx, cz, config.size)
	local color = canPlace(cx, cz, config) and GOOD or BAD
	ghost:PivotTo(CFrame.new(center) * CFrame.Angles(0, math.rad(90 * rotation), 0))
	ghost.Parent = workspace
	ghostHighlight.FillColor = color
	ghostHighlight.OutlineColor = color
	if config.levels[1].range then
		showRing(center, config.levels[1].range * GameConfig.RANGE_UNIT, color)
	end
	if holding then
		tryPlace()
	end
end

local function updateUnitGhost()
	local point = groundPoint()
	if not point then
		ghost.Parent = nil
		rangeRing.Parent = nil
		return
	end
	local color = canRecruit(point) and GOOD or BAD
	local position = Vector3.new(point.X, 0, point.Z)
	if position.Magnitude > 1 then
		ghost:PivotTo(CFrame.lookAt(position, position * 2)) -- quay mặt ra ngoài thành
	end
	ghost.Parent = workspace
	ghostHighlight.FillColor = color
	ghostHighlight.OutlineColor = color
	local config = UnitConfig.Types[modeName]
	if config.ranged then
		showRing(position, config.range * GameConfig.RANGE_UNIT, color)
	end
	if holding then
		tryRecruit()
	end
end

-- Bán kính cần vẽ quanh mục đang chọn: tầm bắn, hoặc phạm vi Ban Phước của chỉ huy.
local function selectedRange()
	local unitType = selected:GetAttribute("UnitType")
	if unitType == "Commander" then
		return GameConfig.Skills.Blessing.radius
	elseif unitType then
		local config = UnitConfig.Types[unitType]
		return config.ranged and config.range
	end
	return BuildingConfig.Types[selected:GetAttribute("Type")].levels[1].range
end

-- Model bị thay khi nâng từ gỗ lên đá: chọn lại model mới cùng mã công trình.
local function findReplacement(old)
	local id = old:GetAttribute("BuildingId")
	if id then
		for _, model in ipairs(buildingsFolder:GetChildren()) do
			if model:GetAttribute("BuildingId") == id then
				return model
			end
		end
	end
	return nil
end

RunService.RenderStepped:Connect(function()
	if occupiedDirty then
		occupiedDirty = false
		rebuildOccupied()
	end
	if selected and not selected.Parent then
		selectModel(findReplacement(selected))
		if not selected and mode == "Order" and modeName == "Unit" then
			setMode("None")
		end
	end

	if mode == "Build" then
		updateBuildGhost()
	elseif mode == "Recruit" then
		updateUnitGhost()
	elseif mode == "Order" then
		local point = groundPoint()
		if point then
			showRing(point, modeName == "Rally" and 8 or 3, canStand(point) and GOOD or BAD)
		end
	else
		local range = selected and selectedRange()
		if range then
			showRing(selected:GetPivot().Position, range * GameConfig.RANGE_UNIT, GOLD)
		else
			rangeRing.Parent = nil
		end
	end
end)
