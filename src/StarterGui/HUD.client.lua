-- HUD: vàng, đêm hiện tại, thời tiết, máu và nút nâng cấp Lâu Đài, thông báo, bảng bắt đầu / kết quả.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local ClientBus = require(ReplicatedStorage.Shared.ClientBus)
local UI = require(ReplicatedStorage.Shared.UI)
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local WaveConfig = require(ReplicatedStorage.Configs.WaveConfig)

local gui = script.Parent
local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GameState = ReplicatedStorage:WaitForChild("GameState")
local keep = workspace:WaitForChild("Keep")
local Colors = UI.Colors
local gold = player:WaitForChild("leaderstats"):WaitForChild("Gold")

---------------------------------------------------------------- Thanh trên cùng

local goldLabel = UI.Label({
	Size = UDim2.new(0, 96, 1, 0), Position = UDim2.fromOffset(14, 0),
	TextColor3 = Colors.Gold, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left,
})
local nightLabel = UI.Label({
	Size = UDim2.new(1, -370, 0, 22), Position = UDim2.fromOffset(112, 5), TextSize = 15,
})
local previewLabel = UI.Label({
	Size = UDim2.new(1, -370, 0, 16), Position = UDim2.fromOffset(112, 26), TextSize = 12,
	Font = Enum.Font.Gotham, TextColor3 = Colors.Muted,
})
local keepFill = UI.Create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Colors.Good, BorderSizePixel = 0 }, { UI.Corner(6) })
local keepText = UI.Label({ Size = UDim2.fromScale(1, 1), TextSize = 12, ZIndex = 2 })
local keepBar = UI.Create("Frame", {
	Size = UDim2.new(1, -370, 0, 16), Position = UDim2.fromOffset(112, 45),
	BackgroundColor3 = Color3.fromRGB(20, 18, 16), BorderSizePixel = 0,
}, { UI.Corner(6), keepFill, keepText })
local castleButton = UI.Button({
	Name = "UpgradeCastle", Size = UDim2.fromOffset(142, 50), Position = UDim2.new(1, -250, 0, 9), TextSize = 12,
}, function()
	Remotes.UpgradeCastle:FireServer()
end)
local startButton = UI.Button({
	Size = UDim2.fromOffset(94, 50), Position = UDim2.new(1, -102, 0, 9),
	BackgroundColor3 = Colors.Accent, TextSize = 14, Text = "Gọi đêm",
}, function()
	Remotes.StartWave:FireServer()
end)

local topBar = UI.Panel({
	Name = "TopBar", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8),
	Size = UDim2.new(0.94, 0, 0, 68), Parent = gui,
}, { goldLabel, nightLabel, previewLabel, keepBar, castleButton, startButton })
UI.Create("UISizeConstraint", { MaxSize = Vector2.new(740, 68), Parent = topBar })

---------------------------------------------------------------- Thông báo

local notices = UI.Create("Frame", {
	Name = "Notices", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 84),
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

---------------------------------------------------------------- Bảng bắt đầu / kết quả

local title = UI.Label({ Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 16), TextSize = 26 })
local subtitle = UI.Label({
	Size = UDim2.new(1, -40, 0, 64), Position = UDim2.fromOffset(20, 60), TextSize = 14,
	Font = Enum.Font.Gotham, TextColor3 = Colors.Muted, TextWrapped = true,
})
local playButton = UI.Button({
	Name = "Play", Size = UDim2.new(1, -40, 0, 52), Position = UDim2.fromOffset(20, 134),
	BackgroundColor3 = Colors.Accent, TextSize = 18,
}, function()
	Remotes.StartGame:FireServer()
end)
local recordLabel = UI.Label({
	Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 194), TextSize = 13, TextColor3 = Colors.Gold,
})
local menu = UI.Panel({
	Name = "StartMenu", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(420, 228), BackgroundTransparency = 0.05, Parent = gui,
}, { title, subtitle, playButton, recordLabel })

local function refreshMenu()
	local phase = GameState:GetAttribute("Phase")
	menu.Visible = phase == "Menu" or phase == "Win" or phase == "Lose"
	local total = WaveConfig.TOTAL_NIGHTS
	if phase == "Win" then
		title.Text = "CHIẾN THẮNG!"
		title.TextColor3 = Colors.Gold
		subtitle.Text = "Pháo đài đã đứng vững qua cả " .. total .. " đêm."
	elseif phase == "Lose" then
		title.Text = "THÀNH VỠ"
		title.TextColor3 = Colors.Bad
		subtitle.Text = "Lâu Đài sụp đổ ở đêm " .. (GameState:GetAttribute("Night") or 0) .. ". Hãy thử lại!"
	else
		title.Text = "FORTRESS UNDER SIEGE"
		title.TextColor3 = Colors.Text
		subtitle.Text = "Mua lính, gia cố thành và bảo vệ Lâu Đài. Sống sót qua " .. total .. " đêm để chiến thắng."
	end
	playButton.Text = phase == "Menu" and "Bắt đầu" or "Chơi lại"
	recordLabel.Text = "Kỷ lục: đêm " .. (player:GetAttribute("BestNight") or 0) .. "/" .. total
		.. "  ·  Số lần thắng: " .. (player:GetAttribute("Wins") or 0)
end

---------------------------------------------------------------- Cập nhật

local WEATHER_NAMES = {
	Sunny = "☀️ Nắng", Clear = "🌙 Quang mây", Cloudy = "☁️ Nhiều mây", Fog = "🌫️ Sương mù", Storm = "⛈️ Mưa bão",
}

local function refreshTop()
	local phase = GameState:GetAttribute("Phase")
	local night, total = GameState:GetAttribute("Night") or 0, GameState:GetAttribute("TotalNights") or 0
	local weather = WEATHER_NAMES[GameState:GetAttribute("Weather")] or ""
	topBar.Visible = phase == "Build" or phase == "Wave"
	startButton.Visible = phase == "Build"
	if phase == "Build" then
		nightLabel.Text = "Ngày " .. (night + 1) .. "/" .. total .. "  ·  " .. (GameState:GetAttribute("TimeLeft") or 0) .. " giây  ·  " .. weather
		local siege = GameState:GetAttribute("NextSiege") or 0
		previewLabel.Text = (GameState:GetAttribute("NextSoldiers") or 0) .. " lính · trại " .. (GameState:GetAttribute("NextGates") or "")
			.. (siege > 0 and " · " .. siege .. " xe công thành" or "")
			.. (GameState:GetAttribute("NextBoss") and " · 👹 Khổng Lồ" or "")
	else
		nightLabel.Text = "Đêm " .. night .. "/" .. total .. "  ·  " .. weather
		local nextWave = GameState:GetAttribute("NextWaveIn") or 0
		previewLabel.Text = "Đợt " .. (GameState:GetAttribute("Wave") or 0) .. "/" .. WaveConfig.WAVES_PER_NIGHT
			.. " · còn " .. (GameState:GetAttribute("EnemiesLeft") or 0) .. " địch"
			.. (nextWave > 0 and " · đợt sau: " .. nextWave .. " giây" or "")
	end
end

local function refreshKeep()
	local health, max = keep:GetAttribute("Health") or 0, keep:GetAttribute("MaxHealth") or 1
	local ratio = math.clamp(health / max, 0, 1)
	keepFill.Size = UDim2.fromScale(ratio, 1)
	keepFill.BackgroundColor3 = Colors.Bad:Lerp(Colors.Good, ratio)
	keepText.Text = "Lâu Đài " .. math.ceil(health) .. " / " .. math.ceil(max)

	local level = keep:GetAttribute("Level") or 1
	local nextStats = GameConfig.Castle[level + 1]
	if nextStats then
		castleButton.Text = "🏰 Lâu Đài cấp " .. level .. "\nNâng cấp: " .. nextStats.cost .. " vàng"
		castleButton.BackgroundColor3 = gold.Value >= nextStats.cost and Colors.Good or Colors.Card
	else
		castleButton.Text = "🏰 Lâu Đài cấp " .. level .. "\nTối đa"
		castleButton.BackgroundColor3 = Colors.Card
	end
end

local function refreshGold()
	goldLabel.Text = "💰 " .. gold.Value
	refreshKeep()
end

for _, name in ipairs({ "Phase", "Night", "TotalNights", "TimeLeft", "EnemiesLeft", "Wave", "NextWaveIn", "Weather", "NextSoldiers", "NextGates", "NextSiege", "NextBoss" }) do
	GameState:GetAttributeChangedSignal(name):Connect(refreshTop)
end
GameState:GetAttributeChangedSignal("Phase"):Connect(refreshMenu)
player.AttributeChanged:Connect(refreshMenu)
keep.AttributeChanged:Connect(refreshKeep)
gold:GetPropertyChangedSignal("Value"):Connect(refreshGold)

player:GetAttributeChangedSignal("DataUnavailable"):Connect(function()
	notify("Không tải được dữ liệu, tiến trình lần này sẽ không được lưu", true)
end)

---------------------------------------------------------------- Giao diện có sẵn của Roblox

-- Khung chat che góc trái chiến trường và nhận mất cú bấm đặt quân: ẩn lúc đầu, mở lại bằng nút chat.
task.spawn(function()
	for _ = 1, 10 do -- SetCore báo lỗi nếu CoreScript chưa sẵn sàng
		if pcall(StarterGui.SetCore, StarterGui, "ChatActive", false) then
			return
		end
		task.wait(0.5)
	end
end)

-- Bảng xếp hạng chỉ có ích khi chơi nhiều người.
local function refreshPlayerList()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, #Players:GetPlayers() > 1)
end
Players.PlayerAdded:Connect(refreshPlayerList)
Players.PlayerRemoving:Connect(function()
	task.defer(refreshPlayerList)
end)
refreshPlayerList()

refreshGold()
refreshTop()
refreshMenu()
