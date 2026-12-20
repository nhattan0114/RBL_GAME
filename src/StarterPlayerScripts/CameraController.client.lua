-- Camera chỉ huy nhìn từ trên xuống. Phím V chuyển qua lại với camera nhân vật thông thường.
-- WASD/mũi tên: di chuyển, Q/E: xoay, lăn chuột: thu phóng, H: về Lâu Đài. Cảm ứng: kéo để di chuyển, chụm để thu phóng.
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local ClientBus = require(ReplicatedStorage.Shared.ClientBus)

local LIMIT = GameConfig.MAP_HALF_CELLS * GameConfig.GRID_SIZE
local MIN_ZOOM, MAX_ZOOM = 35, 190
local PITCH = math.rad(56)
local ACTION = "CommanderCameraMove"

local enabled = false
local focus = Vector3.new(0, 0, 0)
local DEFAULT_ZOOM = 110
local zoom, targetZoom = DEFAULT_ZOOM, DEFAULT_ZOOM
local yaw, targetYaw = 0, 0
local shake = 0 -- độ rung còn lại, giảm dần về 0

local MOVE_KEYS = {
	{ Enum.KeyCode.W, 0, -1 }, { Enum.KeyCode.Up, 0, -1 },
	{ Enum.KeyCode.S, 0, 1 }, { Enum.KeyCode.Down, 0, 1 },
	{ Enum.KeyCode.A, -1, 0 }, { Enum.KeyCode.Left, -1, 0 },
	{ Enum.KeyCode.D, 1, 0 }, { Enum.KeyCode.Right, 1, 0 },
}

-- Di chuyển theo hướng nhìn hiện tại của camera.
local function pan(x, z)
	local offset = CFrame.Angles(0, yaw, 0) * Vector3.new(x, 0, z)
	focus = Vector3.new(
		math.clamp(focus.X + offset.X, -LIMIT, LIMIT),
		0,
		math.clamp(focus.Z + offset.Z, -LIMIT, LIMIT)
	)
end

local function readKeyboard(dt)
	if UserInputService:GetFocusedTextBox() then
		return
	end
	local x, z = 0, 0
	for _, entry in ipairs(MOVE_KEYS) do
		if UserInputService:IsKeyDown(entry[1]) then
			x = x + entry[2]
			z = z + entry[3]
		end
	end
	if x ~= 0 or z ~= 0 then
		local speed = zoom * 0.9 * dt
		pan(x * speed, z * speed)
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.Q) then
		targetYaw = targetYaw - 1.8 * dt
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.E) then
		targetYaw = targetYaw + 1.8 * dt
	end
end

local function update(dt)
	readKeyboard(dt)
	local alpha = 1 - math.exp(-12 * dt)
	zoom = zoom + (targetZoom - zoom) * alpha
	yaw = yaw + (targetYaw - yaw) * alpha

	local camera = workspace.CurrentCamera
	local offset = CFrame.Angles(0, yaw, 0) * Vector3.new(0, math.sin(PITCH) * zoom, math.cos(PITCH) * zoom)
	camera.CameraType = Enum.CameraType.Scriptable
	shake = shake * math.exp(-7 * dt)
	local jitter = Vector3.new(0, 0, 0)
	if shake > 0.02 then
		jitter = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * shake
	end
	camera.CFrame = CFrame.lookAt(focus + offset + jitter, focus + jitter)
	camera.Focus = CFrame.new(focus)
end

local function sink()
	return Enum.ContextActionResult.Sink
end

local function setEnabled(value)
	if enabled == value then
		return
	end
	enabled = value
	GuiService.TouchControlsEnabled = not value
	if value then
		-- Chặn WASD tới nhân vật trong lúc điều khiển camera.
		local keys = {}
		for _, entry in ipairs(MOVE_KEYS) do
			table.insert(keys, entry[1])
		end
		ContextActionService:BindActionAtPriority(ACTION, sink, false, 3000, table.unpack(keys))
		RunService:BindToRenderStep(ACTION, Enum.RenderPriority.Camera.Value + 1, update)
	else
		ContextActionService:UnbindAction(ACTION)
		RunService:UnbindFromRenderStep(ACTION)
		workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
	end
end

-- Đưa camera về góc nhìn ban đầu quanh Lâu Đài, xoay theo chiều ngắn nhất.
local function recenter()
	focus = Vector3.new(0, 0, 0)
	targetZoom = DEFAULT_ZOOM
	yaw = (yaw + math.pi) % (2 * math.pi) - math.pi
	targetYaw = 0
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.V then
		setEnabled(not enabled)
	elseif enabled and input.KeyCode == Enum.KeyCode.H then
		recenter()
	end
end)

UserInputService.InputChanged:Connect(function(input, processed)
	if enabled and not processed and input.UserInputType == Enum.UserInputType.MouseWheel then
		targetZoom = math.clamp(targetZoom * (1 - input.Position.Z * 0.12), MIN_ZOOM, MAX_ZOOM)
	end
end)

-- Va chạm mạnh ở gần tâm nhìn thì rung nhiều hơn.
ClientBus.Shake:Connect(function(strength, position)
	local distance = (position - focus).Magnitude
	shake = math.max(shake, strength * math.clamp(1 - distance / 160, 0, 1))
end)

local lastTranslation = nil
UserInputService.TouchPan:Connect(function(_, translation, _, state, processed)
	if not enabled or processed then
		return
	end
	if state == Enum.UserInputState.Begin then
		lastTranslation = translation
	elseif state == Enum.UserInputState.Change and lastTranslation then
		local delta = translation - lastTranslation
		lastTranslation = translation
		local scale = zoom / 500
		pan(-delta.X * scale, -delta.Y * scale)
	else
		lastTranslation = nil
	end
end)

local pinchZoom = nil
UserInputService.TouchPinch:Connect(function(_, scale, _, state, processed)
	if not enabled or processed then
		return
	end
	if state == Enum.UserInputState.Begin then
		pinchZoom = targetZoom
	elseif pinchZoom and scale > 0 then
		targetZoom = math.clamp(pinchZoom / scale, MIN_ZOOM, MAX_ZOOM)
	end
end)

setEnabled(true)
