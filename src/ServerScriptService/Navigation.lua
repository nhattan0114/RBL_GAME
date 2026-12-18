-- Tìm đường: đi thẳng nếu không vướng, ngược lại dùng PathfindingService.
-- Kết quả được cache theo (đội, ô xuất phát, ô đích, phiên bản lưới) để cả đoàn địch dùng chung.
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local BuildingServer = require(script.Parent.BuildingServer)

local Navigation = {}

local CACHE_SECONDS = 2 -- lưới điều hướng của Roblox cập nhật trễ, không nên giữ kết quả quá lâu
local CLEARANCE = 1.2

local AGENTS = {
	Enemy = {
		AgentRadius = 1, AgentHeight = 5, AgentCanJump = false, AgentCanClimb = false,
		WaypointSpacing = 6, Costs = { Gate = math.huge },
	},
	Ally = {
		AgentRadius = 1, AgentHeight = 5, AgentCanJump = false, AgentCanClimb = false,
		WaypointSpacing = 6, Costs = { Gate = 1 },
	},
}

local cache = {}
local cacheVersion = -1

local function blockedAt(x, z, team)
	local cx, cz = GridUtil.ToCell(x, z)
	return GridUtil.IsKeepCell(cx, cz) or BuildingServer.GetBlocker(cx, cz, team) ~= nil
end

-- Đường thẳng (có bề rộng) giữa hai điểm có bị chặn không.
function Navigation.IsLineClear(from, to, team)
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
		if blockedAt(x, z, team)
			or blockedAt(x - uz * CLEARANCE, z + ux * CLEARANCE, team)
			or blockedAt(x + uz * CLEARANCE, z - ux * CLEARANCE, team) then
			return false
		end
	end
	return true
end

local function compute(from, to, team)
	local path = PathfindingService:CreatePath(AGENTS[team])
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
function Navigation.Request(from, to, team, callback)
	if Navigation.IsLineClear(from, to, team) then
		callback({ to })
		return
	end

	if cacheVersion ~= BuildingServer.GridVersion then
		cacheVersion = BuildingServer.GridVersion
		cache = {}
	end
	local fx, fz = GridUtil.ToCell(from.X, from.Z)
	local tx, tz = GridUtil.ToCell(to.X, to.Z)
	local key = team .. GridUtil.Key(fx, fz) .. ":" .. GridUtil.Key(tx, tz)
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
		local points = compute(from, to, team)
		local waiting = entry.waiting
		entry.points = points
		entry.waiting = nil
		for _, waiter in ipairs(waiting) do
			waiter(points)
		end
	end)
end

return Navigation
