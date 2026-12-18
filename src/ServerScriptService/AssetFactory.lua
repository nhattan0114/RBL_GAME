-- Sinh prefab (Model) cho công trình và lính vào ReplicatedStorage.Assets.
-- Nếu trong Assets.Buildings / Assets.Units đã có Model trùng tên (do bạn tự làm) thì giữ nguyên.
-- Quy ước: PrimaryPart "Root" nằm ở tâm, sát mặt đất.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UnitConfig = require(ReplicatedStorage.Configs.UnitConfig)

local AssetFactory = {}

local STONE = Color3.fromRGB(150, 146, 140)
local DARK_STONE = Color3.fromRGB(112, 108, 104)
local WOOD = Color3.fromRGB(120, 84, 52)
local DARK_WOOD = Color3.fromRGB(84, 58, 38)

local TRIM_COLORS = {
	Color3.fromRGB(140, 110, 80),
	Color3.fromRGB(190, 195, 205),
	Color3.fromRGB(245, 195, 70),
}

local function rgb(values)
	return Color3.fromRGB(values[1], values[2], values[3])
end

local function newPart(parent, name, size, cframe, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanTouch = false
	part.Parent = parent
	return part
end

local function newModel(name)
	local model = Instance.new("Model")
	model.Name = name
	local root = newPart(model, "Root", Vector3.new(1, 0.2, 1), CFrame.new(0, 0.1, 0), STONE)
	root.Transparency = 1
	root.CanCollide = false
	root.CanQuery = false
	root.Anchored = true
	model.PrimaryPart = root
	return model
end

---------------------------------------------------------------- Công trình

local builders = {}

-- add(name, size, vị trí, màu, vật liệu) -> part đã neo
local function adder(model)
	return function(name, size, position, color, material)
		local part = newPart(model, name, size, CFrame.new(position), color, material)
		part.Anchored = true
		return part
	end
end

local function trim(part)
	part:SetAttribute("Trim", true)
	return part
end

function builders.Wall(model)
	local add = adder(model)
	add("Base", Vector3.new(4, 7, 4), Vector3.new(0, 3.5, 0), STONE, Enum.Material.Brick)
	trim(add("Band", Vector3.new(4.1, 0.6, 4.1), Vector3.new(0, 6, 0), STONE, Enum.Material.Metal))
	for _, x in ipairs({ -1.4, 1.4 }) do
		for _, z in ipairs({ -1.4, 1.4 }) do
			add("Merlon", Vector3.new(1.2, 1.2, 1.2), Vector3.new(x, 7.6, z), DARK_STONE, Enum.Material.Brick)
		end
	end
end

-- Cổng không va chạm vật lý để quân ta đi xuyên; địch bị chặn bởi lưới ở server
-- và bởi nhãn "Gate" trong PathfindingService.
function builders.Gate(model)
	local add = adder(model)
	local parts = {
		add("PillarL", Vector3.new(0.8, 8, 4), Vector3.new(-1.6, 4, 0), DARK_STONE, Enum.Material.Brick),
		add("PillarR", Vector3.new(0.8, 8, 4), Vector3.new(1.6, 4, 0), DARK_STONE, Enum.Material.Brick),
		trim(add("Arch", Vector3.new(4.1, 1.4, 4.1), Vector3.new(0, 7.8, 0), DARK_STONE, Enum.Material.Metal)),
		add("Door", Vector3.new(2.4, 7, 0.6), Vector3.new(0, 3.5, 0), WOOD, Enum.Material.Wood),
	}
	for _, part in ipairs(parts) do
		part.CanCollide = false
	end
	local zone = add("GateZone", Vector3.new(4, 7, 4), Vector3.new(0, 3.6, 0), WOOD)
	zone.Transparency = 1
	zone.CanCollide = false
	zone.CanQuery = false
	local modifier = Instance.new("PathfindingModifier")
	modifier.Label = "Gate"
	modifier.Parent = zone
end

function builders.ArrowTower(model)
	local add = adder(model)
	add("Base", Vector3.new(3.8, 10, 3.8), Vector3.new(0, 5, 0), STONE, Enum.Material.Brick)
	trim(add("Platform", Vector3.new(4.6, 0.8, 4.6), Vector3.new(0, 10.4, 0), WOOD, Enum.Material.Metal))
	for _, x in ipairs({ -1.9, 1.9 }) do
		for _, z in ipairs({ -1.9, 1.9 }) do
			add("Post", Vector3.new(0.4, 4, 0.4), Vector3.new(x, 12.6, z), DARK_WOOD, Enum.Material.Wood)
		end
	end
	add("Roof", Vector3.new(5, 0.6, 5), Vector3.new(0, 14.8, 0), Color3.fromRGB(150, 60, 45), Enum.Material.Slate)
	add("Turret", Vector3.new(0.6, 0.6, 3), Vector3.new(0, 12, 0), DARK_WOOD, Enum.Material.Wood)
end

function builders.MageTower(model)
	local add = adder(model)
	add("Base", Vector3.new(3.6, 9, 3.6), Vector3.new(0, 4.5, 0), Color3.fromRGB(96, 84, 128), Enum.Material.Slate)
	trim(add("Ring", Vector3.new(4.4, 0.8, 4.4), Vector3.new(0, 9.4, 0), DARK_STONE, Enum.Material.Metal))
	local orb = add("Turret", Vector3.new(2.4, 2.4, 2.4), Vector3.new(0, 12, 0),
		Color3.fromRGB(150, 90, 255), Enum.Material.Neon)
	orb.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(160, 110, 255)
	light.Range = 14
	light.Parent = orb
end

function builders.TarPit(model)
	local add = adder(model)
	local rim = trim(add("Rim", Vector3.new(4, 0.24, 4), Vector3.new(0, 0.14, 0), DARK_WOOD, Enum.Material.Wood))
	local tar = add("Tar", Vector3.new(3.4, 0.3, 3.4), Vector3.new(0, 0.2, 0),
		Color3.fromRGB(22, 18, 16), Enum.Material.Glass)
	rim.CanCollide = false
	tar.CanCollide = false
end

function builders.House(model)
	local add = adder(model)
	add("Base", Vector3.new(6.6, 5, 6.6), Vector3.new(0, 2.5, 0), Color3.fromRGB(214, 190, 150), Enum.Material.Plaster)
	trim(add("Beam", Vector3.new(6.8, 0.5, 6.8), Vector3.new(0, 5, 0), DARK_WOOD, Enum.Material.Wood))
	add("RoofLow", Vector3.new(7.6, 1.2, 7.6), Vector3.new(0, 5.8, 0), Color3.fromRGB(160, 74, 50), Enum.Material.Slate)
	add("RoofMid", Vector3.new(5.4, 1.2, 5.4), Vector3.new(0, 7, 0), Color3.fromRGB(160, 74, 50), Enum.Material.Slate)
	add("RoofTop", Vector3.new(3, 1.2, 3), Vector3.new(0, 8.2, 0), Color3.fromRGB(160, 74, 50), Enum.Material.Slate)
	add("Door", Vector3.new(1.6, 3, 0.3), Vector3.new(0, 1.5, -3.4), DARK_WOOD, Enum.Material.Wood)
	add("Chimney", Vector3.new(1, 3, 1), Vector3.new(2, 8, 2), DARK_STONE, Enum.Material.Brick)
end

function builders.Barracks(model)
	local add = adder(model)
	add("Base", Vector3.new(7.4, 5.5, 7.4), Vector3.new(0, 2.75, 0), DARK_STONE, Enum.Material.Brick)
	trim(add("Beam", Vector3.new(7.8, 0.6, 7.8), Vector3.new(0, 5.6, 0), DARK_WOOD, Enum.Material.Metal))
	add("Roof", Vector3.new(6, 1.4, 8), Vector3.new(0, 6.6, 0), Color3.fromRGB(48, 80, 150), Enum.Material.Slate)
	add("Door", Vector3.new(2.6, 4, 0.3), Vector3.new(0, 2, -3.8), WOOD, Enum.Material.Wood)
	add("Pole", Vector3.new(0.4, 7, 0.4), Vector3.new(3, 9, 3), DARK_WOOD, Enum.Material.Wood)
	add("Flag", Vector3.new(0.2, 2, 3), Vector3.new(3, 11, 1.3), Color3.fromRGB(60, 110, 200), Enum.Material.Fabric)
end

function AssetFactory.ApplyLevel(model, level)
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") and part:GetAttribute("Trim") then
			part.Color = TRIM_COLORS[level] or TRIM_COLORS[#TRIM_COLORS]
		end
	end
end

---------------------------------------------------------------- Lính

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

local function limb(model, name, size, position, color, material)
	local part = newPart(model, name, size, CFrame.new(position), color, material)
	part.CanCollide = false
	part.CanQuery = false
	part.Massless = true
	return part
end

local function buildWeapon(model, arm, kind, handPosition, s)
	local steel = Color3.fromRGB(200, 205, 212)
	local function attach(name, size, offset, color, material)
		local part = limb(model, name, size * s, handPosition + offset * s, color, material)
		joint(arm, part, name .. "Joint", part.CFrame)
	end
	if kind == "Sword" then
		attach("Blade", Vector3.new(0.2, 0.4, 3), Vector3.new(0, 0, -1.6), steel, Enum.Material.Metal)
	elseif kind == "Dagger" then
		attach("Blade", Vector3.new(0.2, 0.3, 1.6), Vector3.new(0, 0, -0.9), steel, Enum.Material.Metal)
	elseif kind == "Axe" then
		attach("Handle", Vector3.new(0.3, 0.3, 3.4), Vector3.new(0, 0, -1.2), DARK_WOOD, Enum.Material.Wood)
		attach("AxeHead", Vector3.new(0.3, 1.8, 1), Vector3.new(0, 0, -2.6), steel, Enum.Material.Metal)
	elseif kind == "Bow" then
		attach("Bow", Vector3.new(0.2, 3, 0.4), Vector3.new(0, 0, -0.5), DARK_WOOD, Enum.Material.Wood)
	end
end

local function buildSoldier(model, look)
	local s = look.scale
	local body, accent = rgb(look.body), rgb(look.accent)
	local skin = Color3.fromRGB(226, 182, 146)

	local torso = limb(model, "Torso", Vector3.new(2, 2, 1) * s, Vector3.new(0, 3, 0) * s, body, Enum.Material.Fabric)
	local head = limb(model, "Head", Vector3.new(1.1, 1.1, 1.1) * s, Vector3.new(0, 4.55, 0) * s, skin)
	local helmet = limb(model, "Helmet", Vector3.new(1.3, 0.6, 1.3) * s, Vector3.new(0, 5.1, 0) * s, accent, Enum.Material.Metal)
	local armSize, legSize = Vector3.new(0.8, 2, 0.8) * s, Vector3.new(0.9, 2, 0.9) * s
	local rightArm = limb(model, "RightArm", armSize, Vector3.new(1.4, 3, 0) * s, body, Enum.Material.Fabric)
	local leftArm = limb(model, "LeftArm", armSize, Vector3.new(-1.4, 3, 0) * s, body, Enum.Material.Fabric)
	local rightLeg = limb(model, "RightLeg", legSize, Vector3.new(0.5, 1, 0) * s, accent, Enum.Material.Fabric)
	local leftLeg = limb(model, "LeftLeg", legSize, Vector3.new(-0.5, 1, 0) * s, accent, Enum.Material.Fabric)

	joint(model.PrimaryPart, torso, "BodyJoint", CFrame.new(0, 0.1, 0))
	joint(torso, head, "Neck", CFrame.new(0, 4 * s, 0))
	joint(head, helmet, "HelmetJoint", helmet.CFrame)
	joint(torso, rightArm, "RightArmJoint", CFrame.new(1.4 * s, 3.8 * s, 0))
	joint(torso, leftArm, "LeftArmJoint", CFrame.new(-1.4 * s, 3.8 * s, 0))
	joint(torso, rightLeg, "RightLegJoint", CFrame.new(0.5 * s, 2 * s, 0))
	joint(torso, leftLeg, "LeftLegJoint", CFrame.new(-0.5 * s, 2 * s, 0))
	buildWeapon(model, rightArm, look.weapon, Vector3.new(1.4, 2.1, 0) * s, s)
	model:SetAttribute("Height", 5.6 * s)
end

local function buildRam(model, look)
	local body, accent = rgb(look.body), rgb(look.accent)
	local frame = limb(model, "Torso", Vector3.new(3.4, 0.8, 7), Vector3.new(0, 1.8, 0), body, Enum.Material.Wood)
	joint(model.PrimaryPart, frame, "BodyJoint", CFrame.new(0, 0.1, 0))
	for _, x in ipairs({ -1.9, 1.9 }) do
		for _, z in ipairs({ -2.4, 2.4 }) do
			local wheel = limb(model, "Wheel", Vector3.new(0.5, 2, 2), Vector3.new(x, 1, z), DARK_WOOD, Enum.Material.Wood)
			wheel.Shape = Enum.PartType.Cylinder
			joint(frame, wheel, "WheelJoint", wheel.CFrame)
		end
	end
	local roof = limb(model, "Roof", Vector3.new(4, 0.5, 6.4), Vector3.new(0, 5, 0), body, Enum.Material.Wood)
	joint(frame, roof, "RoofJoint", roof.CFrame)
	for _, x in ipairs({ -1.5, 1.5 }) do
		for _, z in ipairs({ -2.6, 2.6 }) do
			local post = limb(model, "Post", Vector3.new(0.4, 3, 0.4), Vector3.new(x, 3.5, z), DARK_WOOD, Enum.Material.Wood)
			joint(frame, post, "PostJoint", post.CFrame)
		end
	end
	-- "RightArmJoint" là trục phá thành, client đẩy nó ra trước khi tấn công.
	local log = limb(model, "Log", Vector3.new(1.2, 1.2, 8), Vector3.new(0, 3.2, -0.6), DARK_WOOD, Enum.Material.Wood)
	joint(frame, log, "RightArmJoint", log.CFrame)
	local tip = limb(model, "Tip", Vector3.new(1.5, 1.5, 1.2), Vector3.new(0, 3.2, -4.8), accent, Enum.Material.Metal)
	joint(log, tip, "TipJoint", tip.CFrame)
	model:SetAttribute("Height", 5.6)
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
			AssetFactory.ApplyLevel(model, 1)
			model.Parent = buildings
		end
	end
	for _, group in ipairs({ UnitConfig.Enemies, UnitConfig.Allies }) do
		for name, config in pairs(group) do
			if not units:FindFirstChild(name) then
				local model = newModel(name)
				if config.look.kind == "Ram" then
					buildRam(model, config.look)
				else
					buildSoldier(model, config.look)
				end
				model.Parent = units
			end
		end
	end
	return assets
end

return AssetFactory
