local Players = game:GetService("Players")
local MessagingService = game:GetService("MessagingService")
local DataStoreService = game:GetService("DataStoreService")
local TextService = game:GetService("TextService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Modules = ReplicatedStorage:WaitForChild("Modules")
local Net = require(Modules.Net)
local Registry = require(Modules.ServiceRegistry)

local AdminEvents = {}
local readyAt = {}
local economy
local data

local OWNER_ID = require(Modules.GameConfig).EventOwnerUserId
local accessStore = DataStoreService:GetDataStore("StreetEventAccess_v1")
local ACCESS_KEY = "approved"
local freshRead = Instance.new("DataStoreGetOptions")
freshRead.UseCache = false
local access = { revision = -1, users = {} }

local function feedback(player, text)
	Net.fireClient("AdminFeedback", player, text)
end

local function isOwner(player)
	return player.UserId == OWNER_ID
end

local function setRole(player)
	local role = if isOwner(player) then "owner" elseif access.users[tostring(player.UserId)] then "admin" else nil
	player:SetAttribute("StreetAdminRole", role)
end

local function applyAccess(record)
	record = record or { revision = 0, users = {} }
	if record.revision < access.revision then return end
	access = record
	for _, player in Players:GetPlayers() do setRole(player) end
end

local function readAccess()
	local ok, record = pcall(accessStore.GetAsync, accessStore, ACCESS_KEY, freshRead)
	if ok then applyAccess(record) end
	return ok
end

local function canHost(player)
	if isOwner(player) then return true end
	local key = tostring(player.UserId)
	if not access.users[key] then return false end
	return readAccess() and access.users[key] ~= nil and player.Parent == Players
end

-- Used by MusicService. `cached` skips the DataStore check (for broadcasts).
function AdminEvents.canHost(player, cached)
	if cached then
		return isOwner(player) or access.users[tostring(player.UserId)] ~= nil
	end
	return canHost(player)
end

local function sendAccessList(player)
	Net.fireClient("AdminAccessList", player, access.users)
end

local function editAccess(player, action, value)
	if not isOwner(player) then return end
	if action == "list" then
		if readAccess() then sendAccessList(player) else feedback(player, "No se pudo cargar la lista. Intenta otra vez.") end
		return
	end
	if action ~= "approve" and action ~= "revoke" then return end
	local id, username
	if action == "approve" then
		username = value:match("^%s*@?([%w_]+)%s*$")
		if not username then feedback(player, "Escribe el usuario de Roblox, por ejemplo @Calepi19."); return end
		local resolved, result = pcall(Players.GetUserIdFromNameAsync, Players, username)
		if not resolved then feedback(player, "Roblox no encontró ese usuario."); return end
		id = result
		local online = Players:GetPlayerByUserId(id)
		if online then username = online.Name end
	else
		id = tonumber(value)
		if not id or id < 1 or id % 1 ~= 0 then return end
	end
	if id == OWNER_ID then
		feedback(player, "El acceso de Calepi19 es permanente.")
		return
	end
	local key = tostring(id)
	local ok, updated = pcall(accessStore.UpdateAsync, accessStore, ACCESS_KEY, function(current)
		current = current or { revision = 0, users = {} }
		local users = table.clone(current.users)
		users[key] = if action == "approve" then username else nil
		return { revision = current.revision + 1, users = users }
	end)
	if not ok then
		feedback(player, "Roblox no pudo guardar el cambio. Intenta otra vez.")
		return
	end
	applyAccess(updated)
	sendAccessList(player)
	feedback(player, if action == "approve" then "Admin aprobado." else "Acceso revocado.")
end

local function treasureDrop()
	local chest = Instance.new("Part")
	chest.Name = "Caja sorpresa de La Siesta"
	chest.Size = Vector3.new(3.4, 2.2, 2.4)
	chest.Position = Vector3.new(0, 1.55, -20)
	chest.Anchored = true
	chest.Material = Enum.Material.WoodPlanks
	chest.Color = Color3.fromRGB(179, 121, 61)
	chest.Parent = workspace

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Reclamar"
	prompt.ObjectText = "Caja sorpresa · 2.000 Bombo"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.MaxActivationDistance = 10
	prompt.Parent = chest
	local claimed = {}
	prompt.Triggered:Connect(function(player)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not chest.Parent or not root or not hum or hum.Health <= 0 or (root.Position - chest.Position).Magnitude > 11
			or claimed[player.UserId] or not data.get(player) then return end
		claimed[player.UserId] = true
		economy.addGoo(player, 2000)
		Net.fireClient("Notify", player, "Caja sorpresa · +2.000 Bombo")
	end)
	task.delay(60, function() chest:Destroy() end)
	Net.fireAll("Announce", "¡Salió una caja sorpresa en la mitad de la calle! Tienes 60 segundos.")
end

-- 🌮 Lluvia de tacos (ALL servers, like the music): the admin's server
-- publishes it with MessagingService and every server sets
-- workspace.TacoEventStart / TacoEventUntil / TacoEventSong. Clients draw the
-- falling tacos and play the song while it lasts (late joiners too).
-- PetService gives the "taco" trait to pets obtained meanwhile.
local TACO_TOPIC = "LaSiestaTacos_v1"

local function startTacos(message)
	local start, seconds = tonumber(message.start), tonumber(message.seconds)
	if not start or not seconds or seconds <= 0 or seconds > 600 then return end
	local untilAt = start + seconds
	local current = workspace:GetAttribute("TacoEventUntil")
	if typeof(current) == "number" and current >= untilAt then return end -- already got this one
	if workspace:GetServerTimeNow() >= untilAt then return end
	workspace:SetAttribute("TacoEventSong", tonumber(message.song) or 0)
	workspace:SetAttribute("TacoEventStart", start)
	workspace:SetAttribute("TacoEventUntil", untilAt)
	Net.fireAll("Announce", ("🌮 ¡ESTÁ LLOVIENDO TACOS EN TODOS LOS SERVIDORES! (lo puso %s) Las mascotas que saques ahora pueden salir con trait Taco (x2)."):format(tostring(message.by or "un admin")))
	task.delay(untilAt - workspace:GetServerTimeNow(), function()
		if workspace:GetAttribute("TacoEventUntil") == untilAt then
			Net.fireAll("Announce", "🌮 Se acabó la lluvia de tacos.")
		end
	end)
end

local function tacoRain(player)
	-- A playlist song whose name has "taco" in it wins over the default ids,
	-- so a working id can be set from the 🎵 Música tab without a code change.
	local music = Registry.tryGet("MusicService")
	local message = {
		start = workspace:GetServerTimeNow(),
		seconds = require(Modules.GameConfig).TacoEvent.seconds,
		song = music and music.findSong and music.findSong("taco") or 0,
		by = player.DisplayName,
	}
	startTacos(message) -- this server right away, even if MessagingService fails
	local ok, err = pcall(MessagingService.PublishAsync, MessagingService, TACO_TOPIC, message)
	if not ok then
		warn("[AdminEvents] tacos not sent to other servers: " .. tostring(err))
		feedback(player, "Tacos en este servidor. Roblox no pudo avisar a los demás.")
		return false
	end
end

local events = {
	tournament = { cooldown = 1, run = function(player)
		return Registry.get("GymService").openSignup(player)
	end },
	gym = { cooldown = 10, run = function(player)
		return Registry.get("GymService").practice(player)
	end },
	boost = { cooldown = 210, run = function(player) economy.grantServerBoost(player, 2, 180) end },
	chest = { cooldown = 90, run = treasureDrop },
	tauro = { cooldown = 110, run = function(player)
		local ok, why = Registry.get("BossService").callTauro()
		if not ok then
			feedback(player, why or "No se pudo llamar a los Chacales.")
			return false
		end
	end },
	tacos = { cooldown = require(Modules.GameConfig).TacoEvent.seconds + 5, run = tacoRain },
	boss = { cooldown = 120, run = function(player)
		if not Registry.get("BossService").spawnEventBoss() then
			Net.fireClient("Notify", player, "El Bombo ya está en la arena.")
			return false
		end
	end },
}

local function runEvent(player, eventName)
	local event = events[eventName]
	if not event then return end
	local now = os.clock()
	local remaining = (readyAt[eventName] or 0) - now
	if remaining > 0 then
		feedback(player, ("Disponible en %d s."):format(math.ceil(remaining)))
		return
	end
	readyAt[eventName] = now + event.cooldown
	local ok, result = pcall(event.run, player)
	if not ok then
		warn("AdminEvent",eventName,result)
		feedback(player,"No se pudo iniciar el evento. Intenta de nuevo.")
		readyAt[eventName] = now + 1
	elseif result == false then
		readyAt[eventName] = now + 3
	elseif eventName == "tacos" then
		feedback(player, "🌮 Lluvia de tacos en todos los servidores.")
	else
		feedback(player, "Evento lanzado en este servidor.")
	end
end

local function announce(player, input)
	if input == "" then feedback(player, "Escribe ;aviso seguido del mensaje."); return end
	local now = os.clock()
	if now < (readyAt.announcement or 0) then
		feedback(player, "Espera unos segundos antes del siguiente aviso.")
		return
	end
	readyAt.announcement = now + 8
	local ok, filtered = pcall(function()
		local result = TextService:FilterStringAsync(input, player.UserId, Enum.TextFilterContext.PublicChat)
		return result:GetNonChatStringForBroadcastAsync()
	end)
	if not ok or filtered == "" then
		feedback(player, "Roblox no pudo filtrar el aviso. Intenta con otro texto.")
		return
	end
	if player.Parent ~= Players or not canHost(player) then return end
	Net.fireAll("Announce", "📣 " .. filtered)
	feedback(player, "Aviso publicado.")
end

local shortcuts = { gym = "tournament", npc = "gym", doble = "boost", caja = "chest", bombo = "boss", tacos = "tacos", tauro = "tauro" }
local function runCommand(player, input)
	if not canHost(player) then return end
	local text = input:match("^%s*(.-)%s*$")
	if text == "" then return end
	if not text:match("^[;/]") then
		announce(player, text)
		return
	end
	local command, argument = text:match("^[;/]([%a]+)%s*(.-)%s*$")
	command = if command then command:lower() else ""
	if command == "aviso" then
		announce(player, argument)
	elseif shortcuts[command] and argument == "" then
		runEvent(player, shortcuts[command])
	else
		feedback(player, "Comandos: ;gym · ;npc · ;aviso mensaje · ;doble · ;caja · ;bombo · ;tauro · ;tacos · ;cmds")
	end
end

function AdminEvents:start()
	economy = Registry.get("EconomyService")
	data = Registry.get("DataManager")
	Net.onServer("AdminEvent", function(player, eventName)
		if canHost(player) then
			runEvent(player, eventName)
		else
			feedback(player,"No se pudo verificar tu permiso de administrador.")
		end
	end)
	Net.onServer("AdminCommand", runCommand)
	Net.onServer("AdminAccess", editAccess)
	task.spawn(function()
		local ok, err = pcall(MessagingService.SubscribeAsync, MessagingService, TACO_TOPIC, function(packet)
			if typeof(packet.Data) == "table" then startTacos(packet.Data) end
		end)
		if not ok then warn("[AdminEvents] MessagingService unavailable: " .. tostring(err)) end
	end)
	Players.PlayerAdded:Connect(setRole)
	for _, player in Players:GetPlayers() do setRole(player) end
	task.spawn(function()
		while true do
			readAccess()
			task.wait(25)
		end
	end)
end


return AdminEvents
