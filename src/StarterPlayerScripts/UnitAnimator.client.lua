-- Hoạt ảnh phía client: làm mượt chuyển động của lính, bước đi, vung vũ khí, thanh máu, cửa cổng.
-- Server chỉ dịch chuyển phần Root; mọi khớp (Motor6D.C0) được điều khiển cục bộ tại đây.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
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

-- Vạch mana mỏng ngay dưới thanh máu, chỉ hiện khi chưa đầy.
local function attachManaBar(model, height, max)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "ManaBar"
	billboard.Size = UDim2.fromOffset(40, 4)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, height + 0.7, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 320
	billboard.Adornee = model.PrimaryPart
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = Color3.fromRGB(90, 200, 255)
	fill.BorderSizePixel = 0
	fill.Parent = billboard
	local function refresh()
		local ratio = math.clamp((model:GetAttribute("Mana") or max) / max, 0, 1)
		billboard.Enabled = ratio < 1
		fill.Size = UDim2.fromScale(ratio, 1)
	end
	model:GetAttributeChangedSignal("Mana"):Connect(refresh)
	refresh()
	billboard.Parent = model
end

-- Vùng hào quang mờ trên mặt đất, đi theo anh hùng.
local function addAura(model, aura)
	local radius = aura.radius * GameConfig.RANGE_UNIT
	local disc = Instance.new("Part")
	disc.Name = "AuraDisc"
	disc.Shape = Enum.PartType.Cylinder
	disc.Size = Vector3.new(0.1, radius * 2, radius * 2)
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.CastShadow = false
	disc.Material = Enum.Material.Neon
	disc.Color = aura.color
	disc.Parent = model
	return disc
end

-- Viền vàng quanh đơn vị đang bất tử.
local function watchInvulnerable(model)
	local glow
	model:GetAttributeChangedSignal("Invulnerable"):Connect(function()
		if glow then
			glow:Destroy()
			glow = nil
		end
		if model:GetAttribute("Invulnerable") then
			glow = Instance.new("Highlight")
			glow.Name = "HolyGlow"
			glow.FillColor = Color3.fromRGB(255, 220, 110)
			glow.OutlineColor = Color3.fromRGB(255, 245, 200)
			glow.FillTransparency = 0.5
			glow.Parent = model
		end
	end)
end

-- Trường chắn phát sáng trước mặt khiên hiệp sĩ, đi và xoay theo anh hùng.
local BARRIER_HEIGHT = 9

local function watchBarrier(unit)
	local skill = GameConfig.Skills.ShieldWall
	local width = skill.width * GameConfig.RANGE_UNIT
	local function panel(size, offset, transparency)
		local part = Instance.new("Part")
		part.Name = "BarrierPanel"
		part.Size = size
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Color = Color3.fromRGB(255, 200, 100)
		part.Transparency = transparency
		part.Parent = unit.model
		return { part = part, offset = CFrame.new(0, 0, -skill.offset * GameConfig.RANGE_UNIT) * CFrame.new(offset), transparency = transparency }
	end
	local function refresh()
		for _, entry in ipairs(unit.barrier or {}) do
			entry.part:Destroy()
		end
		unit.barrier = nil
		if unit.model:GetAttribute("Barrier") then
			local middle = BARRIER_HEIGHT / 2
			unit.barrier = {
				panel(Vector3.new(width, BARRIER_HEIGHT, 0.12), Vector3.new(0, middle, 0), 0.8),
				panel(Vector3.new(width, 0.25, 0.3), Vector3.new(0, BARRIER_HEIGHT, 0), 0.2),
				panel(Vector3.new(width, 0.25, 0.3), Vector3.new(0, 0.2, 0), 0.2),
				panel(Vector3.new(0.25, BARRIER_HEIGHT, 0.3), Vector3.new(-width / 2, middle, 0), 0.2),
				panel(Vector3.new(0.25, BARRIER_HEIGHT, 0.3), Vector3.new(width / 2, middle, 0), 0.2),
			}
		end
	end
	unit.model:GetAttributeChangedSignal("Barrier"):Connect(refresh)
	refresh()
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
		hover = config.look.hover,
		aura = config.aura and addAura(model, config.aura),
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
	attachHealthBar(model, model:GetAttribute("Height") or 6, BAR_COLORS[team], (config.boss and 150) or ((config.siege or config.hero or typeName == "Commander") and 64 or 40))
	if config.mana then
		attachManaBar(model, model:GetAttribute("Height") or 6, config.mana.max)
	end
	watchInvulnerable(model)
	if typeName == GameConfig.Skills.ShieldWall.hero then
		watchBarrier(unit)
	end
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

	if unit.hover then -- lơ lửng trên mặt đất
		bob = 0.7 + math.sin(now * 2) * 0.25
		swing = swing * 0.3
	end
	if unit.aura then
		local here = unit.visual.Position
		unit.aura.CFrame = CFrame.new(here.X, 0.15, here.Z) * CFrame.Angles(0, 0, math.rad(90))
		unit.aura.Transparency = 0.93 + math.sin(now * 2.5) * 0.02
	end

	for _, entry in ipairs(unit.barrier or {}) do
		entry.part.CFrame = unit.visual * entry.offset
		entry.part.Transparency = entry.transparency + math.sin(now * 5) * 0.05
	end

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
	local lunge = unit.weapon ~= "Bow" and unit.weapon ~= "Staff" and not unit.isRam and strike * 0.35 * unit.scale or 0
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
	elseif unit.weapon == "Staff" then
		-- Trượng luôn dựng đứng, giơ lên khi niệm; tay trái đẩy phép ra trước.
		local lift = armSwing * 0.3 + stance * 0.4 + strike * 0.9
		setJoint(unit, "RightArmJoint", CFrame.Angles(lift, 0, 0))
		setJoint(unit, "WeaponJoint", CFrame.Angles(-lift, 0, 0))
		setJoint(unit, "LeftArmJoint", CFrame.Angles(armSwing * 0.5 + stance * 0.8 + strike * 0.8, 0, 0))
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
		if model.PrimaryPart and model.PrimaryPart.Position.Y < 1 then -- cung thủ trên tường không làm cổng mở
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
