-- Mô phỏng tối giản API Roblox để chạy toàn bộ game bằng Lua 5.3+ (không cần Studio).
-- Nghiêm ngặt: đọc/ghi thuộc tính không có trong danh sách sẽ báo lỗi, giống Roblox.
local Mock = { errors = {}, warnings = {}, store = {}, storeFails = false }

---------------------------------------------------------------- Bổ sung thư viện Luau
table.clear = function(t) for k in pairs(t) do t[k] = nil end end
table.find = function(t, v) for i, x in ipairs(t) do if x == v then return i end end end
table.clone = function(t) local r = {} for k, v in pairs(t) do r[k] = v end return r end
math.clamp = function(x, a, b) assert(a <= b, "clamp: max < min") return x < a and a or (x > b and b or x) end

local now = 0
os.clock = function() return now end
warn = function(...)
	local parts = {}
	for _, v in ipairs({ ... }) do table.insert(parts, tostring(v)) end
	table.insert(Mock.warnings, table.concat(parts, " "))
end

---------------------------------------------------------------- Kiểu dữ liệu
local function valueType(name, methods)
	local mt = { __type = name }
	mt.__index = function(self, key)
		local method = methods[key]
		if method ~= nil then return method end
		local getter = methods["get" .. tostring(key)]
		if getter then return getter(self) end
		error(name .. " không có trường " .. tostring(key), 2)
	end
	return mt
end

local V3, CF = {}, {}
local v3mt, cfmt = valueType("Vector3", V3), valueType("CFrame", CF)
local function v3(x, y, z)
	assert(type(x) == "number" and type(y) == "number" and type(z) == "number", "Vector3.new cần số")
	assert(x == x and y == y and z == z, "Vector3 NaN")
	return setmetatable({ X = x, Y = y, Z = z }, v3mt)
end
V3.getMagnitude = function(a) return math.sqrt(a.X ^ 2 + a.Y ^ 2 + a.Z ^ 2) end
V3.getUnit = function(a) local m = a.Magnitude return v3(a.X / m, a.Y / m, a.Z / m) end
V3.Lerp = function(a, b, t) return a + (b - a) * t end
V3.Cross = function(a, b) return v3(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end
v3mt.__add = function(a, b) return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
v3mt.__sub = function(a, b) return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
v3mt.__unm = function(a) return v3(-a.X, -a.Y, -a.Z) end
v3mt.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
v3mt.__mul = function(a, b)
	if type(a) == "number" then a, b = b, a end
	if type(b) == "number" then return v3(a.X * b, a.Y * b, a.Z * b) end
	return v3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
Vector3 = { new = function(x, y, z) return v3(x or 0, y or 0, z or 0) end }

-- r: ma trận xoay 3x3 theo hàng
local function cf(p, r) return setmetatable({ p = p, r = r }, cfmt) end
local IDENTITY = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
local function rotate(r, v)
	return v3(r[1] * v.X + r[2] * v.Y + r[3] * v.Z, r[4] * v.X + r[5] * v.Y + r[6] * v.Z, r[7] * v.X + r[8] * v.Y + r[9] * v.Z)
end
local function matmul(a, b)
	local out = {}
	for i = 0, 2 do for j = 1, 3 do
		out[i * 3 + j] = a[i * 3 + 1] * b[j] + a[i * 3 + 2] * b[3 + j] + a[i * 3 + 3] * b[6 + j]
	end end
	return out
end
local function transpose(r) return { r[1], r[4], r[7], r[2], r[5], r[8], r[3], r[6], r[9] } end
CF.getPosition = function(c) return c.p end
CF.getX = function(c) return c.p.X end
CF.getY = function(c) return c.p.Y end
CF.getZ = function(c) return c.p.Z end
CF.getLookVector = function(c) return rotate(c.r, v3(0, 0, -1)) end
CF.Inverse = function(c) local t = transpose(c.r) return cf(-rotate(t, c.p), t) end
CF.Lerp = function(a, b, t) return cf(a.p:Lerp(b.p, t), t > 0.5 and b.r or a.r) end
cfmt.__mul = function(a, b)
	if getmetatable(b) == v3mt then return rotate(a.r, b) + a.p end
	return cf(rotate(a.r, b.p) + a.p, matmul(a.r, b.r))
end
cfmt.__add = function(a, b) return cf(a.p + b, a.r) end
CFrame = {
	new = function(x, y, z)
		if type(x) == "table" then assert(y == nil) return cf(x, IDENTITY) end
		return cf(v3(x or 0, y or 0, z or 0), IDENTITY)
	end,
	Angles = function(x, y, z)
		local cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
		return cf(v3(0, 0, 0), matmul(matmul({ 1, 0, 0, 0, cx, -sx, 0, sx, cx }, { cy, 0, sy, 0, 1, 0, -sy, 0, cy }), { cz, -sz, 0, sz, cz, 0, 0, 0, 1 }))
	end,
	lookAt = function(at, target)
		local look = (target - at)
		assert(look.Magnitude > 0, "lookAt: hai điểm trùng nhau")
		look = look.Unit
		local up = math.abs(look.Y) > 0.999 and v3(0, 0, 1) or v3(0, 1, 0)
		local right = look:Cross(up).Unit
		up = right:Cross(look)
		return cf(at, { right.X, up.X, -look.X, right.Y, up.Y, -look.Y, right.Z, up.Z, -look.Z })
	end,
}

local function simple(name, fields, methods)
	local mt = valueType(name, methods or {})
	return function(...)
		local out, args = {}, { ... }
		for i, field in ipairs(fields) do out[field] = args[i] or 0 end
		return setmetatable(out, mt)
	end, mt
end
local vec2, vec2mt = simple("Vector2", { "X", "Y" })
vec2mt.__sub = function(a, b) return vec2(a.X - b.X, a.Y - b.Y) end
Vector2 = { new = vec2 }
local color
color = simple("Color3", { "R", "G", "B" }, {
	Lerp = function(a, b, t) return color(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t) end,
})
Color3 = { new = color, fromRGB = function(r, g, b) assert(r and g and b) return color(r / 255, g / 255, b / 255) end }
UDim = { new = simple("UDim", { "Scale", "Offset" }) }
local udim2 = simple("UDim2", { "X", "Y" })
UDim2 = {
	new = function(a, b, c, d) assert(a and b and c and d, "UDim2.new cần 4 số") return udim2(UDim.new(a, b), UDim.new(c, d)) end,
	fromScale = function(x, y) return udim2(UDim.new(x, 0), UDim.new(y, 0)) end,
	fromOffset = function(x, y) return udim2(UDim.new(0, x), UDim.new(0, y)) end,
}
ColorSequence = { new = simple("ColorSequence", { "a", "b" }) }
NumberSequence = { new = simple("NumberSequence", { "a", "b" }) }
NumberRange = { new = simple("NumberRange", { "Min", "Max" }) }
TweenInfo = { new = simple("TweenInfo", { "Time" }) }
RaycastParams = { new = function() return { FilterType = false, FilterDescendantsInstances = {} } end }
local reseeds = {}
-- Đặt lại mọi Random không có hạt giống, để kết quả một test không phụ thuộc các test chạy trước.
function Mock.reseed(seed)
	for _, set in ipairs(reseeds) do set(seed) end
end
Random = { new = function(seed)
	local state = seed or 12345
	if not seed then table.insert(reseeds, function(value) state = value end) end
	local function nextValue()
		state = (state * 1103515245 + 12345) % 2147483648
		return state / 2147483648
	end
	return {
		NextNumber = function(_, a, b) return a + nextValue() * (b - a) end,
		NextInteger = function(_, a, b) return a + math.floor(nextValue() * (b - a + 1)) end,
	}
end }

local enumItems = {}
Enum = setmetatable({}, { __index = function(_, enumName)
	return setmetatable({}, { __index = function(_, item)
		local key = enumName .. "." .. item
		enumItems[key] = enumItems[key] or setmetatable({ Name = item, Value = item == "Camera" and 200 or 0, EnumName = enumName },
			{ __type = "EnumItem", __tostring = function() return key end })
		return enumItems[key]
	end })
end })

typeof = function(value)
	local mt = type(value) == "table" and getmetatable(value)
	return mt and mt.__type or type(value)
end

---------------------------------------------------------------- Bộ lập lịch
local threads = {}
local function resume(co, ...)
	local ok, err = coroutine.resume(co, ...)
	if not ok then table.insert(Mock.errors, debug.traceback(co, tostring(err))) return end
	if coroutine.status(co) ~= "dead" then table.insert(threads, { at = now + (err or 0), co = co }) end
end
task = {
	defer = function(f, ...) local co = coroutine.create(f) resume(co, ...) return co end,
	spawn = function(f, ...) local co = coroutine.create(f) resume(co, ...) return co end,
	delay = function(t, f, ...)
		local args = { ... }
		assert(type(t) == "number")
		table.insert(threads, { at = now + t, co = coroutine.create(function() f(table.unpack(args)) end) })
	end,
	wait = function(t) local start = now coroutine.yield(math.max(t or 0, 1e-3)) return now - start end,
}

local function newSignal()
	local signal = { handlers = {} }
	function signal:Connect(f)
		assert(type(f) == "function")
		local connection = { Connected = true }
		table.insert(self.handlers, { f = f, c = connection })
		function connection.Disconnect() connection.Connected = false end
		return connection
	end
	function signal:Fire(...)
		for _, h in ipairs(table.clone(self.handlers)) do
			if h.c.Connected then task.spawn(h.f, ...) end
		end
	end
	return signal
end

---------------------------------------------------------------- Instance
local BASE_PART = { Size = v3(4, 1, 2), CFrame = CFrame.new(), Color = color(), Material = false, Anchored = false,
	CanCollide = true, CanQuery = true, CanTouch = true, CastShadow = true, Transparency = 0, Massless = false,
	TopSurface = false, BottomSurface = false }
local GUI_OBJECT = { Size = UDim2.new(0, 0, 0, 0), Position = UDim2.new(0, 0, 0, 0), AnchorPoint = vec2(0, 0), Visible = true,
	BackgroundColor3 = color(), BackgroundTransparency = 0, BorderSizePixel = 1, LayoutOrder = 0, ZIndex = 1, Active = false,
	AutomaticSize = false }
local TEXT = { Text = "Label", Font = false, TextSize = 14, TextColor3 = color(), TextWrapped = false, TextXAlignment = false,
	TextYAlignment = false, TextStrokeTransparency = 1 }
local function merge(...)
	local out = {}
	for _, t in ipairs({ ... }) do for k, v in pairs(t) do out[k] = v end end
	return out
end
local NIL = {}
local CLASSES = {
	PlayerGui = {}, UIStroke = { Color = color(), Thickness = 1 }, CornerWedgePart = BASE_PART, Decal = { Face = false, Texture = "" },
	Attachment = { Position = v3(0, 0, 0) }, Clouds = { Cover = 0.5, Density = 0.7, Color = color() },
	Trail = { Attachment0 = NIL, Attachment1 = NIL, Color = false, Transparency = false, Lifetime = 2, LightEmission = 0, FaceCamera = false, Enabled = true },
	DataModel = {}, Workspace = { CurrentCamera = NIL, StreamingEnabled = true }, ReplicatedStorage = {}, ServerScriptService = {},
	StarterGui = {}, StarterPlayer = {}, StarterPlayerScripts = {}, Folder = {}, RemoteEvent = {}, SoundService = {},
	Lighting = { ClockTime = 14, Brightness = 2, ExposureCompensation = 0, Ambient = color(), OutdoorAmbient = color() }, Terrain = {},
	Atmosphere = { Density = 0.3, Offset = 0, Haze = 0, Glare = 0, Color = color() }, BloomEffect = { Intensity = 1, Size = 24, Threshold = 1 },
	ColorCorrectionEffect = { Contrast = 0, Saturation = 0, Brightness = 0, TintColor = color() }, SunRaysEffect = { Intensity = 0, Spread = 1 },
	ModuleScript = { Source = "" }, Script = { Source = "" }, LocalScript = { Source = "" },
	Model = { PrimaryPart = NIL }, Part = merge(BASE_PART, { Shape = false }), WedgePart = BASE_PART,
	SpecialMesh = { MeshType = false, Scale = v3(1, 1, 1) },
	SpawnLocation = merge(BASE_PART, { Neutral = true, Duration = 10 }),
	PathfindingModifier = { Label = "", PassThrough = false }, PointLight = { Color = color(), Range = 8, Brightness = 1, Enabled = true },
	Motor6D = { Part0 = NIL, Part1 = NIL, C0 = CFrame.new(), C1 = CFrame.new() },
	IntValue = { Value = 0 }, Player = { UserId = 1, DisplayName = "", Character = NIL }, Players = { LocalPlayer = NIL },
	Camera = { CFrame = CFrame.new(), Focus = CFrame.new(), CameraType = false, ViewportSize = vec2(1280, 720) },
	Highlight = { FillColor = color(), OutlineColor = color(), FillTransparency = 0.5, OutlineTransparency = 0, Adornee = NIL },
	ScreenGui = { ResetOnSpawn = true, DisplayOrder = 0, Enabled = true, IgnoreGuiInset = false },
	BillboardGui = { Size = UDim2.new(0, 0, 0, 0), StudsOffsetWorldSpace = v3(0, 0, 0), AlwaysOnTop = false, MaxDistance = 0, Adornee = NIL, Enabled = true },
	Frame = GUI_OBJECT, TextLabel = merge(GUI_OBJECT, TEXT), TextButton = merge(GUI_OBJECT, TEXT, { AutoButtonColor = true }),
	UICorner = { CornerRadius = UDim.new(0, 8) }, UIScale = { Scale = 1 }, UISizeConstraint = { MaxSize = vec2(), MinSize = vec2() },
	UIListLayout = { Padding = UDim.new(0, 0), SortOrder = false, FillDirection = false, HorizontalAlignment = false, VerticalAlignment = false },
	Sound = { SoundId = "", Volume = 0.5, PlaybackSpeed = 1, RollOffMaxDistance = 1, RollOffMinDistance = 1, Looped = false },
	ParticleEmitter = { Texture = "", Color = false, Size = false, Transparency = false, Lifetime = false, Speed = false, SpreadAngle = false, Enabled = true,
		Squash = false, Rate = 20, EmissionDirection = false, Orientation = false, LightEmission = 0, Acceleration = v3(0, 0, 0) },
	Fire = { Size = 5, Heat = 9, Enabled = true, Color = color() },
}
local SIGNALS = {
	Instance = { ChildAdded = 1, ChildRemoved = 1, AttributeChanged = 1 }, TextButton = { Activated = 1 },
	RemoteEvent = { OnServerEvent = 1, OnClientEvent = 1 }, Players = { PlayerAdded = 1, PlayerRemoving = 1 },
}
local state = setmetatable({}, { __mode = "k" })
local methods, instanceMt = {}, { __type = "Instance" }

local function create(class)
	assert(CLASSES[class], "Lớp không có trong mock: " .. tostring(class))
	local instance = setmetatable({}, instanceMt)
	local props = {}
	for k, v in pairs(CLASSES[class]) do props[k] = v end
	state[instance] = { class = class, props = props, children = {}, attributes = {}, signals = {}, changed = {}, name = class }
	return instance
end
Mock.create = create
Instance = { new = function(class) return create(class) end }

instanceMt.__tostring = function(self) return state[self].name end
instanceMt.__index = function(self, key)
	local s = state[self]
	if key == "Name" then return s.name elseif key == "Parent" then return s.parent elseif key == "ClassName" then return s.class end
	local value = s.props[key]
	if value ~= nil then
		if value == NIL then return nil end
		return value
	end
	if key == "Position" and s.props.CFrame and s.props.Size then return s.props.CFrame.Position end
	if methods[key] then return methods[key] end
	if (SIGNALS[s.class] or {})[key] or SIGNALS.Instance[key] then
		s.signals[key] = s.signals[key] or newSignal()
		return s.signals[key]
	end
	local child = methods.FindFirstChild(self, key)
	if child then return child end
	error(tostring(key) .. " is not a valid member of " .. s.class .. " \"" .. s.name .. "\"", 2)
end
local READ_TYPES = { number = "number", string = "string", boolean = "boolean", Vector3 = "Vector3", CFrame = "CFrame", Color3 = "Color3", UDim2 = "UDim2", UDim = "UDim", Vector2 = "Vector2" }
instanceMt.__newindex = function(self, key, value)
	local s = state[self]
	if key == "Name" then s.name = value return end
	if key == "Parent" then
		if s.destroyed and value ~= nil then error("Parent của " .. s.name .. " đã khóa (Destroyed)", 2) end
		if s.parent == value then return end
		local old = s.parent
		if old then
			local list = state[old].children
			table.remove(list, table.find(list, self))
		end
		s.parent = value
		if value then table.insert(state[value].children, self) end
		if old then old.ChildRemoved:Fire(self) end
		if value then value.ChildAdded:Fire(self) end
		return
	end
	local current = s.props[key]
	if current == nil then error(tostring(key) .. " is not a valid member of " .. s.class .. " (gán)", 2) end
	if value == nil and current ~= NIL and typeof(current) ~= "Instance" then error("Không thể gán nil cho " .. key, 2) end
	local expected = READ_TYPES[typeof(current)]
	if expected and typeof(value) ~= expected then
		error(("%s.%s cần %s, nhận %s"):format(s.class, key, expected, typeof(value)), 2)
	end
	if type(current) == "boolean" and expected and typeof(CLASSES[s.class][key]) == "boolean" and typeof(value) ~= "boolean" then
		error(key .. " cần boolean", 2)
	end
	if value == nil then value = NIL end
	s.props[key] = value
	if current ~= value and s.changed[key] then s.changed[key]:Fire() end
end
-- Thuộc tính kiểu Enum được khai báo là `false` trong CLASSES: cho phép gán EnumItem.
do
	local strict = instanceMt.__newindex
	instanceMt.__newindex = function(self, key, value)
		local s = state[self]
		if typeof(value) == "EnumItem" and CLASSES[s.class][key] == false then s.props[key] = value return end
		if CLASSES[s.class][key] == false and typeof(value) ~= "boolean" and typeof(s.props[key]) == "boolean" then s.props[key] = value return end
		return strict(self, key, value)
	end
end

function methods.SetCore() end
function methods.SetCoreGuiEnabled() end
function methods.IsDescendantOf(self, root)
	local node = state[self].parent
	while node do
		if node == root then return true end
		node = state[node].parent
	end
	return false
end
function methods.FindFirstChild(self, name)
	for _, child in ipairs(state[self].children) do if state[child].name == name then return child end end
end
function methods.WaitForChild(self, name, timeout)
	local waited = 0
	while true do
		local child = methods.FindFirstChild(self, name)
		if child then return child end
		waited = waited + 0.05
		if waited > (timeout or 30) then
			if timeout then return nil end
			error("Infinite yield: " .. state[self].name .. ":WaitForChild(" .. name .. ")")
		end
		task.wait(0.05)
	end
end
function methods.GetChildren(self) return table.clone(state[self].children) end
function methods.GetDescendants(self)
	local out = {}
	local function walk(node) for _, c in ipairs(state[node].children) do table.insert(out, c) walk(c) end end
	walk(self)
	return out
end
function methods.IsA(self, class)
	local own = state[self].class
	return own == class or class == "Instance" or (class == "BasePart" and (own == "Part" or own == "WedgePart" or own == "CornerWedgePart" or own == "SpawnLocation"))
end
function methods.SetAttribute(self, name, value)
	local s = state[self]
	local kind = typeof(value)
	assert(kind == "nil" or kind == "number" or kind == "string" or kind == "boolean" or kind == "Vector3", "Attribute không hỗ trợ " .. kind)
	if s.attributes[name] == value then return end
	s.attributes[name] = value
	if s.changed["@" .. name] then s.changed["@" .. name]:Fire() end
	if s.signals.AttributeChanged then s.signals.AttributeChanged:Fire(name) end
end
function methods.GetAttribute(self, name) return state[self].attributes[name] end
local function changedSignal(self, key)
	local s = state[self]
	s.changed[key] = s.changed[key] or newSignal()
	return s.changed[key]
end
function methods.GetAttributeChangedSignal(self, name) return changedSignal(self, "@" .. name) end
function methods.GetPropertyChangedSignal(self, name) return changedSignal(self, name) end
function methods.Destroy(self)
	if state[self].destroyed then return end
	self.Parent = nil
	state[self].destroyed = true
	for _, child in ipairs(methods.GetChildren(self)) do methods.Destroy(child) end
end
function methods.Clone(self)
	local map = {}
	local function copy(node)
		local s, new = state[node], create(state[node].class)
		map[node] = new
		state[new].name = s.name
		for k, v in pairs(s.props) do state[new].props[k] = v end
		for k, v in pairs(s.attributes) do state[new].attributes[k] = v end
		for _, child in ipairs(s.children) do copy(child).Parent = new end
		return new
	end
	local root = copy(self)
	for _, new in pairs(map) do
		for k, v in pairs(state[new].props) do if map[v] then state[new].props[k] = map[v] end end
	end
	return root
end
function methods.GetPivot(self) return self.PrimaryPart.CFrame end
function methods.PivotTo(self, target)
	local primary = self.PrimaryPart
	local inverse = primary.CFrame:Inverse()
	for _, part in ipairs(methods.GetDescendants(self)) do
		if part == primary then
			part.CFrame = target -- gán thẳng để sai số làm tròn không tích lũy
		elseif methods.IsA(part, "BasePart") then part.CFrame = target * (inverse * part.CFrame) end
	end
end
function methods.BulkMoveTo(_, parts, frames)
	assert(#parts == #frames, "BulkMoveTo: hai danh sách phải dài bằng nhau")
	for i, part in ipairs(parts) do part.CFrame = frames[i] end
end
function methods.Play() end
function methods.SetMaterialColor(_, material, value) assert(typeof(material) == "EnumItem" and typeof(value) == "Color3") end
function methods.FillBall(_, center, radius, material)
	assert(typeof(center) == "Vector3" and type(radius) == "number" and typeof(material) == "EnumItem")
end
function methods.Emit(_, n) assert(type(n) == "number") end

---------------------------------------------------------------- Dịch vụ
local game_ = create("DataModel")
local services, closers = {}, {}
Mock.heartbeat, Mock.renderStepped = newSignal(), newSignal()
local renderSteps = {}
Mock.studio = true
services.RunService = {
	IsStudio = function() return Mock.studio end,
	Heartbeat = Mock.heartbeat, RenderStepped = Mock.renderStepped,
	BindToRenderStep = function(_, name, priority, f) assert(type(priority) == "number") renderSteps[name] = f end,
	UnbindFromRenderStep = function(_, name) renderSteps[name] = nil end,
}
services.Debris = { AddItem = function(_, item, t) task.delay(t, function() item:Destroy() end) end }
services.TweenService = { Create = function(_, item, info, goals)
	assert(typeof(info) == "TweenInfo")
	return { Play = function() task.delay(info.Time, function() for k, v in pairs(goals) do item[k] = v end end) end }
end }
Mock.keys, Mock.mouse = {}, vec2(640, 360)
services.UserInputService = {
	InputBegan = newSignal(), InputEnded = newSignal(), InputChanged = newSignal(),
	TouchTapInWorld = newSignal(), TouchPan = newSignal(), TouchPinch = newSignal(),
	GetMouseLocation = function() return Mock.mouse end, IsKeyDown = function(_, key) return Mock.keys[key] == true end,
	GetFocusedTextBox = function() return nil end,
}
services.GuiService = { TouchControlsEnabled = true }
services.ContextActionService = { BindActionAtPriority = function(_, _, f, _, p, ...) assert(type(f) == "function" and p and select("#", ...) > 0) end, UnbindAction = function() end }
services.DataStoreService = { GetDataStore = function()
	local function guard() task.wait(0.05) if Mock.storeFails then error("DataStore lỗi giả lập") end end
	-- DataStore thật tuần tự hóa dữ liệu, nên luôn trả về/lưu bản sao.
	local function copy(v)
		if type(v) ~= "table" then return v end
		local out = {}
		for k, x in pairs(v) do out[k] = copy(x) end
		return out
	end
	return {
		GetAsync = function(_, key) guard() return copy(Mock.store[key]) end,
		UpdateAsync = function(_, key, f) guard() Mock.store[key] = copy(f(copy(Mock.store[key]))) end,
	}
end }

-- PathfindingService: A* trên ô 4 studs, đọc trực tiếp part có va chạm trong Workspace (độc lập với code game).
Mock.pathCalls = 0
local function buildObstacles(costs)
	local blocked = {}
	local function mark(part)
		local a, half = part.Position, part.Size
		for cx = math.floor((a.X - half.X / 2 + 0.3) / 4 + 0.5), math.floor((a.X + half.X / 2 - 0.3) / 4 + 0.5) do
			for cz = math.floor((a.Z - half.Z / 2 + 0.3) / 4 + 0.5), math.floor((a.Z + half.Z / 2 - 0.3) / 4 + 0.5) do
				blocked[cx * 1000 + cz] = true
			end
		end
	end
	for _, root in ipairs({ workspace.Buildings, workspace.Keep }) do
		for _, part in ipairs(root:GetDescendants()) do
			if part:IsA("BasePart") then
				local modifier = part:FindFirstChild("PathfindingModifier")
				if part.CanCollide or (modifier and costs[modifier.Label] == math.huge) then mark(part) end
			end
		end
	end
	return blocked
end
local function heapPush(heap, node)
	local i = #heap + 1
	while i > 1 do
		local parent = math.floor(i / 2)
		if heap[parent][1] <= node[1] then break end
		heap[i] = heap[parent]
		i = parent
	end
	heap[i] = node
end
local function heapPop(heap)
	local top, size = heap[1], #heap
	local last = heap[size]
	heap[size] = nil
	size = size - 1
	if size > 0 then
		local i = 1
		while i * 2 <= size do
			local child = i * 2
			if child < size and heap[child + 1][1] < heap[child][1] then child = child + 1 end
			if heap[child][1] >= last[1] then break end
			heap[i] = heap[child]
			i = child
		end
		heap[i] = last
	end
	return top
end
services.PathfindingService = { CreatePath = function(_, params)
	local path = { Status = Enum.PathStatus.NoPath, points = {} }
	function path:ComputeAsync(from, to)
		Mock.pathCalls = Mock.pathCalls + 1
		task.wait(0.05)
		local blocked = buildObstacles(params.Costs or {})
		local function cell(v) return math.floor(v.X / 4 + 0.5), math.floor(v.Z / 4 + 0.5) end
		local sx, sz = cell(from)
		local gx, gz = cell(to)
		local goal = gx * 1000 + gz
		local dist, prev, done = { [sx * 1000 + sz] = 0 }, {}, {}
		local open = { { 0, sx, sz } }
		while #open > 0 do
			local node = heapPop(open)
			local x, z = node[2], node[3]
			local key = x * 1000 + z
			if key == goal then break end
			if not done[key] then
				done[key] = true
				for dx = -1, 1 do for dz = -1, 1 do
					local nx, nz = x + dx, z + dz
					local nk = nx * 1000 + nz
					if (dx ~= 0 or dz ~= 0) and math.abs(nx) <= 42 and math.abs(nz) <= 42 and not blocked[nk]
						and not blocked[(x + dx) * 1000 + z] and not blocked[x * 1000 + z + dz] then
						local d = dist[key] + (dx ~= 0 and dz ~= 0 and 1.414 or 1)
						if d < (dist[nk] or math.huge) then
							dist[nk], prev[nk] = d, key
							heapPush(open, { d + math.max(math.abs(nx - gx), math.abs(nz - gz)), nx, nz })
						end
					end
				end end
			end
		end
		if not dist[goal] or blocked[goal] then self.Status = Enum.PathStatus.NoPath return end
		self.Status = Enum.PathStatus.Success
		local chain, key = {}, goal
		while key do
			local x = math.floor(key / 1000 + 0.5)
			table.insert(chain, 1, { Position = v3(x * 4, 1, (key - x * 1000) * 4) })
			key = prev[key]
		end
		chain[1] = { Position = from }
		self.points = chain
	end
	function path:GetWaypoints() return self.points end
	return path
end }

function methods.GetService(_, name)
	if services[name] then return services[name] end
	local found = methods.FindFirstChild(game_, name)
	if not found then found = create(name) found.Parent = game_ end
	return found
end
function methods.BindToClose(_, f) table.insert(closers, f) end
function methods.GetPlayers(self) return self:GetChildren() end
function methods.GetServerTimeNow() return 1e6 + now end
function methods.FireServer(self, ...)
	self.OnServerEvent:Fire(game_:GetService("Players").LocalPlayer, ...)
end
function methods.FireClient(self, player, ...)
	assert(typeof(player) == "Instance")
	self.OnClientEvent:Fire(...)
end
function methods.FireAllClients(self, ...) self.OnClientEvent:Fire(...) end

function methods.ViewportPointToRay(self, x, y)
	local size = self.ViewportSize
	local t = math.tan(math.rad(35))
	local direction = v3((x / size.X * 2 - 1) * t * size.X / size.Y, (1 - y / size.Y * 2) * t, -1).Unit
	return { Origin = self.CFrame.Position, Direction = rotate(self.CFrame.r, direction) }
end
function methods.WorldToViewportPoint(self, point)
	local size, t = self.ViewportSize, math.tan(math.rad(35))
	local p = self.CFrame:Inverse() * point
	local x, y = p.X / -p.Z / (t * size.X / size.Y), p.Y / -p.Z / t
	return v3((x + 1) / 2 * size.X, (1 - y) / 2 * size.Y, -p.Z), p.Z < 0 and math.abs(x) <= 1 and math.abs(y) <= 1
end
function methods.Raycast(_, origin, direction, params)
	local best, bestT = nil, 1
	for _, root in ipairs(params.FilterDescendantsInstances) do
		local parts = root:GetDescendants()
		table.insert(parts, root)
		for _, part in ipairs(parts) do
			if part:IsA("BasePart") and part.CanQuery then
				local t0, t1 = 0, bestT
				for _, axis in ipairs({ "X", "Y", "Z" }) do
					local lo = part.Position[axis] - part.Size[axis] / 2 - origin[axis]
					local hi = lo + part.Size[axis]
					local d = direction[axis]
					if math.abs(d) < 1e-9 then
						if lo > 0 or hi < 0 then t1 = -1 end
					else
						local a, b = lo / d, hi / d
						if a > b then a, b = b, a end
						t0, t1 = math.max(t0, a), math.min(t1, b)
					end
				end
				if t0 <= t1 and t0 < bestT then best, bestT = part, t0 end
			end
		end
	end
	return best and { Instance = best, Position = origin + direction * bestT }
end

---------------------------------------------------------------- Nạp Fortress.rbxlx
game = game_
local loaded = {}
local function runScript(instance)
	local source = state[instance].props.Source
	local env = setmetatable({ script = instance }, { __index = _G, __newindex = function(_, k) error("Ghi biến toàn cục: " .. k, 2) end })
	local chunk, err = load(source, "=" .. instance.Name, "t", env)
	if not chunk then error("Lỗi cú pháp " .. err) end
	return chunk
end
require = function(module)
	assert(typeof(module) == "Instance" and module.ClassName == "ModuleScript", "require cần ModuleScript")
	if loaded[module] == nil then
		loaded[module] = "đang nạp"
		loaded[module] = runScript(module)()
	end
	assert(loaded[module] ~= "đang nạp", "require vòng tại " .. module.Name)
	return loaded[module]
end

function Mock.loadPlace(path)
	local text = assert(io.open(path, "rb")):read("a")
	local stack, position = { game_ }, 1
	while true do
		local itemAt, itemEnd, class = text:find('<Item class="(%w+)"[^>]*>', position)
		local closeAt, closeEnd = text:find("</Item>", position, true)
		if not closeAt then break end
		if itemAt and itemAt < closeAt then
			local instance = create(class)
			local _, nameEnd, name = text:find('<string name="Name">([^<]*)</string>', itemEnd)
			instance.Name = name
			local sourceTag = '\n<ProtectedString name="Source"><![CDATA['
			position = nameEnd + 1
			if text:sub(position, position + #sourceTag - 1) == sourceTag then
				local start = position + #sourceTag
				local finish = text:find("]]>", start, true)
				state[instance].props.Source = text:sub(start, finish - 1)
				position = finish
			end
			instance.Parent = stack[#stack]
			table.insert(stack, instance)
		else
			table.remove(stack)
			position = closeEnd + 1
		end
	end
	workspace = game_.Workspace
	create("Terrain").Parent = workspace
	local camera = create("Camera")
	camera.Parent = workspace
	workspace.CurrentCamera = camera
end

function Mock.addPlayer(name, userId)
	local players = game_:GetService("Players")
	local player = create("Player")
	player.Name, player.DisplayName, player.UserId = name, name, userId
	create("PlayerGui").Parent = player
	player.Parent = players
	if not players.LocalPlayer then players.LocalPlayer = player end
	players.PlayerAdded:Fire(player)
	return player
end
function Mock.removePlayer(player)
	game_:GetService("Players").PlayerRemoving:Fire(player)
	player.Parent = nil
end
function Mock.run(instance) task.spawn(runScript(instance)) end

-- Tiến thời gian theo khung hình 1/30 giây.
function Mock.advance(seconds, render)
	local frames = math.floor(seconds * 30 + 0.5)
	for _ = 1, frames do
		now = now + 1 / 30
		local due = {}
		for i = #threads, 1, -1 do
			if threads[i].at <= now then table.insert(due, table.remove(threads, i)) end
		end
		table.sort(due, function(a, b) return a.at < b.at end)
		for _, thread in ipairs(due) do resume(thread.co) end
		Mock.heartbeat:Fire(1 / 30)
		if render then
			for _, f in pairs(renderSteps) do task.spawn(f, 1 / 30) end
			Mock.renderStepped:Fire(1 / 30)
		end
		if #Mock.errors > 0 then error("Lỗi trong luồng game:\n" .. Mock.errors[1], 0) end
	end
end
function Mock.close()
	for _, f in ipairs(closers) do task.spawn(f) end
end
function Mock.gui(root, text)
	for _, item in ipairs(root:GetDescendants()) do
		if item.ClassName == "TextButton" and (item.Name == text or item.Text:find(text, 1, true)) then return item end
	end
	error("Không thấy nút " .. text)
end

return Mock
