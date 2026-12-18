-- Hiệu ứng hình ảnh và âm thanh theo sự kiện từ server (Remotes.Effect).
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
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
	local config = SoundConfig[name]
	local now = os.clock()
	if not config or now - (lastPlayed[name] or -1) < SOUND_GAP then
		return
	end
	lastPlayed[name] = now
	local sound = Instance.new("Sound")
	sound.SoundId = config.id
	sound.Volume = config.volume
	sound.PlaybackSpeed = config.speed or 1
	if position then
		sound.RollOffMaxDistance = 300
		sound.RollOffMinDistance = 60
		local holder = newHolder(position)
		sound.Parent = holder
		Debris:AddItem(holder, 4)
	else
		sound.Parent = SoundService
		Debris:AddItem(sound, 8)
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

local function launchArrow(from, to, speed, arc)
	local arrow = newPart(Vector3.new(0.25, 0.25, 2.8), CFrame.lookAt(from, to),
		Color3.fromRGB(110, 78, 50), Enum.Material.Wood)
	launch(arrow, from, to, speed, arc, nil)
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

-- Xoay cung trên tháp về phía mục tiêu.
local function aimTower(data)
	local turret = data.tower and data.tower:FindFirstChild("Turret")
	if turret then
		turret.CFrame = CFrame.lookAt(turret.Position, data.to)
	end
end

---------------------------------------------------------------- Từng loại hiệu ứng

local GOLD = Color3.fromRGB(255, 215, 90)
local handlers = {}

function handlers.Arrow(data)
	aimTower(data)
	launchArrow(data.from, data.to, data.speed, 2)
	playSound("Arrow", data.from)
end

function handlers.Melee(data)
	burst(data.position + Vector3.new(0, 2.5, 0), {
		texture = SPARKLE, color = Color3.fromRGB(255, 225, 170), count = 4, size = 0.6, lifetime = 0.3,
	})
	playSound("Melee", data.position)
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
	playSound("Sell", data.position)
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
				if model:FindFirstChild("Turret") then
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

function handlers.Slam(data)
	shockwave(data.position, data.radius, Color3.fromRGB(255, 150, 60))
	playSound("Explosion", data.position)
end

function handlers.Death(data)
	burst(data.position + Vector3.new(0, 2, 0), {
		color = Color3.fromRGB(150, 140, 126),
		count = data.siege and 30 or 8,
		size = data.siege and 4 or 2,
	})
	if data.siege then
		playSound("Collapse", data.position)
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
