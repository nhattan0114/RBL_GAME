-- Đưa quân địch ra khỏi trại theo từng đợt trong WaveConfig. Dùng hàng đợi theo thời gian nên hủy được bất cứ lúc nào.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local WaveConfig = require(ReplicatedStorage.Configs.WaveConfig)
local UnitConfig = require(ReplicatedStorage.Configs.UnitConfig)
local CombatAI = require(script.Parent.CombatAI)
local Effects = require(script.Parent.Effects)

local WaveManager = {}

local MAX_SPAWN_TIME = 15 -- một đợt ra quân trong tối đa 15 giây
local MOP_UP_COUNT = 6 -- còn chừng này địch thì quân ta tự truy kích
local queue = {} -- { time, unit, gate } sắp theo thời gian, lấy từ `head`
local head = 1
local clock = 0
local wave = 0 -- đợt đang diễn ra
local healthScale, damageScale = 1, 1
local random = Random.new()

function WaveManager.StartNight(night, gates)
	local scale = WaveConfig.Strength(night)
	local extraPlayers = math.max(0, #Players:GetPlayers() - 1)
	healthScale = scale * (1 + GameConfig.EXTRA_PLAYER_HEALTH * extraPlayers)
	damageScale = scale

	WaveManager.Cancel()
	clock = 0
	wave = 1
	for number, group in ipairs(WaveConfig.Waves(night)) do
		local start = (number - 1) * WaveConfig.WAVE_INTERVAL
		local interval = math.min(1.2, MAX_SPAWN_TIME / #group.soldiers)
		for index, unit in ipairs(group.soldiers) do
			table.insert(queue, { time = start + (index - 1) * interval, unit = unit, gate = gates[(index - 1) % #gates + 1] })
		end
		for index, unit in ipairs(group.siege) do
			table.insert(queue, { time = start + 3 + index * 3, unit = unit, gate = gates[(index - 1) % #gates + 1] })
		end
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
	if wave > 0 and wave < WaveConfig.WAVES_PER_NIGHT and head <= #queue and clock >= wave * WaveConfig.WAVE_INTERVAL then
		wave = wave + 1
		Effects.NotifyAll("⚔️ Đợt " .. wave .. "/" .. WaveConfig.WAVES_PER_NIGHT .. " đang kéo tới!")
		Effects.Play("WaveStart", {})
	end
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

-- Đợt hiện tại (0 nếu chưa vào đêm) và số giây tới đợt sau (0 nếu đã là đợt cuối).
function WaveManager.Progress()
	if wave == 0 or wave >= WaveConfig.WAVES_PER_NIGHT then
		return wave, 0
	end
	return wave, math.max(0, wave * WaveConfig.WAVE_INTERVAL - clock)
end

function WaveManager.Remaining()
	return #queue - head + 1 + #CombatAI.Units.Enemy
end

function WaveManager.Cancel()
	table.clear(queue)
	head = 1
	wave = 0
	CombatAI.MopUp = false
end

return WaveManager
