-- Đặt / nâng cấp / bán công trình. Client chỉ gửi yêu cầu, mọi kiểm tra nằm ở đây.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BuildingConfig = require(ReplicatedStorage.Configs.BuildingConfig)
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Signal = require(ReplicatedStorage.Shared.Signal)
local AssetFactory = require(script.Parent.AssetFactory)
local EconomyManager = require(script.Parent.EconomyManager)
local Effects = require(script.Parent.Effects)

local BuildingServer = {
	Buildings = {}, -- [id] = bản ghi công trình
	GridVersion = 0, -- tăng mỗi khi lưới thay đổi, AI dựa vào đây để tính lại đường
	Changed = Signal.new(), -- có công trình được xây, nâng cấp hoặc mất đi
	-- GameManager gán: trả về true nếu có quân đứng trong vùng sắp xây.
	IsAreaOccupied = function()
		return false
	end,
}

local cells = {} -- [key] = bản ghi công trình
local nextId = 0

local function isInteger(value)
	return type(value) == "number" and value == value and math.abs(value) < 1000 and math.floor(value) == value
end

local function countWhere(key, value)
	local count = 0
	for _, building in pairs(BuildingServer.Buildings) do
		if building[key] == value then
			count = count + 1
		end
	end
	return count
end

local function applyLevel(building, level, branch)
	local stats = BuildingConfig.GetStats(building.config, level, branch)
	building.level = level
	building.branch = branch
	building.stats = stats
	building.maxHealth = stats.health
	building.health = stats.health
	building.model:SetAttribute("Branch", branch) -- trước Level: client cần nhánh để tra chỉ số cấp 4
	building.model:SetAttribute("Level", level)
	building.model:SetAttribute("MaxHealth", stats.health)
	building.model:SetAttribute("Health", stats.health)
	AssetFactory.ApplyLevel(building.model, level)
end

-- Hai kiểu chi tiết theo 4 phía N/E/S/W, thay đổi theo ô bên cạnh:
-- "Arm" (chân tháp gỗ) chỉ hiện ở phía nối với tường, cổng, tháp để hàng tường liền mạch;
-- "Rail" (lan can tường) chỉ hiện ở phía hở, để mặt tường thông nhau cho cung thủ đứng.
local ARMS = {
	{ name = "ArmN", rail = "RailN", x = 0, z = -1, opposite = "ArmS" }, { name = "ArmE", rail = "RailE", x = 1, z = 0, opposite = "ArmW" },
	{ name = "ArmS", rail = "RailS", x = 0, z = 1, opposite = "ArmN" }, { name = "ArmW", rail = "RailW", x = -1, z = 0, opposite = "ArmE" },
}

local function refreshArms(building)
	if not building.arms and not building.rails then
		return
	end
	local cell, shown, count = building.cells[1], {}, 0
	for _, arm in ipairs(ARMS) do
		local other = cells[GridUtil.Key(cell.x + arm.x, cell.z + arm.z)]
		if other and other.config.size == 1 then
			shown[arm.name] = true
			count = count + 1
		end
	end
	if building.rails then
		for _, arm in ipairs(ARMS) do
			building.rails[arm.rail].Parent = not shown[arm.name] and building.model or nil
		end
		return
	end
	if count == 0 then -- đứng một mình: theo hướng người chơi xoay
		shown[building.rotation % 2 == 0 and "ArmE" or "ArmN"] = true
		count = 1
	end
	if count == 1 then -- đầu hàng: kéo dài sang phía đối diện cho đủ ô
		for _, arm in ipairs(ARMS) do
			if shown[arm.name] then
				shown[arm.opposite] = true
				break
			end
		end
	end
	for name, arm in pairs(building.arms) do
		arm.Parent = shown[name] and building.model or nil
	end
end

local function refreshNeighbors(building)
	if building.config.size ~= 1 then
		return
	end
	local cell = building.cells[1]
	for _, arm in ipairs(ARMS) do
		local other = cells[GridUtil.Key(cell.x + arm.x, cell.z + arm.z)]
		if other then
			refreshArms(other)
		end
	end
end

-- Dựng model cho công trình theo loại hiện tại và gắn thông tin cho client đọc.
local function createModel(building)
	local model = ReplicatedStorage.Assets.Buildings[building.type]:Clone()
	building.model = model
	model:SetAttribute("BuildingId", building.id)
	model:SetAttribute("Type", building.type)
	model:SetAttribute("OwnerId", building.owner and building.owner.UserId or 0)
	model:SetAttribute("Invested", building.invested)
	applyLevel(building, 1)
	building.arms, building.rails = nil, nil
	if model:FindFirstChild("ArmN") then
		building.arms = {}
		for _, arm in ipairs(ARMS) do
			building.arms[arm.name] = model[arm.name]
		end
	elseif model:FindFirstChild("RailN") then
		building.rails = {}
		for _, arm in ipairs(ARMS) do
			building.rails[arm.rail] = model[arm.rail]
		end
	end
	-- Công trình có nhánh tự xếp theo ô bên cạnh nên không xoay cả khối.
	local turn = (building.arms or building.rails) and 0 or building.rotation
	model:PivotTo(CFrame.new(building.position) * CFrame.Angles(0, math.rad(90 * turn), 0))
	refreshArms(building)
	model.Parent = workspace.Buildings
end

-- Tạo công trình mà không kiểm tra hay trừ vàng. owner = nil: của chung.
local function create(owner, typeName, cx, cz, rotation, invested)
	nextId = nextId + 1
	local config = BuildingConfig.Types[typeName]
	local building = {
		id = nextId,
		type = typeName,
		config = config,
		owner = owner,
		invested = invested,
		cells = GridUtil.CellsOf(cx, cz, config.size),
		position = GridUtil.CenterOf(cx, cz, config.size),
		rotation = rotation,
	}
	createModel(building)
	BuildingServer.Buildings[building.id] = building
	for _, cell in ipairs(building.cells) do
		cells[GridUtil.Key(cell.x, cell.z)] = building
	end
	refreshArms(building)
	refreshNeighbors(building)
	BuildingServer.GridVersion = BuildingServer.GridVersion + 1
	BuildingServer.Changed:Fire()
	return building
end

-- Nâng bản gỗ thành bản đá tại chỗ.
local function convert(player, building)
	if not BuildingServer.CanManage(player, building) then
		return false, "Đây không phải công trình của bạn"
	end
	local cost = BuildingConfig.ConversionCost(building.config)
	if not EconomyManager.TrySpend(player, cost) then
		return false, "Không đủ vàng"
	end
	local old = building.model
	building.type = building.config.upgradesTo
	building.config = BuildingConfig.Types[building.type]
	building.invested = building.invested + cost
	createModel(building)
	old:Destroy()
	Effects.Play("Upgrade", { position = building.position })
	BuildingServer.Changed:Fire()
	return true, building
end

local function remove(building)
	BuildingServer.Buildings[building.id] = nil
	building.destroyed = true
	for _, cell in ipairs(building.cells) do
		cells[GridUtil.Key(cell.x, cell.z)] = nil
	end
	refreshNeighbors(building)
	BuildingServer.GridVersion = BuildingServer.GridVersion + 1
	building.model:Destroy()
	BuildingServer.Changed:Fire()
end

function BuildingServer.GetAt(cx, cz)
	return cells[GridUtil.Key(cx, cz)]
end

-- Công trình chặn đội `team` tại ô này (nil nếu đi được).
function BuildingServer.GetBlocker(cx, cz, team)
	local building = cells[GridUtil.Key(cx, cz)]
	if not building or not building.config.blocks then
		return nil
	end
	if team == "Ally" and building.config.alliesPass then
		return nil
	end
	return building
end

-- Độ cao mặt tường ở ô này, nil nếu không có tường đứng lên được.
function BuildingServer.GetWallTop(cx, cz)
	local building = cells[GridUtil.Key(cx, cz)]
	return building and building.config.walkHeight
end

function BuildingServer.FromModel(model)
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return nil
	end
	local id = model:GetAttribute("BuildingId")
	local building = id and BuildingServer.Buildings[id]
	if building and building.model == model then
		return building
	end
	return nil
end

-- Chủ công trình, hoặc bất kỳ ai nếu chủ đã rời server.
function BuildingServer.CanManage(player, building)
	return building.owner == player or building.owner == nil
end

function BuildingServer.Place(player, typeName, cx, cz, rotation)
	local config = type(typeName) == "string" and BuildingConfig.Types[typeName]
	if not config or not isInteger(cx) or not isInteger(cz) then
		return false, "Yêu cầu không hợp lệ"
	end
	rotation = isInteger(rotation) and rotation % 4 or 0

	local under = cells[GridUtil.Key(cx, cz)]
	if under and config.replaces == under.type then
		return convert(player, under)
	end
	for _, cell in ipairs(GridUtil.CellsOf(cx, cz, config.size)) do
		local ok, reason = GridUtil.IsBuildable(cell.x, cell.z)
		if not ok then
			return false, reason
		end
		if cells[GridUtil.Key(cell.x, cell.z)] then
			return false, "Ô này đã có công trình"
		end
	end
	if config.blocks and BuildingServer.IsAreaOccupied(cx, cz, config.size) then
		return false, "Có quân đang đứng ở đây"
	end
	if config.maxCount and countWhere("type", typeName) >= config.maxCount then
		return false, "Chỉ được xây tối đa " .. config.maxCount .. " " .. config.displayName
	end
	if countWhere("owner", player) >= GameConfig.MAX_BUILDINGS_PER_PLAYER then
		return false, "Đã đạt giới hạn số công trình"
	end
	local cost = config.levels[1].cost
	if not EconomyManager.TrySpend(player, cost) then
		return false, "Không đủ vàng"
	end
	local building = create(player, typeName, cx, cz, rotation, cost)
	Effects.Play("Build", { position = building.position })
	return true, building
end

-- Thành gỗ có sẵn: vành tường vuông, 4 cổng, tháp ở góc và hai bên cổng. Không bán lấy vàng được.
function BuildingServer.BuildStarterFort()
	local radius, offset = GameConfig.STARTER_FORT.radius, GameConfig.STARTER_FORT.towerOffset
	for i = -radius, radius do
		local typeName = "WoodWall"
		if i == 0 then
			typeName = "WoodGate"
		elseif math.abs(i) == radius or math.abs(i) == offset then
			typeName = "WoodTower"
		end
		create(nil, typeName, i, -radius, 0, 0)
		create(nil, typeName, i, radius, 2, 0)
		if math.abs(i) < radius then
			create(nil, typeName, radius, i, 1, 0)
			create(nil, typeName, -radius, i, 3, 0)
		end
	end
end

-- branch: nhánh người chơi chọn, chỉ dùng khi lên cấp 4 của nhà huấn luyện.
function BuildingServer.Upgrade(player, model, branch)
	local building = BuildingServer.FromModel(model)
	if not building then
		return false, "Công trình không tồn tại"
	end
	if not BuildingServer.CanManage(player, building) then
		return false, "Đây không phải công trình của bạn"
	end
	if building.config.upgradesTo then
		return convert(player, building)
	end
	if building.level >= BuildingConfig.MaxLevel(building.config) then
		return false, "Đã đạt cấp tối đa"
	end
	branch = building.branch or (type(branch) == "string" and branch or nil)
	local nextStats = BuildingConfig.GetStats(building.config, building.level + 1, branch)
	if not nextStats then
		return false, "Hãy chọn một nhánh nâng cấp"
	end
	if building.level + 1 <= #building.config.levels then
		branch = nil -- chưa tới cấp rẽ nhánh
	end
	if not EconomyManager.TrySpend(player, nextStats.cost) then
		return false, "Không đủ vàng"
	end
	building.invested = building.invested + nextStats.cost
	model:SetAttribute("Invested", building.invested)
	applyLevel(building, building.level + 1, branch)
	BuildingServer.Changed:Fire()
	Effects.Play("Upgrade", { position = building.position })
	return true, building
end

function BuildingServer.Sell(player, model)
	local building = BuildingServer.FromModel(model)
	if not building then
		return false, "Công trình không tồn tại"
	end
	if not BuildingServer.CanManage(player, building) then
		return false, "Đây không phải công trình của bạn"
	end
	-- Công trình hư hại bán được ít hơn, tránh bán tháo ngay trước khi vỡ.
	local refund = math.floor(building.invested * GameConfig.SELL_REFUND * building.health / building.maxHealth)
	EconomyManager.Add(player, refund)
	remove(building)
	Effects.Play("Sell", { position = building.position })
	return true, refund
end

function BuildingServer.Damage(building, amount)
	if building.destroyed then
		return
	end
	building.health = building.health - amount
	if building.health <= 0 then
		remove(building)
		Effects.Play("Collapse", { position = building.position, size = building.config.size })
	else
		building.model:SetAttribute("Health", building.health)
	end
end

function BuildingServer.RepairAll()
	for _, building in pairs(BuildingServer.Buildings) do
		building.health = building.maxHealth
		building.model:SetAttribute("Health", building.health)
	end
end

function BuildingServer.ClearAll()
	local all = {}
	for _, building in pairs(BuildingServer.Buildings) do
		table.insert(all, building)
	end
	for _, building in ipairs(all) do
		remove(building)
	end
end

-- Khi người chơi rời đi, công trình ở lại và trở thành của chung.
Players.PlayerRemoving:Connect(function(player)
	for _, building in pairs(BuildingServer.Buildings) do
		if building.owner == player then
			building.owner = nil
			building.model:SetAttribute("OwnerId", 0)
		end
	end
end)

return BuildingServer
