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
local RAIN_HEIGHT = 55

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

-- Ánh sáng nền theo ngày và đêm. Đêm phải đủ sáng để phân biệt được quân ta và địch.
local DAY = {
	ClockTime = 14.3, Brightness = 2.6, Ambient = rgb(112, 112, 120), OutdoorAmbient = rgb(140, 142, 150),
	haze = rgb(199, 214, 232), tint = rgb(255, 250, 240), rays = 0.08, exposure = 0,
}
local NIGHT = {
	ClockTime = 22.5, Brightness = 2.4, Ambient = rgb(120, 130, 170), OutdoorAmbient = rgb(140, 152, 200),
	haze = rgb(52, 62, 98), tint = rgb(206, 218, 255), rays = 0, exposure = 0.7,
}

-- density: độ dày sương; dim: nhân độ sáng; gray: kéo màu trời về xám.
local WEATHER = {
	Sunny = { density = 0.22, haze = 0.8, dim = 1, gray = 0 },
	Clear = { density = 0.2, haze = 0.6, dim = 1, gray = 0 },
	Cloudy = { density = 0.3, haze = 2, dim = 0.75, gray = 0.5 },
	Fog = { density = 0.46, haze = 3, dim = 0.8, gray = 0.6 },
	Storm = { density = 0.38, haze = 2.4, dim = 0.8, gray = 0.75, rain = true },
}

---------------------------------------------------------------- Mưa

local cloud = Instance.new("Part")
cloud.Name = "RainCloud"
cloud.Size = Vector3.new(150, 1, 150)
cloud.Transparency = 1
cloud.Anchored = true
cloud.CanCollide = false
cloud.CanQuery = false
cloud.CanTouch = false
cloud.CastShadow = false
local rain = Instance.new("ParticleEmitter")
rain.Texture = "rbxasset://textures/particles/sparkles_main.dds"
rain.Color = ColorSequence.new(rgb(190, 208, 235))
rain.Size = NumberSequence.new(0.35)
rain.Squash = NumberSequence.new(3)
rain.Transparency = NumberSequence.new(0.35)
rain.Lifetime = NumberRange.new(0.5, 0.65)
rain.Speed = NumberRange.new(95, 115)
rain.Rate = 900
rain.EmissionDirection = Enum.NormalId.Bottom
rain.Orientation = Enum.ParticleOrientation.VelocityParallel
rain.SpreadAngle = Vector2.new(4, 4)
rain.Enabled = false
rain.Parent = cloud
cloud.Parent = workspace

RunService.RenderStepped:Connect(function()
	if rain.Enabled then
		local focus = workspace.CurrentCamera.Focus.Position
		cloud.CFrame = CFrame.new(focus.X, RAIN_HEIGHT, focus.Z)
	end
end)

local function playThunder()
	local config = SoundConfig.Thunder
	local sound = Instance.new("Sound")
	sound.SoundId = config.id
	sound.Volume = config.volume
	sound.PlaybackSpeed = config.speed
	sound.Parent = SoundService
	sound:Play()
	Debris:AddItem(sound, 8)
end

-- Chớp sáng rồi mờ dần, tiếng sấm tới sau.
local function lightning()
	grading.Brightness = 0.22
	TweenService:Create(grading, TweenInfo.new(0.5), { Brightness = 0 }):Play()
	task.delay(0.6, playThunder)
end

---------------------------------------------------------------- Áp dụng

local function refresh()
	local base = GameState:GetAttribute("Phase") == "Wave" and NIGHT or DAY
	local weather = WEATHER[GameState:GetAttribute("Weather") or "Sunny"] or WEATHER.Sunny
	local gray = base == NIGHT and rgb(60, 66, 84) or rgb(150, 156, 164)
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
	rain.Enabled = weather.rain == true
end

GameState:GetAttributeChangedSignal("Phase"):Connect(refresh)
GameState:GetAttributeChangedSignal("Weather"):Connect(refresh)
refresh()

while true do
	task.wait(5 + math.random() * 8)
	if rain.Enabled then
		lightning()
	end
end
