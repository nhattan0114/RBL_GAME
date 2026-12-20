-- Ngày/đêm và thời tiết (nắng, nhiều mây, sương mù, mưa bão). Chỉ là hình ảnh và âm thanh phía client.
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local SoundConfig = require(ReplicatedStorage.Configs.SoundConfig)

local GameState = ReplicatedStorage:WaitForChild("GameState")
local TRANSITION = TweenInfo.new(4)

local function effect(className, props)
	local instance = Instance.new(className)
	for key, value in pairs(props) do
		instance[key] = value
	end
	instance.Parent = Lighting
	return instance
end

local atmosphere = effect("Atmosphere", { Density = 0.25, Offset = 0.1, Haze = 1, Glare = 0.2 })
local grading = effect("ColorCorrectionEffect", { Contrast = 0.06, Saturation = 0.12 })
effect("BloomEffect", { Intensity = 0.5, Size = 22, Threshold = 1.3 })
local sunRays = effect("SunRaysEffect", { Intensity = 0.08, Spread = 0.7 })

local rgb = Color3.fromRGB

-- Ánh sáng nền theo ngày và đêm. Đêm vẫn có sắc xanh nhưng đủ sáng để phân biệt quân ta và địch.
local DAY = {
	ClockTime = 14, Brightness = 2.9, Ambient = rgb(128, 128, 134), OutdoorAmbient = rgb(158, 160, 166),
	haze = rgb(199, 214, 232), tint = rgb(255, 252, 244), rays = 0.08, exposure = 0.15,
}
local NIGHT = {
	ClockTime = 22.5, Brightness = 3, Ambient = rgb(150, 160, 198), OutdoorAmbient = rgb(172, 184, 226),
	haze = rgb(66, 78, 118), tint = rgb(222, 230, 255), rays = 0, exposure = 1.5,
}

-- density: độ dày sương; dim: nhân độ sáng; gray: kéo màu trời về xám; cover: lượng mây; wind: âm lượng gió.
local WEATHER = {
	Sunny = { density = 0.2, haze = 0.6, dim = 1, gray = 0, cover = 0.45, wind = 0.3 },
	Clear = { density = 0.18, haze = 0.5, dim = 1, gray = 0, cover = 0.3, wind = 0.3 },
	Cloudy = { density = 0.26, haze = 1.6, dim = 0.85, gray = 0.4, cover = 0.8, wind = 0.6 },
	Fog = { density = 0.4, haze = 2.6, dim = 0.9, gray = 0.5, cover = 0.7, wind = 0.5 },
	Storm = { density = 0.3, haze = 1.8, dim = 0.85, gray = 0.6, cover = 0.95, wind = 1, rain = true },
}

---------------------------------------------------------------- Mưa

-- Camera nhìn từ trên xuống nên hạt ParticleEmitter gần như không thấy, lại bị Roblox giảm số lượng theo
-- mức đồ họa. Vì vậy mưa là các vệt Part tái sử dụng, rơi xiên theo gió quanh điểm camera đang nhìn.
local DROPS = 260
local RIPPLES = 70
local RIPPLE_TIME = 0.4
local DROP_LENGTH = 7
local FALL = Vector3.new(16, -95, 7) -- vận tốc rơi (studs/giây)

local rainFolder = Instance.new("Folder")
rainFolder.Name = "Rain"

local function rainPart(name, transparency)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = rgb(205, 222, 248)
	part.Transparency = transparency
	part.Parent = rainFolder
	return part
end

-- Vị trí mỗi giọt: x, z tính theo điểm nhìn (-1..1), y là độ cao thật.
local drops, dropParts, dropFrames = {}, {}, {}
for i = 1, DROPS do
	drops[i] = { x = math.random() * 2 - 1, z = math.random() * 2 - 1, y = math.random() * 50, speed = 0.85 + math.random() * 0.3 }
	dropParts[i] = rainPart("Drop", 0.45 + math.random() * 0.25)
	dropFrames[i] = CFrame.new(0, -100, 0)
end

local ripples = {}
for i = 1, RIPPLES do
	local part = rainPart("Ripple", 1)
	part.Shape = Enum.PartType.Cylinder
	ripples[i] = { part = part, age = RIPPLE_TIME }
end
local nextRipple = 1

-- Hơi nước là là mặt đất.
local mistSheet = Instance.new("Part")
mistSheet.Name = "Mist"
mistSheet.Size = Vector3.new(150, 1, 150)
mistSheet.Transparency = 1
mistSheet.Anchored = true
mistSheet.CanCollide = false
mistSheet.CanQuery = false
mistSheet.CanTouch = false
mistSheet.CastShadow = false
mistSheet.Parent = rainFolder
local mist = Instance.new("ParticleEmitter")
mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
mist.Color = ColorSequence.new(rgb(190, 202, 220))
mist.Size = NumberSequence.new(6, 14)
mist.Transparency = NumberSequence.new(0.93, 1)
mist.Lifetime = NumberRange.new(2, 3.5)
mist.Speed = NumberRange.new(0.5, 1.5)
mist.Rate = 22
mist.Acceleration = Vector3.new(2, 0, 1)
mist.EmissionDirection = Enum.NormalId.Top
mist.SpreadAngle = Vector2.new(30, 30)
mist.Parent = mistSheet

local raining = false
local dropWidth = 0
local FALL_ROTATION = CFrame.lookAt(Vector3.new(0, 0, 0), FALL)

local function splash(x, z, width)
	local ripple = ripples[nextRipple]
	nextRipple = nextRipple % RIPPLES + 1
	ripple.age = 0
	ripple.width = width
	ripple.part.CFrame = CFrame.new(x, 0.12, z) * CFrame.Angles(0, 0, math.pi / 2)
end

RunService.RenderStepped:Connect(function(dt)
	if not raining then
		return
	end
	local camera = workspace.CurrentCamera
	local focus = camera.Focus.Position
	local distance = (camera.CFrame.Position - focus).Magnitude
	local reach = math.clamp(distance * 0.95, 25, 130)
	local top = math.clamp(distance * 0.5, 15, 60)
	-- Camera càng xa thì vệt mưa càng to để luôn nhìn thấy.
	local width = math.clamp(distance * 0.0016, 0.05, 0.3)
	if math.abs(width - dropWidth) > dropWidth * 0.15 then
		dropWidth = width
		for _, part in ipairs(dropParts) do
			part.Size = Vector3.new(width, width, math.clamp(distance * 0.07, 2.5, DROP_LENGTH))
		end
	end
	for i, drop in ipairs(drops) do
		drop.y = drop.y + FALL.Y * drop.speed * dt
		if drop.y <= 0 then
			if i % 2 == 0 then
				splash(focus.X + drop.x * reach, focus.Z + drop.z * reach, width)
			end
			drop.x = math.random() * 2 - 1
			drop.z = math.random() * 2 - 1
			drop.y = top * (0.8 + math.random() * 0.4)
		end
		-- Lùi ngược gió theo độ cao còn lại, nên giọt rơi đúng vào điểm x, z.
		local remain = drop.y / -FALL.Y
		dropFrames[i] = CFrame.new(focus.X + drop.x * reach - FALL.X * remain, drop.y, focus.Z + drop.z * reach - FALL.Z * remain) * FALL_ROTATION
	end
	workspace:BulkMoveTo(dropParts, dropFrames, Enum.BulkMoveMode.FireCFrameChanged)
	for _, ripple in ipairs(ripples) do
		if ripple.age < RIPPLE_TIME then
			ripple.age = ripple.age + dt
			local progress = math.min(1, ripple.age / RIPPLE_TIME)
			local size = ripple.width * (2 + progress * 9)
			ripple.part.Size = Vector3.new(0.05, size, size)
			ripple.part.Transparency = 0.5 + progress * 0.5
		end
	end
	mistSheet.CFrame = CFrame.new(focus.X, -0.2, focus.Z)
end)

local clouds = Instance.new("Clouds")
clouds.Cover = 0.45
clouds.Density = 0.6
clouds.Parent = workspace.Terrain

local function playThunder()
	local config = SoundConfig.Effects.Thunder
	local sound = Instance.new("Sound")
	sound.SoundId = config.ids[math.random(1, #config.ids)]
	sound.Volume = config.volume
	sound.Parent = SoundService
	sound:Play()
	Debris:AddItem(sound, 10)
end

-- Tia sét gấp khúc ở rìa bản đồ.
local function drawBolt()
	local angle = math.random() * math.pi * 2
	local point = Vector3.new(math.cos(angle) * 210, 130, math.sin(angle) * 210)
	while point.Y > 0 do
		local nextPoint = point + Vector3.new(math.random(-12, 12), -math.random(14, 24), math.random(-12, 12))
		local bolt = Instance.new("Part")
		bolt.Name = "Bolt"
		bolt.Anchored = true
		bolt.CanCollide = false
		bolt.CanQuery = false
		bolt.CastShadow = false
		bolt.Material = Enum.Material.Neon
		bolt.Color = rgb(225, 235, 255)
		bolt.Size = Vector3.new(0.9, 0.9, (nextPoint - point).Magnitude)
		bolt.CFrame = CFrame.lookAt(point:Lerp(nextPoint, 0.5), nextPoint)
		bolt.Parent = workspace
		TweenService:Create(bolt, TweenInfo.new(0.35), { Transparency = 1 }):Play()
		Debris:AddItem(bolt, 0.4)
		point = nextPoint
	end
end

-- Chớp sáng hai nhịp rồi mờ dần, tiếng sấm tới sau.
local function lightning()
	drawBolt()
	grading.Brightness = 0.14
	task.delay(0.1, function()
		grading.Brightness = 0.04
		task.wait(0.06)
		grading.Brightness = 0.16
		TweenService:Create(grading, TweenInfo.new(0.5), { Brightness = 0 }):Play()
	end)
	task.delay(0.5 + math.random() * 1.2, playThunder)
end

---------------------------------------------------------------- Âm nền

local ambience = {}
for name, config in pairs(SoundConfig.Ambience) do
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = config.id
	sound.Looped = true
	sound.Volume = 0
	sound.Parent = SoundService
	sound:Play()
	ambience[name] = sound
end

local function setAmbience(name, level)
	TweenService:Create(ambience[name], TRANSITION, { Volume = SoundConfig.Ambience[name].volume * level }):Play()
end

---------------------------------------------------------------- Áp dụng

local function refresh()
	local base = GameState:GetAttribute("Phase") == "Wave" and NIGHT or DAY
	local weather = WEATHER[GameState:GetAttribute("Weather") or "Sunny"] or WEATHER.Sunny
	local gray = base == NIGHT and rgb(84, 92, 116) or rgb(176, 182, 190)
	TweenService:Create(Lighting, TRANSITION, {
		ClockTime = base.ClockTime,
		Brightness = base.Brightness * weather.dim,
		Ambient = base.Ambient,
		OutdoorAmbient = base.OutdoorAmbient,
		ExposureCompensation = base.exposure,
	}):Play()
	TweenService:Create(atmosphere, TRANSITION, {
		Density = weather.density,
		Haze = weather.haze,
		Color = base.haze:Lerp(gray, weather.gray),
	}):Play()
	TweenService:Create(grading, TRANSITION, {
		TintColor = base.tint,
		Saturation = 0.12 - weather.gray * 0.2,
	}):Play()
	sunRays.Intensity = weather.gray > 0 and 0 or base.rays
	TweenService:Create(clouds, TRANSITION, { Cover = weather.cover, Color = rgb(255, 255, 255):Lerp(gray, weather.gray) }):Play()
	raining = weather.rain == true
	rainFolder.Parent = raining and workspace or nil
	-- Trời mưa thì chim và dế im tiếng.
	local calm = raining and 0 or 1
	setAmbience("Birds", base == DAY and calm or 0)
	setAmbience("Crickets", base == NIGHT and calm or 0)
	setAmbience("Rain", 1 - calm)
	setAmbience("Wind", weather.wind)
end

GameState:GetAttributeChangedSignal("Phase"):Connect(refresh)
GameState:GetAttributeChangedSignal("Weather"):Connect(refresh)
refresh()

while true do
	task.wait(7 + math.random() * 10)
	if raining then
		lightning()
	end
end
