--!strict
--[[
	GameConfig — ModuleScript
	Location: ReplicatedStorage/Modules/GameConfig

	THIS FILE IS YOUR GAME DESIGN. 95% of your balancing happens here and
	nowhere else. Shared by server and client so the UI never hardcodes numbers.
]]

local GameConfig = {}

-- ============================================================ CORE ECONOMY
GameConfig.Title = "Juegos Troll Simulator"
GameConfig.CurrencyName = "Bombo"
GameConfig.EventOwnerUserId = 402034317 -- Calepi19
GameConfig.BaseClickPower = 2
GameConfig.AutoTickRate = 1 -- seconds between passive income ticks
GameConfig.MaxOfflineHours = 8 -- cap so nobody returns to an absurd number
GameConfig.OfflineEfficiency = 0.5 -- offline earns 50% of online rate

-- Anti-cheat: max clicks we will honour per second from one player.
-- A fast human taps ~12/s. 20 gives headroom without letting autoclickers print money.
GameConfig.MaxClicksPerSecond = 20
GameConfig.ClickBatchWindow = 0.2 -- client batches taps and sends every 0.2s

-- Historical prices for the one-time refund of retired upgrades.
GameConfig.Upgrades = {
	{ id = "click",   name = "Audífonos sin batería",   baseCost = 10,   growth = 1.15, addClick = 1,  addAuto = 0,   maxLevel = 500 },
	{ id = "auto",    name = "Cargador prestado",       baseCost = 100,  growth = 1.18, addClick = 0,  addAuto = 1,   maxLevel = 500 },
	{ id = "vat",     name = "Silla gamer de plástico",     baseCost = 1500, growth = 1.22, addClick = 5,  addAuto = 3,   maxLevel = 300 },
	{ id = "reactor", name = "Router con una rayita",    baseCost = 5e4,  growth = 1.25, addClick = 0,  addAuto = 25,  maxLevel = 300 },
	{ id = "quantum", name = "Bombo cuántico", baseCost = 2e6,  growth = 1.28, addClick = 50, addAuto = 120, maxLevel = 250 },
}

-- ============================================================ ZONES
-- Gated by LIFETIME goo earned (not current goo) so rebirthing never locks a
-- player out of content they already unlocked. Zones give a flat income mult.
GameConfig.Zones = {
	{ id = 1, name = "Su cuarto",   requiredLifetime = 0,    incomeMult = 1.0 },
	{ id = 2, name = "La tienda de la esquina",   requiredLifetime = 5e3,  incomeMult = 1.5 },
	{ id = 3, name = "El reino del «ya voy»",  requiredLifetime = 2.5e5,incomeMult = 2.5 },
	{ id = 4, name = "El Wi-Fi del vecino",      requiredLifetime = 1e7,  incomeMult = 4.0 },
	{ id = 5, name = "La siesta intergaláctica",  requiredLifetime = 5e8,  incomeMult = 7.0 },
	{ id = 6, name = "La fábrica de bombo",   requiredLifetime = 2e10, incomeMult = 12.0 },
}

-- ============================================================ REBIRTH
-- Cost curve and reward curve. Multiplier is (1 + rebirths * 0.5) so the
-- second rebirth feels great and the tenth still matters.
GameConfig.Rebirth = {
	baseCost = 1e5,
	growth = 4.9,
	multPerRebirth = 0.5,
	crystalsBase = 50,
	crystalsGrowth = 1.6,
}

-- Physical combat courts surround the main street. Zone multipliers are separate.
GameConfig.AldoDistricts = {
	{ name = "Patio de los Aldos", position = Vector3.new(-33, 0.6, -112), color = Color3.fromRGB(65, 180, 142),
		health = 170, damage = 6, reward = 165 },
	{ name = "Esquina del Tanque", position = Vector3.new(33, 0.6, -112), color = Color3.fromRGB(242, 173, 76),
		health = 480, damage = 12, reward = 300 },
	{ name = "Plaza del Mercado", position = Vector3.new(-33, 0.6, 57), color = Color3.fromRGB(64, 175, 221),
		health = 1350, damage = 20, reward = 600 },
	{ name = "Patio de los Pesaos", position = Vector3.new(33, 0.6, 57), color = Color3.fromRGB(189, 111, 235),
		health = 3800, damage = 32, reward = 1200 },
}

-- ============================================================ PETS
-- Odds are PUBLISHED in the UI. This is both a Roblox policy expectation for
-- paid randomisation and, practically, a trust signal that increases spend.
GameConfig.EggCost = 75000 -- earned Bombo (minimum; see GameConfig.eggCost)
-- A box costs this share of your next rebirth, so boxes can't be spammed late.
GameConfig.EggCostShare = 0.02
-- Progression lock (~3 h of active play to 10 rebirths, see AGENTS.md):
-- equipped pets add at most this total multiplier...
GameConfig.PetMultCap = 3
-- ...and Aldos, Chacales, Gym and El Bombo pay in full only up to this share
-- of the next rebirth's cost per rebirth; past it they pay ExtrasOverflow.
GameConfig.ExtrasShare = 0.35
GameConfig.ExtrasOverflow = 0.1
GameConfig.BoxRebirths = 3
GameConfig.EggCooldown = 3 -- seconds
GameConfig.MaxPets = 20
GameConfig.BasePetSlots = 3
GameConfig.GamepassPetSlots = 5 -- extra

-- Admin event "Tacos" (Cabina → ⚡ Comandos → 🌮 Lluvia de tacos, or ;tacos).
-- While it lasts, new pets have `traitChance` of getting the "taco" trait
-- (multiplier in SiestaRules.TraitMult). Songs are tried in order until one loads.
-- "🗺️ Mapas" panel (MapService). `spawn` is the name of the part to land on.
GameConfig.Maps = {
	{ id = "siesta", name = "La Siesta", spawn = "Spawn", open = true },
	{ id = "stmary", name = "St Mary", spawn = "Destino", open = false },
}

-- Pets obtained while the Chacales de Tauro are out (workspace.TauroUntil)
-- have this chance of the "toro" trait (🐂, multiplier in SiestaRules).
GameConfig.ToroTraitChance = 0.35

GameConfig.TacoEvent = {
	seconds = 95, -- the song is 1:35
	traitChance = 0.6,
	songIds = { 142376088, 737724165 }, -- "It's Raining Tacos" (Parry Gripp's upload first)
}

GameConfig.Rarities = {
	Common    = { weight = 6000, colour = Color3.fromRGB(180, 180, 180) },
	Rare      = { weight = 3000, colour = Color3.fromRGB(70, 150, 255) },
	Epic      = { weight = 900,  colour = Color3.fromRGB(180, 90, 255) },
	Legendary = { weight = 100,  colour = Color3.fromRGB(255, 190, 60) },
}

GameConfig.BoxPets = {
	{ id = "paolo_fish", weight = 8800, asset = 958850607 },
	{ id = "ronnie", weight = 1100, asset = 2374012960 },
	{ id = "apple_pig", weight = 100, asset = 130566709868016 },
}

GameConfig.HealthPerRebirth = 10

-- IDs 1–3 keep their old meaning in saved profiles.
GameConfig.StreetRankOrder = { 4, 5, 1, 6, 2, 9, 7, 10, 11, 12, 13, 3, 8 }
GameConfig.StreetRanks = {
	[4] = { name = "Vecino", mult = 1.15, health = 5, cost = 120, rebirths = 0, click = 1, passive = 0, damage = 1.05 },
	[5] = { name = "Chamaco de la Esquina", mult = 1.35, health = 12, cost = 700, rebirths = 0, click = 3, passive = 1, damage = 1.10 },
	[1] = { name = "Chacal", mult = 2, health = 25, cost = 6500, rebirths = 0, click = 7, passive = 4, damage = 1.18 },
	[6] = { name = "Guardián de la Cuadra", mult = 2.5, health = 40, cost = 45000, rebirths = 1, click = 16, passive = 9, damage = 1.28 },
	[2] = { name = "Pesao del Bloque", mult = 3, health = 60, cost = 350000, rebirths = 3, click = 32, passive = 20, damage = 1.40 },
	[9] = { name = "El de la Esquina", mult = 3.5, health = 72, cost = 1500000, rebirths = 4, click = 85, passive = 60, damage = 1.48 },
	[7] = { name = "Patrón del Barrio", mult = 4, health = 85, cost = 6000000, rebirths = 5, click = 180, passive = 140, damage = 1.55 },
	[10] = { name = "Duro de La Siesta", mult = 4.3, health = 91, cost = 25000000, rebirths = 6, click = 520, passive = 390, damage = 1.60 },
	[11] = { name = "Jefe de la Cuadra", mult = 4.6, health = 97, cost = 100000000, rebirths = 7, click = 1450, passive = 970, damage = 1.64 },
	[12] = { name = "El del Mando", mult = 4.8, health = 102, cost = 300000000, rebirths = 8, click = 3700, passive = 2400, damage = 1.68 },
	[13] = { name = "Vieja Escuela", mult = 4.9, health = 106, cost = 1400000000, rebirths = 9, click = 8500, passive = 5000, damage = 1.72 },
	[3] = { name = "Leyenda del Barrio", mult = 5, health = 110, cost = 6000000000, rebirths = 10, click = 11000, passive = 7000, damage = 1.75 },
	[8] = { name = "Dueño de La Siesta", mult = 7, health = 155, cost = 45000000000, rebirths = 12, click = 20000, passive = 14000, damage = 2 },
}

function GameConfig.streetRankLevel(id: number?): number
	return table.find(GameConfig.StreetRankOrder, id or 0) or 0
end

function GameConfig.nextStreetRank(id: number?): number?
	return GameConfig.StreetRankOrder[GameConfig.streetRankLevel(id) + 1]
end

GameConfig.Pets = {
	{ id = "paolo_fish", name = "Peces muertos de Paolo", rarity = "Common", mult = 0.06, icon = "" },
	{ id = "ronnie", name = "Ronnie", rarity = "Rare", mult = 0.45, icon = "" },
	{ id = "apple_pig", name = "Cerdito con manzana", rarity = "Legendary", mult = 2.0, icon = "" },

	{ id = "green_blob",  name = "Calcetín perdido",   rarity = "Common",    mult = 0.10, icon = "rbxassetid://0" },
	{ id = "blue_blob",   name = "Control sin pilas",    rarity = "Common",    mult = 0.12, icon = "rbxassetid://0" },
	{ id = "mud_blob",    name = "Chancleta fugitiva",     rarity = "Common",    mult = 0.15, icon = "rbxassetid://0" },
	{ id = "spark_slime", name = "Spark Slime",  rarity = "Rare",      mult = 0.35, icon = "rbxassetid://0" },
	{ id = "frost_slime", name = "Frost Slime",  rarity = "Rare",      mult = 0.40, icon = "rbxassetid://0" },
	{ id = "magma_slime", name = "Magma Slime",  rarity = "Rare",      mult = 0.45, icon = "rbxassetid://0" },
	{ id = "prism_slime", name = "Prism Slime",  rarity = "Epic",      mult = 1.00, icon = "rbxassetid://0" },
	{ id = "storm_slime", name = "Storm Slime",  rarity = "Epic",      mult = 1.20, icon = "rbxassetid://0" },
	{ id = "void_slime",  name = "Void Slime",   rarity = "Legendary", mult = 3.50, icon = "rbxassetid://0" },
	{ id = "gold_slime",  name = "Golden Slime", rarity = "Legendary", mult = 5.00, icon = "rbxassetid://0" },
}

-- ============================================================ DAILY REWARDS
GameConfig.DailyRewards = {
	{ day = 1, crystals = 100,  boost = nil },
	{ day = 2, crystals = 200,  boost = nil },
	{ day = 3, crystals = 400,  boost = { mult = 2, seconds = 600 } },
	{ day = 4, crystals = 800,  boost = nil },
	{ day = 5, crystals = 1500, boost = { mult = 2, seconds = 900 } },
	{ day = 6, crystals = 2500, boost = nil },
	{ day = 7, crystals = 5000, boost = { mult = 3, seconds = 1800 }, guaranteedRarity = "Legendary" },
}

-- ============================================================ MONETIZATION
-- REPLACE every 0 with your real asset IDs from the Creator Dashboard.
GameConfig.Gamepasses = {
	DoubleGoo    = { id = 0, mult = 2,    label = "2x Bombo",        price = 199 },
	AutoClicker  = { id = 0, cps = 10,    label = "Auto Clicker",  price = 149 },
	VIP          = { id = 0, luck = 2,    label = "VIP",           price = 399 },
	PetSlots     = { id = 0,              label = "+5 Pet Slots",  price = 299 },
	LuckyEgg     = { id = 0, luck = 1.5,  label = "Lucky Egg",     price = 349 },
	FastRebirth  = { id = 0,              label = "Fast Rebirth",  price = 249 },
}

GameConfig.Products = {
	Crystals1k   = { id = 0, crystals = 1000,  price = 99 },
	Crystals6k   = { id = 0, crystals = 6000,  price = 499 },
	Crystals15k  = { id = 0, crystals = 15000, price = 999 },
	Boost3x      = { id = 0, boost = { mult = 3, seconds = 1800 }, price = 79 },
	ServerBoost  = { id = 0, serverBoost = { mult = 2, seconds = 900 }, price = 199 },
	InstantRebirth = { id = 0, price = 149 },
	SkipEggCd    = { id = 0, price = 49 },
}

GameConfig.PremiumMultiplier = 1.25 -- Premium Payout incentive

-- ============================================================ HELPERS
function GameConfig.getUpgrade(id: string)
	for _, u in GameConfig.Upgrades do
		if u.id == id then return u end
	end
	return nil
end

function GameConfig.upgradeCost(id: string, level: number): number
	local u = GameConfig.getUpgrade(id)
	if not u then return math.huge end
	return math.floor(u.baseCost * (u.growth ^ level))
end

function GameConfig.rebirthCost(rebirths: number): number
	local r = GameConfig.Rebirth
	return math.floor(r.baseCost * (r.growth ^ rebirths))
end

function GameConfig.eggCost(rebirths: number): number
	return math.max(GameConfig.EggCost, math.floor(GameConfig.rebirthCost(rebirths) * GameConfig.EggCostShare))
end

function GameConfig.rebirthCrystals(rebirths: number): number
	local r = GameConfig.Rebirth
	return math.floor(r.crystalsBase * (r.crystalsGrowth ^ rebirths))
end

function GameConfig.getPet(id: string)
	for _, p in GameConfig.Pets do
		if p.id == id then return p end
	end
	return nil
end

table.freeze(GameConfig)
return GameConfig
