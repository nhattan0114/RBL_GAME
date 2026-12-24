-- Tìm đường cho quân ta: đi thẳng nếu không vướng, ngược lại dùng PathfindingService. Địch luôn đi thẳng nên không cần.
-- Kết quả được cache theo (ô xuất phát, ô đích, phiên bản lưới) để cả nhóm dùng chung.
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local BuildingServer = require(script.Parent.BuildingServer)

local Navigation = {}

local CACHE_SECONDS = 2 -- lưới điều hướng của Roblox cập nhật trễ, không nên giữ kết quả quá lâu
local CLEARANCE = 1.2

local AGENT = {
	AgentRadius = 1, AgentHeight = 5, AgentCanJump = false, AgentCanClimb = false,
	WaypointSpacing = 6, Costs = { Gate = 1 },
}

local cache = {}
local cacheVersion = -1

local function blockedAt(x, z)
	local cx, cz = GridUtil.ToCell(x, z)
	return GridUtil.IsKeepCell(cx, cz) or BuildingServer.GetBlocker(cx, cz, "Ally") ~= nil
end

-- Đường thẳng (có bề rộng) giữa hai điểm có bị chặn không.
local function isLineClear(from, to)
	local dx, dz = to.X - from.X, to.Z - from.Z
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance < 0.01 then
		return true
	end
	local ux, uz = dx / distance, dz / distance
	local steps = math.ceil(distance)
	for i = 0, steps do
		local t = distance * i / steps
		local x, z = from.X + ux * t, from.Z + uz * t
		if blockedAt(x, z)
			or blockedAt(x - uz * CLEARANCE, z + ux * CLEARANCE)
			or blockedAt(x + uz * CLEARANCE, z - ux * CLEARANCE) then
			return false
		end
	end
	return true
end

local function compute(from, to)
	local path = PathfindingService:CreatePath(AGENT)
	local ok, err = pcall(function()
		path:ComputeAsync(from + Vector3.new(0, 1, 0), to + Vector3.new(0, 1, 0))
	end)
	if not ok then
		warn("[Navigation] ComputeAsync lỗi:", err)
		return nil
	end
	if path.Status ~= Enum.PathStatus.Success then
		return nil
	end
	local points = {}
	for index, waypoint in ipairs(path:GetWaypoints()) do
		if index > 1 then
			table.insert(points, Vector3.new(waypoint.Position.X, 0, waypoint.Position.Z))
		end
	end
	if #points == 0 then
		table.insert(points, to)
	end
	return points
end

-- callback(points | nil): nil nghĩa là NoPath (bị bịt kín). Có thể gọi lại ngay lập tức.
function Navigation.Request(from, to, callback)
	if isLineClear(from, to) then
		callback({ to })
		return
	end

	if cacheVersion ~= BuildingServer.GridVersion then
		cacheVersion = BuildingServer.GridVersion
		cache = {}
	end
	local fx, fz = GridUtil.ToCell(from.X, from.Z)
	local tx, tz = GridUtil.ToCell(to.X, to.Z)
	local key = GridUtil.Key(fx, fz) .. ":" .. GridUtil.Key(tx, tz)
	local entry = cache[key]
	if entry and os.clock() - entry.time < CACHE_SECONDS then
		if entry.waiting then
			table.insert(entry.waiting, callback)
		else
			callback(entry.points)
		end
		return
	end

	entry = { time = os.clock(), waiting = { callback } }
	cache[key] = entry
	task.spawn(function()
		local points = compute(from, to)
		local waiting = entry.waiting
		entry.points = points
		entry.waiting = nil
		for _, waiter in ipairs(waiting) do
			waiter(points)
		end
	end)
end

local STEPS = { { x = 1, z = 0 }, { x = -1, z = 0 }, { x = 0, z = 1 }, { x = 0, z = -1 } }

-- Đường đi trên mặt tường, bắt đầu từ ô tường chứa `from`: tới ô tường chứa `to`, hoặc xuống ô đất trống
-- gần nhất nếu không có `to`. Trả về tâm các ô sẽ đi qua (không gồm ô đầu), nil nếu tường không nối tới đó.
function Navigation.WallRoute(from, to)
	local sx, sz = GridUtil.ToCell(from.X, from.Z)
	local gx, gz
	if to then
		gx, gz = GridUtil.ToCell(to.X, to.Z)
		if gx == sx and gz == sz then
			return {}
		end
	end
	local function trace(node)
		local points = {}
		while node.parent do
			table.insert(points, 1, GridUtil.CenterOf(node.x, node.z, 1))
			node = node.parent
		end
		return points
	end
	local queue, head = { { x = sx, z = sz } }, 1
	local seen = { [GridUtil.Key(sx, sz)] = true }
	while queue[head] do
		local node = queue[head]
		head = head + 1
		local ground = nil -- xuống phía gần Lâu Đài nhất, tức là phía trong thành
		for _, step in ipairs(STEPS) do
			local x, z = node.x + step.x, node.z + step.z
			local key = GridUtil.Key(x, z)
			if not seen[key] then
				seen[key] = true
				local nextNode = { x = x, z = z, parent = node }
				if BuildingServer.GetWallTop(x, z) then
					if x == gx and z == gz then
						return trace(nextNode)
					end
					table.insert(queue, nextNode)
				elseif not to and not GridUtil.IsKeepCell(x, z) and not BuildingServer.GetBlocker(x, z, "Enemy")
					and (not ground or x * x + z * z < ground.x * ground.x + ground.z * ground.z) then
					ground = nextNode
				end
			end
		end
		if ground then
			return trace(ground)
		end
	end
	return nil
end

return Navigation
