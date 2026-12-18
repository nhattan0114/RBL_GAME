-- Mua từng người lính, điều quân và cho giải ngũ. Client chỉ gửi yêu cầu, mọi kiểm tra nằm ở đây.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local UnitConfig = require(ReplicatedStorage.Configs.UnitConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local BuildingServer = require(script.Parent.BuildingServer)
local CastleServer = require(script.Parent.CastleServer)
local CombatAI = require(script.Parent.CombatAI)
local EconomyManager = require(script.Parent.EconomyManager)
local Effects = require(script.Parent.Effects)

local ArmyServer = {}

local ROW = 8 -- số lính mỗi hàng khi tập hợp
local SPACING = 3

local function isFinite(value)
	return type(value) == "number" and value == value and math.abs(value) < 10000
end

local function isFree(x, z)
	local cx, cz = GridUtil.ToCell(x, z)
	local half = GameConfig.BUILD_HALF_CELLS
	return math.abs(cx) <= half and math.abs(cz) <= half
		and not GridUtil.IsKeepCell(cx, cz)
		and not BuildingServer.GetBlocker(cx, cz, "Enemy") -- cũng không đứng giữa cổng
end

-- Trả về điểm đứng hợp lệ, hoặc nil kèm lý do.
local function validPoint(point)
	if typeof(point) ~= "Vector3" or not isFinite(point.X) or not isFinite(point.Z) then
		return nil, "Vị trí không hợp lệ"
	end
	if not isFree(point.X, point.Z) then
		return nil, "Không thể đóng quân ở đây"
	end
	return Vector3.new(point.X, 0, point.Z)
end

-- Điểm trống gần `x, z` nhất trong bán kính 3 ô.
local function nearestFree(x, z)
	if isFree(x, z) then
		return Vector3.new(x, 0, z)
	end
	for ring = 1, 3 do
		for dx = -ring, ring do
			for dz = -ring, ring do
				local px, pz = x + dx * GameConfig.GRID_SIZE, z + dz * GameConfig.GRID_SIZE
				if math.max(math.abs(dx), math.abs(dz)) == ring and isFree(px, pz) then
					return Vector3.new(px, 0, pz)
				end
			end
		end
	end
	return nil
end

local function ownedSoldiers(player)
	local list = {}
	for _, unit in ipairs(CombatAI.Units.Ally) do
		if unit.owner == player and unit.type ~= "Commander" then
			table.insert(list, unit)
		end
	end
	return list
end

function ArmyServer.PublishCounts()
	for _, player in ipairs(Players:GetPlayers()) do
		player:SetAttribute("ArmyCount", #ownedSoldiers(player))
	end
end

local function ownUnit(player, model)
	local unit = CombatAI.FromModel(model)
	if unit and unit.team == "Ally" and unit.owner == player then
		return unit
	end
	return nil
end

function ArmyServer.Buy(player, typeName, point)
	local config = type(typeName) == "string" and UnitConfig.Types[typeName]
	if not config or not config.cost then
		return false, "Yêu cầu không hợp lệ"
	end
	if config.elite and CastleServer.Level < GameConfig.ELITE_CASTLE_LEVEL then
		return false, "Cần Lâu Đài cấp " .. GameConfig.ELITE_CASTLE_LEVEL .. " để mua lính cao cấp"
	end
	local position, reason = validPoint(point)
	if not position then
		return false, reason
	end
	local cap = CastleServer.Stats().armyCap
	if #ownedSoldiers(player) >= cap then
		return false, "Đã đủ " .. cap .. " lính, hãy nâng cấp Lâu Đài"
	end
	if not EconomyManager.TrySpend(player, config.cost) then
		return false, "Không đủ vàng"
	end
	local unit = CombatAI.Spawn("Ally", typeName, position, { home = position, owner = player })
	Effects.Play("Recruit", { position = position })
	ArmyServer.PublishCounts()
	return true, unit
end

function ArmyServer.Move(player, model, point)
	local unit = ownUnit(player, model)
	if not unit then
		return false, "Đây không phải lính của bạn"
	end
	local position, reason = validPoint(point)
	if not position then
		return false, reason
	end
	CombatAI.SetHome(unit, position)
	Effects.Play("Order", { position = position })
	return true
end

-- Tập hợp toàn quân quanh một điểm: bộ binh hàng trước (phía xa Lâu Đài), cung thủ hàng sau.
function ArmyServer.Rally(player, point)
	local center, reason = validPoint(point)
	if not center then
		return false, reason
	end
	local soldiers = ownedSoldiers(player)
	if #soldiers == 0 then
		return false, "Bạn chưa có lính nào"
	end
	table.sort(soldiers, function(a, b)
		local ar, br = a.config.ranged and 1 or 0, b.config.ranged and 1 or 0
		if ar ~= br then
			return ar < br
		end
		if a.config.steadiness ~= b.config.steadiness then
			return a.config.steadiness > b.config.steadiness
		end
		return a.id < b.id
	end)
	-- Hướng ra ngoài theo trục chính, để hàng quân song song với tường.
	local ox, oz = 0, center.Z > 0 and 1 or -1
	if math.abs(center.X) > math.abs(center.Z) then
		ox, oz = center.X > 0 and 1 or -1, 0
	end
	for index, unit in ipairs(soldiers) do
		local row = math.floor((index - 1) / ROW)
		local inRow = math.min(ROW, #soldiers - row * ROW)
		local side = ((index - 1) % ROW - (inRow - 1) / 2) * SPACING
		local back = -row * SPACING
		local home = nearestFree(center.X + ox * back + oz * side, center.Z + oz * back + ox * side)
		CombatAI.SetHome(unit, home or center)
	end
	Effects.Play("Order", { position = center })
	return true
end

function ArmyServer.Dismiss(player, model)
	local unit = ownUnit(player, model)
	if not unit or not unit.config.cost then
		return false, "Không thể cho giải ngũ"
	end
	local refund = math.floor(unit.config.cost * GameConfig.DISMISS_REFUND * unit.health / unit.maxHealth)
	EconomyManager.Add(player, refund)
	CombatAI.Remove(unit)
	ArmyServer.PublishCounts()
	return true, refund
end

function ArmyServer.RemovePlayer(player)
	for _, unit in ipairs(ownedSoldiers(player)) do
		CombatAI.Remove(unit)
	end
end

CombatAI.AllyDied:Connect(ArmyServer.PublishCounts)

return ArmyServer
