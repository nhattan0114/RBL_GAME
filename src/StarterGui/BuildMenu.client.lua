-- Cửa hàng (công trình / quân lính), bảng chỉ huy và bảng thông tin mục đang chọn.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local BuildingConfig = require(ReplicatedStorage.Configs.BuildingConfig)
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local UnitConfig = require(ReplicatedStorage.Configs.UnitConfig)
local ClientBus = require(ReplicatedStorage.Shared.ClientBus)
local UI = require(ReplicatedStorage.Shared.UI)

local gui = script.Parent
local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GameState = ReplicatedStorage:WaitForChild("GameState")
local keep = workspace:WaitForChild("Keep")
local Colors = UI.Colors
local gold = player:WaitForChild("leaderstats"):WaitForChild("Gold")

local CARD_WIDTH, CARD_HEIGHT = 80, 86
local BAR_HEIGHT = CARD_HEIGHT + 12
local PANEL_BOTTOM = -(BAR_HEIGHT + 48)
local LEFT = Enum.TextXAlignment.Left

local function round(value)
	return string.format("%d", math.floor(value + 0.5))
end

local function percent(value)
	return "+" .. round(value * 100) .. "%"
end

---------------------------------------------------------------- Cửa hàng

local shop = UI.Create("Frame", {
	Name = "Shop", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8),
	Size = UDim2.fromOffset(10 * (CARD_WIDTH + 6) + 10, BAR_HEIGHT + 34), BackgroundTransparency = 1, Parent = gui,
})
local shopScale = UI.Create("UIScale", { Parent = shop })

local cards = {} -- danh sách { button, price, cost, name, elite }
local tabs = {}
local activeTab = "Buildings"

local hint = UI.Label({
	Name = "Hint", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -4),
	Size = UDim2.new(1, 0, 0, 22), Font = Enum.Font.GothamMedium, TextSize = 14,
	TextStrokeTransparency = 0.5, Text = "", Parent = shop,
})

local function showTab(name)
	activeTab = name
	for tabName, tab in pairs(tabs) do
		tab.bar.Visible = tabName == name
		tab.button.BackgroundColor3 = tabName == name and Colors.Accent or Colors.Panel
	end
end

local function createCard(bar, index, typeName, config, request)
	local cost = config.cost or config.levels[1].cost
	local card = UI.Button({
		Name = typeName, Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT), LayoutOrder = index, Text = "", Parent = bar,
	}, function()
		request:Fire(typeName)
	end)
	UI.Label({
		Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 8), TextSize = config.elite and 20 or 25,
		Text = config.icon .. (config.elite and "⭐" or ""), Parent = card,
	})
	UI.Label({
		Size = UDim2.new(1, -4, 0, 28), Position = UDim2.fromOffset(2, 38), TextSize = 11,
		TextWrapped = true, Text = config.displayName, Parent = card,
	})
	local price = UI.Label({
		Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 66), TextSize = 13,
		TextColor3 = Colors.Gold, Text = tostring(cost), Parent = card,
	})
	UI.Label({
		Size = UDim2.fromOffset(16, 14), Position = UDim2.fromOffset(3, 2), TextSize = 11,
		TextColor3 = Colors.Muted, Text = tostring(index % 10), Parent = card,
	})
	table.insert(cards, { button = card, price = price, cost = cost, name = typeName, elite = config.elite })
end

local function createTab(name, label, offset, names, types, request)
	local bar = UI.Panel({
		Name = name, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(#names * (CARD_WIDTH + 6) + 10, BAR_HEIGHT), Parent = shop,
	}, {
		UI.Create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6),
			HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local button = UI.Button({
		Name = name .. "Tab", Position = UDim2.new(0.5, offset, 0, 2),
		Size = UDim2.fromOffset(150, 28), TextSize = 14, Text = label, Parent = shop,
	}, function()
		showTab(name)
	end)
	tabs[name] = { bar = bar, button = button, names = names, request = request }
	for index, typeName in ipairs(names) do
		createCard(bar, index, typeName, types[typeName], request)
	end
end

createTab("Buildings", "🏰 Công trình [B]", -154, BuildingConfig.Order, BuildingConfig.Types, ClientBus.BuildRequested)
createTab("Units", "⚔️ Quân lính [B]", 4, UnitConfig.Order, UnitConfig.Types, ClientBus.UnitRequested)
showTab("Buildings")

---------------------------------------------------------------- Chỉ huy

local function wideButton(y, color, onActivated)
	return UI.Button({
		Size = UDim2.new(1, -20, 0, 32), Position = UDim2.fromOffset(10, y), TextSize = 13, BackgroundColor3 = color,
	}, onActivated)
end

local commanderTitle = UI.Label({
	Size = UDim2.new(1, -20, 0, 24), Position = UDim2.fromOffset(10, 6), TextSize = 14, TextXAlignment = LEFT,
})
local armyLabel = UI.Label({
	Size = UDim2.new(1, -20, 0, 18), Position = UDim2.fromOffset(10, 28), TextSize = 13,
	Font = Enum.Font.Gotham, TextColor3 = Colors.Muted, TextXAlignment = LEFT,
})
local commanderUpgrade = wideButton(50, Colors.Good, function()
	Remotes.UpgradeCommander:FireServer()
end)
local skillButtons = {}
for index, name in ipairs(GameConfig.SkillOrder) do
	skillButtons[name] = wideButton(50 + index * 36, Colors.Accent, function()
		Remotes.UseSkill:FireServer(name)
	end)
end
local moveButton = wideButton(158, Colors.Card, function()
	ClientBus.OrderRequested:Fire("Commander")
end)
moveButton.Text = "Điều chỉ huy [C]"
local rallyButton = wideButton(194, Colors.Card, function()
	ClientBus.OrderRequested:Fire("Rally")
end)
rallyButton.Text = "Tập hợp quân [T]"
UI.Panel({
	Name = "CommanderPanel", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -10, 1, PANEL_BOTTOM),
	Size = UDim2.fromOffset(206, 236), Parent = gui,
}, { commanderTitle, armyLabel, commanderUpgrade, skillButtons.Faith, skillButtons.Blessing, moveButton, rallyButton })

local function refreshCommander()
	local now = workspace:GetServerTimeNow()
	local level = player:GetAttribute("CommanderLevel") or 1
	local dead = math.ceil((player:GetAttribute("CommanderRespawnAt") or 0) - now)
	commanderTitle.Text = "👑 Chỉ huy cấp " .. level .. (dead > 0 and " · hồi sinh " .. dead .. "s" or "")
	local castle = GameConfig.Castle[keep:GetAttribute("Level") or 1]
	armyLabel.Text = "Quân số: " .. (player:GetAttribute("ArmyCount") or 0) .. " / " .. castle.armyCap

	local cost = GameConfig.Commander.costs[level]
	commanderUpgrade.Text = cost and ("Nâng cấp (" .. cost .. " vàng)") or "Đã đạt cấp tối đa"
	commanderUpgrade.BackgroundColor3 = cost and gold.Value >= cost and Colors.Good or Colors.Card
	for name, button in pairs(skillButtons) do
		local skill = GameConfig.Skills[name]
		local left = math.ceil((player:GetAttribute(name .. "ReadyAt") or 0) - now)
		local suffix = left > 0 and "còn " .. left .. "s" or "hồi " .. round(GameConfig.SkillCooldown(name, level)) .. "s"
		button.Text = skill.icon .. " " .. skill.displayName .. " [" .. skill.key .. "] · " .. suffix
		button.BackgroundColor3 = left <= 0 and dead <= 0 and Colors.Accent or Colors.Card
	end
end

---------------------------------------------------------------- Bảng mục đang chọn

local selected = nil
local choices = {} -- [số thứ tự nút nâng cấp] = tên nhánh, chỉ có ở cấp rẽ nhánh
local infoTitle = UI.Label({
	Size = UDim2.new(1, -24, 0, 26), Position = UDim2.fromOffset(12, 8), TextSize = 16, TextXAlignment = LEFT,
})
local infoBody = UI.Label({
	Size = UDim2.new(1, -24, 0, 138), Position = UDim2.fromOffset(12, 36), TextSize = 13, Font = Enum.Font.Gotham,
	TextColor3 = Colors.Muted, TextWrapped = true, TextXAlignment = LEFT, TextYAlignment = Enum.TextYAlignment.Top,
})

local upgradeButtons = {}
for index = 1, 2 do
	upgradeButtons[index] = UI.Button({
		Size = UDim2.new(1, -24, 0, 34), Position = UDim2.fromOffset(12, 178 + (index - 1) * 38),
		BackgroundColor3 = Colors.Good, TextSize = 13,
	}, function()
		if not selected then
			return
		end
		if selected:GetAttribute("UnitType") then
			ClientBus.OrderRequested:Fire("Unit")
		else
			Remotes.UpgradeBuilding:FireServer(selected, choices[index])
		end
	end)
end
local sellButton = UI.Button({
	Size = UDim2.new(1, -24, 0, 30), Position = UDim2.fromOffset(12, 256), BackgroundColor3 = Colors.Bad, TextSize = 13,
}, function()
	if selected then
		local remote = selected:GetAttribute("UnitType") and Remotes.DismissUnit or Remotes.SellBuilding
		remote:FireServer(selected)
	end
end)
local info = UI.Panel({
	Name = "SelectionInfo", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, PANEL_BOTTOM),
	Size = UDim2.fromOffset(264, 296), Visible = false, Parent = gui,
}, { infoTitle, infoBody, upgradeButtons[1], upgradeButtons[2], sellButton })

local BUILDING_STATS = {
	{ "damage", "Sát thương", tostring }, { "range", "Tầm bắn", tostring }, { "interval", "Giây mỗi phát", tostring },
	{ "income", "Vàng mỗi 10 giây", tostring }, { "damageBonus", "Sát thương lính", percent },
	{ "healthBonus", "Máu lính", percent }, { "attackSpeed", "Tốc độ đánh", percent },
}

local function healthLine()
	return "Máu: " .. math.ceil(selected:GetAttribute("Health") or 0) .. " / " .. math.ceil(selected:GetAttribute("MaxHealth") or 0)
end

local function setUpgrade(index, label, cost, branch)
	local button = upgradeButtons[index]
	choices[index] = branch
	button.Visible = true
	button.Text = label .. " (" .. cost .. " vàng)"
	button.BackgroundColor3 = gold.Value >= cost and Colors.Good or Colors.Card
end

local function describeBuilding()
	local config = BuildingConfig.Types[selected:GetAttribute("Type")]
	local level, branch = selected:GetAttribute("Level"), selected:GetAttribute("Branch")
	local maxLevel = BuildingConfig.MaxLevel(config)
	local stats = BuildingConfig.GetStats(config, level, branch)
	if not stats then
		return -- thuộc tính mới đồng bộ được một phần, sẽ vẽ lại ngay sau đó
	end
	local target = config.upgradesTo and BuildingConfig.Types[config.upgradesTo]
	local nextStats = target and target.levels[1] or BuildingConfig.GetStats(config, level + 1, branch)
	local owner = selected:GetAttribute("OwnerId")
	local mine = owner == player.UserId or owner == 0

	infoTitle.Text = config.icon .. " " .. config.displayName .. (maxLevel > 1 and " · cấp " .. level or "")
	local lines = { healthLine() }
	for _, entry in ipairs(BUILDING_STATS) do
		local key, name, format = entry[1], entry[2], entry[3]
		local now, after = stats[key], nextStats and nextStats[key]
		if now or after then
			local line = name .. ": " .. format(now or 0)
			if after and after ~= now then
				line = line .. " → " .. format(after)
			end
			table.insert(lines, line)
		end
	end
	if #lines == 1 then
		table.insert(lines, config.description)
	end

	if mine and target then
		setUpgrade(1, "Nâng thành " .. target.displayName, BuildingConfig.ConversionCost(config))
	elseif mine and nextStats then
		setUpgrade(1, "Nâng cấp", nextStats.cost)
	elseif mine and level < maxLevel then
		-- Đến cấp rẽ nhánh: mỗi nút là một nhánh.
		for index, name in ipairs(config.branchOrder) do
			local option = config.branches[name]
			table.insert(lines, "• " .. option.displayName .. ": " .. option.summary)
			setUpgrade(index, "Nhánh " .. option.displayName, option[level + 1].cost, name)
		end
	end
	infoBody.Text = table.concat(lines, "\n")
	local ratio = (selected:GetAttribute("Health") or 0) / (selected:GetAttribute("MaxHealth") or 1)
	sellButton.Visible = mine
	sellButton.Text = "Bán +" .. math.floor((selected:GetAttribute("Invested") or 0) * GameConfig.SELL_REFUND * ratio)
end

local function describeUnit()
	local config = UnitConfig.Types[selected:GetAttribute("UnitType")]
	infoTitle.Text = config.icon .. " " .. config.displayName
	infoBody.Text = table.concat({
		healthLine(),
		"Sát thương gốc: " .. config.damage,
		"Tầm đánh: " .. config.range,
		config.description or "Vòng sáng là phạm vi của Ban Phước.",
	}, "\n")
	upgradeButtons[1].Visible = true
	upgradeButtons[1].Text = "Di chuyển"
	upgradeButtons[1].BackgroundColor3 = Colors.Accent
	sellButton.Visible = config.cost ~= nil
	sellButton.Text = "Cho giải ngũ"
end

local function refreshInfo()
	info.Visible = selected ~= nil
	upgradeButtons[1].Visible = false
	upgradeButtons[2].Visible = false
	table.clear(choices)
	if selected and selected:GetAttribute("UnitType") then
		describeUnit()
	elseif selected then
		describeBuilding()
	end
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
	local eliteOpen = (keep:GetAttribute("Level") or 1) >= GameConfig.ELITE_CASTLE_LEVEL
	for _, card in ipairs(cards) do
		local locked = card.elite and not eliteOpen
		card.price.Text = locked and "🔒 Cấp " .. GameConfig.ELITE_CASTLE_LEVEL or tostring(card.cost)
		card.price.TextColor3 = not locked and gold.Value >= card.cost and Colors.Gold or Colors.Bad
	end
	refreshInfo()
end
gold:GetPropertyChangedSignal("Value"):Connect(refreshCards)
keep:GetAttributeChangedSignal("Level"):Connect(refreshCards)

local ORDER_HINTS = {
	Commander = "Chọn nơi chỉ huy sẽ tới",
	Rally = "Chọn nơi tập hợp toàn quân",
	Unit = "Chọn vị trí đóng quân mới",
}

ClientBus.ModeChanged:Connect(function(mode, name)
	for _, card in ipairs(cards) do
		local active = (mode == "Build" or mode == "Recruit") and card.name == name
		card.button.BackgroundColor3 = active and Colors.Accent or Colors.Card
	end
	moveButton.BackgroundColor3 = mode == "Order" and name == "Commander" and Colors.Accent or Colors.Card
	rallyButton.BackgroundColor3 = mode == "Order" and name == "Rally" and Colors.Accent or Colors.Card
	if mode == "Build" then
		hint.Text = BuildingConfig.Types[name].description .. "  (R: xoay · X: hủy · giữ chuột: xây liên tiếp)"
	elseif mode == "Recruit" then
		local config = UnitConfig.Types[name]
		hint.Text = "Sát thương " .. config.damage .. " · Máu " .. config.health .. " · " .. config.description .. "  (X: hủy)"
	elseif mode == "Order" then
		hint.Text = ORDER_HINTS[name] .. "  (X: hủy)"
	else
		hint.Text = ""
	end
end)

local NUMBER_KEYS = {
	Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five,
	Enum.KeyCode.Six, Enum.KeyCode.Seven, Enum.KeyCode.Eight, Enum.KeyCode.Nine, Enum.KeyCode.Zero,
}

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not gui.Enabled then
		return
	end
	if input.KeyCode == Enum.KeyCode.B then
		showTab(activeTab == "Buildings" and "Units" or "Buildings")
	elseif input.KeyCode == Enum.KeyCode.G then
		Remotes.UseSkill:FireServer("Faith")
	elseif input.KeyCode == Enum.KeyCode.F then
		Remotes.UseSkill:FireServer("Blessing")
	else
		local tab = tabs[activeTab]
		local index = table.find(NUMBER_KEYS, input.KeyCode)
		if index and tab.names[index] then
			tab.request:Fire(tab.names[index])
		end
	end
end)

local function refreshVisible()
	local phase = GameState:GetAttribute("Phase")
	gui.Enabled = phase == "Build" or phase == "Wave"
end
GameState:GetAttributeChangedSignal("Phase"):Connect(refreshVisible)

-- Thu nhỏ cửa hàng trên màn hình hẹp.
local function refreshScale()
	local width = workspace.CurrentCamera.ViewportSize.X
	shopScale.Scale = math.clamp((width - 20) / shop.Size.X.Offset, 0.4, 1)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)

refreshCards()
refreshVisible()
refreshScale()

while true do
	refreshCommander()
	task.wait(0.25)
end
