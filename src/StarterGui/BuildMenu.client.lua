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
	Size = UDim2.fromOffset(math.max(10, #BuildingConfig.Order, #UnitConfig.Order) * (CARD_WIDTH + 6) + 10, BAR_HEIGHT + 34), BackgroundTransparency = 1, Parent = gui,
})
local shopScale = UI.Create("UIScale", { Parent = shop })

local cards = {} -- danh sách { button, price, cost, name, elite, hero }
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
		TextColor3 = Colors.Muted, Text = index == 11 and "-" or tostring(index % 10), Parent = card,
	})
	table.insert(cards, { button = card, price = price, cost = cost, name = typeName, elite = config.elite, hero = config.hero })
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

createTab("Buildings", "🏰 Công trình [B]", -233, BuildingConfig.Order, BuildingConfig.Types, ClientBus.BuildRequested)
createTab("Units", "⚔️ Quân lính [B]", -75, UnitConfig.Order, UnitConfig.Types, ClientBus.UnitRequested)
createTab("Heroes", "🦸 Anh hùng [N]", 83, UnitConfig.HeroOrder, UnitConfig.Types, ClientBus.UnitRequested)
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
-- Kỹ năng cần chỉ điểm thì vào chế độ chọn nơi thi triển, còn lại dùng ngay.
local function requestSkill(name)
	if GameConfig.Skills[name].targeted then
		ClientBus.OrderRequested:Fire(name)
	else
		Remotes.UseSkill:FireServer(name)
	end
end
local HERO_NAMES = { Paladin = "Gonbal", Archmage = "Bát Vòng", Shieldbearer = "Logard" } -- tên ngắn cho vừa nút
local skillOrder = table.clone(GameConfig.SkillOrder)
for _, name in ipairs(GameConfig.HeroSkillOrder) do
	table.insert(skillOrder, name)
end
for index, name in ipairs(skillOrder) do
	skillButtons[name] = wideButton(50 + index * 36, Colors.Accent, function()
		requestSkill(name)
	end)
end
local belowSkills = 86 + #skillOrder * 36
local moveButton = wideButton(belowSkills, Colors.Card, function()
	ClientBus.OrderRequested:Fire("Commander")
end)
moveButton.Text = "Điều chỉ huy [C]"
local rallyButton = wideButton(belowSkills + 36, Colors.Card, function()
	ClientBus.OrderRequested:Fire("Rally")
end)
rallyButton.Text = "Tập hợp quân [T]"
UI.Panel({
	Name = "CommanderPanel", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -10, 1, PANEL_BOTTOM),
	Size = UDim2.fromOffset(206, belowSkills + 78), Parent = gui,
}, { commanderTitle, armyLabel, commanderUpgrade, skillButtons.Faith, skillButtons.Blessing, skillButtons.HolyAura, skillButtons.Meteor, skillButtons.ShieldWall, moveButton, rallyButton })

local function refreshCommander()
	local now = workspace:GetServerTimeNow()
	local level = player:GetAttribute("CommanderLevel") or 1
	local dead = math.ceil((player:GetAttribute("CommanderRespawnAt") or 0) - now)
	commanderTitle.Text = "👑 Chỉ huy cấp " .. level .. (dead > 0 and " · hồi sinh " .. dead .. "s" or "")
	armyLabel.Text = "Quân số: " .. (player:GetAttribute("ArmyCount") or 0) .. " / " .. (GameState:GetAttribute("ArmyCap") or 0)

	local cost = GameConfig.Commander.costs[level]
	commanderUpgrade.Text = cost and ("Nâng cấp (" .. cost .. " vàng)") or "Đã đạt cấp tối đa"
	commanderUpgrade.BackgroundColor3 = cost and gold.Value >= cost and Colors.Good or Colors.Card
	for name, button in pairs(skillButtons) do
		local skill = GameConfig.Skills[name]
		local left = math.ceil((player:GetAttribute(name .. "ReadyAt") or 0) - now)
		local ready = dead <= 0
		if skill.hero then
			ready = player:GetAttribute("Has" .. skill.hero) == true
		end
		local suffix = skill.hero and not ready and "cần " .. HERO_NAMES[skill.hero] or left > 0 and "còn " .. left .. "s" or "hồi " .. round(GameConfig.SkillCooldown(name, level)) .. "s"
		button.Text = skill.icon .. " " .. skill.displayName .. " [" .. skill.key .. "] · " .. suffix
		button.BackgroundColor3 = left <= 0 and ready and Colors.Accent or Colors.Card
	end
end

---------------------------------------------------------------- Bảng mục đang chọn

local selected = nil -- công trình đang chọn
local squad = {} -- các lính đang chọn
local confirmDismiss = false -- giải ngũ cả nhóm phải bấm hai lần
local choices = {} -- [số thứ tự nút nâng cấp] = tên nhánh, chỉ có ở cấp rẽ nhánh
local infoTitle = UI.Label({
	Size = UDim2.new(1, -24, 0, 26), Position = UDim2.fromOffset(12, 8), TextSize = 16, TextXAlignment = LEFT,
})
local infoBody = UI.Label({
	Size = UDim2.new(1, -24, 0, 138), Position = UDim2.fromOffset(12, 36), TextSize = 13, Font = Enum.Font.Gotham,
	TextColor3 = Colors.Muted, TextWrapped = true, TextXAlignment = LEFT, TextYAlignment = Enum.TextYAlignment.Top,
})

local refreshInfo
local upgradeButtons = {}
for index = 1, 2 do
	upgradeButtons[index] = UI.Button({
		Size = UDim2.new(1, -24, 0, 34), Position = UDim2.fromOffset(12, 178 + (index - 1) * 38),
		BackgroundColor3 = Colors.Good, TextSize = 13,
	}, function()
		if #squad > 0 then
			ClientBus.OrderRequested:Fire(index == 1 and "Unit" or "Face")
		elseif selected then
			Remotes.UpgradeBuilding:FireServer(selected, choices[index])
		end
	end)
end
local sellButton = UI.Button({
	Size = UDim2.new(1, -24, 0, 30), Position = UDim2.fromOffset(12, 256), BackgroundColor3 = Colors.Bad, TextSize = 13,
}, function()
	if #squad > 1 and not confirmDismiss then
		confirmDismiss = true
		refreshInfo()
	elseif #squad > 0 then
		Remotes.DismissUnits:FireServer(squad)
	elseif selected then
		Remotes.SellBuilding:FireServer(selected)
	end
end)
-- Chọn đội hình, chỉ hiện khi đang chọn nhiều lính.
local INFO_HEIGHT, FORMATION_ROW = 296, 36
local formationButtons = {}
local function setFormation(name)
	ClientBus.Formation = name
	for other, button in pairs(formationButtons) do
		button.BackgroundColor3 = other == name and Colors.Accent or Colors.Card
	end
	ClientBus.FormationRequested:Fire(name)
end
for index, name in ipairs(GameConfig.FormationOrder) do
	local config = GameConfig.Formations[name]
	formationButtons[name] = UI.Button({
		Name = "Formation" .. name, Size = UDim2.new(0.5, -15, 0, 30), Position = UDim2.new((index - 1) / 2, index == 1 and 12 or 3, 0, 292),
		TextSize = 13, BackgroundColor3 = name == ClientBus.Formation and Colors.Accent or Colors.Card,
		Text = config.icon .. " " .. config.displayName .. " [K]",
	}, function()
		setFormation(name)
	end)
end
local info = UI.Panel({
	Name = "SelectionInfo", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, PANEL_BOTTOM),
	Size = UDim2.fromOffset(264, INFO_HEIGHT), Visible = false, Parent = gui,
}, { infoTitle, infoBody, upgradeButtons[1], upgradeButtons[2], sellButton, formationButtons.Square, formationButtons.Triangle })

local BUILDING_STATS = {
	{ "damage", "Sát thương", tostring }, { "range", "Tầm bắn", tostring }, { "interval", "Giây mỗi phát", tostring },
	{ "splash", "Bán kính nổ", tostring },
	{ "income", "Vàng mỗi " .. BuildingConfig.Types.House.incomeInterval .. " giây", tostring }, { "housing", "Giới hạn lính cộng thêm", tostring }, { "damageBonus", "Sát thương lính", percent },
	{ "healthBonus", "Máu lính", percent }, { "attackSpeed", "Tốc độ đánh", percent },
}

local function healthLine(model)
	return "Máu: " .. math.ceil(model:GetAttribute("Health") or 0) .. " / " .. math.ceil(model:GetAttribute("MaxHealth") or 0)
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
	local lines = { healthLine(selected) }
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

local function describeSquad()
	local dismissable = 0
	for _, model in ipairs(squad) do
		if UnitConfig.Types[model:GetAttribute("UnitType")].cost then
			dismissable = dismissable + 1
		end
	end
	if #squad == 1 then
		local config = UnitConfig.Types[squad[1]:GetAttribute("UnitType")]
		infoTitle.Text = config.icon .. " " .. config.displayName
		local lines = {
			healthLine(squad[1]),
			"Sát thương gốc: " .. config.damage,
			"Tầm đánh: " .. config.range,
		}
		if config.mana then
			table.insert(lines, "Mana: " .. (squad[1]:GetAttribute("Mana") or 0) .. " / " .. config.mana.max)
		end
		table.insert(lines, config.description or "Vòng sáng là phạm vi của Ban Phước.")
		infoBody.Text = table.concat(lines, "\n")
	else
		-- Đếm theo loại, đúng thứ tự cửa hàng.
		local counts = {}
		for _, model in ipairs(squad) do
			local name = model:GetAttribute("UnitType")
			counts[name] = (counts[name] or 0) + 1
		end
		local lines = {}
		if counts.Commander then
			table.insert(lines, "👑 Chỉ Huy")
		end
		for _, name in ipairs(UnitConfig.HeroOrder) do
			if counts[name] then
				table.insert(lines, UnitConfig.Types[name].icon .. " " .. UnitConfig.Types[name].displayName)
			end
		end
		for _, name in ipairs(UnitConfig.Order) do
			if counts[name] then
				table.insert(lines, counts[name] .. " × " .. UnitConfig.Types[name].displayName)
			end
		end
		infoTitle.Text = "⚔️ Đã chọn " .. #squad .. " quân"
		infoBody.Text = table.concat(lines, "\n")
	end
	for index, text in ipairs({ "Di chuyển", "Xoay hướng" }) do
		upgradeButtons[index].Visible = true
		upgradeButtons[index].Text = text
		upgradeButtons[index].BackgroundColor3 = Colors.Accent
	end
	sellButton.Visible = dismissable > 0
	sellButton.Text = confirmDismiss and "Bấm lần nữa để giải ngũ " .. dismissable .. " lính"
		or (#squad > 1 and "Cho giải ngũ " .. dismissable .. " lính" or "Cho giải ngũ")
end

function refreshInfo()
	info.Visible = selected ~= nil or #squad > 0
	info.Size = UDim2.fromOffset(264, INFO_HEIGHT + (#squad > 1 and FORMATION_ROW or 0))
	for _, button in pairs(formationButtons) do
		button.Visible = #squad > 1
	end
	upgradeButtons[1].Visible = false
	upgradeButtons[2].Visible = false
	table.clear(choices)
	if #squad > 0 then
		describeSquad()
	elseif selected then
		describeBuilding()
	end
end

local selectionConnection = nil
ClientBus.SelectionChanged:Connect(function(model, units)
	if selectionConnection then
		selectionConnection:Disconnect()
		selectionConnection = nil
	end
	selected = model
	squad = units
	confirmDismiss = false
	local watched = model or (#units == 1 and units[1])
	if watched then
		selectionConnection = watched.AttributeChanged:Connect(function()
			refreshInfo()
		end)
	end
	refreshInfo()
end)

---------------------------------------------------------------- Trạng thái

local function refreshCards()
	local eliteOpen = (keep:GetAttribute("Level") or 1) >= GameConfig.ELITE_CASTLE_LEVEL
	for _, card in ipairs(cards) do
		local locked = card.elite and not eliteOpen
		card.price.Text = locked and "🔒 Cấp " .. GameConfig.ELITE_CASTLE_LEVEL or tostring(card.cost)
		if card.hero then
			locked = player:GetAttribute("Has" .. card.name) == true
			card.price.Text = locked and "Đã có" or tostring(card.cost)
		end
		card.price.TextColor3 = not locked and gold.Value >= card.cost and Colors.Gold or Colors.Bad
	end
	refreshInfo()
end
gold:GetPropertyChangedSignal("Value"):Connect(refreshCards)
keep:GetAttributeChangedSignal("Level"):Connect(refreshCards)
for _, name in ipairs(UnitConfig.HeroOrder) do
	player:GetAttributeChangedSignal("Has" .. name):Connect(refreshCards)
end

-- Nhắc cách điều khiển khi đang chọn lính.
local function refreshHint()
	hint.Text = #squad > 0 and "Chuột phải: tới đây · giữ chuột phải rồi kéo: chọn hướng nhìn · R: xoay 45° · K: đổi đội hình · X: bỏ chọn" or ""
end
ClientBus.SelectionChanged:Connect(refreshHint)

local ORDER_HINTS = {
	Commander = "Chọn nơi chỉ huy sẽ tới",
	Rally = "Chọn nơi tập hợp toàn quân",
	Unit = "Chọn vị trí đóng quân mới",
	Face = "Chọn hướng cho lính quay mặt về",
	Meteor = "Chọn nơi thiên thạch rơi xuống",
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
		hint.Text = "Sát thương " .. config.damage .. " · Máu " .. config.health .. " · " .. config.description .. "  (R: xoay hướng · X: hủy)"
	elseif mode == "Order" then
		hint.Text = ORDER_HINTS[name] .. "  (X: hủy)"
	else
		refreshHint()
	end
end)

local NUMBER_KEYS = {
	Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five,
	Enum.KeyCode.Six, Enum.KeyCode.Seven, Enum.KeyCode.Eight, Enum.KeyCode.Nine, Enum.KeyCode.Zero,
	Enum.KeyCode.Minus,
}

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not gui.Enabled then
		return
	end
	if input.KeyCode == Enum.KeyCode.B then
		showTab(activeTab == "Buildings" and "Units" or "Buildings")
	elseif input.KeyCode == Enum.KeyCode.N then
		showTab("Heroes")
	elseif input.KeyCode == Enum.KeyCode.Z then
		Remotes.UseSkill:FireServer("HolyAura")
	elseif input.KeyCode == Enum.KeyCode.Y then
		Remotes.UseSkill:FireServer("ShieldWall")
	elseif input.KeyCode == Enum.KeyCode.M then
		requestSkill("Meteor")
	elseif input.KeyCode == Enum.KeyCode.K then
		setFormation(ClientBus.Formation == "Square" and "Triangle" or "Square")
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
