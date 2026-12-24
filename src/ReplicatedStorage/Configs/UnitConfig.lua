-- Thông số lính, dùng chung cho quân ta và quân địch.
-- range: tính theo đơn vị tầm (xem GameConfig.RANGE_UNIT).
-- class: nhóm được nhà huấn luyện tăng sức mạnh. bonusAgainst: hệ số sát thương theo nhóm mục tiêu.
-- blockArrow: tỉ lệ khiên đỡ tên. steadiness: 0 = dễ bị đẩy lùi, 1 = không nhúc nhích.
-- knockback: quãng đẩy lùi (studs) mỗi đòn cận chiến. aggro: khoảng cách (studs) rời vị trí để đuổi địch.
-- buildingMultiplier: hệ số sát thương lên công trình.
-- spell: đòn phép nổ lan (splash: bán kính theo đơn vị tầm, mana: lượng tốn mỗi đòn nếu có).
-- mana: max và regen (mỗi giây). hero: mỗi người chơi chỉ có một, không tính vào quân số.
-- regen: máu tự hồi mỗi giây của quân ta; regenPercent: hồi theo tỉ lệ máu tối đa.
-- body: bán kính thân (studs, mặc định 1,1 x look.scale), hai đơn vị không đi xuyên qua nhau.
-- climbsWalls: quân ta loại này đứng được trên tường thành.
-- aura: hào quang cho quân ta đứng gần (radius theo đơn vị tầm); nhiều hào quang cùng loại không cộng dồn.
--   damage, reduction: tỉ lệ; health: số máu tối đa cộng thẳng; manaRegen, regen: tỉ lệ hồi mana / máu thêm;
--   classDamage: tỉ lệ sát thương thêm cho riêng một nhóm lính; spellReduction: giảm sát thương phép.
local UnitConfig = {}

UnitConfig.ELITE_MULTIPLIER = 1.75

-- Thứ tự trong cửa hàng: hàng cơ bản rồi hàng cao cấp.
UnitConfig.Order = {
	"Farmer", "Spearman", "Swordsman", "Archer", "Cavalry",
	"Militia", "Halberdier", "Knight", "RoyalArcher", "Crusader",
	"Mage",
}

-- Anh hùng, bán ở thẻ riêng.
UnitConfig.HeroOrder = { "Paladin", "Archmage", "Shieldbearer" }

UnitConfig.Types = {
	Farmer = {
		displayName = "Nông Dân", icon = "🧑‍🌾", class = "Infantry", cost = 10, bounty = 4,
		description = "Rẻ nhất, dùng để lấp chỗ trống.",
		damage = 12, health = 40, regen = 1, range = 2, speed = 8, interval = 1.1, aggro = 22,
		knockback = 0.3, steadiness = 0, buildingMultiplier = 1,
		look = { weapon = "Pitchfork", head = "StrawHat", outfit = "peasant" },
	},
	Spearman = {
		displayName = "Lính Giáo", icon = "🔱", class = "Infantry", cost = 30, bounty = 6,
		description = "Gây x1,5 sát thương lên kỵ binh.",
		damage = 25, health = 90, regen = 1, range = 2, speed = 8, interval = 1.2, aggro = 22,
		bonusAgainst = { Cavalry = 1.5 },
		knockback = 0.6, steadiness = 0.3, buildingMultiplier = 1,
		look = { weapon = "Spear", head = "Kettle", outfit = "soldier" },
	},
	Swordsman = {
		displayName = "Lính Kiếm Khiên", icon = "⚔️", class = "Infantry", cost = 40, bounty = 8,
		description = "Giữ đội hình, khó bị đẩy lùi. Khiên đỡ 60% mũi tên. Hồi 2 máu mỗi giây.",
		damage = 20, health = 150, regen = 2, range = 2, speed = 7, interval = 1, aggro = 18,
		blockArrow = 0.6,
		knockback = 0.8, steadiness = 0.9, buildingMultiplier = 1,
		look = { weapon = "Sword", head = "Visor", outfit = "knight", shield = true },
	},
	Archer = {
		displayName = "Cung Thủ", icon = "🏹", class = "Archer", cost = 50, bounty = 8,
		description = "Bắn xa, yếu khi bị áp sát. Đứng được trên tường thành.",
		damage = 40, health = 60, regen = 1, range = 16, speed = 8, interval = 1.8, aggro = 42,
		ranged = true, shootsBuildings = true, climbsWalls = true,
		knockback = 0, steadiness = 0, buildingMultiplier = 0.3,
		look = { weapon = "Bow", head = "Hood", outfit = "ranger" },
	},
	Cavalry = {
		displayName = "Kỵ Binh", icon = "🐎", class = "Cavalry", cost = 80, bounty = 12,
		description = "Rất nhanh, húc văng đối thủ. Sợ lính giáo.",
		damage = 30, health = 130, regen = 1, body = 1.5, range = 2, speed = 17, interval = 1.2, aggro = 45,
		knockback = 2.4, steadiness = 0.5, buildingMultiplier = 0.8,
		look = { weapon = "Lance", head = "Visor", outfit = "knight", horse = true },
	},
	Mage = {
		displayName = "Pháp Sư", icon = "🔥", class = "Mage", cost = 90, bounty = 12,
		description = "Cầu lửa nổ lan, mỗi đòn tốn 20 mana. Hết mana phải chờ hồi.",
		damage = 35, health = 55, regen = 1, range = 16, speed = 7.5, interval = 2, aggro = 42,
		ranged = true, spell = { style = "Fire", splash = 3, mana = 20 }, mana = { max = 100, regen = 4 },
		knockback = 0.5, steadiness = 0, buildingMultiplier = 0.3,
		look = { weapon = "Staff", head = "ShortHair", outfit = "mage" },
	},
	Paladin = {
		displayName = "Thánh Kỵ Sĩ Gonbal", icon = "🛡️", class = "Hero", cost = 300, hero = true,
		description = "Hào Quang Thánh Nhân: trong phạm vi 8, quân ta nhận ít hơn 15% sát thương, gây thêm 20% và hồi máu nhanh gấp đôi. Gonbal tự hồi 3% máu mỗi giây.",
		damage = 150, health = 2000, regenPercent = 0.03, range = 2, speed = 8, interval = 1.1, aggro = 20,
		aura = { radius = 8, damage = 0.2, reduction = 0.15, regen = 1, color = Color3.fromRGB(255, 214, 110) },
		knockback = 1.2, steadiness = 0.9, buildingMultiplier = 1,
		look = { weapon = "Sword", head = "Winged", outfit = "paladin", shield = true, cape = true, flame = true, sun = true, scale = 1.25 },
	},
	Archmage = {
		displayName = "Bát Vòng Pháp Sư", icon = "🔮", class = "Hero", cost = 350, hero = true,
		description = "Lãnh Địa Mana: trong phạm vi 10, pháp sư hồi mana nhanh gấp đôi và gây thêm 40% sát thương, quân ta nhận ít hơn 30% sát thương phép.",
		damage = 30, health = 1200, range = 16, speed = 7.5, interval = 2.2, aggro = 42,
		ranged = true, spell = { style = "Arcane", splash = 3 },
		aura = { radius = 10, manaRegen = 1, classDamage = { Mage = 0.4 }, spellReduction = 0.3, color = Color3.fromRGB(90, 210, 255) },
		knockback = 0.8, steadiness = 0.6, buildingMultiplier = 0.3,
		look = { weapon = "Staff", head = "LongHair", outfit = "archmage", cape = true, hover = true, scale = 1.2 },
	},
	Shieldbearer = {
		displayName = "Khiên Hiệp Sĩ Logard", icon = "🦁", class = "Hero", cost = 400, hero = true,
		description = "Bức Tường Thép: quân ta trong phạm vi 10 có thêm 100 máu và nhận ít hơn 10% sát thương.",
		damage = 80, health = 3000, range = 2, speed = 6.5, interval = 1.2, aggro = 16,
		aura = { radius = 10, health = 100, reduction = 0.1, color = Color3.fromRGB(255, 186, 84) },
		knockback = 1.2, steadiness = 1, buildingMultiplier = 1,
		look = { weapon = "Sword", head = "OpenVisor", outfit = "warden", shield = "Tower", cape = true, scale = 1.3 },
	},
	Ram = {
		displayName = "Xe Công Thành", class = "Siege", bounty = 25,
		damage = 50, health = 400, range = 2.5, speed = 4.5, interval = 2, body = 2,
		ignoreUnits = true, siege = true,
		knockback = 0, steadiness = 1, buildingMultiplier = 1,
		look = { ram = true },
	},
	ArmoredRam = {
		displayName = "Xe Công Thành Bọc Thép", class = "Siege", bounty = 50, elite = true,
		damage = 100, health = 750, range = 2.5, speed = 4, interval = 2, body = 2,
		ignoreUnits = true, siege = true,
		knockback = 0, steadiness = 1, buildingMultiplier = 1,
		look = { ram = true },
	},
	-- Trùm xuất hiện mỗi 10 đêm: đập đất gây sát thương diện rộng lên cả lính lẫn công trình.
	-- slam: bán kính (studs) và thời gian giơ chùy trước khi đập (giây).
	Giant = {
		displayName = "Khổng Lồ", icon = "👹", class = "Boss", bounty = 150, boss = true,
		damage = 32, health = 850, range = 4, speed = 4.5, interval = 3.2, body = 2.3,
		slam = { radius = 9, windup = 0.55 },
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
