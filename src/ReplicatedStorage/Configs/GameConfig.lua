-- Hằng số chung cho cả server và client.
local GameConfig = {
	GRID_SIZE = 4, -- kích thước 1 ô (studs)
	MAP_HALF_CELLS = 32, -- bản đồ trải từ -32 đến 32 ô
	BUILD_HALF_CELLS = 22, -- chỉ được xây và đóng quân trong phạm vi này quanh Lâu Đài
	KEEP_HALF_CELLS = 2, -- Lâu Đài chiếm 5x5 ô
	KEEP_RESERVED_CELLS = 3, -- vành 1 ô quanh Lâu Đài luôn để trống

	-- 1 đơn vị tầm = bao nhiêu studs (bề ngang một người lính là 2 studs).
	-- Bộ binh tầm 2 = 4 studs, cung thủ tầm 16 = 32 studs, hồi máu phạm vi 6 = 12 studs.
	RANGE_UNIT = 2,

	-- Trại địch (tọa độ ô): Bắc, Đông, Nam, Tây
	SPAWN_CELLS = {
		{ x = 0, z = -29 },
		{ x = 29, z = 0 },
		{ x = 0, z = 29 },
		{ x = -29, z = 0 },
	},
	GATE_NAMES = { "Bắc", "Đông", "Nam", "Tây" },

	START_GOLD = 350,
	FIRST_BUILD_TIME = 90,
	BUILD_TIME = 35,
	EARLY_START_GOLD_PER_SECOND = 1, -- thưởng khi gọi đêm sớm
	SELL_REFUND = 0.6,
	DISMISS_REFUND = 0.5,
	MAX_BUILDINGS_PER_PLAYER = 250,
	EXTRA_PLAYER_HEALTH = 0.5, -- mỗi người chơi thêm: địch +50% máu

	-- Thành gỗ có sẵn khi bắt đầu: vành tường vuông cách tâm `radius` ô, cổng ở 4 hướng,
	-- tháp ở 4 góc và hai bên mỗi cổng.
	STARTER_FORT = { radius = 8, towerOffset = 3 },

	AI_STEP = 1 / 20,
	DATASTORE_NAME = "FortressUnderSiege_v2",

	-- Lâu Đài: cost là giá nâng lên cấp đó.
	-- armyCap: số lính tối đa mỗi người; towerBonus: cộng sát thương tháp; tax: vàng thêm mỗi sáng.
	Castle = {
		{ cost = 0, health = 1500, armyCap = 15, towerBonus = 0, tax = 0 },
		{ cost = 300, health = 2200, armyCap = 24, towerBonus = 0.3, tax = 40 },
		{ cost = 800, health = 3200, armyCap = 34, towerBonus = 0.8, tax = 60 },
		{ cost = 1700, health = 5000, armyCap = 46, towerBonus = 1.7, tax = 70 },
		{ cost = 3500, health = 9000, armyCap = 60, towerBonus = 3, tax = 80 },
	},
	ELITE_CASTLE_LEVEL = 3, -- cấp Lâu Đài để mua lính cao cấp
	CASTLE_DAWN_REPAIR = 0.3, -- mỗi sáng Lâu Đài hồi 30% máu tối đa

	Commander = {
		maxLevel = 10,
		-- costs[n]: giá nâng từ cấp n lên n + 1
		costs = { 80, 110, 150, 200, 260, 330, 410, 500, 750 },
		respawnTime = 20,
		cooldownPerLevel = 0.05, -- mỗi cấp giảm 5% hồi chiêu
	},

	-- Đội hình khi điều nhiều lính cùng lúc; bộ binh đứng hàng đầu, lính bắn xa ở sau.
	FormationOrder = { "Square", "Triangle" },
	Formations = {
		Square = { displayName = "Vuông", icon = "⬛" },
		Triangle = { displayName = "Tam giác", icon = "🔺" }, -- mũi nhọn hướng về phía địch
	},

	SkillOrder = { "Faith", "Blessing" }, -- kỹ năng của chỉ huy
	HeroSkillOrder = { "HolyAura", "Meteor", "ShieldWall" }, -- kỹ năng của anh hùng, cần anh hùng đó còn sống
	Skills = {
		Faith = {
			displayName = "Đức Tin", icon = "✝️", key = "G",
			description = "Lính và tháp: +10% tốc độ đánh, +30% sát thương.",
			cooldown = 50, maxLevelCooldown = 25,
			attackSpeed = 0.1, damage = 0.3, duration = 15,
		},
		Blessing = {
			displayName = "Ban Phước", icon = "✨", key = "F",
			description = "Hồi 30% máu cho lính quanh chỉ huy (phạm vi 6).",
			cooldown = 45, maxLevelCooldown = 20,
			heal = 0.3, radius = 6,
		},
		HolyAura = {
			displayName = "Thánh Nhân", icon = "🛡️", key = "Z", hero = "Paladin",
			description = "Quân ta quanh Gonbal (phạm vi 20) bất tử trong 2 giây.",
			cooldown = 40, radius = 20, duration = 2,
		},
		-- targeted: người chơi chọn nơi thi triển. width: bề ngang vùng mưa, splash: bán kính nổ của mỗi viên
		-- (đều theo đơn vị tầm); count viên rơi rải rác trong duration giây, fall: số giây mỗi viên bay xuống.
		Meteor = {
			displayName = "Thiên Thạch", icon = "☄️", key = "M", hero = "Archmage", targeted = true,
			description = "Mưa thiên thạch rộng 20 rơi xuống nơi chỉ định trong 3 giây.",
			cooldown = 45, width = 20, duration = 3, count = 16, splash = 4, damage = 70, knockback = 1.5, fall = 0.8,
		},
		-- width: bề ngang tấm chắn, offset: khoảng cách trước mặt anh hùng (đều theo đơn vị tầm).
		ShieldWall = {
			displayName = "Trường Chắn", icon = "🔰", key = "Y", hero = "Shieldbearer",
			description = "Dựng trường chắn trước mặt Logard trong 6 giây, cản tên và đòn đánh xa của địch.",
			cooldown = 30, duration = 6, width = 10, offset = 1.5,
		},
	},
}

-- Hồi chiêu theo cấp chỉ huy: giảm 5% mỗi cấp, riêng cấp 10 dùng mức cố định. Kỹ năng anh hùng không đổi theo cấp.
function GameConfig.SkillCooldown(name, level)
	local skill = GameConfig.Skills[name]
	if skill.hero then
		return skill.cooldown
	end
	if level >= GameConfig.Commander.maxLevel then
		return skill.maxLevelCooldown
	end
	return skill.cooldown * (1 - GameConfig.Commander.cooldownPerLevel * (level - 1))
end

return GameConfig
