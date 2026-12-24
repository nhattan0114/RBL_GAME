-- Thông số công trình trung cổ châu Âu.
-- levels[1].cost là giá xây, levels[n].cost là giá nâng lên cấp n.
-- branches: hai nhánh để chọn ở cấp 4, mỗi nhánh có thông số cấp 4 và 5.
-- upgradesTo / replaces: bản gỗ nâng thành bản đá (trả phần giá chênh lệch).
-- walkHeight: độ cao mặt tường (studs) cho cung thủ đứng; mỗi đoạn tường dày và rộng 5 studs.
-- size: số ô mỗi cạnh; blocks: có chặn đường địch hay không; maxCount: giới hạn toàn bản đồ.
local BuildingConfig = {}

BuildingConfig.Order = {
	"WoodWall", "StoneWall", "WoodGate", "StoneGate", "WoodTower", "StoneTower",
	"CatapultTower", "House", "ArcherSchool", "InfantrySchool",
}

BuildingConfig.Types = {
	WoodWall = {
		displayName = "Tường Gỗ", icon = "🚧",
		description = "Tường cọc dày chặn đường địch, cung thủ đứng lên được. Nâng được thành tường đá.",
		size = 1, blocks = true, walkHeight = 5, upgradesTo = "StoneWall",
		levels = { { cost = 8, health = 400 } },
	},
	StoneWall = {
		displayName = "Tường Đá", icon = "🧱",
		description = "Bền gấp đôi tường gỗ, cung thủ đứng lên được. Đặt đè lên tường gỗ để nâng cấp.",
		size = 1, blocks = true, walkHeight = 5.6, replaces = "WoodWall",
		levels = { { cost = 20, health = 800 } },
	},
	WoodGate = {
		displayName = "Cổng Gỗ", icon = "🚪",
		description = "Tự mở cho quân ta, đóng với địch.",
		size = 1, blocks = true, alliesPass = true, upgradesTo = "StoneGate",
		levels = { { cost = 25, health = 500 } },
	},
	StoneGate = {
		displayName = "Cổng Đá", icon = "🏛️",
		description = "Cổng vòm đá có song sắt. Đặt đè lên cổng gỗ để nâng cấp.",
		size = 1, blocks = true, alliesPass = true, replaces = "WoodGate",
		levels = { { cost = 60, health = 1000 } },
	},
	WoodTower = {
		displayName = "Tháp Cung Gỗ", icon = "🏹",
		description = "Chòi gỗ có cung thủ, bắn địch gần nhất.",
		size = 1, blocks = true, attack = "Arrow", projectileSpeed = 110, upgradesTo = "StoneTower",
		levels = { { cost = 60, health = 300, damage = 20, range = 17, interval = 1.2 } },
	},
	StoneTower = {
		displayName = "Tháp Cung Đá", icon = "🗼",
		description = "Tháp tròn bắn xa và mạnh hơn. Đặt đè lên tháp gỗ để nâng cấp.",
		size = 1, blocks = true, attack = "Arrow", projectileSpeed = 130, replaces = "WoodTower",
		levels = { { cost = 160, health = 600, damage = 45, range = 20, interval = 1 } },
	},
	-- minRange: không bắn được địch ở quá gần. splash: bán kính nổ, tính theo đơn vị tầm.
	CatapultTower = {
		displayName = "Tháp Máy Bắn Đá", icon = "☄️",
		description = "Ném đá trúng cả nhóm địch. Không bắn được địch áp sát.",
		size = 2, blocks = true, attack = "Stone", projectileSpeed = 48,
		levels = {
			{ cost = 220, health = 700, damage = 55, range = 26, minRange = 7, splash = 4, interval = 4.5 },
			{ cost = 260, health = 900, damage = 90, range = 28, minRange = 7, splash = 4.5, interval = 4.2 },
			{ cost = 480, health = 1200, damage = 150, range = 30, minRange = 7, splash = 5, interval = 4 },
		},
	},
	-- housing: số lính mỗi người được nuôi thêm khi nhà còn đứng.
	House = {
		displayName = "Nhà Dân", icon = "🏠",
		description = "Sinh vàng và tăng giới hạn quân số. Tối đa 10 nhà.",
		size = 2, blocks = true, incomeInterval = 15, maxCount = 10,
		levels = {
			{ cost = 80, health = 220, income = 6, housing = 1 },
			{ cost = 100, health = 340, income = 8, housing = 2 },
			{ cost = 180, health = 520, income = 10, housing = 3 },
		},
	},
	ArcherSchool = {
		displayName = "Trường Cung Thủ", icon = "🎯",
		description = "Tăng sức mạnh cho mọi lính cung. Cấp 4 chọn nhánh.",
		size = 2, blocks = true, trains = "Archer", maxCount = 1,
		levels = {
			{ cost = 120, health = 500, damageBonus = 0.20 },
			{ cost = 100, health = 600, damageBonus = 0.25 },
			{ cost = 220, health = 700, damageBonus = 0.35 },
		},
		branchOrder = { "Damage", "Speed" },
		branches = {
			Damage = {
				displayName = "Sát thương", summary = "Cấp 4: +40% sát thương. Cấp 5: +60%.",
				[4] = { cost = 260, health = 800, damageBonus = 0.40 },
				[5] = { cost = 650, health = 900, damageBonus = 0.60 },
			},
			Speed = {
				displayName = "Tấn công nhanh", summary = "+40% sát thương. Tốc độ đánh: cấp 4 +25%, cấp 5 +50%.",
				[4] = { cost = 450, health = 800, damageBonus = 0.40, attackSpeed = 0.25 },
				[5] = { cost = 600, health = 900, damageBonus = 0.40, attackSpeed = 0.50 },
			},
		},
	},
	InfantrySchool = {
		displayName = "Trường Bộ Binh", icon = "🛡️",
		description = "Tăng sức mạnh cho nông dân, lính giáo, lính kiếm. Cấp 4 chọn nhánh.",
		size = 2, blocks = true, trains = "Infantry", maxCount = 1,
		levels = {
			{ cost = 100, health = 500, damageBonus = 0.10, healthBonus = 0.05 },
			{ cost = 110, health = 600, damageBonus = 0.15, healthBonus = 0.10 },
			{ cost = 260, health = 700, damageBonus = 0.20, healthBonus = 0.25 },
		},
		branchOrder = { "Attack", "Defense" },
		branches = {
			Attack = {
				displayName = "Tấn công", summary = "Cấp 4: +30% sát thương, +20% máu. Cấp 5: +40%, +25%.",
				[4] = { cost = 300, health = 800, damageBonus = 0.30, healthBonus = 0.20 },
				[5] = { cost = 400, health = 900, damageBonus = 0.40, healthBonus = 0.25 },
			},
			Defense = {
				displayName = "Phòng thủ", summary = "Cấp 4: +20% sát thương, +40% máu. Cấp 5: +25%, +60%.",
				[4] = { cost = 420, health = 800, damageBonus = 0.20, healthBonus = 0.40 },
				[5] = { cost = 600, health = 900, damageBonus = 0.25, healthBonus = 0.60 },
			},
		},
	},
}

-- Cấp cao nhất của một loại công trình.
function BuildingConfig.MaxLevel(config)
	return config.branches and #config.levels + 2 or #config.levels
end

-- Thông số ở `level`. Từ cấp 4 cần biết nhánh đã chọn; trả về nil nếu không tồn tại.
function BuildingConfig.GetStats(config, level, branch)
	if config.levels[level] then
		return config.levels[level]
	end
	local options = config.branches and config.branches[branch]
	return options and options[level]
end

-- Giá nâng bản gỗ thành bản đá.
function BuildingConfig.ConversionCost(config)
	local target = BuildingConfig.Types[config.upgradesTo]
	return target.levels[1].cost - config.levels[1].cost
end

return BuildingConfig
