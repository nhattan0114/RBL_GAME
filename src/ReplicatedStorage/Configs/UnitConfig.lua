-- Thông số lính đồng minh và quân địch.
-- armor: tỉ lệ giảm sát thương vật lý (đạn phép và lửa bỏ qua giáp).
-- buildingMultiplier: hệ số sát thương lên công trình và Nhà Chính.
-- straight: không tìm đường vòng mà đi thẳng, gặp gì phá nấy.
local UnitConfig = {}

UnitConfig.Enemies = {
	Raider = {
		displayName = "Lính Cướp",
		health = 70, speed = 8, damage = 9, interval = 1, range = 4, aggro = 10,
		armor = 0, buildingMultiplier = 1, bounty = 6,
		look = { scale = 1, body = { 150, 60, 50 }, accent = { 70, 50, 40 }, weapon = "Sword" },
	},
	Runner = {
		displayName = "Trinh Sát",
		health = 42, speed = 15, damage = 6, interval = 0.7, range = 4, aggro = 6,
		armor = 0, buildingMultiplier = 0.6, bounty = 5,
		look = { scale = 0.85, body = { 190, 140, 50 }, accent = { 90, 70, 40 }, weapon = "Dagger" },
	},
	Archer = {
		displayName = "Cung Thủ Địch",
		health = 55, speed = 7.5, damage = 11, interval = 1.5, range = 22, aggro = 22,
		armor = 0, buildingMultiplier = 0.7, bounty = 9, ranged = true, shootsBuildings = true,
		look = { scale = 0.95, body = { 110, 45, 90 }, accent = { 60, 40, 60 }, weapon = "Bow" },
	},
	Brute = {
		displayName = "Giáp Binh",
		health = 260, speed = 5.5, damage = 26, interval = 1.5, range = 4.5, aggro = 10,
		armor = 0.4, buildingMultiplier = 1.5, bounty = 18,
		look = { scale = 1.35, body = { 95, 95, 105 }, accent = { 130, 40, 40 }, weapon = "Axe" },
	},
	Ram = {
		displayName = "Xe Công Thành",
		health = 420, speed = 4.5, damage = 40, interval = 1.8, range = 5, aggro = 0,
		armor = 0.55, buildingMultiplier = 4, bounty = 35,
		ignoreUnits = true, straight = true,
		look = { kind = "Ram", scale = 1, body = { 110, 75, 45 }, accent = { 80, 80, 85 } },
	},
	Warlord = {
		displayName = "Chúa Tể Công Thành",
		health = 3000, speed = 4, damage = 80, interval = 2, range = 7, aggro = 12,
		armor = 0.35, buildingMultiplier = 2.5, bounty = 250, splash = 8, boss = true,
		look = { scale = 2.4, body = { 60, 25, 30 }, accent = { 220, 160, 40 }, weapon = "Axe" },
	},
}

UnitConfig.Allies = {
	Swordsman = {
		displayName = "Kiếm Sĩ",
		health = 130, speed = 10, damage = 15, interval = 0.9, range = 4, aggro = 45,
		armor = 0.2, buildingMultiplier = 1,
		look = { scale = 1, body = { 50, 90, 170 }, accent = { 190, 190, 200 }, weapon = "Sword" },
	},
	Bowman = {
		displayName = "Cung Thủ",
		health = 75, speed = 10, damage = 14, interval = 1.2, range = 26, aggro = 50,
		armor = 0, buildingMultiplier = 1, ranged = true,
		look = { scale = 0.95, body = { 50, 130, 80 }, accent = { 120, 90, 50 }, weapon = "Bow" },
	},
}

return UnitConfig
