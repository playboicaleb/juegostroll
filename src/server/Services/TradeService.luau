local Players = game:GetService("Players")
local Policy = game:GetService("PolicyService")
local Http = game:GetService("HttpService")
local Modules = game:GetService("ReplicatedStorage").Modules
local Config = require(Modules.GameConfig)
local Net = require(Modules.Net)
local Rules = require(Modules.SiestaRules)
local Data = require(script.Parent.DataManager)
local TradeService = {}
local sessions, allowed, nextInvite = {}, {}, {}

local function notify(p, message)
	if p.Parent == Players then Net.fireClient("Notify", p, message) end
end

local function inventory(p)
	local data = Data.get(p)
	if p.Parent == Players and data then Net.fireClient("PetInventory", p, data.pets, data.equipped) end
end

local function finish(s, message)
	for _, p in {s.a,s.b} do
		sessions[p] = nil
		if p.Parent == Players then
			Net.fireClient("TradeState", p, false)
			notify(p, message)
		end
	end
end

local function sync(s, keepToken, warning)
	if not keepToken then s.token = Http:GenerateGUID(false) end
	for _, p in {s.a,s.b} do
		local other = if p == s.a then s.b else s.a
		Net.fireClient("TradeState", p, {
			warning=warning, token=s.token, name=other.Name, active=s.active, invited=p == s.b,
			mine=s.offers[p], theirs=s.offers[other], ready=s.ready[p], waiting=s.ready[other], saving=s.saving,
		})
	end
end

local function action(p, verb, arg, token)
	local data = Data.get(p)
	if not data or Data.trading(p) then return end
	local s = sessions[p]
	if not s and verb == "evolve" then
		if Rules.evolve(data, arg) then
			inventory(p)
			notify(p, "¡Evolución completada! El bono se duplicó.")
		else
			notify(p, "Necesitas 3 iguales del mismo nivel sin equipar.")
		end
		return
	end
	if not s and verb == "discard" then
		if Rules.discard(data, arg) then
			inventory(p)
			notify(p, "Mascota descartada.")
		else
			inventory(p)
			notify(p, "Desequipa esa mascota primero.")
		end
		return
	end
	if not s and verb == "invite" then
		local other = Players:FindFirstChild(arg)
		if not other or not other:IsA("Player") or other == p or not Data.get(other) then return end
		if not allowed[p] or not allowed[other] then return notify(p, "Roblox aún no habilitó trades para ambos.") end
		if sessions[other] then return notify(p, "Ese jugador está ocupado.") end
		if os.clock() < (nextInvite[p] or 0) then return notify(p, "Espera unos segundos.") end
		nextInvite[p] = os.clock() + 10
		s = {a=p,b=other,offers={[p]={},[other]={}},ready={}}
		sessions[p], sessions[other] = s,s
		sync(s)
		notify(other, "@" .. p.Name .. " te invita a Trades 🔄")
		task.delay(25, function()
			if sessions[p] == s and not s.active then finish(s,"Invitación vencida.") end
		end)
		task.delay(120, function()
			if sessions[p] == s and not s.saving then finish(s,"Intercambio vencido.") end
		end)
		return
	end
	if not s then return end
	if verb == "evolve" or verb == "discard" then return notify(p,"Termina el trade primero.") end
	if s.saving or token ~= s.token then return end
	if verb == "cancel" then return finish(s,"Intercambio cancelado.") end
	if not s.active then
		if verb == "accept" and p == s.b then s.active = true; sync(s) end
		return
	end
	if verb == "offer" then
		local mine = s.offers[p]
		local pet = Rules.find(data,arg)
		for i,item in mine do
			if item.uid == arg then
				table.remove(mine,i)
				s.ready = {}
				sync(s)
				return
			end
		end
		if not pet then return notify(p,"Desequipa esa mascota primero.") end
		if #mine >= Rules.TradeSlots then return notify(p,"Solo hay cuatro espacios.") end
		table.insert(mine,pet)
		s.ready = {}
		sync(s)
	elseif verb == "confirm" then
		local left,right = s.offers[s.a],s.offers[s.b]
		if #left+#right==0 then return end
		for _,who in {s.a,s.b} do
			local profile = Data.get(who)
			if not profile then return finish(s,"Intercambio cancelado.") end
			local offered = s.offers[who]
			if Rules.slotsAfter(profile.pets,offered,if who==s.a then right else left,who.UserId)>Config.MaxPets then
				s.ready = {}
				sync(s,false,"Falta espacio para @"..who.Name)
				return
			end
		end
		s.ready[p] = true
		if not s.ready[s.a] or not s.ready[s.b] then sync(s,true); return end
		s.saving = true
		sync(s)
		local done = Data.exchange(s.a,s.b,s.offers[s.a],s.offers[s.b],s.token)
		inventory(s.a)
		inventory(s.b)
		finish(s, if done then "¡Intercambio completado!" else "No se pudo validar el intercambio.")
	end
end

-- Discard several unequipped pets at once (Mascotas → Descartar).
local function discardMany(p, list)
	local data = Data.get(p)
	if not data or Data.trading(p) then return end
	if sessions[p] then return notify(p, "Termina el trade primero.") end
	local removed = 0
	for _, uid in list do
		if Rules.discard(data, uid) then removed += 1 end
	end
	inventory(p)
	notify(p, if removed == 1 then "1 mascota descartada." else ("%d mascotas descartadas."):format(removed))
end

function TradeService:start()
	Net.onServer("PetAction", action)
	Net.onServer("DiscardPets", discardMany)
end

function TradeService:onPlayerAdded(p)
	task.spawn(function()
		local ok, policy = pcall(Policy.GetPolicyInfoForPlayerAsync, Policy, p)
		if p.Parent == Players then allowed[p] = ok and policy.IsPaidItemTradingAllowed end
	end)
end

function TradeService:onPlayerRemoving(p)
	local s = sessions[p]
	if s and not s.saving then finish(s,"El jugador salió.") end
	allowed[p], nextInvite[p] = nil,nil
end

return TradeService
