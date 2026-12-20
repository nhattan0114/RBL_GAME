-- Mua từng người lính, điều quân và cho giải ngũ. Client chỉ gửi yêu cầu, mọi kiểm tra nằm ở đây.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local UnitConfig = require(ReplicatedStorage.Configs.UnitConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local BuildingServer = require(script.Parent.BuildingServer)
local Buffs = require(script.Parent.Buffs)
local CastleServer = require(script.Parent.CastleServer)
local CombatAI = require(script.Parent.CombatAI)
local EconomyManager = require(script.Parent.EconomyManager)
local Effects = require(script.Parent.Effects)

local ArmyServer = {}

local ROW = 8 -- số lính mỗi hàng khi tập hợp
local SPACING = 3
local MAX_GROUP = 200 -- số lính tối đa trong một lệnh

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

-- Điểm trống gần `x, z` nhất trong bán kính 3 ô, không trùng chỗ đã chia cho lính khác.
local function nearestFree(x, z, taken)
	local function usable(px, pz)
		if not isFree(px, pz) then
			return false
		end
		for _, spot in ipairs(taken) do
			if math.abs(spot.X - px) < 2 and math.abs(spot.Z - pz) < 2 then
				return false
			end
		end
		return true
	end
	if usable(x, z) then
		return Vector3.new(x, 0, z)
	end
	for ring = 1, 3 do
		for dx = -ring, ring do
			for dz = -ring, ring do
				local px, pz = x + dx * GameConfig.GRID_SIZE, z + dz * GameConfig.GRID_SIZE
				if math.max(math.abs(dx), math.abs(dz)) == ring and usable(px, pz) then
					return Vector3.new(px, 0, pz)
				end
			end
		end
	end
	return nil
end

-- Hướng nhìn do client gửi, đã chuẩn hóa; nil nếu không hợp lệ.
local function validFacing(facing)
	if typeof(facing) ~= "Vector3" or not isFinite(facing.X) or not isFinite(facing.Z) then
		return nil
	end
	local length = math.sqrt(facing.X * facing.X + facing.Z * facing.Z)
	if length < 0.01 then
		return nil
	end
	return Vector3.new(facing.X / length, 0, facing.Z / length)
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

-- Lọc danh sách model client gửi lên: chỉ giữ quân của chính người chơi, mỗi lính một lần.
local function ownUnits(player, models)
	local units, seen = {}, {}
	if typeof(models) ~= "table" then
		return units
	end
	for index = 1, MAX_GROUP do
		local unit = models[index] ~= nil and ownUnit(player, models[index])
		if unit and not seen[unit] then
			seen[unit] = true
			table.insert(units, unit)
		end
	end
	return units
end

-- Số lính tối đa mỗi người: theo cấp Lâu Đài, cộng thêm từ nhà dân.
function ArmyServer.Cap()
	return CastleServer.Stats().armyCap + Buffs.Housing()
end

function ArmyServer.Buy(player, typeName, point, facing)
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
	local cap = ArmyServer.Cap()
	if #ownedSoldiers(player) >= cap then
		return false, "Đã đủ " .. cap .. " lính, hãy xây Nhà Dân hoặc nâng cấp Lâu Đài"
	end
	if not EconomyManager.TrySpend(player, config.cost) then
		return false, "Không đủ vàng"
	end
	local unit = CombatAI.Spawn("Ally", typeName, position, {
		home = position, owner = player, facing = validFacing(facing) or GridUtil.CampFacing(position),
	})
	Effects.Play("Recruit", { position = position })
	ArmyServer.PublishCounts()
	return true, unit
end

-- Xếp đội hình nhìn về `facing`: bộ binh hàng trước, cung thủ hàng sau. `center` là giữa hàng đầu.
local function formUp(units, center, facing)
	table.sort(units, function(a, b)
		local ar, br = a.config.ranged and 1 or 0, b.config.ranged and 1 or 0
		if ar ~= br then
			return ar < br
		end
		if a.config.steadiness ~= b.config.steadiness then
			return a.config.steadiness > b.config.steadiness
		end
		return a.id < b.id
	end)
	local taken = {}
	for index, unit in ipairs(units) do
		local row = math.floor((index - 1) / ROW)
		local inRow = math.min(ROW, #units - row * ROW)
		local side = ((index - 1) % ROW - (inRow - 1) / 2) * SPACING
		local back = -row * SPACING
		local home = nearestFree(center.X + facing.X * back - facing.Z * side, center.Z + facing.Z * back + facing.X * side, taken)
		home = home or center
		table.insert(taken, home)
		CombatAI.SetHome(unit, home, facing)
	end
end

-- Điều một hoặc nhiều lính tới `point`, đứng nhìn về `facing` (mặc định: trại địch đối diện).
function ArmyServer.Move(player, models, point, facing)
	local units = ownUnits(player, models)
	if #units == 0 then
		return false, "Chưa chọn lính nào của bạn"
	end
	local position, reason = validPoint(point)
	if not position then
		return false, reason
	end
	formUp(units, position, validFacing(facing) or GridUtil.CampFacing(position))
	Effects.Play("Order", { position = position })
	return true
end

-- Cho lính đứng tại chỗ quay mặt về một hướng.
function ArmyServer.Face(player, models, facing)
	local units = ownUnits(player, models)
	local direction = validFacing(facing)
	if #units == 0 or not direction then
		return false, "Yêu cầu không hợp lệ"
	end
	for _, unit in ipairs(units) do
		unit.homeFacing = direction
	end
	return true
end

-- Tập hợp toàn quân quanh một điểm.
function ArmyServer.Rally(player, point, facing)
	local center, reason = validPoint(point)
	if not center then
		return false, reason
	end
	local soldiers = ownedSoldiers(player)
	if #soldiers == 0 then
		return false, "Bạn chưa có lính nào"
	end
	formUp(soldiers, center, validFacing(facing) or GridUtil.CampFacing(center))
	Effects.Play("Order", { position = center })
	return true
end

function ArmyServer.Dismiss(player, models)
	local refund, count = 0, 0
	for _, unit in ipairs(ownUnits(player, models)) do
		if unit.config.cost then
			refund = refund + math.floor(unit.config.cost * GameConfig.DISMISS_REFUND * unit.health / unit.maxHealth)
			count = count + 1
			CombatAI.Remove(unit)
		end
	end
	if count == 0 then
		return false, "Không thể cho giải ngũ"
	end
	EconomyManager.Add(player, refund)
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
