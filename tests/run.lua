-- Test toàn bộ game trên Fortress.rbxlx bằng mô phỏng Roblox.
-- Chạy từ thư mục gốc dự án: python tools/build_place.py && lua tests/run.lua   (Lua 5.3+)
local root = ROOT or "."
local Mock = dofile(root .. "/tests/roblox_mock.lua")
Mock.loadPlace(root .. "/Fortress.rbxlx")

local RS, SSS = game:GetService("ReplicatedStorage"), game:GetService("ServerScriptService")
local Players = game:GetService("Players")
local player = Mock.addPlayer("Tester", 101)
Mock.run(SSS.GameManager)
Mock.advance(0.5)

local GameConfig = require(RS.Configs.GameConfig)
local BuildingConfig = require(RS.Configs.BuildingConfig)
local WaveConfig = require(RS.Configs.WaveConfig)
local GridUtil = require(RS.Shared.GridUtil)
local BuildingServer = require(SSS.BuildingServer)
local CombatAI = require(SSS.CombatAI)
local Economy = require(SSS.EconomyManager)
local State, Remotes = RS.GameState, RS.Remotes
local keep = workspace.Keep

local passed, failed = 0, 0
local function test(name, f)
	local ok, err = xpcall(f, debug.traceback)
	if ok then
		passed = passed + 1
		print("  OK   " .. name)
	else
		failed = failed + 1
		Mock.errors = {}
		print("  FAIL " .. name .. "\n" .. err)
	end
end
local function eq(a, b, what) if a ~= b then error((what or "") .. ": nhận " .. tostring(a) .. ", cần " .. tostring(b), 2) end end
local function phase() return State:GetAttribute("Phase") end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

-- Về menu rồi bắt đầu lại màn 1 với lượng vàng cho trước.
local function fresh(gold, stage)
	if phase() == "Build" or phase() == "Wave" then
		CombatAI.KeepDamaged:Fire(1e9)
		if phase() == "Build" then Remotes.StartWave:FireServer() end
		Mock.advance(0.2)
	end
	Remotes.SelectStage:FireServer(stage or 1)
	eq(phase(), "Build", "phase sau khi chọn màn")
	if gold then Economy.Set(player, gold) end
end
local function place(typeName, x, z)
	local ok, result = BuildingServer.Place(player, typeName, x, z, 0)
	assert(ok, typeName .. " tại " .. x .. "," .. z .. ": " .. tostring(result))
	return result
end
local function enemy(typeName, cx, cz) return CombatAI.Spawn("Enemy", typeName, Vector3.new(cx * 4, 0, cz * 4)) end
local function wallRing(r, skip)
	for i = -r, r do
		for _, c in ipairs({ { i, -r }, { i, r }, { -r, i }, { r, i } }) do
			if not BuildingServer.GetAt(c[1], c[2]) and not (skip and skip(c[1], c[2])) then place("Wall", c[1], c[2]) end
		end
	end
end

print("== Khởi động & xây dựng")
test("khởi động ở Menu, có đủ prefab và Nhà Chính", function()
	eq(phase(), "Menu", "phase")
	for name in pairs(BuildingConfig.Types) do assert(RS.Assets.Buildings:FindFirstChild(name), name) end
	for _, name in ipairs({ "Raider", "Runner", "Archer", "Brute", "Ram", "Warlord", "Swordsman", "Bowman" }) do
		assert(RS.Assets.Units:FindFirstChild(name), name)
	end
	assert(workspace.Map.EnemySpawns:FindFirstChild("Spawn4"))
end)
test("không xây được ở Menu, không chọn được màn khóa", function()
	Remotes.PlaceBuilding:FireServer("Wall", 5, 5, 0)
	eq(count(BuildingServer.Buildings), 0, "số công trình")
	Remotes.SelectStage:FireServer(2)
	eq(phase(), "Menu", "phase")
end)
test("lưới: làm tròn và tâm khớp nhau", function()
	for _, size in ipairs({ 1, 2, 3 }) do
		for cx = -5, 5 do
			local c = GridUtil.CenterOf(cx, -cx, size)
			local ox, oz = GridUtil.OriginFromPoint(c.X + 1.9, c.Z - 1.9, size)
			eq(ox, cx) eq(oz, -cx)
		end
	end
end)
test("đặt qua Remote: trừ vàng đúng, chặn trùng ô / ngoài vùng / sát Nhà Chính / thiếu vàng", function()
	fresh(100)
	Remotes.PlaceBuilding:FireServer("Wall", 6, 6, 1)
	eq(Economy.Get(player), 90, "vàng")
	eq(#workspace.Buildings:GetChildren(), 1, "model")
	Remotes.PlaceBuilding:FireServer("Wall", 6, 6, 0)
	Remotes.PlaceBuilding:FireServer("House", 5, 5, 0)
	Remotes.PlaceBuilding:FireServer("Wall", 23, 0, 0)
	Remotes.PlaceBuilding:FireServer("Wall", 3, 3, 0)
	Remotes.PlaceBuilding:FireServer("MageTower", 10, 10, 0)
	eq(Economy.Get(player), 90, "vàng")
	eq(count(BuildingServer.Buildings), 1, "số công trình")
end)
test("đầu vào độc hại bị từ chối, không gây lỗi", function()
	fresh(1000)
	local nan = 0 / 0
	for _, args in ipairs({ { nil }, { "Hack", 5, 5 }, { "Wall", nan, 5 }, { "Wall", 5.5, 5 }, { "Wall", math.huge, 5 }, { "Wall", "5", 5 }, { {}, 5, 5 } }) do
		Remotes.PlaceBuilding:FireServer(args[1], args[2], args[3], nan)
	end
	for _, bad in ipairs({ "x", 5, keep, workspace }) do
		Remotes.UpgradeBuilding:FireServer(bad)
		Remotes.SellBuilding:FireServer(bad)
		Remotes.UseSkill:FireServer("IgniteTar", bad)
		Remotes.UseSkill:FireServer("ArrowRain", bad)
	end
	Remotes.UseSkill:FireServer("ArrowRain", nil)
	Remotes.SelectStage:FireServer(nan)
	eq(Economy.Get(player), 1000, "vàng")
	eq(count(BuildingServer.Buildings), 0, "số công trình")
	Mock.advance(1.2)
end)
test("giới hạn 40 yêu cầu mỗi giây", function()
	fresh(5000)
	Mock.advance(1.2)
	for i = 0, 59 do Remotes.PlaceBuilding:FireServer("Wall", -20 + i % 40, 10 + math.floor(i / 40), 0) end
	eq(count(BuildingServer.Buildings), 40, "số công trình")
	Mock.advance(1.2)
end)
test("nâng cấp tới tối đa, bán hoàn 60% theo máu, không quản lý được nhà người khác", function()
	fresh(1000)
	local wall = place("Wall", 8, 8)
	assert(BuildingServer.Upgrade(player, wall.model))
	assert(BuildingServer.Upgrade(player, wall.model))
	eq(wall.level, 3, "cấp") eq(wall.health, 1400, "máu") eq(Economy.Get(player), 945, "vàng")
	assert(not BuildingServer.Upgrade(player, wall.model))
	local other = Mock.addPlayer("Other", 202)
	assert(not BuildingServer.Sell(other, wall.model))
	BuildingServer.Damage(wall, 700)
	assert(BuildingServer.Sell(player, wall.model))
	eq(Economy.Get(player), 945 + 16, "vàng sau bán") -- 55 * 0.6 * 0.5
	assert(not BuildingServer.GetAt(8, 8))
	local theirs = select(2, BuildingServer.Place(other, "Wall", 9, 9, 0))
	Mock.removePlayer(other)
	eq(theirs.owner, nil, "chủ sau khi rời")
	assert(BuildingServer.Sell(player, theirs.model))
end)

print("== AI địch & lính")
local function wipeWave() -- giữ phase Wave nhưng không có địch tự sinh
	require(SSS.WaveManager).Cancel()
	CombatAI.ClearAll()
end
test("đường trống: địch đi tới và đánh Nhà Chính", function()
	fresh(0)
	enemy("Raider", 0, -15)
	Mock.advance(8)
	assert(keep:GetAttribute("Health") < 1500, "Nhà Chính chưa mất máu")
end)
test("mê cung có khe hở: địch đi vòng qua khe, không phá tường", function()
	fresh(9999)
	wallRing(8, function(x, z) return x == 0 and z == 8 end) -- khe ở phía Nam, địch tới từ Bắc
	local unit = enemy("Raider", 0, -20)
	local crossedGap, calls = false, Mock.pathCalls
	for _ = 1, 400 do
		Mock.advance(0.1)
		local x, z = GridUtil.ToCell(unit.position.X, unit.position.Z)
		if x == 0 and z == 8 then crossedGap = true end
	end
	assert(Mock.pathCalls > calls, "phải dùng PathfindingService")
	assert(crossedGap, "không đi qua khe")
	eq(count(BuildingServer.Buildings), 63, "số tường")
	for _, b in pairs(BuildingServer.Buildings) do eq(b.health, b.maxHealth, "máu tường") end
	assert(keep:GetAttribute("Health") < 1500, "chưa tới Nhà Chính")
end)
test("bị bịt kín: địch phá tường trên hướng đi rồi đi tiếp", function()
	fresh(9999)
	wallRing(8)
	local unit = enemy("Raider", 0, -20)
	Mock.advance(10)
	assert(GridUtil.DistanceToKeep(unit.position) > 15, "địch xuyên tường")
	Mock.advance(50)
	eq(count(BuildingServer.Buildings), 63, "chỉ một ô tường vỡ")
	assert(keep:GetAttribute("Health") < 1500, "không đi tiếp tới Nhà Chính")
end)
test("xây tường chắn giữa đường: địch tính lại đường", function()
	fresh(9999)
	local unit = enemy("Raider", 0, -22)
	Mock.advance(1)
	for x = -4, 4 do place("Wall", x, -12) end
	Mock.advance(14)
	for _, b in pairs(BuildingServer.Buildings) do eq(b.health, b.maxHealth, "máu tường") end
	assert(GridUtil.DistanceToKeep(unit.position) < 5, "địch chưa tới nơi")
end)
test("địch không bao giờ đứng trong ô bị chặn", function()
	fresh(9999)
	for i = -12, 12 do if i ~= 9 then place("Wall", i, -10) end end
	for i = -12, 12 do if i ~= -9 then place("Wall", i, -14) end end
	for i = 1, 15 do enemy("Raider", (i % 5) - 2, -24 - i % 3) end
	for _ = 1, 300 do
		Mock.advance(0.1)
		for _, unit in ipairs(CombatAI.Units.Enemy) do
			local x, z = GridUtil.ToCell(unit.position.X, unit.position.Z)
			assert(not BuildingServer.GetBlocker(x, z, "Enemy"), "địch đứng trong tường")
		end
	end
end)
test("cổng: lính ta đi qua, địch phải phá", function()
	fresh(9999)
	wallRing(8, function(x, z) return x == 0 and z == -8 end)
	local gate = place("Gate", 0, -8)
	local ally = CombatAI.Spawn("Ally", "Swordsman", Vector3.new(0, 0, -18), { home = Vector3.new(0, 0, -44) })
	Mock.advance(8)
	assert(ally.position.Z < -36, "lính không qua được cổng, z=" .. ally.position.Z)
	eq(gate.health, gate.maxHealth, "máu cổng")
	CombatAI.ClearAll()
	enemy("Raider", 0, -14)
	Mock.advance(8)
	assert(gate.health < gate.maxHealth, "địch không đánh cổng")
	assert(not gate.destroyed)
end)
test("xe công thành đi thẳng và phá tường nhanh dù có khe hở", function()
	fresh(9999)
	wallRing(8, function(x, z) return x == 0 and z == 8 end)
	enemy("Ram", 0, -12)
	Mock.advance(12)
	eq(count(BuildingServer.Buildings), 62, "số tường")
end)
test("cung thủ địch bắn công trình trong tầm", function()
	fresh(9999)
	local tower = place("House", 0, -10)
	enemy("Archer", 0, -13)
	Mock.advance(5)
	assert(tower.health < tower.maxHealth)
end)
test("tháp tên hạ địch, có vàng thưởng; tháp phép sát thương lan", function()
	fresh(9999)
	place("ArrowTower", 0, -8)
	enemy("Raider", 0, -14)
	local gold = Economy.Get(player)
	Mock.advance(8)
	eq(#CombatAI.Units.Enemy, 0, "địch còn lại")
	eq(Economy.Get(player), gold + 6, "vàng thưởng")
	BuildingServer.ClearAll()
	place("MageTower", 0, -8)
	local a, b = enemy("Brute", 0, -13), enemy("Brute", 0, -13)
	Mock.advance(1.5)
	assert(a.health < a.maxHealth and b.health < b.maxHealth, "không lan")
end)
test("doanh trại sinh lính có giới hạn và lính giao chiến", function()
	fresh(9999)
	local barracks = place("Barracks", 0, -10)
	Mock.advance(45)
	eq(#CombatAI.Units.Ally, 3, "số lính")
	eq(barracks.alive, 3, "alive")
	if phase() == "Build" then Mock.advance(16) end
	wipeWave()
	barracks.alive = 0
	BuildingServer.Upgrade(player, barracks.model)
end)
test("nhà dân sinh vàng", function()
	fresh(80)
	place("House", 10, 10)
	Mock.advance(20.5)
	eq(Economy.Get(player), 14, "vàng")
end)
test("hố dầu: làm chậm, châm lửa gây sát thương, có hồi chiêu", function()
	fresh(9999)
	local pit = place("TarPit", 0, -12)
	local slowed, normal = enemy("Brute", 0, -12), enemy("Brute", 6, -12)
	Mock.advance(0.1)
	local s0, n0 = slowed.position.Z, normal.position
	Mock.advance(0.25)
	assert((slowed.position.Z - s0) < (normal.position - n0).Magnitude * 0.7, "không chậm")
	Remotes.UseSkill:FireServer("IgniteTar", pit.model)
	Mock.advance(1)
	assert(slowed.health < slowed.maxHealth, "không cháy")
	local ready = pit.model:GetAttribute("ReadyAt")
	Remotes.UseSkill:FireServer("IgniteTar")
	eq(pit.model:GetAttribute("ReadyAt"), ready, "hồi chiêu")
end)
test("mưa tên gây sát thương vùng và có hồi chiêu", function()
	fresh(0)
	local inside, outside = enemy("Ram", 0, -20), enemy("Ram", 15, -20)
	Remotes.UseSkill:FireServer("ArrowRain", Vector3.new(0, 0, -78))
	Mock.advance(3.2)
	assert(inside.health < inside.maxHealth) eq(outside.health, outside.maxHealth, "ngoài vùng")
	local hp = inside.health
	Remotes.UseSkill:FireServer("ArrowRain", inside.position)
	Mock.advance(3)
	eq(inside.health, hp, "hồi chiêu")
end)

print("== Trận đấu đầy đủ")
local function playUntilEnd(onBuild, limit)
	local t = 0
	while phase() == "Build" or phase() == "Wave" do
		if onBuild then onBuild() end
		Mock.advance(1)
		t = t + 1
		assert(t < (limit or 3000), "trận không kết thúc, phase " .. phase() .. " đợt " .. State:GetAttribute("Wave"))
	end
	return t
end
test("không phòng thủ: thua", function()
	fresh()
	playUntilEnd()
	eq(phase(), "Lose", "kết quả")
	eq(#CombatAI.Units.Enemy, 0, "địch còn lại")
end)

-- Bot chơi như người mới biết chơi: ưu tiên kinh tế sớm, rải tháp theo các cổng mở, nâng cấp dần.
local function makeBot(stageIndex)
	local dirs = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }
	local plan = { { "House", -6, 5 }, { "House", 5, 5 } }
	local gates = WaveConfig.Stages[stageIndex].gates
	local function at(dir, forward, side) -- ô theo hướng cổng
		local d = dirs[dir]
		return d[1] * forward + d[2] * side, d[2] * forward + d[1] * side
	end
	local function add(typeName, forward, side)
		for _, g in ipairs(gates) do local x, z = at(g, forward, side) table.insert(plan, { typeName, x, z }) end
	end
	local steps = { { "ArrowTower", 7, 2 }, { "ArrowTower", 7, -2 }, { "TarPit", 11, 0 }, { "MageTower", 6, 3 }, { "Barracks", 9, 4 },
		{ "ArrowTower", 8, -4 }, { "MageTower", 6, -3 }, { "TarPit", 12, 0 }, { "ArrowTower", 8, 3 }, { "Wall", 12, 2 }, { "Wall", 12, -2 } }
	for i, s in ipairs(steps) do
		add(s[1], s[2], s[3])
		if i == 3 then table.insert(plan, { "House", -6, -6 }) table.insert(plan, { "House", 5, -6 }) end
	end
	local nextStep, tick = 1, 0
	return function()
		tick = tick + 1
		while plan[nextStep] do
			local s = plan[nextStep]
			local cost = BuildingConfig.Types[s[1]].levels[1].cost
			if Economy.Get(player) < cost then return end
			if not BuildingServer.Place(player, s[1], s[2], s[3], 0) and phase() == "Wave" then break end
			nextStep = nextStep + 1
		end
		if not plan[nextStep] then
			for _, typeName in ipairs({ "House", "MageTower", "ArrowTower", "Barracks", "TarPit" }) do
				for _, b in pairs(BuildingServer.Buildings) do
					if b.type == typeName and b.level < 3 and Economy.Get(player) >= b.config.levels[b.level + 1].cost then
						BuildingServer.Upgrade(player, b.model)
						return
					end
				end
			end
		end
		if phase() == "Wave" and tick % 5 == 0 then
			Remotes.UseSkill:FireServer("IgniteTar")
			local target = CombatAI.Units.Enemy[1]
			if target then Remotes.UseSkill:FireServer("ArrowRain", target.position) end
		end
	end
end
for stageIndex, stage in ipairs(WaveConfig.Stages) do
	test("màn " .. stageIndex .. " thắng được với lối chơi hợp lý", function()
		eq(player:GetAttribute("UnlockedStage"), stageIndex, "màn đã mở")
		fresh(nil, stageIndex)
		local time = playUntilEnd(makeBot(stageIndex))
		print(("       %s ở đợt %d/%d sau %d giây, Nhà Chính %d/%d"):format(phase(), State:GetAttribute("Wave"), #stage.waves, time,
			math.floor(keep:GetAttribute("Health")), keep:GetAttribute("MaxHealth")))
		eq(phase(), "Win", "kết quả")
	end)
end

print("== Lưu tiến trình")
test("đã lưu, tải lại đúng cho người chơi quay lại", function()
	Mock.advance(1)
	local data = Mock.store.player_101
	eq(data.unlockedStage, 3, "màn") eq(data.wins, 3, "thắng") eq(data.bestWaves[3], 10, "đợt") assert(data.kills > 100)
	Mock.store.player_303 = { unlockedStage = 2, bestWaves = { 6 }, kills = 5 }
	local p = Mock.addPlayer("Back", 303)
	Mock.advance(0.5)
	eq(p:GetAttribute("UnlockedStage"), 2, "màn") eq(p:GetAttribute("BestWave1"), 6, "kỷ lục")
	Mock.removePlayer(p)
	Mock.advance(0.5)
end)
test("DataStore lỗi: vẫn chơi được và không ghi đè dữ liệu cũ", function()
	Mock.store.player_404 = { unlockedStage = 3, bestWaves = {}, kills = 9 }
	Mock.storeFails = true
	local p = Mock.addPlayer("Unlucky", 404)
	Mock.advance(5)
	Mock.storeFails = false
	eq(p:GetAttribute("DataUnavailable"), true, "cờ báo")
	Mock.removePlayer(p)
	Mock.advance(1)
	eq(Mock.store.player_404.unlockedStage, 3, "dữ liệu cũ")
end)

print("== Client")
local UIS = game:GetService("UserInputService")
local function input(kind, key, z)
	return { UserInputType = kind or Enum.UserInputType.Keyboard, KeyCode = key or Enum.KeyCode.Unknown, Position = Vector3.new(0, 0, z or 0) }
end
local function press(key) UIS.InputBegan:Fire(input(nil, Enum.KeyCode[key]), false) Mock.advance(0.1, true) end
local function click()
	UIS.InputBegan:Fire(input(Enum.UserInputType.MouseButton1), false)
	UIS.InputEnded:Fire(input(Enum.UserInputType.MouseButton1), false)
	Mock.advance(0.1, true)
end
-- Đưa chuột tới điểm trên mặt đất bằng cách dò ngược từ tia camera.
local function aim(x, z, y)
	local best, bestDistance = nil, math.huge
	for sx = 0, 1280, 8 do for sy = 0, 720, 8 do
		local ray = workspace.CurrentCamera:ViewportPointToRay(sx, sy)
		local t = ((y or 0) - ray.Origin.Y) / ray.Direction.Y
		local p = ray.Origin + ray.Direction * t
		local d = math.abs(p.X - x) + math.abs(p.Z - z)
		if d < bestDistance then best, bestDistance = Vector2.new(sx, sy), d end
	end end
	Mock.mouse = best
end
local gui = game:GetService("StarterGui")
test("mọi LocalScript chạy không lỗi", function()
	for _, s in ipairs(game.StarterPlayer.StarterPlayerScripts:GetChildren()) do Mock.run(s) end
	Mock.run(gui.HUD.HUDController)
	Mock.run(gui.BuildMenu.BuildMenuController)
	Mock.advance(1, true)
	eq(gui.HUD.StageMenu.Visible, true, "menu hiện") eq(gui.BuildMenu.Enabled, false, "thanh xây ẩn")
end)
test("bấm nút chọn màn, bấm phím 1 rồi click để xây tường", function()
	Mock.gui(gui.HUD, "Màn 1").Activated:Fire()
	Mock.advance(0.2, true)
	eq(phase(), "Build", "phase") eq(gui.HUD.StageMenu.Visible, false, "menu ẩn") eq(gui.BuildMenu.Enabled, true, "thanh xây")
	aim(24, 8)
	press("One")
	assert(workspace:FindFirstChild("Ghost"), "không có bóng mờ")
	eq(workspace.Ghost.Highlight.FillColor.G > 0.8, true, "bóng phải xanh")
	click()
	assert(BuildingServer.GetAt(6, 2), "chưa xây được")
	eq(workspace.Ghost.Highlight.FillColor.G < 0.5, true, "bóng phải đỏ trên ô đã xây")
	press("X")
	assert(not workspace:FindFirstChild("Ghost"), "bóng mờ chưa mất")
end)
test("click chọn công trình, nâng cấp và bán bằng nút", function()
	aim(24, 8, 7)
	click()
	local info = gui.BuildMenu.BuildingInfo
	eq(info.Visible, true, "bảng thông tin")
	Mock.gui(info, "Nâng cấp").Activated:Fire()
	Mock.advance(0.1, true)
	eq(BuildingServer.GetAt(6, 2).level, 2, "cấp")
	Mock.gui(info, "Bán").Activated:Fire()
	Mock.advance(0.2, true)
	assert(not BuildingServer.GetAt(6, 2)) eq(info.Visible, false, "bảng ẩn")
end)
test("giữ chuột kéo để xây nhiều ô", function()
	Economy.Set(player, 500)
	press("One")
	aim(24, 24)
	UIS.InputBegan:Fire(input(Enum.UserInputType.MouseButton1), false)
	Mock.advance(0.1, true)
	aim(28, 24) Mock.advance(0.1, true)
	aim(32, 24) Mock.advance(0.1, true)
	UIS.InputEnded:Fire(input(Enum.UserInputType.MouseButton1), false)
	aim(36, 24) Mock.advance(0.1, true)
	eq(count(BuildingServer.Buildings), 3, "số tường")
	press("X")
end)
test("cả trận có render: hoạt ảnh, hiệu ứng, thanh máu, kỹ năng", function()
	Economy.Set(player, 5000)
	for _, b in ipairs({ { "ArrowTower", 2, -8 }, { "MageTower", -2, -8 }, { "Gate", 0, -10 }, { "Barracks", 4, -12 }, { "TarPit", 0, -14 }, { "House", 8, -8 } }) do
		place(b[1], b[2], b[3])
	end
	Mock.gui(gui.HUD, "Gọi đợt").Activated:Fire()
	eq(phase(), "Wave", "phase")
	Mock.advance(8, true)
	press("G") aim(0, -60) click()
	assert(player:GetAttribute("ArrowRainReadyAt") > 0, "chưa dùng được Mưa Tên")
	press("F")
	enemy("Ram", 0, -16) enemy("Warlord", 1, -18)
	Mock.advance(20, true)
	press("V") press("V")
	UIS.InputChanged:Fire(input(Enum.UserInputType.MouseWheel, nil, 1), false)
	Mock.keys[Enum.KeyCode.W] = true
	Mock.advance(1, true)
	Mock.keys[Enum.KeyCode.W] = nil
	UIS.TouchPan:Fire({}, Vector2.new(0, 0), nil, Enum.UserInputState.Begin, false)
	UIS.TouchPan:Fire({}, Vector2.new(30, 10), nil, Enum.UserInputState.Change, false)
	UIS.TouchPinch:Fire({}, 1.2, nil, Enum.UserInputState.Begin, false)
	UIS.TouchPinch:Fire({}, 1.4, nil, Enum.UserInputState.Change, false)
	UIS.TouchTapInWorld:Fire(Vector2.new(640, 300), false)
	Mock.advance(25, true)
end)
test("thua trận: hiện bảng kết quả, hiệu ứng được dọn", function()
	CombatAI.KeepDamaged:Fire(1e9)
	if phase() == "Build" then Remotes.StartWave:FireServer() end
	Mock.advance(6, true)
	eq(phase(), "Lose", "phase") eq(gui.HUD.StageMenu.Visible, true, "menu")
	Mock.advance(8, true)
	eq(#workspace.ClientEffects:GetChildren(), 0, "hiệu ứng sót")
end)
test("đóng server: lưu dữ liệu", function()
	local kills = Mock.store.player_101.kills
	require(SSS.DataManager).AddKill(player)
	Mock.close()
	Mock.advance(2)
	eq(Mock.store.player_101.kills, kills + 1, "số địch đã lưu")
end)

for _, warning in ipairs(Mock.warnings) do print("  warn: " .. warning) end
print(("\n%d đạt, %d lỗi"):format(passed, failed))
if failed > 0 then error("Có test lỗi", 0) end
