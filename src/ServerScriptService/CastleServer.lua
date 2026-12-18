-- Lâu Đài: máu, cấp độ 1-5 và việc nâng cấp. Lâu Đài là của chung mọi người chơi.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local EconomyManager = require(script.Parent.EconomyManager)
local Effects = require(script.Parent.Effects)
local MapBuilder = require(script.Parent.MapBuilder)

local CastleServer = { Level = 1, Health = 1 }

local model = nil

local function publish()
	model:SetAttribute("Level", CastleServer.Level)
	model:SetAttribute("MaxHealth", CastleServer.Stats().health)
	model:SetAttribute("Health", CastleServer.Health)
end

function CastleServer.Setup(keep)
	model = keep
	CastleServer.Reset()
end

function CastleServer.Stats()
	return GameConfig.Castle[CastleServer.Level]
end

function CastleServer.Reset()
	CastleServer.Level = 1
	CastleServer.Health = CastleServer.Stats().health
	MapBuilder.BuildCastle(model, 1)
	publish()
end

function CastleServer.Damage(amount)
	CastleServer.Health = math.max(0, CastleServer.Health - amount)
	publish()
end

function CastleServer.DawnRepair()
	local max = CastleServer.Stats().health
	CastleServer.Health = math.min(max, CastleServer.Health + max * GameConfig.CASTLE_DAWN_REPAIR)
	publish()
end

function CastleServer.Upgrade(player)
	local nextStats = GameConfig.Castle[CastleServer.Level + 1]
	if not nextStats then
		return false, "Lâu Đài đã đạt cấp tối đa"
	end
	if not EconomyManager.TrySpend(player, nextStats.cost) then
		return false, "Không đủ vàng"
	end
	local gained = nextStats.health - CastleServer.Stats().health
	CastleServer.Level = CastleServer.Level + 1
	CastleServer.Health = CastleServer.Health + gained
	MapBuilder.BuildCastle(model, CastleServer.Level)
	publish()
	Effects.Play("Upgrade", { position = Vector3.new(0, 0, 0), big = true })
	Effects.NotifyAll("Lâu Đài đã lên cấp " .. CastleServer.Level .. "!")
	return true
end

return CastleServer
