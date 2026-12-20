-- Hệ số cộng thêm cho quân ta: nhà huấn luyện, cấp Lâu Đài và kỹ năng Đức Tin.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local BuildingServer = require(script.Parent.BuildingServer)
local CastleServer = require(script.Parent.CastleServer)

local Buffs = {}

local GameState = ReplicatedStorage:WaitForChild("GameState")
local NONE = {}
local training = {} -- [nhóm lính] = thông số của nhà huấn luyện
local faithLeft = 0
local housing = 0

function Buffs.RefreshTraining()
	training = {}
	housing = 0
	for _, building in pairs(BuildingServer.Buildings) do
		if building.config.trains then
			training[building.config.trains] = building.stats
		end
		housing = housing + (building.stats.housing or 0)
	end
end
BuildingServer.Changed:Connect(Buffs.RefreshTraining)

local function faith(key)
	return faithLeft > 0 and GameConfig.Skills.Faith[key] or 0
end

-- Số lính nuôi thêm được nhờ nhà dân.
function Buffs.Housing()
	return housing
end

function Buffs.UnitDamage(class)
	return (1 + ((training[class] or NONE).damageBonus or 0)) * (1 + faith("damage"))
end

function Buffs.UnitHealth(class)
	return 1 + ((training[class] or NONE).healthBonus or 0)
end

function Buffs.UnitAttackSpeed(class)
	return (1 + ((training[class] or NONE).attackSpeed or 0)) * (1 + faith("attackSpeed"))
end

function Buffs.TowerDamage()
	return (1 + CastleServer.Stats().towerBonus) * (1 + faith("damage"))
end

function Buffs.TowerAttackSpeed()
	return 1 + faith("attackSpeed")
end

function Buffs.StartFaith()
	faithLeft = GameConfig.Skills.Faith.duration
	GameState:SetAttribute("FaithUntil", workspace:GetServerTimeNow() + faithLeft)
end

function Buffs.Step(dt)
	faithLeft = math.max(0, faithLeft - dt)
end

function Buffs.Clear()
	faithLeft = 0
	GameState:SetAttribute("FaithUntil", 0)
end

return Buffs
