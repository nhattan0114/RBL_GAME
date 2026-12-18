-- Danh sách đợt địch theo từng màn.
-- Mỗi nhóm: g(loại địch, số lượng, giãn cách giây, cổng, trễ giây)
-- cổng: 1=Bắc 2=Đông 3=Nam 4=Tây, 0 = luân phiên mọi cổng đang mở của màn.
local function g(unit, count, interval, gate, delay)
	return { unit = unit, count = count, interval = interval, gate = gate or 0, delay = delay or 0 }
end

local WaveConfig = {}

WaveConfig.Stages = {
	{
		name = "Tiền Đồn Phía Bắc",
		startGold = 320,
		keepHealth = 1500,
		healthScale = 1,
		gates = { 1 },
		waves = {
			{ reward = 50, groups = { g("Raider", 6, 1.6) } },
			{ reward = 60, groups = { g("Raider", 8, 1.3), g("Runner", 4, 1, 0, 6) } },
			{ reward = 70, groups = { g("Raider", 10, 1.2), g("Archer", 3, 2, 0, 5) } },
			{ reward = 80, groups = { g("Runner", 12, 0.7), g("Brute", 2, 4, 0, 4) } },
			{ reward = 90, groups = { g("Raider", 12, 1), g("Archer", 5, 1.5, 0, 4), g("Ram", 1, 1, 0, 8) } },
			{ reward = 150, groups = { g("Brute", 5, 2.5), g("Raider", 14, 0.9, 0, 3), g("Ram", 2, 6, 0, 10) } },
		},
	},
	{
		name = "Hai Mặt Giáp Công",
		startGold = 450,
		keepHealth = 1800,
		healthScale = 1.25,
		gates = { 1, 3 },
		waves = {
			{ reward = 60, groups = { g("Raider", 10, 1.2) } },
			{ reward = 70, groups = { g("Runner", 12, 0.8), g("Raider", 6, 1.2, 0, 4) } },
			{ reward = 80, groups = { g("Raider", 12, 1), g("Archer", 6, 1.5, 0, 4) } },
			{ reward = 90, groups = { g("Brute", 5, 2.5), g("Runner", 10, 0.7, 0, 6) } },
			{ reward = 100, groups = { g("Ram", 2, 5), g("Raider", 16, 0.8, 0, 2) } },
			{ reward = 110, groups = { g("Archer", 12, 1), g("Brute", 5, 2, 0, 5) } },
			{ reward = 130, groups = { g("Runner", 20, 0.4), g("Ram", 4, 4, 0, 3) } },
			{ reward = 250, groups = { g("Warlord", 1, 1, 1, 6), g("Raider", 18, 0.8), g("Archer", 8, 1.5, 0, 5) } },
		},
	},
	{
		name = "Tứ Bề Vây Hãm",
		startGold = 650,
		keepHealth = 2200,
		healthScale = 1.6,
		gates = { 1, 2, 3, 4 },
		waves = {
			{ reward = 80, groups = { g("Raider", 16, 0.9) } },
			{ reward = 90, groups = { g("Runner", 20, 0.6), g("Raider", 8, 1, 0, 4) } },
			{ reward = 100, groups = { g("Archer", 12, 1), g("Raider", 12, 0.9) } },
			{ reward = 110, groups = { g("Brute", 10, 1.6), g("Runner", 12, 0.6, 0, 5) } },
			{ reward = 130, groups = { g("Ram", 4, 3), g("Raider", 24, 0.6, 0, 2) } },
			{ reward = 150, groups = { g("Warlord", 1, 1, 2, 4), g("Archer", 12, 1) } },
			{ reward = 160, groups = { g("Runner", 36, 0.3), g("Brute", 10, 1.4, 0, 4) } },
			{ reward = 180, groups = { g("Ram", 8, 2), g("Archer", 16, 0.8, 0, 3) } },
			{ reward = 200, groups = { g("Brute", 20, 1), g("Raider", 30, 0.5, 0, 3) } },
			{ reward = 400, groups = { g("Warlord", 2, 12, 0, 4), g("Ram", 4, 4), g("Brute", 12, 1.5, 0, 6), g("Runner", 20, 0.5, 0, 20) } },
		},
	},
}

return WaveConfig
