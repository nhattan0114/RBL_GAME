-- Đưa quân địch ra khỏi trại theo WaveConfig. Dùng hàng đợi theo thời gian nên hủy được bất cứ lúc nào.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local WaveConfig = require(ReplicatedStorage.Configs.WaveConfig)
local UnitConfig = require(ReplicatedStorage.Configs.UnitConfig)
local CombatAI = require(script.Parent.CombatAI)
local Effects = require(script.Parent.Effects)

local WaveManager = {}

local MAX_SPAWN_TIME = 40 -- cả đêm ra quân trong tối đa 40 giây
local MOP_UP_COUNT = 6 -- còn chừng này địch thì quân ta tự truy kích
local queue = {} -- { time, unit, gate } sắp theo thời gian, lấy từ `head`
local head = 1
local clock = 0
local healthScale, damageScale = 1, 1
local random = Random.new()

function WaveManager.StartNight(night, gates)
	local soldiers, siege = WaveConfig.Compose(night)
	local scale = WaveConfig.Multiplier(night)
	local extraPlayers = math.max(0, #Players:GetPlayers() - 1)
	healthScale = scale * (1 + GameConfig.EXTRA_PLAYER_HEALTH * extraPlayers)
	damageScale = scale

	WaveManager.Cancel()
	clock = 0
	local interval = math.min(1.2, MAX_SPAWN_TIME / #soldiers)
	for index, unit in ipairs(soldiers) do
		table.insert(queue, { time = (index - 1) * interval, unit = unit, gate = gates[(index - 1) % #gates + 1] })
	end
	for index, unit in ipairs(siege) do
		table.insert(queue, { time = 3 + index * 3, unit = unit, gate = gates[(index - 1) % #gates + 1] })
	end
	table.sort(queue, function(a, b)
		return a.time < b.time
	end)
end

-- Cập nhật mỗi bước: địch đã ra hết và gần tàn chưa.
local function updateMopUp()
	CombatAI.MopUp = head > #queue and #CombatAI.Units.Enemy <= MOP_UP_COUNT
end

function WaveManager.Step(dt)
	clock = clock + dt
	while queue[head] and queue[head].time <= clock do
		local entry = queue[head]
		head = head + 1
		local cell = GameConfig.SPAWN_CELLS[entry.gate]
		local position = Vector3.new(
			cell.x * GameConfig.GRID_SIZE + random:NextNumber(-5, 5),
			0,
			cell.z * GameConfig.GRID_SIZE + random:NextNumber(-5, 5)
		)
		CombatAI.Spawn("Enemy", entry.unit, position, { healthScale = healthScale, damageScale = damageScale })
		if UnitConfig.Types[entry.unit].boss then
			Effects.NotifyAll("👹 Khổng Lồ xuất hiện từ trại " .. GameConfig.GATE_NAMES[entry.gate] .. "!")
			Effects.Play("BossRoar", { position = position })
		end
	end
	updateMopUp()
end

function WaveManager.Remaining()
	return #queue - head + 1 + #CombatAI.Units.Enemy
end

function WaveManager.Cancel()
	table.clear(queue)
	head = 1
	CombatAI.MopUp = false
end

return WaveManager
