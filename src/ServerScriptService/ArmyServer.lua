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
local Navigation = require(script.Parent.Navigation)

local ArmyServer = {}

local SPACING = 3 -- khoảng cách giữa hai lính trong đội hình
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

-- Trả về điểm đứng hợp lệ, hoặc nil kèm lý do. canClimb: được chọn cả mặt tường (khi đó trả về tâm đoạn tường).
local function validPoint(point, canClimb)
	if typeof(point) ~= "Vector3" or not isFinite(point.X) or not isFinite(point.Z) then
		return nil, "Vị trí không hợp lệ"
	end
	local cx, cz = GridUtil.ToCell(point.X, point.Z)
	if canClimb and BuildingServer.GetWallTop(cx, cz) then
		return GridUtil.CenterOf(cx, cz, 1)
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

-- Tối đa `count` đoạn tường còn trống gần `start` nhất, dò dọc theo tường (băng qua tháp và cổng).
-- Mỗi đoạn một cung thủ; `moving` là các lính sắp rời chỗ cũ nên không tính là đang giữ chỗ.
local function wallSpots(start, count, moving)
	local held = {}
	for _, unit in ipairs(CombatAI.Units.Ally) do
		if unit.home and unit.config.climbsWalls and not table.find(moving, unit) then
			held[GridUtil.Key(GridUtil.ToCell(unit.home.X, unit.home.Z))] = true
		end
	end
	local cx, cz = GridUtil.ToCell(start.X, start.Z)
	local queue, head, spots = { { x = cx, z = cz } }, 1, {}
	local seen = { [GridUtil.Key(cx, cz)] = true }
	while queue[head] and #spots < count do
		local cell = queue[head]
		head = head + 1
		if BuildingServer.GetWallTop(cell.x, cell.z) and not held[GridUtil.Key(cell.x, cell.z)] then
			table.insert(spots, GridUtil.CenterOf(cell.x, cell.z, 1))
		end
		for _, step in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			local x, z = cell.x + step[1], cell.z + step[2]
			local building = BuildingServer.GetAt(x, z)
			if building and building.config.size == 1 and not seen[GridUtil.Key(x, z)] then
				seen[GridUtil.Key(x, z)] = true
				table.insert(queue, { x = x, z = z })
			end
		end
	end
	return spots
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

-- Quân số tính vào giới hạn: không kể anh hùng.
local function countSoldiers(player)
	local count = 0
	for _, unit in ipairs(ownedSoldiers(player)) do
		if not unit.config.hero then
			count = count + 1
		end
	end
	return count
end

function ArmyServer.PublishCounts()
	for _, player in ipairs(Players:GetPlayers()) do
		player:SetAttribute("ArmyCount", countSoldiers(player))
		for _, name in ipairs(UnitConfig.HeroOrder) do
			player:SetAttribute("Has" .. name, CombatAI.FindOwned(player, name) ~= nil)
		end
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
	local position, reason = validPoint(point, config.climbsWalls)
	if not position then
		return false, reason
	end
	if BuildingServer.GetWallTop(GridUtil.ToCell(position.X, position.Z)) then
		position = wallSpots(position, 1, {})[1]
		if not position then
			return false, "Tường đã kín chỗ"
		end
	end
	local cap = ArmyServer.Cap()
	if config.hero then
		if CombatAI.FindOwned(player, typeName) then
			return false, config.displayName .. " đã có mặt trên chiến trường"
		end
	elseif countSoldiers(player) >= cap then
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

-- Số lính từng hàng, từ hàng đầu về sau. Vuông: các hàng bằng nhau; tam giác: 1, 2, 3...
local function formationRows(count, formation)
	local rows = {}
	local side = math.ceil(math.sqrt(count))
	while count > 0 do
		local size = math.min(count, formation == "Triangle" and #rows + 1 or side)
		table.insert(rows, size)
		count = count - size
	end
	return rows
end

-- Giao các vị trí trong `spots` cho `units`: mỗi vị trí lấy lính còn rảnh gần nhất để ít cắt đường nhau.
local function assign(units, spots, facing)
	local free = table.clone(units)
	for _, spot in ipairs(spots) do
		local best, bestDistance = nil, math.huge
		for index, unit in ipairs(free) do
			local distance = (unit.position - spot).Magnitude
			if distance < bestDistance then
				best, bestDistance = index, distance
			end
		end
		CombatAI.SetHome(table.remove(free, best), spot, facing)
	end
end

-- Xếp đội hình nhìn về `facing`: bộ binh hàng trước, cung thủ hàng sau. `center` là giữa hàng đầu.
local function formUp(units, center, facing, formation)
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
	local taken, first = {}, 1
	for row, size in ipairs(formationRows(#units, formation)) do
		local back = -(row - 1) * SPACING
		local spots, members = {}, {}
		for slot = 1, size do
			local side = (slot - 1 - (size - 1) / 2) * SPACING
			local spot = nearestFree(center.X + facing.X * back - facing.Z * side, center.Z + facing.Z * back + facing.X * side, taken)
			spot = spot or center
			table.insert(taken, spot)
			table.insert(spots, spot)
			table.insert(members, units[first + slot - 1])
		end
		assign(members, spots, facing)
		first = first + size
	end
end

-- Đưa quân tới `point`. Nếu đó là mặt tường: cung thủ dàn dọc tường, lính còn lại xếp đội hình dưới chân tường.
local function sendTo(units, point, facing, formation)
	local canClimb = false
	for _, unit in ipairs(units) do
		canClimb = canClimb or unit.config.climbsWalls == true
	end
	local position, reason = validPoint(point, canClimb)
	if not position then
		return false, reason
	end
	facing = validFacing(facing) or GridUtil.CampFacing(position)
	local center = position
	if BuildingServer.GetWallTop(GridUtil.ToCell(position.X, position.Z)) then
		local climbers, others = {}, {}
		for _, unit in ipairs(units) do
			table.insert(unit.config.climbsWalls and climbers or others, unit)
		end
		local spots = wallSpots(position, #climbers, units)
		while #climbers > #spots do -- tường không đủ chỗ
			table.insert(others, table.remove(climbers))
		end
		assign(climbers, spots, facing)
		local down = Navigation.WallRoute(position)
		center = down and down[#down] or position
		units = others
	end
	formUp(units, center, facing, formation)
	Effects.Play("Order", { position = position })
	return true
end

-- Điều một hoặc nhiều lính tới `point`, đứng nhìn về `facing` (mặc định: trại địch đối diện).
function ArmyServer.Move(player, models, point, facing, formation)
	local units = ownUnits(player, models)
	if #units == 0 then
		return false, "Chưa chọn lính nào của bạn"
	end
	return sendTo(units, point, facing, formation)
end

-- Xếp lại nhóm lính ngay quanh chỗ đang đóng quân. Cung thủ trên tường giữ nguyên vị trí.
function ArmyServer.Form(player, models, formation)
	local units, sum = {}, Vector3.new(0, 0, 0)
	for _, unit in ipairs(ownUnits(player, models)) do
		local cx, cz = GridUtil.ToCell(unit.home.X, unit.home.Z)
		if not (unit.config.climbsWalls and BuildingServer.GetWallTop(cx, cz)) then
			table.insert(units, unit)
			sum = sum + unit.home
		end
	end
	if #units == 0 then
		return false, "Không có lính nào dưới đất để xếp đội hình"
	end
	local center, facing = sum * (1 / #units), units[1].homeFacing
	local depth = (#formationRows(#units, formation) - 1) * SPACING
	center = center + facing * (depth / 2) -- giữ tâm đội hình tại chỗ, formUp cần giữa hàng đầu
	formUp(units, center, facing, formation)
	Effects.Play("Order", { position = center })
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
function ArmyServer.Rally(player, point, facing, formation)
	local soldiers = ownedSoldiers(player)
	if #soldiers == 0 then
		return false, "Bạn chưa có lính nào"
	end
	return sendTo(soldiers, point, facing, formation)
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
