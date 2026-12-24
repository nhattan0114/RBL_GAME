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
	eq(WaveConfig.SoldierCount(10), 22) eq(WaveConfig.SoldierCount(30), 57) eq(WaveConfig.SoldierCount(50), 104)
	near(WaveConfig.Strength(1), 1) near(WaveConfig.Strength(50), WaveConfig.Multiplier(50) * 1.2)
	for night = 1, 50 do
		eq(table.find(WaveConfig.Compose(night), "Mage") ~= nil, night >= WaveConfig.MAGE_NIGHT, "pháp sư đêm " .. night)
	end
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
	local core = RS.Assets.Buildings.WoodWall.Deck.Size
	eq(core.X, 5, "tường gỗ rộng 5") eq(core.Z, 5, "tường gỗ dày 5")
	core = RS.Assets.Buildings.StoneWall.Core.Size
	eq(core.X, 5, "tường đá rộng 5") eq(core.Z, 5, "tường đá dày 5")
	local function rails(x, z) -- lan can chỉ còn ở phía hở
		local out = ""
		for _, side in ipairs({ "N", "E", "S", "W" }) do
			if BuildingServer.GetAt(x, z).model:FindFirstChild("Rail" .. side) then out = out .. side end
		end
		return out
	end
	place("WoodWall", 6, 6)
	eq(rails(6, 6), "NESW", "đứng một mình")
	place("StoneWall", 6, 7)
	eq(rails(6, 6), "NEW") eq(rails(6, 7), "ESW")
	place("WoodWall", 7, 6)
	eq(rails(6, 6), "NW", "góc") eq(rails(7, 6), "NES")
	BuildingServer.Sell(player, BuildingServer.GetAt(6, 7).model)
	eq(rails(6, 6), "NSW", "ô bên mất")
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

print("== Anh hùng và pháp sư")
test("chỉ số theo tài liệu: Gonbal 2000/150, Bát Vòng Pháp Sư 1200/30, Logard 3000/80", function()
	local p, a = UnitConfig.Types.Paladin, UnitConfig.Types.Archmage
	eq(p.health, 2000) eq(p.damage, 150) eq(a.health, 1200) eq(a.damage, 30)
	eq(p.aura.radius, 8) near(p.aura.damage, 0.2) near(p.aura.reduction, 0.15) eq(a.aura.radius, 10)
	eq(GameConfig.Skills.HolyAura.radius, 20) eq(GameConfig.Skills.HolyAura.duration, 2)
	for _, name in ipairs(UnitConfig.HeroOrder) do
		assert(RS.Assets.Units:FindFirstChild("Ally_" .. name), name)
		assert(not RS.Assets.Units:FindFirstChild("Enemy_" .. name), "địch không có anh hùng")
	end
end)
test("mua anh hùng: mỗi người một, không tính quân số, chết thì mua lại được, giải ngũ hoàn vàng", function()
	fresh(5000)
	for i = 1, GameConfig.Castle[1].armyCap do assert(ArmyServer.Buy(player, "Farmer", at(i - 8, 12))) end
	assert(ArmyServer.Buy(player, "Paladin", at(6, 6)), "đủ quân vẫn mua được anh hùng")
	eq(player:GetAttribute("ArmyCount"), GameConfig.Castle[1].armyCap) eq(player:GetAttribute("HasPaladin"), true)
	local gold = Economy.Get(player)
	assert(not ArmyServer.Buy(player, "Paladin", at(8, 6)), "không mua trùng")
	eq(Economy.Get(player), gold, "không trừ vàng")
	CombatAI.Damage(CombatAI.FindOwned(player, "Paladin"), 1e6, "Melee")
	eq(player:GetAttribute("HasPaladin"), false)
	local _, hero = ArmyServer.Buy(player, "Paladin", at(6, 6))
	gold = Economy.Get(player)
	assert(ArmyServer.Dismiss(player, { hero.model }))
	eq(Economy.Get(player), gold + 150) eq(player:GetAttribute("HasPaladin"), false)
end)
test("hào quang Gonbal: trong phạm vi 8 giảm 15% sát thương nhận, tăng 20% sát thương, không cộng dồn", function()
	fresh(0)
	local hero = ally("Paladin", 0, -12)
	local close = CombatAI.Spawn("Ally", "Swordsman", hero.position + Vector3.new(15, 0, 0), { home = hero.position + Vector3.new(15, 0, 0) })
	local far = CombatAI.Spawn("Ally", "Swordsman", hero.position + Vector3.new(-17, 0, 0), { home = hero.position + Vector3.new(-17, 0, 0) })
	Mock.advance(0.3)
	for _, u in ipairs({ close, far, hero }) do CombatAI.Damage(u, 100, "Melee") end
	near(close.health, 65, "được che chở") near(far.health, 50, "ngoài vùng") near(hero.health, 1900, "không tự buff")
	local second = CombatAI.Spawn("Ally", "Paladin", hero.position + Vector3.new(0, 0, 3), { home = hero.position + Vector3.new(0, 0, 3) })
	Mock.advance(0.3)
	near(close.auraReduction, 0.15, "không cộng dồn")
	CombatAI.Remove(second)
	local target = CombatAI.Spawn("Enemy", "Ram", close.position + Vector3.new(3, 0, 0))
	close.cooldown, hero.cooldown, far.cooldown = 0, 99, 99
	Mock.advance(0.3)
	near(target.maxHealth - target.health, 24, "20 x 1,2")
	CombatAI.Remove(target)
	CombatAI.Remove(hero)
	Mock.advance(0.3)
	near(close.auraReduction, 0, "Gonbal mất thì hết hào quang") near(close.auraDamage, 0)
end)
test("kỹ năng Thánh Nhân: trong phạm vi 20 bất tử 2 giây, cần Gonbal, có hồi chiêu", function()
	fresh(5000, true)
	assert(not CommanderServer.UseSkill(player, "HolyAura"), "chưa có Gonbal")
	local _, hero = ArmyServer.Buy(player, "Paladin", at(0, -12))
	local close = CombatAI.Spawn("Ally", "Archer", hero.position + Vector3.new(39, 0, 0), { home = hero.position + Vector3.new(39, 0, 0) })
	local far = CombatAI.Spawn("Ally", "Archer", hero.position + Vector3.new(-41, 0, 0), { home = hero.position + Vector3.new(-41, 0, 0) })
	Remotes.UseSkill:FireServer("HolyAura")
	Mock.advance(1.8)
	CombatAI.Damage(close, 10, "Melee") CombatAI.Damage(far, 10, "Melee")
	near(close.health, 60, "bất tử") near(far.health, 50, "ngoài vùng")
	eq(close.model:GetAttribute("Invulnerable"), true)
	Mock.advance(0.4)
	CombatAI.Damage(close, 10, "Melee")
	near(close.health, 50, "hết 2 giây") eq(close.model:GetAttribute("Invulnerable"), false)
	assert(not CommanderServer.UseSkill(player, "HolyAura"), "đang hồi")
	Mock.advance(GameConfig.Skills.HolyAura.cooldown)
	assert(CommanderServer.UseSkill(player, "HolyAura"), "hồi xong")
end)
test("pháp sư: cầu lửa nổ lan tốn mana, cạn thì ngừng, gần Bát Vòng hồi nhanh gấp đôi", function()
	fresh(0)
	local mage = ally("Mage", 0, -12)
	local group = {}
	for i = -1, 1 do table.insert(group, CombatAI.Spawn("Enemy", "Ram", Vector3.new(i * 3, 0, -72))) end
	Mock.advance(0.4)
	for _, u in ipairs(group) do near(u.maxHealth - u.health, 35, "trúng cả nhóm") end
	assert(mage.mana < 85 and mage.mana >= 80, "mana " .. mage.mana)
	local casts = mage.attackCount
	mage.mana, mage.cooldown = 0, 0
	Mock.advance(2)
	eq(mage.attackCount, casts, "cạn mana thì không đánh")
	CombatAI.ClearAll()
	local near1, far1 = ally("Mage", 1, -12), ally("Mage", 10, -12)
	ally("Archmage", 0, -12)
	Mock.advance(0.3)
	near1.mana, far1.mana = 0, 0
	Mock.advance(5)
	assert(math.abs(far1.mana - 20) < 0.5, "thường: " .. far1.mana)
	assert(math.abs(near1.mana - 40) < 1, "gần Bát Vòng: " .. near1.mana)
end)

test("Logard: 3000 máu, 80 sát thương; phạm vi 10 thêm 100 máu và giảm 10% sát thương", function()
	local config = UnitConfig.Types.Shieldbearer
	eq(config.health, 3000) eq(config.damage, 80) eq(config.aura.radius, 10)
	fresh(0)
	local hero = ally("Shieldbearer", 0, -12)
	local close = CombatAI.Spawn("Ally", "Swordsman", hero.position + Vector3.new(19, 0, 0), { home = hero.position + Vector3.new(19, 0, 0) })
	local far = CombatAI.Spawn("Ally", "Swordsman", hero.position + Vector3.new(-21, 0, 0), { home = hero.position + Vector3.new(-21, 0, 0) })
	Mock.advance(0.3)
	eq(close.maxHealth, 250) near(close.health, 250) eq(close.model:GetAttribute("MaxHealth"), 250)
	eq(far.maxHealth, 150, "ngoài vùng") eq(hero.maxHealth, 3000, "không tự buff")
	CombatAI.Damage(close, 100, "Melee")
	near(close.health, 160, "giảm 10%")
	local second = CombatAI.Spawn("Ally", "Paladin", hero.position + Vector3.new(6, 0, 0), { home = hero.position + Vector3.new(6, 0, 0) })
	Mock.advance(0.3)
	near(close.auraReduction, 0.15, "đứng cạnh Gonbal thì lấy mức cao hơn")
	CombatAI.Remove(second)
	CombatAI.Damage(close, 1, "Melee")
	local ratio = close.health / close.maxHealth
	CombatAI.Remove(hero)
	Mock.advance(0.3)
	eq(close.maxHealth, 150, "Logard mất thì hết máu cộng thêm") near(close.health, 150 * ratio, "giữ tỉ lệ máu")
end)
test("trường chắn Logard: cản tên và phép từ phía trước trong 6 giây, không cản phía sau, hai bên hay đòn cận chiến", function()
	fresh(5000, true)
	assert(not CommanderServer.UseSkill(player, "ShieldWall"), "chưa có Logard")
	CommanderServer.Clear() CombatAI.ClearAll() BuildingServer.ClearAll()
	-- Mỗi lượt: một địch bắn đúng một phát vào lính đứng sau Logard (Logard nhìn về -Z).
	local function shot(kind, from, target, raise)
		CombatAI.ClearAll()
		local hero = ally("Shieldbearer", 0, -12)
		hero.facing, hero.homeFacing = Vector3.new(0, 0, -1), Vector3.new(0, 0, -1)
		local spot = hero.position + target
		local soldier = CombatAI.Spawn("Ally", "Farmer", spot, { home = spot, healthScale = 100 })
		player:SetAttribute("ShieldWallReadyAt", 0)
		if raise then assert(CommanderServer.UseSkill(player, "ShieldWall")) end
		local shooter = CombatAI.Spawn("Enemy", kind, hero.position + from, { healthScale = 100 })
		hero.cooldown, soldier.cooldown, shooter.retarget = 99, 99, 0
		hero.retarget, soldier.retarget = 99, 99 -- đứng yên giữ hướng nhìn
		Mock.advance(0.3)
		eq(shooter.attackCount, 1, "phải ra đòn")
		return soldier.health < soldier.maxHealth, hero, shooter, soldier
	end
	local behind = Vector3.new(0, 0, 4)
	-- Lính đứng lệch sang bên để địch nhắm vào lính chứ không phải Logard, nhưng vẫn sau tấm chắn.
	local beside = Vector3.new(6, 0, -1)
	local slanted = Vector3.new(6, 0, -26)
	assert(shot("Archer", slanted, beside, false), "không có trường chắn thì trúng")
	assert(not shot("Archer", slanted, beside, true), "cản tên")
	assert(not shot("Mage", slanted, beside, true), "cản phép")
	assert(shot("Archer", Vector3.new(0, 0, 26), behind, true), "bắn từ phía sau vẫn trúng")
	assert(shot("Archer", Vector3.new(14, 0, -26), Vector3.new(14, 0, -1), true), "đứng ngoài bề ngang tấm chắn vẫn trúng")
	assert(shot("Swordsman", Vector3.new(6, 0, -4.5), beside, true), "cận chiến không bị cản")
	local _, hero, shooter, soldier = shot("Archer", slanted, beside, true)
	eq(hero.model:GetAttribute("Barrier"), true)
	assert(not CommanderServer.UseSkill(player, "ShieldWall"), "đang hồi")
	for _ = 1, 59 do
		hero.retarget, soldier.retarget = 99, 99
		Mock.advance(0.1)
	end
	eq(hero.model:GetAttribute("Barrier"), false, "hết 6 giây")
	eq(soldier.health, soldier.maxHealth, "được che suốt thời gian hiệu lực")
	shooter.cooldown = 0
	hero.retarget, soldier.retarget = 99, 99
	Mock.advance(0.2)
	assert(soldier.health < soldier.maxHealth, "hết trường chắn thì trúng tên")
end)

print("== Cập nhật lính, tường, đội hình")
local function hold(...) for _, u in ipairs({ ... }) do u.cooldown, u.retarget = 1e9, 1e9 end end
test("tự hồi máu: lính 1, kiếm sĩ 2 mỗi giây, gần Gonbal gấp đôi, Gonbal 3%, địch không hồi", function()
	fresh(0)
	local list = { ally("Farmer", -12, -12), ally("Swordsman", -12, -14), ally("Knight", -12, -16), ally("Farmer", 1, -12), ally("Swordsman", -1, -12), ally("Paladin", 0, -12), enemy("Farmer", 20, 20) }
	Mock.advance(0.1)
	local want = { 4, 8, 8, 8, 16, 240, 0 }
	for i, u in ipairs(list) do u.health = i == 6 and 1000 or 10 end
	hold(list[7])
	Mock.advance(4)
	for i, u in ipairs(list) do near(u.health, (i == 6 and 1000 or 10) + want[i], u.type .. i) end
	list[1].health = 39.5
	Mock.advance(2)
	near(list[1].health, 40, "không vượt máu tối đa")
end)
test("lãnh địa mana phạm vi 10: pháp sư +40% sát thương, quân ta giảm 30% sát thương phép", function()
	fresh(0)
	local hero = ally("Archmage", 0, -12)
	local mage, bow = ally("Mage", 4, -12), ally("Archer", -4, -12)
	local far = ally("Swordsman", 6, -12)
	Mock.advance(0.3)
	near(mage.auraDamage, 0.4) near(bow.auraDamage, 0, "chỉ pháp sư") near(far.auraSpellReduction, 0, "ngoài vùng")
	CombatAI.Damage(bow, 10, "Spell") near(bow.health, 53)
	CombatAI.Damage(bow, 10, "Melee") near(bow.health, 43, "đòn thường không giảm")
	CombatAI.Damage(far, 10, "Spell") near(far.health, 140)
end)
test("mưa thiên thạch: cần Bát Vòng và điểm hợp lệ, chỉ trúng địch trong vùng rộng 20", function()
	fresh(5000)
	assert(not CommanderServer.UseSkill(player, "Meteor", at(0, -20)), "chưa có anh hùng")
	assert(ArmyServer.Buy(player, "Archmage", at(0, 12)))
	for _, bad in ipairs({ "x", Vector3.new(1 / 0, 0, 0), Vector3.new(1e6, 0, 0) }) do assert(not CommanderServer.UseSkill(player, "Meteor", bad)) end
	assert(not CommanderServer.UseSkill(player, "Meteor"))
	eq(player:GetAttribute("MeteorReadyAt"), 0, "điểm sai không tốn hồi chiêu")
	local inside, outside, friend = {}, CombatAI.Spawn("Enemy", "Ram", Vector3.new(32, 0, -80), { healthScale = 100 }), ally("Farmer", 0, -18)
	for i = 1, 5 do inside[i] = CombatAI.Spawn("Enemy", "Ram", Vector3.new(i * 5 - 15, 0, -80), { healthScale = 100 }) end
	hold(friend)
	Remotes.UseSkill:FireServer("Meteor", at(0, -20))
	Mock.advance(0.5)
	eq(inside[3].health, inside[3].maxHealth, "chưa chạm đất")
	Mock.advance(4)
	local hurt = 0
	for _, u in ipairs(inside) do if u.health < u.maxHealth then hurt = hurt + 1 end end
	assert(hurt >= 4, "trúng " .. hurt .. "/5") eq(outside.health, outside.maxHealth, "ngoài vùng") eq(friend.health, 40, "không trúng quân ta")
	assert(not CommanderServer.UseSkill(player, "Meteor", at(0, -20)), "đang hồi")
end)
test("đội hình vuông và tam giác; xếp lại tại chỗ; tên đội hình lạ thì dùng vuông", function()
	fresh(5000)
	local models, units = {}, {}
	for i = 1, 9 do
		local _, u = ArmyServer.Buy(player, i > 6 and "Archer" or "Swordsman", at(i - 5, 14))
		units[i], models[i] = u, u.model
	end
	local function rows()
		local found, order = {}, {}
		for _, u in ipairs(units) do
			local z = math.floor(u.home.Z * 10 + 0.5)
			if not found[z] then found[z] = 0 table.insert(order, z) end
			found[z] = found[z] + 1
		end
		table.sort(order)
		local out = {}
		for i, z in ipairs(order) do out[i] = found[z] end
		return table.concat(out, ",")
	end
	Remotes.MoveUnits:FireServer(models, at(0, -14), Vector3.new(0, 0, -1), "Square")
	eq(rows(), "3,3,3", "vuông")
	Remotes.MoveUnits:FireServer(models, at(0, -14), Vector3.new(0, 0, -1), {})
	eq(rows(), "3,3,3", "tên lạ")
	Mock.advance(25)
	for _, u in ipairs(units) do assert((u.position - u.home).Magnitude < 1.6, "chưa vào chỗ") end
	local function center() local s = Vector3.new(0, 0, 0) for _, u in ipairs(units) do s = s + u.home end return s * (1 / 9) end
	local before = center()
	Remotes.FormUnits:FireServer(models, "Triangle")
	eq(rows(), "1,2,3,3", "tam giác, đỉnh ở phía trước")
	assert((center() - before).Magnitude < 2, "xếp lại phải ở nguyên chỗ")
	for _, u in ipairs(units) do if u.home.Z < -58 then assert(not u.config.ranged, "cung thủ không đứng mũi") end end
end)
test("cung thủ trên tường: mua thẳng lên, trèo lên, đi xuống, dàn dọc tường; lính khác không lên được", function()
	fresh(9999)
	wallRing(8, function(x, z) return x == 0 and z == -8 end)
	place("WoodGate", 0, -8)
	local _, bow = ArmyServer.Buy(player, "Archer", at(3, -8))
	near(bow.lift, 5) near(bow.root.CFrame.Y, 5, "model ở mặt tường")
	assert(not ArmyServer.Buy(player, "Swordsman", at(4, -8)), "kiếm sĩ không đứng trên tường")
	local _, second = ArmyServer.Buy(player, "Archer", at(3, -8))
	assert((second.home - bow.home).Magnitude > 3, "mỗi đoạn tường một cung thủ")
	local _, walker = ArmyServer.Buy(player, "Archer", at(-4, -5))
	assert(ArmyServer.Move(player, { walker.model }, at(-4, -8)))
	Mock.advance(6)
	near(walker.lift, 5, "đã trèo lên") assert((walker.position - at(-4, -8)).Magnitude < 1.6)
	assert(ArmyServer.Move(player, { walker.model }, at(-4, -13)), "ra ngoài thành")
	for _ = 1, 200 do
		Mock.advance(0.1)
		if walker.lift == 0 then local x, z = GridUtil.ToCell(walker.position.X, walker.position.Z) assert(not BuildingServer.GetWallTop(x, z), "đi xuyên tường") end
	end
	assert((walker.position - at(-4, -13)).Magnitude < 2, "tới nơi qua cổng")
	local _, sword = ArmyServer.Buy(player, "Swordsman", at(5, -5))
	assert(ArmyServer.Move(player, { bow.model, second.model, walker.model, sword.model }, at(5, -8)))
	Mock.advance(25)
	for _, u in ipairs({ bow, second, walker }) do near(u.lift, 5, "dàn trên tường") end
	eq(sword.lift, 0) assert(sword.position.Z > -30, "kiếm sĩ đứng dưới chân tường phía trong")
	BuildingServer.ClearAll()
	Mock.advance(0.1)
	eq(bow.lift, 0, "tường mất thì xuống đất")
end)
test("cung thủ trên tường bắn được địch, cận chiến địch không với tới mà phải phá tường", function()
	fresh(9999)
	for i = -3, 3 do place("StoneWall", i, -8) end
	local _, bow = ArmyServer.Buy(player, "Archer", at(0, -8))
	near(bow.lift, 5.6)
	local foe = CombatAI.Spawn("Enemy", "Swordsman", at(0, -12), { healthScale = 100 })
	Mock.advance(6)
	assert(foe.health < foe.maxHealth, "không bắn") eq(bow.health, bow.maxHealth, "bị chém trên tường")
	assert(BuildingServer.GetAt(0, -8).health < 800, "không phá tường") near(bow.lift, 5.6, "không rời tường")
end)
test("va chạm: hai phe không đi xuyên nhau, hàng khiên làm chậm xe công thành", function()
	local function ramDistance(blocked)
		fresh(0)
		if blocked then for i = -2, 2 do CombatAI.Spawn("Ally", "Swordsman", Vector3.new(i * 2.4, 0, -60), { home = Vector3.new(i * 2.4, 0, -60), healthScale = 100 }) end end
		local ram = CombatAI.Spawn("Enemy", "Ram", Vector3.new(0, 0, -70), { healthScale = 1000 })
		for _ = 1, 50 do
			for _, u in ipairs(CombatAI.Units.Ally) do hold(u) end
			Mock.advance(0.1)
			for _, u in ipairs(CombatAI.Units.Ally) do assert((u.position - ram.position).Magnitude > (u.body + ram.body) * 0.7, "đi xuyên qua nhau") end
		end
		return ram.position.Z + 70
	end
	local free, slowed = ramDistance(false), ramDistance(true)
	assert(slowed < free * 0.85, "tự do " .. free .. ", bị chặn " .. slowed)
	local a, b = ally("Farmer", 5, 12), ally("Farmer", 5, 12)
	Mock.advance(0.5)
	assert((a.position - b.position).Magnitude > 2, "đồng đội không chồng lên nhau")
end)
test("địch từ cả 4 trại đi thẳng, không rẽ theo lính đứng bên đường", function()
	fresh(0)
	for index, cell in ipairs(GameConfig.SPAWN_CELLS) do
		CombatAI.ClearAll()
		local along = index % 2 == 1 and "Z" or "X"
		local side = along == "Z" and "X" or "Z"
		local spot = Vector3.new(cell.x * 2 + (side == "X" and 14 or 0), 0, cell.z * 2 + (side == "Z" and 14 or 0))
		hold(CombatAI.Spawn("Ally", "Swordsman", spot, { home = spot }))
		local foe = CombatAI.Spawn("Enemy", "Cavalry", at(cell.x, cell.z) + Vector3.new(side == "X" and 3 or 0, 0, side == "Z" and 3 or 0))
		for _ = 1, 60 do
			hold(CombatAI.Units.Ally[1])
			Mock.advance(0.1)
			assert(math.abs(foe.position[side] - 3) < 0.01, "trại " .. index .. " lệch " .. foe.position[side])
		end
		assert(GridUtil.DistanceToKeep(foe.position) < 5, "chưa tới Lâu Đài")
	end
end)
test("mỗi đêm 3 đợt cách nhau 30 giây, tổng quân không đổi, trùm ở đợt cuối", function()
	for night = 1, 50 do
		local waves, soldiers, siege = WaveConfig.Waves(night), WaveConfig.Compose(night)
		eq(#waves, 3)
		local a, b = 0, 0
		for _, wave in ipairs(waves) do a, b = a + #wave.soldiers, b + #wave.siege assert(#wave.soldiers >= 3) end
		eq(a, #soldiers) eq(b, #siege)
		eq(table.find(waves[3].siege, "Giant") ~= nil, night % 10 == 0)
	end
	fresh(0)
	Remotes.StartWave:FireServer()
	local spawned = 0
	local function countNew() local n = 0 for _, u in ipairs(CombatAI.Units.Enemy) do if not u.seen then u.seen = true n = n + 1 end end spawned = spawned + n return n end
	CastleServer.Invincible = true
	local starts = {}
	for tick = 1, 700 do
		Mock.advance(0.1)
		if countNew() > 0 and (#starts == 0 or tick / 10 - starts[#starts] > 15) then table.insert(starts, tick / 10) end
		if tick == 100 then eq(State:GetAttribute("Wave"), 1) assert(math.abs(State:GetAttribute("NextWaveIn") - 20) <= 1) end
	end
	CastleServer.Invincible = false
	eq(#starts, 3, "số đợt") eq(spawned, 10, "tổng quân") eq(State:GetAttribute("Wave"), 3)
	assert(math.abs(starts[2] - starts[1] - 30) < 0.3 and math.abs(starts[3] - starts[2] - 30) < 0.3, "cách 30 giây")
end)

print("== AI")
test("đường trống: địch đi tới và đánh Lâu Đài", function()
	fresh(0)
	enemy("Farmer", 0, -15)
	Mock.advance(8)
	assert(CastleServer.Health < CASTLE_HEALTH, "Lâu Đài chưa mất máu")
end)
test("tường có khe hở ở phía khác: địch vẫn đi thẳng và phá tường trước mặt", function()
	fresh(9999)
	wallRing(8, function(x, z) return x == 0 and z == 8 end) -- khe ở phía Nam, địch tới từ Bắc
	local unit = enemy("Swordsman", 0, -20)
	local calls = Mock.pathCalls
	for _ = 1, 400 do
		Mock.advance(0.1)
		assert(math.abs(unit.position.X) < 0.5, "đi lệch, x=" .. unit.position.X)
	end
	eq(Mock.pathCalls, calls, "địch không tìm đường vòng")
	assert(not BuildingServer.GetAt(0, -8), "tường trước mặt phải vỡ")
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
	Mock.advance(30.5)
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
	-- Anh hùng: mua khi dư vàng, đứng cùng quân ở trại sắp đánh; dùng kỹ năng khi địch đã áp sát.
	local function heroes()
		local cell = GameConfig.SPAWN_CELLS[activeGates()[1]]
		for index, name in ipairs(UnitConfig.HeroOrder) do
			if not player:GetAttribute("Has" .. name) and gold() > UnitConfig.Types[name].cost + 200 then
				local depth, side = UnitConfig.Types[name].ranged and 20 or 26, (index - 2) * 6
				ArmyServer.Buy(player, name, Vector3.new(cell.x / 29 * depth + cell.z / 29 * side, 0, cell.z / 29 * depth + cell.x / 29 * side))
			end
		end
	end
	local function heroSkills()
		for index, name in ipairs(UnitConfig.HeroOrder) do
			local hero = CombatAI.FindOwned(player, name)
			local foe = hero and CombatAI.GetNearest("Enemy", hero.position, 60)
			if foe then CommanderServer.UseSkill(player, GameConfig.HeroSkillOrder[index], foe.position) end
		end
	end
	return function()
		if phase() == "Wave" then
			heroSkills()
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
		if night >= 8 then heroes() end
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

print("== Bảng Debug")
local DataManager, DebugServer = require(SSS.DataManager), require(SSS.DebugServer)
local function debugCommand(...) Remotes.Debug:FireServer(...) end
-- Trả mọi công tắc về mặc định để không ảnh hưởng các test sau.
local function resetDebug()
	DebugServer.Speed, DebugServer.FreezeDay, DebugServer.NoCooldown = 1, false, false
	CastleServer.Invincible, DataManager.RecordingPaused = false, false
	Mock.studio = true
end
test("ngoài Studio: không tạo Remote, mọi lệnh bị từ chối", function()
	fresh(100)
	local remotes = #Remotes:GetChildren()
	Mock.studio = false
	eq(DebugServer.Setup({}), nil, "Setup") eq(#Remotes:GetChildren(), remotes, "số Remote")
	debugCommand("Gold", 1000)
	debugCommand("Invincible")
	eq(Economy.Get(player), 100, "vàng") eq(CastleServer.Invincible, false, "bất tử") eq(DataManager.RecordingPaused, false, "kỷ lục")
	resetDebug()
end)
test("vàng, Lâu Đài và chỉ huy tối đa; từ chối giá trị sai", function()
	fresh(100)
	for _, bad in ipairs({ -5, 0, 1.5, 0 / 0, 1 / 0, "nhiều" }) do debugCommand("Gold", bad) end
	debugCommand("Gold") debugCommand("KhôngCó") debugCommand(nil)
	eq(Economy.Get(player), 100, "vàng khi lệnh sai") eq(DataManager.RecordingPaused, false, "lệnh sai không tính là đã debug")
	debugCommand("Gold", 1000)
	debugCommand("MaxCastle")
	debugCommand("MaxCommander")
	eq(Economy.Get(player), 1100, "vàng") eq(CastleServer.Level, 5, "cấp Lâu Đài")
	eq(CastleServer.Health, GameConfig.Castle[5].health, "máu Lâu Đài") eq(player:GetAttribute("CommanderLevel"), 10, "cấp chỉ huy")
	debugCommand("MaxCastle")
	eq(CastleServer.Health, GameConfig.Castle[5].health, "bấm lại không cộng thêm máu")
	resetDebug()
end)
test("nhảy đêm và thắng đêm, không ghi kỷ lục", function()
	fresh(0)
	local best = player:GetAttribute("BestNight")
	debugCommand("JumpToNight", 51)
	eq(State:GetAttribute("Night"), 0, "đêm không hợp lệ")
	debugCommand("JumpToNight", 50)
	eq(State:GetAttribute("NextBoss"), true, "đêm 50 có trùm")
	Remotes.StartWave:FireServer()
	Mock.advance(2)
	eq(State:GetAttribute("Night"), 50, "đêm") assert(#CombatAI.Units.Enemy > 0, "địch phải ra quân")
	debugCommand("JumpToNight", 40)
	eq(phase(), "Build", "nhảy giữa đêm") eq(#CombatAI.Units.Enemy, 0, "địch cũ")
	Mock.advance(2)
	eq(phase(), "Build", "vẫn là ban ngày") eq(#CombatAI.Units.Enemy, 0, "hàng đợi cũ phải bị hủy")
	debugCommand("WinNight")
	eq(State:GetAttribute("Night"), 39, "ban ngày không thắng được")
	Remotes.StartWave:FireServer()
	Mock.advance(1)
	debugCommand("WinNight")
	Mock.advance(0.2)
	eq(phase(), "Build", "qua đêm") eq(State:GetAttribute("Night"), 40, "đêm vừa qua")
	eq(player:GetAttribute("BestNight"), best, "kỷ lục giữ nguyên")
	resetDebug()
end)
test("dừng giờ ban ngày, tốc độ x4, không hồi chiêu", function()
	fresh(0, true)
	Mock.advance(0.1)
	local function elapsed()
		local before = State:GetAttribute("TimeLeft")
		Mock.advance(5)
		return before - State:GetAttribute("TimeLeft")
	end
	debugCommand("Speed", 3)
	eq(DebugServer.Speed, 1, "tốc độ sai")
	assert(math.abs(elapsed() - 5) <= 1, "x1")
	debugCommand("Speed", 4)
	assert(math.abs(elapsed() - 20) <= 1, "x4")
	debugCommand("FreezeDay")
	eq(elapsed(), 0, "dừng giờ")
	Remotes.UseSkill:FireServer("Faith")
	assert(player:GetAttribute("FaithReadyAt") > 0, "bình thường có hồi chiêu")
	debugCommand("NoCooldown")
	Mock.advance(0.1)
	eq(player:GetAttribute("FaithReadyAt"), 0, "không hồi chiêu")
	resetDebug()
end)
-- Để cuối nhóm: trận kết thúc, các test giao diện bắt đầu từ menu.
test("gọi địch, diệt địch, Lâu Đài bất tử, thua cả vào ban ngày", function()
	fresh(0)
	debugCommand("FreezeDay")
	debugCommand("Spawn", "KhôngCó", 1, 1) debugCommand("Spawn", "Giant", 51, 1) debugCommand("Spawn", "Giant", 1, 9)
	eq(#CombatAI.Units.Enemy, 0, "yêu cầu sai")
	local list = table.clone(UnitConfig.Order)
	for _, name in ipairs({ "Ram", "ArmoredRam", "Giant" }) do table.insert(list, name) end
	for i, name in ipairs(list) do debugCommand("Spawn", name, 1, i % 4 + 1) Mock.advance(0.05) end
	eq(#CombatAI.Units.Enemy, #list, "mỗi loại một tên")
	debugCommand("KillEnemies")
	eq(#CombatAI.Units.Enemy, 0, "diệt hết") assert(Economy.Get(player) > 0, "có vàng hạ địch")
	debugCommand("Invincible")
	CombatAI.KeepDamaged:Fire(1e9)
	eq(CastleServer.Health, CASTLE_HEALTH, "bất tử")
	debugCommand("Invincible")
	CombatAI.KeepDamaged:Fire(1e9)
	Mock.advance(0.2)
	eq(phase(), "Lose", "hết máu ban ngày")
	resetDebug()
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
test("thẻ anh hùng: phím N rồi 1 mua Gonbal, phím Z dùng kỹ năng, vẽ hào quang và viền bất tử", function()
	Economy.Set(player, 1000)
	press("N")
	press("One")
	aim(-40, 40)
	Mock.advance(0.1, true)
	click()
	press("X")
	eq(player:GetAttribute("HasPaladin"), true, "đã mua") eq(Economy.Get(player), 700, "vàng")
	local hero = CombatAI.FindOwned(player, "Paladin")
	Mock.advance(0.3, true)
	assert(hero.model:FindFirstChild("AuraDisc"), "vùng hào quang")
	press("Z")
	assert(hero.model:FindFirstChild("HolyGlow"), "viền bất tử")
	Mock.advance(2.2, true)
	assert(not hero.model:FindFirstChild("HolyGlow"), "hết bất tử thì tắt viền")
	press("B")
	eq(gui.BuildMenu.Shop.Buildings.Visible, true, "B từ thẻ anh hùng về công trình")
end)
test("thẻ anh hùng: phím N rồi 3 mua Logard, phím Y dựng trường chắn", function()
	Economy.Set(player, 1000)
	press("N")
	press("Three")
	aim(-40, 48)
	Mock.advance(0.1, true)
	click()
	press("X")
	eq(player:GetAttribute("HasShieldbearer"), true, "đã mua") eq(Economy.Get(player), 600, "vàng")
	local hero = CombatAI.FindOwned(player, "Shieldbearer")
	Mock.advance(0.3, true)
	press("Y")
	Mock.advance(0.1, true)
	assert(hero.model:FindFirstChild("BarrierPanel"), "vẽ trường chắn")
	Mock.advance(6.2, true)
	assert(not hero.model:FindFirstChild("BarrierPanel"), "hết giờ thì tắt")
	ArmyServer.RemovePlayer(player) -- quân đang tập hợp sẽ chiếm chỗ của test sau
	press("B")
end)
test("phím M chọn nơi rơi thiên thạch; phím K đổi đội hình; bấm vào mặt tường để đặt cung thủ", function()
	BuildingServer.ClearAll()
	Economy.Set(player, 2000)
	local _, hero = ArmyServer.Buy(player, "Archmage", at(-6, 10))
	aim(24, 24)
	press("M")
	assert(workspace:FindFirstChild("RangeRing"), "vòng chọn vùng")
	eq(player:GetAttribute("MeteorReadyAt"), 0, "chưa bấm chọn thì chưa dùng")
	click()
	assert(player:GetAttribute("MeteorReadyAt") > 0, "đã dùng")
	Mock.advance(5, true)
	for i = 1, 5 do ArmyServer.Buy(player, "Farmer", at(5 + i, 10)) end
	aim(18, 34) local from = Mock.mouse
	aim(50, 48) local to = Mock.mouse
	Mock.mouse = from
	UIS.InputBegan:Fire(input(Enum.UserInputType.MouseButton1), false)
	Mock.mouse = to
	Mock.advance(0.1, true)
	UIS.InputEnded:Fire(input(Enum.UserInputType.MouseButton1), false)
	Mock.advance(0.1, true)
	local info = gui.BuildMenu.SelectionInfo
	eq(Mock.gui(info, "FormationTriangle").Visible, true, "nút đội hình")
	press("K")
	local lines, n = {}, 0
	for _, u in ipairs(CombatAI.Units.Ally) do
		local depth = math.floor(u.home.Z * 10 + 0.5)
		if u.type == "Farmer" and not lines[depth] then lines[depth] = true n = n + 1 end
	end
	eq(n, 3, "tam giác 5 lính có 3 hàng")
	press("K")
	press("X")
	place("WoodWall", 6, 2)
	press("B") if not gui.BuildMenu.Shop.Units.Visible then press("B") end
	press("Four")
	aim(24, 8, 5)
	Mock.advance(0.1, true)
	click()
	press("X")
	local bow
	for _, u in ipairs(CombatAI.Units.Ally) do if u.type == "Archer" then bow = u end end
	assert(bow and bow.lift == 5, "cung thủ trên tường")
	ArmyServer.RemovePlayer(player)
	press("B")
	eq(gui.BuildMenu.Shop.Buildings.Visible, true)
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
	Mock.reseed(12345) -- đêm phải kéo dài đủ để thử hết các kiểu thời tiết
	Economy.Set(player, 9999)
	for _, b in ipairs({ { "WoodTower", 2, -8 }, { "StoneTower", -2, -8 }, { "StoneGate", 0, -10 }, { "WoodGate", 4, -10 }, { "House", 8, -8 }, { "InfantrySchool", 12, 4 } }) do
		place(b[1], b[2], b[3])
	end
	Mock.gui(gui.HUD, "UpgradeCastle").Activated:Fire()
	Mock.gui(gui.HUD, "UpgradeCastle").Activated:Fire()
	eq(CastleServer.Level, 3, "nâng Lâu Đài bằng nút")
	for i, name in ipairs(UnitConfig.Order) do assert(ArmyServer.Buy(player, name, at(i - 5, -13))) end
	assert(ArmyServer.Buy(player, "Archmage", at(0, -14)))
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
test("bảng Debug: phím P mở, các nút gửi đúng lệnh", function()
	local panel = player.PlayerGui.DebugPanel
	eq(panel.Panel.Visible, false, "ẩn lúc đầu")
	press("P")
	eq(panel.Panel.Visible, true, "phím P")
	local function tap(name) Mock.gui(panel, name).Activated:Fire() Mock.advance(0.1, true) end
	Economy.Set(player, 0)
	tap("Gold1000")
	assert(Economy.Get(player) >= 1000, "vàng")
	tap("Invincible")
	eq(CastleServer.Invincible, true, "bất tử") eq(Mock.gui(panel, "Invincible").Text, "Lâu Đài bất tử: BẬT", "chữ trên nút")
	tap("FreezeDay") tap("NoCooldown") tap("Speed2")
	eq(DebugServer.FreezeDay and DebugServer.NoCooldown, true, "công tắc") eq(DebugServer.Speed, 2, "tốc độ")
	tap("NightPlus10") tap("NightPlus1") tap("JumpToNight")
	eq(State:GetAttribute("Night"), 20, "tới đêm 21") eq(phase(), "Build", "phase")
	tap("TypePrevious") tap("Count") tap("Gate") tap("Spawn")
	eq(#CombatAI.Units.Enemy, 5, "số địch") eq(CombatAI.Units.Enemy[1].type, "Giant", "loại địch")
	assert(CombatAI.Units.Enemy[1].position.X > 80, "trại Đông")
	tap("KillEnemies")
	eq(#CombatAI.Units.Enemy, 0, "diệt hết")
	resetDebug()
	press("P")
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
