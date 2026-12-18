-- HUD: vàng, máu Nhà Chính, đợt hiện tại, thông báo, bảng chọn màn và kết quả trận.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClientBus = require(ReplicatedStorage.Shared.ClientBus)
local UI = require(ReplicatedStorage.Shared.UI)
local WaveConfig = require(ReplicatedStorage.Configs.WaveConfig)

local gui = script.Parent
local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GameState = ReplicatedStorage:WaitForChild("GameState")
local keep = workspace:WaitForChild("Keep")
local Colors = UI.Colors

---------------------------------------------------------------- Thanh trên cùng

local goldLabel = UI.Label({
	Size = UDim2.new(0, 110, 1, 0), Position = UDim2.fromOffset(14, 0),
	TextColor3 = Colors.Gold, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left,
})
local waveLabel = UI.Label({
	Size = UDim2.new(1, -250, 0, 22), Position = UDim2.fromOffset(125, 6), TextSize = 15,
})
local keepFill = UI.Create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Colors.Good, BorderSizePixel = 0 }, { UI.Corner(6) })
local keepText = UI.Label({ Size = UDim2.fromScale(1, 1), TextSize = 12, ZIndex = 2 })
local keepBar = UI.Create("Frame", {
	Size = UDim2.new(1, -250, 0, 16), Position = UDim2.fromOffset(125, 31),
	BackgroundColor3 = Color3.fromRGB(20, 18, 16), BorderSizePixel = 0,
}, { UI.Corner(6), keepFill, keepText })
local startButton = UI.Button({
	Size = UDim2.fromOffset(106, 40), Position = UDim2.new(1, -114, 0, 7),
	BackgroundColor3 = Colors.Accent, TextSize = 14, Text = "Gọi đợt",
}, function()
	Remotes.StartWave:FireServer()
end)

local topBar = UI.Panel({
	Name = "TopBar", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8),
	Size = UDim2.new(0.9, 0, 0, 54), Parent = gui,
}, { goldLabel, waveLabel, keepBar, startButton })
UI.Create("UISizeConstraint", { MaxSize = Vector2.new(560, 54), Parent = topBar })

---------------------------------------------------------------- Thông báo

local notices = UI.Create("Frame", {
	Name = "Notices", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 72),
	Size = UDim2.new(0.8, 0, 0, 120), BackgroundTransparency = 1, Parent = gui,
}, {
	UI.Create("UIListLayout", {
		Padding = UDim.new(0, 4), HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})

local noticeOrder = 0
local function notify(text, isError)
	noticeOrder = noticeOrder + 1
	local label = UI.Label({
		AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 28), LayoutOrder = noticeOrder,
		BackgroundTransparency = 0.2, BackgroundColor3 = isError and Colors.Bad or Colors.Panel,
		TextSize = 15, Text = "  " .. text .. "  ", Parent = notices,
	})
	UI.Corner(6).Parent = label
	task.delay(isError and 2 or 4, function()
		label:Destroy()
	end)
end
Remotes.Notify.OnClientEvent:Connect(notify)
ClientBus.Notify:Connect(notify)

---------------------------------------------------------------- Bảng chọn màn / kết quả

local title = UI.Label({ Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 14), TextSize = 26 })
local subtitle = UI.Label({
	Size = UDim2.new(1, -30, 0, 40), Position = UDim2.fromOffset(15, 54), TextSize = 14,
	Font = Enum.Font.Gotham, TextColor3 = Colors.Muted, TextWrapped = true,
})
local stageList = UI.Create("Frame", {
	Position = UDim2.fromOffset(20, 102), Size = UDim2.new(1, -40, 1, -118), BackgroundTransparency = 1,
}, { UI.Create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }) })

local menu = UI.Panel({
	Name = "StageMenu", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(420, 118 + #WaveConfig.Stages * 66), BackgroundTransparency = 0.05, Parent = gui,
}, { title, subtitle, stageList })
UI.Create("UISizeConstraint", { MaxSize = Vector2.new(420, 600), Parent = menu })

local stageButtons = {}
for index in ipairs(WaveConfig.Stages) do
	stageButtons[index] = UI.Button({
		Size = UDim2.new(1, 0, 0, 58), LayoutOrder = index, TextSize = 15, Parent = stageList,
	}, function()
		Remotes.SelectStage:FireServer(index)
	end)
end

local function refreshMenu()
	local phase = GameState:GetAttribute("Phase")
	menu.Visible = phase == "Menu" or phase == "Win" or phase == "Lose"
	local stage = GameState:GetAttribute("Stage") or 1
	if phase == "Win" then
		title.Text = "CHIẾN THẮNG!"
		title.TextColor3 = Colors.Gold
		subtitle.Text = "Pháo đài đứng vững ở màn \"" .. WaveConfig.Stages[stage].name .. "\"."
	elseif phase == "Lose" then
		title.Text = "THÀNH VỠ"
		title.TextColor3 = Colors.Bad
		subtitle.Text = "Nhà Chính sụp đổ ở đợt " .. (GameState:GetAttribute("Wave") or 0) .. ". Hãy thử lại!"
	else
		title.Text = "FORTRESS UNDER SIEGE"
		title.TextColor3 = Colors.Text
		subtitle.Text = "Xây pháo đài, cầm chân địch và bảo vệ Nhà Chính. Chọn màn để bắt đầu."
	end
	local unlocked = player:GetAttribute("UnlockedStage") or 1
	for index, button in ipairs(stageButtons) do
		local config = WaveConfig.Stages[index]
		local open = index <= unlocked
		local best = player:GetAttribute("BestWave" .. index) or 0
		button.Active = open
		button.AutoButtonColor = open
		button.BackgroundColor3 = open and Colors.Card or Color3.fromRGB(42, 38, 36)
		button.TextColor3 = open and Colors.Text or Colors.Muted
		button.Text = open
			and ("Màn " .. index .. ": " .. config.name .. "\nKỷ lục: đợt " .. best .. "/" .. #config.waves)
			or ("🔒 Màn " .. index .. ": " .. config.name)
	end
end

---------------------------------------------------------------- Cập nhật

local function refreshTop()
	local phase = GameState:GetAttribute("Phase")
	local wave, total = GameState:GetAttribute("Wave") or 0, GameState:GetAttribute("TotalWaves") or 0
	topBar.Visible = phase == "Build" or phase == "Wave"
	startButton.Visible = phase == "Build"
	if phase == "Build" then
		waveLabel.Text = "Chuẩn bị đợt " .. (wave + 1) .. "/" .. total .. "  ·  " .. (GameState:GetAttribute("TimeLeft") or 0) .. " giây"
	else
		waveLabel.Text = "Đợt " .. wave .. "/" .. total .. "  ·  còn " .. (GameState:GetAttribute("EnemiesLeft") or 0) .. " địch"
	end
end

local function refreshKeep()
	local health, max = keep:GetAttribute("Health") or 0, keep:GetAttribute("MaxHealth") or 1
	local ratio = math.clamp(health / max, 0, 1)
	keepFill.Size = UDim2.fromScale(ratio, 1)
	keepFill.BackgroundColor3 = Colors.Bad:Lerp(Colors.Good, ratio)
	keepText.Text = "Nhà Chính " .. math.ceil(health) .. " / " .. math.ceil(max)
end

for _, name in ipairs({ "Phase", "Wave", "TotalWaves", "TimeLeft", "EnemiesLeft" }) do
	GameState:GetAttributeChangedSignal(name):Connect(refreshTop)
end
GameState:GetAttributeChangedSignal("Phase"):Connect(refreshMenu)
player.AttributeChanged:Connect(refreshMenu)
keep.AttributeChanged:Connect(refreshKeep)

player:GetAttributeChangedSignal("DataUnavailable"):Connect(function()
	notify("Không tải được dữ liệu, tiến trình lần này sẽ không được lưu", true)
end)

local gold = player:WaitForChild("leaderstats"):WaitForChild("Gold")
local function refreshGold()
	goldLabel.Text = "🪙 " .. gold.Value
end
gold:GetPropertyChangedSignal("Value"):Connect(refreshGold)

refreshGold()
refreshTop()
refreshKeep()
refreshMenu()
