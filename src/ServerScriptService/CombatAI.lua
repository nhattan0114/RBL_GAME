-- Quản lý mọi đơn vị (địch và lính đồng minh): di chuyển, tìm đường, phá tường, giao chiến.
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
local BREACH_REPATH_TIME = 3 -- đang phá tường thì vẫn thỉnh thoảng thử tìm đường khác
local BLOCKED_TIME = 0.6 -- vướng góc tường lâu hơn mức này thì mới đập
local WAYPOINT_RADIUS = 1
local SEPARATION = 2.2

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

-- Máu tối đa của quân ta thay đổi theo nhà huấn luyện; giữ nguyên tỉ lệ máu hiện tại.
local function refreshHealth(unit)
	local maxHealth = math.floor(unit.baseHealth * Buffs.UnitHealth(unit.config.class) + 0.5)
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
	model:SetAttribute("OwnerId", options.owner and options.owner.UserId or 0)
	setState(unit, "Idle")
	if team == "Enemy" then
		face(unit, Vector3.new(0, 0, 0))
	end
	model:PivotTo(CFrame.lookAt(unit.position, unit.position + unit.facing))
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

-- kind: "Arrow" có thể bị khiên đỡ hoàn toàn, "Melee" thì không.
function CombatAI.Damage(unit, amount, kind)
	if not unit.alive then
		return
	end
	if kind == "Arrow" and unit.config.blockArrow and random:NextNumber(0, 1) < unit.config.blockArrow then
		Effects.Play("Block", { position = unit.position })
		return
	end
	unit.health = unit.health - amount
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

------------------------------------------------------------------ Tấn công

local function beginAttack(unit, targetPosition)
	face(unit, targetPosition)
	setState(unit, "Attack")
	if unit.cooldown > 0 then
		return false
	end
	local speed = unit.team == "Ally" and Buffs.UnitAttackSpeed(unit.config.class) or 1
	unit.cooldown = unit.config.interval / speed
	unit.attackCount = unit.attackCount + 1
	unit.model:SetAttribute("AttackCount", unit.attackCount)
	if unit.config.slam then
		-- Giơ chùy trước, đòn đập rơi xuống sau `windup` giây.
		unit.slam = { left = unit.config.slam.windup, position = unit.position + unit.facing * unit.range * 0.75 }
	elseif unit.config.ranged then
		Effects.Play("Arrow", {
			from = unit.position + Vector3.new(0, 3, 0),
			to = targetPosition + Vector3.new(0, 2.5, 0),
			speed = 90,
		})
	else
		Effects.Play(unit.config.siege and "RamHit" or "Melee", {
			position = targetPosition, from = unit.position, weapon = unit.config.look.weapon,
		})
	end
	return not unit.config.slam -- đòn đập đất tự gây sát thương khi rơi xuống
end

local function damageOf(unit)
	return unit.team == "Ally" and unit.damage * Buffs.UnitDamage(unit.config.class) or unit.damage
end

local function attackUnit(unit, target)
	if not beginAttack(unit, target.position) then
		return
	end
	local config = unit.config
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

-- Sát thương diện rộng lên một đội, hất văng từ tâm nổ.
function CombatAI.DamageArea(team, center, radius, amount, knockback)
	for _, target in ipairs(CombatAI.GetInRadius(team, center, radius)) do
		local dx, dz = target.position.X - center.X, target.position.Z - center.Z
		local length = math.max(math.sqrt(dx * dx + dz * dz), 0.1)
		CombatAI.Damage(target, amount, "Blast")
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
	if not blockerAt(unit, x, z) then
		unit.position = Vector3.new(x, 0, z)
	end
end

-- Đẩy nhẹ các đơn vị cùng đội ra xa nhau để không chồng lên nhau.
-- Đơn vị vững (steadiness cao) giữ chỗ, đơn vị nhẹ hơn phải dạt ra.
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
				local wa, wb = 1.1 - a.config.steadiness, 1.1 - b.config.steadiness
				local push = (SEPARATION - d) * 4 * dt / d / (wa + wb)
				CombatAI.Nudge(a, dx * push * wa, dz * push * wa)
				CombatAI.Nudge(b, -dx * push * wb, -dz * push * wb)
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
		if ally and (distance <= unit.range or Navigation.IsLineClear(unit.position, ally.position, "Enemy")) then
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

-- Quyết định khi nào cần tính lại đường tới Lâu Đài.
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
	if ally and ally.alive then
		if flatDistance(unit.position, ally.position) <= unit.range then
			attackUnit(unit, ally)
		elseif moveToward(unit, ally.position, dt) then
			unit.targetUnit = nil
		end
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
		unit.targetUnit = CombatAI.GetNearest("Enemy", unit.position, unit.range)
		if not unit.targetUnit and not unit.marching then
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
	if target and not target.alive then
		target = nil
	end
	if target and flatDistance(unit.position, target.position) <= unit.range then
		attackUnit(unit, target)
		return
	end

	local goal = target and target.position or unit.home
	if not target and flatDistance(unit.position, goal) < 1.5 then
		unit.marching = nil
		unit.facing = unit.homeFacing or unit.facing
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
			unit.marching = nil -- tới nơi, hoặc không chen vào được nữa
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

BuildingServer.Changed:Connect(function()
	for _, unit in ipairs(CombatAI.Units.Ally) do
		refreshHealth(unit)
	end
end)

return CombatAI
