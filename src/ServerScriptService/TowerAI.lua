-- Tháp phòng thủ: tháp cung bắn địch gần nhất, máy bắn đá ném vào chỗ đông địch nhất.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local BuildingServer = require(script.Parent.BuildingServer)
local Buffs = require(script.Parent.Buffs)
local CombatAI = require(script.Parent.CombatAI)
local Effects = require(script.Parent.Effects)

local TowerAI = {}

local MUZZLE = Vector3.new(0, 12, 0)
local STONE_KNOCKBACK = 2.5
local shooters = {} -- [kiểu tấn công] = { pick, fire }

shooters.Arrow = {
	pick = function(building, range)
		return (CombatAI.GetNearest("Enemy", building.position, range))
	end,
	fire = function(building, target)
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
	end,
}

shooters.Stone = {
	-- Địch có nhiều đồng đội đứng gần nhất, bỏ qua địch đã lọt vào tầm chết.
	pick = function(building, range)
		local minRange = building.stats.minRange * GameConfig.RANGE_UNIT
		local splash = building.stats.splash * GameConfig.RANGE_UNIT
		local best, bestCount = nil, 0
		for _, enemy in ipairs(CombatAI.GetInRadius("Enemy", building.position, range)) do
			if (enemy.position - building.position).Magnitude >= minRange then
				local count = #CombatAI.GetInRadius("Enemy", enemy.position, splash)
				if enemy.config.boss then
					count = count + 3
				end
				if count > bestCount then
					best, bestCount = enemy, count
				end
			end
		end
		return best
	end,
	fire = function(building, target)
		local from = building.position + MUZZLE
		local speed = building.config.projectileSpeed
		local time = (target.position - from).Magnitude / speed
		local landing = target.position
		if target.state == "Walk" then -- ném đón đầu địch đang đi
			landing = landing + target.facing * target.config.speed * time
		end
		local radius = building.stats.splash * GameConfig.RANGE_UNIT
		local damage = building.stats.damage * Buffs.TowerDamage()
		Effects.Play("Stone", { from = from, to = landing, tower = building.model, time = time, radius = radius })
		task.delay(time, function()
			CombatAI.DamageArea("Enemy", landing, radius, damage, STONE_KNOCKBACK)
		end)
	end,
}

function TowerAI.Step(dt)
	for _, building in pairs(BuildingServer.Buildings) do
		local shooter = shooters[building.config.attack]
		if shooter then
			building.cooldown = math.max(0, (building.cooldown or 0) - dt)
			if building.cooldown <= 0 then
				local target = shooter.pick(building, building.stats.range * GameConfig.RANGE_UNIT)
				if target then
					building.cooldown = building.stats.interval / Buffs.TowerAttackSpeed()
					shooter.fire(building, target)
				else
					building.cooldown = 0.2 -- không có địch thì không cần quét mỗi bước
				end
			end
		end
	end
end

return TowerAI
