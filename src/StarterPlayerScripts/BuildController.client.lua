-- Đặt công trình theo lưới với bóng mờ (xanh = đặt được, đỏ = không), chọn công trình và ngắm kỹ năng.
-- Đây chỉ là bản xem trước: server luôn kiểm tra lại mọi yêu cầu.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local BuildingConfig = require(ReplicatedStorage.Configs.BuildingConfig)
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local ClientBus = require(ReplicatedStorage.Shared.ClientBus)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)

local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GameState = ReplicatedStorage:WaitForChild("GameState")
local Assets = ReplicatedStorage:WaitForChild("Assets")
local buildingsFolder = workspace:WaitForChild("Buildings")
local ground = workspace:WaitForChild("Map"):WaitForChild("Ground")

local GOOD = Color3.fromRGB(90, 220, 110)
local BAD = Color3.fromRGB(235, 70, 60)
local RAY_LENGTH = 2000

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

local occupied = {}
local occupiedDirty = true

local function rebuildOccupied()
	table.clear(occupied)
	for _, model in ipairs(buildingsFolder:GetChildren()) do
		local config = BuildingConfig.Types[model:GetAttribute("Type")]
		if config then
			local position = model:GetPivot().Position
			local cx, cz = GridUtil.OriginFromPoint(position.X, position.Z, config.size)
			for _, cell in ipairs(GridUtil.CellsOf(cx, cz, config.size)) do
				occupied[GridUtil.Key(cell.x, cell.z)] = true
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

local function castFromScreen(params)
	local position = pointer or UserInputService:GetMouseLocation()
	local ray = workspace.CurrentCamera:ViewportPointToRay(position.X, position.Y)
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

local function selectBuilding(model)
	if selected == model then
		return
	end
	selected = model
	selectionHighlight.Adornee = model
	selectionHighlight.Parent = model and workspace or nil
	ClientBus.SelectionChanged:Fire(model)
end

local function createGhost(typeName)
	ghost = Assets:WaitForChild("Buildings"):WaitForChild(typeName):Clone()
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
	if newMode ~= "None" then
		selectBuilding(nil)
	end
	if newMode == "Build" then
		createGhost(name)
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

local function primaryAction()
	if mode == "Build" then
		lastPlacedKey = nil
		holding = false
		tryPlace()
		holding = true
	elseif mode == "Skill" then
		local point = groundPoint()
		if point then
			Remotes.UseSkill:FireServer(modeName, point)
			setMode("None")
		end
	else
		selectBuilding(buildingUnderPointer())
	end
end

ClientBus.BuildRequested:Connect(function(typeName)
	if typeName == nil or (mode == "Build" and modeName == typeName) then
		setMode("None")
	else
		setMode("Build", typeName)
	end
end)

ClientBus.SkillRequested:Connect(function(skillName)
	if skillName == "IgniteTar" then
		Remotes.UseSkill:FireServer("IgniteTar")
	elseif mode == "Skill" and modeName == skillName then
		setMode("None")
	else
		setMode("Skill", skillName)
	end
end)

---------------------------------------------------------------- Phím tắt

local NUMBER_KEYS = {
	Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four,
	Enum.KeyCode.Five, Enum.KeyCode.Six, Enum.KeyCode.Seven,
}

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
		selectBuilding(nil)
	elseif input.KeyCode == Enum.KeyCode.R then
		rotation = (rotation + 1) % 4
	elseif input.KeyCode == Enum.KeyCode.G then
		ClientBus.SkillRequested:Fire("ArrowRain")
	elseif input.KeyCode == Enum.KeyCode.F then
		ClientBus.SkillRequested:Fire("IgniteTar")
	else
		local index = table.find(NUMBER_KEYS, input.KeyCode)
		if index then
			ClientBus.BuildRequested:Fire(BuildingConfig.Order[index])
		end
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
		selectBuilding(nil)
	end
end)

---------------------------------------------------------------- Cập nhật mỗi khung hình

local function updateGhost()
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
	local radius = config.levels[1].range or config.levels[1].burnRadius
	if radius then
		showRing(center, radius, color)
	end
	if holding then
		tryPlace()
	end
end

RunService.RenderStepped:Connect(function()
	if occupiedDirty then
		occupiedDirty = false
		rebuildOccupied()
	end
	if selected and not selected.Parent then
		selectBuilding(nil)
	end

	if mode == "Build" then
		updateGhost()
	elseif mode == "Skill" then
		local point = groundPoint()
		if point then
			showRing(point, GameConfig.Skills[modeName].radius, Color3.fromRGB(255, 170, 60))
		end
	else
		local stats = selected
			and BuildingConfig.Types[selected:GetAttribute("Type")].levels[selected:GetAttribute("Level")]
		local radius = stats and (stats.range or stats.burnRadius)
		if radius then
			showRing(selected:GetPivot().Position, radius, Color3.fromRGB(255, 215, 90))
		else
			rangeRing.Parent = nil
		end
	end
end)
