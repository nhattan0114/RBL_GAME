-- Hoạt ảnh phía client: làm mượt chuyển động của lính, bước đi, vung vũ khí, thanh máu, cửa cổng.
-- Server chỉ dịch chuyển phần Root; mọi khớp (Motor6D.C0) được điều khiển cục bộ tại đây.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UnitConfig = require(ReplicatedStorage.Configs.UnitConfig)

local enemies = workspace:WaitForChild("Enemies")
local allies = workspace:WaitForChild("Allies")
local buildings = workspace:WaitForChild("Buildings")

local ATTACK_DURATION = 0.4
local GATE_OPEN_DISTANCE = 9
local BAR_COLORS = {
	Enemy = Color3.fromRGB(215, 70, 60),
	Ally = Color3.fromRGB(80, 150, 235),
	Building = Color3.fromRGB(120, 200, 90),
}

---------------------------------------------------------------- Thanh máu

local function attachHealthBar(model, height, color, width)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "HealthBar"
	billboard.Size = UDim2.fromOffset(width, 6)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, height + 1.2, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 320
	billboard.Adornee = model.PrimaryPart

	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(25, 22, 20)
	back.BorderSizePixel = 0
	back.Parent = billboard

	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Parent = back

	local function refresh()
		local ratio = math.clamp((model:GetAttribute("Health") or 0) / (model:GetAttribute("MaxHealth") or 1), 0, 1)
		billboard.Enabled = ratio < 1
		fill.Size = UDim2.fromScale(ratio, 1)
	end
	model:GetAttributeChangedSignal("Health"):Connect(refresh)
	model:GetAttributeChangedSignal("MaxHealth"):Connect(refresh)
	refresh()
	billboard.Parent = model
end

---------------------------------------------------------------- Đơn vị

local tracked = {}
local LIMB_JOINTS = {
	RightArmJoint = true, LeftArmJoint = true, RightLegJoint = true, LeftLegJoint = true,
	RightBackLegJoint = true, LeftBackLegJoint = true, -- chân sau của ngựa
}

local function track(model)
	local root = model:WaitForChild("Root", 5)
	local torso = model:WaitForChild("Torso", 5)
	local bodyJoint = root and root:WaitForChild("BodyJoint", 5)
	if not (torso and bodyJoint and model.Parent) then
		return -- model tự làm không theo quy ước: vẫn chạy, chỉ không có hoạt ảnh
	end

	local typeName, team = model:GetAttribute("UnitType"), model:GetAttribute("Team")
	local config = UnitConfig.Types[typeName]
	local unit = {
		model = model,
		root = root,
		visual = root.CFrame,
		joints = { BodyJoint = bodyJoint },
		base = { BodyJoint = bodyJoint.C0 },
		phase = math.random() * 6,
		walk = 0,
		attackAt = -10,
		isRam = config.look.ram,
		isRider = config.look.horse,
		weapon = config.look.weapon,
		speed = config.speed,
		scale = config.look.scale or (config.look.horse and 1.6 or 1),
	}
	for _, joint in ipairs(model:GetDescendants()) do
		if LIMB_JOINTS[joint.Name] then
			unit.joints[joint.Name] = joint
			unit.base[joint.Name] = joint.C0
		end
	end
	model:GetAttributeChangedSignal("AttackCount"):Connect(function()
		unit.attackAt = os.clock()
	end)
	attachHealthBar(model, model:GetAttribute("Height") or 6, BAR_COLORS[team], (config.siege or typeName == "Commander") and 64 or 40)
	tracked[model] = unit
end

for _, folder in ipairs({ enemies, allies }) do
	folder.ChildAdded:Connect(function(model)
		task.spawn(track, model)
	end)
	folder.ChildRemoved:Connect(function(model)
		tracked[model] = nil
	end)
	for _, model in ipairs(folder:GetChildren()) do
		task.spawn(track, model)
	end
end

local function setJoint(unit, name, transform)
	local joint = unit.joints[name]
	if joint then
		joint.C0 = unit.base[name] * transform
	end
end

local function animate(unit, dt, now)
	local target = unit.root.CFrame
	if (target.Position - unit.visual.Position).Magnitude > 20 then
		unit.visual = target
	end
	unit.visual = unit.visual:Lerp(target, 1 - math.exp(-14 * dt))

	local walking = unit.model:GetAttribute("State") == "Walk"
	unit.walk = unit.walk + ((walking and 1 or 0) - unit.walk) * math.min(1, dt * 8)
	unit.phase = unit.phase + dt * unit.speed * 1.1 / unit.scale
	local swing = math.sin(unit.phase) * 0.7 * unit.walk
	local bob = unit.isRam and 0 or math.abs(math.cos(unit.phase)) * 0.25 * unit.walk * unit.scale

	-- attack chạy 0 -> 1 trong thời gian ra đòn.
	local attack = math.clamp((now - unit.attackAt) / ATTACK_DURATION, 0, 1)
	local strike = math.sin(attack * math.pi)

	local smoothing = target:Inverse() * unit.visual
	unit.joints.BodyJoint.C0 = smoothing * unit.base.BodyJoint * CFrame.new(0, bob, 0)
	if unit.isRam then
		setJoint(unit, "RightArmJoint", CFrame.new(0, 0, -2.5 * strike))
		return
	end
	setJoint(unit, "RightLegJoint", CFrame.Angles(swing, 0, 0))
	setJoint(unit, "LeftLegJoint", CFrame.Angles(-swing, 0, 0))
	setJoint(unit, "RightBackLegJoint", CFrame.Angles(swing, 0, 0))
	setJoint(unit, "LeftBackLegJoint", CFrame.Angles(-swing, 0, 0))
	local armSwing = unit.isRider and 0 or swing
	if unit.weapon == "Bow" then
		-- Nâng cả hai tay: tay trái dựng cung, tay phải kéo dây về sau.
		setJoint(unit, "LeftArmJoint", CFrame.Angles(armSwing * 0.5 + strike * 1.55, 0, 0))
		setJoint(unit, "RightArmJoint", CFrame.new(0, 0, 0.5 * strike) * CFrame.Angles(strike * 1.4, 0, 0))
	elseif unit.weapon == "Sword" then
		setJoint(unit, "LeftArmJoint", CFrame.Angles(armSwing * 0.4, 0, 0))
		setJoint(unit, "RightArmJoint", CFrame.Angles(-armSwing * 0.4 + strike * 2.1, 0, 0))
	else
		-- Giáo và đinh ba: đâm thẳng về trước.
		setJoint(unit, "LeftArmJoint", CFrame.Angles(armSwing * 0.6, 0, 0))
		setJoint(unit, "RightArmJoint", CFrame.new(0, 0.3 * strike, -1.6 * strike) * CFrame.Angles(0.15, 0, 0))
	end
end

---------------------------------------------------------------- Công trình & cổng

local gates = {}

local function trackBuilding(model)
	local root = model:WaitForChild("Root", 5)
	if not root then
		return
	end
	local typeName = model:GetAttribute("Type")
	attachHealthBar(model, 10, BAR_COLORS.Building, 46)
	if typeName == "WoodGate" or typeName == "StoneGate" then
		local door = model:WaitForChild("Door", 5)
		if door and model.Parent then
			gates[model] = { door = door, closed = door.CFrame, position = root.Position, open = 0 }
		end
	end
end

buildings.ChildAdded:Connect(function(model)
	task.spawn(trackBuilding, model)
end)
buildings.ChildRemoved:Connect(function(model)
	gates[model] = nil
end)
for _, model in ipairs(buildings:GetChildren()) do
	task.spawn(trackBuilding, model)
end

local function friendlyPositions()
	local positions = {}
	for _, model in ipairs(allies:GetChildren()) do
		if model.PrimaryPart then
			table.insert(positions, model.PrimaryPart.Position)
		end
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			table.insert(positions, root.Position)
		end
	end
	return positions
end

local function updateGates(dt)
	if next(gates) == nil then
		return
	end
	local positions = friendlyPositions()
	for _, gate in pairs(gates) do
		local wanted = 0
		for _, position in ipairs(positions) do
			if (position - gate.position).Magnitude < GATE_OPEN_DISTANCE then
				wanted = 1
				break
			end
		end
		if math.abs(wanted - gate.open) > 0.001 then
			gate.open = gate.open + (wanted - gate.open) * math.min(1, dt * 6)
			gate.door.CFrame = gate.closed + Vector3.new(0, gate.open * 6.4, 0)
		end
	end
end

RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	for _, unit in pairs(tracked) do
		animate(unit, dt, now)
	end
	updateGates(dt)
end)
