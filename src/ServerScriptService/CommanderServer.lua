-- Chỉ huy: mỗi người chơi có một, hồi sinh khi ngã xuống, có 10 cấp và 2 kỹ năng. Kỹ năng của anh hùng cũng ở đây.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local UnitConfig = require(ReplicatedStorage.Configs.UnitConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Buffs = require(script.Parent.Buffs)
local CombatAI = require(script.Parent.CombatAI)
local EconomyManager = require(script.Parent.EconomyManager)
local Effects = require(script.Parent.Effects)

local CommanderServer = {}

local commanders = {} -- [player] = { unit, respawnIn }
local storms = {} -- các trận mưa thiên thạch đang rơi: { clock, meteors = { { at, position, shown } } }
local random = Random.new()

local function spawnCommander(player)
	local ring = GameConfig.KEEP_RESERVED_CELLS * GameConfig.GRID_SIZE
	-- Mỗi người chơi đứng lệch nhau một chút trước cửa Lâu Đài.
	local index = table.find(Players:GetPlayers(), player) or 1
	local home = Vector3.new(((index - 1) % 5 - 2) * 4 + 8, 0, -ring)
	commanders[player] = { unit = CombatAI.Spawn("Ally", "Commander", home, { home = home, owner = player, facing = GridUtil.CampFacing(home) }) }
	player:SetAttribute("CommanderRespawnAt", 0)
end

function CommanderServer.Get(player)
	local entry = commanders[player]
	local unit = entry and entry.unit
	return unit and unit.alive and unit or nil
end

function CommanderServer.ResetCooldowns(player)
	for _, name in ipairs(GameConfig.SkillOrder) do
		player:SetAttribute(name .. "ReadyAt", 0)
	end
	for _, name in ipairs(GameConfig.HeroSkillOrder) do
		player:SetAttribute(name .. "ReadyAt", 0)
	end
end

-- Bắt đầu trận mới cho một người chơi (các đơn vị cũ đã được dọn trước đó).
function CommanderServer.ResetPlayer(player)
	player:SetAttribute("CommanderLevel", 1)
	CommanderServer.ResetCooldowns(player)
	spawnCommander(player)
end

function CommanderServer.Upgrade(player)
	local level = player:GetAttribute("CommanderLevel") or 1
	local cost = GameConfig.Commander.costs[level]
	if not cost or level >= GameConfig.Commander.maxLevel then
		return false, "Chỉ huy đã đạt cấp tối đa"
	end
	if not EconomyManager.TrySpend(player, cost) then
		return false, "Không đủ vàng"
	end
	player:SetAttribute("CommanderLevel", level + 1)
	local unit = CommanderServer.Get(player)
	if unit then
		Effects.Play("Upgrade", { position = unit.position })
	end
	return true
end

local casts = {}

function casts.Faith(unit)
	Buffs.StartFaith()
	Effects.Play("Faith", { position = unit.position, duration = GameConfig.Skills.Faith.duration })
end

function casts.Blessing(unit)
	local skill = GameConfig.Skills.Blessing
	local radius = skill.radius * GameConfig.RANGE_UNIT
	for _, ally in ipairs(CombatAI.GetInRadius("Ally", unit.position, radius)) do
		CombatAI.Heal(ally, ally.maxHealth * skill.heal)
	end
	Effects.Play("Blessing", { position = unit.position, radius = radius })
end

function casts.HolyAura(unit)
	local skill = GameConfig.Skills.HolyAura
	local radius = skill.radius * GameConfig.RANGE_UNIT
	for _, ally in ipairs(CombatAI.GetInRadius("Ally", unit.position, radius)) do
		CombatAI.MakeInvulnerable(ally, skill.duration)
	end
	Effects.Play("HolyAura", { position = unit.position, radius = radius })
end

function casts.ShieldWall(unit)
	CombatAI.RaiseBarrier(unit, GameConfig.Skills.ShieldWall)
	Effects.Play("ShieldWall", { position = unit.position })
end

-- Các viên rơi rải rác trong hình tròn rộng `width` quanh điểm chỉ định.
function casts.Meteor(_, point)
	local skill = GameConfig.Skills.Meteor
	local radius = skill.width * GameConfig.RANGE_UNIT / 2
	local meteors = {}
	for index = 1, skill.count do
		local angle, distance = random:NextNumber(0, 2 * math.pi), radius * math.sqrt(random:NextNumber(0, 1))
		table.insert(meteors, {
			at = skill.fall + skill.duration * (index - 1) / skill.count,
			position = Vector3.new(point.X + math.cos(angle) * distance, 0, point.Z + math.sin(angle) * distance),
		})
	end
	table.insert(storms, { clock = 0, meteors = meteors })
	Effects.Play("MeteorStorm", { position = point, radius = radius, duration = skill.duration + skill.fall })
end

local function stepStorms(dt)
	local skill = GameConfig.Skills.Meteor
	local splash = skill.splash * GameConfig.RANGE_UNIT
	for index = #storms, 1, -1 do
		local storm = storms[index]
		storm.clock = storm.clock + dt
		for _, meteor in ipairs(storm.meteors) do
			if not meteor.shown and storm.clock >= meteor.at - skill.fall then
				meteor.shown = true
				Effects.Play("Meteor", { position = meteor.position, radius = splash, time = skill.fall })
			end
		end
		while storm.meteors[1] and storm.clock >= storm.meteors[1].at do
			local meteor = table.remove(storm.meteors, 1)
			CombatAI.DamageArea("Enemy", meteor.position, splash, skill.damage * Buffs.UnitDamage("Hero"), skill.knockback, "Spell")
		end
		if #storm.meteors == 0 then
			table.remove(storms, index)
		end
	end
end

-- Nơi thi triển hợp lệ trong bản đồ, nil nếu không.
local function validTarget(point)
	local limit = GameConfig.MAP_HALF_CELLS * GameConfig.GRID_SIZE
	if typeof(point) ~= "Vector3" or not (math.abs(point.X) <= limit and math.abs(point.Z) <= limit) then
		return nil
	end
	return Vector3.new(point.X, 0, point.Z)
end

-- point: nơi thi triển, chỉ cần cho kỹ năng `targeted`.
function CommanderServer.UseSkill(player, name, point)
	local cast = type(name) == "string" and casts[name]
	if not cast then
		return false, "Kỹ năng không tồn tại"
	end
	local hero = GameConfig.Skills[name].hero
	local unit
	if hero then
		unit = CombatAI.FindOwned(player, hero)
	else
		unit = CommanderServer.Get(player)
	end
	if not unit then
		return false, hero and "Cần có " .. UnitConfig.Types[hero].displayName .. " trên chiến trường" or "Chỉ huy đang hồi sinh"
	end
	local now = workspace:GetServerTimeNow()
	if now < (player:GetAttribute(name .. "ReadyAt") or 0) then
		return false, GameConfig.Skills[name].displayName .. " đang hồi"
	end
	if GameConfig.Skills[name].targeted then
		point = validTarget(point)
		if not point then
			return false, "Hãy chọn nơi thi triển trong bản đồ"
		end
	end
	local level = player:GetAttribute("CommanderLevel") or 1
	player:SetAttribute(name .. "ReadyAt", now + GameConfig.SkillCooldown(name, level))
	cast(unit, point)
	return true
end

function CommanderServer.Step(dt)
	stepStorms(dt)
	for player, entry in pairs(table.clone(commanders)) do
		if not entry.unit.alive then
			if not entry.respawnIn then
				entry.respawnIn = GameConfig.Commander.respawnTime
				player:SetAttribute("CommanderRespawnAt", workspace:GetServerTimeNow() + entry.respawnIn)
				Effects.Notify(player, "Chỉ huy đã ngã xuống, hồi sinh sau " .. entry.respawnIn .. " giây", true)
			end
			entry.respawnIn = entry.respawnIn - dt
			if entry.respawnIn <= 0 then
				spawnCommander(player)
			end
		end
	end
end

function CommanderServer.Clear()
	commanders = {}
	storms = {}
end

function CommanderServer.RemovePlayer(player)
	local unit = CommanderServer.Get(player)
	commanders[player] = nil
	if unit then
		CombatAI.Remove(unit)
	end
end

return CommanderServer
