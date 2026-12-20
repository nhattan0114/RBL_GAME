-- Thông số lính, dùng chung cho quân ta và quân địch.
-- range: tính theo đơn vị tầm (xem GameConfig.RANGE_UNIT).
-- class: nhóm được nhà huấn luyện tăng sức mạnh. bonusAgainst: hệ số sát thương theo nhóm mục tiêu.
-- blockArrow: tỉ lệ khiên đỡ tên. steadiness: 0 = dễ bị đẩy lùi, 1 = không nhúc nhích.
-- knockback: quãng đẩy lùi (studs) mỗi đòn cận chiến. aggro: khoảng cách (studs) rời vị trí để đuổi địch.
-- buildingMultiplier: hệ số sát thương lên công trình.
local UnitConfig = {}

UnitConfig.ELITE_MULTIPLIER = 1.75

-- Thứ tự trong cửa hàng: hàng cơ bản rồi hàng cao cấp.
UnitConfig.Order = {
	"Farmer", "Spearman", "Swordsman", "Archer", "Cavalry",
	"Militia", "Halberdier", "Knight", "RoyalArcher", "Crusader",
}

UnitConfig.Types = {
	Farmer = {
		displayName = "Nông Dân", icon = "🧑‍🌾", class = "Infantry", cost = 10, bounty = 4,
		description = "Rẻ nhất, dùng để lấp chỗ trống.",
		damage = 12, health = 40, range = 2, speed = 8, interval = 1.1, aggro = 22,
		knockback = 0.3, steadiness = 0, buildingMultiplier = 1,
		look = { weapon = "Pitchfork", head = "StrawHat", outfit = "peasant" },
	},
	Spearman = {
		displayName = "Lính Giáo", icon = "🔱", class = "Infantry", cost = 30, bounty = 6,
		description = "Gây x1,5 sát thương lên kỵ binh.",
		damage = 25, health = 90, range = 2, speed = 8, interval = 1.2, aggro = 22,
		bonusAgainst = { Cavalry = 1.5 },
		knockback = 0.6, steadiness = 0.3, buildingMultiplier = 1,
		look = { weapon = "Spear", head = "Kettle", outfit = "soldier" },
	},
	Swordsman = {
		displayName = "Lính Kiếm Khiên", icon = "⚔️", class = "Infantry", cost = 40, bounty = 8,
		description = "Giữ đội hình, khó bị đẩy lùi. Khiên đỡ 60% mũi tên.",
		damage = 20, health = 150, range = 2, speed = 7, interval = 1, aggro = 18,
		blockArrow = 0.6,
		knockback = 0.8, steadiness = 0.9, buildingMultiplier = 1,
		look = { weapon = "Sword", head = "Visor", outfit = "knight", shield = true },
	},
	Archer = {
		displayName = "Cung Thủ", icon = "🏹", class = "Archer", cost = 50, bounty = 8,
		description = "Bắn xa, nhưng yếu khi bị áp sát.",
		damage = 40, health = 60, range = 16, speed = 8, interval = 1.8, aggro = 42,
		ranged = true, shootsBuildings = true,
		knockback = 0, steadiness = 0, buildingMultiplier = 0.3,
		look = { weapon = "Bow", head = "Hood", outfit = "ranger" },
	},
	Cavalry = {
		displayName = "Kỵ Binh", icon = "🐎", class = "Cavalry", cost = 80, bounty = 12,
		description = "Rất nhanh, húc văng đối thủ. Sợ lính giáo.",
		damage = 30, health = 130, range = 2, speed = 17, interval = 1.2, aggro = 45,
		knockback = 2.4, steadiness = 0.5, buildingMultiplier = 0.8,
		look = { weapon = "Lance", head = "Visor", outfit = "knight", horse = true },
	},
	Ram = {
		displayName = "Xe Công Thành", class = "Siege", bounty = 25,
		damage = 50, health = 400, range = 2.5, speed = 4.5, interval = 2, aggro = 0,
		ignoreUnits = true, straight = true, siege = true,
		knockback = 0, steadiness = 1, buildingMultiplier = 1,
		look = { ram = true },
	},
	ArmoredRam = {
		displayName = "Xe Công Thành Bọc Thép", class = "Siege", bounty = 50, elite = true,
		damage = 100, health = 750, range = 2.5, speed = 4, interval = 2, aggro = 0,
		ignoreUnits = true, straight = true, siege = true,
		knockback = 0, steadiness = 1, buildingMultiplier = 1,
		look = { ram = true },
	},
	-- Trùm xuất hiện mỗi 10 đêm: đập đất gây sát thương diện rộng lên cả lính lẫn công trình.
	-- slam: bán kính (studs) và thời gian giơ chùy trước khi đập (giây).
	Giant = {
		displayName = "Khổng Lồ", icon = "👹", class = "Boss", bounty = 150, boss = true,
		damage = 32, health = 850, range = 4, speed = 4.5, interval = 3.2, aggro = 16,
		straight = true, slam = { radius = 9, windup = 0.55 },
		knockback = 4, steadiness = 1, buildingMultiplier = 2,
		look = { weapon = "Club", head = "Horns", outfit = "giant", scale = 3 },
	},
	Commander = {
		displayName = "Chỉ Huy", icon = "👑", class = "Commander",
		damage = 45, health = 800, range = 2, speed = 11, interval = 1, aggro = 16,
		blockArrow = 0.6,
		knockback = 1.2, steadiness = 0.9, buildingMultiplier = 1,
		look = { weapon = "Sword", head = "Crown", outfit = "knight", shield = true, cape = true, scale = 1.25 },
	},
}

-- Lính cao cấp: máu và sát thương gấp 1,75 lần bản cơ bản, các thông số khác giữ nguyên.
local ELITES = {
	Militia = { base = "Farmer", displayName = "Dân Binh Tự Vệ", cost = 26 },
	Halberdier = { base = "Spearman", displayName = "Vệ Binh Trường Kích", cost = 75 },
	Knight = { base = "Swordsman", displayName = "Hiệp Sĩ Khiên Thép", cost = 100 },
	RoyalArcher = { base = "Archer", displayName = "Xạ Thủ Hoàng Gia", cost = 125 },
	Crusader = { base = "Cavalry", displayName = "Kỵ Sĩ Thập Tự", cost = 200 },
}
for name, elite in pairs(ELITES) do
	local config = table.clone(UnitConfig.Types[elite.base])
	config.displayName = elite.displayName
	config.cost = elite.cost
	config.base = elite.base
	config.elite = true
	config.damage = config.damage * UnitConfig.ELITE_MULTIPLIER
	config.health = config.health * UnitConfig.ELITE_MULTIPLIER
	config.bounty = config.bounty * 2
	UnitConfig.Types[name] = config
end

return UnitConfig
