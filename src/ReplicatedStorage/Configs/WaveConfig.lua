-- Chiến dịch 50 đêm: số lính, sức mạnh, thành phần và hướng tấn công của từng đêm.
local WaveConfig = {}

WaveConfig.TOTAL_NIGHTS = 50
WaveConfig.FIRST_NIGHT_SOLDIERS = 10

-- Mức tăng mỗi đêm: đêm 1-10 là 1,25; đêm 10-30 là 1,5; đêm 30-50 là 1,75.
WaveConfig.Phases = {
	{ untilNight = 10, rate = 1.25 },
	{ untilNight = 30, rate = 1.5 },
	{ untilNight = 50, rate = 1.75 },
}

-- Cách áp dụng mức tăng (áp dụng như nhau cho số lính, máu và sát thương):
--   "Add":      mỗi đêm cộng thêm 1,25 / 1,5 / 1,75 lính trên mốc 10 lính của đêm 1.
--               Đêm 10: 21 lính, đêm 30: 51, đêm 50: 86 (chưa tính CROWD). Máu và sát thương nhân theo cùng tỉ lệ.
--   "Multiply": mỗi đêm nhân 1,25 / 1,5 / 1,75 so với đêm trước.
--               Đêm 10: 75 lính, đêm 30: khoảng 250 nghìn, đêm 50: khoảng 18 tỉ.
--               Số lính bị chặn ở MAX_SOLDIERS để server chạy được, và không thể thắng hết 50 đêm.
WaveConfig.GROWTH = "Add"
WaveConfig.MAX_SOLDIERS = 250

-- Độ khó tăng thêm theo đêm, từ 0 ở đêm 1 tới mức ghi ở đây vào đêm cuối, nhân lên trên mức tăng ở trên:
-- CROWD cho số lính, STRENGTH cho máu và sát thương.
WaveConfig.CROWD = 0.2
WaveConfig.STRENGTH = 0.2

local function rateFor(night)
	for _, phase in ipairs(WaveConfig.Phases) do
		if night <= phase.untilNight then
			return phase.rate
		end
	end
	return WaveConfig.Phases[#WaveConfig.Phases].rate
end

-- Hệ số so với đêm 1.
function WaveConfig.Multiplier(night)
	local value = 1
	for n = 2, night do
		if WaveConfig.GROWTH == "Multiply" then
			value = value * rateFor(n)
		else
			value = value + rateFor(n) / WaveConfig.FIRST_NIGHT_SOLDIERS
		end
	end
	return value
end

local function ramp(night, final)
	return 1 + final * (night - 1) / (WaveConfig.TOTAL_NIGHTS - 1)
end

-- Hệ số máu và sát thương của địch so với đêm 1.
function WaveConfig.Strength(night)
	return WaveConfig.Multiplier(night) * ramp(night, WaveConfig.STRENGTH)
end

function WaveConfig.SoldierCount(night)
	local count = math.floor(WaveConfig.FIRST_NIGHT_SOLDIERS * WaveConfig.Multiplier(night) * ramp(night, WaveConfig.CROWD) + 0.5)
	return math.min(count, WaveConfig.MAX_SOLDIERS)
end

-- Số trại cùng xuất quân: đêm 1-10 một trại, đêm 11-20 hai trại, từ đêm 21 ba trại.
function WaveConfig.GateCount(night)
	return math.clamp(math.ceil(night / 10), 1, 3)
end

-- Bốc thăm trại tham chiến: 1=Bắc 2=Đông 3=Nam 4=Tây.
function WaveConfig.PickGates(night, random)
	local pool, gates = { 1, 2, 3, 4 }, {}
	for _ = 1, WaveConfig.GateCount(night) do
		table.insert(gates, table.remove(pool, random:NextInteger(1, #pool)))
	end
	table.sort(gates)
	return gates
end

WaveConfig.BOSS_EVERY = 10

function WaveConfig.HasBoss(night)
	return night % WaveConfig.BOSS_EVERY == 0
end

WaveConfig.MAGE_NIGHT = 12 -- pháp sư địch xuất hiện từ đêm này

-- Tỉ lệ từng loại lính theo đêm.
local function weightsFor(night)
	local weights = {
		{ unit = "Farmer", elite = "Militia", weight = math.max(6 - night * 0.2, 1) },
		{ unit = "Spearman", elite = "Halberdier", weight = 2 },
	}
	if night >= 2 then
		table.insert(weights, { unit = "Archer", elite = "RoyalArcher", weight = 1.5 })
	end
	if night >= 3 then
		table.insert(weights, { unit = "Swordsman", elite = "Knight", weight = 2 })
	end
	if night >= 6 then
		table.insert(weights, { unit = "Cavalry", elite = "Crusader", weight = 1.3 })
	end
	if night >= WaveConfig.MAGE_NIGHT then
		table.insert(weights, { unit = "Mage", elite = "Mage", weight = 0.8 }) -- pháp sư không có bản cao cấp
	end
	return weights
end

-- Danh sách lính của một đêm, đã trộn đều. Xe công thành và trùm đi kèm, không tính vào số lính.
function WaveConfig.Compose(night)
	local weights = weightsFor(night)
	local total = 0
	for _, entry in ipairs(weights) do
		total = total + entry.weight
	end
	local eliteShare = math.clamp((night - 14) / 50, 0, 0.7) -- lính cao cấp từ đêm 15
	local list = {}
	local credit, eliteCredit = {}, 0
	for _ = 1, WaveConfig.SoldierCount(night) do
		local best = 1
		for index, entry in ipairs(weights) do
			credit[index] = (credit[index] or 0) + entry.weight / total
			if credit[index] > credit[best] then
				best = index
			end
		end
		credit[best] = credit[best] - 1
		eliteCredit = eliteCredit + eliteShare
		if eliteCredit >= 1 then
			eliteCredit = eliteCredit - 1
			table.insert(list, weights[best].elite)
		else
			table.insert(list, weights[best].unit)
		end
	end

	local siege = {}
	if night >= 5 then
		for _ = 1, math.min(1 + math.floor((night - 5) / 8), 4) do
			table.insert(siege, "Ram")
		end
	end
	if night >= 20 then
		for _ = 1, 1 + math.floor((night - 20) / 8) do
			table.insert(siege, "ArmoredRam")
		end
	end
	if WaveConfig.HasBoss(night) then
		table.insert(siege, "Giant")
	end
	return list, siege
end

-- Mỗi đêm địch tấn công thành nhiều đợt, đợt sau bắt đầu sau đợt trước WAVE_INTERVAL giây.
WaveConfig.WAVES_PER_NIGHT = 3
WaveConfig.WAVE_INTERVAL = 30

-- Chia quân của một đêm thành các đợt đều nhau: { { soldiers, siege }, ... }.
-- Xe công thành dồn về các đợt cuối trước, trùm luôn ở đợt cuối.
function WaveConfig.Waves(night)
	local soldiers, siege = WaveConfig.Compose(night)
	local total = WaveConfig.WAVES_PER_NIGHT
	local waves = {}
	for index = 1, total do
		waves[index] = { soldiers = {}, siege = {} }
	end
	for index, unit in ipairs(soldiers) do
		table.insert(waves[math.ceil(index * total / #soldiers)].soldiers, unit)
	end
	for index, unit in ipairs(siege) do
		local wave = unit == "Giant" and total or total - (index - 1) % total
		table.insert(waves[wave].siege, unit)
	end
	return waves
end

-- Vàng thưởng khi sống sót qua đêm; ngừng tăng từ đêm REWARD_CAP_NIGHT.
WaveConfig.REWARD_CAP_NIGHT = 10

function WaveConfig.Reward(night)
	return 70 + 10 * math.min(night, WaveConfig.REWARD_CAP_NIGHT)
end

-- Vàng hạ địch: đủ 100% tới đêm BOUNTY_FADE_NIGHT, rồi giảm đều còn BOUNTY_FINAL_SCALE ở đêm cuối.
-- Số địch tăng mỗi đêm nên không giảm thì cuối trận sẽ thừa vàng.
WaveConfig.BOUNTY_FADE_NIGHT = 20
WaveConfig.BOUNTY_FINAL_SCALE = 0.05

function WaveConfig.Bounty(base, night)
	local fade = WaveConfig.BOUNTY_FADE_NIGHT
	local progress = math.clamp((night - fade) / (WaveConfig.TOTAL_NIGHTS - fade), 0, 1)
	local scale = 1 - (1 - WaveConfig.BOUNTY_FINAL_SCALE) * progress
	return math.max(1, math.floor(base * scale + 0.5))
end

return WaveConfig
