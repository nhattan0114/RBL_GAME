-- Âm thanh lấy từ thư viện miễn phí ProSoundEffects trên Creator Store của Roblox.
-- ids: có nhiều file thì mỗi lần phát chọn ngẫu nhiên một file để đỡ lặp.
-- speed: tốc độ phát (cao hơn 1 thì tiếng cao và nhanh hơn). gap: số giây tối thiểu giữa hai lần phát.
-- range: khoảng cách (studs) nghe rõ. length: cắt tiếng dài sau chừng này giây.
local function sfx(...)
	local ids = {}
	for _, id in ipairs({ ... }) do
		table.insert(ids, "rbxassetid://" .. id)
	end
	return ids
end

local SoundConfig = {}

SoundConfig.Effects = {
	Build = { ids = sfx(9114756156, 9114755819), volume = 0.5 },
	Upgrade = { ids = sfx(9116394545, 9116394876), volume = 0.6 },
	Sell = { ids = sfx(9113849651, 9113850111), volume = 0.6 },
	Error = { ids = sfx(9113470020), volume = 0.35, speed = 1.4, length = 0.5 },
	Recruit = { ids = sfx(9119746592), volume = 0.3, speed = 1.2 },
	Order = { ids = sfx(9113817566), volume = 0.6, speed = 1.2 },
	Skill = { ids = sfx(9116384485), volume = 0.7 },

	Arrow = { ids = sfx(9113167619, 9113166993, 9113167197), volume = 0.22, speed = 1.3, gap = 0.12 },
	ArrowHit = { ids = sfx(9113161406, 9113161857, 9113161146), volume = 0.2, speed = 1.1, gap = 0.15 },
	Swing = { ids = sfx(9120742710, 9113319122), volume = 0.2, gap = 0.12 },
	SwordHit = { ids = sfx(9119746592, 9119746751, 9119746598, 9119746759), volume = 0.22, gap = 0.12 },
	SpearHit = { ids = sfx(9113480915, 9113481839), volume = 0.25, speed = 1.3, gap = 0.14 },
	Block = { ids = sfx(9119073323, 9119072899, 9119073615), volume = 0.3, gap = 0.12 },
	Death = { ids = sfx(9113469292, 9113475819), volume = 0.3, gap = 0.2 },

	Fireball = { ids = sfx(17283613561), volume = 0.3, speed = 1.6, gap = 0.15 },
	FireballHit = { ids = sfx(9118614058, 9118613208), volume = 0.35, speed = 1.5, gap = 0.15 },

	RamHit = { ids = sfx(9114753855), volume = 0.5, speed = 0.7, gap = 0.2, length = 1 },
	CatapultFire = { ids = sfx(17283613561), volume = 0.5, gap = 0.2 },
	StoneHit = { ids = sfx(9118614058, 9118613208), volume = 0.7, speed = 0.85, gap = 0.15 },
	Collapse = { ids = sfx(9120957636, 9120828393), volume = 0.7, gap = 0.3 },

	BossRoar = { ids = sfx(9113980319), volume = 1, speed = 0.7, range = 400 },
	BossSlam = { ids = sfx(9116478399), volume = 1, speed = 0.8, range = 250 },
	BossDeath = { ids = sfx(9113980512), volume = 0.9, speed = 0.6, range = 400 },

	Thunder = { ids = sfx(9120018172, 9120018216), volume = 0.7 },
	WaveStart = { ids = sfx(9114821667, 9114821991), volume = 0.6, speed = 0.8 },
	Win = { ids = sfx(9120974911, 9120974402), volume = 0.8 },
	Lose = { ids = sfx(9113223789), volume = 0.7, speed = 0.9, length = 7 },
}

-- Âm nền lặp lại, chuyển dần theo ngày đêm và thời tiết.
SoundConfig.Ambience = {
	Birds = { id = "rbxassetid://9112831284", volume = 0.25 },
	Crickets = { id = "rbxassetid://9112764546", volume = 0.18 },
	Rain = { id = "rbxassetid://9112853287", volume = 0.45 },
	Wind = { id = "rbxassetid://9114057104", volume = 0.2 },
}

return SoundConfig
