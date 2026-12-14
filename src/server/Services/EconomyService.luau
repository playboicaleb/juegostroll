--!strict
--[[
	EconomyService — ModuleScript in ServerScriptService/Services

	THE GOLDEN RULE: the client never tells the server how much money it has.
	The client only says "I tapped N times". The server decides what that's worth.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Rules = require(Modules.SiestaRules)
local GameConfig = require(Modules.GameConfig)
local Net = require(Modules.Net)
local Registry = require(Modules.ServiceRegistry)
local DataManager = require(script.Parent.DataManager)

local EconomyService = {}

-- Per-player runtime state that does NOT need saving.
local runtime: { [Player]: any } = {}

-- Server-wide boost from the ServerBoost dev product.
local serverBoosts = {}

function EconomyService:onPlayerAdded(player: Player)
	EconomyService.setupPlayer(player)
	local data = DataManager.get(player)
	if not data or data.stats.retiredUpgradesRefunded then return end
	local refund = 0
	for _, upgrade in GameConfig.Upgrades do
		local levels = math.clamp(math.floor(data.upgrades[upgrade.id] or 0), 0, upgrade.maxLevel)
		for level = 0, levels - 1 do
			refund += GameConfig.upgradeCost(upgrade.id, level)
		end
	end
	data.goo += refund
	data.stats.retiredUpgradesRefunded = 1
end

function EconomyService:onPlayerRemoving(player: Player)
	EconomyService.cleanupPlayer(player)
end

function EconomyService.setupPlayer(player: Player)
	runtime[player] = {
		clickBudget = GameConfig.MaxClicksPerSecond,
		lastRefill = os.clock(),
		boostMult = 1,
		boostExpires = 0,
		lastSync = 0,
		suspicion = 0,
	}
end

function EconomyService.cleanupPlayer(player: Player)
	runtime[player] = nil
end

-- ---------------------------------------------------------- multipliers
-- Everything that scales income funnels through here so there is exactly ONE
-- place to reason about balance.
function EconomyService.getMultiplier(player: Player): number
	local data = DataManager.get(player)
	local rt = runtime[player]
	if not data or not rt then return 1 end

	local rank = GameConfig.StreetRanks[data.stats.streetRank or 0]
	local mult = if rank then rank.mult else 1

	-- rebirth
	mult *= 1 + (data.rebirths * GameConfig.Rebirth.multPerRebirth)

	-- zone
	local zone = GameConfig.Zones[data.zone] or GameConfig.Zones[1]
	mult *= zone.incomeMult

	-- pets (only equipped ones count)
	local petMult = 1
	local kiss = false
	local byUid = {}
	for _, owned in data.pets do byUid[owned.uid] = owned end
	for _, uid in data.equipped do
		local pet = byUid[uid]
		local def = pet and GameConfig.getPet(pet.id)
		if def and pet.trait and string.find(pet.trait,"besito",1,true) then kiss = true end
		if def then petMult += Rules.bonus(pet, def.mult) end
	end
	-- The trait is already in the pet bonus. Raise only the cap, once.
	local petCap = GameConfig.PetMultCap * (if kiss then Rules.TraitMult.besito else 1)
	mult *= math.min(petMult, petCap)

	-- gamepass
	if EconomyService.hasPass and EconomyService.hasPass(player, "DoubleGoo") then
		mult *= GameConfig.Gamepasses.DoubleGoo.mult
	end

	-- Roblox Premium (drives Premium Payout revenue)
	if player.MembershipType == Enum.MembershipType.Premium then
		mult *= GameConfig.PremiumMultiplier
	end

	-- timed personal boost
	if os.clock() < rt.boostExpires then mult *= rt.boostMult end

	-- server-wide boost
	local strongest = 1
	for factor,expires in serverBoosts do
		if os.clock() < expires then strongest = math.max(strongest,factor) end
	end
	mult *= strongest

	return mult
end

function EconomyService.getClickPower(player: Player): number
	local data = DataManager.get(player)
	if not data then return 0 end
	local rank = GameConfig.StreetRanks[data.stats.streetRank or 0]
	return (GameConfig.BaseClickPower + (if rank then rank.click else 0)) * EconomyService.getMultiplier(player)
end

function EconomyService.getAutoIncome(player: Player): number
	local data = DataManager.get(player)
	if not data then return 0 end
	local rank = GameConfig.StreetRanks[data.stats.streetRank or 0]
	local auto = if rank then rank.passive else 0
	if EconomyService.hasPass and EconomyService.hasPass(player, "AutoClicker") then
		auto += GameConfig.Gamepasses.AutoClicker.cps * GameConfig.BaseClickPower
	end
	return auto * EconomyService.getMultiplier(player)
end

-- Both terms already include the player's current income multiplier.
function EconomyService.farmPerSecond(player: Player): number
	return EconomyService.getClickPower(player) * GameConfig.MaxClicksPerSecond + EconomyService.getAutoIncome(player)
end

function EconomyService.addGoo(player: Player, amount: number)
	local data = DataManager.get(player)
	if not data or amount <= 0 then return end
	data.goo += amount
	data.lifetimeGoo += amount
	EconomyService.checkZone(player)
end

function EconomyService.checkZone(player: Player)
	local data = DataManager.get(player)
	if not data then return end
	for i = #GameConfig.Zones, 1, -1 do
		if data.lifetimeGoo >= GameConfig.Zones[i].requiredLifetime then
			if data.zone < i then
				data.zone = i
				Net.fireClient("ZoneUnlocked", player, i)
				local ach = Registry.tryGet("AchievementService")
				if ach then ach:setStat(player, "zonesUnlocked", i) end
			end
			break
		end
	end
end

-- ---------------------------------------------------------- clicks
-- Token-bucket rate limit. Refills at MaxClicksPerSecond, caps at 2x that so a
-- brief lag spike doesn't cost a legitimate player their taps.
function EconomyService.handleClicks(player: Player, count: any)
	local rt = runtime[player]
	if not rt then return end

	-- Strict type/sanity validation. Exploiters send strings, NaN, inf, tables.
	if typeof(count) ~= "number" then return end
	if count ~= count or count == math.huge or count < 1 then return end
	count = math.floor(math.min(count, 100))

	local now = os.clock()
	local cap = GameConfig.MaxClicksPerSecond * 2
	rt.clickBudget = math.min(cap, rt.clickBudget + (now - rt.lastRefill) * GameConfig.MaxClicksPerSecond)
	rt.lastRefill = now

	local granted = math.min(count, math.floor(rt.clickBudget))
	if granted < count then
		rt.suspicion += (count - granted)
		if rt.suspicion > 500 then
			-- Don't kick on the first offence: lag and legit macros exist.
			-- Log it, and only act on sustained abuse.
			warn(("[AntiCheat] %s sustained click overflow (%d)"):format(player.Name, rt.suspicion))
			rt.suspicion = 0
		end
	end
	if granted <= 0 then return end

	rt.clickBudget -= granted
	EconomyService.addGoo(player, granted * EconomyService.getClickPower(player))

	local ach = Registry.tryGet("AchievementService")
	if ach then ach:bump(player, "totalClicks", granted) end
end

-- ---------------------------------------------------------- street ranks
function EconomyService.buyRank(player: Player, id: number)
	local data = DataManager.get(player)
	if not data or GameConfig.nextStreetRank(data.stats.streetRank) ~= id then return end
	local rank = GameConfig.StreetRanks[id]
	if data.rebirths < rank.rebirths or data.goo < rank.cost then return end

	data.goo -= rank.cost
	data.stats.streetRank = id
	player:SetAttribute("ShopRank", id)
	local bossService = Registry.tryGet("BossService")
	if bossService then bossService.refreshCombatHealth(player) end
	Net.fireClient("RankBought", player, id, data.goo)
	local ach = Registry.tryGet("AchievementService")
	if ach then ach:bump(player, "upgradesBought", 1) end
end

-- ---------------------------------------------------------- rebirth
-- Pay for an extra (Aldo, Chacal, Gym, El Bombo) under the per-rebirth budget
-- (GameConfig.ExtrasShare). Returns what was actually paid.
function EconomyService.addExtra(player: Player, amount: number): number
	local data = DataManager.get(player)
	if not data or amount <= 0 then return 0 end
	local earned = data.stats.extrasEarned or 0
	local budget = GameConfig.rebirthCost(data.rebirths) * GameConfig.ExtrasShare
	local paid = Rules.extraPay(amount, earned, budget, GameConfig.ExtrasOverflow)
	data.stats.extrasEarned = earned + amount
	EconomyService.addGoo(player, paid)
	return paid
end

function EconomyService.rebirth(player: Player)
	local data = DataManager.get(player)
	if not data then return end
	local cost = GameConfig.rebirthCost(data.rebirths)
	if data.goo < cost then return end

	local gained = GameConfig.rebirthCrystals(data.rebirths)
	data.goo = 0
	data.upgrades = {}
	data.stats.streetRank = nil
	data.stats.extrasEarned = nil
	player:SetAttribute("ShopRank", 0)
	data.stats.bomboWeaponOwned = nil
	data.stats.bomboWeapon = nil
	data.rebirths += 1
	local bossService = Registry.tryGet("BossService")
	if bossService then task.defer(bossService.resetCombat, player) end
	data.crystals += gained
	-- NOTE: lifetimeGoo, pets and zone are deliberately preserved.
	Net.fireClient("Rebirthed", player, data.rebirths, gained)
	local ach = Registry.tryGet("AchievementService")
	if ach then ach:setStat(player, "rebirths", data.rebirths) end
end

-- ---------------------------------------------------------- boosts
function EconomyService.grantBoost(player: Player, mult: number, seconds: number)
	local rt = runtime[player]
	if not rt then return end
	-- Stack by extending time if the same multiplier, else take the better one.
	if rt.boostMult == mult and os.clock() < rt.boostExpires then
		rt.boostExpires += seconds
	else
		rt.boostMult = math.max(rt.boostMult, mult)
		rt.boostExpires = os.clock() + seconds
	end
end

function EconomyService.grantServerBoost(buyer: Player, mult: number, seconds: number)
	-- Keep purchased boosts separate from the admin x4 duration.
	serverBoosts[mult] = math.max(serverBoosts[mult] or 0, os.clock()) + seconds
	Net.fireAll("Announce", ("%s activó Bombo ×%d por %d s"):format(buyer.DisplayName,mult,seconds))
end

-- ---------------------------------------------------------- offline earnings
-- The single highest-impact retention feature in the game.
function EconomyService.applyOfflineEarnings(player: Player)
	local data = DataManager.get(player)
	if not data or data.lastLogin == 0 then return 0 end

	local elapsed = math.max(0, os.time() - data.lastLogin)
	local capped = math.min(elapsed, GameConfig.MaxOfflineHours * 3600)
	if capped < 60 then return 0 end

	local earned = EconomyService.getAutoIncome(player) * capped * GameConfig.OfflineEfficiency
	if earned <= 0 then return 0 end

	EconomyService.addGoo(player, earned)
	Net.fireClient("OfflineEarnings", player, earned, capped)
	local ach = Registry.tryGet("AchievementService")
	if ach then ach:setStat(player, "maxOfflineClaimed", capped) end
	return earned
end

-- ---------------------------------------------------------- loops
function EconomyService:start()
	Net.onServer("Click", function(player, count) EconomyService.handleClicks(player, count) end)
	Net.onServer("BuyRank", EconomyService.buyRank)
	Net.onServer("Rebirth", function(player) EconomyService.rebirth(player) end)

	-- ONE loop for every player. Never one loop per player — that is how idle
	-- games melt their servers at 30 concurrent.
	task.spawn(function()
		while true do
			local dt = task.wait(GameConfig.AutoTickRate)
			for _, player in Players:GetPlayers() do
				if DataManager.isLoaded(player) then
					local income = EconomyService.getAutoIncome(player) * dt
					if income > 0 then EconomyService.addGoo(player, income) end
				end
			end
		end
	end)

	-- Throttled state sync: 4 Hz is plenty and cuts network traffic ~15x versus
	-- firing on every change. Mobile players notice bandwidth.
	task.spawn(function()
		while true do
			task.wait(0.25)
			for _, player in Players:GetPlayers() do
				local data = DataManager.get(player)
				if data then
					Net.fireClient("StateSync", player, {
						goo = data.goo,
						crystals = data.crystals,
						rebirths = data.rebirths,
						zone = data.zone,
						clickPower = EconomyService.getClickPower(player),
						autoIncome = EconomyService.getAutoIncome(player),
						mult = EconomyService.getMultiplier(player),
					})
				end
			end
		end
	end)
end

return EconomyService
