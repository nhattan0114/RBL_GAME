-- Thông số công trình. `levels[1].cost` là giá xây, `levels[n].cost` là giá nâng lên cấp n.
-- size: số ô mỗi cạnh; blocks: có chặn đường địch hay không.
local BuildingConfig = {}

BuildingConfig.Order = { "Wall", "Gate", "ArrowTower", "MageTower", "TarPit", "House", "Barracks" }

BuildingConfig.Types = {
	Wall = {
		displayName = "Tường Thành",
		icon = "🧱",
		description = "Chặn đường, tạo mê cung. Địch phải đập vỡ mới qua được.",
		size = 1,
		blocks = true,
		levels = {
			{ cost = 10, health = 320 },
			{ cost = 15, health = 700 },
			{ cost = 30, health = 1400 },
		},
	},
	Gate = {
		displayName = "Cổng Thành",
		icon = "🚪",
		description = "Tự mở cho quân ta, đóng với địch.",
		size = 1,
		blocks = true,
		alliesPass = true,
		levels = {
			{ cost = 30, health = 400 },
			{ cost = 35, health = 850 },
			{ cost = 60, health = 1700 },
		},
	},
	ArrowTower = {
		displayName = "Tháp Tên",
		icon = "🏹",
		description = "Bắn nhanh một mục tiêu gần nhất.",
		size = 1,
		blocks = true,
		attack = "Arrow",
		projectileSpeed = 110,
		levels = {
			{ cost = 60, health = 260, damage = 14, range = 34, interval = 0.8 },
			{ cost = 70, health = 420, damage = 24, range = 38, interval = 0.7 },
			{ cost = 120, health = 700, damage = 40, range = 42, interval = 0.6 },
		},
	},
	MageTower = {
		displayName = "Tháp Phép",
		icon = "🔮",
		description = "Đạn phép nổ lan, bỏ qua giáp.",
		size = 1,
		blocks = true,
		attack = "Magic",
		projectileSpeed = 60,
		levels = {
			{ cost = 120, health = 220, damage = 30, range = 30, interval = 1.9, splash = 7 },
			{ cost = 130, health = 360, damage = 52, range = 33, interval = 1.75, splash = 8 },
			{ cost = 200, health = 600, damage = 88, range = 36, interval = 1.6, splash = 9 },
		},
	},
	TarPit = {
		displayName = "Hố Dầu",
		icon = "🔥",
		description = "Làm chậm địch. Có thể châm lửa để đốt cả vùng.",
		size = 1,
		blocks = false,
		levels = {
			{ cost = 40, health = 1, slow = 0.5, burnDamage = 22, burnRadius = 6, burnTime = 5, cooldown = 22 },
			{ cost = 45, health = 1, slow = 0.4, burnDamage = 36, burnRadius = 7, burnTime = 6, cooldown = 19 },
			{ cost = 80, health = 1, slow = 0.3, burnDamage = 58, burnRadius = 8, burnTime = 7, cooldown = 16 },
		},
	},
	House = {
		displayName = "Nhà Dân",
		icon = "🏠",
		description = "Sinh vàng đều đặn theo thời gian.",
		size = 2,
		blocks = true,
		incomeInterval = 10,
		levels = {
			{ cost = 80, health = 220, income = 7 },
			{ cost = 90, health = 340, income = 14 },
			{ cost = 150, health = 520, income = 25 },
		},
	},
	Barracks = {
		displayName = "Doanh Trại",
		icon = "⚔️",
		description = "Định kỳ sinh Kiếm sĩ và Cung thủ bảo vệ thành.",
		size = 2,
		blocks = true,
		spawns = { "Swordsman", "Swordsman", "Bowman" },
		levels = {
			{ cost = 130, health = 420, maxUnits = 3, spawnInterval = 9, unitPower = 1 },
			{ cost = 140, health = 700, maxUnits = 4, spawnInterval = 7.5, unitPower = 1.5 },
			{ cost = 220, health = 1100, maxUnits = 6, spawnInterval = 6, unitPower = 2.2 },
		},
	},
}

return BuildingConfig
