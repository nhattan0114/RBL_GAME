-- Quản lý mọi đơn vị (địch và lính đồng minh): di chuyển, tìm đường, phá tường, giao chiến.
-- Đơn vị là Model neo (Anchored) do server dịch chuyển; client làm mượt và diễn hoạt ảnh.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local UnitConfig = require(ReplicatedStorage.Configs.UnitConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Signal = require(ReplicatedStorage.Shared.Signal)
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
local BREACH_REPATH_TIME = 3 -- đang phá tường thì vẫn thỉnh thoảng thử tìm đường khác
local BLOCKED_TIME = 0.6 -- vướng góc tường lâu hơn mức này thì mới đập
local WAYPOINT_RADIUS = 1
local SEPARATION = 2.2

local random = Random.new()
local nextId = 0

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
	unit.root.CFrame = CFrame.lookAt(unit.position, unit.position + unit.facing)
end

local function face(unit, target)
	local dx, dz = target.X - unit.position.X, target.Z - unit.position.Z
	local length = math.sqrt(dx * dx + dz * dz)
	if length > 0.05 then
		unit.facing = Vector3.new(dx / length, 0, dz / length)
	end
end

------------------------------------------------------------------ Sinh / diệt

-- options: healthScale, power, home (điểm tập kết của lính), source (doanh trại)
function CombatAI.Spawn(team, typeName, position, options)
	options = options or {}
	local config = (team == "Enemy" and UnitConfig.Enemies or UnitConfig.Allies)[typeName]
	local power = options.power or 1
	local health = math.floor(config.health * (options.healthScale or 1) * power)
	local model = ReplicatedStorage.Assets.Units[typeName]:Clone()
	nextId = nextId + 1

	local unit = {
		id = nextId,
		team = team,
		type = typeName,
		config = config,
		damage = config.damage * power,
		health = health,
		maxHealth = health,
		model = model,
		root = model.PrimaryPart,
		position = Vector3.new(position.X, 0, position.Z),
		facing = Vector3.new(0, 0, -1),
		home = options.home,
		source = options.source,
		cooldown = 0,
		retarget = random:NextNumber(0, RETARGET_TIME),
		attackCount = 0,
		blockedFor = 0,
		pathRequest = 0,
		pathVersion = -1,
		repathIn = 0,
		alive = true,
	}
	model:SetAttribute("UnitType", typeName)
	model:SetAttribute("Team", team)
	model:SetAttribute("Health", health)
	model:SetAttribute("MaxHealth", health)
	model:SetAttribute("AttackCount", 0)
	setState(unit, "Idle")
	if team == "Enemy" then
		face(unit, Vector3.new(0, 0, 0))
	end
	model:PivotTo(CFrame.lookAt(unit.position, unit.position + unit.facing))
	model.Parent = team == "Enemy" and workspace.Enemies or workspace.Allies
	table.insert(CombatAI.Units[team], unit)
	return unit
end

local function removeUnit(unit)
	unit.alive = false
	local list = CombatAI.Units[unit.team]
	local index = table.find(list, unit)
	if index then
		table.remove(list, index)
	end
	unit.model:Destroy()
end

-- kind: "Physical" bị giáp giảm, "Magic"/"Fire" thì không.
function CombatAI.Damage(unit, amount, kind)
	if not unit.alive then
		return
	end
	if kind == "Physical" then
		amount = amount * (1 - unit.config.armor)
	end
	unit.health = unit.health - amount
	if unit.health > 0 then
		unit.model:SetAttribute("Health", unit.health)
		return
	end
	removeUnit(unit)
	Effects.Play("Death", { position = unit.position, boss = unit.config.boss })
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

function CombatAI.GetNearest(team, center, radius)
	local best, bestDistance = nil, radius
	for _, unit in ipairs(CombatAI.Units[team]) do
		local distance = flatDistance(unit.position, center)
		if distance <= bestDistance then
			best, bestDistance = unit, distance
		end
	end
	return best, bestDistance
end

function CombatAI.DamageArea(team, center, radius, amount, kind)
	for _, unit in ipairs(CombatAI.GetInRadius(team, center, radius)) do
		CombatAI.Damage(unit, amount, kind)
	end
end

function CombatAI.ClearAll()
	for _, team in ipairs({ "Enemy", "Ally" }) do
		for _, unit in ipairs(table.clone(CombatAI.Units[team])) do
			removeUnit(unit)
		end
	end
end

------------------------------------------------------------------ Tấn công

local function beginAttack(unit, targetPosition)
	face(unit, targetPosition)
	setState(unit, "Attack")
	if unit.cooldown > 0 then
		return false
	end
	unit.cooldown = unit.config.interval
	unit.attackCount = unit.attackCount + 1
	unit.model:SetAttribute("AttackCount", unit.attackCount)
	if unit.config.ranged then
		Effects.Play("Arrow", {
			from = unit.position + Vector3.new(0, 3, 0),
			to = targetPosition + Vector3.new(0, 2.5, 0),
			speed = 90,
		})
	else
		Effects.Play("Melee", { position = targetPosition })
	end
	return true
end

local function attackUnit(unit, target)
	if beginAttack(unit, target.position) then
		if unit.config.splash then
			Effects.Play("Slam", { position = target.position, radius = unit.config.splash })
			CombatAI.DamageArea(target.team, target.position, unit.config.splash, unit.damage, "Physical")
		else
			CombatAI.Damage(target, unit.damage, "Physical")
		end
	end
end

local function attackBuilding(unit, building)
	if beginAttack(unit, building.position) then
		BuildingServer.Damage(building, unit.damage * unit.config.buildingMultiplier)
	end
end

local function attackKeep(unit)
	if beginAttack(unit, Vector3.new(0, 0, 0)) then
		CombatAI.KeepDamaged:Fire(unit.damage * unit.config.buildingMultiplier)
	end
end

------------------------------------------------------------------ Di chuyển

local function speedOf(unit)
	local speed = unit.config.speed
	if unit.team == "Enemy" then
		local cx, cz = GridUtil.ToCell(unit.position.X, unit.position.Z)
		local building = BuildingServer.GetAt(cx, cz)
		if building and building.stats.slow then
			speed = speed * building.stats.slow
		end
	end
	return speed
end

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
	local step = math.min(speedOf(unit) * dt, distance)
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

local function nudge(unit, dx, dz)
	local x, z = unit.position.X + dx, unit.position.Z + dz
	if not blockerAt(unit, x, z) then
		unit.position = Vector3.new(x, 0, z)
	end
end

-- Đẩy nhẹ các đơn vị cùng đội ra xa nhau để không chồng lên nhau.
local function separate(list, dt)
	for i = 1, #list do
		local a = list[i]
		for j = i + 1, #list do
			local b = list[j]
			local dx, dz = a.position.X - b.position.X, a.position.Z - b.position.Z
			local d = math.sqrt(dx * dx + dz * dz)
			if d < SEPARATION then
				if d < 0.01 then
					dx, dz, d = random:NextNumber(-1, 1), random:NextNumber(-1, 1), 1
				end
				local push = (SEPARATION - d) * 2 * dt / d
				nudge(a, dx * push, dz * push)
				nudge(b, -dx * push, -dz * push)
			end
		end
	end
end

local function requestPath(unit, goal)
	unit.pathRequest = unit.pathRequest + 1
	local requestId = unit.pathRequest
	unit.pathVersion = BuildingServer.GridVersion
	Navigation.Request(unit.position, goal, unit.team, function(points)
		if not unit.alive or unit.pathRequest ~= requestId then
			return
		end
		unit.path = points
		unit.pathIndex = 1
		unit.noPath = points == nil
		if points then
			unit.breaching = nil -- đã có đường vòng, thôi phá tường
		end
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

local function pickEnemyTarget(unit)
	local config = unit.config
	if not config.ignoreUnits then
		local ally, distance = CombatAI.GetNearest("Ally", unit.position, config.aggro)
		if ally and (distance <= config.range or Navigation.IsLineClear(unit.position, ally.position, "Enemy")) then
			return ally, nil
		end
	end
	if config.shootsBuildings then
		local best, bestDistance = nil, config.range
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

-- Quyết định khi nào cần tính lại đường tới Nhà Chính.
local function updateEnemyPath(unit, dt)
	unit.repathIn = unit.repathIn - dt
	if unit.pathVersion == -1 then
		requestPath(unit, GridUtil.KeepGoalFrom(unit.position))
	elseif unit.pathVersion ~= BuildingServer.GridVersion then
		-- Lưới vừa thay đổi: đợi một nhịp để navmesh của Roblox cập nhật.
		if not unit.repathQueued then
			unit.repathQueued = true
			unit.repathIn = 0.3 + random:NextNumber(0, 0.3)
		elseif unit.repathIn <= 0 then
			unit.repathQueued = false
			unit.repathIn = BREACH_REPATH_TIME
			requestPath(unit, GridUtil.KeepGoalFrom(unit.position))
		end
	elseif (unit.noPath or unit.breaching) and unit.repathIn <= 0 then
		unit.repathIn = BREACH_REPATH_TIME
		requestPath(unit, GridUtil.KeepGoalFrom(unit.position))
	end
end

local function stepEnemy(unit, dt)
	local config = unit.config
	unit.retarget = unit.retarget - dt
	if unit.retarget <= 0 then
		unit.retarget = RETARGET_TIME
		unit.targetUnit, unit.targetBuilding = pickEnemyTarget(unit)
	end

	local ally = unit.targetUnit
	if ally and ally.alive then
		if flatDistance(unit.position, ally.position) <= config.range then
			attackUnit(unit, ally)
		elseif moveToward(unit, ally.position, dt) then
			unit.targetUnit = nil
		end
		return
	end

	if GridUtil.DistanceToKeep(unit.position) <= config.range then
		attackKeep(unit)
		return
	end

	local shot = unit.targetBuilding
	if shot and not shot.destroyed then
		attackBuilding(unit, shot)
		return
	end

	if not config.straight then
		updateEnemyPath(unit, dt)
	end

	if unit.breaching then
		if not unit.breaching.destroyed then
			attackBuilding(unit, unit.breaching)
			return
		end
		unit.breaching = nil
	end

	local direct = config.straight or unit.noPath
	local blocker, finished = nil, false
	if direct then
		blocker = moveToward(unit, GridUtil.KeepGoalFrom(unit.position), dt)
	elseif unit.path then
		blocker, finished = followPath(unit, dt)
		if finished then
			moveToward(unit, Vector3.new(0, 0, 0), dt)
		end
	else
		setState(unit, "Idle") -- đang chờ kết quả tìm đường
	end

	if blocker and blocker ~= "Keep" then
		unit.blockedFor = unit.blockedFor + dt
		if direct or unit.blockedFor >= BLOCKED_TIME then
			unit.blockedFor = 0
			unit.breaching = blocker
			unit.repathIn = BREACH_REPATH_TIME
		end
	else
		unit.blockedFor = 0
	end
end

------------------------------------------------------------------ AI lính đồng minh

local function stepAlly(unit, dt)
	local config = unit.config
	unit.retarget = unit.retarget - dt
	if unit.retarget <= 0 then
		unit.retarget = RETARGET_TIME
		-- Ưu tiên địch trong tầm đánh, sau đó là địch gần nhất quanh điểm tập kết.
		unit.targetUnit = CombatAI.GetNearest("Enemy", unit.position, config.range)
		if not unit.targetUnit then
			local near = CombatAI.GetNearest("Enemy", unit.position, config.aggro)
			if near and flatDistance(near.position, unit.home) <= config.aggro then
				unit.targetUnit = near
			end
		end
	end

	local target = unit.targetUnit
	if target and not target.alive then
		target = nil
	end
	if target and flatDistance(unit.position, target.position) <= config.range then
		attackUnit(unit, target)
		return
	end

	local goal = target and target.position or unit.home
	if not target and flatDistance(unit.position, goal) < 4 then
		setState(unit, "Idle")
		return
	end
	unit.repathIn = unit.repathIn - dt
	if unit.repathIn <= 0 then
		unit.repathIn = 0.8 + random:NextNumber(0, 0.4)
		requestPath(unit, goal)
	end
	if unit.path then
		local blocker, finished = followPath(unit, dt)
		if blocker or finished then
			setState(unit, "Idle")
		end
	else
		setState(unit, "Idle")
	end
end

------------------------------------------------------------------ Vòng lặp

function CombatAI.Step(dt)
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
	for _, list in pairs(CombatAI.Units) do
		separate(list, dt)
		for _, unit in ipairs(list) do
			syncTransform(unit)
		end
	end
end

return CombatAI
