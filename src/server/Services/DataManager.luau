--!strict
--[[
	DataManager — ModuleScript inside ServerScriptService/Services

	Responsibilities:
	  * Load / create profile with a SESSION LOCK (prevents the #1 cause of
	    item duplication: the same player loaded on two servers at once).
	  * Autosave every 60s, save on leave, save on shutdown (BindToClose).
	  * Retry with backoff. Never overwrite good data with a failed load.

	Why not ProfileService? You can use it and it's excellent. This is a
	dependency-free version so you can paste it and go. It implements the same
	core ideas: session locking, reconciliation, and safe shutdown.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local DataManager = {}

local STORE_NAME = "SlimeFactory_v1" -- bump the version to wipe data during testing
local AUTOSAVE_INTERVAL = 60
local LOCK_TIMEOUT = 60 * 5 -- a lock older than this is considered stale

local store = DataStoreService:GetDataStore(STORE_NAME)

local Rules = require(game:GetService("ReplicatedStorage").Modules.SiestaRules)
local decisions = DataStoreService:GetDataStore("SiestaTrades_v1")
local busy, saving, uncertain = {}, {}, {}

local profiles: { [Player]: any } = {}
local loaded: { [Player]: boolean } = {}

-- The single source of truth for what a save file looks like.
local TEMPLATE = {
	goo = 0,
	lifetimeGoo = 0,
	crystals = 0,
	rebirths = 0,
	upgrades = {},        -- [upgradeId] = level
	pets = {},            -- array of { id = string, uid = string }
	equipped = {},        -- array of uid
	zone = 1,
	lastLogin = 0,
	dailyStreak = 0,
	lastDailyClaim = 0,
	totalPlaytime = 0,
	purchaseHistory = {}, -- [receiptId] = true  (idempotency for dev products)
	redeemedCodes = {},   -- [code] = true

	-- framework additions
	stats = {},             -- [statKey] = number   (drives achievements + cosmetics)
	achievements = {},      -- [achievementId] = unlockTimestamp
	cosmetics = {},         -- [cosmeticId] = true
	equippedCosmetics = {}, -- [category] = cosmeticId
	settings = {},          -- [settingKey] = value
	inventory = {},         -- [kind] = { items }
	seasonProgress = {},    -- [seasonId] = points

	version = 2,
}

-- Fills in any keys added in a later update without touching existing values.
local function reconcile(data: any): any
	for key, default in TEMPLATE do
		if data[key] == nil then
			data[key] = if typeof(default) == "table" then table.clone(default) else default
		end
	end
	return data
end

local function keyFor(player: Player): string
	return "p_" .. player.UserId
end

local function retry<T>(fn: () -> T, attempts: number): (boolean, T?)
	local lastErr
	for i = 1, attempts do
		local ok, result = pcall(fn)
		if ok then return true, result end
		lastErr = result
		task.wait(2 ^ i) -- exponential backoff: 2s, 4s, 8s
	end
	warn("[DataManager] all attempts failed:", lastErr)
	return false, nil
end

-- An interrupted trade has the same immutable decision on both profiles.
-- Recovery seals an undecided exchange as aborted before exposing either pet.
local function decide(id, decision)
	return retry(function()
		return decisions:UpdateAsync(id, function(old) return old or decision end)
	end, 3)
end

function DataManager.load(player: Player)
	local key = keyFor(player)
	local jobId = game.JobId ~= "" and game.JobId or "studio"

	local ok, result = retry(function()
		return store:UpdateAsync(key, function(old)
			old = old or table.clone(TEMPLATE)

			-- SESSION LOCK CHECK
			local lock = old.__lock
			if lock and lock.jobId ~= jobId and (os.time() - lock.at) < LOCK_TIMEOUT then
				return nil -- abort the write; another live server owns this profile
			end

			old.__lock = { jobId = jobId, at = os.time() }
			return old
		end)
	end, 4)

	if not ok or result == nil then
		-- Could not acquire the lock. Kick rather than run on unsaveable data —
		-- this is what stops duplication and rollback complaints.
		player:Kick("Your save is still active on another server. Please rejoin in ~30 seconds.")
		return nil
	end

	local data = reconcile(result)
	local pending = data.pendingTrade
	if pending then
		local resolved, outcome = decide(pending.id, "abort")
		if resolved and outcome == "commit" then
			if pending.after then
				data.pets = pending.after
			else
				-- Recover pre-multi-trade saves too.
				resolved = Rules.replace(data, pending.uid, pending.incoming)
			end
		end
		if not resolved then
			player:Kick("Intercambio pendiente. Vuelve a entrar en unos minutos.")
			return nil
		end
		data.pendingTrade = nil
	end
	-- Save the marker and backup with the pets before allowing any trades.
	if player.UserId == 402034317 and game.GameId == 10786550017 and not RunService:IsStudio() and not data.pigGiftV1 then
		local config = require(game:GetService("ReplicatedStorage").Modules.GameConfig)
		Rules.pigGift(data,config.MaxPets,function() return game:GetService("HttpService"):GenerateGUID(false) end)
		local saved, snapshot = retry(function()
			return store:UpdateAsync(key,function(old)
				if not old or not old.__lock or old.__lock.jobId ~= jobId then return nil end
				return if old.pigGiftV1 then old else data
			end)
		end,3)
		if not saved or not snapshot then
			player:Kick("No se pudo guardar el regalo. Vuelve a entrar.")
			return nil
		end
		data = snapshot
	end
	for _,pet in data.pets do
		if Rules.boundGift(pet,player.UserId) then pet.boundTo = player.UserId end
	end
	data.__lock = nil
	profiles[player] = data
	loaded[player] = true
	return data
end

function DataManager.get(player: Player): any?
	return profiles[player]
end

function DataManager.isLoaded(player: Player): boolean
	return loaded[player] == true
end

local function writeProfile(player: Player, releaseLock: boolean?, pending: any?)
	local data = profiles[player]
	if not data then return end
	local key = keyFor(player)
	local jobId = game.JobId ~= "" and game.JobId or "studio"

	local snapshot = table.clone(data)
	snapshot.lastLogin = os.time()
	snapshot.pendingTrade = pending
	snapshot.pets = table.clone(data.pets)
	snapshot.equipped = table.clone(data.equipped)
	local ok, result = retry(function()
		return store:UpdateAsync(key, function(old)
			if pending and (not old or not old.__lock or old.__lock.jobId ~= jobId) then return nil end
			-- Only write if we still own the lock (or nobody does).
			if old and old.__lock and old.__lock.jobId ~= jobId then
				local age = os.time() - old.__lock.at
				if age < LOCK_TIMEOUT then return nil end
			end
			snapshot.__lock = if releaseLock then nil else { jobId = jobId, at = os.time() }
			return snapshot
		end)
	end, 3)
	return ok and result ~= nil
end

function DataManager.trading(player)
	return busy[player] or uncertain[player]
end

function DataManager.save(player: Player, releaseLock: boolean?)
	while busy[player] or saving[player] do task.wait() end
	if uncertain[player] then return end
	saving[player] = true
	writeProfile(player, releaseLock, nil)
	saving[player] = nil
end

-- Validate both final collections before either write. Keep untraded pets in order.
local function afterTrade(data,outgoing,incoming,userId)
	local cap = require(game:GetService("ReplicatedStorage").Modules.GameConfig).MaxPets
	if #outgoing>Rules.TradeSlots or Rules.slotsAfter(data.pets,outgoing,incoming,userId)>cap then return nil end
	local remove,seen,result = {},{},{}
	for _,pet in outgoing do
		if Rules.boundGift(pet,userId) or remove[pet.uid] or Rules.find(data,pet.uid) ~= pet then return nil end
		remove[pet.uid] = true
	end
	-- Bind on the receiving snapshot only. An aborted write leaves the giver untouched.
	incoming = table.clone(incoming)
	for index,pet in incoming do
		if Rules.boundGift(pet,userId) then
			local copy = table.clone(pet)
			copy.boundTo = userId
			incoming[index] = copy
		end
	end
	local i = 1
	for _,pet in data.pets do
		seen[pet.uid] = true
		if not remove[pet.uid] then table.insert(result,pet)
		elseif incoming[i] then
			table.insert(result,incoming[i])
			i += 1
		end
	end
	for _,pet in incoming do
		if seen[pet.uid] then return nil end
		seen[pet.uid] = true
	end
	for j=i,#incoming do table.insert(result,incoming[j]) end
	return result
end

function DataManager.exchange(a, b, left, right, id)
	for _, p in {a, b} do
		if saving[p] or DataManager.trading(p) or not profiles[p] or p.Parent ~= Players then return false end
	end
	local x, y = profiles[a], profiles[b]
	if #left+#right == 0 then return false end
	local nextX,nextY = afterTrade(x,left,right,a.UserId),afterTrade(y,right,left,b.UserId)
	if not nextX or not nextY then return false end
	busy[a], busy[b] = true, true
	local committed = false
	if writeProfile(a, false, {id=id, after=nextX})
		and writeProfile(b, false, {id=id, after=nextY}) then
		local known, result = decide(id, "commit")
		if not known then
			-- Never overwrite the prepared snapshots on an ambiguous timeout.
			uncertain[a], uncertain[b] = true, true
			for _, p in {a,b} do p:Kick("Verificando intercambio. Vuelve en unos minutos.") end
		elseif result == "commit" then
			x.pets,y.pets = nextX,nextY
			committed = true
		end
	end
	busy[a], busy[b] = nil, nil
	return committed
end

function DataManager.release(player: Player)
	DataManager.save(player, true)
	profiles[player] = nil
	loaded[player] = nil
	uncertain[player] = nil
end

function DataManager:init()
	Players.PlayerRemoving:Connect(function(player)
		DataManager.release(player)
	end)

	-- Autosave loop, staggered so 30 players don't hit the datastore in one frame.
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			for _, player in Players:GetPlayers() do
				if profiles[player] then
					DataManager.save(player, false)
					task.wait(0.3)
				end
			end
		end
	end)

	-- Shutdown / server migration: Roblox gives us up to 30 seconds here.
	game:BindToClose(function()
		if RunService:IsStudio() then return end
		local threads = 0
		for _, player in Players:GetPlayers() do
			threads += 1
			task.spawn(function()
				DataManager.release(player)
				threads -= 1
			end)
		end
		local deadline = os.clock() + 25
		while threads > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return DataManager
