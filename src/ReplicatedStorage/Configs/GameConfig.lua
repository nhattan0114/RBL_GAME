-- Hằng số chung cho cả server và client.
local GameConfig = {
	GRID_SIZE = 4, -- kích thước 1 ô (studs)
	MAP_HALF_CELLS = 32, -- bản đồ trải từ -32 đến 32 ô
	BUILD_HALF_CELLS = 22, -- chỉ được xây trong phạm vi này quanh Nhà Chính
	KEEP_HALF_CELLS = 2, -- Nhà Chính chiếm 5x5 ô
	KEEP_RESERVED_CELLS = 3, -- vành 1 ô quanh Nhà Chính luôn để trống

	-- Điểm spawn địch (tọa độ ô): Bắc, Đông, Nam, Tây
	SPAWN_CELLS = {
		{ x = 0, z = -29 },
		{ x = 29, z = 0 },
		{ x = 0, z = 29 },
		{ x = -29, z = 0 },
	},

	FIRST_BUILD_TIME = 60,
	BUILD_TIME = 30,
	EARLY_START_GOLD_PER_SECOND = 1, -- thưởng khi bắt đầu wave sớm
	SELL_REFUND = 0.6,
	MAX_BUILDINGS_PER_PLAYER = 250,
	EXTRA_PLAYER_HEALTH = 0.5, -- mỗi người chơi thêm: địch +50% máu

	AI_STEP = 1 / 20,
	DATASTORE_NAME = "FortressUnderSiege_v1",

	Skills = {
		ArrowRain = {
			displayName = "Mưa Tên",
			cooldown = 45,
			radius = 12,
			ticks = 6,
			tickInterval = 0.4,
			damage = 22,
		},
		IgniteTar = {
			displayName = "Đốt Hố Dầu",
		},
	},
}

return GameConfig
