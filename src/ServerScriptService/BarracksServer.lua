-- Doanh trại định kỳ sinh lính đồng minh, giới hạn số lính sống cùng lúc.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local BuildingServer = require(script.Parent.BuildingServer)
local CombatAI = require(script.Parent.CombatAI)

local BarracksServer = {}

-- Ô trống sát doanh trại, ưu tiên phía xa Nhà Chính (hướng địch tới).
local function findExit(building)
	local origin = building.cells[1]
	local size = building.config.size
	local best, bestDistance = nil, -1
	for dx = -1, size do
		for dz = -1, size do
			local onEdge = dx == -1 or dz == -1 or dx == size or dz == size
			local cx, cz = origin.x + dx, origin.z + dz
			if onEdge and not GridUtil.IsKeepCell(cx, cz) and not BuildingServer.GetBlocker(cx, cz, "Ally") then
				local position = Vector3.new(cx * GameConfig.GRID_SIZE, 0, cz * GameConfig.GRID_SIZE)
				if position.Magnitude > bestDistance then
					best, bestDistance = position, position.Magnitude
				end
			end
		end
	end
	return best
end

local function spawnSoldier(building)
	local exit = findExit(building)
	if not exit then
		return
	end
	local spawns = building.config.spawns
	building.spawnTimer = building.stats.spawnInterval
	building.spawnCount = (building.spawnCount or 0) + 1
	building.alive = building.alive + 1
	CombatAI.Spawn("Ally", spawns[(building.spawnCount - 1) % #spawns + 1], exit, {
		power = building.stats.unitPower,
		home = exit,
		source = building,
	})
end

function BarracksServer.Step(dt)
	for _, building in pairs(BuildingServer.Buildings) do
		if building.config.spawns then
			building.alive = building.alive or 0
			building.spawnTimer = building.spawnTimer or building.stats.spawnInterval / 2
			if building.alive < building.stats.maxUnits then
				building.spawnTimer = building.spawnTimer - dt
				if building.spawnTimer <= 0 then
					spawnSoldier(building)
				end
			end
		end
	end
end

CombatAI.AllyDied:Connect(function(unit)
	if unit.source then
		unit.source.alive = unit.source.alive - 1
	end
end)

return BarracksServer
