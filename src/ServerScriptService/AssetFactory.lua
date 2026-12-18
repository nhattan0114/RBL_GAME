-- Sinh prefab (Model) cho công trình và lính vào ReplicatedStorage.Assets.
-- Nếu trong Assets.Buildings / Assets.Units đã có Model trùng tên (do bạn tự làm) thì giữ nguyên.
-- Tên model lính: "Ally_<loại>" và "Enemy_<loại>", ví dụ Ally_Farmer, Enemy_Ram.
-- Quy ước: PrimaryPart "Root" nằm ở tâm, sát mặt đất; mặt trước hướng về -Z.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BuildingConfig = require(ReplicatedStorage.Configs.BuildingConfig)
local UnitConfig = require(ReplicatedStorage.Configs.UnitConfig)
local Shapes = require(script.Parent.Shapes)

local AssetFactory = {}

local M = Enum.Material
local STONE = Color3.fromRGB(168, 163, 154)
local DARK_STONE = Color3.fromRGB(124, 120, 114)
local WOOD = Color3.fromRGB(139, 98, 61)
local DARK_WOOD = Color3.fromRGB(92, 64, 42)
local THATCH = Color3.fromRGB(196, 160, 92)
local PLASTER = Color3.fromRGB(232, 217, 186)
local ROOF_RED = Color3.fromRGB(166, 78, 54)
local ROOF_BLUE = Color3.fromRGB(58, 90, 152)
local ROOF_GREEN = Color3.fromRGB(72, 112, 78)
local STEEL = Color3.fromRGB(198, 204, 212)
local IRON = Color3.fromRGB(84, 86, 92)
local GOLD = Color3.fromRGB(236, 190, 82)
local SKIN = Color3.fromRGB(232, 190, 154)
local ALLY_CLOTH = Color3.fromRGB(52, 98, 186)

-- Màu viền theo cấp công trình.
local TRIM_COLORS = {
	DARK_WOOD,
	Color3.fromRGB(176, 120, 70),
	Color3.fromRGB(190, 195, 205),
	Color3.fromRGB(240, 196, 88),
	Color3.fromRGB(255, 226, 120),
}

local function newModel(name)
	local model = Instance.new("Model")
	model.Name = name
	local root = Shapes.Box(model, "Root", Vector3.new(1, 0.2, 1), CFrame.new(0, 0.1, 0), STONE)
	root.Transparency = 1
	root.CanCollide = false
	root.CanQuery = false
	model.PrimaryPart = root
	return model
end

---------------------------------------------------------------- Công trình

local builders = {}

local function trim(part)
	part:SetAttribute("Trim", true)
	return part
end

-- Chỉ khối "Solid" vô hình (vừa khít ô lưới) có va chạm: chi tiết trang trí nhô ra ngoài
-- không được lấn sang ô bên cạnh trong hệ tìm đường của Roblox. Cổng thì không chặn gì.
local function makeSolid(model, config)
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanCollide = false
		end
	end
	if config.alliesPass then
		return
	end
	local side = config.size * 4
	local part = Shapes.Box(model, "Solid", Vector3.new(side, 7, side), CFrame.new(0, 3.5, 0), STONE)
	part.Transparency = 1
	part.CastShadow = false
	part.CanQuery = false
end

-- Cung thủ đứng trên tháp, "Turret" là cây cung xoay theo mục tiêu.
local function towerArcher(model, y)
	Shapes.Cylinder(model, "Guard", 1.1, 1.8, CFrame.new(0, y + 0.9, 0), ALLY_CLOTH, M.Fabric)
	Shapes.Ball(model, "Guard", 0.95, CFrame.new(0, y + 2.2, 0), SKIN)
	Shapes.Egg(model, "Guard", Vector3.new(1.15, 0.8, 1.15), CFrame.new(0, y + 2.5, 0), STEEL, M.Metal)
	Shapes.Box(model, "Turret", Vector3.new(0.25, 0.25, 2.6), CFrame.new(0, y + 1.5, 0), DARK_WOOD, M.Wood)
end

local function flag(model, x, y, z, color)
	Shapes.Cylinder(model, "Pole", 0.25, 4, CFrame.new(x, y + 2, z), DARK_WOOD, M.Wood)
	Shapes.Ball(model, "PoleTip", 0.45, CFrame.new(x, y + 4.1, z), GOLD, M.Metal)
	Shapes.Box(model, "Flag", Vector3.new(0.1, 1.4, 2.2), CFrame.new(x, y + 3.2, z + 1.2), color, M.Fabric)
end

function builders.WoodWall(model)
	Shapes.Box(model, "Base", Vector3.new(3.9, 5.4, 3.9), CFrame.new(0, 2.7, 0), DARK_WOOD, M.Wood)
	for ix = -1, 1 do
		for iz = -1, 1 do
			if ix ~= 0 or iz ~= 0 then
				local height = 6.6 + ((ix * 2 + iz + 3) % 3) * 0.3
				local x, z = ix * 1.33, iz * 1.33
				Shapes.Cylinder(model, "Log", 1.34, height, CFrame.new(x, height / 2, z), WOOD, M.Wood)
				Shapes.Egg(model, "LogTip", Vector3.new(1.34, 1.9, 1.34), CFrame.new(x, height, z), THATCH, M.Wood)
			end
		end
	end
	Shapes.Box(model, "Rope", Vector3.new(4.14, 0.35, 4.14), CFrame.new(0, 4.9, 0), DARK_WOOD, M.Fabric)
end

local function merlons(model, half, y, size)
	for _, x in ipairs({ -half, half }) do
		for _, z in ipairs({ -half, half }) do
			Shapes.Box(model, "Merlon", Vector3.new(size, 1.4, size), CFrame.new(x, y + 0.7, z), STONE, M.Cobblestone)
			Shapes.Box(model, "MerlonCap", Vector3.new(size + 0.2, 0.22, size + 0.2), CFrame.new(x, y + 1.5, z), DARK_STONE, M.Slate)
		end
	end
end

function builders.StoneWall(model)
	Shapes.Box(model, "Base", Vector3.new(4, 7.2, 4), CFrame.new(0, 3.6, 0), STONE, M.Cobblestone)
	Shapes.Box(model, "Plinth", Vector3.new(4.36, 1.1, 4.36), CFrame.new(0, 0.55, 0), DARK_STONE, M.Slate)
	Shapes.Box(model, "Cornice", Vector3.new(4.36, 0.45, 4.36), CFrame.new(0, 7.2, 0), DARK_STONE, M.Slate)
	merlons(model, 1.4, 7.4, 1.1)
end

-- Cổng không va chạm vật lý để quân ta đi xuyên; địch bị chặn bởi lưới ở server
-- và bởi nhãn "Gate" trong PathfindingService. "Door" được client kéo lên khi quân ta tới gần.
local function gateZone(model)
	local zone = Shapes.Box(model, "GateZone", Vector3.new(4, 7, 4), CFrame.new(0, 3.6, 0), WOOD)
	zone.Transparency = 1
	zone.CanQuery = false
	zone.CastShadow = false
	local modifier = Instance.new("PathfindingModifier")
	modifier.Label = "Gate"
	modifier.Parent = zone
end

function builders.WoodGate(model)
	for _, x in ipairs({ -1.55, 1.55 }) do
		for _, z in ipairs({ -1.3, 1.3 }) do
			Shapes.Cylinder(model, "Post", 0.9, 8.6, CFrame.new(x, 4.3, z), WOOD, M.Wood)
			Shapes.Egg(model, "PostTip", Vector3.new(0.9, 1.3, 0.9), CFrame.new(x, 8.6, z), THATCH, M.Wood)
		end
	end
	Shapes.Box(model, "Lintel", Vector3.new(4.1, 0.8, 3.6), CFrame.new(0, 7.2, 0), DARK_WOOD, M.Wood)
	Shapes.Gable(model, "Roof", Vector3.new(4.6, 1.5, 4.6), CFrame.new(0, 8.8, 0), THATCH, M.Fabric)
	Shapes.Box(model, "Door", Vector3.new(2.3, 6.6, 0.5), CFrame.new(0, 3.4, 0), WOOD, M.WoodPlanks)
	Shapes.Box(model, "Banner", Vector3.new(1.3, 1.8, 0.1), CFrame.new(0, 6.6, -1.95), ALLY_CLOTH, M.Fabric)
	gateZone(model)
end

function builders.StoneGate(model)
	for _, x in ipairs({ -1.6, 1.6 }) do
		Shapes.Box(model, "Pillar", Vector3.new(0.9, 8, 4), CFrame.new(x, 4, 0), STONE, M.Cobblestone)
		Shapes.Cylinder(model, "Column", 1.1, 9, CFrame.new(x, 4.5, -1.9), DARK_STONE, M.Slate)
		Shapes.Cylinder(model, "Column", 1.1, 9, CFrame.new(x, 4.5, 1.9), DARK_STONE, M.Slate)
	end
	Shapes.Box(model, "Arch", Vector3.new(4.2, 1.6, 4.2), CFrame.new(0, 8.2, 0), STONE, M.Cobblestone)
	Shapes.Box(model, "Cornice", Vector3.new(4.5, 0.4, 4.5), CFrame.new(0, 9.1, 0), DARK_STONE, M.Slate)
	merlons(model, 1.5, 9.3, 1.1)
	Shapes.Box(model, "Door", Vector3.new(2.4, 7.2, 0.4), CFrame.new(0, 3.7, 0), IRON, M.DiamondPlate)
	for _, z in ipairs({ -2.2, 2.2 }) do
		Shapes.Box(model, "Banner", Vector3.new(1.3, 2.4, 0.1), CFrame.new(0, 7.6, z), ALLY_CLOTH, M.Fabric)
	end
	gateZone(model)
end

function builders.WoodTower(model)
	for _, x in ipairs({ -1.5, 1.5 }) do
		for _, z in ipairs({ -1.5, 1.5 }) do
			Shapes.Cylinder(model, "Leg", 0.75, 14, CFrame.new(x, 7, z), WOOD, M.Wood)
		end
	end
	for index, y in ipairs({ 2.4, 5.8 }) do
		local angle = math.rad(index % 2 == 0 and 45 or -45)
		for _, side in ipairs({ -1.5, 1.5 }) do
			Shapes.Cylinder(model, "Brace", 0.35, 4.2, CFrame.new(0, y, side) * CFrame.Angles(0, 0, angle), DARK_WOOD, M.Wood)
			Shapes.Cylinder(model, "Brace", 0.35, 4.2, CFrame.new(side, y, 0) * CFrame.Angles(angle, 0, 0), DARK_WOOD, M.Wood)
		end
	end
	Shapes.Box(model, "Platform", Vector3.new(4.6, 0.5, 4.6), CFrame.new(0, 9.2, 0), DARK_WOOD, M.WoodPlanks)
	for _, side in ipairs({ -2.1, 2.1 }) do
		Shapes.Box(model, "Rail", Vector3.new(4.4, 1.1, 0.25), CFrame.new(0, 10, side), WOOD, M.WoodPlanks)
		Shapes.Box(model, "Rail", Vector3.new(0.25, 1.1, 4.4), CFrame.new(side, 10, 0), WOOD, M.WoodPlanks)
	end
	towerArcher(model, 9.4)
	Shapes.Gable(model, "Roof", Vector3.new(5.2, 2.4, 5.4), CFrame.new(0, 13.6, 0), THATCH, M.Fabric)
end

function builders.StoneTower(model)
	Shapes.Cylinder(model, "Foot", 4.7, 1.6, CFrame.new(0, 0.8, 0), DARK_STONE, M.Slate)
	Shapes.Cylinder(model, "Body", 4, 10.5, CFrame.new(0, 5.25, 0), STONE, M.Cobblestone)
	Shapes.Cylinder(model, "Belt", 4.2, 0.4, CFrame.new(0, 5.6, 0), DARK_STONE, M.Slate)
	for index = 0, 3 do
		local turn = CFrame.Angles(0, index * math.pi / 2, 0)
		Shapes.Box(model, "Slit", Vector3.new(0.35, 1.6, 0.3), turn * CFrame.new(0, 7.6, -1.95), Color3.fromRGB(40, 36, 34))
		Shapes.Cylinder(model, "Post", 0.35, 4.4, turn * CFrame.new(1.45, 13.2, 1.45), DARK_WOOD, M.Wood)
	end
	Shapes.Cylinder(model, "Crown", 5, 1, CFrame.new(0, 10.6, 0), DARK_STONE, M.Slate)
	for index = 0, 7 do
		Shapes.Box(model, "Merlon", Vector3.new(1, 1.1, 0.5),
			CFrame.Angles(0, index * math.pi / 4, 0) * CFrame.new(0, 11.6, -2.2), STONE, M.Cobblestone)
	end
	towerArcher(model, 11)
	Shapes.Cone(model, "Roof", 5.6, 4.6, CFrame.new(0, 15.2, 0), ROOF_BLUE, M.Slate, 9)
	Shapes.Ball(model, "Finial", 0.6, CFrame.new(0, 20, 0), GOLD, M.Metal)
end

-- Nhà khung gỗ trát vữa: thân, cột góc, dầm ngang.
local function timberHall(model, size, z, wallColor, wallMaterial)
	local hx, hz = size.X / 2, size.Z / 2
	Shapes.Box(model, "Foundation", Vector3.new(size.X + 0.5, 0.8, size.Z + 0.5), CFrame.new(0, 0.4, z), DARK_STONE, M.Cobblestone)
	Shapes.Box(model, "Base", size, CFrame.new(0, size.Y / 2 + 0.6, z), wallColor, wallMaterial)
	for _, x in ipairs({ -hx, hx }) do
		for _, side in ipairs({ -hz, hz }) do
			Shapes.Box(model, "Timber", Vector3.new(0.45, size.Y, 0.45), CFrame.new(x, size.Y / 2 + 0.6, z + side), DARK_WOOD, M.Wood)
		end
	end
	trim(Shapes.Box(model, "Beam", Vector3.new(size.X + 0.5, 0.4, size.Z + 0.5), CFrame.new(0, size.Y + 0.6, z), DARK_WOOD, M.Wood))
end

local function window(model, x, y, z)
	Shapes.Box(model, "WindowFrame", Vector3.new(1.1, 1.3, 0.2), CFrame.new(x, y, z), DARK_WOOD, M.Wood)
	Shapes.Box(model, "Window", Vector3.new(0.8, 1, 0.26), CFrame.new(x, y, z), Color3.fromRGB(255, 214, 130), M.Neon)
end

function builders.House(model)
	timberHall(model, Vector3.new(6.4, 4.4, 5.6), 0, PLASTER, M.Plaster)
	Shapes.Gable(model, "Roof", Vector3.new(7.6, 3.6, 7.2), CFrame.new(0, 5.1, 0), ROOF_RED, M.ClayRoofTiles)
	Shapes.Box(model, "Door", Vector3.new(1.4, 2.6, 0.3), CFrame.new(0, 2, -2.9), DARK_WOOD, M.WoodPlanks)
	window(model, -2, 3.2, -2.85)
	window(model, 2, 3.2, -2.85)
	Shapes.Box(model, "Chimney", Vector3.new(1, 3.4, 1), CFrame.new(2.1, 7.6, 1.3), DARK_STONE, M.Cobblestone)
	Shapes.Cylinder(model, "Barrel", 1.1, 1.4, CFrame.new(-3.2, 0.7, -3.2), WOOD, M.Wood)
	Shapes.Egg(model, "Sack", Vector3.new(1.1, 1.2, 1), CFrame.new(3.1, 0.5, -3.2), THATCH, M.Fabric)
end

local function target(model, x, z)
	local face = CFrame.new(x, 2.2, z) * CFrame.Angles(math.rad(90), 0, 0)
	Shapes.Cylinder(model, "Stand", 0.3, 2.4, CFrame.new(x, 1.1, z + 0.3), DARK_WOOD, M.Wood)
	local rings = { { 2.1, THATCH }, { 1.5, Color3.fromRGB(200, 60, 50) }, { 0.95, Color3.fromRGB(245, 240, 230) }, { 0.45, GOLD } }
	for index, ring in ipairs(rings) do
		Shapes.Cylinder(model, "Target", ring[1], 0.3 + index * 0.06, face, ring[2])
	end
end

function builders.ArcherSchool(model)
	Shapes.Box(model, "Yard", Vector3.new(7.8, 0.2, 7.8), CFrame.new(0, 0.12, 0), Color3.fromRGB(170, 142, 98), M.Ground)
	timberHall(model, Vector3.new(7, 4, 3), 2, WOOD, M.WoodPlanks)
	Shapes.Gable(model, "Roof", Vector3.new(7.8, 2.8, 4.4), CFrame.new(0, 4.7, 2), ROOF_GREEN, M.RoofShingles)
	Shapes.Box(model, "Door", Vector3.new(1.5, 2.6, 0.3), CFrame.new(0, 2, 0.4), DARK_WOOD, M.WoodPlanks)
	target(model, -2.4, -2.4)
	target(model, 0.4, -2.8)
	Shapes.Box(model, "Rack", Vector3.new(0.3, 1.8, 2.4), CFrame.new(3.3, 1, -2), DARK_WOOD, M.Wood)
	for index = -1, 1 do
		Shapes.Cylinder(model, "RackBow", 0.18, 2.6, CFrame.new(3, 1.5, -2 + index * 0.7) * CFrame.Angles(0, 0, 0.15), WOOD, M.Wood)
	end
	flag(model, -3.5, 4.6, 3, ROOF_GREEN)
end

function builders.InfantrySchool(model)
	Shapes.Box(model, "Yard", Vector3.new(7.8, 0.2, 7.8), CFrame.new(0, 0.12, 0), Color3.fromRGB(150, 140, 124), M.Cobblestone)
	timberHall(model, Vector3.new(7, 4.6, 3.6), 1.8, STONE, M.Cobblestone)
	Shapes.Gable(model, "Roof", Vector3.new(7.8, 2.8, 5), CFrame.new(0, 5.3, 1.8), ROOF_BLUE, M.RoofShingles)
	Shapes.Box(model, "Door", Vector3.new(1.8, 3, 0.3), CFrame.new(0, 2.2, -0.1), DARK_WOOD, M.WoodPlanks)
	for _, x in ipairs({ -2.3, 2.3 }) do
		-- Khiên treo tường và hình nộm tập đánh.
		Shapes.Cylinder(model, "WallShield", 1.4, 0.25, CFrame.new(x, 3.6, -0.15) * CFrame.Angles(math.rad(90), 0, 0), ALLY_CLOTH, M.Metal)
		Shapes.Cylinder(model, "Dummy", 0.3, 3, CFrame.new(x, 1.5, -2.6), DARK_WOOD, M.Wood)
		Shapes.Egg(model, "Dummy", Vector3.new(1.2, 1.6, 1), CFrame.new(x, 2, -2.6), THATCH, M.Fabric)
		Shapes.Cylinder(model, "Dummy", 0.22, 2.2, CFrame.new(x, 2.4, -2.6) * CFrame.Angles(0, 0, math.rad(90)), DARK_WOOD, M.Wood)
		Shapes.Ball(model, "Dummy", 0.8, CFrame.new(x, 3.2, -2.6), THATCH, M.Fabric)
	end
	flag(model, 3.5, 5.2, 3.2, ALLY_CLOTH)
end

function AssetFactory.ApplyLevel(model, level)
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") and part:GetAttribute("Trim") then
			part.Color = TRIM_COLORS[level] or TRIM_COLORS[#TRIM_COLORS]
		end
	end
end

---------------------------------------------------------------- Lính

local PALETTES = {
	Ally = {
		cloth = ALLY_CLOTH, accent = Color3.fromRGB(236, 230, 214), leather = Color3.fromRGB(110, 78, 52),
		metal = STEEL, trim = GOLD, horse = Color3.fromRGB(206, 190, 168),
	},
	Enemy = {
		cloth = Color3.fromRGB(150, 38, 36), accent = Color3.fromRGB(52, 46, 48), leather = Color3.fromRGB(70, 52, 42),
		metal = IRON, trim = Color3.fromRGB(206, 120, 48), horse = Color3.fromRGB(66, 50, 44),
	},
}

-- Nối part1 vào part0 tại điểm xoay `pivot` (tọa độ thế giới khi dựng prefab).
local function joint(part0, part1, name, pivot)
	local motor = Instance.new("Motor6D")
	motor.Name = name
	motor.Part0 = part0
	motor.Part1 = part1
	motor.C0 = part0.CFrame:Inverse() * pivot
	motor.C1 = part1.CFrame:Inverse() * pivot
	motor.Parent = part0
	return motor
end

-- Biến khối vừa dựng thành bộ phận cơ thể gắn vào `parentPart`.
local function attach(parentPart, part, jointName, pivot)
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.Massless = true
	joint(parentPart, part, jointName or part.Name .. "Joint", pivot or part.CFrame)
	return part
end

-- Bộ dựng theo tọa độ cục bộ `base`, mọi kích thước nhân với `s`.
local function bodyKit(model, base, s)
	local kit = {}
	function kit.at(x, y, z)
		return base * CFrame.new(x * s, y * s, z * s)
	end
	function kit.cyl(name, diameter, height, cframe, color, material)
		return Shapes.Cylinder(model, name, diameter * s, height * s, cframe, color, material)
	end
	function kit.ball(name, diameter, cframe, color, material)
		return Shapes.Ball(model, name, diameter * s, cframe, color, material)
	end
	function kit.egg(name, x, y, z, cframe, color, material)
		return Shapes.Egg(model, name, Vector3.new(x, y, z) * s, cframe, color, material)
	end
	function kit.box(name, x, y, z, cframe, color, material)
		return Shapes.Box(model, name, Vector3.new(x, y, z) * s, cframe, color, material)
	end
	return kit
end

local FORWARD = CFrame.Angles(math.rad(90), 0, 0) -- đặt trụ đứng nằm dọc theo hướng nhìn

local heads = {}

function heads.StrawHat(k, head)
	attach(head, k.cyl("HatBrim", 2, 0.16, k.at(0, 4.72, 0), THATCH, M.Fabric))
	attach(head, k.egg("HatTop", 1.15, 0.9, 1.15, k.at(0, 4.8, 0), THATCH, M.Fabric))
end

function heads.Kettle(k, head, p)
	attach(head, k.cyl("HelmetBrim", 1.7, 0.14, k.at(0, 4.62, 0), p.metal, M.Metal))
	attach(head, k.egg("Helmet", 1.24, 1.1, 1.24, k.at(0, 4.68, 0), p.metal, M.Metal))
end

function heads.Nasal(k, head, p)
	attach(head, k.egg("Helmet", 1.28, 1.2, 1.28, k.at(0, 4.62, 0.04), p.metal, M.Metal))
	attach(head, k.box("NoseGuard", 0.16, 0.6, 0.12, k.at(0, 4.4, -0.62), p.metal, M.Metal))
end

function heads.Hood(k, head, p)
	attach(head, k.egg("Hood", 1.36, 1.42, 1.36, k.at(0, 4.5, 0.2), p.cloth, M.Fabric))
end

function heads.Crown(k, head, p)
	attach(head, k.egg("Hair", 1.2, 1.1, 1.2, k.at(0, 4.5, 0.12), Color3.fromRGB(96, 62, 38)))
	attach(head, k.cyl("Crown", 1.2, 0.4, k.at(0, 4.9, 0), p.trim, M.Metal))
	for index = 0, 4 do
		local turn = CFrame.Angles(0, index * math.pi * 2 / 5, 0)
		attach(head, k.ball("CrownJewel", 0.26, k.at(0, 5.16, 0) * turn * CFrame.new(0, 0, -0.5), p.trim, M.Metal))
	end
end

local weapons = {}

-- hand: tay phải, off: tay trái. Vũ khí hướng về phía trước (-Z).
function weapons.Sword(k, hand, _, p, elite)
	attach(hand, k.box("Blade", 0.14, 0.34, elite and 2.9 or 2.4, k.at(1.05, 2.05, elite and -1.75 or -1.5), STEEL, M.Metal))
	attach(hand, k.box("Guard", 0.75, 0.2, 0.16, k.at(1.05, 2.05, -0.32), p.trim, M.Metal))
end

function weapons.Spear(k, hand, _, p, elite)
	attach(hand, k.cyl("Shaft", 0.18, 5.6, k.at(1.05, 2.05, -1) * FORWARD, DARK_WOOD, M.Wood))
	attach(hand, k.egg("SpearTip", 0.3, 0.16, 1.2, k.at(1.05, 2.05, -4.2), STEEL, M.Metal))
	if elite then
		attach(hand, k.box("HalberdBlade", 0.1, 1.1, 0.7, k.at(1.05, 2.3, -3.3), STEEL, M.Metal))
		attach(hand, k.box("Pennon", 0.06, 0.6, 1, k.at(1.05, 1.75, -2.2), p.cloth, M.Fabric))
	end
end

function weapons.Pitchfork(k, hand, _, _, elite)
	attach(hand, k.cyl("Shaft", 0.18, 4.4, k.at(1.05, 2.05, -0.8) * FORWARD, WOOD, M.Wood))
	if elite then
		attach(hand, k.box("AxeHead", 0.14, 1.1, 0.7, k.at(1.05, 2.3, -2.7), STEEL, M.Metal))
		return
	end
	attach(hand, k.box("ForkBar", 0.9, 0.12, 0.12, k.at(1.05, 2.05, -3), IRON, M.Metal))
	for x = -1, 1 do
		attach(hand, k.cyl("Tine", 0.1, 0.9, k.at(1.05 + x * 0.4, 2.05, -3.4) * FORWARD, IRON, M.Metal))
	end
end

-- Cung cầm tay trái, nằm ngang khi nghỉ và dựng đứng khi client nâng tay lên bắn.
function weapons.Bow(k, _, off, p, elite)
	local color = elite and p.trim or WOOD
	attach(off, k.cyl("BowGrip", 0.2, 1, k.at(-1.05, 1.9, 0) * FORWARD, DARK_WOOD, M.Wood))
	for _, side in ipairs({ -1, 1 }) do
		local tilt = CFrame.Angles(math.rad(90 + side * 24), 0, 0)
		attach(off, k.cyl("BowLimb", 0.17, 1.4, k.at(-1.05, 2.18, side * 1.1) * tilt, color, M.Wood))
	end
	attach(off, k.cyl("BowString", 0.05, 3.4, k.at(-1.05, 2.46, 0) * FORWARD, Color3.fromRGB(240, 236, 224)))
end

local function buildHuman(model, config, palette, s, base, anchor, riding)
	local k = bodyKit(model, base, s)
	local look, elite = config.look, config.elite
	local metal = elite or look.head == "Crown"
	local torso = attach(anchor, k.cyl(riding and "Rider" or "Torso", 1.5, 1.8, k.at(0, 2.95, 0),
		palette.cloth, M.Fabric), riding and "RiderJoint" or "BodyJoint", k.at(0, 0.1, 0))
	attach(torso, k.cyl("Tunic", 1.72, 0.8, k.at(0, 2, 0), metal and palette.cloth or palette.accent, M.Fabric))
	attach(torso, k.cyl("Belt", 1.6, 0.22, k.at(0, 2.45, 0), palette.leather, M.Leather))
	attach(torso, k.egg("Shoulders", 2.3, 0.95, 1.4, k.at(0, 3.6, 0), metal and palette.metal or palette.leather,
		metal and M.Metal or M.Leather))
	if metal then
		attach(torso, k.egg("Breastplate", 1.62, 1.5, 1.66, k.at(0, 3.1, 0), palette.metal, M.Metal))
	end

	local head = attach(torso, k.ball("Head", 1.1, k.at(0, 4.42, 0), SKIN), "Neck", k.at(0, 3.9, 0))
	heads[look.head](k, head, palette)
	if elite and look.head ~= "StrawHat" then
		attach(head, k.egg("Plume", 0.32, 0.9, 1.4, k.at(0, 5.25, 0.2), palette.trim, M.Fabric))
	end

	local arms = {}
	for name, x in pairs({ RightArm = 1.05, LeftArm = -1.05 }) do
		local arm = attach(torso, k.cyl(name, 0.6, 1.7, k.at(x, 2.9, 0), metal and palette.metal or palette.cloth,
			metal and M.Metal or M.Fabric), name .. "Joint", k.at(x, 3.6, 0))
		attach(arm, k.ball("Hand", 0.62, k.at(x, 2.05, 0), SKIN))
		arms[name] = arm
	end
	for name, x in pairs({ RightLeg = 0.42, LeftLeg = -0.42 }) do
		local cframe = k.at(x, 1.05, 0)
		local pivot = k.at(x, 1.95, 0)
		if riding then -- hai chân quặp hai bên lưng ngựa
			cframe = k.at(x * 2.6, 1.3, -0.35) * CFrame.Angles(math.rad(25), 0, 0)
			pivot = cframe
		end
		local leg = attach(torso, k.cyl(name, 0.68, 1.8, cframe, palette.leather, M.Fabric),
			riding and "Rider" .. name or name .. "Joint", pivot)
		attach(leg, k.egg("Boot", 0.78, 0.6, 1.15, cframe * CFrame.new(0, -0.78 * s, -0.12 * s), DARK_WOOD, M.Leather))
	end

	weapons[look.weapon](k, arms.RightArm, arms.LeftArm, palette, elite)
	if look.weapon == "Bow" then
		attach(torso, k.cyl("Quiver", 0.5, 1.6, k.at(0.3, 3.2, 0.85) * CFrame.Angles(0, 0, 0.35), palette.leather, M.Leather))
	end
	if look.shield then
		local face = k.at(-0.8, 2.75, -1) * FORWARD
		attach(torso, k.cyl("ShieldRim", elite and 2.3 or 2, 0.16, face, palette.trim, M.Metal))
		attach(torso, k.cyl("Shield", elite and 2.05 or 1.75, 0.26, face, metal and palette.metal or palette.cloth, M.Metal))
		attach(torso, k.ball("ShieldBoss", 0.55, k.at(-0.8, 2.75, -1.1), palette.trim, M.Metal))
	end
	if look.cape or (elite and config.class ~= "Archer") then
		attach(torso, k.box("Cape", 1.5, 2.5, 0.14, k.at(0, 2.6, 0.95) * CFrame.Angles(math.rad(-10), 0, 0),
			look.cape and Color3.fromRGB(176, 40, 48) or palette.cloth, M.Fabric))
	end
end

local function buildHorse(model, config, palette)
	local k = bodyKit(model, CFrame.new(), 1)
	local coat = palette.horse
	local dark = coat:Lerp(Color3.fromRGB(30, 24, 22), 0.5)
	local body = attach(model.PrimaryPart, k.egg("Torso", 1.9, 2.1, 4.8, k.at(0, 3.1, 0), coat), "BodyJoint", k.at(0, 0.1, 0))
	attach(body, k.cyl("HorseNeck", 1.05, 2.4, k.at(0, 4.2, -2) * CFrame.Angles(math.rad(-38), 0, 0), coat))
	attach(body, k.egg("HorseHead", 0.85, 0.95, 1.9, k.at(0, 5.1, -3.1) * CFrame.Angles(math.rad(-28), 0, 0), coat))
	attach(body, k.box("Mane", 0.25, 2.2, 0.6, k.at(0, 4.6, -1.6) * CFrame.Angles(math.rad(-38), 0, 0), dark, M.Fabric))
	attach(body, k.egg("Tail", 0.45, 1.9, 0.6, k.at(0, 2.9, 2.45) * CFrame.Angles(math.rad(-18), 0, 0), dark, M.Fabric))
	attach(body, k.egg("Saddle", 2.05, 1.5, 1.9, k.at(0, 3.5, 0.1), palette.cloth, M.Fabric))
	if config.elite then
		attach(body, k.egg("Caparison", 2.2, 2, 3.8, k.at(0, 2.95, 0), palette.accent, M.Fabric))
		attach(body, k.egg("HorseArmor", 0.95, 0.6, 1.5, k.at(0, 5.3, -3.15) * CFrame.Angles(math.rad(-28), 0, 0), palette.metal, M.Metal))
	end
	local legs = {
		{ "RightLegJoint", 0.6, -1.5 }, { "LeftLegJoint", -0.6, -1.5 },
		{ "LeftBackLegJoint", 0.6, 1.5 }, { "RightBackLegJoint", -0.6, 1.5 },
	}
	for _, leg in ipairs(legs) do
		local part = attach(body, k.cyl("HorseLeg", 0.58, 2.3, k.at(leg[2], 1.3, leg[3]), coat), leg[1], k.at(leg[2], 2.4, leg[3]))
		attach(part, k.cyl("Hoof", 0.7, 0.4, k.at(leg[2], 0.2, leg[3]), dark))
	end
	buildHuman(model, config, palette, 1, CFrame.new(0, 2, 0.1), body, true)
end

local function buildRam(model, config, palette)
	local k = bodyKit(model, CFrame.new(), config.elite and 1.2 or 1)
	local armored = config.elite
	local frame = attach(model.PrimaryPart, k.box("Torso", 3.2, 0.6, 7, k.at(0, 1.7, 0), DARK_WOOD, M.Wood), "BodyJoint", k.at(0, 0.1, 0))
	for _, x in ipairs({ -1.9, 1.9 }) do
		for _, z in ipairs({ -2.4, 0, 2.4 }) do
			local side = k.at(x, 1, z) * CFrame.Angles(0, 0, math.rad(90))
			attach(frame, k.cyl("Wheel", 2, 0.4, side, WOOD, M.Wood), "WheelJoint")
			attach(frame, k.cyl("Hub", 0.6, 0.6, side, palette.metal, M.Metal))
		end
	end
	for _, x in ipairs({ -1.5, 1.5 }) do
		for _, z in ipairs({ -2.8, 2.8 }) do
			attach(frame, k.cyl("Post", 0.4, 3.4, k.at(x, 3.6, z), DARK_WOOD, M.Wood))
		end
	end
	-- Mái che: hai tấm nghiêng, bản bọc thép phủ kim loại và gai.
	for _, side in ipairs({ -1, 1 }) do
		local slope = k.at(side * 1.15, 5.7, 0) * CFrame.Angles(0, 0, math.rad(-side * 38))
		attach(frame, k.box("Roof", 3, 0.3, 7.4, slope, armored and palette.metal or WOOD, armored and M.DiamondPlate or M.WoodPlanks))
		if armored then
			attach(frame, k.box("SidePlate", 0.25, 2, 6.6, k.at(side * 1.75, 3.3, 0), palette.metal, M.DiamondPlate))
			for z = -2, 2, 2 do
				attach(frame, k.cyl("RoofStud", 0.4, 0.5, slope * CFrame.new(0, 0.2 * 1.2, z * 1.2), palette.trim, M.Metal))
			end
		end
	end
	attach(frame, k.box("Banner", 1.8, 1.6, 0.1, k.at(0, 4.6, 3.6), palette.cloth, M.Fabric))
	-- "RightArmJoint" là trục phá thành, client đẩy nó ra trước khi tấn công.
	local log = attach(frame, k.cyl("Log", 1.2, 8, k.at(0, 3.1, -0.6) * FORWARD, WOOD, M.Wood), "RightArmJoint", k.at(0, 3.1, -0.6))
	attach(log, k.cyl("RamCollar", 1.4, 0.8, k.at(0, 3.1, -4) * FORWARD, palette.metal, M.Metal))
	attach(log, k.egg("RamHead", 1.5, 1.5, 2, k.at(0, 3.1, -4.8), armored and palette.trim or palette.metal, M.Metal))
end

local function buildUnit(model, config, palette)
	local scale = config.look.scale or 1
	if config.look.ram then
		buildRam(model, config, palette)
		model:SetAttribute("Height", config.elite and 8.4 or 7)
	elseif config.look.horse then
		buildHorse(model, config, palette)
		model:SetAttribute("Height", 7.6)
	else
		buildHuman(model, config, palette, scale, CFrame.new(), model.PrimaryPart, false)
		model:SetAttribute("Height", 5.6 * scale)
	end
end

function AssetFactory.BuildAll()
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	if not assets then
		assets = Instance.new("Folder")
		assets.Name = "Assets"
		assets.Parent = ReplicatedStorage
	end
	local function ensure(name)
		local folder = assets:FindFirstChild(name)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = name
			folder.Parent = assets
		end
		return folder
	end

	local buildings, units = ensure("Buildings"), ensure("Units")
	for name, builder in pairs(builders) do
		if not buildings:FindFirstChild(name) then
			local model = newModel(name)
			builder(model)
			makeSolid(model, BuildingConfig.Types[name])
			AssetFactory.ApplyLevel(model, 1)
			model.Parent = buildings
		end
	end
	for team, palette in pairs(PALETTES) do
		for typeName, config in pairs(UnitConfig.Types) do
			local name = team .. "_" .. typeName
			-- Xe công thành chỉ có bên địch, chỉ huy chỉ có bên ta.
			local skip = (team == "Ally" and config.siege) or (team == "Enemy" and typeName == "Commander")
			if not skip and not units:FindFirstChild(name) then
				local model = newModel(name)
				buildUnit(model, config, palette)
				model.Parent = units
			end
		end
	end
	return assets
end

return AssetFactory
