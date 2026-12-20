-- Chỉ huy: mỗi người chơi có một, hồi sinh khi ngã xuống, có 10 cấp và 2 kỹ năng.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Buffs = require(script.Parent.Buffs)
local CombatAI = require(script.Parent.CombatAI)
local EconomyManager = require(script.Parent.EconomyManager)
local Effects = require(script.Parent.Effects)

local CommanderServer = {}

local commanders = {} -- [player] = { unit, respawnIn }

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

-- Bắt đầu trận mới cho một người chơi (các đơn vị cũ đã được dọn trước đó).
function CommanderServer.ResetPlayer(player)
	player:SetAttribute("CommanderLevel", 1)
	for _, name in ipairs(GameConfig.SkillOrder) do
		player:SetAttribute(name .. "ReadyAt", 0)
	end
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

function CommanderServer.UseSkill(player, name)
	local cast = type(name) == "string" and casts[name]
	if not cast then
		return false, "Kỹ năng không tồn tại"
	end
	local unit = CommanderServer.Get(player)
	if not unit then
		return false, "Chỉ huy đang hồi sinh"
	end
	local now = workspace:GetServerTimeNow()
	if now < (player:GetAttribute(name .. "ReadyAt") or 0) then
		return false, GameConfig.Skills[name].displayName .. " đang hồi"
	end
	local level = player:GetAttribute("CommanderLevel") or 1
	player:SetAttribute(name .. "ReadyAt", now + GameConfig.SkillCooldown(name, level))
	cast(unit)
	return true
end

function CommanderServer.Step(dt)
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
end

function CommanderServer.RemovePlayer(player)
	local unit = CommanderServer.Get(player)
	commanders[player] = nil
	if unit then
		CombatAI.Remove(unit)
	end
end

return CommanderServer
