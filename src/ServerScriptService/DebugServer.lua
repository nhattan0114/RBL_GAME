-- Lệnh debug để tự chơi thử trong Studio: tài nguyên, nhảy đêm, gọi địch, tốc độ.
-- Chỉ hoạt động trong Studio. Ngoài Studio, Remote "Debug" không được tạo và mọi lệnh bị từ chối.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local UnitConfig = require(ReplicatedStorage.Configs.UnitConfig)
local WaveConfig = require(ReplicatedStorage.Configs.WaveConfig)
local CastleServer = require(script.Parent.CastleServer)
local CombatAI = require(script.Parent.CombatAI)
local CommanderServer = require(script.Parent.CommanderServer)
local DataManager = require(script.Parent.DataManager)
local EconomyManager = require(script.Parent.EconomyManager)
local Effects = require(script.Parent.Effects)

local DebugServer = {
	Speed = 1, -- số lần nhanh hơn bình thường
	FreezeDay = false, -- dừng đếm giờ ban ngày
	NoCooldown = false, -- kỹ năng luôn sẵn sàng
}

local GameState = ReplicatedStorage:WaitForChild("GameState")
local MAX_GOLD_STEP = 100000
local MAX_ENEMIES = 300 -- tổng số địch cùng lúc, để không làm treo Studio
local SPEEDS = { [1] = true, [2] = true, [4] = true }
local match = nil -- hàm điều khiển trận do GameManager cung cấp

local function publish()
	GameState:SetAttribute("DebugSpeed", DebugServer.Speed)
	GameState:SetAttribute("DebugFreezeDay", DebugServer.FreezeDay)
	GameState:SetAttribute("DebugNoCooldown", DebugServer.NoCooldown)
	GameState:SetAttribute("DebugInvincible", CastleServer.Invincible)
end

local function isInteger(value, min, max)
	return type(value) == "number" and value >= min and value <= max and math.floor(value) == value
end

local function removeEnemies()
	for _, unit in ipairs(table.clone(CombatAI.Units.Enemy)) do
		CombatAI.Remove(unit)
	end
end

---------------------------------------------------------------- Lệnh dùng được mọi lúc

local toggles = {}

function toggles.Speed(_, speed)
	if not SPEEDS[speed] then
		return false, "Tốc độ không hợp lệ"
	end
	DebugServer.Speed = speed
	return true
end

function toggles.FreezeDay()
	DebugServer.FreezeDay = not DebugServer.FreezeDay
	return true
end

function toggles.NoCooldown()
	DebugServer.NoCooldown = not DebugServer.NoCooldown
	return true
end

function toggles.Invincible()
	CastleServer.Invincible = not CastleServer.Invincible
	return true
end

---------------------------------------------------------------- Lệnh cần đang trong trận

local commands = {}

function commands.Gold(player, amount)
	if not isInteger(amount, 1, MAX_GOLD_STEP) then
		return false, "Số vàng không hợp lệ"
	end
	EconomyManager.Add(player, amount)
	return true
end

function commands.MaxCastle()
	CastleServer.SetLevel(#GameConfig.Castle)
	return true
end

function commands.MaxCommander(player)
	player:SetAttribute("CommanderLevel", GameConfig.Commander.maxLevel)
	return true
end

-- Về ban ngày ngay trước đêm `night`, bỏ đêm đang đánh dở.
function commands.JumpToNight(_, night)
	if not isInteger(night, 1, WaveConfig.TOTAL_NIGHTS) then
		return false, "Đêm không hợp lệ"
	end
	removeEnemies()
	match.JumpToNight(night)
	return true
end

-- Bỏ hết địch còn lại; vòng lặp chính thấy hết địch sẽ tính là qua đêm.
function commands.WinNight()
	if match.Phase() ~= "Wave" then
		return false, "Chỉ dùng được trong đêm"
	end
	match.CancelSpawns()
	removeEnemies()
	return true
end

-- Hạ mọi địch đang có trên sân như khi quân ta giết, nên vẫn có vàng.
function commands.KillEnemies()
	for _, unit in ipairs(table.clone(CombatAI.Units.Enemy)) do
		CombatAI.Damage(unit, unit.maxHealth * 1000)
	end
	return true
end

function commands.Spawn(_, typeName, count, gate)
	local cell = GameConfig.SPAWN_CELLS[gate]
	if type(typeName) ~= "string" or not ReplicatedStorage.Assets.Units:FindFirstChild("Enemy_" .. typeName) then
		return false, "Loại địch không hợp lệ"
	end
	if not cell or not isInteger(count, 1, 50) then
		return false, "Yêu cầu không hợp lệ"
	end
	if #CombatAI.Units.Enemy + count > MAX_ENEMIES then
		return false, "Đã quá " .. MAX_ENEMIES .. " địch trên sân"
	end
	-- Cùng sức mạnh với địch của đêm hiện tại, hoặc đêm sắp tới nếu đang là ban ngày.
	local scale = WaveConfig.Strength(match.CombatNight())
	for index = 0, count - 1 do
		local position = Vector3.new(
			cell.x * GameConfig.GRID_SIZE + (index % 5 - 2) * 2.5,
			0,
			cell.z * GameConfig.GRID_SIZE + (math.floor(index / 5) % 5 - 2) * 2.5
		)
		CombatAI.Spawn("Enemy", typeName, position, { healthScale = scale, damageScale = scale })
	end
	if UnitConfig.Types[typeName].boss then
		Effects.Play("BossRoar", { position = Vector3.new(cell.x * GameConfig.GRID_SIZE, 0, cell.z * GameConfig.GRID_SIZE) })
	end
	return true
end

---------------------------------------------------------------- Giao tiếp với GameManager

function DebugServer.Handle(player, name, ...)
	if not RunService:IsStudio() then
		return false, "Debug chỉ dùng được trong Studio"
	end
	local toggle = type(name) == "string" and toggles[name]
	local command = type(name) == "string" and commands[name]
	if not toggle and not command then
		return false, "Lệnh debug không tồn tại"
	end
	if command and match.Phase() ~= "Build" and match.Phase() ~= "Wave" then
		return false, "Trận đấu chưa bắt đầu"
	end
	local ok, message = (toggle or command)(player, ...)
	if ok and not DataManager.RecordingPaused then
		-- Từ đây tới khi bấm Stop, thành tích không còn là thật nên không ghi nữa.
		DataManager.RecordingPaused = true
		Effects.NotifyAll("🛠 Đã dùng debug: lần chạy này không ghi kỷ lục")
	end
	publish()
	return ok, message
end

-- Trả về Remote để GameManager nối vào Handle, hoặc nil nếu không chạy trong Studio.
function DebugServer.Setup(matchControls)
	if not RunService:IsStudio() then
		return nil
	end
	match = matchControls
	publish()
	local remote = Instance.new("RemoteEvent")
	remote.Name = "Debug"
	remote.Parent = ReplicatedStorage:WaitForChild("Remotes")
	return remote
end

function DebugServer.Step(players)
	if DebugServer.NoCooldown then
		for _, player in ipairs(players) do
			CommanderServer.ResetCooldowns(player)
		end
	end
end

return DebugServer
