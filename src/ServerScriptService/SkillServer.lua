-- Kỹ năng chủ động: Mưa Tên và Đốt Hố Dầu. Hồi chiêu được kiểm tra ở server.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local BuildingServer = require(script.Parent.BuildingServer)
local CombatAI = require(script.Parent.CombatAI)
local Effects = require(script.Parent.Effects)

local SkillServer = {}

local rains = {}
local BURN_TICK = 0.5

local function isFinite(value)
	return type(value) == "number" and value == value and math.abs(value) < 10000
end

function SkillServer.ArrowRain(player, point)
	local config = GameConfig.Skills.ArrowRain
	if typeof(point) ~= "Vector3" or not isFinite(point.X) or not isFinite(point.Z) then
		return false, "Vị trí không hợp lệ"
	end
	local now = workspace:GetServerTimeNow()
	if now < (player:GetAttribute("ArrowRainReadyAt") or 0) then
		return false, "Mưa Tên đang hồi"
	end
	player:SetAttribute("ArrowRainReadyAt", now + config.cooldown)
	local center = Vector3.new(point.X, 0, point.Z)
	table.insert(rains, { center = center, ticks = config.ticks, timer = 0.5 })
	Effects.Play("ArrowRain", {
		position = center,
		radius = config.radius,
		duration = 0.5 + config.ticks * config.tickInterval,
	})
	return true
end

local function ignite(building)
	local now = workspace:GetServerTimeNow()
	if now < (building.model:GetAttribute("ReadyAt") or 0) then
		return false
	end
	local stats = building.stats
	building.burn = { remaining = stats.burnTime, timer = 0, damage = stats.burnDamage, radius = stats.burnRadius }
	building.model:SetAttribute("ReadyAt", now + stats.cooldown)
	Effects.Play("Ignite", { position = building.position, radius = stats.burnRadius, duration = stats.burnTime })
	return true
end

-- model: hố dầu cụ thể; nil: châm mọi hố dầu của người chơi đã sẵn sàng.
function SkillServer.IgniteTar(player, model)
	if model ~= nil then
		local building = BuildingServer.FromModel(model)
		if not building or not building.stats.burnDamage or not BuildingServer.CanManage(player, building) then
			return false, "Không thể đốt công trình này"
		end
		if not ignite(building) then
			return false, "Hố dầu đang hồi"
		end
		return true
	end
	local owned, count = 0, 0
	for _, building in pairs(BuildingServer.Buildings) do
		if building.stats.burnDamage and building.owner == player then
			owned = owned + 1
			if ignite(building) then
				count = count + 1
			end
		end
	end
	if owned == 0 then
		return false, "Bạn chưa có Hố Dầu nào"
	end
	if count == 0 then
		return false, "Các hố dầu đang hồi"
	end
	return true
end

local function stepRains(dt)
	local config = GameConfig.Skills.ArrowRain
	for index = #rains, 1, -1 do
		local rain = rains[index]
		rain.timer = rain.timer - dt
		if rain.timer <= 0 then
			rain.timer = rain.timer + config.tickInterval
			rain.ticks = rain.ticks - 1
			CombatAI.DamageArea("Enemy", rain.center, config.radius, config.damage, "Physical")
			if rain.ticks <= 0 then
				table.remove(rains, index)
			end
		end
	end
end

local function stepBurns(dt)
	for _, building in pairs(BuildingServer.Buildings) do
		local burn = building.burn
		if burn then
			burn.remaining = burn.remaining - dt
			burn.timer = burn.timer - dt
			if burn.timer <= 0 then
				burn.timer = burn.timer + BURN_TICK
				CombatAI.DamageArea("Enemy", building.position, burn.radius, burn.damage * BURN_TICK, "Fire")
			end
			if burn.remaining <= 0 then
				building.burn = nil
			end
		end
	end
end

function SkillServer.Step(dt)
	stepRains(dt)
	stepBurns(dt)
end

function SkillServer.ResetPlayer(player)
	player:SetAttribute("ArrowRainReadyAt", 0)
end

function SkillServer.Clear()
	table.clear(rains)
end

return SkillServer
