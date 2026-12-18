-- Dựng bản đồ, Lâu Đài, trại địch và cây cỏ trong Workspace khi server khởi động.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local Shapes = require(script.Parent.Shapes)

local MapBuilder = {}

local GRID = GameConfig.GRID_SIZE
local M = Enum.Material
local GRASS = Color3.fromRGB(106, 146, 76)
local STONE = Color3.fromRGB(172, 167, 158)
local DARK_STONE = Color3.fromRGB(126, 122, 116)
local WOOD = Color3.fromRGB(124, 88, 56)
local DARK_WOOD = Color3.fromRGB(78, 56, 40)
local ROOF = Color3.fromRGB(58, 90, 152)
local GOLD = Color3.fromRGB(240, 196, 88)
local ALLY = Color3.fromRGB(52, 98, 186)
local ENEMY = Color3.fromRGB(150, 38, 36)
local CANVAS = Color3.fromRGB(186, 164, 132)

local CAMP_DISTANCE = 136 -- khoảng cách từ tâm bản đồ tới giữa trại địch
local CAMP_HALF_WIDTH = 34
local ROAD_WIDTH = 10

local function ensureFolder(parent, name)
	local folder = parent:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = parent
	end
	return folder
end

-- Đồ trang trí: không cản đường, không cản tia chuột.
local function decor(root)
	for _, part in ipairs(root:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
		end
	end
end

---------------------------------------------------------------- Mặt đất

local function buildGround(map)
	local half = (GameConfig.MAP_HALF_CELLS + 10) * GRID
	Shapes.Box(map, "Ground", Vector3.new(half * 2, 2, half * 2), CFrame.new(0, -1, 0), GRASS, M.Grass)

	local details = ensureFolder(map, "GroundDetails")
	local build = (GameConfig.BUILD_HALF_CELLS * 2 + 1) * GRID
	Shapes.Box(details, "BuildZone", Vector3.new(build, 0.1, build), CFrame.new(0, 0.02, 0),
		Color3.fromRGB(120, 158, 86), M.Grass)
	Shapes.Cylinder(details, "Plaza", 38, 0.1, CFrame.new(0, 0.08, 0), Color3.fromRGB(160, 148, 126), M.Cobblestone)
	for _, cell in ipairs(GameConfig.SPAWN_CELLS) do
		local length = math.max(math.abs(cell.x), math.abs(cell.z)) * GRID
		local alongX = cell.x ~= 0
		local size = alongX and Vector3.new(length, 0.1, ROAD_WIDTH) or Vector3.new(ROAD_WIDTH, 0.1, length)
		Shapes.Box(details, "Road", size, CFrame.new(cell.x * GRID / 2, 0.05, cell.z * GRID / 2),
			Color3.fromRGB(156, 128, 90), M.Ground)
		Shapes.Cylinder(details, "CampGround", 58, 0.1, CFrame.new(cell.x * GRID * 1.14, 0.04, cell.z * GRID * 1.14),
			Color3.fromRGB(132, 110, 80), M.Ground)
	end
	decor(details)

	-- Đồi cỏ bao quanh bản đồ cho đường chân trời mềm hơn.
	local terrain = workspace.Terrain
	terrain:SetMaterialColor(M.Grass, GRASS)
	local random = Random.new(11)
	for index = 0, 27 do
		local angle = index * math.pi * 2 / 28
		local radius = random:NextNumber(46, 70)
		local distance = half * 1.45 + radius * 0.5
		terrain:FillBall(Vector3.new(math.cos(angle) * distance, -radius * 0.62, math.sin(angle) * distance), radius, M.Grass)
	end
end

---------------------------------------------------------------- Cây cỏ

local function roundTree(folder, x, z, random)
	local height = random:NextNumber(5, 8)
	local green = Color3.fromRGB(random:NextInteger(66, 92), random:NextInteger(118, 146), 58)
	Shapes.Cylinder(folder, "Trunk", 1.3, height, CFrame.new(x, height / 2, z), Color3.fromRGB(104, 76, 52), M.Wood)
	local crown = random:NextNumber(6, 8.5)
	Shapes.Ball(folder, "Leaves", crown, CFrame.new(x, height + crown * 0.3, z), green, M.LeafyGrass)
	for side = 0, 2 do
		local angle = side * math.pi * 2 / 3 + x
		Shapes.Ball(folder, "Leaves", crown * 0.66,
			CFrame.new(x + math.cos(angle) * crown * 0.36, height + crown * 0.1, z + math.sin(angle) * crown * 0.36), green, M.LeafyGrass)
	end
end

local function pineTree(folder, x, z, random)
	local height = random:NextNumber(10, 15)
	local green = Color3.fromRGB(48, random:NextInteger(92, 112), 66)
	Shapes.Cylinder(folder, "Trunk", 1.1, height * 0.4, CFrame.new(x, height * 0.2, z), Color3.fromRGB(92, 66, 46), M.Wood)
	for tier = 0, 2 do
		local size = height * (0.5 - tier * 0.12)
		Shapes.Cone(folder, "Needles", size, height * 0.34, CFrame.new(x, height * (0.24 + tier * 0.22), z), green, M.LeafyGrass, 4)
	end
end

-- Có thuộc khu vực phải để trống (đường, trại địch, Lâu Đài) không.
local function isReserved(x, z, margin)
	local near, far = math.min(math.abs(x), math.abs(z)), math.max(math.abs(x), math.abs(z))
	if near < ROAD_WIDTH / 2 + margin then
		return true
	end
	return far < 19 + margin or (far > 108 and near < CAMP_HALF_WIDTH + margin)
end

local function buildPlants(map)
	local folder = ensureFolder(map, "Plants")
	local random = Random.new(7)
	local edge = (GameConfig.MAP_HALF_CELLS + 9) * GRID
	local buildEdge = (GameConfig.BUILD_HALF_CELLS + 1.5) * GRID

	local function scatter(count, inner, margin, place)
		for _ = 1, count do
			local x, z = random:NextNumber(-edge, edge), random:NextNumber(-edge, edge)
			if math.max(math.abs(x), math.abs(z)) > inner and not isReserved(x, z, margin) then
				place(x, z)
			end
		end
	end

	-- Cây to chỉ mọc ngoài khu xây dựng.
	scatter(170, buildEdge, 6, function(x, z)
		if random:NextNumber(0, 1) < 0.55 then
			roundTree(folder, x, z, random)
		else
			pineTree(folder, x, z, random)
		end
	end)
	scatter(70, buildEdge, 2, function(x, z)
		local size = random:NextNumber(2, 3.4)
		Shapes.Egg(folder, "Bush", Vector3.new(size * 1.3, size, size * 1.2), CFrame.new(x, size * 0.3, z),
			Color3.fromRGB(78, random:NextInteger(120, 140), 62), M.LeafyGrass)
	end)
	scatter(50, buildEdge, 2, function(x, z)
		local size = random:NextNumber(1.2, 3.2)
		Shapes.Egg(folder, "Rock", Vector3.new(size * 1.4, size, size), CFrame.new(x, size * 0.2, z) * CFrame.Angles(0, x, 0),
			Color3.fromRGB(148, 146, 142), M.Slate)
	end)
	-- Bụi cỏ và hoa rải khắp nơi.
	scatter(320, 0, 1, function(x, z)
		local green = Color3.fromRGB(random:NextInteger(92, 124), random:NextInteger(150, 172), 70)
		for blade = 0, 2 do
			local height = random:NextNumber(0.9, 1.7)
			local leaf = Shapes.Wedge(folder, "Grass", Vector3.new(0.12, height, 0.5),
				CFrame.new(x, height / 2, z) * CFrame.Angles(0, blade * 2.1 + x, 0) * CFrame.new(0, 0, 0.25), green, M.Grass)
			leaf.CastShadow = false
		end
	end)
	local petals = { Color3.fromRGB(246, 240, 226), Color3.fromRGB(240, 200, 84), Color3.fromRGB(206, 92, 92), Color3.fromRGB(150, 120, 210) }
	scatter(110, 0, 1, function(x, z)
		local stem = Shapes.Cylinder(folder, "Stem", 0.1, 0.8, CFrame.new(x, 0.4, z), Color3.fromRGB(88, 140, 66))
		local flower = Shapes.Egg(folder, "Flower", Vector3.new(0.55, 0.3, 0.55), CFrame.new(x, 0.85, z), petals[random:NextInteger(1, #petals)])
		stem.CastShadow = false
		flower.CastShadow = false
	end)
	decor(folder)
end

---------------------------------------------------------------- Trại địch

local function tent(camp, cframe, size, color)
	Shapes.Gable(camp, "Tent", Vector3.new(size * 1.3, size * 0.85, size * 1.1), cframe, color, M.Fabric)
	Shapes.Cylinder(camp, "TentPole", 0.35, size * 1.5, cframe * CFrame.new(0, size * 0.85, 0) * CFrame.Angles(0, 0, math.rad(90)), DARK_WOOD, M.Wood)
	Shapes.Wedge(camp, "TentDoor", Vector3.new(0.2, size * 0.6, size * 0.34),
		cframe * CFrame.new(-size * 0.65, size * 0.3, -size * 0.17), Color3.fromRGB(60, 44, 38), M.Fabric)
	Shapes.Wedge(camp, "TentDoor", Vector3.new(0.2, size * 0.6, size * 0.34),
		cframe * CFrame.new(-size * 0.65, size * 0.3, size * 0.17) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(60, 44, 38), M.Fabric)
end

local function banner(camp, cframe, height)
	Shapes.Cylinder(camp, "BannerPole", 0.5, height, cframe * CFrame.new(0, height / 2, 0), DARK_WOOD, M.Wood)
	Shapes.Cylinder(camp, "BannerBar", 0.3, 3.4, cframe * CFrame.new(0, height - 0.6, -0.3) * CFrame.Angles(0, 0, math.rad(90)), DARK_WOOD, M.Wood)
	Shapes.Box(camp, "Banner", Vector3.new(2.8, height * 0.5, 0.15), cframe * CFrame.new(0, height * 0.72, -0.35), ENEMY, M.Fabric)
	Shapes.Cylinder(camp, "BannerSign", 1.3, 0.2, cframe * CFrame.new(0, height * 0.76, -0.4) * CFrame.Angles(math.rad(90), 0, 0), Color3.fromRGB(30, 26, 28), M.Fabric)
	Shapes.Ball(camp, "Skull", 0.9, cframe * CFrame.new(0, height + 0.3, 0), Color3.fromRGB(226, 218, 200))
end

local function watchtower(camp, cframe)
	for _, x in ipairs({ -2, 2 }) do
		for _, z in ipairs({ -2, 2 }) do
			Shapes.Cylinder(camp, "TowerLeg", 0.8, 13, cframe * CFrame.new(x, 6.5, z), WOOD, M.Wood)
		end
	end
	Shapes.Box(camp, "TowerFloor", Vector3.new(6, 0.5, 6), cframe * CFrame.new(0, 10, 0), DARK_WOOD, M.WoodPlanks)
	for _, side in ipairs({ -2.8, 2.8 }) do
		Shapes.Box(camp, "TowerRail", Vector3.new(6, 1.4, 0.3), cframe * CFrame.new(0, 11, side), WOOD, M.WoodPlanks)
		Shapes.Box(camp, "TowerRail", Vector3.new(0.3, 1.4, 6), cframe * CFrame.new(side, 11, 0), WOOD, M.WoodPlanks)
	end
	Shapes.Cone(camp, "TowerRoof", 7.4, 4, cframe * CFrame.new(0, 13.4, 0), ENEMY, M.Fabric, 7)
end

local function campfire(camp, cframe)
	for index = 0, 7 do
		Shapes.Egg(camp, "FireStone", Vector3.new(1.2, 0.9, 1),
			cframe * CFrame.Angles(0, index * math.pi / 4, 0) * CFrame.new(0, 0.3, 2), DARK_STONE, M.Slate)
	end
	for index = 0, 2 do
		Shapes.Cylinder(camp, "FireLog", 0.5, 3,
			cframe * CFrame.Angles(0, index * math.pi / 3, 0) * CFrame.new(0, 0.5, 0) * CFrame.Angles(math.rad(80), 0, 0), DARK_WOOD, M.Wood)
	end
	local ember = Shapes.Egg(camp, "Ember", Vector3.new(1.6, 0.6, 1.6), cframe * CFrame.new(0, 0.5, 0), Color3.fromRGB(255, 120, 40), M.Neon)
	local fire = Instance.new("Fire")
	fire.Size = 7
	fire.Heat = 10
	fire.Parent = ember
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 160, 80)
	light.Range = 40
	light.Brightness = 2
	light.Parent = ember
end

-- Trại dựng trong hệ tọa độ cục bộ: -Z hướng về Lâu Đài.
local function buildCamps(map)
	local folder = ensureFolder(map, "EnemyCamps")
	for index, cell in ipairs(GameConfig.SPAWN_CELLS) do
		local camp = Instance.new("Model")
		camp.Name = "Camp" .. index
		local direction = Vector3.new(cell.x, 0, cell.z).Unit
		local center = direction * CAMP_DISTANCE
		local base = CFrame.lookAt(center, Vector3.new(0, 0, 0))

		campfire(camp, base * CFrame.new(0, 0, 2))
		tent(camp, base * CFrame.new(0, 0, 19), 11, ENEMY) -- lều chỉ huy
		for _, side in ipairs({ -1, 1 }) do
			local turn = CFrame.Angles(0, side > 0 and 0 or math.pi, 0)
			tent(camp, base * CFrame.new(side * 15, 0, 10) * turn, 7.5, CANVAS)
			tent(camp, base * CFrame.new(side * 16, 0, -1) * turn, 7.5, CANVAS)
			watchtower(camp, base * CFrame.new(side * 26, 0, -14))
			banner(camp, base * CFrame.new(side * 9, 0, -20), 15)
			-- Giá vũ khí và thùng hàng.
			Shapes.Box(camp, "Rack", Vector3.new(4, 0.3, 0.3), base * CFrame.new(side * 8, 2, 10), DARK_WOOD, M.Wood)
			for spear = -1, 1 do
				Shapes.Cylinder(camp, "RackSpear", 0.2, 5, base * CFrame.new(side * 8 + spear * 1.2, 2.4, 10) * CFrame.Angles(0.2, 0, 0), WOOD, M.Wood)
			end
			Shapes.Cylinder(camp, "Barrel", 1.8, 2.2, base * CFrame.new(side * 23, 1.1, 4), WOOD, M.Wood)
			Shapes.Box(camp, "Crate", Vector3.new(2.2, 2.2, 2.2), base * CFrame.new(side * 23, 1.1, 7) * CFrame.Angles(0, 0.4, 0), WOOD, M.WoodPlanks)
			-- Hàng rào cọc nhọn hai bên, chừa lối ra ở giữa.
			for stake = 0, 7 do
				local lean = CFrame.Angles(math.rad(-24), 0, 0)
				Shapes.Cylinder(camp, "Stake", 0.8, 5, base * CFrame.new(side * (10 + stake * 2.7), 2, -24) * lean, WOOD, M.Wood)
			end
		end
		decor(camp)
		camp.Parent = folder
	end
end

-- Đốt lửa ở các trại sẽ tấn công đêm nay, tắt lửa ở trại còn lại.
function MapBuilder.SetActiveCamps(gates)
	local folder = workspace.Map:FindFirstChild("EnemyCamps")
	for _, camp in ipairs(folder and folder:GetChildren() or {}) do
		local ember = camp:FindFirstChild("Ember")
		local index = table.find({ "Camp1", "Camp2", "Camp3", "Camp4" }, camp.Name)
		if ember and index then
			local active = table.find(gates, index) ~= nil
			ember.Fire.Enabled = active
			ember.PointLight.Enabled = active
			ember.Color = active and Color3.fromRGB(255, 120, 40) or Color3.fromRGB(60, 52, 48)
			ember.Material = active and M.Neon or M.Slate
		end
	end
end

---------------------------------------------------------------- Lâu Đài

local function castleBanner(shape, cframe, height)
	Shapes.Box(shape, "Banner", Vector3.new(2, height, 0.15), cframe, ALLY, M.Fabric)
	Shapes.Box(shape, "BannerStripe", Vector3.new(0.5, height, 0.2), cframe, GOLD, M.Fabric)
end

-- Dựng lại hình dáng Lâu Đài theo cấp: cao hơn, thêm tháp, cờ và chi tiết vàng.
function MapBuilder.BuildCastle(keep, level)
	local old = keep:FindFirstChild("Shape")
	if old then
		old:Destroy()
	end
	local shape = Instance.new("Model")
	shape.Name = "Shape"
	local side = (GameConfig.KEEP_HALF_CELLS * 2 + 1) * GRID
	local edge = side / 2
	local height = 10 + level * 1.5

	Shapes.Box(shape, "Plinth", Vector3.new(side + 1, 1.6, side + 1), CFrame.new(0, 0.8, 0), DARK_STONE, M.Slate)
	Shapes.Box(shape, "Hall", Vector3.new(side - 2, height, side - 2), CFrame.new(0, height / 2, 0), STONE, M.Cobblestone)
	Shapes.Box(shape, "Cornice", Vector3.new(side - 1, 0.7, side - 1), CFrame.new(0, height, 0), DARK_STONE, M.Slate)

	-- Bốn tháp tròn ở góc.
	local towerHeight = height + 4 + level
	for _, corner in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
		local x, z = corner[1] * (edge - 2.2), corner[2] * (edge - 2.2)
		Shapes.Cylinder(shape, "Tower", 5.2, towerHeight, CFrame.new(x, towerHeight / 2, z), STONE, M.Cobblestone)
		Shapes.Cylinder(shape, "TowerFoot", 6, 2, CFrame.new(x, 1, z), DARK_STONE, M.Slate)
		Shapes.Cylinder(shape, "TowerRing", 6, 1, CFrame.new(x, towerHeight, z), DARK_STONE, M.Slate)
		Shapes.Cone(shape, "TowerRoof", 6.8, 5 + level * 0.5, CFrame.new(x, towerHeight + 0.5, z), ROOF, M.Slate, 10)
		Shapes.Ball(shape, "Finial", 0.8, CFrame.new(x, towerHeight + 5.7 + level * 0.5, z), GOLD, M.Metal)
	end

	-- Mặt tiền ở bốn phía: cửa vòm, cửa sổ sáng đèn, lỗ châu mai, cờ.
	local front = edge - 1
	for turnIndex = 0, 3 do
		local turn = CFrame.Angles(0, turnIndex * math.pi / 2, 0)
		for offset = -4, 4, 2.7 do
			Shapes.Box(shape, "Merlon", Vector3.new(1.4, 1.6, 0.9), turn * CFrame.new(offset, height + 1.1, -front + 0.2), STONE, M.Cobblestone)
		end
		for _, x in ipairs({ -3.6, 3.6 }) do
			Shapes.Box(shape, "WindowFrame", Vector3.new(1.4, 2.8, 0.3), turn * CFrame.new(x, height * 0.6, -front), DARK_STONE, M.Slate)
			Shapes.Box(shape, "Window", Vector3.new(0.9, 2.2, 0.4), turn * CFrame.new(x, height * 0.6, -front), Color3.fromRGB(255, 214, 130), M.Neon)
		end
		if turnIndex % 2 == 0 then
			Shapes.Cylinder(shape, "DoorArch", 4.8, 0.6, turn * CFrame.new(0, 4.4, -front) * CFrame.Angles(math.rad(90), 0, 0), DARK_STONE, M.Slate)
			Shapes.Cylinder(shape, "DoorTop", 3.8, 0.8, turn * CFrame.new(0, 4.4, -front) * CFrame.Angles(math.rad(90), 0, 0), WOOD, M.WoodPlanks)
			Shapes.Box(shape, "DoorFrame", Vector3.new(4.8, 4.4, 0.6), turn * CFrame.new(0, 2.2, -front), DARK_STONE, M.Slate)
			Shapes.Box(shape, "Door", Vector3.new(3.8, 4.4, 0.8), turn * CFrame.new(0, 2.2, -front), WOOD, M.WoodPlanks)
		end
		if level >= 2 then
			castleBanner(shape, turn * CFrame.new(0, height - 2, -front - 0.1), 4)
		end
		if level >= 4 then
			-- Tháp phụ giữa mỗi cạnh.
			local small = height + 3
			Shapes.Cylinder(shape, "SideTower", 3, small - height * 0.6, turn * CFrame.new(0, (small + height * 0.6) / 2, -front + 2.4), STONE, M.Cobblestone)
			Shapes.Cone(shape, "SideRoof", 4, 4, turn * CFrame.new(0, small, -front + 2.4), ROOF, M.Slate, 8)
		end
	end

	-- Tháp chính ở giữa, cao dần theo cấp.
	local donjon = height + 2 + level * 2.5
	Shapes.Cylinder(shape, "Donjon", 8, donjon, CFrame.new(0, donjon / 2, 0), STONE, M.Cobblestone)
	Shapes.Cylinder(shape, "DonjonRing", 9, 1.2, CFrame.new(0, donjon, 0), level >= 5 and GOLD or DARK_STONE, level >= 5 and M.Metal or M.Slate)
	for index = 0, 7 do
		Shapes.Box(shape, "DonjonMerlon", Vector3.new(1.6, 1.4, 0.8),
			CFrame.Angles(0, index * math.pi / 4, 0) * CFrame.new(0, donjon + 1.2, -4), STONE, M.Cobblestone)
	end
	if level >= 3 then
		Shapes.Cylinder(shape, "Spire", 5.4, 4, CFrame.new(0, donjon + 2.4, 0), STONE, M.Cobblestone)
		Shapes.Cone(shape, "SpireRoof", 7, 6 + level, CFrame.new(0, donjon + 4.4, 0), ROOF, M.Slate, 11)
	end
	local top = level >= 3 and donjon + 10.4 + level or donjon + 0.6
	Shapes.Cylinder(shape, "FlagPole", 0.35, 6, CFrame.new(0, top + 2.5, 0), DARK_WOOD, M.Wood)
	Shapes.Box(shape, "Flag", Vector3.new(0.15, 2.2, 3.6), CFrame.new(0, top + 4.2, 1.9), ALLY, M.Fabric)
	Shapes.Ball(shape, "FlagTip", 0.8, CFrame.new(0, top + 5.6, 0), GOLD, M.Metal)

	-- Va chạm do khối "Base" đảm nhiệm.
	for _, part in ipairs(shape:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanCollide = false
		end
	end
	shape.Parent = keep
end

local function buildKeep()
	local old = workspace:FindFirstChild("Keep")
	if old then
		old:Destroy()
	end
	local keep = Instance.new("Model")
	keep.Name = "Keep"
	local side = (GameConfig.KEEP_HALF_CELLS * 2 + 1) * GRID
	local base = Shapes.Box(keep, "Base", Vector3.new(side, 14, side), CFrame.new(0, 7, 0), STONE)
	base.Transparency = 1
	base.CastShadow = false
	keep.PrimaryPart = base
	keep:SetAttribute("Health", 1)
	keep:SetAttribute("MaxHealth", 1)
	keep:SetAttribute("Level", 1)
	keep.Parent = workspace

	-- Nhân vật người chơi xuất hiện trên vành trống trước Lâu Đài.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "CommanderSpawn"
	spawn.Size = Vector3.new(5, 0.2, 5)
	spawn.CFrame = CFrame.new(-8, 0.15, -GameConfig.KEEP_RESERVED_CELLS * GRID)
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Color = ALLY
	spawn.Material = M.Fabric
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
		buildGround(map)
		buildCamps(map)
		buildPlants(map)
	end
	return buildKeep()
end

return MapBuilder
