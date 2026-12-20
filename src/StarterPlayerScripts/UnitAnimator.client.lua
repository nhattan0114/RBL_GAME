-- Hoạt ảnh phía client: làm mượt chuyển động của lính, bước đi, vung vũ khí, thanh máu, cửa cổng.
-- Server chỉ dịch chuyển phần Root; mọi khớp (Motor6D.C0) được điều khiển cục bộ tại đây.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UnitConfig = require(ReplicatedStorage.Configs.UnitConfig)

local enemies = workspace:WaitForChild("Enemies")
local allies = workspace:WaitForChild("Allies")
local buildings = workspace:WaitForChild("Buildings")

local ATTACK_DURATION = 0.45
local SLAM_DURATION = 0.9 -- khổng lồ: giơ chùy chậm, chạm đất khớp với server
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
	WeaponJoint = true,
}

-- Vệt sáng theo lưỡi vũ khí, chỉ bật lúc ra đòn.
local function addTrail(model, team)
	local base, tip = model:FindFirstChild("TrailBase"), model:FindFirstChild("TrailTip")
	if not (base and tip) then
		return nil
	end
	local from, to = Instance.new("Attachment"), Instance.new("Attachment")
	from.Parent = base
	to.Parent = tip
	local trail = Instance.new("Trail")
	trail.Attachment0 = from
	trail.Attachment1 = to
	trail.Color = ColorSequence.new(team == "Enemy" and Color3.fromRGB(255, 170, 120) or Color3.fromRGB(225, 240, 255))
	trail.Transparency = NumberSequence.new(0.25, 1)
	trail.Lifetime = 0.18
	trail.LightEmission = 0.6
	trail.FaceCamera = true
	trail.Enabled = false
	trail.Parent = tip
	return trail
end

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
		stance = 0, -- 0 = đứng nghỉ, 1 = thế chiến đấu
		duration = config.slam and SLAM_DURATION or ATTACK_DURATION,
		trail = addTrail(model, team),
		nocked = model:FindFirstChild("Nocked"),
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
	attachHealthBar(model, model:GetAttribute("Height") or 6, BAR_COLORS[team], (config.boss and 150) or ((config.siege or typeName == "Commander") and 64 or 40))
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

-- Nội suy mượt từ a tới b.
local function ease(a, b, t)
	t = math.clamp(t, 0, 1)
	return a + (b - a) * t * t * (3 - 2 * t)
end

-- Nhát chém: vung lên, bổ xuống nhanh, thu về. Trả về góc tay và góc vũ khí.
local function slash(t)
	if t < 0.35 then
		return ease(0.5, 2.6, t / 0.35), ease(-0.6, -0.8, t / 0.35)
	elseif t < 0.6 then
		return ease(2.6, 0.7, (t - 0.35) / 0.25), ease(-0.8, -2, (t - 0.35) / 0.25)
	end
	return ease(0.7, 0.5, (t - 0.6) / 0.4), ease(-2, -0.6, (t - 0.6) / 0.4)
end

local function animate(unit, dt, now)
	local target = unit.root.CFrame
	if (target.Position - unit.visual.Position).Magnitude > 20 then
		unit.visual = target
	end
	unit.visual = unit.visual:Lerp(target, 1 - math.exp(-14 * dt))

	local state = unit.model:GetAttribute("State")
	unit.walk = unit.walk + ((state == "Walk" and 1 or 0) - unit.walk) * math.min(1, dt * 8)
	unit.phase = unit.phase + dt * unit.speed * 1.1 / unit.scale
	local swing = math.sin(unit.phase) * 0.7 * unit.walk
	local bob = unit.isRam and 0 or math.abs(math.cos(unit.phase)) * 0.25 * unit.walk * unit.scale

	-- attack chạy 0 -> 1 trong thời gian ra đòn.
	local attack = math.clamp((now - unit.attackAt) / unit.duration, 0, 1)
	local strike = math.sin(attack * math.pi)
	local fighting = state == "Attack" or attack < 1
	unit.stance = unit.stance + ((fighting and 1 or 0) - unit.stance) * math.min(1, dt * 10)
	local stance = unit.stance
	if unit.trail then
		unit.trail.Enabled = attack > 0.25 and attack < 0.7
	end

	local smoothing = target:Inverse() * unit.visual
	-- Nhún người về trước theo đòn đánh cận chiến.
	local lunge = unit.weapon ~= "Bow" and not unit.isRam and strike * 0.35 * unit.scale or 0
	unit.joints.BodyJoint.C0 = smoothing * unit.base.BodyJoint * CFrame.new(0, bob, -lunge)
	if unit.isRam then
		setJoint(unit, "RightArmJoint", CFrame.new(0, 0, -2.5 * strike))
		return
	end
	setJoint(unit, "RightLegJoint", CFrame.Angles(swing, 0, 0))
	setJoint(unit, "LeftLegJoint", CFrame.Angles(-swing, 0, 0))
	setJoint(unit, "RightBackLegJoint", CFrame.Angles(swing, 0, 0))
	setJoint(unit, "LeftBackLegJoint", CFrame.Angles(-swing, 0, 0))
	local armSwing = (unit.isRider and 0 or swing) * (1 - stance)
	if unit.weapon == "Bow" then
		-- Tay trái đưa cung ra trước, tay phải kéo dây; cung luôn dựng đứng.
		local draw = stance * math.clamp((now - unit.attackAt) / 0.9, 0, 1)
		local lift = armSwing * 0.5 + stance * 1.5
		setJoint(unit, "LeftArmJoint", CFrame.Angles(lift, 0, 0))
		setJoint(unit, "WeaponJoint", CFrame.Angles(-lift, 0, 0))
		setJoint(unit, "RightArmJoint", CFrame.new(-0.3 * stance, 0, 0.6 * draw) * CFrame.Angles(-armSwing * 0.5 + stance * 1.4, 0, 0))
		if unit.nocked then
			unit.nocked.Transparency = draw > 0.4 and 0 or 1
		end
	elseif unit.weapon == "Sword" or unit.weapon == "Club" then
		local arm, blade = slash(attack)
		setJoint(unit, "RightArmJoint", CFrame.Angles(-armSwing * 0.4 + ease(0.1, arm, stance), 0, 0))
		setJoint(unit, "WeaponJoint", CFrame.Angles(ease(-0.3, blade, stance), 0, 0))
		setJoint(unit, "LeftArmJoint", CFrame.Angles(unit.weapon == "Club" and ease(armSwing, arm * 0.8, stance) or armSwing * 0.4, 0, 0))
	else
		-- Giáo, thương, đinh ba: lúc nghỉ dựng đứng, vào trận hạ ngang rồi đâm thẳng.
		local lift = stance * 0.75
		setJoint(unit, "LeftArmJoint", CFrame.Angles(armSwing * 0.6 + stance * 0.5, 0, 0))
		setJoint(unit, "RightArmJoint", CFrame.new(0, 0, (0.4 * (1 - strike) - 1.5 * strike) * stance) * CFrame.Angles(lift, 0, 0))
		setJoint(unit, "WeaponJoint", CFrame.Angles(-(math.pi / 2 + 0.75) * stance, 0, 0))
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
