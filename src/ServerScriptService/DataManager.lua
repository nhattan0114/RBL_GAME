-- Lưu tiến trình bằng DataStoreService: màn đã mở khóa, wave cao nhất, số địch đã diệt.
-- Nếu đọc dữ liệu thất bại thì KHÔNG ghi đè, tránh mất tiến trình của người chơi.
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local WaveConfig = require(ReplicatedStorage.Configs.WaveConfig)

local DataManager = {}

local MAX_ATTEMPTS = 3
local profiles = {} -- [player] = { data, loaded }

local store = nil
local storeOk, storeResult = pcall(function()
	return DataStoreService:GetDataStore(GameConfig.DATASTORE_NAME)
end)
if storeOk then
	store = storeResult
else
	warn("[DataManager] DataStore không khả dụng, tiến trình sẽ không được lưu:", storeResult)
end

local function retry(callback)
	local ok, result
	for attempt = 1, MAX_ATTEMPTS do
		ok, result = pcall(callback)
		if ok then
			return true, result
		end
		if attempt < MAX_ATTEMPTS then
			task.wait(attempt)
		end
	end
	return false, result
end

local function keyFor(player)
	return "player_" .. player.UserId
end

local function sanitize(raw)
	local data = { unlockedStage = 1, bestWaves = {}, kills = 0, wins = 0 }
	if type(raw) == "table" then
		data.unlockedStage = math.clamp(math.floor(tonumber(raw.unlockedStage) or 1), 1, #WaveConfig.Stages)
		data.kills = tonumber(raw.kills) or 0
		data.wins = tonumber(raw.wins) or 0
		if type(raw.bestWaves) == "table" then
			for stage = 1, #WaveConfig.Stages do
				data.bestWaves[stage] = tonumber(raw.bestWaves[stage]) or 0
			end
		end
	end
	for stage = 1, #WaveConfig.Stages do
		data.bestWaves[stage] = data.bestWaves[stage] or 0
	end
	return data
end

local function publish(player)
	local profile = profiles[player]
	if not profile then
		return
	end
	player:SetAttribute("UnlockedStage", profile.data.unlockedStage)
	for stage, wave in ipairs(profile.data.bestWaves) do
		player:SetAttribute("BestWave" .. stage, wave)
	end
end

function DataManager.Load(player)
	profiles[player] = { data = sanitize(nil), loaded = false }
	publish(player)
	if not store then
		return
	end
	local ok, result = retry(function()
		return store:GetAsync(keyFor(player))
	end)
	local profile = profiles[player]
	if not profile then
		return -- người chơi đã rời trong lúc tải
	end
	if ok then
		local earned = profile.data -- tiến trình có thể đã tăng trong lúc chờ
		local data = sanitize(result)
		data.unlockedStage = math.max(data.unlockedStage, earned.unlockedStage)
		data.kills = data.kills + earned.kills
		data.wins = data.wins + earned.wins
		for stage = 1, #WaveConfig.Stages do
			data.bestWaves[stage] = math.max(data.bestWaves[stage], earned.bestWaves[stage])
		end
		profile.data = data
		profile.loaded = true
		publish(player)
	else
		warn("[DataManager] Không tải được dữ liệu của", player.Name, result)
		player:SetAttribute("DataUnavailable", true)
	end
end

function DataManager.Save(player)
	local profile = profiles[player]
	if not (store and profile and profile.loaded) then
		return false
	end
	local data = profile.data
	local ok, err = retry(function()
		store:UpdateAsync(keyFor(player), function()
			return data
		end)
	end)
	if not ok then
		warn("[DataManager] Không lưu được dữ liệu của", player.Name, err)
	end
	return ok
end

function DataManager.Release(player)
	DataManager.Save(player)
	profiles[player] = nil
end

function DataManager.GetUnlockedStage(player)
	local profile = profiles[player]
	return profile and profile.data.unlockedStage or 1
end

function DataManager.AddKill(player)
	local profile = profiles[player]
	if profile then
		profile.data.kills = profile.data.kills + 1
	end
end

function DataManager.RecordWave(player, stage, wave)
	local profile = profiles[player]
	if profile and wave > profile.data.bestWaves[stage] then
		profile.data.bestWaves[stage] = wave
		publish(player)
	end
end

function DataManager.RecordWin(player, stage)
	local profile = profiles[player]
	if profile then
		profile.data.wins = profile.data.wins + 1
		-- Chỉ mở màn kế tiếp nếu chính người chơi này đã mở màn vừa thắng.
		if profile.data.unlockedStage == stage then
			profile.data.unlockedStage = math.min(#WaveConfig.Stages, stage + 1)
		end
		publish(player)
	end
end

return DataManager
