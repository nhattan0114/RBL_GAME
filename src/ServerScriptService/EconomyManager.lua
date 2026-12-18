-- Toàn bộ việc cộng/trừ vàng nằm ở server. Vàng lưu trong leaderstats.Gold.
local Players = game:GetService("Players")
local Effects = require(script.Parent.Effects)

local EconomyManager = {}

local function goldValue(player)
	local stats = player:FindFirstChild("leaderstats")
	return stats and stats:FindFirstChild("Gold")
end

function EconomyManager.SetupPlayer(player)
	if player:FindFirstChild("leaderstats") then
		return
	end
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local gold = Instance.new("IntValue")
	gold.Name = "Gold"
	gold.Parent = stats
	local kills = Instance.new("IntValue")
	kills.Name = "Kills"
	kills.Parent = stats
	stats.Parent = player
end

function EconomyManager.Get(player)
	local value = goldValue(player)
	return value and value.Value or 0
end

function EconomyManager.Set(player, amount)
	local value = goldValue(player)
	if value then
		value.Value = math.max(0, math.floor(amount))
	end
end

function EconomyManager.Add(player, amount)
	EconomyManager.Set(player, EconomyManager.Get(player) + amount)
end

function EconomyManager.TrySpend(player, cost)
	if cost < 0 or EconomyManager.Get(player) < cost then
		return false
	end
	EconomyManager.Add(player, -cost)
	return true
end

-- Thưởng qua đêm: mỗi người nhận đủ.
function EconomyManager.AwardAll(amount)
	for _, player in ipairs(Players:GetPlayers()) do
		EconomyManager.Add(player, amount)
	end
end

-- Vàng tiêu diệt địch: chia đều, làm tròn lên.
function EconomyManager.AwardBounty(amount)
	local players = Players:GetPlayers()
	for _, player in ipairs(players) do
		EconomyManager.Add(player, math.ceil(amount / #players))
		local kills = player:FindFirstChild("leaderstats") and player.leaderstats:FindFirstChild("Kills")
		if kills then
			kills.Value = kills.Value + 1
		end
	end
end

-- Thu nhập từ Nhà Dân. `buildings` là danh sách bản ghi của BuildingServer.
function EconomyManager.StepIncome(dt, buildings)
	for _, building in pairs(buildings) do
		local interval = building.config.incomeInterval
		if interval and building.owner then
			building.incomeTimer = (building.incomeTimer or 0) + dt
			if building.incomeTimer >= interval then
				building.incomeTimer = building.incomeTimer - interval
				local income = building.stats.income
				EconomyManager.Add(building.owner, income)
				Effects.Play("Income", { position = building.position, amount = income })
			end
		end
	end
end

return EconomyManager
