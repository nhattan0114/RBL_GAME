-- Điểm khởi động của server: dựng map, nhận Remote và điều phối trạng thái
-- Menu -> Build (ban ngày) -> Wave (ban đêm) -> (Build ...) -> Win / Lose.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Modules = script.Parent
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local WaveConfig = require(ReplicatedStorage.Configs.WaveConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local AssetFactory = require(Modules.AssetFactory)
local ArmyServer = require(Modules.ArmyServer)
local Buffs = require(Modules.Buffs)
local BuildingServer = require(Modules.BuildingServer)
local CastleServer = require(Modules.CastleServer)
local CombatAI = require(Modules.CombatAI)
local CommanderServer = require(Modules.CommanderServer)
local DataManager = require(Modules.DataManager)
local DebugServer = require(Modules.DebugServer)
local EconomyManager = require(Modules.EconomyManager)
local Effects = require(Modules.Effects)
local MapBuilder = require(Modules.MapBuilder)
local TowerAI = require(Modules.TowerAI)
local WaveManager = require(Modules.WaveManager)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GameState = ReplicatedStorage:WaitForChild("GameState")

AssetFactory.BuildAll()
CastleServer.Setup(MapBuilder.Build())

-- Thời tiết ngẫu nhiên, đổi vào mỗi sáng và mỗi tối. Chỉ ảnh hưởng hình ảnh.
local DAY_WEATHER = { "Sunny", "Sunny", "Cloudy", "Storm", "Fog" }
local NIGHT_WEATHER = { "Clear", "Clear", "Storm", "Fog" }

local random = Random.new()
local phase = "Menu"
local night = 0 -- đêm đang diễn ra hoặc vừa qua
local timeLeft = 0
local nextGates = { 1 } -- trại sẽ xuất quân trong đêm tới
local losses = {} -- [người chơi] = số lính ngã trong đêm nay

local function publish()
	GameState:SetAttribute("Night", night)
	GameState:SetAttribute("TotalNights", WaveConfig.TOTAL_NIGHTS)
	GameState:SetAttribute("TimeLeft", math.ceil(timeLeft))
	GameState:SetAttribute("EnemiesLeft", phase == "Wave" and WaveManager.Remaining() or 0)
	local wave, nextWaveIn = WaveManager.Progress()
	GameState:SetAttribute("Wave", wave)
	GameState:SetAttribute("NextWaveIn", math.ceil(nextWaveIn))
	GameState:SetAttribute("ArmyCap", ArmyServer.Cap())
	GameState:SetAttribute("Phase", phase)
end

local function rollWeather(options)
	GameState:SetAttribute("Weather", options[random:NextInteger(1, #options)])
end

local function isPlaying()
	return phase == "Build" or phase == "Wave"
end

local function enterBuild(duration)
	phase = "Build"
	timeLeft = duration
	nextGates = WaveConfig.PickGates(night + 1, random)
	local names = {}
	for _, gate in ipairs(nextGates) do
		table.insert(names, GameConfig.GATE_NAMES[gate])
	end
	local soldiers, siege = WaveConfig.Compose(night + 1)
	local boss = WaveConfig.HasBoss(night + 1)
	GameState:SetAttribute("NextSoldiers", #soldiers)
	GameState:SetAttribute("NextSiege", #siege - (boss and 1 or 0))
	GameState:SetAttribute("NextBoss", boss)
	GameState:SetAttribute("NextGates", table.concat(names, ", "))
	MapBuilder.SetActiveCamps(nextGates)
	rollWeather(DAY_WEATHER)
	publish()
end

local function setupPlayer(player)
	EconomyManager.Set(player, GameConfig.START_GOLD)
	CommanderServer.ResetPlayer(player)
end

local function clearField()
	WaveManager.Cancel()
	CommanderServer.Clear()
	CombatAI.ClearAll()
	Buffs.Clear()
end

local function startGame()
	clearField()
	BuildingServer.ClearAll()
	CastleServer.Reset()
	BuildingServer.BuildStarterFort()
	night = 0
	for _, player in ipairs(Players:GetPlayers()) do
		setupPlayer(player)
	end
	ArmyServer.PublishCounts()
	enterBuild(GameConfig.FIRST_BUILD_TIME)
	Effects.NotifyAll("Hãy sống sót qua " .. WaveConfig.TOTAL_NIGHTS .. " đêm! Mua lính và gia cố thành.")
end

local function startNight()
	night = night + 1
	phase = "Wave"
	timeLeft = 0
	table.clear(losses)
	WaveManager.StartNight(night, nextGates)
	rollWeather(NIGHT_WEATHER)
	publish()
	Effects.Play("WaveStart", { night = night })
end

local function finish(result)
	phase = result
	timeLeft = 0
	clearField()
	for _, player in ipairs(Players:GetPlayers()) do
		if result == "Win" then
			DataManager.RecordWin(player)
		end
		-- Lưu trong luồng riêng vì DataStore có thể chờ lâu.
		task.spawn(DataManager.Save, player)
	end
	ArmyServer.PublishCounts()
	publish()
	Effects.Play(result, {})
end

local function surviveNight()
	local reward = WaveConfig.Reward(night) + CastleServer.Stats().tax
	EconomyManager.AwardAll(reward)
	for _, player in ipairs(Players:GetPlayers()) do
		DataManager.RecordNight(player, night)
	end
	if night >= WaveConfig.TOTAL_NIGHTS then
		finish("Win")
		return
	end
	BuildingServer.RepairAll()
	CastleServer.DawnRepair()
	CombatAI.HealAllies()
	CombatAI.ReturnHome()
	for _, player in ipairs(Players:GetPlayers()) do
		local lost = losses[player]
		Effects.Notify(player, "Đã sống sót qua đêm " .. night .. "! +" .. reward .. " vàng, "
			.. (lost and "mất " .. lost .. " lính" or "không mất lính nào") .. ". Quân còn lại về vị trí và được hồi máu")
	end
	enterBuild(GameConfig.BUILD_TIME)
end

---------------------------------------------------------------- Sự kiện gameplay

BuildingServer.IsAreaOccupied = function(cx, cz, size)
	for _, list in pairs(CombatAI.Units) do
		for _, unit in ipairs(list) do
			local ux, uz = GridUtil.ToCell(unit.position.X, unit.position.Z)
			if ux >= cx and ux < cx + size and uz >= cz and uz < cz + size then
				return true
			end
		end
	end
	return false
end

CombatAI.EnemyKilled:Connect(function(unit)
	EconomyManager.AwardBounty(WaveConfig.Bounty(unit.config.bounty, night))
	for _, player in ipairs(Players:GetPlayers()) do
		DataManager.AddKill(player)
	end
end)

CombatAI.AllyDied:Connect(function(unit)
	if unit.owner and unit.config.hero then
		Effects.Notify(unit.owner, unit.config.displayName .. " đã ngã xuống, có thể triệu hồi lại", true)
	elseif unit.owner and unit.config.cost then -- không tính chỉ huy
		losses[unit.owner] = (losses[unit.owner] or 0) + 1
	end
end)

CombatAI.KeepDamaged:Connect(CastleServer.Damage)

---------------------------------------------------------------- Remote

-- Giới hạn số yêu cầu mỗi giây của từng client.
local MAX_REQUESTS = 40
local requestCounts = {}

local function bind(remote, handler)
	remote.OnServerEvent:Connect(function(player, ...)
		local count = (requestCounts[player] or 0) + 1
		requestCounts[player] = count
		if count > MAX_REQUESTS then
			return
		end
		local ok, message = handler(player, ...)
		if not ok then
			Effects.Notify(player, message, true)
		end
	end)
end

-- Chỉ cho phép khi đang trong trận.
local function whilePlaying(handler)
	return function(...)
		if not isPlaying() then
			return false, "Trận đấu chưa bắt đầu"
		end
		return handler(...)
	end
end

bind(Remotes.PlaceBuilding, whilePlaying(BuildingServer.Place))
bind(Remotes.UpgradeBuilding, whilePlaying(BuildingServer.Upgrade))
bind(Remotes.SellBuilding, whilePlaying(function(player, model)
	local ok, result = BuildingServer.Sell(player, model)
	if ok then
		Effects.Notify(player, "Đã bán, nhận lại " .. result .. " vàng")
	end
	return ok, result
end))

bind(Remotes.UpgradeCastle, whilePlaying(CastleServer.Upgrade))
bind(Remotes.BuyUnit, whilePlaying(ArmyServer.Buy))
bind(Remotes.MoveUnits, whilePlaying(ArmyServer.Move))
bind(Remotes.FormUnits, whilePlaying(ArmyServer.Form))
bind(Remotes.FaceUnits, whilePlaying(ArmyServer.Face))
bind(Remotes.RallyArmy, whilePlaying(ArmyServer.Rally))
bind(Remotes.DismissUnits, whilePlaying(function(player, models)
	local ok, result = ArmyServer.Dismiss(player, models)
	if ok then
		Effects.Notify(player, "Đã cho giải ngũ, nhận lại " .. result .. " vàng")
	end
	return ok, result
end))
bind(Remotes.UpgradeCommander, whilePlaying(CommanderServer.Upgrade))
bind(Remotes.UseSkill, whilePlaying(CommanderServer.UseSkill))

bind(Remotes.StartWave, function(player)
	if phase ~= "Build" then
		return false, "Chưa thể bắt đầu đêm mới"
	end
	local bonus = math.floor(timeLeft * GameConfig.EARLY_START_GOLD_PER_SECOND)
	if bonus > 0 and night > 0 then
		EconomyManager.AwardAll(bonus)
		Effects.NotifyAll(player.DisplayName .. " gọi đêm sớm: +" .. bonus .. " vàng")
	end
	startNight()
	return true
end)

bind(Remotes.StartGame, function()
	if isPlaying() then
		return false, "Trận đấu đang diễn ra"
	end
	startGame()
	return true
end)

-- Bảng Debug, chỉ có trong Studio.
local debugRemote = DebugServer.Setup({
	Phase = function()
		return phase
	end,
	CombatNight = function()
		return phase == "Wave" and night or night + 1
	end,
	CancelSpawns = WaveManager.Cancel,
	JumpToNight = function(target)
		WaveManager.Cancel()
		CombatAI.ReturnHome()
		night = target - 1
		enterBuild(GameConfig.BUILD_TIME)
	end,
})
if debugRemote then
	bind(debugRemote, DebugServer.Handle)
end

---------------------------------------------------------------- Người chơi

local function onPlayerAdded(player)
	EconomyManager.SetupPlayer(player)
	if isPlaying() then
		setupPlayer(player)
	end
	DataManager.Load(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(function(player)
	requestCounts[player] = nil
	losses[player] = nil
	CommanderServer.RemovePlayer(player)
	ArmyServer.RemovePlayer(player)
	DataManager.Release(player)
end)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

game:BindToClose(function()
	local pending = 0
	for _, player in ipairs(Players:GetPlayers()) do
		pending = pending + 1
		task.spawn(function()
			DataManager.Release(player)
			pending = pending - 1
		end)
	end
	while pending > 0 do
		task.wait(0.1)
	end
end)

---------------------------------------------------------------- Vòng lặp chính

local function step(dt)
	if not isPlaying() then
		return
	end
	DebugServer.Step(Players:GetPlayers())
	EconomyManager.StepIncome(dt, BuildingServer.Buildings)
	Buffs.Step(dt)
	CommanderServer.Step(dt)
	if phase == "Wave" then
		WaveManager.Step(dt)
	end
	CombatAI.Step(dt)
	TowerAI.Step(dt)

	if CastleServer.Health <= 0 then -- xét cả ban ngày, vì bảng Debug gọi được địch vào ban ngày
		finish("Lose")
	elseif phase == "Build" then
		if not DebugServer.FreezeDay then
			timeLeft = timeLeft - dt
		end
		if timeLeft <= 0 then
			startNight()
		end
	elseif WaveManager.Remaining() == 0 then
		surviveNight()
	end
end

local accumulator = 0
local sinceReset = 0
RunService.Heartbeat:Connect(function(dt)
	sinceReset = sinceReset + dt
	if sinceReset >= 1 then
		sinceReset = 0
		table.clear(requestCounts)
	end
	-- Bước cố định 20 lần/giây; giới hạn để không dồn bước khi server bị giật.
	local speed = DebugServer.Speed
	accumulator = math.min(accumulator + dt * speed, GameConfig.AI_STEP * 4 * speed)
	local stepped = false
	while accumulator >= GameConfig.AI_STEP do
		accumulator = accumulator - GameConfig.AI_STEP
		step(GameConfig.AI_STEP)
		stepped = true
	end
	if stepped then
		publish()
	end
end)

publish()
