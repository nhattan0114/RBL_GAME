-- Spawn địch theo WaveConfig. Chạy bằng hàng đợi theo thời gian nên hủy được bất cứ lúc nào.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local WaveConfig = require(ReplicatedStorage.Configs.WaveConfig)
local CombatAI = require(script.Parent.CombatAI)

local WaveManager = {}

local queue = {} -- { time, unit, gate } sắp theo thời gian
local clock = 0
local healthScale = 1
local random = Random.new()

function WaveManager.StartWave(stageIndex, waveIndex)
	local stage = WaveConfig.Stages[stageIndex]
	local wave = stage.waves[waveIndex]
	table.clear(queue)
	clock = 0
	local extraPlayers = math.max(0, #Players:GetPlayers() - 1)
	healthScale = stage.healthScale * (1 + GameConfig.EXTRA_PLAYER_HEALTH * extraPlayers)

	local rotation = 0
	for _, group in ipairs(wave.groups) do
		for index = 1, group.count do
			local gate = group.gate
			if gate == 0 then
				gate = stage.gates[rotation % #stage.gates + 1]
				rotation = rotation + 1
			end
			table.insert(queue, {
				time = group.delay + (index - 1) * group.interval,
				unit = group.unit,
				gate = gate,
			})
		end
	end
	table.sort(queue, function(a, b)
		return a.time < b.time
	end)
end

function WaveManager.Step(dt)
	clock = clock + dt
	while queue[1] and queue[1].time <= clock do
		local entry = table.remove(queue, 1)
		local cell = GameConfig.SPAWN_CELLS[entry.gate]
		local position = Vector3.new(
			cell.x * GameConfig.GRID_SIZE + random:NextNumber(-4, 4),
			0,
			cell.z * GameConfig.GRID_SIZE + random:NextNumber(-4, 4)
		)
		CombatAI.Spawn("Enemy", entry.unit, position, { healthScale = healthScale })
	end
end

function WaveManager.Remaining()
	return #queue + #CombatAI.Units.Enemy
end

function WaveManager.Cancel()
	table.clear(queue)
end

return WaveManager
