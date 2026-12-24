-- Lưu thành tích bằng DataStoreService: đêm cao nhất đã sống sót, số lần thắng, số địch đã diệt.
-- Nếu đọc dữ liệu thất bại thì KHÔNG ghi đè, tránh mất tiến trình của người chơi.
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)

local DataManager = {
	RecordingPaused = false, -- DebugServer bật: không ghi thêm thành tích, dữ liệu cũ vẫn giữ nguyên
}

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
	raw = type(raw) == "table" and raw or {}
	return {
		bestNight = tonumber(raw.bestNight) or 0,
		kills = tonumber(raw.kills) or 0,
		wins = tonumber(raw.wins) or 0,
	}
end

local function publish(player)
	local profile = profiles[player]
	if profile then
		player:SetAttribute("BestNight", profile.data.bestNight)
		player:SetAttribute("Wins", profile.data.wins)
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
		data.bestNight = math.max(data.bestNight, earned.bestNight)
		data.kills = data.kills + earned.kills
		data.wins = data.wins + earned.wins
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

function DataManager.AddKill(player)
	local profile = profiles[player]
	if profile and not DataManager.RecordingPaused then
		profile.data.kills = profile.data.kills + 1
	end
end

function DataManager.RecordNight(player, night)
	local profile = profiles[player]
	if profile and not DataManager.RecordingPaused and night > profile.data.bestNight then
		profile.data.bestNight = night
		publish(player)
	end
end

function DataManager.RecordWin(player)
	local profile = profiles[player]
	if profile and not DataManager.RecordingPaused then
		profile.data.wins = profile.data.wins + 1
		publish(player)
	end
end

return DataManager
