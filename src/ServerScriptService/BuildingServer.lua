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
	Destroyed = Signal.new(),
	-- GameManager gán: trả về true nếu có địch đứng trong vùng sắp xây.
	IsAreaOccupied = function()
		return false
	end,
}

local cells = {} -- [key] = bản ghi công trình
local nextId = 0

local function isInteger(value)
	return type(value) == "number" and value == value and math.abs(value) < 1000 and math.floor(value) == value
end

local function countOwned(player)
	local count = 0
	for _, building in pairs(BuildingServer.Buildings) do
		if building.owner == player then
			count = count + 1
		end
	end
	return count
end

local function applyLevel(building, level)
	local stats = building.config.levels[level]
	building.level = level
	building.stats = stats
	building.maxHealth = stats.health
	building.health = stats.health
	building.model:SetAttribute("Level", level)
	building.model:SetAttribute("MaxHealth", stats.health)
	building.model:SetAttribute("Health", stats.health)
	AssetFactory.ApplyLevel(building.model, level)
end

local function remove(building)
	BuildingServer.Buildings[building.id] = nil
	building.destroyed = true
	for _, cell in ipairs(building.cells) do
		cells[GridUtil.Key(cell.x, cell.z)] = nil
	end
	BuildingServer.GridVersion = BuildingServer.GridVersion + 1
	building.model:Destroy()
	BuildingServer.Destroyed:Fire(building)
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

	local footprint = GridUtil.CellsOf(cx, cz, config.size)
	for _, cell in ipairs(footprint) do
		local ok, reason = GridUtil.IsBuildable(cell.x, cell.z)
		if not ok then
			return false, reason
		end
		if cells[GridUtil.Key(cell.x, cell.z)] then
			return false, "Ô này đã có công trình"
		end
	end
	if config.blocks and BuildingServer.IsAreaOccupied(cx, cz, config.size) then
		return false, "Có địch đang đứng ở đây"
	end
	if countOwned(player) >= GameConfig.MAX_BUILDINGS_PER_PLAYER then
		return false, "Đã đạt giới hạn số công trình"
	end
	local cost = config.levels[1].cost
	if not EconomyManager.TrySpend(player, cost) then
		return false, "Không đủ vàng"
	end

	nextId = nextId + 1
	local position = GridUtil.CenterOf(cx, cz, config.size)
	local model = ReplicatedStorage.Assets.Buildings[typeName]:Clone()
	local building = {
		id = nextId,
		type = typeName,
		config = config,
		owner = player,
		invested = cost,
		cells = footprint,
		position = position,
		model = model,
	}
	model:SetAttribute("BuildingId", building.id)
	model:SetAttribute("Type", typeName)
	model:SetAttribute("OwnerId", player.UserId)
	model:SetAttribute("Invested", cost)
	applyLevel(building, 1)
	model:PivotTo(CFrame.new(position) * CFrame.Angles(0, math.rad(90 * rotation), 0))
	model.Parent = workspace.Buildings

	BuildingServer.Buildings[building.id] = building
	for _, cell in ipairs(footprint) do
		cells[GridUtil.Key(cell.x, cell.z)] = building
	end
	BuildingServer.GridVersion = BuildingServer.GridVersion + 1
	Effects.Play("Build", { position = position })
	return true, building
end

function BuildingServer.Upgrade(player, model)
	local building = BuildingServer.FromModel(model)
	if not building then
		return false, "Công trình không tồn tại"
	end
	if not BuildingServer.CanManage(player, building) then
		return false, "Đây không phải công trình của bạn"
	end
	local nextStats = building.config.levels[building.level + 1]
	if not nextStats then
		return false, "Đã đạt cấp tối đa"
	end
	if not EconomyManager.TrySpend(player, nextStats.cost) then
		return false, "Không đủ vàng"
	end
	building.invested = building.invested + nextStats.cost
	model:SetAttribute("Invested", building.invested)
	applyLevel(building, building.level + 1)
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
