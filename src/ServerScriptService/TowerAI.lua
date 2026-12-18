-- Tháp cung: quét địch gần nhất trong tầm rồi bắn.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local BuildingServer = require(script.Parent.BuildingServer)
local Buffs = require(script.Parent.Buffs)
local CombatAI = require(script.Parent.CombatAI)
local Effects = require(script.Parent.Effects)

local TowerAI = {}

local MUZZLE = Vector3.new(0, 12, 0)

local function fire(building, target)
	local from = building.position + MUZZLE
	local speed = building.config.projectileSpeed
	local damage = building.stats.damage * Buffs.TowerDamage()
	Effects.Play("Arrow", {
		from = from,
		to = target.position + Vector3.new(0, 2.5, 0),
		tower = building.model,
		speed = speed,
	})
	task.delay((target.position - from).Magnitude / speed, function()
		CombatAI.Damage(target, damage, "Arrow")
	end)
end

function TowerAI.Step(dt)
	for _, building in pairs(BuildingServer.Buildings) do
		if building.config.attack then
			building.cooldown = math.max(0, (building.cooldown or 0) - dt)
			if building.cooldown <= 0 then
				local range = building.stats.range * GameConfig.RANGE_UNIT
				local target = CombatAI.GetNearest("Enemy", building.position, range)
				if target then
					building.cooldown = building.stats.interval / Buffs.TowerAttackSpeed()
					fire(building, target)
				else
					building.cooldown = 0.2 -- không có địch thì không cần quét mỗi bước
				end
			end
		end
	end
end

return TowerAI
