-- Quản lý mọi đơn vị (địch và lính đồng minh): di chuyển, va chạm, leo tường, phá tường, giao chiến.
-- unit.position luôn nằm trên mặt đất (Y = 0); độ cao khi đứng trên tường nằm ở unit.lift.
-- Đơn vị là Model neo (Anchored) do server dịch chuyển; client làm mượt và diễn hoạt ảnh.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local UnitConfig = require(ReplicatedStorage.Configs.UnitConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Buffs = require(script.Parent.Buffs)
local BuildingServer = require(script.Parent.BuildingServer)
local Effects = require(script.Parent.Effects)
local Navigation = require(script.Parent.Navigation)

local CombatAI = {
	Units = { Enemy = {}, Ally = {} }, -- mảng đơn vị còn sống theo đội
	EnemyKilled = Signal.new(),
	AllyDied = Signal.new(),
	KeepDamaged = Signal.new(),
}

local RETARGET_TIME = 0.25
local WAYPOINT_RADIUS = 1
local CLIMB_RADIUS = 0.6 -- đi trên mặt tường phải bám sát tâm ô hơn
local ARRIVE_RADIUS = 1.5
local BODY_RADIUS = 1.1
local HOLD_WEIGHT = 0.35 -- đơn vị đứng giữ chỗ khó bị xê dịch hơn lúc đang đi
local SLIP = 0.6 -- đồng đội vướng nhau thì lách sang bên
local REGEN_TIME = 1
local AURA_TIME = 0.25 -- nhịp quét lại hào quang
local MANA_STEP = 5 -- chỉ gửi mana cho client theo nấc, để không đồng bộ liên tục

local random = Random.new()
local nextId = 0
local byModel = setmetatable({}, { __mode = "k" }) -- [model] = đơn vị

local function flatDistance(a, b)
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

-- Khoảng cách tới mép công trình (hình vuông).
local function distanceToBuilding(pos, building)
	local half = building.config.size * GameConfig.GRID_SIZE / 2
	local dx = math.max(math.abs(pos.X - building.position.X) - half, 0)
	local dz = math.max(math.abs(pos.Z - building.position.Z) - half, 0)
	return math.sqrt(dx * dx + dz * dz)
end

local function setState(unit, state)
	if unit.state ~= state then
		unit.state = state
		unit.model:SetAttribute("State", state)
	end
end

local function syncTransform(unit)
	local position = unit.position + Vector3.new(0, unit.lift, 0)
	unit.root.CFrame = CFrame.lookAt(position, position + unit.facing)
end

-- Độ cao mặt tường dưới một điểm, 0 nếu là mặt đất hoặc đơn vị không leo tường được.
local function wallTopAt(unit, position)
	if unit.team ~= "Ally" or not unit.config.climbsWalls then
		return 0
	end
	return BuildingServer.GetWallTop(GridUtil.ToCell(position.X, position.Z)) or 0
end

local function face(unit, target)
	local dx, dz = target.X - unit.position.X, target.Z - unit.position.Z
	local length = math.sqrt(dx * dx + dz * dz)
	if length > 0.05 then
		unit.facing = Vector3.new(dx / length, 0, dz / length)
	end
end

------------------------------------------------------------------ Sinh / diệt

-- Máu tối đa của quân ta thay đổi theo nhà huấn luyện và hào quang; giữ nguyên tỉ lệ máu hiện tại,
-- nên ra vào vùng hào quang không hồi máu mà cũng không làm lính chết.
local function refreshHealth(unit)
	local maxHealth = math.floor(unit.baseHealth * Buffs.UnitHealth(unit.config.class) + 0.5) + (unit.auraHealth or 0)
	if maxHealth ~= unit.maxHealth then
		unit.health = unit.health / unit.maxHealth * maxHealth
		unit.maxHealth = maxHealth
		unit.model:SetAttribute("MaxHealth", maxHealth)
		unit.model:SetAttribute("Health", unit.health)
	end
end

-- options: healthScale, damageScale (sức mạnh theo đêm), home (vị trí đóng quân), facing (hướng nhìn), owner (người chơi)
function CombatAI.Spawn(team, typeName, position, options)
	options = options or {}
	local config = UnitConfig.Types[typeName]
	local health = math.floor(config.health * (options.healthScale or 1) + 0.5)
	local model = ReplicatedStorage.Assets.Units[team .. "_" .. typeName]:Clone()
	nextId = nextId + 1

	local unit = {
		id = nextId,
		team = team,
		type = typeName,
		config = config,
		damage = config.damage * (options.damageScale or 1),
		range = config.range * GameConfig.RANGE_UNIT,
		baseHealth = health,
		health = health,
		maxHealth = health,
		model = model,
		root = model.PrimaryPart,
		position = Vector3.new(position.X, 0, position.Z),
		facing = options.facing or Vector3.new(0, 0, -1),
		home = options.home,
		homeFacing = options.facing or (options.home and GridUtil.CampFacing(options.home)), -- hướng nhìn khi đứng gác
		owner = options.owner,
		cooldown = 0,
		retarget = random:NextNumber(0, RETARGET_TIME),
		attackCount = 0,
		body = config.body or BODY_RADIUS * (config.look.scale or 1),
		lift = 0,
		regenIn = REGEN_TIME,
		mana = config.mana and config.mana.max,
		invulnerableFor = 0,
		barrierFor = 0,
		pathRequest = 0,
		repathIn = 0,
		alive = true,
	}
	model:SetAttribute("UnitType", typeName)
	model:SetAttribute("Team", team)
	model:SetAttribute("Health", health)
	model:SetAttribute("MaxHealth", health)
	model:SetAttribute("AttackCount", 0)
	if unit.mana then
		model:SetAttribute("Mana", unit.mana)
	end
	model:SetAttribute("OwnerId", options.owner and options.owner.UserId or 0)
	setState(unit, "Idle")
	if team == "Enemy" then
		face(unit, GridUtil.KeepGoalFrom(unit.position))
	end
	unit.lift = wallTopAt(unit, unit.position)
	syncTransform(unit)
	model:PivotTo(unit.root.CFrame)
	model.Parent = team == "Enemy" and workspace.Enemies or workspace.Allies
	table.insert(CombatAI.Units[team], unit)
	byModel[model] = unit
	if team == "Ally" then
		refreshHealth(unit)
	end
	return unit
end

function CombatAI.FromModel(model)
	local unit = typeof(model) == "Instance" and byModel[model]
	return unit and unit.alive and unit or nil
end

-- Đơn vị còn sống thuộc loại `typeName` của một người chơi (dùng cho anh hùng).
function CombatAI.FindOwned(owner, typeName)
	for _, unit in ipairs(CombatAI.Units.Ally) do
		if unit.owner == owner and unit.type == typeName then
			return unit
		end
	end
	return nil
end

-- Bỏ đơn vị khỏi trận mà không tính là bị hạ.
function CombatAI.Remove(unit)
	unit.alive = false
	local list = CombatAI.Units[unit.team]
	local index = table.find(list, unit)
	if index then
		table.remove(list, index)
	end
	unit.model:Destroy()
end

function CombatAI.Heal(unit, amount)
	if unit.alive then
		unit.health = math.min(unit.maxHealth, unit.health + amount)
		unit.model:SetAttribute("Health", unit.health)
	end
end

function CombatAI.SetHome(unit, position, facing)
	unit.home = position
	unit.homeFacing = facing or GridUtil.CampFacing(position)
	unit.targetUnit = nil
	unit.repathIn = 0
	unit.marching = true -- đi tới vị trí mới trước, chỉ đánh địch vừa tầm
end

CombatAI.MopUp = false -- WaveManager bật khi địch đã ra hết và chỉ còn vài tên

-- Sau mỗi đêm, quân còn sống quay về đúng vị trí và hướng gác đã đặt.
function CombatAI.ReturnHome()
	for _, unit in ipairs(CombatAI.Units.Ally) do
		unit.targetUnit = nil
		unit.repathIn = 0
		unit.marching = true
	end
end

-- kind: "Arrow" có thể bị khiên đỡ hoàn toàn, "Spell" được Lãnh Địa Mana giảm bớt; "Melee", "Blast" thì không.
function CombatAI.Damage(unit, amount, kind)
	if not unit.alive or unit.invulnerableFor > 0 then
		return
	end
	if kind == "Arrow" and unit.config.blockArrow and random:NextNumber(0, 1) < unit.config.blockArrow then
		Effects.Play("Block", { position = unit.position })
		return
	end
	local reduction = unit.auraReduction or 0
	if kind == "Spell" then
		reduction = math.max(reduction, unit.auraSpellReduction or 0)
	end
	unit.health = unit.health - amount * (1 - reduction)
	if unit.health > 0 then
		unit.model:SetAttribute("Health", unit.health)
		return
	end
	CombatAI.Remove(unit)
	Effects.Play("Death", { position = unit.position, siege = unit.config.siege, boss = unit.config.boss })
	if unit.team == "Enemy" then
		CombatAI.EnemyKilled:Fire(unit)
	else
		CombatAI.AllyDied:Fire(unit)
	end
end

function CombatAI.GetInRadius(team, center, radius)
	local found = {}
	for _, unit in ipairs(CombatAI.Units[team]) do
		if flatDistance(unit.position, center) <= radius then
			table.insert(found, unit)
		end
	end
	return found
end

-- accept(đơn vị): bộ lọc thêm, bỏ trống thì nhận tất cả.
function CombatAI.GetNearest(team, center, radius, accept)
	local best, bestDistance = nil, radius
	for _, unit in ipairs(CombatAI.Units[team]) do
		local distance = flatDistance(unit.position, center)
		if distance <= bestDistance and (not accept or accept(unit)) then
			best, bestDistance = unit, distance
		end
	end
	return best, bestDistance
end

function CombatAI.HealAllies()
	for _, unit in ipairs(CombatAI.Units.Ally) do
		CombatAI.Heal(unit, unit.maxHealth)
	end
end

function CombatAI.ClearAll()
	for _, team in ipairs({ "Enemy", "Ally" }) do
		for _, unit in ipairs(table.clone(CombatAI.Units[team])) do
			CombatAI.Remove(unit)
		end
	end
end

------------------------------------------------------------------ Hào quang, mana, bất tử

local auraIn = 0

-- Quét lại từ đầu mỗi nhịp: anh hùng chết hay lính đi ra khỏi vùng thì hiệu ứng tự hết.
-- Đứng trong nhiều hào quang cùng loại thì lấy mức cao nhất. Hào quang không tác dụng lên chính anh hùng.
local function refreshAuras()
	for _, unit in ipairs(CombatAI.Units.Ally) do
		unit.auraDamage, unit.auraReduction, unit.auraSpellReduction = 0, 0, 0
		unit.auraMana, unit.auraHealth, unit.auraRegen = 0, 0, 0
	end
	for _, source in ipairs(CombatAI.Units.Ally) do
		local aura = source.config.aura
		if aura then
			for _, unit in ipairs(CombatAI.GetInRadius("Ally", source.position, aura.radius * GameConfig.RANGE_UNIT)) do
				if unit ~= source then
					unit.auraDamage = math.max(unit.auraDamage, aura.damage or 0, aura.classDamage and aura.classDamage[unit.config.class] or 0)
					unit.auraReduction = math.max(unit.auraReduction, aura.reduction or 0)
					unit.auraSpellReduction = math.max(unit.auraSpellReduction, aura.spellReduction or 0)
					unit.auraRegen = math.max(unit.auraRegen, aura.regen or 0)
					unit.auraMana = math.max(unit.auraMana, aura.manaRegen or 0)
					unit.auraHealth = math.max(unit.auraHealth, aura.health or 0)
				end
			end
		end
	end
	for _, unit in ipairs(CombatAI.Units.Ally) do
		refreshHealth(unit)
	end
end

local function setMana(unit, value)
	unit.mana = math.clamp(value, 0, unit.config.mana.max)
	unit.model:SetAttribute("Mana", math.floor(unit.mana / MANA_STEP) * MANA_STEP)
end

function CombatAI.MakeInvulnerable(unit, duration)
	if unit.alive then
		unit.invulnerableFor = math.max(unit.invulnerableFor, duration)
		unit.model:SetAttribute("Invulnerable", true)
	end
end

-- Dựng trường chắn phẳng trước mặt `unit`; tấm chắn đi và xoay theo người cầm khiên.
function CombatAI.RaiseBarrier(unit, skill)
	if unit.alive then
		unit.barrierFor = skill.duration
		unit.barrierHalf = skill.width * GameConfig.RANGE_UNIT / 2
		unit.barrierOffset = skill.offset * GameConfig.RANGE_UNIT
		unit.model:SetAttribute("Barrier", true)
	end
end

-- Điểm phát bắn từ `from` tới `to` chạm trường chắn của đội `team`, nil nếu không bị cản.
-- Chỉ cản đạn bay từ mặt trước ra sau: lính đứng sau khiên vẫn được che, địch đã lọt vào trong thì không.
local function interceptShot(team, from, to)
	local best, bestTime
	for _, unit in ipairs(CombatAI.Units[team]) do
		if unit.barrierFor > 0 then
			local facing = unit.facing
			local center = unit.position + facing * unit.barrierOffset
			local before = (from.X - center.X) * facing.X + (from.Z - center.Z) * facing.Z
			local after = (to.X - center.X) * facing.X + (to.Z - center.Z) * facing.Z
			if before > 0 and after <= 0 then
				local time = before / (before - after)
				local x, z = from.X + (to.X - from.X) * time, from.Z + (to.Z - from.Z) * time
				local side = (x - center.X) * facing.Z - (z - center.Z) * facing.X
				if math.abs(side) <= unit.barrierHalf and (not best or time < bestTime) then
					best, bestTime = Vector3.new(x, 0, z), time
				end
			end
		end
	end
	return best
end

-- Quân ta tự hồi máu mỗi giây. Hào quang của Gonbal chỉ nhân phần hồi của lính, không nhân phần của anh hùng.
local function stepRegen(unit, dt)
	local flat, percent = unit.config.regen or 0, unit.config.regenPercent or 0
	if unit.team ~= "Ally" or flat + percent == 0 then
		return
	end
	unit.regenIn = unit.regenIn - dt
	if unit.regenIn <= 1e-6 then
		unit.regenIn = unit.regenIn + REGEN_TIME
		if unit.health < unit.maxHealth then
			CombatAI.Heal(unit, flat * (1 + (unit.auraRegen or 0)) + unit.maxHealth * percent)
		end
	end
end

local function stepStatus(unit, dt)
	stepRegen(unit, dt)
	if unit.barrierFor > 0 then
		unit.barrierFor = math.max(0, unit.barrierFor - dt)
		if unit.barrierFor == 0 then
			unit.model:SetAttribute("Barrier", false)
		end
	end
	if unit.invulnerableFor > 0 then
		unit.invulnerableFor = math.max(0, unit.invulnerableFor - dt)
		if unit.invulnerableFor == 0 then
			unit.model:SetAttribute("Invulnerable", false)
		end
	end
	if unit.mana and unit.mana < unit.config.mana.max then
		setMana(unit, unit.mana + unit.config.mana.regen * (1 + (unit.auraMana or 0)) * dt)
	end
end

------------------------------------------------------------------ Tấn công

-- Trả về true nếu đòn đánh tới được mục tiêu (đang hồi, cạn mana hay bị trường chắn cản thì không).
local function beginAttack(unit, targetPosition)
	face(unit, targetPosition)
	local spell = unit.config.spell
	if spell and unit.mana and unit.mana < (spell.mana or 0) then
		setState(unit, "Idle") -- cạn mana: đứng chờ hồi
		return false
	end
	setState(unit, "Attack")
	if unit.cooldown > 0 then
		return false
	end
	local speed = unit.team == "Ally" and Buffs.UnitAttackSpeed(unit.config.class) or 1
	unit.cooldown = unit.config.interval / speed
	unit.attackCount = unit.attackCount + 1
	unit.model:SetAttribute("AttackCount", unit.attackCount)
	local blockedAt = unit.config.ranged and interceptShot(unit.team == "Enemy" and "Ally" or "Enemy", unit.position, targetPosition)
	if blockedAt then
		targetPosition = blockedAt -- đạn dừng ngay tại tấm chắn
		Effects.Play("BarrierHit", { position = blockedAt, delay = flatDistance(unit.position, blockedAt) / (spell and 80 or 90) })
	end
	if unit.config.slam then
		-- Giơ chùy trước, đòn đập rơi xuống sau `windup` giây.
		unit.slam = { left = unit.config.slam.windup, position = unit.position + unit.facing * unit.range * 0.75 }
	elseif spell then
		if unit.mana then
			setMana(unit, unit.mana - (spell.mana or 0))
		end
		Effects.Play("Spell", {
			from = unit.position + Vector3.new(0, 4 + unit.lift, 0), to = targetPosition + Vector3.new(0, 2, 0),
			style = spell.style, radius = spell.splash * GameConfig.RANGE_UNIT,
		})
	elseif unit.config.ranged then
		Effects.Play("Arrow", {
			from = unit.position + Vector3.new(0, 3 + unit.lift, 0),
			to = targetPosition + Vector3.new(0, 2.5, 0),
			speed = 90,
		})
	else
		Effects.Play(unit.config.siege and "RamHit" or "Melee", {
			position = targetPosition, from = unit.position, weapon = unit.config.look.weapon,
		})
	end
	return not unit.config.slam and not blockedAt -- đòn đập đất tự gây sát thương khi rơi xuống
end

local function damageOf(unit)
	return unit.team == "Ally" and unit.damage * Buffs.UnitDamage(unit.config.class) * (1 + (unit.auraDamage or 0)) or unit.damage
end

local function attackUnit(unit, target)
	if not beginAttack(unit, target.position + Vector3.new(0, target.lift, 0)) then
		return
	end
	local config = unit.config
	if config.spell then
		CombatAI.DamageArea(target.team, target.position, config.spell.splash * GameConfig.RANGE_UNIT, damageOf(unit), config.knockback, "Spell")
		return
	end
	local amount = damageOf(unit) * (config.bonusAgainst and config.bonusAgainst[target.config.class] or 1)
	CombatAI.Damage(target, amount, config.ranged and "Arrow" or "Melee")
	-- Đẩy lùi theo hướng đòn đánh; lính cầm khiên gần như đứng yên.
	local push = config.knockback * (1 - target.config.steadiness)
	if target.alive and push > 0.05 then
		CombatAI.Nudge(target, unit.facing.X * push, unit.facing.Z * push)
	end
end

local function attackBuilding(unit, building)
	if beginAttack(unit, building.position) then
		BuildingServer.Damage(building, damageOf(unit) * unit.config.buildingMultiplier)
	end
end

local function attackKeep(unit)
	if beginAttack(unit, Vector3.new(0, 0, 0)) then
		CombatAI.KeepDamaged:Fire(damageOf(unit) * unit.config.buildingMultiplier)
	end
end

-- Sát thương diện rộng lên một đội, hất văng từ tâm nổ. kind: "Spell" nếu là đòn phép.
function CombatAI.DamageArea(team, center, radius, amount, knockback, kind)
	for _, target in ipairs(CombatAI.GetInRadius(team, center, radius)) do
		local dx, dz = target.position.X - center.X, target.position.Z - center.Z
		local length = math.max(math.sqrt(dx * dx + dz * dz), 0.1)
		CombatAI.Damage(target, amount, kind or "Blast")
		local push = knockback * (1 - target.config.steadiness)
		if target.alive and push > 0.05 then
			CombatAI.Nudge(target, dx / length * push, dz / length * push)
		end
	end
end

local function stepSlam(unit, dt)
	local slam = unit.slam
	slam.left = slam.left - dt
	if slam.left > 0 then
		return
	end
	unit.slam = nil
	local radius = unit.config.slam.radius
	Effects.Play("BossSlam", { position = slam.position, radius = radius })
	CombatAI.DamageArea("Ally", slam.position, radius, damageOf(unit), unit.config.knockback)
	local buildingDamage = damageOf(unit) * unit.config.buildingMultiplier
	local hit = {}
	for _, building in pairs(BuildingServer.Buildings) do
		if building.config.blocks and distanceToBuilding(slam.position, building) <= radius then
			table.insert(hit, building)
		end
	end
	for _, building in ipairs(hit) do
		BuildingServer.Damage(building, buildingDamage)
	end
	if GridUtil.DistanceToKeep(slam.position) <= radius then
		CombatAI.KeepDamaged:Fire(buildingDamage)
	end
end

------------------------------------------------------------------ Di chuyển

-- Công trình chặn tại điểm (x, z), bỏ qua ô đơn vị đang đứng để không bao giờ bị kẹt.
local function blockerAt(unit, x, z)
	local cx, cz = GridUtil.ToCell(x, z)
	local ox, oz = GridUtil.ToCell(unit.position.X, unit.position.Z)
	if cx == ox and cz == oz then
		return nil
	end
	if GridUtil.IsKeepCell(cx, cz) then
		return "Keep"
	end
	if unit.route and BuildingServer.GetWallTop(cx, cz) then
		return nil -- đang leo hoặc đi trên mặt tường
	end
	return BuildingServer.GetBlocker(cx, cz, unit.team)
end

-- Bước về phía `target`. Trả về công trình chặn nếu không đi được.
local function moveToward(unit, target, dt)
	local dx, dz = target.X - unit.position.X, target.Z - unit.position.Z
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance < 0.01 then
		return nil
	end
	local ux, uz = dx / distance, dz / distance
	local step = math.min(unit.config.speed * dt, distance)
	local look = step + 0.5
	face(unit, target)
	setState(unit, "Walk")

	local x, z = unit.position.X, unit.position.Z
	local blocker = blockerAt(unit, x + ux * look, z + uz * look)
	if not blocker then
		unit.position = Vector3.new(x + ux * step, 0, z + uz * step)
		return nil
	end
	-- Trượt dọc theo cạnh tường nếu chỉ vướng góc.
	if math.abs(ux) > 0.3 and not blockerAt(unit, x + (ux > 0 and look or -look), z) then
		unit.position = Vector3.new(x + ux * step, 0, z)
		return nil
	end
	if math.abs(uz) > 0.3 and not blockerAt(unit, x, z + (uz > 0 and look or -look)) then
		unit.position = Vector3.new(x, 0, z + uz * step)
		return nil
	end
	return blocker
end

function CombatAI.Nudge(unit, dx, dz)
	local x, z = unit.position.X + dx, unit.position.Z + dz
	if unit.lift > 0 and not unit.route then -- đứng gác trên tường thì không bị xô khỏi đoạn tường đó
		local cx, cz = GridUtil.ToCell(x, z)
		local ox, oz = GridUtil.ToCell(unit.position.X, unit.position.Z)
		if cx ~= ox or cz ~= oz then
			return
		end
	end
	if not blockerAt(unit, x, z) then
		unit.position = Vector3.new(x, 0, z)
	end
end

-- Mức nhường chỗ khi va chạm: càng vững thì càng ít bị xê dịch, đứng giữ chỗ thì chắc hơn lúc đang đi.
local function yieldOf(unit)
	return (1.1 - unit.config.steadiness) * (unit.state == "Walk" and 1 or HOLD_WEIGHT)
end

-- Va chạm thân người: hai đơn vị chồng lên nhau bị đẩy ra cho hết phần chồng, dù cùng đội hay khác đội,
-- nên một hàng lính chặn được đường. Đồng đội vướng nhau thì lách qua, địch thì không.
local function resolvePair(a, b)
	local reach = a.body + b.body
	local dx, dz = a.position.X - b.position.X, a.position.Z - b.position.Z
	if math.abs(dx) >= reach or math.abs(dz) >= reach or (a.lift > 0) ~= (b.lift > 0) then
		return
	end
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance >= reach then
		return
	end
	if distance < 0.01 then
		local angle = random:NextNumber(0, 2 * math.pi)
		dx, dz, distance = math.cos(angle) * 0.01, math.sin(angle) * 0.01, 0.01
	end
	local nx, nz = dx / distance, dz / distance
	if a.team == b.team then
		local aWalks, bWalks = a.state == "Walk", b.state == "Walk"
		local opposed = a.facing.X * b.facing.X + a.facing.Z * b.facing.Z < 0
		if aWalks ~= bWalks or (aWalks and opposed) then
			nx, nz = nx - nz * SLIP, nz + nx * SLIP
		end
	end
	local ya, yb = yieldOf(a), yieldOf(b)
	local push = (reach - distance) / (ya + yb)
	CombatAI.Nudge(a, nx * push * ya, nz * push * ya)
	CombatAI.Nudge(b, -nx * push * yb, -nz * push * yb)
end

local function resolveBodies()
	-- Sắp theo trục X rồi chỉ xét các đơn vị đứng gần nhau, để trận đông quân không phải so mọi cặp.
	local all, widest = {}, 0
	for _, list in ipairs({ CombatAI.Units.Enemy, CombatAI.Units.Ally }) do
		for _, unit in ipairs(list) do
			table.insert(all, { unit = unit, x = unit.position.X, id = unit.id })
			widest = math.max(widest, unit.body)
		end
	end
	table.sort(all, function(a, b)
		if a.x ~= b.x then
			return a.x < b.x
		end
		return a.id < b.id
	end)
	for i = 1, #all do
		local a = all[i]
		local limit = a.x + a.unit.body + widest
		for j = i + 1, #all do
			if all[j].x >= limit then
				break
			end
			resolvePair(a.unit, all[j].unit)
		end
	end
end

local function requestPath(unit, goal)
	unit.pathRequest = unit.pathRequest + 1
	local requestId = unit.pathRequest
	Navigation.Request(unit.position, goal, function(points)
		if not unit.alive or unit.pathRequest ~= requestId then
			return
		end
		unit.path = points
		unit.pathIndex = 1
	end)
end

-- Đi theo waypoint hiện có. Trả về blocker, và true nếu đã tới cuối đường.
local function followPath(unit, dt)
	local point = unit.path[unit.pathIndex]
	while point and flatDistance(unit.position, point) < WAYPOINT_RADIUS do
		unit.pathIndex = unit.pathIndex + 1
		point = unit.path[unit.pathIndex]
	end
	if not point then
		return nil, true
	end
	return moveToward(unit, point, dt), false
end

------------------------------------------------------------------ AI địch

local function isOnGround(unit)
	return unit.lift == 0
end

-- Địch không rời đường tiến quân để đuổi lính: chỉ đánh những gì đã vừa tầm.
local function pickEnemyTarget(unit)
	local config = unit.config
	if not config.ignoreUnits then
		-- Cận chiến không với tới cung thủ trên mặt tường.
		local ally = CombatAI.GetNearest("Ally", unit.position, unit.range, not config.ranged and isOnGround or nil)
		if ally then
			return ally, nil
		end
	end
	if config.shootsBuildings then
		local best, bestDistance = nil, unit.range
		for _, building in pairs(BuildingServer.Buildings) do
			if building.config.blocks then
				local distance = distanceToBuilding(unit.position, building)
				-- Ưu tiên tháp hơn tường khi cùng trong tầm.
				if not building.config.attack then
					distance = distance + 6
				end
				if distance <= bestDistance then
					best, bestDistance = building, distance
				end
			end
		end
		return nil, best
	end
	return nil, nil
end

-- Địch đi thẳng từ trại tới Lâu Đài, gặp công trình chắn đường thì phá chứ không đi vòng.
local function stepEnemy(unit, dt)
	if unit.slam then
		stepSlam(unit, dt)
		return
	end
	unit.retarget = unit.retarget - dt
	if unit.retarget <= 0 then
		unit.retarget = RETARGET_TIME
		unit.targetUnit, unit.targetBuilding = pickEnemyTarget(unit)
	end

	local ally = unit.targetUnit
	if ally and ally.alive and flatDistance(unit.position, ally.position) <= unit.range then
		attackUnit(unit, ally)
		return
	end

	if GridUtil.DistanceToKeep(unit.position) <= unit.range then
		attackKeep(unit)
		return
	end

	local shot = unit.targetBuilding
	if shot and not shot.destroyed then
		attackBuilding(unit, shot)
		return
	end

	if unit.breaching and not unit.breaching.destroyed then
		attackBuilding(unit, unit.breaching)
		return
	end
	local blocker = moveToward(unit, GridUtil.KeepGoalFrom(unit.position), dt)
	unit.breaching = blocker ~= "Keep" and blocker or nil
end

------------------------------------------------------------------ AI lính đồng minh

-- Leo lên tường, đi trên mặt tường hoặc leo xuống. Trả về true nếu đã đi bước này,
-- hoặc false kèm chân tường cần đi bộ tới trước.
local function stepClimb(unit, goal, onWall, goalOnWall, dt)
	if not unit.route then
		local route
		if onWall then
			route = goalOnWall and Navigation.WallRoute(unit.position, goal)
			if route then
				table.insert(route, goal)
			else
				route = Navigation.WallRoute(unit.position) -- xuống đất rồi đi tiếp
			end
		elseif goalOnWall then
			local down = Navigation.WallRoute(goal)
			local foot = down and down[#down]
			if foot and flatDistance(unit.position, foot) > ARRIVE_RADIUS then
				return false, foot
			elseif foot then
				route = {}
				for index = #down - 1, 1, -1 do
					table.insert(route, down[index])
				end
				table.insert(route, goal)
			end
		else
			return false, goal
		end
		if not route then -- tường bị vây kín, không có lối lên xuống
			unit.marching = nil
			setState(unit, "Idle")
			return true
		end
		unit.route = route
	end
	local point = unit.route[1]
	while point and flatDistance(unit.position, point) < CLIMB_RADIUS do
		table.remove(unit.route, 1)
		point = unit.route[1]
	end
	if not point or moveToward(unit, point, dt) then
		unit.route = nil
		unit.path, unit.repathIn = nil, 0 -- đường cũ tính từ trước khi leo
	end
	return true
end

local function stepAlly(unit, dt)
	local config = unit.config
	local homeOnWall = wallTopAt(unit, unit.home) > 0
	unit.retarget = unit.retarget - dt
	if unit.retarget <= 0 then
		unit.retarget = RETARGET_TIME
		-- Ưu tiên địch trong tầm đánh, sau đó là địch gần nhất quanh điểm tập kết.
		unit.targetUnit = CombatAI.GetNearest("Enemy", unit.position, unit.range)
		if not unit.targetUnit and not unit.marching and not homeOnWall then -- lính gác tường không rời tường
			local near = CombatAI.GetNearest("Enemy", unit.position, config.aggro)
			-- Không đuổi quá xa vị trí đóng quân, để giữ đội hình.
			if near and flatDistance(near.position, unit.home) <= config.aggro then
				unit.targetUnit = near
			elseif CombatAI.MopUp and config.cost then
				-- Tàn quân địch: lính rảnh tự truy kích, không đứng nhìn chúng bắn phá từ xa.
				unit.targetUnit = CombatAI.GetNearest("Enemy", unit.position, math.huge)
			end
		end
	end

	local target = unit.targetUnit
	if target and (not target.alive or homeOnWall and flatDistance(unit.position, target.position) > unit.range) then
		target = nil
	end
	if target and flatDistance(unit.position, target.position) <= unit.range then
		attackUnit(unit, target)
		return
	end

	local goal = target and target.position or unit.home
	local onWall, goalOnWall = unit.lift > 0, not target and homeOnWall
	if not target and onWall == goalOnWall and flatDistance(unit.position, goal) < ARRIVE_RADIUS then
		unit.marching = nil
		unit.route = nil
		unit.facing = unit.homeFacing or unit.facing
		setState(unit, "Idle")
		return
	end
	if onWall or goalOnWall or unit.route then
		local done
		done, goal = stepClimb(unit, goal, onWall, goalOnWall, dt)
		if done then
			return
		end
	end
	unit.repathIn = unit.repathIn - dt
	if unit.repathIn <= 0 then
		unit.repathIn = 0.8 + random:NextNumber(0, 0.4)
		requestPath(unit, goal)
	end
	if unit.path then
		local blocker, finished = followPath(unit, dt)
		if blocker or finished then
			unit.marching = nil -- tới nơi, hoặc không chen vào được nữa
			setState(unit, "Idle")
		end
	else
		setState(unit, "Idle")
	end
end

------------------------------------------------------------------ Vòng lặp

function CombatAI.Step(dt)
	auraIn = auraIn - dt
	if auraIn <= 0 then
		auraIn = AURA_TIME
		refreshAuras()
	end
	for _, list in pairs(CombatAI.Units) do
		for _, unit in ipairs(list) do
			stepStatus(unit, dt)
		end
	end
	for _, unit in ipairs(table.clone(CombatAI.Units.Enemy)) do
		if unit.alive then
			unit.cooldown = math.max(0, unit.cooldown - dt)
			stepEnemy(unit, dt)
		end
	end
	for _, unit in ipairs(table.clone(CombatAI.Units.Ally)) do
		if unit.alive then
			unit.cooldown = math.max(0, unit.cooldown - dt)
			stepAlly(unit, dt)
		end
	end
	resolveBodies()
	for _, list in pairs(CombatAI.Units) do
		for _, unit in ipairs(list) do
			unit.lift = wallTopAt(unit, unit.position)
			syncTransform(unit)
		end
	end
end

BuildingServer.Changed:Connect(function()
	for _, unit in ipairs(CombatAI.Units.Ally) do
		refreshHealth(unit)
	end
end)

return CombatAI
