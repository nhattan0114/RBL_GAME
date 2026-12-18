-- Dựng bản đồ, Nhà Chính và các thư mục cần thiết trong Workspace khi server khởi động.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)

local MapBuilder = {}

local GRID = GameConfig.GRID_SIZE

local function makePart(parent, name, size, cframe, color, material, props)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(props or {}) do
		part[key] = value
	end
	part.Parent = parent
	return part
end

local function ensureFolder(parent, name)
	local folder = parent:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = parent
	end
	return folder
end

local DECOR = { CanCollide = false, CanQuery = false, CanTouch = false }

local function buildTerrain(map)
	local half = (GameConfig.MAP_HALF_CELLS + 10) * GRID
	makePart(map, "Ground", Vector3.new(half * 2, 2, half * 2), CFrame.new(0, -1, 0),
		Color3.fromRGB(104, 138, 78), Enum.Material.Grass)

	-- Khu vực được xây: nền sáng hơn một chút.
	local build = (GameConfig.BUILD_HALF_CELLS * 2 + 1) * GRID
	makePart(map, "BuildZone", Vector3.new(build, 0.1, build), CFrame.new(0, 0.02, 0),
		Color3.fromRGB(122, 152, 92), Enum.Material.Grass, DECOR)

	-- Đường đất từ mỗi cổng vào Nhà Chính.
	for _, cell in ipairs(GameConfig.SPAWN_CELLS) do
		local length = math.max(math.abs(cell.x), math.abs(cell.z)) * GRID
		local alongX = cell.x ~= 0
		local size = alongX and Vector3.new(length, 0.1, 10) or Vector3.new(10, 0.1, length)
		makePart(map, "Road", size, CFrame.new(cell.x * GRID / 2, 0.06, cell.z * GRID / 2),
			Color3.fromRGB(150, 122, 84), Enum.Material.Ground, DECOR)
	end
end

local function buildSpawns(map)
	local folder = ensureFolder(map, "EnemySpawns")
	for index, cell in ipairs(GameConfig.SPAWN_CELLS) do
		local position = Vector3.new(cell.x * GRID, 0.2, cell.z * GRID)
		local marker = makePart(folder, "Spawn" .. index, Vector3.new(12, 0.3, 12), CFrame.new(position),
			Color3.fromRGB(150, 40, 40), Enum.Material.Slate, DECOR)
		marker:SetAttribute("Gate", index)
		-- Hai cột cờ đánh dấu cổng địch.
		local alongX = cell.x ~= 0
		for _, side in ipairs({ -8, 8 }) do
			local offset = alongX and Vector3.new(0, 6, side) or Vector3.new(side, 6, 0)
			makePart(folder, "Pole", Vector3.new(1, 12, 1), CFrame.new(position + offset),
				Color3.fromRGB(70, 50, 40), Enum.Material.Wood, DECOR)
			makePart(folder, "Banner", Vector3.new(2.5, 5, 0.4), CFrame.new(position + offset + Vector3.new(0, 2, 0.6)),
				Color3.fromRGB(160, 35, 35), Enum.Material.Fabric, DECOR)
		end
	end
end

local function buildTrees(map)
	local folder = ensureFolder(map, "Trees")
	local random = Random.new(7)
	local inner = (GameConfig.MAP_HALF_CELLS + 1) * GRID
	local outer = (GameConfig.MAP_HALF_CELLS + 9) * GRID
	for _ = 1, 90 do
		local along = random:NextNumber(-outer, outer)
		local depth = random:NextNumber(inner, outer)
		local side = random:NextInteger(1, 4)
		local x, z = along, depth
		if side == 2 then
			z = -depth
		elseif side == 3 then
			x, z = depth, along
		elseif side == 4 then
			x, z = -depth, along
		end
		local height = random:NextNumber(5, 9)
		makePart(folder, "Trunk", Vector3.new(1.4, height, 1.4), CFrame.new(x, height / 2, z),
			Color3.fromRGB(92, 66, 44), Enum.Material.Wood, DECOR)
		local crown = random:NextNumber(6, 9)
		makePart(folder, "Leaves", Vector3.new(crown, crown, crown), CFrame.new(x, height + crown / 3, z),
			Color3.fromRGB(62, random:NextInteger(98, 128), 56), Enum.Material.Grass,
			{ Shape = Enum.PartType.Ball, CanCollide = false, CanQuery = false, CanTouch = false })
	end
end

local function buildKeep()
	local old = workspace:FindFirstChild("Keep")
	if old then
		old:Destroy()
	end
	local keep = Instance.new("Model")
	keep.Name = "Keep"

	local stone = Color3.fromRGB(142, 138, 132)
	local dark = Color3.fromRGB(108, 104, 100)
	local side = (GameConfig.KEEP_HALF_CELLS * 2 + 1) * GRID
	local height = 14

	local base = makePart(keep, "Base", Vector3.new(side, height, side), CFrame.new(0, height / 2, 0),
		stone, Enum.Material.Brick)
	keep.PrimaryPart = base

	local edge = side / 2
	for _, corner in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
		local x, z = corner[1] * (edge - 2), corner[2] * (edge - 2)
		makePart(keep, "Turret", Vector3.new(5, height + 8, 5), CFrame.new(x, (height + 8) / 2, z),
			dark, Enum.Material.Brick)
		makePart(keep, "Roof", Vector3.new(6, 1.5, 6), CFrame.new(x, height + 8.75, z),
			Color3.fromRGB(52, 82, 150), Enum.Material.Slate)
	end
	for offset = -4, 4, 4 do
		for _, sign in ipairs({ -1, 1 }) do
			makePart(keep, "Merlon", Vector3.new(2, 2, 1), CFrame.new(offset, height + 1, sign * (edge - 0.5)),
				dark, Enum.Material.Brick)
			makePart(keep, "Merlon", Vector3.new(1, 2, 2), CFrame.new(sign * (edge - 0.5), height + 1, offset),
				dark, Enum.Material.Brick)
		end
	end
	for _, sign in ipairs({ -1, 1 }) do
		makePart(keep, "Door", Vector3.new(5, 7, 0.4), CFrame.new(0, 3.5, sign * (edge + 0.1)),
			Color3.fromRGB(88, 58, 36), Enum.Material.Wood)
	end

	keep:SetAttribute("Health", 1)
	keep:SetAttribute("MaxHealth", 1)
	keep.Parent = workspace

	-- Tướng quân xuất hiện trên nóc Nhà Chính.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "CommanderSpawn"
	spawn.Size = Vector3.new(6, 0.4, 6)
	spawn.CFrame = CFrame.new(0, height + 0.2, 0)
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Color = Color3.fromRGB(180, 60, 50)
	spawn.Material = Enum.Material.Fabric
	spawn.Parent = keep
	return keep
end

function MapBuilder.Build()
	local map = ensureFolder(workspace, "Map")
	ensureFolder(workspace, "Buildings")
	ensureFolder(workspace, "Enemies")
	ensureFolder(workspace, "Allies")
	-- Giữ nguyên nếu bạn đã tự dựng map trong Studio.
	if not map:FindFirstChild("Ground") then
		buildTerrain(map)
		buildSpawns(map)
		buildTrees(map)
	end
	return buildKeep()
end

return MapBuilder
