--[[
	MusicService: the shared playlist of the admin panel ("🎵 Música" tab).

	  * Admins save Roblox audio codes (asset ids) with a custom name. The list
	    is saved in a DataStore, so it is the same in every server and survives
	    restarts.
	  * Playing a song uses MessagingService, so it sounds in EVERY server at
	    the same time, not only the one where the admin is.
	  * The song that is playing is also saved, so a server that opens later
	    (or a player who joins later) hears it too.

	Who can use it: the owner and the approved admins (AdminEvents decides).
	Roblox only plays audio that is public or that the game's owner can use.
]]

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local MessagingService = game:GetService("MessagingService")
local MarketplaceService = game:GetService("MarketplaceService")
local TextService = game:GetService("TextService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Net = require(Modules.Net)
local Registry = require(Modules.ServiceRegistry)

local MusicService = {}

local MAX_SONGS = 60
local TOPIC = "LaSiestaMusica_v1"
local store = DataStoreService:GetDataStore("StreetPlaylist_v1")
local KEY = "playlist"
local freshRead = Instance.new("DataStoreGetOptions")
freshRead.UseCache = false

-- record = { revision = n, songs = { {id, name, by} }, now = {id, name, by, at} | nil }
local record = { revision = -1, songs = {}, now = nil }
local admin: any
local lastAction: { [Player]: number } = {}

local function feedback(player: Player, text: string)
	Net.fireClient("AdminFeedback", player, text)
end

local function sendList(target: Player?)
	if target then
		Net.fireClient("MusicList", target, record.songs, record.now)
	else
		for _, p in Players:GetPlayers() do
			if admin.canHost(p, true) then
				Net.fireClient("MusicList", p, record.songs, record.now)
			end
		end
	end
end

local function sendNow(target: Player?)
	local now = record.now
	local payload = now and { id = now.id, name = now.name, by = now.by, at = now.at } or nil
	if target then
		Net.fireClient("MusicNow", target, payload)
	else
		Net.fireAll("MusicNow", payload)
	end
end

-- Resolve the saved audio once by its playlist name, then protect its ID.
local function pinnedSong(songs)
	for _,song in songs do
		if song.pinned then return song end
	end
	local titleOnly
	for _,song in songs do
		local key = string.lower(song.name):gsub("[^a-z0-9]","")
		if key:find("astroboy",1,true) and key:find("devis",1,true) then
			return song
		end
		if key == "astroboy" then
			if string.lower(song.by or "") == "devis" then return song end
			titleOnly = titleOnly or song
		end
	end
	return titleOnly
end

local function pin(songs)
	local song = pinnedSong(songs)
	if song then song.pinned = true end
end

local function apply(newRecord)
	newRecord = newRecord or { revision = 0, songs = {}, now = nil }
	if newRecord.revision < record.revision then return false end
	local changedNow = (newRecord.now and newRecord.now.at) ~= (record.now and record.now.at)
	pin(newRecord.songs)
	record = newRecord
	if changedNow then
		sendNow()
		if record.now then
			Net.fireAll("Announce", ("🎵 Suena: %s (puesta por %s)"):format(record.now.name, record.now.by))
		end
	end
	sendList()
	return true
end

local function read()
	local ok, value = pcall(store.GetAsync, store, KEY, freshRead)
	if ok then apply(value) end
	return ok
end

local function update(mutator): boolean
	local ok, value = pcall(store.UpdateAsync, store, KEY, function(current)
		current = current or { revision = 0, songs = {}, now = nil }
		local nextRecord = {
			revision = current.revision + 1,
			songs = {},
			now = current.now,
		}
		for _,song in current.songs do table.insert(nextRecord.songs,table.clone(song)) end
		pin(nextRecord.songs)
		if mutator(nextRecord) == false then return nil end
		pin(nextRecord.songs)
		return nextRecord
	end)
	if not ok or not value then return false end
	apply(value)
	-- tell every other server to refresh right away
	pcall(MessagingService.PublishAsync, MessagingService, TOPIC, value.revision)
	return true
end

local function filterName(player: Player, text: string): string?
	local ok, filtered = pcall(function()
		local result = TextService:FilterStringAsync(text, player.UserId, Enum.TextFilterContext.PublicChat)
		return result:GetNonChatStringForBroadcastAsync()
	end)
	if not ok or filtered == "" then return nil end
	return filtered
end

local function handle(player: Player, action: string, a: any, b: any)
	if not admin.canHost(player) then return end
	local t = os.clock()
	if lastAction[player] and t - lastAction[player] < 1.5 then
		feedback(player, "Espera un segundo.")
		return
	end
	lastAction[player] = t

	if action == "add" or action == "remove" then
		local locked = pinnedSong(record.songs)
		if locked and locked.id == tonumber(tostring(a):match("(%d+)")) then
			feedback(player,"🔒 Astroboy está fija. No se puede editar ni borrar.")
			return
		end
	end
	if action == "add" then
		local id = tonumber((tostring(a):match("(%d+)")))
		if not id or id < 1 then
			feedback(player, "Pon el código de la canción (solo números).")
			return
		end
		local okInfo, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, id, Enum.InfoType.Asset)
		if not okInfo or not info or info.AssetTypeId ~= Enum.AssetType.Audio.Value then
			feedback(player, "Ese código no es un audio de Roblox.")
			return
		end
		local rawName = tostring(b or ""):match("^%s*(.-)%s*$")
		if rawName == "" then rawName = tostring(info.Name or ("Canción " .. id)) end
		rawName = rawName:sub(1, 40)
		local name = filterName(player, rawName)
		if not name then
			feedback(player, "Roblox no dejó ese nombre. Prueba con otro.")
			return
		end
		local by = player.DisplayName
		local saved = update(function(r)
			if #r.songs >= MAX_SONGS then return false end
			for _, s in r.songs do
				if s.id == id then
					if s.pinned then return false end
					s.name = name
					s.by = by
					return
				end
			end
			table.insert(r.songs, { id = id, name = name, by = by })
		end)
		feedback(player, saved and ("Guardada: %s"):format(name) or "No se pudo guardar (¿playlist llena?).")
	elseif action == "remove" then
		local id = tonumber(a)
		if not id then return end
		local saved = update(function(r)
			for i, s in r.songs do
				if s.id == id then
					if s.pinned then return false end
					table.remove(r.songs, i)
					return
				end
			end
			return false
		end)
		feedback(player, saved and "Canción borrada." or "No se pudo borrar.")
	elseif action == "play" then
		local id = tonumber(a)
		if not id then return end
		local by = player.DisplayName
		local saved = update(function(r)
			for _, s in r.songs do
				if s.id == id then
					r.now = { id = s.id, name = s.name, by = by, at = workspace:GetServerTimeNow() }
					return
				end
			end
			return false
		end)
		feedback(player, saved and "Sonando en todos los servidores." or "No se pudo reproducir.")
	elseif action == "stop" then
		local saved = update(function(r)
			if not r.now then return false end
			r.now = nil
		end)
		if saved then
			Net.fireAll("Announce", "🔇 Se apagó la música")
		end
		feedback(player, saved and "Música apagada en todos los servidores." or "No hay música sonando.")
	end
end

-- Most recently saved song whose name contains `word` (case-insensitive), or nil.
function MusicService.findSong(word: string): number?
	for i = #record.songs,1,-1 do
		local song = record.songs[i]
		if string.find(string.lower(tostring(song.name)), string.lower(word), 1, true) then
			return tonumber(song.id)
		end
	end
	return nil
end

function MusicService:start()
	admin = Registry.get("AdminEvents")
	-- Reading the playlist must not consume the playback cooldown.
	Net.onServer("MusicRequest", function(player)
		if not admin.canHost(player) then return end
		sendList(player)
	end)
	Net.onServer("MusicAction", handle)
	task.spawn(function()
		local ok, err = pcall(MessagingService.SubscribeAsync, MessagingService, TOPIC, function()
			read()
		end)
		if not ok then
			warn("[MusicService] MessagingService unavailable: " .. tostring(err))
		end
	end)
	task.spawn(function()
		while true do
			read() -- also a safety net in case a message is lost
			task.wait(30)
		end
	end)
end

function MusicService:onPlayerAdded(player: Player)
	task.delay(3, function()
		if player.Parent then
			sendNow(player)
		end
	end)
end

function MusicService:onPlayerRemoving(player: Player)
	lastAction[player] = nil
end

return MusicService
