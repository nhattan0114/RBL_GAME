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
local UnitConfig = require(RS.Configs.UnitConfig)
local WaveConfig = require(RS.Configs.WaveConfig)
local GridUtil = require(RS.Shared.GridUtil)
local ArmyServer = require(SSS.ArmyServer)
local Buffs = require(SSS.Buffs)
local BuildingServer = require(SSS.BuildingServer)
local CastleServer = require(SSS.CastleServer)
local CombatAI = require(SSS.CombatAI)
local CommanderServer = require(SSS.CommanderServer)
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
local function near(a, b, what) if math.abs(a - b) > 1e-6 then error((what or "") .. ": nhận " .. a .. ", cần " .. b, 2) end end
local function phase() return State:GetAttribute("Phase") end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

-- Về menu rồi bắt đầu trận mới. keepFort: giữ thành gỗ và chỉ huy, mặc định thì dọn trống để test từng phần.
local function fresh(gold, keepFort)
	if phase() == "Build" or phase() == "Wave" then
		CombatAI.KeepDamaged:Fire(1e9)
		if phase() == "Build" then Remotes.StartWave:FireServer() end
		Mock.advance(0.2)
	end
	Remotes.StartGame:FireServer()
	eq(phase(), "Build", "phase sau khi bắt đầu")
	if not keepFort then
		BuildingServer.ClearAll()
		CommanderServer.Clear()
		CombatAI.ClearAll()
	end
	if gold then Economy.Set(player, gold) end
end
local function place(typeName, x, z)
	local ok, result = BuildingServer.Place(player, typeName, x, z, 0)
	assert(ok, typeName .. " tại " .. x .. "," .. z .. ": " .. tostring(result))
	return result
end
local function at(cx, cz) return Vector3.new(cx * 4, 0, cz * 4) end
local function enemy(typeName, cx, cz) return CombatAI.Spawn("Enemy", typeName, at(cx, cz)) end
local function ally(typeName, cx, cz) return CombatAI.Spawn("Ally", typeName, at(cx, cz), { home = at(cx, cz), owner = player }) end
local function wallRing(r, skip)
	for i = -r, r do
		for _, c in ipairs({ { i, -r }, { i, r }, { -r, i }, { r, i } }) do
			if not BuildingServer.GetAt(c[1], c[2]) and not (skip and skip(c[1], c[2])) then place("WoodWall", c[1], c[2]) end
		end
	end
end
local CASTLE_HEALTH = GameConfig.Castle[1].health

print("== Chỉ số theo yêu cầu")
test("lính cơ bản và lính cao cấp gấp 1,75", function()
	local want = { Farmer = { 12, 40 }, Spearman = { 25, 90 }, Swordsman = { 20, 150 }, Archer = { 40, 60 }, Ram = { 50, 400 }, ArmoredRam = { 100, 750 } }
	for name, stats in pairs(want) do
		eq(UnitConfig.Types[name].damage, stats[1], name) eq(UnitConfig.Types[name].health, stats[2], name)
	end
	for _, name in ipairs(UnitConfig.Order) do
		local config = UnitConfig.Types[name]
		eq(config.range, config.ranged and 16 or 2, "tầm " .. name)
		if config.elite then
			local base = UnitConfig.Types[config.base]
			near(config.damage, base.damage * 1.75) near(config.health, base.health * 1.75)
		end
	end
	eq(UnitConfig.Types.Swordsman.blockArrow, 0.6) eq(UnitConfig.Types.Spearman.bonusAgainst.Cavalry, 1.5)
end)
test("công trình và nhà huấn luyện", function()
	local want = { WoodWall = 400, StoneWall = 800, WoodGate = 500, StoneGate = 1000, WoodTower = 300, StoneTower = 600 }
	for name, health in pairs(want) do eq(BuildingConfig.Types[name].levels[1].health, health, name) end
	local function check(typeName, key, rows)
		for _, row in ipairs(rows) do
			local stats = BuildingConfig.GetStats(BuildingConfig.Types[typeName], row[1], row[2])
			near(stats.damageBonus, row[3], typeName .. row[1]) near(stats[key] or 0, row[4], typeName .. row[1] .. key)
		end
	end
	check("ArcherSchool", "attackSpeed", {
		{ 1, nil, 0.2, 0 }, { 2, nil, 0.25, 0 }, { 3, nil, 0.35, 0 },
		{ 4, "Damage", 0.4, 0 }, { 5, "Damage", 0.6, 0 }, { 4, "Speed", 0.4, 0.25 }, { 5, "Speed", 0.4, 0.5 },
	})
	check("InfantrySchool", "healthBonus", {
		{ 1, nil, 0.1, 0.05 }, { 2, nil, 0.15, 0.1 }, { 3, nil, 0.2, 0.25 },
		{ 4, "Attack", 0.3, 0.2 }, { 5, "Attack", 0.4, 0.25 }, { 4, "Defense", 0.2, 0.4 }, { 5, "Defense", 0.25, 0.6 },
	})
end)
test("hồi chiêu chỉ huy: 50/45 giây ở cấp 1, 25/20 giây ở cấp 10", function()
	near(GameConfig.SkillCooldown("Faith", 1), 50) near(GameConfig.SkillCooldown("Blessing", 1), 45)
	near(GameConfig.SkillCooldown("Faith", 2), 47.5)
	near(GameConfig.SkillCooldown("Faith", 10), 25) near(GameConfig.SkillCooldown("Blessing", 10), 20)
	eq(#GameConfig.Commander.costs, 9)
end)
test("50 đêm: đêm 1 có 10 lính, số lính tăng dần, có xe công thành", function()
	eq(WaveConfig.TOTAL_NIGHTS, 50) eq(WaveConfig.SoldierCount(1), 10)
	for night = 1, 50 do
		local list, siege = WaveConfig.Compose(night)
		eq(#list, WaveConfig.SoldierCount(night), "đêm " .. night)
		for _, name in ipairs(list) do assert(UnitConfig.Types[name], name) end
		if night > 1 then assert(#list >= WaveConfig.SoldierCount(night - 1)) end
		eq(#siege > 0, night >= 5, "xe công thành đêm " .. night)
	end
	eq(WaveConfig.SoldierCount(10), 21) eq(WaveConfig.SoldierCount(30), 51) eq(WaveConfig.SoldierCount(50), 86)
	local mode = WaveConfig.GROWTH
	WaveConfig.GROWTH = "Multiply"
	near(WaveConfig.Multiplier(10), 1.25 ^ 9) near(WaveConfig.Multiplier(11) / WaveConfig.Multiplier(10), 1.5)
	eq(WaveConfig.SoldierCount(50), WaveConfig.MAX_SOLDIERS)
	WaveConfig.GROWTH = mode
end)

print("== Khởi động & xây dựng")
test("khởi động ở Menu, có đủ prefab, trại địch và Lâu Đài", function()
	eq(phase(), "Menu", "phase")
	for name in pairs(BuildingConfig.Types) do assert(RS.Assets.Buildings:FindFirstChild(name), name) end
	for _, name in ipairs(UnitConfig.Order) do
		assert(RS.Assets.Units:FindFirstChild("Ally_" .. name), name) assert(RS.Assets.Units:FindFirstChild("Enemy_" .. name), name)
	end
	for i = 1, 4 do assert(workspace.Map.EnemyCamps["Camp" .. i]:FindFirstChild("Tent")) end
	assert(keep:FindFirstChild("Shape"))
end)
test("không xây, không mua lính được ở Menu", function()
	Remotes.PlaceBuilding:FireServer("WoodWall", 5, 5, 0)
	Remotes.BuyUnit:FireServer("Farmer", at(5, 5))
	eq(count(BuildingServer.Buildings), 0, "số công trình") eq(#CombatAI.Units.Ally, 0, "lính")
end)
test("bắt đầu trận: thành gỗ khép kín, 4 cổng, 12 tháp, có chỉ huy; không bán lấy vàng được", function()
	fresh(nil, true)
	eq(Economy.Get(player), GameConfig.START_GOLD, "vàng")
	local types = {}
	for _, b in pairs(BuildingServer.Buildings) do types[b.type] = (types[b.type] or 0) + 1 end
	eq(types.WoodGate, 4, "cổng") eq(types.WoodTower, 12, "tháp") eq(types.WoodWall, 48, "tường")
	for i = -8, 8 do
		for _, c in ipairs({ { i, -8 }, { i, 8 }, { -8, i }, { 8, i } }) do assert(BuildingServer.GetAt(c[1], c[2]), "hở") end
	end
	assert(CommanderServer.Get(player), "chỉ huy")
	assert(BuildingServer.Sell(player, BuildingServer.GetAt(1, -8).model))
	eq(Economy.Get(player), GameConfig.START_GOLD, "bán thành có sẵn")
	local lit = 0 -- đêm đầu chỉ một trại đốt lửa, đúng trại được báo trước
	for i = 1, 4 do
		if workspace.Map.EnemyCamps["Camp" .. i].Ember.Fire.Enabled then
			lit = lit + 1
			eq(State:GetAttribute("NextGates"), GameConfig.GATE_NAMES[i], "trại báo trước")
		end
	end
	eq(lit, 1, "số trại đốt lửa")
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
test("đặt qua Remote: trừ vàng đúng, chặn trùng ô / ngoài vùng / sát Lâu Đài / thiếu vàng / quá số lượng", function()
	fresh(100)
	Remotes.PlaceBuilding:FireServer("WoodWall", 6, 6, 1)
	eq(Economy.Get(player), 92, "vàng")
	eq(#workspace.Buildings:GetChildren(), 1, "model")
	Remotes.PlaceBuilding:FireServer("WoodWall", 6, 6, 0)
	Remotes.PlaceBuilding:FireServer("House", 5, 5, 0)
	Remotes.PlaceBuilding:FireServer("WoodWall", 23, 0, 0)
	Remotes.PlaceBuilding:FireServer("WoodWall", 3, 3, 0)
	Remotes.PlaceBuilding:FireServer("StoneTower", 10, 10, 0)
	eq(Economy.Get(player), 92, "vàng")
	eq(count(BuildingServer.Buildings), 1, "số công trình")
	Economy.Set(player, 9999)
	place("ArcherSchool", 10, 10)
	assert(not BuildingServer.Place(player, "ArcherSchool", 14, 14, 0), "chỉ một trường")
end)
test("đầu vào độc hại bị từ chối, không gây lỗi", function()
	fresh(1000)
	local nan = 0 / 0
	for _, args in ipairs({ { nil }, { "Hack", 5, 5 }, { "WoodWall", nan, 5 }, { "WoodWall", 5.5, 5 }, { "WoodWall", math.huge, 5 }, { "WoodWall", "5", 5 }, { {}, 5, 5 } }) do
		Remotes.PlaceBuilding:FireServer(args[1], args[2], args[3], nan)
	end
	Mock.advance(1.2)
	for _, bad in ipairs({ "x", 5, keep, workspace }) do
		Remotes.UpgradeBuilding:FireServer(bad, bad)
		Remotes.SellBuilding:FireServer(bad)
		Remotes.UseSkill:FireServer(bad)
		Remotes.BuyUnit:FireServer(bad, bad)
		Remotes.BuyUnit:FireServer("Farmer", bad)
		Remotes.MoveUnits:FireServer(bad, at(6, 6))
		Remotes.MoveUnits:FireServer({ bad }, bad, bad)
		Remotes.FaceUnits:FireServer({ bad }, bad)
		Remotes.RallyArmy:FireServer(bad)
		Remotes.DismissUnits:FireServer(bad)
		Mock.advance(1.2)
	end
	Remotes.BuyUnit:FireServer("Ram", at(6, 6))
	Remotes.BuyUnit:FireServer("Commander", at(6, 6))
	Remotes.BuyUnit:FireServer("Farmer", at(99, 0))
	eq(Economy.Get(player), 1000, "vàng")
	eq(count(BuildingServer.Buildings), 0, "số công trình") eq(#CombatAI.Units.Ally, 0, "lính")
	Mock.advance(1.2)
end)
test("giới hạn 40 yêu cầu mỗi giây", function()
	fresh(5000)
	Mock.advance(1.2)
	for i = 0, 59 do Remotes.PlaceBuilding:FireServer("WoodWall", -20 + i % 40, 10 + math.floor(i / 40), 0) end
	eq(count(BuildingServer.Buildings), 40, "số công trình")
	Mock.advance(1.2)
end)
test("nâng gỗ thành đá bằng nút hoặc đặt đè, trả phần chênh lệch; bán hoàn 60% theo máu", function()
	fresh(1000)
	local wall = place("WoodWall", 8, 8)
	assert(BuildingServer.Upgrade(player, wall.model))
	eq(wall.type, "StoneWall") eq(wall.health, 800) eq(Economy.Get(player), 980, "vàng")
	eq(#workspace.Buildings:GetChildren(), 1, "model cũ phải mất")
	assert(not BuildingServer.Upgrade(player, wall.model), "đá là tối đa")
	place("WoodTower", 9, 8)
	eq(place("StoneTower", 9, 8).type, "StoneTower") eq(Economy.Get(player), 820, "vàng")
	local other = Mock.addPlayer("Other", 202)
	assert(not BuildingServer.Sell(other, wall.model))
	BuildingServer.Damage(wall, 400)
	assert(BuildingServer.Sell(player, wall.model))
	eq(Economy.Get(player), 820 + 6, "vàng sau bán") -- 20 * 0.6 * 0.5
	assert(not BuildingServer.GetAt(8, 8))
	Economy.Set(other, 100)
	local _, theirs = BuildingServer.Place(other, "WoodWall", 12, 12, 0)
	Mock.removePlayer(other)
	eq(theirs.owner, nil, "chủ sau khi rời")
	assert(BuildingServer.Sell(player, theirs.model))
end)
test("tường tự nối với ô bên cạnh: hàng thẳng, góc, và thu lại khi ô bên mất", function()
	fresh(9999)
	local function arms(x, z)
		local out = ""
		for _, side in ipairs({ "N", "E", "S", "W" }) do
			if BuildingServer.GetAt(x, z).model:FindFirstChild("Arm" .. side) then out = out .. side end
		end
		return out
	end
	place("WoodWall", 6, 6)
	eq(arms(6, 6), "EW", "đứng một mình")
	place("StoneWall", 6, 7)
	eq(arms(6, 6), "NS") eq(arms(6, 7), "NS")
	place("WoodWall", 7, 6)
	eq(arms(6, 6), "ES", "góc") eq(arms(7, 6), "EW")
	BuildingServer.Sell(player, BuildingServer.GetAt(6, 7).model)
	eq(arms(6, 6), "EW", "ô bên mất")
end)
test("trường huấn luyện: rẽ nhánh ở cấp 4, tăng sát thương / tốc độ / máu cho lính", function()
	fresh(99999)
	local bow, sword = ally("Archer", 6, 6), ally("Swordsman", 7, 6)
	local range, yard = place("ArcherSchool", 10, 10), place("InfantrySchool", -10, 10)
	near(Buffs.UnitDamage("Archer"), 1.2) near(Buffs.UnitDamage("Infantry"), 1.1) near(Buffs.UnitDamage("Cavalry"), 1)
	eq(sword.maxHealth, 158, "máu +5%") -- 157,5 làm tròn
	for _, b in ipairs({ range, yard }) do
		for _ = 1, 2 do assert(BuildingServer.Upgrade(player, b.model)) end
	end
	local gold = Economy.Get(player)
	assert(not BuildingServer.Upgrade(player, range.model), "phải chọn nhánh")
	assert(not BuildingServer.Upgrade(player, range.model, "Hack"))
	eq(Economy.Get(player), gold, "chưa trừ vàng")
	assert(BuildingServer.Upgrade(player, range.model, "Speed"))
	assert(BuildingServer.Upgrade(player, range.model, "Damage"))
	eq(range.branch, "Speed", "không đổi nhánh được") eq(range.level, 5)
	near(Buffs.UnitDamage("Archer"), 1.4) near(Buffs.UnitAttackSpeed("Archer"), 1.5)
	assert(BuildingServer.Upgrade(player, yard.model, "Defense"))
	assert(BuildingServer.Upgrade(player, yard.model))
	eq(sword.maxHealth, 240, "máu +60%") near(sword.health, 240, "giữ tỉ lệ máu") eq(bow.maxHealth, 60)
	assert(not BuildingServer.Upgrade(player, yard.model), "tối đa")
	BuildingServer.Sell(player, yard.model)
	eq(sword.maxHealth, 150, "mất trường thì mất buff")
end)
test("nâng cấp Lâu Đài từ 1 đến 5", function()
	fresh(0)
	Remotes.UpgradeCastle:FireServer()
	eq(CastleServer.Level, 1, "thiếu vàng")
	Economy.Set(player, 99999)
	CastleServer.Damage(500)
	for level = 2, 5 do
		Remotes.UpgradeCastle:FireServer()
		eq(CastleServer.Level, level) eq(keep:GetAttribute("MaxHealth"), GameConfig.Castle[level].health)
		eq(CastleServer.Health, GameConfig.Castle[level].health - 500, "máu")
	end
	local gold = Economy.Get(player)
	Remotes.UpgradeCastle:FireServer()
	eq(CastleServer.Level, 5) eq(Economy.Get(player), gold)
end)

print("== Quân lính")
test("mua từng lính: trừ vàng, giới hạn quân số, khóa lính cao cấp, không đứng trong tường", function()
	fresh(1000)
	Remotes.BuyUnit:FireServer("Spearman", at(6, 6))
	eq(Economy.Get(player), 970, "vàng") eq(player:GetAttribute("ArmyCount"), 1)
	assert(not ArmyServer.Buy(player, "Knight", at(6, 7)), "chưa đủ cấp Lâu Đài")
	place("WoodWall", 9, 9)
	assert(not ArmyServer.Buy(player, "Farmer", at(9, 9)))
	assert(not ArmyServer.Buy(player, "Farmer", at(0, 0)))
	for i = 1, 20 do ArmyServer.Buy(player, "Farmer", at(6 + i % 5, 12)) end
	eq(#CombatAI.Units.Ally, GameConfig.Castle[1].armyCap, "giới hạn")
	Economy.Set(player, 9999)
	CastleServer.Upgrade(player)
	CastleServer.Upgrade(player)
	assert(ArmyServer.Buy(player, "Knight", at(6, 7)))
end)
test("điều quân, tập hợp, giải ngũ; không điều được lính người khác", function()
	fresh(5000)
	local _, unit = ArmyServer.Buy(player, "Swordsman", at(6, 6))
	assert(ArmyServer.Move(player, { unit.model }, at(6, 14)))
	Mock.advance(6)
	assert((unit.position - at(6, 14)).Magnitude < 2, "chưa tới nơi")
	for i = 1, 10 do ArmyServer.Buy(player, i % 2 == 0 and "Archer" or "Farmer", at(i, 6)) end
	assert(ArmyServer.Rally(player, at(0, -12)))
	Mock.advance(20)
	local front, back = 0, 0
	for _, u in ipairs(CombatAI.Units.Ally) do
		assert((u.position - at(0, -12)).Magnitude < 16, "chưa tập hợp: " .. u.type)
		if u.config.ranged then back = math.max(back, -u.home.Z) else front = math.max(front, -u.home.Z) end
	end
	assert(front >= back, "bộ binh phải đứng trước cung thủ")
	local other = Mock.addPlayer("Thief", 203)
	assert(not ArmyServer.Move(other, { unit.model }, at(6, 6)))
	assert(not ArmyServer.Dismiss(other, { unit.model }))
	Mock.removePlayer(other)
	local gold = Economy.Get(player)
	assert(ArmyServer.Dismiss(player, { unit.model }))
	eq(Economy.Get(player), gold + 20) eq(player:GetAttribute("ArmyCount"), 10)
end)
test("lính mới quay mặt về trại đối diện; chọn nhóm: xếp hàng theo hướng kéo, xoay tại chỗ", function()
	fresh(5000)
	local function facing(unit, x, z, what) near(unit.facing.X, x, what) near(unit.facing.Z, z, what) end
	for _, case in ipairs({ { 12, 3, 1, 0 }, { -12, 3, -1, 0 }, { 3, 12, 0, 1 }, { 3, -12, 0, -1 } }) do
		local _, unit = ArmyServer.Buy(player, "Farmer", at(case[1], case[2]))
		Mock.advance(0.3)
		facing(unit, case[3], case[4], "mặc định")
	end
	local _, custom = ArmyServer.Buy(player, "Farmer", at(5, 12), Vector3.new(-3, 0, 0))
	Mock.advance(0.3)
	facing(custom, -1, 0, "hướng người chơi chọn")
	local models = {}
	for _, u in ipairs(CombatAI.Units.Ally) do table.insert(models, u.model) end
	table.insert(models, models[1]) -- gửi trùng không được tính hai lần
	Remotes.MoveUnits:FireServer(models, at(0, -12), Vector3.new(1, 0, 0))
	Mock.advance(16)
	local homes = {}
	for _, u in ipairs(CombatAI.Units.Ally) do
		assert((u.position - u.home).Magnitude < 2.5, "chưa tới nơi")
		facing(u, 1, 0, "hướng đội hình")
		local key = math.floor(u.home.X * 10) .. ":" .. math.floor(u.home.Z * 10)
		assert(not homes[key], "hai lính trùng chỗ") homes[key] = true
	end
	Remotes.FaceUnits:FireServer(models, Vector3.new(0, 0, 5))
	Mock.advance(0.2)
	for _, u in ipairs(CombatAI.Units.Ally) do facing(u, 0, 1, "xoay tại chỗ") end
	Remotes.DismissUnits:FireServer({ models[1], models[2] })
	eq(player:GetAttribute("ArmyCount"), 3, "giải ngũ theo nhóm")
end)
test("nhà dân tăng giới hạn quân, tối đa 10 nhà, mất nhà thì mất phần cộng thêm", function()
	fresh(99999)
	local base = GameConfig.Castle[1].armyCap
	local homes = {}
	for i = 0, 9 do table.insert(homes, place("House", -20 + i * 3, 12)) end
	assert(not BuildingServer.Place(player, "House", 15, 12, 0), "nhà thứ 11")
	eq(ArmyServer.Cap(), base + 10)
	assert(BuildingServer.Upgrade(player, homes[1].model))
	eq(ArmyServer.Cap(), base + 11)
	Mock.advance(0.1)
	eq(State:GetAttribute("ArmyCap"), base + 11, "client nhận được")
	for i = 1, base + 30 do ArmyServer.Buy(player, "Farmer", at(-15 + i % 30, 16 + math.floor(i / 30) * 2)) end
	eq(#CombatAI.Units.Ally, base + 11, "mua tới giới hạn mới")
	BuildingServer.Sell(player, homes[1].model)
	eq(ArmyServer.Cap(), base + 9)
	eq(#CombatAI.Units.Ally, base + 11, "lính đã mua vẫn ở lại")
end)
test("máy bắn đá: trúng cả nhóm, không bắn địch áp sát", function()
	fresh(9999)
	local tower = place("CatapultTower", 0, -8)
	local group = {}
	for i = -1, 1 do table.insert(group, CombatAI.Spawn("Enemy", "Ram", Vector3.new(i * 3, 0, -68))) end -- xe đi chậm, máu nhiều
	Mock.advance(3)
	for _, u in ipairs(group) do assert(u.health < u.maxHealth, "chưa trúng cả nhóm") end
	CombatAI.ClearAll()
	local close = CombatAI.Spawn("Enemy", "Swordsman", tower.position + Vector3.new(0, 0, -7))
	tower.cooldown = 0
	Mock.advance(1)
	eq(close.health, close.maxHealth, "quá gần thì không bắn")
end)
test("khổng lồ: đập đất trúng nhiều lính và tường cùng lúc, có thời gian giơ chùy", function()
	fresh(9999)
	for i = -3, 3 do place("StoneWall", i, -10) end
	local victims = {}
	for i = -1, 1 do table.insert(victims, ally("Knight", i, -12)) end
	enemy("Giant", 0, -14)
	for _ = 1, 60 do
		Mock.advance(0.1)
		if victims[2].health < victims[2].maxHealth then break end
	end
	for _, v in ipairs(victims) do assert(v.health < v.maxHealth, "lính chưa trúng") end
	local walls = 0
	for _, b in pairs(BuildingServer.Buildings) do if b.health < b.maxHealth then walls = walls + 1 end end
	assert(walls >= 3, "tường trúng " .. walls)
	for night = 1, 50 do
		local _, siege = WaveConfig.Compose(night)
		eq(table.find(siege, "Giant") ~= nil, night % 10 == 0, "trùm đêm " .. night)
	end
end)
test("trại địch bốc thăm: 1 trại tới đêm 10, 2 trại tới đêm 20, sau đó 3 trại", function()
	local random, seen = Random.new(5), {}
	for night = 1, 50 do
		local gates = WaveConfig.PickGates(night, random)
		eq(#gates, night <= 10 and 1 or (night <= 20 and 2 or 3), "đêm " .. night)
		for i, gate in ipairs(gates) do
			seen[gate] = true
			assert(gate >= 1 and gate <= 4 and gate ~= gates[i + 1], "trùng trại")
		end
	end
	eq(count(seen), 4, "trại nào cũng phải có lúc xuất quân")
end)
test("tàn quân địch bắn phá từ xa: lính rảnh tự truy kích, xong thì về chỗ", function()
	fresh(9999)
	local guard = ally("Swordsman", 0, 6)
	local archer = enemy("Archer", 0, -25)
	archer.maxHealth, archer.health = 5000, 5000
	Mock.advance(4)
	eq(guard.state, "Idle", "địch ở xa thì đứng gác")
	CombatAI.MopUp = true
	Mock.advance(14)
	assert(archer.health < 5000, "chưa truy kích")
	CombatAI.Damage(archer, 1e6, "Melee")
	CombatAI.MopUp = false
	CombatAI.ReturnHome()
	Mock.advance(16)
	assert((guard.position - guard.home).Magnitude < 2.5, "chưa về chỗ")
end)
test("giáo đánh kỵ binh x1,5; khiên đỡ khoảng 60% tên; khiên khó bị đẩy lùi", function()
	fresh(0)
	local function firstHit(attacker, victim)
		CombatAI.ClearAll()
		ally(attacker, 0, -12)
		local target = CombatAI.Spawn("Enemy", victim, Vector3.new(0, 0, -51))
		target.cooldown = 5 -- để đòn đầu tiên luôn là của quân ta
		local before
		for _ = 1, 60 do
			if target.health < target.maxHealth then break end
			before = target.position.Z
			Mock.advance(1 / 30)
		end
		return target.maxHealth - target.health, before - target.position.Z
	end
	near(firstHit("Spearman", "Cavalry"), 37.5) near(firstHit("Spearman", "Swordsman"), 25)
	local _, pushedShield = firstHit("Cavalry", "Swordsman")
	local _, pushedSpear = firstHit("Cavalry", "Spearman")
	assert(pushedSpear > pushedShield + 1, "đẩy lùi: " .. pushedSpear .. " và " .. pushedShield)
	CombatAI.ClearAll()
	local shield, blocked = enemy("Swordsman", 0, -20), 0
	for _ = 1, 2000 do
		local before = shield.health
		CombatAI.Damage(shield, 0.01, "Arrow")
		if shield.health == before then blocked = blocked + 1 end
	end
	assert(blocked > 1100 and blocked < 1300, "tỉ lệ đỡ " .. blocked / 2000)
	local before = shield.health
	CombatAI.Damage(shield, 1, "Melee")
	near(shield.health, before - 1, "khiên không đỡ cận chiến")
end)
test("chỉ huy: Đức Tin, Ban Phước trong phạm vi 6, hồi chiêu, 10 cấp, hồi sinh", function()
	fresh(nil, true)
	local commander = CommanderServer.Get(player)
	local close, far = ally("Swordsman", 2, -5), ally("Swordsman", 2, 6)
	close.position = commander.position + Vector3.new(11, 0, 0)
	close.health, far.health = 50, 50
	Remotes.UseSkill:FireServer("Blessing")
	near(close.health, 95) near(far.health, 50)
	Remotes.UseSkill:FireServer("Faith")
	near(Buffs.UnitDamage("Infantry"), 1.3) near(Buffs.UnitAttackSpeed("Archer"), 1.1)
	near(Buffs.TowerDamage(), 1.3) near(Buffs.TowerAttackSpeed(), 1.1)
	assert(not CommanderServer.UseSkill(player, "Faith"), "đang hồi")
	Mock.advance(GameConfig.Skills.Faith.duration + 0.5)
	near(Buffs.UnitDamage("Infantry"), 1)
	Mock.advance(35)
	assert(CommanderServer.UseSkill(player, "Faith"), "hết 50 giây phải dùng được")
	Economy.Set(player, 99999)
	for _ = 1, 12 do Remotes.UpgradeCommander:FireServer() end
	eq(player:GetAttribute("CommanderLevel"), 10)
	CombatAI.Damage(commander, 1e9, "Melee")
	assert(not CommanderServer.UseSkill(player, "Blessing"), "đã ngã")
	Mock.advance(GameConfig.Commander.respawnTime + 0.5)
	assert(CommanderServer.Get(player), "phải hồi sinh")
end)

print("== AI")
test("đường trống: địch đi tới và đánh Lâu Đài", function()
	fresh(0)
	enemy("Farmer", 0, -15)
	Mock.advance(8)
	assert(CastleServer.Health < CASTLE_HEALTH, "Lâu Đài chưa mất máu")
end)
test("tường có khe hở: địch đi vòng qua khe, không phá tường", function()
	fresh(9999)
	wallRing(8, function(x, z) return x == 0 and z == 8 end) -- khe ở phía Nam, địch tới từ Bắc
	local unit = enemy("Farmer", 0, -20)
	local crossedGap, calls = false, Mock.pathCalls
	for _ = 1, 400 do
		Mock.advance(0.1)
		local x, z = GridUtil.ToCell(unit.position.X, unit.position.Z)
		if x == 0 and z == 8 then crossedGap = true end
	end
	assert(Mock.pathCalls > calls, "phải dùng PathfindingService")
	assert(crossedGap, "không đi qua khe")
	for _, b in pairs(BuildingServer.Buildings) do eq(b.health, b.maxHealth, "máu tường") end
	assert(CastleServer.Health < CASTLE_HEALTH, "chưa tới Lâu Đài")
end)
test("bị bịt kín: địch phá tường trên hướng đi rồi đi tiếp", function()
	fresh(9999)
	wallRing(8)
	local unit = enemy("Swordsman", 0, -20)
	Mock.advance(10)
	assert(GridUtil.DistanceToKeep(unit.position) > 15, "địch xuyên tường")
	Mock.advance(40)
	eq(count(BuildingServer.Buildings), 63, "chỉ một ô tường vỡ")
	assert(CastleServer.Health < CASTLE_HEALTH, "không đi tiếp tới Lâu Đài")
end)
test("không đơn vị nào đứng trong ô bị chặn, kể cả khi bị đẩy lùi", function()
	fresh(9999)
	for i = -12, 12 do if i ~= 9 then place("WoodWall", i, -10) end end
	for i = -12, 12 do if i ~= -9 then place("WoodWall", i, -14) end end
	for i = 1, 15 do enemy(i % 3 == 0 and "Cavalry" or "Farmer", (i % 5) - 2, -24 - i % 3) end
	for i = 1, 8 do ally("Cavalry", i - 4, -12) end
	for _ = 1, 300 do
		Mock.advance(0.1)
		for team, list in pairs(CombatAI.Units) do
			for _, unit in ipairs(list) do
				local x, z = GridUtil.ToCell(unit.position.X, unit.position.Z)
				assert(not BuildingServer.GetBlocker(x, z, team), team .. " đứng trong tường")
			end
		end
	end
end)
test("cổng: lính ta đi qua, địch phải phá", function()
	fresh(9999)
	wallRing(8, function(x, z) return x == 0 and z == -8 end)
	local gate = place("WoodGate", 0, -8)
	local unit = CombatAI.Spawn("Ally", "Swordsman", Vector3.new(0, 0, -18), { home = Vector3.new(0, 0, -44) })
	Mock.advance(8)
	assert(unit.position.Z < -36, "lính không qua được cổng, z=" .. unit.position.Z)
	eq(gate.health, gate.maxHealth, "máu cổng")
	CombatAI.ClearAll()
	enemy("Farmer", 0, -14)
	Mock.advance(8)
	assert(gate.health < gate.maxHealth, "địch không đánh cổng")
	assert(not gate.destroyed)
end)
test("xe công thành bỏ qua lính, đi thẳng, gây đúng 50 / 100 sát thương công trình", function()
	fresh(9999)
	for _, case in ipairs({ { "Ram", 50 }, { "ArmoredRam", 100 } }) do
		CombatAI.ClearAll()
		BuildingServer.ClearAll()
		local wall = place("StoneWall", 0, -8)
		enemy(case[1], 0, -11)
		Mock.advance(4)
		local lost = wall.maxHealth - wall.health
		assert(lost > 0 and lost % case[2] == 0, case[1] .. " gây " .. lost)
	end
end)
test("cung thủ: địch bắn công trình trong tầm, ta bắn qua tường", function()
	fresh(9999)
	local house = place("House", 0, -10)
	enemy("Archer", 0, -15)
	Mock.advance(5)
	assert(house.health < house.maxHealth)
	CombatAI.ClearAll()
	BuildingServer.ClearAll()
	wallRing(8)
	ally("Archer", 0, -6)
	local target = enemy("Spearman", 0, -13)
	Mock.advance(2)
	assert(target.health < target.maxHealth, "không bắn qua tường")
end)
test("tháp cung hạ địch, có vàng thưởng", function()
	fresh(9999)
	place("StoneTower", 0, -8)
	enemy("Farmer", 0, -14)
	local gold = Economy.Get(player)
	Mock.advance(4)
	eq(#CombatAI.Units.Enemy, 0, "địch còn lại")
	assert(Economy.Get(player) > gold, "vàng thưởng")
end)
test("thưởng sáng có trần, vàng hạ địch giảm dần từ đêm 20", function()
	eq(WaveConfig.Reward(1), 80) eq(WaveConfig.Reward(10), 170) eq(WaveConfig.Reward(50), 170)
	eq(WaveConfig.Bounty(50, 1), 50) eq(WaveConfig.Bounty(50, 20), 50)
	eq(WaveConfig.Bounty(50, 35), 26) eq(WaveConfig.Bounty(50, 50), 3)
	eq(WaveConfig.Bounty(4, 50), 1, "tối thiểu 1 vàng")
end)
test("nhà dân sinh vàng", function()
	fresh(80)
	place("House", 10, 10)
	Mock.advance(20.5)
	eq(Economy.Get(player), 12, "vàng")
end)

print("== Trận đấu đầy đủ")
test("thành có sẵn chịu được đêm đầu; sáng ra được hồi phục và nhận thưởng", function()
	fresh(nil, true)
	Remotes.StartWave:FireServer()
	local weather = State:GetAttribute("Weather")
	assert(weather == "Clear" or weather == "Storm" or weather == "Fog", "thời tiết đêm")
	while phase() == "Wave" do Mock.advance(1) end
	eq(phase(), "Build") eq(State:GetAttribute("Night"), 1) eq(player:GetAttribute("BestNight"), 1)
	for _, b in pairs(BuildingServer.Buildings) do eq(b.health, b.maxHealth, "sửa chữa") end
	assert(Economy.Get(player) > GameConfig.START_GOLD + WaveConfig.Reward(1), "thưởng")
end)
test("lính sống sót ở lại sau đêm, được hồi máu, về đúng chỗ và hướng cũ", function()
	fresh(5000, true)
	local squad = {}
	for i = 1, 8 do
		local _, unit = ArmyServer.Buy(player, "Swordsman", at(i - 4, 5), Vector3.new(1, 0, 0))
		table.insert(squad, unit)
	end
	Remotes.StartWave:FireServer()
	while phase() == "Wave" do Mock.advance(1) end
	Mock.advance(12)
	for _, u in ipairs(squad) do
		assert(u.alive and u.model.Parent, "lính bị mất")
		eq(u.health, u.maxHealth, "hồi máu")
		assert((u.position - u.home).Magnitude < 2.5, "chưa về chỗ")
		near(u.facing.X, 1, "hướng gác")
	end
end)

local function playUntilEnd(onSecond, limit)
	local t = 0
	while phase() == "Build" or phase() == "Wave" do
		if onSecond then onSecond() end
		Mock.advance(1)
		t = t + 1
		assert(t < (limit or 9000), "trận không kết thúc, phase " .. phase() .. " đêm " .. State:GetAttribute("Night"))
	end
	return t
end
test("bỏ mặc không phòng thủ: thua", function()
	fresh(nil, true)
	playUntilEnd(function() if phase() == "Build" then Remotes.StartWave:FireServer() end end)
	print("       thua ở đêm " .. State:GetAttribute("Night"))
	eq(phase(), "Lose", "kết quả") eq(#CombatAI.Units.Enemy, 0, "địch còn lại")
end)

-- Bot chơi như người chơi bình thường: kinh tế sớm, lính cung kèm khiên giáo, nâng cấp dần, xây lại chỗ vỡ.
local function makeBot()
	local fort = {}
	local branch = { ArcherSchool = "Damage", InfantrySchool = "Defense" }
	for _, b in pairs(BuildingServer.Buildings) do table.insert(fort, { b.type, b.cells[1].x, b.cells[1].z }) end
	local houses = { { -7, 4 }, { 6, 4 }, { -7, -6 }, { 6, -6 }, { -7, 6 }, { 6, 6 }, { -4, 6 }, { 3, 6 }, { -4, -7 }, { 3, -7 } }
	-- Các trại xuất quân đêm tới, đọc từ thông tin game báo cho người chơi.
	local function activeGates()
		local list, names = {}, State:GetAttribute("NextGates")
		for index, name in ipairs(GameConfig.GATE_NAMES) do if names:find(name, 1, true) then table.insert(list, index) end end
		return list
	end
	-- Ngày nào cũng chia quân ra trước các trại sắp đánh, như người chơi kéo khung rồi bấm chuột phải.
	local function redeploy()
		local gates, groups = activeGates(), {}
		local index = { 0, 0 }
		for _, u in ipairs(CombatAI.Units.Ally) do
			if u.config.cost then
				local kind = u.config.ranged and 1 or 2
				index[kind] = index[kind] + 1
				local gate = gates[index[kind] % #gates + 1]
				groups[gate] = groups[gate] or { {}, {} }
				table.insert(groups[gate][kind], u.model)
			end
		end
		for gate, group in pairs(groups) do
			local cell = GameConfig.SPAWN_CELLS[gate]
			for kind, models in ipairs(group) do
				local depth = kind == 1 and 21 or 27
				if #models > 0 then ArmyServer.Move(player, models, Vector3.new(cell.x / 29 * depth, 0, cell.z / 29 * depth)) end
			end
		end
	end
	local recruits, lastNight = 0, -1
	local lowest, seconds = math.huge, 0 -- máu Lâu Đài thấp nhất và độ dài đêm vừa qua
	local function gold() return Economy.Get(player) end
	local function soldiers() return player:GetAttribute("ArmyCount") or 0 end
	local function countType(typeName)
		local n = 0
		for _, b in pairs(BuildingServer.Buildings) do if b.type == typeName then n = n + 1 end end
		return n
	end
	local function recruit()
		local elite = CastleServer.Level >= GameConfig.ELITE_CASTLE_LEVEL
		local names = elite and { "RoyalArcher", "RoyalArcher", "Knight", "Halberdier" } or { "Archer", "Archer", "Swordsman", "Spearman" }
		local gates = activeGates()
		local cell = GameConfig.SPAWN_CELLS[gates[recruits % #gates + 1]]
		local name = names[math.floor(recruits / #gates) % 4 + 1]
		-- Chưa có Lâu Đài cấp 4 thì chỉ giữ quân vừa phải để dành tiền nâng thành.
		local limit = math.min(ArmyServer.Cap(), CastleServer.Level < 4 and CastleServer.Stats().armyCap or math.huge)
		if soldiers() >= limit or gold() < UnitConfig.Types[name].cost then return false end
		local dx, dz = cell.x / 29, cell.z / 29
		local side = (math.floor(recruits / 4) % 7 - 3) * 3.5
		local depth = UnitConfig.Types[name].ranged and 21 or 26
		recruits = recruits + 1
		return (ArmyServer.Buy(player, name, Vector3.new(dx * depth + dz * side, 0, dz * depth + dx * side)))
	end
	local function invest(night)
		if night >= 2 and countType("ArcherSchool") == 0 then BuildingServer.Place(player, "ArcherSchool", -7, 1, 0) end
		if night >= 4 and countType("InfantrySchool") == 0 then BuildingServer.Place(player, "InfantrySchool", 6, 1, 0) end
		for _, typeName in ipairs({ "House", "ArcherSchool", "InfantrySchool", "CatapultTower" }) do
			for _, b in pairs(BuildingServer.Buildings) do
				local stats = b.type == typeName and BuildingConfig.GetStats(b.config, b.level + 1, b.branch or branch[typeName])
				if stats and stats.cost < gold() * 0.7 then BuildingServer.Upgrade(player, b.model, branch[typeName]) end
			end
		end
		while recruit() do end
		for _, spot in ipairs(fort) do
			local b = BuildingServer.GetAt(spot[2], spot[3])
			if b and b.config.upgradesTo and gold() > 250 and night >= 5 and BuildingServer.Upgrade(player, b.model) then spot[1] = b.type end
		end
		if night >= 9 and countType("CatapultTower") < 4 and gold() > 450 then
			for _, spot in ipairs({ { -1, -6 }, { -1, 5 }, { 5, -1 }, { -6, -1 } }) do
				if gold() > 450 then BuildingServer.Place(player, "CatapultTower", spot[1], spot[2], 0) end
			end
		end
		if night >= 8 and gold() > 700 then -- vàng dư thì thêm một vòng tháp đá phía trong tường
			for offset = -6, 6, 2 do
				for _, c in ipairs({ { offset, -7 }, { offset, 7 }, { 7, offset }, { -7, offset } }) do
					if offset ~= 0 and gold() > 500 then BuildingServer.Place(player, "StoneTower", c[1], c[2], 0) end
				end
			end
		end
		local level = player:GetAttribute("CommanderLevel")
		if night >= 6 and (GameConfig.Commander.costs[level] or 1e9) < gold() * 0.5 then Remotes.UpgradeCommander:FireServer() end
		if CastleServer.Level >= GameConfig.ELITE_CASTLE_LEVEL and gold() > 400 then -- thay dần lính cơ bản bằng lính cao cấp
			for _, u in ipairs(CombatAI.Units.Ally) do
				if u.config.cost and not u.config.elite then
					ArmyServer.Dismiss(player, { u.model })
					recruit()
					break
				end
			end
		end
	end
	local function rebuild()
		for _, spot in ipairs(fort) do
			if not BuildingServer.GetAt(spot[2], spot[3]) then BuildingServer.Place(player, spot[1], spot[2], spot[3], 0) end
		end
	end
	local function buildStep(night)
		rebuild()
		if soldiers() < math.min(ArmyServer.Cap(), 5 + night) then recruit() end
		if countType("House") < math.min(10, 2 + night) then
			for _, h in ipairs(houses) do
				if not BuildingServer.GetAt(h[1], h[2]) and BuildingServer.Place(player, "House", h[1], h[2], 0) then break end
			end
		end
		local castleNight = ({ 3, 7, 14, 22 })[CastleServer.Level]
		local saving = castleNight and night >= castleNight
		if saving then CastleServer.Upgrade(player) end
		if not saving or CastleServer.Level >= 4 and night < 30 and gold() > 1200 then invest(night) end
	end
	return function()
		if phase() == "Wave" then
			lowest, seconds = math.min(lowest, CastleServer.Health), seconds + 1
			if gold() > 300 then recruit() end -- tuyển bù lính đã ngã ngay trong đêm
			if gold() > 1000 and seconds % 5 == 0 then rebuild() end -- xây lại chỗ tường vỡ
			if #CombatAI.Units.Enemy > 5 then Remotes.UseSkill:FireServer("Faith") end
			local commander = CommanderServer.Get(player)
			if commander and commander.health < commander.maxHealth * 0.6 then Remotes.UseSkill:FireServer("Blessing") end
			return
		end
		local night = State:GetAttribute("Night")
		if VERBOSE and night ~= lastNight then
			print(("       sau đêm %d: vàng %d, lính %d, Lâu Đài cấp %d máu thấp nhất %d, chỉ huy %d, công trình %d, đêm dài %ds"):format(night, gold(), soldiers(),
				CastleServer.Level, math.floor(math.min(lowest, 1e6)), player:GetAttribute("CommanderLevel"), count(BuildingServer.Buildings), seconds))
			lowest, seconds = math.huge, 0
		end
		if night ~= lastNight then redeploy() end
		lastNight = night
		for _ = 1, 12 do -- vài quyết định mỗi giây
			local before = gold()
			buildStep(night)
			if gold() == before then break end
		end
	end
end
test("thắng được đủ 50 đêm với lối chơi hợp lý", function()
	Mock.reseed(12345)
	fresh(nil, true)
	local wins = player:GetAttribute("Wins")
	local time = playUntilEnd(makeBot())
	print(("       %s ở đêm %d/50 sau %d phút, Lâu Đài %d/%d"):format(phase(), State:GetAttribute("Night"), math.floor(time / 60),
		math.floor(CastleServer.Health), keep:GetAttribute("MaxHealth")))
	eq(phase(), "Win", "kết quả") eq(State:GetAttribute("Night"), 50) eq(player:GetAttribute("Wins"), wins + 1)
end)

print("== Lưu thành tích")
test("đã lưu, tải lại đúng cho người chơi quay lại", function()
	Mock.advance(1)
	local data = Mock.store.player_101
	eq(data.bestNight, player:GetAttribute("BestNight"), "đêm") assert(data.kills > 10)
	Mock.store.player_303 = { bestNight = 12, wins = 2, kills = 5 }
	local p = Mock.addPlayer("Back", 303)
	Mock.advance(0.5)
	eq(p:GetAttribute("BestNight"), 12, "kỷ lục") eq(p:GetAttribute("Wins"), 2)
	Mock.removePlayer(p)
	Mock.advance(0.5)
end)
test("DataStore lỗi: vẫn chơi được và không ghi đè dữ liệu cũ", function()
	Mock.store.player_404 = { bestNight = 30, kills = 9 }
	Mock.storeFails = true
	local p = Mock.addPlayer("Unlucky", 404)
	Mock.advance(5)
	Mock.storeFails = false
	eq(p:GetAttribute("DataUnavailable"), true, "cờ báo")
	Mock.removePlayer(p)
	Mock.advance(1)
	eq(Mock.store.player_404.bestNight, 30, "dữ liệu cũ")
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
-- Đưa chuột tới điểm (x, y, z) bằng cách dò ngược từ tia camera.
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
	eq(gui.HUD.StartMenu.Visible, true, "menu hiện") eq(gui.BuildMenu.Enabled, false, "cửa hàng ẩn")
end)
test("bấm Chơi, phím 1 rồi click để xây tường, phím 2 đặt đè tường đá", function()
	Mock.gui(gui.HUD, "Play").Activated:Fire()
	Mock.advance(0.2, true)
	eq(phase(), "Build", "phase") eq(gui.HUD.StartMenu.Visible, false, "menu ẩn") eq(gui.BuildMenu.Enabled, true, "cửa hàng")
	BuildingServer.ClearAll()
	Economy.Set(player, 320)
	aim(24, 8)
	press("One")
	assert(workspace:FindFirstChild("Ghost"), "không có bóng mờ")
	eq(workspace.Ghost.Highlight.FillColor.G > 0.8, true, "bóng phải xanh")
	click()
	eq(BuildingServer.GetAt(6, 2).type, "WoodWall", "xây")
	eq(workspace.Ghost.Highlight.FillColor.G < 0.5, true, "bóng phải đỏ trên ô đã xây")
	press("Two")
	eq(workspace.Ghost.Highlight.FillColor.G > 0.8, true, "tường đá đặt đè được")
	click()
	eq(BuildingServer.GetAt(6, 2).type, "StoneWall", "đặt đè")
	press("X")
	assert(not workspace:FindFirstChild("Ghost"), "bóng mờ chưa mất")
end)
test("chọn tháp gỗ, nâng thành đá bằng nút (vẫn giữ lựa chọn), rồi bán", function()
	Economy.Set(player, 500)
	place("WoodTower", 6, 4)
	aim(24, 16, 8)
	click()
	local info = gui.BuildMenu.SelectionInfo
	eq(info.Visible, true, "bảng thông tin")
	Mock.gui(info, "Nâng thành").Activated:Fire()
	Mock.advance(0.1, true)
	eq(BuildingServer.GetAt(6, 4).type, "StoneTower") eq(info.Visible, true, "vẫn đang chọn")
	Mock.gui(info, "Bán").Activated:Fire()
	Mock.advance(0.2, true)
	assert(not BuildingServer.GetAt(6, 4)) eq(info.Visible, false, "bảng ẩn")
end)
test("trường cung thủ hiện hai nút nhánh trước khi lên cấp 4", function()
	Economy.Set(player, 9999)
	local school = place("ArcherSchool", 6, 6)
	BuildingServer.Upgrade(player, school.model)
	BuildingServer.Upgrade(player, school.model)
	aim(26, 26, 2)
	click()
	local info = gui.BuildMenu.SelectionInfo
	Mock.gui(info, "Nhánh Sát thương")
	Mock.gui(info, "Nhánh Tấn công nhanh").Activated:Fire()
	Mock.advance(0.1, true)
	eq(school.branch, "Speed") eq(school.level, 4)
	press("X")
	BuildingServer.Sell(player, school.model)
end)
test("sang thẻ quân lính, mua cung thủ, di chuyển lính, điều chỉ huy, tập hợp", function()
	press("B")
	press("Four")
	aim(40, 40)
	Mock.advance(0.1, true)
	assert(workspace:FindFirstChild("Ghost"), "bóng lính")
	click()
	press("X")
	eq(player:GetAttribute("ArmyCount"), 1, "đã mua")
	local unit
	for _, u in ipairs(CombatAI.Units.Ally) do if u.type == "Archer" then unit = u end end
	aim(unit.position.X, unit.position.Z, 2.5)
	click()
	local info = gui.BuildMenu.SelectionInfo
	eq(info.Visible, true, "thông tin lính")
	Mock.gui(info, "Di chuyển").Activated:Fire()
	Mock.advance(0.1, true)
	aim(40, 30)
	click()
	Mock.advance(5, true)
	assert(math.abs(unit.position.Z - 30) < 4, "lính chưa tới, z=" .. unit.position.Z)
	-- Kéo khung quanh lính rồi bấm chuột phải, kéo sang phải để lính nhìn về phía Đông.
	press("X")
	eq(info.Visible, false, "bỏ chọn")
	local from, to = Mock.mouse, nil
	aim(unit.position.X - 14, unit.position.Z - 10) from = Mock.mouse
	aim(unit.position.X + 14, unit.position.Z + 10) to = Mock.mouse
	Mock.mouse = from
	UIS.InputBegan:Fire(input(Enum.UserInputType.MouseButton1), false)
	Mock.mouse = to
	Mock.advance(0.1, true)
	eq(player.PlayerGui.SelectionBox.Enabled, true, "khung kéo")
	UIS.InputEnded:Fire(input(Enum.UserInputType.MouseButton1), false)
	Mock.advance(0.1, true)
	eq(player.PlayerGui.SelectionBox.Enabled, false, "khung kéo tắt")
	eq(info.Visible, true, "đã chọn bằng khung") assert(workspace:FindFirstChild("SquadRing"), "vòng dưới chân")
	aim(30, 40)
	UIS.InputBegan:Fire(input(Enum.UserInputType.MouseButton2), false)
	aim(44, 40)
	Mock.advance(0.1, true)
	assert(workspace:FindFirstChild("FacingArrow"), "mũi tên hướng")
	UIS.InputEnded:Fire(input(Enum.UserInputType.MouseButton2), false)
	Mock.advance(5, true)
	assert(math.abs(unit.position.X - 30) < 4 and unit.facing.X > 0.95, "điều quân bằng chuột phải")
	assert(not workspace:FindFirstChild("FacingArrow"), "mũi tên phải ẩn")
	press("R")
	Mock.advance(0.3, true)
	assert(unit.facing.X < 0.9 and unit.facing.Z > 0.5, "phím R xoay 45 độ")
	press("X")
	press("C")
	aim(20, -20)
	click()
	assert(math.abs(CommanderServer.Get(player).home.X - 20) < 4, "chỉ huy")
	press("T")
	aim(0, -40)
	click()
	assert(unit.home.Z < -30, "tập hợp")
	press("B")
end)
test("giữ chuột kéo để xây nhiều ô", function()
	BuildingServer.ClearAll()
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
test("cả đêm có render: hoạt ảnh, hiệu ứng, thanh máu, kỹ năng, thời tiết", function()
	Economy.Set(player, 9999)
	for _, b in ipairs({ { "WoodTower", 2, -8 }, { "StoneTower", -2, -8 }, { "StoneGate", 0, -10 }, { "WoodGate", 4, -10 }, { "House", 8, -8 }, { "InfantrySchool", 12, 4 } }) do
		place(b[1], b[2], b[3])
	end
	Mock.gui(gui.HUD, "UpgradeCastle").Activated:Fire()
	Mock.gui(gui.HUD, "UpgradeCastle").Activated:Fire()
	eq(CastleServer.Level, 3, "nâng Lâu Đài bằng nút")
	for i, name in ipairs(UnitConfig.Order) do assert(ArmyServer.Buy(player, name, at(i - 5, -13))) end
	Mock.gui(gui.HUD, "Gọi đêm").Activated:Fire()
	eq(phase(), "Wave", "phase")
	for i, name in ipairs(UnitConfig.Order) do enemy(name, i - 5, -20) end
	enemy("Ram", 0, -18)
	enemy("ArmoredRam", 1, -19)
	enemy("Giant", 3, -19)
	place("CatapultTower", -6, -8)
	Mock.advance(4, true)
	press("G")
	press("F")
	assert(player:GetAttribute("FaithReadyAt") > 0 and player:GetAttribute("BlessingReadyAt") > 0, "kỹ năng")
	for _, weather in ipairs({ "Storm", "Fog", "Cloudy", "Sunny", "Storm" }) do
		State:SetAttribute("Weather", weather)
		Mock.advance(2, true)
		eq(workspace:FindFirstChild("Rain") ~= nil, weather == "Storm", "mưa khi " .. weather)
	end
	local drop = workspace.Rain.Drop
	local before = drop.CFrame.Position
	Mock.advance(0.1, true)
	assert((drop.CFrame.Position - before).Magnitude > 1, "giọt mưa phải rơi")
	Mock.advance(6, true)
	press("V")
	press("V")
	UIS.InputChanged:Fire(input(Enum.UserInputType.MouseWheel, nil, 1), false)
	Mock.keys[Enum.KeyCode.W] = true
	Mock.advance(1, true)
	Mock.keys[Enum.KeyCode.W] = nil
	UIS.TouchPan:Fire({}, Vector2.new(0, 0), nil, Enum.UserInputState.Begin, false)
	UIS.TouchPan:Fire({}, Vector2.new(30, 10), nil, Enum.UserInputState.Change, false)
	UIS.TouchPinch:Fire({}, 1.2, nil, Enum.UserInputState.Begin, false)
	UIS.TouchPinch:Fire({}, 1.4, nil, Enum.UserInputState.Change, false)
	UIS.TouchTapInWorld:Fire(Vector2.new(640, 300), false)
	Mock.advance(10, true)
end)
test("thua trận: hiện bảng kết quả, hiệu ứng được dọn", function()
	CombatAI.KeepDamaged:Fire(1e9)
	if phase() == "Build" then Remotes.StartWave:FireServer() end
	Mock.advance(6, true)
	eq(phase(), "Lose", "phase") eq(gui.HUD.StartMenu.Visible, true, "menu")
	Mock.advance(16, true)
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
