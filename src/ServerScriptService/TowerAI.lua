-- Tháp Tên / Tháp Phép: quét địch gần nhất trong tầm rồi bắn.
local BuildingServer = require(script.Parent.BuildingServer)
local CombatAI = require(script.Parent.CombatAI)
local Effects = require(script.Parent.Effects)

local TowerAI = {}

local MUZZLE = Vector3.new(0, 12, 0)

local function fire(building, target)
	local stats = building.stats
	local from = building.position + MUZZLE
	local travel = (target.position - from).Magnitude / building.config.projectileSpeed
	local magic = building.config.attack == "Magic"
	Effects.Play(magic and "Magic" or "Arrow", {
		from = from,
		to = target.position + Vector3.new(0, 2.5, 0),
		target = target.model,
		tower = building.model,
		speed = building.config.projectileSpeed,
		radius = stats.splash,
	})
	task.delay(travel, function()
		if magic then
			-- Đạn phép nổ ở vị trí cuối cùng của mục tiêu, kể cả khi mục tiêu đã chết.
			CombatAI.DamageArea("Enemy", target.position, stats.splash, stats.damage, "Magic")
		else
			CombatAI.Damage(target, stats.damage, "Physical")
		end
	end)
end

function TowerAI.Step(dt)
	for _, building in pairs(BuildingServer.Buildings) do
		if building.config.attack then
			building.cooldown = math.max(0, (building.cooldown or 0) - dt)
			if building.cooldown <= 0 then
				local target = CombatAI.GetNearest("Enemy", building.position, building.stats.range)
				if target then
					building.cooldown = building.stats.interval
					fire(building, target)
				end
			end
		end
	end
end

return TowerAI
