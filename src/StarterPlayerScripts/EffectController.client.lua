-- Hiệu ứng hình ảnh và âm thanh theo sự kiện từ server (Remotes.Effect).
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local ClientBus = require(ReplicatedStorage.Shared.ClientBus)
local SoundConfig = require(ReplicatedStorage.Configs.SoundConfig)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SOUND_GAP = 0.07 -- tránh chồng quá nhiều tiếng giống nhau
local FLAT = CFrame.Angles(0, 0, math.rad(90)) -- đặt hình trụ nằm sát mặt đất

local folder = Instance.new("Folder")
folder.Name = "ClientEffects"
folder.Parent = workspace

local function newPart(size, cframe, color, material)
	local part = Instance.new("Part")
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = folder
	return part
end

local function newHolder(position)
	local holder = newPart(Vector3.new(1, 1, 1), CFrame.new(position), Color3.new(1, 1, 1))
	holder.Transparency = 1
	return holder
end

local lastPlayed = {}
local function playSound(name, position)
	local config = SoundConfig.Effects[name]
	local now = os.clock()
	if not config or now - (lastPlayed[name] or -1) < (config.gap or SOUND_GAP) then
		return
	end
	lastPlayed[name] = now
	local sound = Instance.new("Sound")
	sound.SoundId = config.ids[math.random(1, #config.ids)]
	sound.Volume = config.volume
	-- Lệch cao độ một chút để nhiều đòn đánh liên tiếp không nghe như máy.
	sound.PlaybackSpeed = (config.speed or 1) * (0.94 + math.random() * 0.12)
	local length = config.length or 8
	if position then
		sound.RollOffMinDistance = 70
		sound.RollOffMaxDistance = config.range or 300
		local holder = newHolder(position)
		sound.Parent = holder
		Debris:AddItem(holder, length)
	else
		sound.Parent = SoundService
		Debris:AddItem(sound, length)
	end
	sound:Play()
end

-- options: color, texture, count, size, speed, lifetime
local function burst(position, options)
	local lifetime, speed = options.lifetime or 0.6, options.speed or 8
	local holder = newHolder(position)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = options.texture or SMOKE
	emitter.Color = ColorSequence.new(options.color)
	emitter.Size = NumberSequence.new(options.size or 1.5, 0)
	emitter.Transparency = NumberSequence.new(0.2, 1)
	emitter.Lifetime = NumberRange.new(lifetime * 0.6, lifetime)
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Enabled = false
	emitter.Parent = holder
	emitter:Emit(options.count or 10)
	Debris:AddItem(holder, 2)
end

-- Vòng sóng lan trên mặt đất.
local function shockwave(position, radius, color, duration)
	duration = duration or 0.35
	local ring = newPart(Vector3.new(0.3, 1, 1), CFrame.new(position.X, 0.4, position.Z) * FLAT, color, Enum.Material.Neon)
	ring.Shape = Enum.PartType.Cylinder
	ring.Transparency = 0.4
	TweenService:Create(ring, TweenInfo.new(duration), {
		Size = Vector3.new(0.3, radius * 2, radius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, duration + 0.1)
end

---------------------------------------------------------------- Đạn bay

local projectiles = {}

local function launch(part, from, to, speed, arc, onArrive)
	table.insert(projectiles, {
		part = part, from = from, to = to, arc = arc, onArrive = onArrive,
		time = 0, duration = math.max((to - from).Magnitude / speed, 0.05),
	})
end

-- Vệt mờ phía sau vật đang bay.
local function addTrail(part, width, color, lifetime)
	local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
	top.Position = Vector3.new(0, width / 2, 0)
	bottom.Position = Vector3.new(0, -width / 2, 0)
	top.Parent = part
	bottom.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Color = ColorSequence.new(color)
	trail.Transparency = NumberSequence.new(0.45, 1)
	trail.Lifetime = lifetime
	trail.FaceCamera = true
	trail.Parent = part
end

local function launchArrow(from, to, speed, arc)
	local arrow = newPart(Vector3.new(0.2, 0.2, 2.8), CFrame.lookAt(from, to),
		Color3.fromRGB(150, 108, 70), Enum.Material.Wood)
	addTrail(arrow, 0.3, Color3.fromRGB(255, 250, 235), 0.16)
	launch(arrow, from, to, speed, arc, function()
		burst(to, { color = Color3.fromRGB(210, 196, 170), count = 3, size = 0.7, speed = 5, lifetime = 0.3 })
		playSound("ArrowHit", to)
	end)
end

-- Mảnh vỡ văng ra quanh điểm va chạm.
local function debris(position, count, color, spread, size)
	for _ = 1, count do
		local angle, distance = math.random() * math.pi * 2, spread * (0.4 + math.random() * 0.6)
		local scale = size * (0.5 + math.random() * 0.8)
		local start = position + Vector3.new(0, 1, 0)
		local chunk = newPart(Vector3.new(scale, scale, scale), CFrame.new(start), color, Enum.Material.Slate)
		launch(chunk, start, position + Vector3.new(math.cos(angle) * distance, 0.2, math.sin(angle) * distance),
			distance / (0.4 + math.random() * 0.3), 2 + math.random() * 4, nil)
	end
end

local function pointOnArc(projectile, alpha)
	local height = math.sin(alpha * math.pi) * projectile.arc
	return projectile.from:Lerp(projectile.to, alpha) + Vector3.new(0, height, 0)
end

RunService.RenderStepped:Connect(function(dt)
	for index = #projectiles, 1, -1 do
		local projectile = projectiles[index]
		projectile.time = projectile.time + dt
		local alpha = projectile.time / projectile.duration
		if alpha >= 1 then
			table.remove(projectiles, index)
			projectile.part:Destroy()
			if projectile.onArrive then
				projectile.onArrive()
			end
		else
			local here = pointOnArc(projectile, alpha)
			local behind = pointOnArc(projectile, math.max(alpha - 0.05, 0))
			if (here - behind).Magnitude > 0.001 then
				projectile.part.CFrame = CFrame.lookAt(here, here + (here - behind))
			end
		end
	end
end)

-- Xoay cung thủ hoặc máy bắn đá trên tháp về phía mục tiêu.
local function aimTower(data)
	local shooter = data.tower and data.tower:FindFirstChild("Shooter")
	local turret = shooter and shooter.PrimaryPart
	if not turret then
		return nil
	end
	local position = turret.Position
	local goal = Vector3.new(data.to.X, position.Y, data.to.Z)
	if (goal - position).Magnitude > 0.5 then
		shooter:PivotTo(CFrame.lookAt(position, goal))
	end
	return shooter
end

-- Cần ném của máy bắn đá: quật lên thật nhanh rồi kéo về chậm.
local SWING_UP, SWING_HOLD, SWING_BACK = 0.16, 0.5, 2
local arms = {} -- [cần ném] = { turret, rest, time }

local function swingArm(shooter)
	local arm = shooter:FindFirstChild("Arm")
	if not arm then
		return
	end
	local entry = arms[arm]
	if not entry then
		entry = { turret = shooter.PrimaryPart, rest = shooter.PrimaryPart.CFrame:Inverse() * arm:GetPivot() }
		arms[arm] = entry
	end
	entry.time = 0
	local ammo = arm:FindFirstChild("Ammo")
	if ammo then
		ammo.Transparency = 1
	end
end

RunService.RenderStepped:Connect(function(dt)
	for arm, entry in pairs(arms) do
		entry.time = entry.time + dt
		local time, angle = entry.time, 0
		if time < SWING_UP then
			angle = -1.8 * time / SWING_UP
		elseif time < SWING_HOLD then
			angle = -1.8
		else
			angle = -1.8 * math.clamp(1 - (time - SWING_HOLD) / (SWING_BACK - SWING_HOLD), 0, 1)
		end
		if arm.Parent and arm:IsDescendantOf(workspace) then
			local pivot = CFrame.new(entry.rest.Position)
			arm:PivotTo(entry.turret.CFrame * pivot * CFrame.Angles(angle, 0, 0) * pivot:Inverse() * entry.rest)
		end
		if time >= SWING_BACK then
			local ammo = arm:FindFirstChild("Ammo")
			if ammo then
				ammo.Transparency = 0
			end
			arms[arm] = nil
		end
	end
end)

---------------------------------------------------------------- Từng loại hiệu ứng

local GOLD = Color3.fromRGB(255, 215, 90)
local handlers = {}

function handlers.Arrow(data)
	aimTower(data)
	launchArrow(data.from, data.to, data.speed, 2)
	playSound("Arrow", data.from)
end

-- Đá bay vòng cầu, khói bụi kéo theo, chạm đất thì vỡ tung.
function handlers.Stone(data)
	local shooter = aimTower(data)
	if shooter then
		swingArm(shooter)
	end
	playSound("CatapultFire", data.from)
	local distance = (data.to - data.from).Magnitude
	local stone = newPart(Vector3.new(2, 2, 2), CFrame.new(data.from), Color3.fromRGB(120, 122, 128), Enum.Material.Slate)
	stone.Shape = Enum.PartType.Ball
	addTrail(stone, 1.6, Color3.fromRGB(200, 196, 188), 0.35)
	launch(stone, data.from, data.to, distance / data.time, distance * 0.28, function()
		shockwave(data.to, data.radius, Color3.fromRGB(230, 200, 150), 0.4)
		burst(data.to + Vector3.new(0, 1, 0), { color = Color3.fromRGB(168, 148, 118), count = 22, size = 4, speed = 16, lifetime = 0.9 })
		debris(data.to, 8, Color3.fromRGB(122, 124, 130), data.radius, 0.8)
		playSound("StoneHit", data.to)
		ClientBus.Shake:Fire(1, data.to)
	end)
end

-- Cầu phép bay thẳng tới mục tiêu rồi nổ lan.
local SPELLS = {
	Fire = Color3.fromRGB(255, 140, 40),
	Arcane = Color3.fromRGB(90, 210, 255),
}

function handlers.Spell(data)
	local color = SPELLS[data.style] or SPELLS.Fire
	local orb = newPart(Vector3.new(1.3, 1.3, 1.3), CFrame.new(data.from), color, Enum.Material.Neon)
	orb.Shape = Enum.PartType.Ball
	addTrail(orb, 1.1, color, 0.25)
	playSound("Fireball", data.from)
	launch(orb, data.from, data.to, 80, 1, function()
		shockwave(data.to, data.radius, color, 0.35)
		burst(data.to, { texture = SPARKLE, color = color, count = 14, size = 1.6, speed = 14, lifetime = 0.5 })
		playSound("FireballHit", data.to)
	end)
end

-- Đòn cận chiến: mỗi loại vũ khí có tia lửa, bụi và tiếng riêng, nổ đúng lúc lưỡi chạm mục tiêu.
local MELEE = {
	Sword = { color = Color3.fromRGB(255, 226, 150), texture = SPARKLE, count = 7, size = 0.7, speed = 14, sound = "SwordHit" },
	Spear = { color = Color3.fromRGB(235, 240, 255), texture = SPARKLE, count = 5, size = 0.6, speed = 10, sound = "SpearHit" },
	Lance = { color = Color3.fromRGB(255, 240, 200), texture = SPARKLE, count = 9, size = 0.9, speed = 18, sound = "SpearHit", dust = true },
	Pitchfork = { color = Color3.fromRGB(214, 196, 160), texture = SMOKE, count = 4, size = 0.9, speed = 7, sound = "SpearHit" },
}

function handlers.Melee(data)
	local style = MELEE[data.weapon] or MELEE.Sword
	playSound("Swing", data.from)
	task.delay(0.2, function()
		local contact = data.from:Lerp(data.position, 0.75) + Vector3.new(0, 3, 0)
		burst(contact, { texture = style.texture, color = style.color, count = style.count, size = style.size, speed = style.speed, lifetime = 0.3 })
		if style.dust then
			burst(data.position + Vector3.new(0, 0.5, 0), { color = Color3.fromRGB(176, 156, 122), count = 6, size = 1.8, speed = 8, lifetime = 0.5 })
		end
		playSound(style.sound, data.position)
	end)
end

-- Khiên đỡ được mũi tên.
function handlers.Block(data)
	burst(data.position + Vector3.new(0, 3, 0), {
		texture = SPARKLE, color = Color3.fromRGB(190, 215, 255), count = 6, size = 0.8, lifetime = 0.35, speed = 12,
	})
	playSound("Block", data.position)
end

function handlers.Recruit(data)
	shockwave(data.position, 3, Color3.fromRGB(120, 170, 255))
	playSound("Recruit", data.position)
end

function handlers.Order(data)
	shockwave(data.position, 4, GOLD, 0.6)
	playSound("Order")
end

-- Đức Tin: hào quang quanh chỉ huy và tia sáng trên lính, tháp trong suốt thời gian hiệu lực.
function handlers.Faith(data)
	shockwave(data.position, 60, GOLD, 1)
	playSound("Skill")
	task.spawn(function()
		local finish = os.clock() + data.duration
		while os.clock() < finish do
			local blessed = workspace.Allies:GetChildren()
			for _, model in ipairs(workspace.Buildings:GetChildren()) do
				if model:FindFirstChild("Shooter") then
					table.insert(blessed, model)
				end
			end
			-- Mỗi nhịp chỉ phát trên một số đơn vị để không quá nhiều hạt.
			for _ = 1, math.min(#blessed, 14) do
				local root = blessed[math.random(1, #blessed)].PrimaryPart
				if root then
					burst(root.Position + Vector3.new(0, 4, 0), { texture = SPARKLE, color = GOLD, count = 4, size = 0.9, speed = 5, lifetime = 0.8 })
				end
			end
			task.wait(0.4)
		end
	end)
end

function handlers.Blessing(data)
	local green = Color3.fromRGB(150, 240, 160)
	shockwave(data.position, data.radius, green, 0.8)
	for index = 0, 7 do
		local angle = index * math.pi / 4
		burst(data.position + Vector3.new(math.cos(angle) * data.radius * 0.6, 2, math.sin(angle) * data.radius * 0.6), {
			texture = SPARKLE, color = green, count = 8, size = 1.2, speed = 6, lifetime = 1.1,
		})
	end
	playSound("Skill", data.position)
end

-- Hào quang thánh nhân: sóng vàng và cột sáng quanh Gonbal.
function handlers.HolyAura(data)
	shockwave(data.position, data.radius, GOLD, 0.7)
	shockwave(data.position, data.radius * 0.6, Color3.fromRGB(255, 250, 225), 0.5)
	for index = 0, 7 do
		local angle = index * math.pi / 4
		burst(data.position + Vector3.new(math.cos(angle) * data.radius * 0.7, 2, math.sin(angle) * data.radius * 0.7), {
			texture = SPARKLE, color = GOLD, count = 10, size = 1.4, speed = 9, lifetime = 1.2,
		})
	end
	playSound("Skill", data.position)
end

-- Vùng sắp hứng mưa thiên thạch: đĩa đỏ mờ trên mặt đất suốt thời gian mưa rơi.
function handlers.MeteorStorm(data)
	local disc = newPart(Vector3.new(0.12, data.radius * 2, data.radius * 2), CFrame.new(data.position.X, 0.2, data.position.Z) * FLAT,
		Color3.fromRGB(255, 90, 40), Enum.Material.Neon)
	disc.Shape = Enum.PartType.Cylinder
	disc.Transparency = 0.8
	Debris:AddItem(disc, data.duration)
	playSound("Skill", data.position)
end

-- Một viên thiên thạch lao chéo xuống, chạm đất đúng lúc server tính sát thương.
function handlers.Meteor(data)
	local from = data.position + Vector3.new(-22, 60, 14)
	local rock = newPart(Vector3.new(3, 3, 3), CFrame.new(from), Color3.fromRGB(255, 120, 40), Enum.Material.Neon)
	rock.Shape = Enum.PartType.Ball
	addTrail(rock, 2.6, Color3.fromRGB(255, 150, 60), 0.4)
	launch(rock, from, data.position, (data.position - from).Magnitude / data.time, 0, function()
		shockwave(data.position, data.radius, Color3.fromRGB(255, 130, 50), 0.4)
		burst(data.position + Vector3.new(0, 1, 0), { color = Color3.fromRGB(255, 150, 70), count = 16, size = 3.5, speed = 16, lifetime = 0.7 })
		debris(data.position, 4, Color3.fromRGB(90, 70, 62), data.radius * 0.7, 0.7)
		playSound("FireballHit", data.position)
		ClientBus.Shake:Fire(0.6, data.position)
	end)
end

-- Logard dựng trường chắn: sóng vàng và bụi đất bật lên khi khiên cắm xuống.
function handlers.ShieldWall(data)
	shockwave(data.position, 8, GOLD, 0.5)
	burst(data.position + Vector3.new(0, 1, 0), { color = Color3.fromRGB(176, 156, 122), count = 12, size = 2, speed = 9, lifetime = 0.6 })
	playSound("Skill", data.position)
end

-- Tên hoặc phép vỡ trên trường chắn, đúng lúc đạn bay tới.
function handlers.BarrierHit(data)
	task.delay(data.delay, function()
		burst(data.position + Vector3.new(0, 2.5, 0), { texture = SPARKLE, color = GOLD, count = 8, size = 1, speed = 10, lifetime = 0.4 })
		playSound("Block", data.position)
	end)
end

function handlers.RamHit(data)
	task.delay(0.2, function()
		shockwave(data.position, 4, Color3.fromRGB(255, 190, 110))
		debris(data.position, 4, Color3.fromRGB(150, 110, 72), 5, 0.5)
		playSound("RamHit", data.position)
		ClientBus.Shake:Fire(0.5, data.position)
	end)
end

function handlers.BossRoar(data)
	shockwave(data.position, 22, Color3.fromRGB(255, 90, 60), 1)
	playSound("BossRoar", data.position)
end

-- Khổng lồ đập đất: sóng xung kích, đất đá văng và rung màn hình.
function handlers.BossSlam(data)
	shockwave(data.position, data.radius, Color3.fromRGB(255, 130, 60), 0.45)
	shockwave(data.position, data.radius * 0.6, Color3.fromRGB(255, 220, 150), 0.3)
	burst(data.position + Vector3.new(0, 1, 0), { color = Color3.fromRGB(160, 138, 108), count = 30, size = 5, speed = 20, lifetime = 1 })
	debris(data.position, 12, Color3.fromRGB(112, 92, 70), data.radius * 1.2, 1)
	playSound("BossSlam", data.position)
	ClientBus.Shake:Fire(2.5, data.position)
end

function handlers.Death(data)
	local heavy = data.siege or data.boss
	burst(data.position + Vector3.new(0, 2, 0), {
		color = Color3.fromRGB(186, 176, 160),
		count = heavy and 34 or 10,
		size = heavy and 5 or 2,
		speed = heavy and 14 or 7,
	})
	if data.boss then
		shockwave(data.position, 18, GOLD, 0.8)
		debris(data.position, 14, Color3.fromRGB(112, 92, 70), 14, 1)
		playSound("BossDeath", data.position)
		ClientBus.Shake:Fire(2.5, data.position)
	else
		playSound(data.siege and "Collapse" or "Death", data.position)
	end
end

function handlers.Build(data)
	burst(data.position + Vector3.new(0, 1, 0), { color = Color3.fromRGB(190, 170, 140), count = 10, size = 2 })
	playSound("Build", data.position)
end

function handlers.Upgrade(data)
	shockwave(data.position, data.big and 26 or 5, GOLD, data.big and 0.9 or nil)
	burst(data.position + Vector3.new(0, 5, 0), { texture = SPARKLE, color = GOLD, count = 20, size = 1, speed = 10 })
	playSound("Upgrade", data.position)
end

function handlers.Sell(data)
	burst(data.position + Vector3.new(0, 2, 0), { texture = SPARKLE, color = GOLD, count = 10, size = 1 })
	playSound("Sell", data.position)
end

function handlers.Collapse(data)
	burst(data.position + Vector3.new(0, 3, 0), {
		color = Color3.fromRGB(150, 140, 130), count = 20 * data.size, size = 4, speed = 12, lifetime = 1.1,
	})
	playSound("Collapse", data.position)
end

function handlers.Income(data)
	local holder = newHolder(data.position + Vector3.new(0, 10, 0))
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(80, 26)
	billboard.AlwaysOnTop = true
	billboard.Parent = holder
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 18
	label.TextColor3 = GOLD
	label.TextStrokeTransparency = 0.4
	label.Text = "+" .. data.amount
	label.Parent = billboard
	TweenService:Create(holder, TweenInfo.new(1.2), { CFrame = holder.CFrame + Vector3.new(0, 4, 0) }):Play()
	Debris:AddItem(holder, 1.2)
end

function handlers.WaveStart()
	playSound("WaveStart")
end

function handlers.Win()
	playSound("Win")
end

function handlers.Lose()
	playSound("Lose")
end

Remotes.Effect.OnClientEvent:Connect(function(kind, data)
	local handler = handlers[kind]
	if handler then
		handler(data)
	end
end)

Remotes.Notify.OnClientEvent:Connect(function(_, isError)
	if isError then
		playSound("Error")
	end
end)
