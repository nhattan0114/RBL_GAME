-- Đặt công trình theo lưới và đặt lính với bóng mờ (xanh = được, đỏ = không), chọn và điều quân.
-- Chọn quân: bấm một lính, hoặc giữ chuột trái kéo khung. Chuột phải: điều quân; giữ và kéo để chọn hướng nhìn.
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
local BOX_THRESHOLD = 8 -- kéo quá số điểm ảnh này mới tính là kéo khung
local FACING_THRESHOLD = 3 -- kéo chuột phải quá số studs này mới tính là chọn hướng

local mode, modeName = "None", nil
local rotation = 0
local ghost, ghostHighlight = nil, nil
local pointer = nil -- vị trí chạm gần nhất trên thiết bị cảm ứng
local holding = false
local lastPlacedKey = nil
local selected = nil -- công trình đang chọn
local squad = {} -- các lính đang chọn
local turn = 0 -- số nấc 45 độ người chơi xoay lính sắp đặt
local dragStart = nil -- điểm màn hình bắt đầu kéo khung chọn
local boxing = false
local orderStart = nil -- điểm mặt đất lúc nhấn chuột phải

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

-- Khung kéo chọn quân.
local boxGui = Instance.new("ScreenGui")
boxGui.Name = "SelectionBox"
boxGui.ResetOnSpawn = false
boxGui.IgnoreGuiInset = true
boxGui.Enabled = false
boxGui.Parent = player:WaitForChild("PlayerGui")
local boxFrame = Instance.new("Frame")
boxFrame.BackgroundColor3 = Color3.fromRGB(90, 170, 255)
boxFrame.BackgroundTransparency = 0.8
boxFrame.BorderSizePixel = 0
boxFrame.Parent = boxGui
local boxStroke = Instance.new("UIStroke")
boxStroke.Color = Color3.fromRGB(170, 215, 255)
boxStroke.Thickness = 2
boxStroke.Parent = boxFrame

-- Mũi tên trên mặt đất chỉ hướng lính sẽ nhìn: một thân và hai cánh.
local arrowParts = {}
for index = 1, 3 do
	local part = Instance.new("Part")
	part.Name = "FacingArrow"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Transparency = 0.25
	part.Size = Vector3.new(0.5, 0.15, index == 1 and 5 or 2.2)
	arrowParts[index] = part
end

local function showArrow(position, facing, color)
	local base = CFrame.lookAt(Vector3.new(position.X, position.Y + 0.35, position.Z), Vector3.new(position.X + facing.X, position.Y + 0.35, position.Z + facing.Z))
	arrowParts[1].CFrame = base * CFrame.new(0, 0, -4.5)
	for side = -1, 1, 2 do
		arrowParts[side == 1 and 2 or 3].CFrame = base * CFrame.new(side * 0.7, 0, -6.4) * CFrame.Angles(0, side * 0.7, 0)
	end
	for _, part in ipairs(arrowParts) do
		part.Color = color
		part.Parent = workspace
	end
end

local function hideArrow()
	for _, part in ipairs(arrowParts) do
		part.Parent = nil
	end
end

-- Vòng sáng dưới chân từng lính đang chọn (dùng lại để khỏi tạo mới liên tục).
local squadRings = {}
local function updateSquadRings()
	for index, model in ipairs(squad) do
		local ring = squadRings[index]
		if not ring then
			ring = Instance.new("Part")
			ring.Name = "SquadRing"
			ring.Shape = Enum.PartType.Cylinder
			ring.Size = Vector3.new(0.15, 4, 4)
			ring.Anchored = true
			ring.CanCollide = false
			ring.CanQuery = false
			ring.CanTouch = false
			ring.CastShadow = false
			ring.Material = Enum.Material.Neon
			ring.Color = Color3.fromRGB(120, 235, 130)
			ring.Transparency = 0.45
			squadRings[index] = ring
		end
		local position = model.PrimaryPart.Position
		ring.CFrame = CFrame.new(position.X, position.Y + 0.2, position.Z) * CFrame.Angles(0, 0, math.rad(90))
		ring.Parent = workspace
	end
	for index = #squad + 1, #squadRings do
		squadRings[index].Parent = nil
	end
end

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

-- Điểm lính sẽ đứng khi bấm vào con trỏ. canClimb: trỏ vào tường thì lấy tâm mặt đoạn tường đó.
local function standPoint(canClimb)
	local model = canClimb and buildingUnderPointer()
	local config = model and BuildingConfig.Types[model:GetAttribute("Type")]
	if config and config.walkHeight then
		local center = model:GetPivot().Position
		return Vector3.new(center.X, config.walkHeight, center.Z)
	end
	return groundPoint()
end

-- Lính của mình gần con trỏ nhất, tính ở độ cao ngang ngực (lính không chặn tia chuột).
local function unitUnderPointer()
	local ray = screenRay()
	if ray.Direction.Y >= -0.01 then
		return nil
	end
	local best, bestDistance = nil, UNIT_PICK_RADIUS
	for _, model in ipairs(alliesFolder:GetChildren()) do
		if model:GetAttribute("OwnerId") == player.UserId and model.PrimaryPart then
			local position = model.PrimaryPart.Position
			local point = ray.Origin + ray.Direction * ((position.Y + 2.5 - ray.Origin.Y) / ray.Direction.Y)
			local offset = position - point
			local distance = math.sqrt(offset.X * offset.X + offset.Z * offset.Z)
			if distance < bestDistance then
				best, bestDistance = model, distance
			end
		end
	end
	return best
end

-- Hướng (nằm ngang, dài 1) từ điểm này tới điểm kia; nil nếu quá gần.
local function flatDirection(from, to, minimum)
	local dx, dz = to.X - from.X, to.Z - from.Z
	local length = math.sqrt(dx * dx + dz * dz)
	if length < (minimum or 0.5) then
		return nil
	end
	return Vector3.new(dx / length, 0, dz / length)
end

local function rotated(facing, steps)
	return CFrame.Angles(0, -steps * math.pi / 4, 0) * facing
end

-- Quân của mình nằm trong khung kéo trên màn hình.
local function unitsInBox(from, to)
	local camera = workspace.CurrentCamera
	local left, right = math.min(from.X, to.X), math.max(from.X, to.X)
	local top, bottom = math.min(from.Y, to.Y), math.max(from.Y, to.Y)
	local found = {}
	for _, model in ipairs(alliesFolder:GetChildren()) do
		if model:GetAttribute("OwnerId") == player.UserId and model.PrimaryPart then
			local point, visible = camera:WorldToViewportPoint(model.PrimaryPart.Position + Vector3.new(0, 2.5, 0))
			if visible and point.X >= left and point.X <= right and point.Y >= top and point.Y <= bottom then
				table.insert(found, model)
			end
		end
	end
	return found
end

local function showRing(position, radius, color)
	rangeRing.Size = Vector3.new(0.2, radius * 2, radius * 2)
	rangeRing.CFrame = CFrame.new(position.X, position.Y + 0.25, position.Z) * CFrame.Angles(0, 0, math.rad(90))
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
local function canStand(point, canClimb)
	local cx, cz = GridUtil.ToCell(point.X, point.Z)
	local building = BuildingConfig.Types[occupied[GridUtil.Key(cx, cz)]]
	local half = GameConfig.BUILD_HALF_CELLS
	return math.abs(cx) <= half and math.abs(cz) <= half
		and not GridUtil.IsKeepCell(cx, cz) and (not building or canClimb and building.walkHeight ~= nil)
end

local function canRecruit(point)
	local config = UnitConfig.Types[modeName]
	local level = keep:GetAttribute("Level") or 1
	return canStand(point, config.climbsWalls) and currentGold() >= config.cost
		and (not config.elite or level >= GameConfig.ELITE_CASTLE_LEVEL)
		and (config.hero and not player:GetAttribute("Has" .. modeName)
			or not config.hero and (player:GetAttribute("ArmyCount") or 0) < (GameState:GetAttribute("ArmyCap") or 0))
end

-- Chọn một công trình, hoặc một nhóm lính; hai loại không chọn cùng lúc.
local function select(model, units)
	selected = model
	squad = units or {}
	selectionHighlight.Adornee = model
	selectionHighlight.Parent = model and workspace or nil
	ClientBus.SelectionChanged:Fire(model, squad)
end

local function selectModel(model)
	if selected ~= model or #squad > 0 then
		select(model)
	end
end

-- Bỏ lính đã ngã hoặc đã giải ngũ khỏi nhóm đang chọn.
local function pruneSquad()
	for _, model in ipairs(squad) do
		if not model.Parent then
			local alive = {}
			for _, other in ipairs(squad) do
				if other.Parent then
					table.insert(alive, other)
				end
			end
			select(nil, alive)
			if #alive == 0 and mode == "Order" and (modeName == "Unit" or modeName == "Face") then
				ClientBus.OrderRequested:Fire(modeName) -- hủy lệnh đang chờ
			end
			return
		end
	end
end

-- Trong nhóm đang chọn có cung thủ leo tường được không.
local function squadClimbs()
	for _, model in ipairs(squad) do
		if UnitConfig.Types[model:GetAttribute("UnitType")].climbsWalls then
			return true
		end
	end
	return false
end

local function squadCenter()
	if #squad == 0 then
		return nil
	end
	local sum = Vector3.new(0, 0, 0)
	for _, model in ipairs(squad) do
		sum = sum + model:GetPivot().Position
	end
	return sum * (1 / #squad)
end

-- Xoay cả nhóm đang chọn thêm 45 độ.
local function turnSquad()
	local look = squad[1]:GetPivot().LookVector
	Remotes.FaceUnits:FireServer(squad, rotated(Vector3.new(look.X, 0, look.Z), 1))
end

local function shiftHeld()
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
end

-- Giữ Shift thì thêm vào nhóm cũ.
local function selectUnits(units)
	if shiftHeld() then
		local merged = table.clone(squad)
		for _, model in ipairs(units) do
			if not table.find(merged, model) then
				table.insert(merged, model)
			end
		end
		units = merged
	end
	select(nil, units)
end

-- Thả chuột trái: kéo đủ xa thì chọn theo khung, không thì chọn thứ nằm dưới con trỏ.
local function finishSelection()
	local from = dragStart
	dragStart = nil
	boxGui.Enabled = false
	if boxing then
		boxing = false
		selectUnits(unitsInBox(from, UserInputService:GetMouseLocation()))
		return
	end
	local unit = unitUnderPointer()
	if unit then
		selectUnits({ unit })
	else
		selectModel(buildingUnderPointer())
	end
end

local function updateBox()
	if not dragStart then
		return
	end
	local now = UserInputService:GetMouseLocation()
	if not boxing and math.abs(now.X - dragStart.X) + math.abs(now.Y - dragStart.Y) > BOX_THRESHOLD then
		boxing = true
		boxGui.Enabled = true
	end
	if boxing then
		boxFrame.Position = UDim2.fromOffset(math.min(now.X, dragStart.X), math.min(now.Y, dragStart.Y))
		boxFrame.Size = UDim2.fromOffset(math.abs(now.X - dragStart.X), math.abs(now.Y - dragStart.Y))
	end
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
	turn = 0
	dragStart, orderStart = nil, nil
	boxing = false
	boxGui.Enabled = false
	rangeRing.Parent = nil
	hideArrow()
	if ghost then
		ghost:Destroy()
		ghost, ghostHighlight = nil, nil
	end
	if newMode == "Build" then
		selectModel(nil)
		createGhost(Assets:WaitForChild("Buildings"):WaitForChild(name))
		for _, side in ipairs({ "ArmN", "ArmS" }) do -- bóng tường chỉ vẽ một hàng thẳng
			local arm = ghost:FindFirstChild(side)
			if arm then
				arm:Destroy()
			end
		end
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
	local point = standPoint(UnitConfig.Types[modeName].climbsWalls)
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
	Remotes.BuyUnit:FireServer(modeName, point, rotated(GridUtil.CampFacing(point), turn))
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
		Remotes.RallyArmy:FireServer(point, nil, ClientBus.Formation)
		return
	end
	if GameConfig.Skills[modeName] then
		Remotes.UseSkill:FireServer(modeName, point)
		return
	end
	if modeName == "Face" then
		local center = squadCenter()
		local facing = center and flatDirection(center, point)
		if facing then
			Remotes.FaceUnits:FireServer(squad, facing)
		end
		return
	end
	local units = squad
	if modeName == "Commander" then
		units = { ownCommander() }
	end
	if #units > 0 then
		Remotes.MoveUnits:FireServer(units, point, nil, ClientBus.Formation)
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
		local point = standPoint(modeName == "Unit" and squadClimbs())
		if point then
			giveOrder(point)
			setMode("None")
		end
	else
		dragStart = pointer or UserInputService:GetMouseLocation()
		boxing = false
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
ClientBus.FormationRequested:Connect(function(formation)
	if #squad > 1 then
		Remotes.FormUnits:FireServer(squad, formation)
	end
end)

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
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 and mode == "None" and #squad > 0 then
		pointer = nil
		orderStart = standPoint(squadClimbs())
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.X then
		setMode("None")
		selectModel(nil)
	elseif input.KeyCode == Enum.KeyCode.R then
		if mode == "Recruit" then
			turn = (turn + 1) % 8
		elseif #squad > 0 then
			turnSquad()
		else
			rotation = (rotation + 1) % 4
		end
	elseif input.KeyCode == Enum.KeyCode.C then
		ClientBus.OrderRequested:Fire("Commander")
	elseif input.KeyCode == Enum.KeyCode.T then
		ClientBus.OrderRequested:Fire("Rally")
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		holding = false
		if dragStart then
			finishSelection()
		end
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 and orderStart then
		local start = orderStart
		orderStart = nil
		hideArrow()
		local point = groundPoint()
		if #squad > 0 then
			Remotes.MoveUnits:FireServer(squad, start, point and flatDirection(start, point, FACING_THRESHOLD), ClientBus.Formation)
		end
	end
end)

UserInputService.TouchTapInWorld:Connect(function(position, processed)
	if processed or not isPlaying() then
		return
	end
	pointer = position
	primaryAction()
	if dragStart then
		finishSelection()
	end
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
	local config = UnitConfig.Types[modeName]
	local point = standPoint(config.climbsWalls)
	if not point then
		ghost.Parent = nil
		rangeRing.Parent = nil
		return
	end
	local color = canRecruit(point) and GOOD or BAD
	local position = point
	if position.Magnitude > 1 then
		local facing = rotated(GridUtil.CampFacing(position), turn)
		ghost:PivotTo(CFrame.lookAt(position, position + facing))
		showArrow(position, facing, GOLD)
	end
	ghost.Parent = workspace
	ghostHighlight.FillColor = color
	ghostHighlight.OutlineColor = color
	if config.aura then
		showRing(position, config.aura.radius * GameConfig.RANGE_UNIT, color)
	elseif config.ranged then
		showRing(position, config.range * GameConfig.RANGE_UNIT, color)
	end
	if holding then
		tryRecruit()
	end
end

-- Bán kính cần vẽ quanh mục đang chọn: tầm bắn, hoặc phạm vi Ban Phước của chỉ huy.
local function selectedRange()
	if selected then
		local levels = BuildingConfig.Types[selected:GetAttribute("Type")].levels
		return (levels[selected:GetAttribute("Level")] or levels[1]).range
	end
	if #squad ~= 1 then
		return nil
	end
	local unitType = squad[1]:GetAttribute("UnitType")
	if unitType == "Commander" then
		return GameConfig.Skills.Blessing.radius
	end
	local config = UnitConfig.Types[unitType]
	return config.ranged and config.range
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
	end
	pruneSquad()
	updateSquadRings()
	updateBox()
	if orderStart then
		local point = groundPoint()
		local facing = point and flatDirection(orderStart, point, FACING_THRESHOLD)
		showArrow(orderStart, facing or GridUtil.CampFacing(orderStart), facing and GOOD or GOLD)
	end

	if mode == "Build" then
		updateBuildGhost()
	elseif mode == "Recruit" then
		updateUnitGhost()
	elseif mode == "Order" then
		local skill = GameConfig.Skills[modeName]
		local point = standPoint(modeName == "Unit" and squadClimbs())
		if point then
			if skill then
				showRing(point, skill.width / 2 * GameConfig.RANGE_UNIT, GOLD)
			elseif modeName == "Face" then
				local center = squadCenter()
				local facing = center and flatDirection(center, point)
				if facing then
					showArrow(center, facing, GOOD)
				end
			else
				showRing(point, modeName == "Rally" and 8 or 3, canStand(point, true) and GOOD or BAD)
			end
		end
	else
		local range = selectedRange()
		if range then
			local model = selected or squad[1]
			showRing(model:GetPivot().Position, range * GameConfig.RANGE_UNIT, GOLD)
		else
			rangeRing.Parent = nil
		end
	end
end)
