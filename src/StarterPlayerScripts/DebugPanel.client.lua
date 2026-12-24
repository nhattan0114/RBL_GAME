-- Bảng Debug (phím P), chỉ có trong Studio. Mọi lệnh do DebugServer thực hiện.
local RunService = game:GetService("RunService")
if not RunService:IsStudio() then
	return
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local UnitConfig = require(ReplicatedStorage.Configs.UnitConfig)
local WaveConfig = require(ReplicatedStorage.Configs.WaveConfig)
local UI = require(ReplicatedStorage.Shared.UI)

local player = Players.LocalPlayer
local GameState = ReplicatedStorage:WaitForChild("GameState")
local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Debug")
local Colors = UI.Colors

local WIDTH, PADDING, ROW, GAP = 250, 10, 26, 4
local COUNTS = { 1, 5, 10, 25 }

local gui = UI.Create("ScreenGui", {
	Name = "DebugPanel", ResetOnSpawn = false, DisplayOrder = 5, Parent = player:WaitForChild("PlayerGui"),
})
-- Active: chặn cú bấm lọt xuống bản đồ.
local panel = UI.Panel({
	Name = "Panel", Position = UDim2.fromOffset(10, 118), Visible = false, Active = true, Parent = gui,
})
local scale = UI.Create("UIScale", { Parent = panel })

local function togglePanel()
	panel.Visible = not panel.Visible
end
UI.Button({
	Name = "DebugToggle", Position = UDim2.fromOffset(10, 84), Size = UDim2.fromOffset(110, 28),
	TextSize = 13, Text = "🛠 Debug [P]", Parent = gui,
}, togglePanel)

---------------------------------------------------------------- Dựng từng hàng

local y = PADDING

local function heading(text)
	UI.Label({
		Size = UDim2.fromOffset(WIDTH - PADDING * 2, 18), Position = UDim2.fromOffset(PADDING, y), TextSize = 12,
		TextColor3 = Colors.Gold, TextXAlignment = Enum.TextXAlignment.Left, Text = text, Parent = panel,
	})
	y = y + 20
end

-- items: danh sách { tên, chữ, hàm khi bấm, bề ngang }. Nút không ghi bề ngang chia đều phần còn lại.
-- Trả về các nút theo thứ tự.
local function row(items)
	local free, flexible = WIDTH - PADDING * 2 - GAP * (#items - 1), 0
	for _, item in ipairs(items) do
		free = free - (item[4] or 0)
		flexible = flexible + (item[4] and 0 or 1)
	end
	local buttons, x = {}, PADDING
	for index, item in ipairs(items) do
		local width = item[4] or free / flexible
		buttons[index] = UI.Button({
			Name = item[1], Text = item[2], TextSize = 12, Size = UDim2.fromOffset(width, ROW),
			Position = UDim2.fromOffset(x, y), Parent = panel,
		}, item[3])
		x = x + width + GAP
	end
	y = y + ROW + GAP
	return buttons
end

local function send(...)
	local args = table.pack(...)
	return function()
		remote:FireServer(table.unpack(args, 1, args.n))
	end
end

---------------------------------------------------------------- Nội dung

local refresh
local targetNight = 10
local typeIndex, countIndex, gate = 1, 1, 1

local enemyTypes = table.clone(UnitConfig.Order)
for _, name in ipairs({ "Ram", "ArmoredRam", "Giant" }) do
	table.insert(enemyTypes, name)
end

local function changeNight(delta)
	return function()
		targetNight = math.clamp(targetNight + delta, 1, WaveConfig.TOTAL_NIGHTS)
		refresh()
	end
end

local function changeType(delta)
	return function()
		typeIndex = (typeIndex - 1 + delta) % #enemyTypes + 1
		refresh()
	end
end

heading("Tài nguyên")
row({
	{ "Gold1000", "+1.000 vàng", send("Gold", 1000) },
	{ "Gold10000", "+10.000 vàng", send("Gold", 10000) },
})
row({
	{ "MaxCastle", "Lâu Đài tối đa", send("MaxCastle") },
	{ "MaxCommander", "Chỉ huy tối đa", send("MaxCommander") },
})
local noCooldown = row({ { "NoCooldown", "", send("NoCooldown") } })[1]

heading("Đêm")
row({
	{ "NightMinus10", "-10", changeNight(-10) }, { "NightMinus1", "-1", changeNight(-1) },
	{ "NightPlus1", "+1", changeNight(1) }, { "NightPlus10", "+10", changeNight(10) },
})
local nightButtons = row({
	{ "JumpToNight", "", function()
		remote:FireServer("JumpToNight", targetNight)
	end },
	{ "WinNight", "Thắng đêm này", send("WinNight") },
})
local freezeDay = row({ { "FreezeDay", "", send("FreezeDay") } })[1]

heading("Chiến đấu")
local typeButton = row({
	{ "TypePrevious", "◀", changeType(-1), 30 }, { "TypeName", "", changeType(1) }, { "TypeNext", "▶", changeType(1), 30 },
})[2]
local spawnButtons = row({
	{ "Count", "", function()
		countIndex = countIndex % #COUNTS + 1
		refresh()
	end },
	{ "Gate", "", function()
		gate = gate % #GameConfig.SPAWN_CELLS + 1
		refresh()
	end },
	{ "Spawn", "Gọi địch", function()
		remote:FireServer("Spawn", enemyTypes[typeIndex], COUNTS[countIndex], gate)
	end },
})
row({ { "KillEnemies", "Diệt hết địch trên sân", send("KillEnemies") } })
local invincible = row({ { "Invincible", "", send("Invincible") } })[1]

heading("Tốc độ trận")
local speeds = { 1, 2, 4 }
local speedButtons = row({
	{ "Speed1", "x1", send("Speed", 1) }, { "Speed2", "x2", send("Speed", 2) }, { "Speed4", "x4", send("Speed", 4) },
})

panel.Size = UDim2.fromOffset(WIDTH, y + PADDING - GAP)

---------------------------------------------------------------- Cập nhật

local function showToggle(button, attribute, text)
	local on = GameState:GetAttribute(attribute) == true
	button.Text = text .. (on and ": BẬT" or ": tắt")
	button.BackgroundColor3 = on and Colors.Good or Colors.Card
end

function refresh()
	showToggle(noCooldown, "DebugNoCooldown", "Kỹ năng không hồi chiêu")
	showToggle(freezeDay, "DebugFreezeDay", "Dừng giờ ban ngày")
	showToggle(invincible, "DebugInvincible", "Lâu Đài bất tử")
	nightButtons[1].Text = "Tới đêm " .. targetNight
	typeButton.Text = UnitConfig.Types[enemyTypes[typeIndex]].displayName
	spawnButtons[1].Text = "Số: " .. COUNTS[countIndex]
	spawnButtons[2].Text = "Trại " .. GameConfig.GATE_NAMES[gate]
	for index, button in ipairs(speedButtons) do
		button.BackgroundColor3 = (GameState:GetAttribute("DebugSpeed") or 1) == speeds[index] and Colors.Accent or Colors.Card
	end
end
for _, name in ipairs({ "DebugNoCooldown", "DebugFreezeDay", "DebugInvincible", "DebugSpeed" }) do
	GameState:GetAttributeChangedSignal(name):Connect(refresh)
end

-- Thu nhỏ khi cửa sổ thấp hơn bảng.
local camera = workspace.CurrentCamera
local function refreshScale()
	scale.Scale = math.clamp((camera.ViewportSize.Y - 128 - 40) / panel.Size.Y.Offset, 0.5, 1)
end
camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)

UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.P then
		togglePanel()
	end
end)

refresh()
refreshScale()
