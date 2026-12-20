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
local STONE = Color3.fromRGB(160, 164, 170)
local DARK_STONE = Color3.fromRGB(122, 127, 135)
local LIGHT_STONE = Color3.fromRGB(184, 188, 193)
local WOOD = Color3.fromRGB(140, 92, 58)
local DARK_WOOD = Color3.fromRGB(96, 62, 40)
local LIGHT_WOOD = Color3.fromRGB(206, 160, 110)
local LEATHER = Color3.fromRGB(122, 80, 50)
local HOOD_GREEN = Color3.fromRGB(62, 118, 62)
local THATCH = Color3.fromRGB(196, 160, 92)
local PLASTER = Color3.fromRGB(232, 217, 186)
local ROOF_RED = Color3.fromRGB(166, 78, 54)
local ROOF_BLUE = Color3.fromRGB(52, 112, 196)
local ROOF_GREEN = Color3.fromRGB(72, 112, 78)
local STEEL = Color3.fromRGB(198, 204, 212)
local IRON = Color3.fromRGB(84, 86, 92)
local GOLD = Color3.fromRGB(236, 190, 82)
local SKIN = Color3.fromRGB(240, 200, 160)
local ALLY_CLOTH = Color3.fromRGB(42, 98, 200)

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

-- Cung thủ đứng trên tháp. Client xoay cả khối "Shooter" về phía mục tiêu theo part "Turret".
local function newShooter(model, y)
	local shooter = Instance.new("Model")
	shooter.Name = "Shooter"
	local pivot = Shapes.Box(shooter, "Turret", Vector3.new(0.2, 0.2, 0.2), CFrame.new(0, y, 0), WOOD)
	pivot.Transparency = 1
	shooter.PrimaryPart = pivot
	shooter.Parent = model
	return shooter
end

local function towerArcher(model, y)
	local guard = newShooter(model, y)
	local at = function(x, height, z)
		return CFrame.new(x, y + height, z)
	end
	for _, side in ipairs({ -1, 1 }) do
		Shapes.Box(guard, "Leg", Vector3.new(0.5, 1.1, 0.55), at(side * 0.28, 0.55, 0), DARK_WOOD)
		Shapes.Box(guard, "Sleeve", Vector3.new(0.45, 0.45, 1.1), at(side * 0.72, 2, -0.4), LEATHER)
	end
	Shapes.Box(guard, "Body", Vector3.new(1.1, 1.3, 0.65), at(0, 1.75, 0), LEATHER)
	Shapes.Box(guard, "Belt", Vector3.new(1.14, 0.2, 0.69), at(0, 1.25, 0), ALLY_CLOTH)
	Shapes.Head(guard, "Head", 0.72, at(0, 2.85, 0), SKIN)
	Shapes.Egg(guard, "Hood", Vector3.new(1.12, 1.15, 1.1), at(0, 2.92, 0.17), HOOD_GREEN, M.Fabric)
	for _, side in ipairs({ -1, 1 }) do
		Shapes.Box(guard, "Bow", Vector3.new(0.14, 1.25, 0.16),
			at(-0.72, 2 + side * 0.55, -0.95) * CFrame.Angles(side * 0.35, 0, 0), WOOD, M.Wood)
	end
	Shapes.Cylinder(guard, "Arrow", 0.08, 1.7, at(-0.72, 2, -0.6) * CFrame.Angles(math.rad(90), 0, 0), LIGHT_WOOD, M.Wood)
end

local function flag(model, x, y, z, color)
	Shapes.Cylinder(model, "Pole", 0.22, 4, CFrame.new(x, y + 2, z), DARK_WOOD, M.Wood)
	Shapes.Ball(model, "PoleTip", 0.4, CFrame.new(x, y + 4.1, z), GOLD, M.Metal)
	Shapes.Box(model, "Flag", Vector3.new(0.1, 1.1, 1.5), CFrame.new(x, y + 3.3, z + 0.8), color, M.Fabric)
	-- Đuôi cờ xẻ đôi.
	Shapes.Wedge(model, "FlagTail", Vector3.new(0.1, 0.55, 0.7), CFrame.new(x, y + 3.58, z + 1.9) * CFrame.Angles(math.pi, 0, 0), color, M.Fabric)
	Shapes.Wedge(model, "FlagTail", Vector3.new(0.1, 0.55, 0.7), CFrame.new(x, y + 3.02, z + 1.9) * CFrame.Angles(0, math.pi, 0), color, M.Fabric)
end

-- Tường dài 1 ô gồm 4 nhánh từ tâm ra mép ô. BuildingServer chỉ giữ lại nhánh nối với ô bên cạnh.
-- buildArm(nhánh, at): at(x, y, d) là điểm cách tâm `d` studs dọc theo nhánh.
local function wallArms(model, buildArm)
	for index, name in ipairs({ "ArmN", "ArmW", "ArmS", "ArmE" }) do
		local arm = Instance.new("Model")
		arm.Name = name
		local turn = CFrame.Angles(0, (index - 1) * math.pi / 2, 0)
		buildArm(arm, function(x, y, d)
			return turn * CFrame.new(x, y, -d)
		end)
		arm.Parent = model
	end
end

-- Hàng cọc nhọn, hai nẹp gỗ ngang đóng đinh sắt.
local function palisadeArm(height)
	return function(arm, at)
		for index, d in ipairs({ 0.5, 1.5 }) do
			local top = height + (index == 1 and 0.35 or 0)
			local tone = index == 1 and WOOD or WOOD:Lerp(DARK_WOOD, 0.35)
			Shapes.Cylinder(arm, "Log", 1.04, top, at(0, top / 2, d), tone, M.Wood)
			Shapes.Cylinder(arm, "LogTip", 0.78, 0.45, at(0, top + 0.22, d), LIGHT_WOOD, M.Wood)
			Shapes.Cylinder(arm, "LogTip", 0.4, 0.45, at(0, top + 0.6, d), LIGHT_WOOD, M.Wood)
		end
		for _, y in ipairs({ height * 0.3, height * 0.76 }) do
			Shapes.Box(arm, "Plank", Vector3.new(1.36, 0.62, 2), at(0, y, 1), DARK_WOOD, M.Wood)
			Shapes.Cylinder(arm, "Bolt", 0.24, 1.5, at(0, y, 1) * CFrame.Angles(0, 0, math.rad(90)), IRON, M.Metal)
		end
	end
end

function builders.WoodWall(model)
	wallArms(model, palisadeArm(6))
end

-- Tường gạch đá thấp có lỗ châu mai hai bên.
function builders.StoneWall(model)
	Shapes.Box(model, "Core", Vector3.new(2.6, 5.4, 2.6), CFrame.new(0, 2.7, 0), STONE, M.Concrete)
	wallArms(model, function(arm, at)
		Shapes.Box(arm, "Body", Vector3.new(2.6, 5.4, 2), at(0, 2.7, 1), STONE, M.Concrete)
		Shapes.Box(arm, "Plinth", Vector3.new(3, 0.8, 2), at(0, 0.4, 1), DARK_STONE, M.Concrete)
		Shapes.Box(arm, "Brick", Vector3.new(2.76, 1, 1.2), at(0, 1.6, 0.8), LIGHT_STONE, M.Concrete)
		Shapes.Box(arm, "Brick", Vector3.new(2.76, 1, 0.9), at(0, 2.8, 1.5), DARK_STONE, M.Concrete)
		Shapes.Box(arm, "Brick", Vector3.new(2.76, 1, 1.1), at(0, 4, 0.7), LIGHT_STONE, M.Concrete)
		Shapes.Box(arm, "Ledge", Vector3.new(3, 0.4, 2), at(0, 5.3, 1), LIGHT_STONE, M.Concrete)
		for _, x in ipairs({ -1.05, 1.05 }) do
			Shapes.Box(arm, "Merlon", Vector3.new(0.9, 1.2, 1.2), at(x, 6.1, 1), x < 0 and STONE or LIGHT_STONE, M.Concrete)
		end
	end)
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

-- Cờ treo, đuôi nhọn. cframe: giữa mép trên, mặt cờ hướng ra -Z.
local function banner(model, cframe, width, height)
	Shapes.Box(model, "Banner", Vector3.new(width, height, 0.1), cframe * CFrame.new(0, -height / 2, 0), ALLY_CLOTH, M.Fabric)
	for _, side in ipairs({ -1, 1 }) do
		Shapes.Wedge(model, "BannerTip", Vector3.new(0.1, width * 0.45, width / 2),
			cframe * CFrame.new(side * width / 4, -height - width * 0.225, 0)
				* CFrame.Angles(0, side * math.pi / 2, 0) * CFrame.Angles(math.pi, 0, 0), ALLY_CLOTH, M.Fabric)
	end
	Shapes.Cylinder(model, "BannerRod", 0.2, width + 0.4, cframe * CFrame.Angles(0, 0, math.rad(90)), DARK_WOOD, M.Wood)
end

function builders.WoodGate(model)
	for _, x in ipairs({ -1.6, 1.6 }) do
		Shapes.Box(model, "Post", Vector3.new(0.85, 8.6, 0.95), CFrame.new(x, 4.3, 0), WOOD, M.Wood)
		Shapes.Pyramid(model, "PostTip", 0.95, 1, CFrame.new(x, 8.6, 0), LIGHT_WOOD, M.Wood)
		Shapes.Box(model, "PostBand", Vector3.new(0.95, 0.3, 1.05), CFrame.new(x, 5.6, 0), IRON, M.Metal)
	end
	Shapes.Box(model, "Lintel", Vector3.new(4.2, 0.8, 1.2), CFrame.new(0, 7.5, 0), DARK_WOOD, M.Wood)
	Shapes.Box(model, "Door", Vector3.new(2.4, 6.8, 0.5), CFrame.new(0, 3.5, 0), WOOD, M.WoodPlanks)
	for _, z in ipairs({ -0.7, 0.7 }) do
		banner(model, CFrame.new(0, 7.8, z), 1.4, 1.6)
	end
	gateZone(model)
end

function builders.StoneGate(model)
	for _, x in ipairs({ -1.6, 1.6 }) do
		Shapes.Box(model, "Pillar", Vector3.new(0.9, 8, 3.2), CFrame.new(x, 4, 0), STONE, M.Concrete)
		Shapes.Box(model, "PillarFoot", Vector3.new(1, 1, 3.6), CFrame.new(x, 0.5, 0), DARK_STONE, M.Concrete)
		for index, y in ipairs({ 2.2, 4.2, 6.2 }) do
			Shapes.Box(model, "Brick", Vector3.new(0.98, 1, index % 2 == 0 and 3.3 or 2.2), CFrame.new(x, y, 0),
				index % 2 == 0 and LIGHT_STONE or DARK_STONE, M.Concrete)
		end
	end
	Shapes.Box(model, "Arch", Vector3.new(4.1, 1.5, 3.3), CFrame.new(0, 8.1, 0), STONE, M.Concrete)
	Shapes.Box(model, "Cornice", Vector3.new(4.2, 0.4, 3.7), CFrame.new(0, 8.9, 0), LIGHT_STONE, M.Concrete)
	for _, x in ipairs({ -1.4, 0, 1.4 }) do
		for _, z in ipairs({ -1.3, 1.3 }) do
			Shapes.Box(model, "Merlon", Vector3.new(0.85, 1.1, 0.8), CFrame.new(x, 9.6, z), STONE, M.Concrete)
		end
	end
	Shapes.Box(model, "Door", Vector3.new(2.4, 7.2, 0.4), CFrame.new(0, 3.7, 0), IRON, M.DiamondPlate)
	for _, z in ipairs({ -1.75, 1.75 }) do
		banner(model, CFrame.new(0, 8.6, z), 1.4, 2)
	end
	gateZone(model)
end

-- Chòi canh hở bốn chân, giằng chéo, cờ xanh treo trước. Dưới chân có hàng cọc nối với tường hai bên.
function builders.WoodTower(model)
	for _, x in ipairs({ -1.55, 1.55 }) do
		for _, z in ipairs({ -1.55, 1.55 }) do
			Shapes.Box(model, "Leg", Vector3.new(0.75, 9, 0.75), CFrame.new(x, 4.5, z), WOOD, M.Wood)
			Shapes.Box(model, "Boot", Vector3.new(1, 1, 1), CFrame.new(x, 0.5, z), DARK_WOOD, M.Wood)
			Shapes.Box(model, "RailPost", Vector3.new(0.55, 2.2, 0.55), CFrame.new(x * 1.2, 10.1, z * 1.2), WOOD, M.Wood)
		end
	end
	for index = 0, 3 do
		local turn = CFrame.Angles(0, index * math.pi / 2, 0)
		for _, lean in ipairs({ -1, 1 }) do
			Shapes.Box(model, "Brace", Vector3.new(0.35, 4, 0.25), turn * CFrame.new(0, 6.9, -1.6 - lean * 0.06) * CFrame.Angles(0, 0, lean * 0.8), DARK_WOOD, M.Wood)
		end
		Shapes.Box(model, "Beam", Vector3.new(4.2, 0.45, 0.45), turn * CFrame.new(0, 8.5, -1.75), DARK_WOOD, M.Wood)
		Shapes.Box(model, "Rail", Vector3.new(4, 0.3, 0.3), turn * CFrame.new(0, 10.9, -1.86), WOOD, M.Wood)
		Shapes.Box(model, "Rail", Vector3.new(4, 0.3, 0.3), turn * CFrame.new(0, 10, -1.86), WOOD, M.Wood)
	end
	Shapes.Box(model, "Platform", Vector3.new(4.4, 0.4, 4.4), CFrame.new(0, 8.9, 0), WOOD:Lerp(LIGHT_WOOD, 0.3), M.WoodPlanks)
	for _, side in ipairs({ 0, math.pi }) do
		banner(model, CFrame.Angles(0, side, 0) * CFrame.new(0, 9.1, -2.15), 1.4, 2.1)
	end
	towerArcher(model, 9.1)
	wallArms(model, palisadeArm(5.2))
end

-- Phần thân tháp đá vuông: gạch góc so le, khe bắn tên, gờ và lỗ châu mai trên đỉnh.
local function stoneKeep(model, side, height)
	local half = side / 2
	Shapes.Box(model, "Body", Vector3.new(side, height, side), CFrame.new(0, height / 2, 0), STONE, M.Concrete)
	Shapes.Box(model, "Foot", Vector3.new(side + 0.5, 0.9, side + 0.5), CFrame.new(0, 0.45, 0), DARK_STONE, M.Concrete)
	local rows = math.floor((height - 1.2) / 1.5)
	for row = 1, rows do
		local long = row % 2 == 0
		for _, x in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -1, 1 }) do
				Shapes.Box(model, "Quoin", Vector3.new(long and 1.3 or 0.8, 0.95, long and 0.8 or 1.3),
					CFrame.new(x * (half - (long and 0.57 or 0.32)), 0.5 + row * 1.5, z * (half - (long and 0.32 or 0.57))),
					(row + x) % 3 == 0 and DARK_STONE or LIGHT_STONE, M.Concrete)
			end
		end
	end
	local top = side + 0.9
	Shapes.Box(model, "Corbel", Vector3.new(side + 0.45, 0.5, side + 0.45), CFrame.new(0, height - 0.1, 0), DARK_STONE, M.Concrete)
	Shapes.Box(model, "Deck", Vector3.new(top, 0.6, top), CFrame.new(0, height + 0.4, 0), STONE, M.Concrete)
	for index = 0, 3 do
		local turn = CFrame.Angles(0, index * math.pi / 2, 0)
		Shapes.Box(model, "Parapet", Vector3.new(top, 0.6, 0.6), turn * CFrame.new(0, height + 0.9, -top / 2 + 0.3), STONE, M.Concrete)
		local count = math.floor(top / 1.6)
		for slot = 0, count - 1 do
			Shapes.Box(model, "Merlon", Vector3.new(0.9, 0.9, 0.7),
				turn * CFrame.new(-top / 2 + 0.45 + slot * (top - 0.9) / math.max(count - 1, 1) * 0.999, height + 1.6, -top / 2 + 0.33),
				(slot + index) % 2 == 0 and LIGHT_STONE or STONE, M.Concrete)
		end
	end
end

function builders.StoneTower(model)
	stoneKeep(model, 3.5, 10)
	for index = 0, 3 do
		local turn = CFrame.Angles(0, index * math.pi / 2, 0)
		Shapes.Box(model, "SlitFrame", Vector3.new(0.8, 2, 0.2), turn * CFrame.new(0, 6.6, -1.76), LIGHT_STONE, M.Concrete)
		Shapes.Box(model, "Slit", Vector3.new(0.34, 1.5, 0.28), turn * CFrame.new(0, 6.6, -1.76), Color3.fromRGB(38, 36, 40))
		Shapes.Box(model, "Post", Vector3.new(0.36, 3.6, 0.36), turn * CFrame.new(1.45, 12.4, 1.45), DARK_WOOD, M.Wood)
		Shapes.Box(model, "RoofBeam", Vector3.new(3.6, 0.35, 0.35), turn * CFrame.new(0, 14.1, -1.5), DARK_WOOD, M.Wood)
	end
	towerArcher(model, 10.7)
	Shapes.Box(model, "Eave", Vector3.new(4.9, 0.3, 4.9), CFrame.new(0, 14.4, 0), ROOF_BLUE:Lerp(Color3.new(0, 0, 0), 0.2), M.SmoothPlastic)
	Shapes.Pyramid(model, "Roof", 4.7, 4.4, CFrame.new(0, 14.5, 0), ROOF_BLUE, M.SmoothPlastic)
	flag(model, 0, 18.6, 0, ROOF_BLUE)
end

-- Bệ đá với máy bắn đá xoay được. Client quật phần "Arm" quanh trục khi bắn.
function builders.CatapultTower(model)
	stoneKeep(model, 6.6, 5)
	trim(Shapes.Box(model, "Ring", Vector3.new(6.8, 0.35, 6.8), CFrame.new(0, 3.4, 0), DARK_WOOD, M.Wood))
	for index = 0, 3 do
		banner(model, CFrame.Angles(0, index * math.pi / 2, 0) * CFrame.new(0, 4.4, -3.45), 1.6, 1.6)
	end
	local y = 5.7
	local machine = newShooter(model, y)
	for _, side in ipairs({ -1, 1 }) do
		Shapes.Box(machine, "Beam", Vector3.new(0.5, 0.6, 5.6), CFrame.new(side * 1.2, y + 0.4, 0), WOOD, M.Wood)
		Shapes.Box(machine, "Upright", Vector3.new(0.45, 3.2, 0.5), CFrame.new(side * 1.2, y + 2, -0.9), WOOD, M.Wood)
		Shapes.Box(machine, "Strut", Vector3.new(0.35, 3.1, 0.35), CFrame.new(side * 1.2, y + 1.7, 0.2) * CFrame.Angles(-0.65, 0, 0), DARK_WOOD, M.Wood)
		trim(Shapes.Box(machine, "Plate", Vector3.new(0.55, 0.5, 0.6), CFrame.new(side * 1.2, y + 3.3, -0.9), DARK_WOOD, M.Metal))
	end
	for _, z in ipairs({ -2.5, 2.5 }) do
		Shapes.Box(machine, "Cross", Vector3.new(2.8, 0.5, 0.5), CFrame.new(0, y + 0.45, z), DARK_WOOD, M.Wood)
	end
	Shapes.Box(machine, "Stop", Vector3.new(2.8, 0.55, 0.5), CFrame.new(0, y + 3.4, -0.9), DARK_WOOD, M.Wood)
	Shapes.Cylinder(machine, "Rope", 0.8, 1.7, CFrame.new(0, y + 0.9, -0.6) * CFrame.Angles(0, 0, math.rad(90)), LIGHT_WOOD, M.Fabric)
	local arm = Instance.new("Model")
	arm.Name = "Arm"
	local axle = Shapes.Cylinder(arm, "Axle", 0.4, 2.6, CFrame.new(0, y + 0.9, -0.6) * CFrame.Angles(0, 0, math.rad(90)), IRON, M.Metal)
	arm.PrimaryPart = axle
	Shapes.Box(arm, "Lever", Vector3.new(0.42, 0.42, 3.6), CFrame.new(0, y + 1.1, 1.1), WOOD, M.Wood)
	Shapes.Cylinder(arm, "Bowl", 1.5, 0.4, CFrame.new(0, y + 1.3, 3), DARK_WOOD, M.Wood)
	Shapes.Ball(arm, "Ammo", 1.15, CFrame.new(0, y + 1.8, 3), DARK_STONE, M.Slate)
	arm.Parent = machine
	for _, spot in ipairs({ { -2.3, -2.2 }, { -2.4, 1.2 }, { 2.4, 2.1 } }) do
		Shapes.Ball(model, "Pile", 1, CFrame.new(spot[1], y + 0.5, spot[2]), DARK_STONE, M.Slate)
	end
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

-- cloth: màu đội; hood: mũ trùm của cung thủ.
local PALETTES = {
	Ally = {
		cloth = ALLY_CLOTH, accent = Color3.fromRGB(236, 230, 214), leather = LEATHER,
		metal = STEEL, trim = GOLD, horse = Color3.fromRGB(134, 84, 52), hood = HOOD_GREEN, skin = SKIN,
		shirt = Color3.fromRGB(196, 168, 124), vest = Color3.fromRGB(112, 74, 46),
	},
	Enemy = {
		cloth = Color3.fromRGB(186, 40, 38), accent = Color3.fromRGB(52, 46, 48), leather = Color3.fromRGB(78, 56, 46),
		metal = Color3.fromRGB(96, 98, 106), trim = Color3.fromRGB(222, 128, 50), horse = Color3.fromRGB(62, 48, 44),
		hood = Color3.fromRGB(132, 30, 32), skin = Color3.fromRGB(222, 178, 140),
		shirt = Color3.fromRGB(150, 120, 96), vest = Color3.fromRGB(70, 48, 40),
	},
}
local DARK = Color3.fromRGB(30, 28, 32)
local GIANT_SKIN = Color3.fromRGB(150, 168, 118)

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
	function kit.wedge(name, x, y, z, cframe, color, material)
		return Shapes.Wedge(model, name, Vector3.new(x, y, z) * s, cframe, color, material)
	end
	function kit.head(height, cframe, color, faceless)
		return Shapes.Head(model, "Head", height * s, cframe, color, faceless)
	end
	return kit
end

local FORWARD = CFrame.Angles(math.rad(90), 0, 0) -- đặt trụ đứng nằm dọc theo hướng nhìn

local heads = {}

-- Nông dân: mũ rơm rộng vành.
function heads.StrawHat(k, head)
	attach(head, k.cyl("HatBrim", 2.3, 0.14, k.at(0, 4.86, 0), THATCH, M.Fabric))
	attach(head, k.cyl("HatBand", 1.36, 0.22, k.at(0, 5, 0), DARK_WOOD, M.Fabric))
	attach(head, k.egg("HatTop", 1.36, 1, 1.36, k.at(0, 5.08, 0), THATCH, M.Fabric))
end

-- Lính giáo: mũ sắt vành tròn, đai màu đội.
function heads.Kettle(k, head, p)
	attach(head, k.cyl("HelmetBrim", 1.95, 0.14, k.at(0, 4.82, 0), p.metal, M.Metal))
	attach(head, k.cyl("HelmetBand", 1.46, 0.26, k.at(0, 4.96, 0), p.cloth, M.Fabric))
	attach(head, k.egg("Helmet", 1.42, 1.1, 1.42, k.at(0, 5.06, 0), p.metal, M.Metal))
	attach(head, k.ball("HelmetKnob", 0.24, k.at(0, 5.62, 0), p.metal, M.Metal))
end

-- Hiệp sĩ: mũ trụ kín mặt, khe nhìn và chùm lông.
function heads.Visor(k, head, p, elite)
	attach(head, k.cyl("Helmet", 1.42, 1.2, k.at(0, 4.5, 0), p.metal, M.Metal))
	attach(head, k.egg("HelmetTop", 1.42, 0.95, 1.42, k.at(0, 5.1, 0), p.metal, M.Metal))
	attach(head, k.box("Visor", 1.02, 0.2, 0.2, k.at(0, 4.72, -0.66), DARK))
	for x = -1, 1 do
		attach(head, k.box("Breath", 0.1, 0.42, 0.14, k.at(x * 0.26, 4.28, -0.68), DARK))
	end
	attach(head, k.cyl("HelmetBand", 1.5, 0.14, k.at(0, 4.96, 0), elite and p.trim or p.metal, M.Metal))
	local plume = elite and p.trim or p.cloth
	attach(head, k.egg("Plume", 0.36, 0.8, 0.9, k.at(0, 5.75, 0.05), plume, M.Fabric))
	attach(head, k.egg("Plume", 0.34, 0.95, 0.7, k.at(0, 5.5, 0.55), plume, M.Fabric))
end

-- Cung thủ: mũ trùm và khăn choàng vai.
function heads.Hood(k, head, p, elite)
	attach(head, k.egg("Hood", 1.6, 1.62, 1.55, k.at(0, 4.55, 0.24), p.hood, M.Fabric))
	attach(head, k.egg("HoodTip", 0.7, 0.6, 0.9, k.at(0, 4.95, 0.75), p.hood, M.Fabric))
	attach(head, k.egg("Cowl", 2, 0.75, 1.5, k.at(0, 3.82, 0.05), p.hood, M.Fabric))
	if elite then
		attach(head, k.egg("Feather", 0.14, 1.1, 0.4, k.at(0.7, 5.1, 0.3) * CFrame.Angles(0.5, 0, 0), p.trim, M.Fabric))
	end
end

function heads.Crown(k, head, p)
	attach(head, k.egg("Hair", 1.42, 1.1, 1.36, k.at(0, 4.72, 0.16), Color3.fromRGB(96, 62, 38)))
	attach(head, k.cyl("Crown", 1.46, 0.36, k.at(0, 5, 0), p.trim, M.Metal))
	for index = 0, 4 do
		local turn = CFrame.Angles(0, index * math.pi * 2 / 5, 0)
		attach(head, k.ball("CrownJewel", 0.3, k.at(0, 5.28, 0) * turn * CFrame.new(0, 0, -0.75), p.trim, M.Metal))
	end
end

-- Khổng lồ: mặt dữ, mắt đỏ, nanh và sừng.
function heads.Horns(k, head, p)
	attach(head, k.cyl("Cap", 1.36, 0.4, k.at(0, 5, 0), p.metal, M.Metal))
	attach(head, k.egg("CapTop", 1.36, 0.7, 1.36, k.at(0, 5.15, 0), p.metal, M.Metal))
	attach(head, k.box("Jaw", 0.9, 0.34, 0.3, k.at(0, 4.08, -0.58), GIANT_SKIN))
	attach(head, k.egg("Nose", 0.3, 0.3, 0.36, k.at(0, 4.44, -0.68), GIANT_SKIN))
	for _, side in ipairs({ -1, 1 }) do
		attach(head, k.ball("Eye", 0.2, k.at(side * 0.27, 4.62, -0.58), Color3.fromRGB(255, 70, 40), M.Neon))
		attach(head, k.box("Brow", 0.44, 0.14, 0.2, k.at(side * 0.27, 4.78, -0.62) * CFrame.Angles(0, 0, side * 0.4), DARK))
		attach(head, k.box("Tusk", 0.12, 0.34, 0.12, k.at(side * 0.3, 4.32, -0.74), Color3.fromRGB(240, 232, 210)))
		attach(head, k.cyl("Horn", 0.36, 0.8, k.at(side * 0.95, 5.15, 0) * CFrame.Angles(0, 0, -side * 1.1), Color3.fromRGB(226, 212, 180)))
		attach(head, k.cyl("HornTip", 0.22, 0.7, k.at(side * 1.36, 5.6, 0) * CFrame.Angles(0, 0, -side * 0.25), Color3.fromRGB(226, 212, 180)))
	end
end

-- Trang phục: màu tay áo, màu chân và các chi tiết trên thân.
local outfits = {}

function outfits.peasant(k, torso, p)
	attach(torso, k.box("Sash", 0.5, 2.15, 1.06, k.at(0, 2.95, 0) * CFrame.Angles(0, 0, 0.68), p.cloth, M.Fabric))
	attach(torso, k.box("Belt", 1.72, 0.34, 1.02, k.at(0, 2.12, 0), p.cloth, M.Fabric))
	attach(torso, k.box("SashEnd", 0.36, 0.8, 0.12, k.at(-0.5, 1.7, -0.5), p.cloth, M.Fabric))
	return { color = p.vest, sleeve = p.shirt, leg = p.vest, boot = DARK_WOOD }
end

function outfits.soldier(k, torso, p, elite)
	attach(torso, k.box("Breastplate", 1.74, 1.4, 1.08, k.at(0, 3.14, 0), p.metal, M.Metal))
	attach(torso, k.box("Ridge", 0.16, 1.2, 0.1, k.at(0, 3.1, -0.57), elite and p.trim or p.metal, M.Metal))
	attach(torso, k.box("Belt", 1.76, 0.22, 1.1, k.at(0, 2.36, 0), p.leather))
	attach(torso, k.box("Skirt", 1.74, 0.62, 1.06, k.at(0, 1.96, 0), p.cloth, M.Fabric))
	return { color = p.cloth, sleeve = p.cloth, leg = p.metal, boot = p.metal, metalLegs = true, shoulder = elite and p.trim }
end

function outfits.knight(k, torso, p, elite)
	attach(torso, k.box("Breastplate", 1.76, 1.4, 1.1, k.at(0, 3.14, 0), p.metal, M.Metal))
	attach(torso, k.box("Tabard", 0.5, 1.9, 1.16, k.at(0, 2.75, 0), p.cloth, M.Fabric))
	attach(torso, k.box("Belt", 1.8, 0.24, 1.14, k.at(0, 2.34, 0), elite and p.trim or p.leather, elite and M.Metal or M.Fabric))
	for _, side in ipairs({ -1, 1 }) do
		attach(torso, k.box("Tasset", 0.78, 0.6, 1.1, k.at(side * 0.46, 1.94, 0), p.metal, M.Metal))
	end
	return { color = p.metal, sleeve = p.metal, leg = p.metal, boot = p.metal, metalLegs = true, shoulder = elite and p.trim or p.metal, gloves = p.metal }
end

function outfits.ranger(k, torso, p, elite)
	attach(torso, k.box("Strap", 0.26, 2.2, 1.04, k.at(0, 2.95, 0) * CFrame.Angles(0, 0, -0.68), DARK_WOOD))
	attach(torso, k.box("Belt", 1.72, 0.26, 1.02, k.at(0, 2.3, 0), DARK_WOOD))
	attach(torso, k.box("Buckle", 0.34, 0.3, 0.1, k.at(0, 2.3, -0.54), p.trim, M.Metal))
	attach(torso, k.box("Skirt", 1.7, 0.4, 1, k.at(0, 1.98, 0), p.cloth, M.Fabric))
	attach(torso, k.cyl("Quiver", 0.56, 1.6, k.at(0.35, 3.3, 0.78) * CFrame.Angles(0, 0, -0.35), DARK_WOOD))
	for x = -1, 1 do
		attach(torso, k.box("Fletching", 0.12, 0.5, 0.2, k.at(0.66 + x * 0.14, 4.25, 0.78), x == 0 and p.accent or p.cloth))
	end
	return { color = p.leather, sleeve = p.leather, leg = p.vest, boot = DARK_WOOD, shoulder = elite and p.trim }
end

function outfits.giant(k, torso, p)
	attach(torso, k.egg("Belly", 2.1, 2, 1.7, k.at(0, 2.7, -0.2), GIANT_SKIN))
	attach(torso, k.box("Strap", 0.3, 2.3, 1.3, k.at(0, 3, 0) * CFrame.Angles(0, 0, 0.7), p.leather))
	attach(torso, k.box("Belt", 1.9, 0.34, 1.5, k.at(0, 2.05, -0.05), p.leather))
	attach(torso, k.ball("Skull", 0.5, k.at(0, 2.1, -0.95), Color3.fromRGB(236, 228, 206)))
	attach(torso, k.box("Loincloth", 1.8, 0.8, 1.2, k.at(0, 1.7, 0), p.cloth, M.Fabric))
	attach(torso, k.egg("Pauldron", 1.2, 0.9, 1.3, k.at(1.25, 3.85, 0), p.metal, M.Metal))
	for index = -1, 1 do
		attach(torso, k.cyl("Spike", 0.2, 0.6, k.at(1.25 + index * 0.35, 4.4, 0) * CFrame.Angles(0, 0, -index * 0.4), p.trim, M.Metal))
	end
	return { color = GIANT_SKIN, sleeve = GIANT_SKIN, leg = GIANT_SKIN, boot = p.leather, gloves = GIANT_SKIN }
end

local weapons = {}
local HAND = 1.22 -- khoảng cách từ tâm người tới bàn tay

-- Mọi vũ khí dựng thẳng đứng, gắn vào chuôi "Grip" xoay quanh bàn tay (khớp WeaponJoint do client điều khiển).
-- "TrailBase" và "TrailTip" đánh dấu hai đầu vệt sáng khi vung.
local function marker(k, grip, name, cframe)
	local part = attach(grip, k.box(name, 0.1, 0.1, 0.1, cframe, STEEL))
	part.Transparency = 1
	part.CastShadow = false
end

local function newGrip(k, hand, x, length, color)
	return attach(hand, k.cyl("Grip", 0.2, length, k.at(x, 2.2, -0.4), color, M.Wood), "WeaponJoint", k.at(x, 2.2, -0.4))
end

function weapons.Sword(k, hand, _, p, elite)
	local long = elite and 3.3 or 2.8
	local grip = newGrip(k, hand, HAND, 0.7, DARK_WOOD)
	attach(grip, k.box("Guard", 0.95, 0.18, 0.26, k.at(HAND, 2.6, -0.4), elite and p.trim or p.metal, M.Metal))
	attach(grip, k.ball("Pommel", 0.3, k.at(HAND, 1.8, -0.4), elite and p.trim or p.metal, M.Metal))
	attach(grip, k.box("Blade", 0.34, long, 0.12, k.at(HAND, 2.65 + long / 2, -0.4), STEEL, M.Metal))
	attach(grip, k.box("BladeTip", 0.24, 0.24, 0.11, k.at(HAND, 2.65 + long, -0.4) * CFrame.Angles(0, 0, math.rad(45)), STEEL, M.Metal))
	marker(k, grip, "TrailBase", k.at(HAND, 3.2, -0.4))
	marker(k, grip, "TrailTip", k.at(HAND, 2.7 + long, -0.4))
end

local function shaft(k, hand, length, color)
	local grip = newGrip(k, hand, HAND, 1, color)
	attach(grip, k.cyl("Shaft", 0.18, length, k.at(HAND, 0.15 + length / 2, -0.4), color, M.Wood))
	return grip
end

local function spearHead(k, grip, y, p, elite)
	attach(grip, k.cyl("Collar", 0.28, 0.3, k.at(HAND, y, -0.4), elite and p.trim or p.metal, M.Metal))
	attach(grip, k.egg("SpearTip", 0.5, 1.4, 0.16, k.at(HAND, y + 0.65, -0.4), STEEL, M.Metal))
	marker(k, grip, "TrailBase", k.at(HAND, y - 0.6, -0.4))
	marker(k, grip, "TrailTip", k.at(HAND, y + 1.3, -0.4))
end

function weapons.Spear(k, hand, _, p, elite)
	local grip = shaft(k, hand, 5.9, DARK_WOOD)
	spearHead(k, grip, 6.1, p, elite)
	if elite then
		attach(grip, k.box("HalberdBlade", 0.95, 0.95, 0.1, k.at(HAND - 0.5, 5.9, -0.4) * CFrame.Angles(0, 0, math.rad(45)), STEEL, M.Metal))
		attach(grip, k.box("HalberdHook", 0.5, 0.2, 0.1, k.at(HAND + 0.35, 5.9, -0.4), STEEL, M.Metal))
	end
end

-- Thương kỵ binh có cờ đuôi nheo.
function weapons.Lance(k, hand, _, p, elite)
	local grip = shaft(k, hand, 6.6, DARK_WOOD)
	spearHead(k, grip, 6.8, p, elite)
	attach(grip, k.box("Pennon", 0.08, 0.95, 1.5, k.at(HAND, 5.9, 0.45), p.cloth, M.Fabric))
	attach(grip, k.wedge("PennonTail", 0.08, 0.95, 0.9, k.at(HAND, 5.9, 1.65) * CFrame.Angles(0, math.pi, 0), p.cloth, M.Fabric))
end

function weapons.Pitchfork(k, hand, _, p, elite)
	local grip = shaft(k, hand, 4.9, WOOD)
	if elite then
		attach(grip, k.box("AxeHead", 1, 0.9, 0.14, k.at(HAND - 0.45, 4.7, -0.4), STEEL, M.Metal))
	else
		attach(grip, k.box("ForkBar", 1.05, 0.14, 0.14, k.at(HAND, 5.05, -0.4), p.metal, M.Metal))
		for x = -1, 1 do
			attach(grip, k.box("Tine", 0.12, 1, 0.12, k.at(HAND + x * 0.46, 5.5, -0.4), p.metal, M.Metal))
		end
	end
	marker(k, grip, "TrailBase", k.at(HAND, 4.6, -0.4))
	marker(k, grip, "TrailTip", k.at(HAND, 5.9, -0.4))
end

-- Cung cầm tay trái, dựng đứng, bụng cung quay về phía trước.
function weapons.Bow(k, _, off, p, elite)
	local x, color = -HAND, elite and p.trim or WOOD
	local grip = attach(off, k.box("Grip", 0.22, 0.8, 0.26, k.at(x, 2.2, -0.45), DARK_WOOD), "WeaponJoint", k.at(x, 2.2, -0.45))
	for _, side in ipairs({ -1, 1 }) do
		attach(grip, k.box("BowLimb", 0.18, 1, 0.24, k.at(x, 2.2 + side * 0.85, -0.37) * CFrame.Angles(side * 0.18, 0, 0), color, M.Wood))
		attach(grip, k.box("BowLimb", 0.16, 1, 0.18, k.at(x, 2.2 + side * 1.72, -0.06) * CFrame.Angles(side * 0.55, 0, 0), color, M.Wood))
	end
	attach(grip, k.cyl("BowString", 0.05, 4.2, k.at(x, 2.2, 0.2), Color3.fromRGB(240, 236, 224)))
	-- Mũi tên đặt sẵn, client chỉ hiện lúc giương cung.
	local arrow = attach(grip, k.cyl("Nocked", 0.1, 2.2, k.at(x, 2.2, -0.7) * FORWARD, LIGHT_WOOD, M.Wood))
	arrow.Transparency = 1
end

function weapons.Club(k, hand, _, p)
	local grip = newGrip(k, hand, HAND, 1.4, DARK_WOOD)
	attach(grip, k.cyl("ClubNeck", 0.5, 1.6, k.at(HAND, 3.4, -0.4), WOOD, M.Wood))
	attach(grip, k.egg("ClubHead", 1.3, 2.6, 1.3, k.at(HAND, 5, -0.4), WOOD, M.Wood))
	for index = 0, 5 do
		local turn = CFrame.Angles(0, index * math.pi / 3, 0)
		attach(grip, k.cyl("ClubSpike", 0.22, 0.6, k.at(HAND, 4.7 + index % 2 * 0.7, -0.4) * turn * CFrame.new(0, 0, -0.7 * k.scale) * FORWARD, p.metal, M.Metal))
	end
	marker(k, grip, "TrailBase", k.at(HAND, 3.6, -0.4))
	marker(k, grip, "TrailTip", k.at(HAND, 6.2, -0.4))
end

-- Khiên hình giọt nước: nửa trên vuông, nửa dưới vát nhọn, viền kim loại và hoa văn vàng.
local function heaterShield(k, torso, p, elite)
	local face = k.at(-1.05, 2.75, -1) * CFrame.Angles(0, 0.2, 0)
	local function plate(name, grow, depth, color, material)
		attach(torso, k.box(name, 1.6 + grow, 1.3 + grow * 0.5, 0.16, face * CFrame.new(0, 0.55 * k.scale, -depth * k.scale), color, material))
		for _, side in ipairs({ -1, 1 }) do
			attach(torso, k.wedge(name, 0.16, 1.2 + grow * 0.6, 0.8 + grow / 2,
				face * CFrame.new(side * (0.4 + grow / 4) * k.scale, (-0.7 - grow * 0.1) * k.scale, -depth * k.scale)
					* CFrame.Angles(0, side * math.pi / 2, 0) * CFrame.Angles(math.pi, 0, 0), color, material))
		end
	end
	plate("ShieldRim", 0.26, 0, elite and p.trim or p.metal, M.Metal)
	plate("Shield", 0, 0.1, p.cloth, M.SmoothPlastic)
	local front = -0.22 * k.scale
	attach(torso, k.box("Emblem", 0.18, 1.3, 0.08, face * CFrame.new(0, 0.1 * k.scale, front), p.trim, M.Metal))
	attach(torso, k.box("Emblem", 0.75, 0.16, 0.08, face * CFrame.new(0, 0.05 * k.scale, front), p.trim, M.Metal))
	attach(torso, k.egg("Emblem", 0.36, 0.6, 0.12, face * CFrame.new(0, 0.62 * k.scale, front), p.trim, M.Metal))
	for _, side in ipairs({ -1, 1 }) do
		attach(torso, k.egg("Emblem", 0.22, 0.5, 0.12, face * CFrame.new(side * 0.3 * k.scale, 0.42 * k.scale, front) * CFrame.Angles(0, 0, -side * 0.5), p.trim, M.Metal))
	end
end

local function buildHuman(model, config, palette, s, base, anchor, riding)
	local k = bodyKit(model, base, s)
	k.scale = s
	local look, elite = config.look, config.elite
	local giant = look.outfit == "giant"
	local torso = attach(anchor, k.box(riding and "Rider" or "Torso", 1.66, 1.95, 0.96, k.at(0, 2.88, 0), palette.cloth),
		riding and "RiderJoint" or "BodyJoint", k.at(0, 0.1, 0))
	local dress = outfits[look.outfit](k, torso, palette, elite)
	torso.Color = dress.color
	if dress.metalLegs and look.outfit == "knight" then
		torso.Material = M.Metal
	end

	local head = attach(torso, k.head(1.02, k.at(0, 4.42, 0), giant and GIANT_SKIN or palette.skin, giant), "Neck", k.at(0, 3.9, 0))
	heads[look.head](k, head, palette, elite)

	local arms = {}
	local metalArms = look.outfit == "knight"
	for name, side in pairs({ RightArm = 1, LeftArm = -1 }) do
		local x = side * HAND
		local arm = attach(torso, k.box(name, 0.76, 1.4, 0.84, k.at(x, 3.1, 0), dress.sleeve, metalArms and M.Metal or M.SmoothPlastic),
			name .. "Joint", k.at(x, 3.6, 0))
		attach(arm, k.box("Hand", 0.7, 0.6, 0.78, k.at(x, 2.15, 0), dress.gloves or palette.skin, metalArms and M.Metal or M.SmoothPlastic))
		if dress.shoulder then
			attach(arm, k.egg("Shoulder", 1, 0.85, 1.12, k.at(x + side * 0.04, 3.7, 0), dress.shoulder, M.Metal))
		end
		arms[name] = arm
	end
	for name, side in pairs({ RightLeg = 1, LeftLeg = -1 }) do
		local cframe = k.at(side * 0.43, 1.05, 0)
		local pivot = k.at(side * 0.43, 1.9, 0)
		if riding then -- hai chân quặp hai bên lưng ngựa
			cframe = k.at(side * 1.2, 1.35, -0.35) * CFrame.Angles(math.rad(25), 0, 0)
			pivot = cframe
		end
		local material = dress.metalLegs and M.Metal or M.SmoothPlastic
		local leg = attach(torso, k.box(name, 0.8, 1.8, 0.88, cframe, dress.leg, material),
			riding and "Rider" .. name or name .. "Joint", pivot)
		attach(leg, k.box("Boot", 0.86, 0.6, 1.12, cframe * CFrame.new(0, -0.72 * s, -0.1 * s), dress.boot, material))
		if dress.metalLegs then
			attach(leg, k.egg("Knee", 0.6, 0.5, 0.4, cframe * CFrame.new(0, 0.15 * s, -0.42 * s), palette.metal, M.Metal))
		end
	end

	weapons[look.weapon](k, arms.RightArm, arms.LeftArm, palette, elite)
	if look.shield then
		heaterShield(k, torso, palette, elite or look.head == "Crown")
	end
	if look.cape or (elite and not config.ranged) then
		attach(torso, k.box("Cape", 1.7, 2.6, 0.14, k.at(0, 2.6, 0.78) * CFrame.Angles(math.rad(-9), 0, 0),
			look.cape and Color3.fromRGB(176, 40, 48) or palette.cloth, M.Fabric))
	end
end

local function buildHorse(model, config, palette)
	local k = bodyKit(model, CFrame.new(), 1)
	local coat = palette.horse
	local dark = coat:Lerp(Color3.fromRGB(30, 24, 22), 0.6)
	local body = attach(model.PrimaryPart, k.box("Torso", 1.8, 1.8, 4.6, k.at(0, 3.1, 0), coat), "BodyJoint", k.at(0, 0.1, 0))
	local neck = k.at(0, 4.5, -2.35) * CFrame.Angles(math.rad(-28), 0, 0)
	attach(body, k.box("HorseNeck", 1, 2.3, 1.25, neck, coat))
	attach(body, k.box("Mane", 0.32, 2.5, 0.5, neck * CFrame.new(0, 0.15, 0.75), dark, M.Fabric))
	local face = k.at(0, 5.5, -3.35) * CFrame.Angles(math.rad(-22), 0, 0)
	attach(body, k.box("HorseHead", 0.92, 1, 1.6, face, coat))
	attach(body, k.box("Muzzle", 0.78, 0.74, 0.8, face * CFrame.new(0, -0.1, -1.1), dark))
	for _, side in ipairs({ -1, 1 }) do
		attach(body, k.wedge("Ear", 0.24, 0.5, 0.3, face * CFrame.new(side * 0.3, 0.7, 0.5), coat))
		attach(body, k.ball("HorseEye", 0.2, face * CFrame.new(side * 0.45, 0.18, -0.15), DARK))
		attach(body, k.box("Bridle", 0.06, 0.12, 1.5, face * CFrame.new(side * 0.48, -0.12, -0.4), DARK_WOOD))
	end
	attach(body, k.box("Tail", 0.4, 1.9, 0.45, k.at(0, 3, 2.5) * CFrame.Angles(math.rad(-16), 0, 0), dark, M.Fabric))
	-- Áo phủ ngựa màu đội, viền vàng.
	attach(body, k.box("Caparison", 2.02, 1.85, 4.72, k.at(0, 2.98, 0), palette.cloth, M.Fabric))
	attach(body, k.box("CaparisonTrim", 2.08, 0.2, 4.78, k.at(0, 2.12, 0), palette.trim, M.Fabric))
	attach(body, k.box("Saddle", 1.5, 0.5, 1.7, k.at(0, 4.05, 0.15), palette.leather))
	if config.elite then
		attach(body, k.box("HorseArmor", 1, 0.5, 1.3, face * CFrame.new(0, 0.42, -0.25), palette.metal, M.Metal))
		attach(body, k.box("NeckArmor", 1.1, 1.2, 1.35, neck * CFrame.new(0, -0.3, -0.05), palette.metal, M.Metal))
	end
	local legs = {
		{ "RightLegJoint", 0.55, -1.7 }, { "LeftLegJoint", -0.55, -1.7 },
		{ "LeftBackLegJoint", 0.55, 1.7 }, { "RightBackLegJoint", -0.55, 1.7 },
	}
	for _, leg in ipairs(legs) do
		local part = attach(body, k.box("HorseLeg", 0.62, 2.2, 0.7, k.at(leg[2], 1.25, leg[3]), coat), leg[1], k.at(leg[2], 2.3, leg[3]))
		attach(part, k.box("Hoof", 0.72, 0.45, 0.82, k.at(leg[2], 0.22, leg[3]), dark))
	end
	buildHuman(model, config, palette, 1, CFrame.new(0, 2.1, 0.1), body, true)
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
		model:SetAttribute("Height", 8.4)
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
			-- Xe công thành và trùm chỉ có bên địch, chỉ huy chỉ có bên ta.
			local skip = (team == "Ally" and (config.siege or config.boss)) or (team == "Enemy" and typeName == "Commander")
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
