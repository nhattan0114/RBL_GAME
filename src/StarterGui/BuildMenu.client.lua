-- Thanh chọn công trình, nút kỹ năng và bảng thông tin công trình đang chọn.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BuildingConfig = require(ReplicatedStorage.Configs.BuildingConfig)
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local ClientBus = require(ReplicatedStorage.Shared.ClientBus)
local UI = require(ReplicatedStorage.Shared.UI)

local gui = script.Parent
local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GameState = ReplicatedStorage:WaitForChild("GameState")
local Colors = UI.Colors
local gold = player:WaitForChild("leaderstats"):WaitForChild("Gold")

local CARD_WIDTH, CARD_HEIGHT = 78, 84

---------------------------------------------------------------- Thanh công trình

local bar = UI.Panel({
	Name = "BuildBar", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8),
	Size = UDim2.fromOffset(#BuildingConfig.Order * (CARD_WIDTH + 6) + 10, CARD_HEIGHT + 12), Parent = gui,
}, {
	UI.Create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6),
		HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})
local barScale = UI.Create("UIScale", { Parent = bar })

local hint = UI.Label({
	Name = "Hint", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -(CARD_HEIGHT + 26)),
	Size = UDim2.new(0.9, 0, 0, 22), Font = Enum.Font.GothamMedium, TextSize = 14,
	TextStrokeTransparency = 0.5, Text = "", Parent = gui,
})

local cards = {}
for index, typeName in ipairs(BuildingConfig.Order) do
	local config = BuildingConfig.Types[typeName]
	local card = UI.Button({
		Name = typeName, Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT), LayoutOrder = index, Text = "", Parent = bar,
	}, function()
		ClientBus.BuildRequested:Fire(typeName)
	end)
	UI.Label({ Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 8), TextSize = 26, Text = config.icon, Parent = card })
	UI.Label({ Size = UDim2.new(1, -4, 0, 18), Position = UDim2.fromOffset(2, 43), TextSize = 11, Text = config.displayName, Parent = card })
	local price = UI.Label({
		Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 61), TextSize = 13,
		TextColor3 = Colors.Gold, Text = tostring(config.levels[1].cost), Parent = card,
	})
	UI.Label({
		Size = UDim2.fromOffset(16, 14), Position = UDim2.fromOffset(3, 2), TextSize = 11,
		TextColor3 = Colors.Muted, Text = tostring(index), Parent = card,
	})
	cards[typeName] = { button = card, price = price, cost = config.levels[1].cost }
end

---------------------------------------------------------------- Kỹ năng

local function skillButton(name, key, offset)
	return UI.Button({
		Name = name, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -10, 1, offset),
		Size = UDim2.fromOffset(126, 42), TextSize = 13,
		Text = GameConfig.Skills[name].displayName .. " [" .. key .. "]", Parent = gui,
	}, function()
		ClientBus.SkillRequested:Fire(name)
	end)
end
local rainButton = skillButton("ArrowRain", "G", -166)
local igniteButton = skillButton("IgniteTar", "F", -118)

---------------------------------------------------------------- Bảng công trình đang chọn

local selected = nil
local infoTitle = UI.Label({
	Size = UDim2.new(1, -24, 0, 26), Position = UDim2.fromOffset(12, 8), TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left,
})
local infoBody = UI.Label({
	Size = UDim2.new(1, -24, 0, 104), Position = UDim2.fromOffset(12, 36), TextSize = 13, Font = Enum.Font.Gotham,
	TextColor3 = Colors.Muted, TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
})
local upgradeButton = UI.Button({
	Size = UDim2.new(1, -24, 0, 34), Position = UDim2.fromOffset(12, 144), BackgroundColor3 = Colors.Good, TextSize = 14,
}, function()
	if selected then
		Remotes.UpgradeBuilding:FireServer(selected)
	end
end)
local sellButton = UI.Button({
	Size = UDim2.new(0.5, -15, 0, 32), Position = UDim2.fromOffset(12, 184), BackgroundColor3 = Colors.Bad, TextSize = 13,
}, function()
	if selected then
		Remotes.SellBuilding:FireServer(selected)
	end
end)
local burnButton = UI.Button({
	Size = UDim2.new(0.5, -15, 0, 32), Position = UDim2.new(0.5, 3, 0, 184), BackgroundColor3 = Colors.Accent, TextSize = 13,
}, function()
	if selected then
		Remotes.UseSkill:FireServer("IgniteTar", selected)
	end
end)
local info = UI.Panel({
	Name = "BuildingInfo", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -118),
	Size = UDim2.fromOffset(232, 226), Visible = false, Parent = gui,
}, { infoTitle, infoBody, upgradeButton, sellButton, burnButton })

local STAT_LINES = {
	{ "damage", "Sát thương" }, { "range", "Tầm bắn" }, { "interval", "Giãn cách bắn (giây)" },
	{ "splash", "Bán kính nổ" }, { "burnDamage", "Sát thương cháy/giây" }, { "burnRadius", "Bán kính cháy" },
	{ "income", "Vàng mỗi 10 giây" }, { "maxUnits", "Số lính tối đa" }, { "spawnInterval", "Giãn cách sinh lính (giây)" },
}

local function describe(config, level)
	local stats, nextStats = config.levels[level], config.levels[level + 1]
	local lines = {}
	if config.blocks then
		table.insert(lines, "Máu: " .. math.ceil(selected:GetAttribute("Health") or 0) .. " / " .. stats.health)
	end
	for _, entry in ipairs(STAT_LINES) do
		local key, name = entry[1], entry[2]
		if stats[key] then
			local line = name .. ": " .. stats[key]
			if nextStats and nextStats[key] ~= stats[key] then
				line = line .. " → " .. nextStats[key]
			end
			table.insert(lines, line)
		end
	end
	if #lines <= 1 then
		table.insert(lines, config.description)
	end
	return table.concat(lines, "\n")
end

local function canManage()
	local owner = selected:GetAttribute("OwnerId")
	return owner == player.UserId or owner == 0
end

local function refreshInfo()
	info.Visible = selected ~= nil
	if not selected then
		return
	end
	local config = BuildingConfig.Types[selected:GetAttribute("Type")]
	local level = selected:GetAttribute("Level")
	local nextStats = config.levels[level + 1]
	local mine = canManage()
	infoTitle.Text = config.icon .. " " .. config.displayName .. " · cấp " .. level
	infoBody.Text = describe(config, level)
	upgradeButton.Visible = mine
	sellButton.Visible = mine
	burnButton.Visible = mine and config.levels[level].burnDamage ~= nil
	if nextStats then
		upgradeButton.Text = "Nâng cấp (" .. nextStats.cost .. " vàng)"
		upgradeButton.BackgroundColor3 = gold.Value >= nextStats.cost and Colors.Good or Colors.Card
	else
		upgradeButton.Text = "Đã đạt cấp tối đa"
		upgradeButton.BackgroundColor3 = Colors.Card
	end
	local ratio = (selected:GetAttribute("Health") or 0) / (selected:GetAttribute("MaxHealth") or 1)
	sellButton.Text = "Bán +" .. math.floor((selected:GetAttribute("Invested") or 0) * GameConfig.SELL_REFUND * ratio)
end

local selectionConnection = nil
ClientBus.SelectionChanged:Connect(function(model)
	if selectionConnection then
		selectionConnection:Disconnect()
		selectionConnection = nil
	end
	selected = model
	if model then
		selectionConnection = model.AttributeChanged:Connect(refreshInfo)
	end
	refreshInfo()
end)

---------------------------------------------------------------- Trạng thái

local function refreshCards()
	for _, card in pairs(cards) do
		card.price.TextColor3 = gold.Value >= card.cost and Colors.Gold or Colors.Bad
	end
	refreshInfo()
end
gold:GetPropertyChangedSignal("Value"):Connect(refreshCards)

ClientBus.ModeChanged:Connect(function(mode, name)
	for typeName, card in pairs(cards) do
		local active = mode == "Build" and name == typeName
		card.button.BackgroundColor3 = active and Colors.Accent or Colors.Card
	end
	rainButton.BackgroundColor3 = mode == "Skill" and Colors.Accent or Colors.Card
	if mode == "Build" then
		hint.Text = BuildingConfig.Types[name].description .. "  (R: xoay · X: hủy · giữ chuột: xây liên tiếp)"
	elseif mode == "Skill" then
		hint.Text = "Chọn vị trí thi triển  (X: hủy)"
	else
		hint.Text = ""
	end
end)

local function refreshVisible()
	local phase = GameState:GetAttribute("Phase")
	gui.Enabled = phase == "Build" or phase == "Wave"
end
GameState:GetAttributeChangedSignal("Phase"):Connect(refreshVisible)

-- Thu nhỏ thanh công trình trên màn hình hẹp.
local function refreshScale()
	local width = workspace.CurrentCamera.ViewportSize.X
	barScale.Scale = math.clamp((width - 20) / bar.Size.X.Offset, 0.45, 1)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)

refreshCards()
refreshVisible()
refreshScale()

-- Đếm ngược hồi chiêu.
local function cooldownText(label, readyAt)
	local left = math.ceil((readyAt or 0) - workspace:GetServerTimeNow())
	return left > 0 and (label .. " (" .. left .. ")") or label
end

while true do
	rainButton.Text = cooldownText(GameConfig.Skills.ArrowRain.displayName .. " [G]", player:GetAttribute("ArrowRainReadyAt"))
	if selected then
		burnButton.Text = cooldownText("Đốt", selected:GetAttribute("ReadyAt"))
	end
	task.wait(0.25)
end
