-- Toán lưới dùng chung: client dùng để vẽ bóng mờ, server dùng để kiểm tra lại.
-- Ô (cx, cz) có tâm tại (cx * GRID_SIZE, cz * GRID_SIZE).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)

local GRID = GameConfig.GRID_SIZE

local GridUtil = {}

function GridUtil.ToCell(x, z)
	return math.floor(x / GRID + 0.5), math.floor(z / GRID + 0.5)
end

function GridUtil.Key(cx, cz)
	return (cx + 512) * 1024 + (cz + 512)
end

-- Ô góc nhỏ nhất của công trình `size` ô khi con trỏ ở (x, z).
function GridUtil.OriginFromPoint(x, z, size)
	local offset = (size - 1) * GRID / 2
	return GridUtil.ToCell(x - offset, z - offset)
end

function GridUtil.CenterOf(cx, cz, size)
	local half = (size - 1) / 2
	return Vector3.new((cx + half) * GRID, 0, (cz + half) * GRID)
end

function GridUtil.CellsOf(cx, cz, size)
	local cells = {}
	for dx = 0, size - 1 do
		for dz = 0, size - 1 do
			table.insert(cells, { x = cx + dx, z = cz + dz })
		end
	end
	return cells
end

function GridUtil.IsKeepCell(cx, cz)
	local k = GameConfig.KEEP_HALF_CELLS
	return math.abs(cx) <= k and math.abs(cz) <= k
end

function GridUtil.IsBuildable(cx, cz)
	local half = GameConfig.BUILD_HALF_CELLS
	if math.abs(cx) > half or math.abs(cz) > half then
		return false, "Ngoài khu vực xây dựng"
	end
	local reserved = GameConfig.KEEP_RESERVED_CELLS
	if math.abs(cx) <= reserved and math.abs(cz) <= reserved then
		return false, "Quá sát Nhà Chính"
	end
	return true
end

-- Khoảng cách từ một điểm tới mép Nhà Chính.
function GridUtil.DistanceToKeep(pos)
	local half = (GameConfig.KEEP_HALF_CELLS + 0.5) * GRID
	local dx = math.max(math.abs(pos.X) - half, 0)
	local dz = math.max(math.abs(pos.Z) - half, 0)
	return math.sqrt(dx * dx + dz * dz)
end

-- Điểm gần nhất trên vành trống quanh Nhà Chính: đích tìm đường của địch.
function GridUtil.KeepGoalFrom(pos)
	local ring = GameConfig.KEEP_RESERVED_CELLS * GRID
	local x = math.clamp(pos.X, -ring, ring)
	local z = math.clamp(pos.Z, -ring, ring)
	if math.abs(x) < ring and math.abs(z) < ring then
		if math.abs(x) > math.abs(z) then
			x = x >= 0 and ring or -ring
		else
			z = z >= 0 and ring or -ring
		end
	end
	return Vector3.new(x, 0, z)
end

return GridUtil
