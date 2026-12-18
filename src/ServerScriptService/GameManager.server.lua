-- Điểm khởi động của server: dựng map, nhận Remote và điều phối trạng thái
-- Menu -> Build -> Wave -> (Build ...) -> Win / Lose.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Modules = script.Parent
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local WaveConfig = require(ReplicatedStorage.Configs.WaveConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local AssetFactory = require(Modules.AssetFactory)
local BarracksServer = require(Modules.BarracksServer)
local BuildingServer = require(Modules.BuildingServer)
local CombatAI = require(Modules.CombatAI)
local DataManager = require(Modules.DataManager)
local EconomyManager = require(Modules.EconomyManager)
local Effects = require(Modules.Effects)
local MapBuilder = require(Modules.MapBuilder)
local SkillServer = require(Modules.SkillServer)
local TowerAI = require(Modules.TowerAI)
local WaveManager = require(Modules.WaveManager)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GameState = ReplicatedStorage:WaitForChild("GameState")

AssetFactory.BuildAll()
local keep = MapBuilder.Build()

local phase = "Menu"
local stageIndex = 1
local waveIndex = 0
local timeLeft = 0
local keepHealth = 1

local function publish()
	local stage = WaveConfig.Stages[stageIndex]
	GameState:SetAttribute("Stage", stageIndex)
	GameState:SetAttribute("Wave", waveIndex)
	GameState:SetAttribute("TotalWaves", #stage.waves)
	GameState:SetAttribute("TimeLeft", math.ceil(timeLeft))
	GameState:SetAttribute("EnemiesLeft", phase == "Wave" and WaveManager.Remaining() or 0)
	GameState:SetAttribute("Phase", phase)
end

local function isPlaying()
	return phase == "Build" or phase == "Wave"
end

local function enterBuild(duration)
	phase = "Build"
	timeLeft = duration
	publish()
end

local function startStage(index)
	local stage = WaveConfig.Stages[index]
	WaveManager.Cancel()
	SkillServer.Clear()
	CombatAI.ClearAll()
	BuildingServer.ClearAll()
	stageIndex = index
	waveIndex = 0
	keepHealth = stage.keepHealth
	keep:SetAttribute("MaxHealth", keepHealth)
	keep:SetAttribute("Health", keepHealth)
	for _, player in ipairs(Players:GetPlayers()) do
		EconomyManager.Set(player, stage.startGold)
		SkillServer.ResetPlayer(player)
	end
	enterBuild(GameConfig.FIRST_BUILD_TIME)
	Effects.NotifyAll("Màn " .. index .. ": " .. stage.name .. ". Hãy xây pháo đài!")
end

local function startWave()
	waveIndex = waveIndex + 1
	phase = "Wave"
	timeLeft = 0
	WaveManager.StartWave(stageIndex, waveIndex)
	publish()
	Effects.Play("WaveStart", { wave = waveIndex })
end

local function finish(result)
	phase = result
	timeLeft = 0
	WaveManager.Cancel()
	SkillServer.Clear()
	CombatAI.ClearAll()
	for _, player in ipairs(Players:GetPlayers()) do
		if result == "Win" then
			DataManager.RecordWin(player, stageIndex)
		end
		-- Lưu trong luồng riêng vì DataStore có thể chờ lâu.
		task.spawn(DataManager.Save, player)
	end
	publish()
	Effects.Play(result, {})
end

local function completeWave()
	local stage = WaveConfig.Stages[stageIndex]
	local reward = stage.waves[waveIndex].reward
	EconomyManager.AwardAll(reward)
	for _, player in ipairs(Players:GetPlayers()) do
		DataManager.RecordWave(player, stageIndex, waveIndex)
	end
	if waveIndex >= #stage.waves then
		finish("Win")
		return
	end
	Effects.NotifyAll("Đã đẩy lùi đợt " .. waveIndex .. "! +" .. reward .. " vàng")
	enterBuild(GameConfig.BUILD_TIME)
end

---------------------------------------------------------------- Sự kiện gameplay

BuildingServer.IsAreaOccupied = function(cx, cz, size)
	for _, unit in ipairs(CombatAI.Units.Enemy) do
		local ux, uz = GridUtil.ToCell(unit.position.X, unit.position.Z)
		if ux >= cx and ux < cx + size and uz >= cz and uz < cz + size then
			return true
		end
	end
	return false
end

CombatAI.EnemyKilled:Connect(function(unit)
	EconomyManager.AwardBounty(unit.config.bounty)
	for _, player in ipairs(Players:GetPlayers()) do
		DataManager.AddKill(player)
	end
end)

CombatAI.KeepDamaged:Connect(function(amount)
	keepHealth = math.max(0, keepHealth - amount)
	keep:SetAttribute("Health", keepHealth)
end)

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

bind(Remotes.StartWave, function(player)
	if phase ~= "Build" then
		return false, "Chưa thể bắt đầu đợt mới"
	end
	local bonus = math.floor(timeLeft * GameConfig.EARLY_START_GOLD_PER_SECOND)
	if bonus > 0 and waveIndex > 0 then
		EconomyManager.AwardAll(bonus)
		Effects.NotifyAll(player.DisplayName .. " gọi đợt sớm: +" .. bonus .. " vàng")
	end
	startWave()
	return true
end)

bind(Remotes.UseSkill, whilePlaying(function(player, skillName, target)
	if skillName == "ArrowRain" then
		return SkillServer.ArrowRain(player, target)
	elseif skillName == "IgniteTar" then
		return SkillServer.IgniteTar(player, target)
	end
	return false, "Kỹ năng không tồn tại"
end))

bind(Remotes.SelectStage, function(player, index)
	if isPlaying() then
		return false, "Trận đấu đang diễn ra"
	end
	if type(index) ~= "number" or index ~= index or not WaveConfig.Stages[index] then
		return false, "Màn không tồn tại"
	end
	if index > DataManager.GetUnlockedStage(player) then
		return false, "Bạn chưa mở khóa màn này"
	end
	startStage(index)
	return true
end)

---------------------------------------------------------------- Người chơi

local function onPlayerAdded(player)
	EconomyManager.SetupPlayer(player)
	if isPlaying() then
		EconomyManager.Set(player, WaveConfig.Stages[stageIndex].startGold)
	end
	DataManager.Load(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(function(player)
	requestCounts[player] = nil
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
	EconomyManager.StepIncome(dt, BuildingServer.Buildings)
	BarracksServer.Step(dt)
	if phase == "Wave" then
		WaveManager.Step(dt)
	end
	CombatAI.Step(dt)
	TowerAI.Step(dt)
	SkillServer.Step(dt)

	if phase == "Build" then
		timeLeft = timeLeft - dt
		if timeLeft <= 0 then
			startWave()
		end
	elseif keepHealth <= 0 then
		finish("Lose")
	elseif WaveManager.Remaining() == 0 then
		completeWave()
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
	accumulator = math.min(accumulator + dt, GameConfig.AI_STEP * 4)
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
