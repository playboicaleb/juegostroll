--!strict
--[[
	PetService — ModuleScript in ServerScriptService/Services
	Server-authoritative hatching. The client NEVER rolls the dice.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Modules = ReplicatedStorage:WaitForChild("Modules")
local HttpService = game:GetService("HttpService")

local GameConfig = require(Modules.GameConfig)
local Rules = require(Modules.SiestaRules)
local Net = require(Modules.Net)
local Format = require(Modules.Format)
local Registry = require(Modules.ServiceRegistry)
local ImportedModels = require(script.Parent.Parent.ImportedModels)
local DataManager = require(script.Parent.DataManager)

local PetService = {}
local cooldowns: { [Player]: number } = {}
local rng = Random.new()


function PetService:start()
	local models = Instance.new("Folder")
	models.Name = "PetModels"
	models.Parent = ReplicatedStorage
	for _, entry in GameConfig.BoxPets do
		task.spawn(function()
			local model = ImportedModels.load(entry.asset)
			if not model then return end
			local _, size = model:GetBoundingBox()
			local longest = math.max(size.X, size.Y, size.Z)
			if longest < 0.01 then model:Destroy(); return end
			model:ScaleTo(model:GetScale() * (if entry.id == "apple_pig" then 2.8 else 2.1) / longest)
			for _, item in model:GetDescendants() do
				if item:IsA("BasePart") then
					item.Anchored = true
					item.CanCollide = false
					item.CanTouch = false
					item.CanQuery = false
				elseif item:IsA("Humanoid") then
					item:Destroy()
				end
			end
			local center, scaled = model:GetBoundingBox()
			model:PivotTo(model:GetPivot() - center.Position)
			if entry.id == "apple_pig" then
				local apple = ImportedModels.load(2759295720)
				if apple then
					local _, appleSize = apple:GetBoundingBox()
					local length = math.max(appleSize.X, appleSize.Y, appleSize.Z)
					if length > 0.01 then
						apple:ScaleTo(apple:GetScale() * 0.46 / length)
						local appleBounds = apple:GetBoundingBox()
						apple:PivotTo(apple:GetPivot() - appleBounds.Position + Vector3.new(0, 0.02, -scaled.Z / 2))
						for _, part in apple:GetDescendants() do
							if part:IsA("BasePart") then
								part.Anchored = true
								part.CanCollide = false
								part.CanTouch = false
								part.CanQuery = false
							end
						end
						apple.Parent = model
					else
						apple:Destroy()
					end
				end
			end
			model.Name = entry.id
			model.Parent = models
		end)
	end
	Net.onServer("EquipPet", function(player, uid) PetService.equip(player, uid) end)
end

-- Other clients draw your equipped pets from this attribute (JSON list of
-- { id, stage, trait }). Call it whenever `equipped` changes.
function PetService.publishEquipped(player: Player)
	local data = DataManager.get(player)
	if not data then return end
	local list = {}
	for _, uid in data.equipped do
		for _, owned in data.pets do
			if owned.uid == uid then
				table.insert(list, { id = owned.id, stage = owned.stage, trait = owned.trait })
				break
			end
		end
	end
	player:SetAttribute("EquippedPets", HttpService:JSONEncode(list))
end

function PetService:onPlayerAdded(player: Player)
	local data = DataManager.get(player)
	if not data then return end
	for i = #data.equipped, GameConfig.BasePetSlots + 1, -1 do
		table.remove(data.equipped, i)
	end
	PetService.publishEquipped(player)
end

function PetService:onPlayerRemoving(player: Player)
	PetService.cleanupPlayer(player)
end

function PetService.clearCooldown(player: Player)
	cooldowns[player] = 0
end

function PetService.cleanupPlayer(player: Player)
	cooldowns[player] = nil
end

-- During the "Tacos" event (AdminEvents sets TacoEventUntil) new pets can
-- come with the "taco" trait; during a Chacales de Tauro raid (BossService
-- sets TauroUntil), with the "toro" trait. Independent rolls can stack.
-- Old saved pets simply have no `trait` field.
local function active(attribute: string): boolean
	local untilAt = workspace:GetAttribute(attribute)
	return typeof(untilAt) == "number" and workspace:GetServerTimeNow() < untilAt
end

local function newPet(id: string, player: Player)
	local owned: any = { id = id, uid = HttpService:GenerateGUID(false) }
	if active("TacoEventUntil") and rng:NextNumber() < GameConfig.TacoEvent.traitChance then
		owned.trait = "taco"
	end
	if active("CrabEventUntil") and rng:NextNumber() < 0.6 then
		owned.trait = Rules.combine(owned.trait,"crab")
	end
	if active(if player.Character and player.Character:GetAttribute("StMary") then "SchoolTauroUntil" else "TauroUntil") and rng:NextNumber() < GameConfig.ToroTraitChance then
		owned.trait = Rules.combine(owned.trait,"toro")
	end
	return owned
end

local function rollPetId(): string
	local roll = rng:NextInteger(1, 10000)
	for _, entry in GameConfig.BoxPets do
		roll -= entry.weight
		if roll <= 0 then return entry.id end
	end
	return GameConfig.BoxPets[1].id
end

function PetService.hasSpace(player: Player, count: number): boolean
	local data = DataManager.get(player)
	if not data or DataManager.trading(player) then return false end
	if Rules.usedSlots(data.pets) + count > GameConfig.MaxPets then
		Net.fireClient("Notify",player,("Máximo %d mascotas. Faltan espacios."):format(GameConfig.MaxPets))
		return false
	end
	return true
end

function PetService.hatch(player: Player, count: any)
	local data = DataManager.get(player)
	if not data then return end

	local now = os.clock()
	if (cooldowns[player] or 0) > now then return end

	local amount = if count == 10 then 10 else 1
	if not PetService.hasSpace(player, amount) then return end
	local price = GameConfig.eggCost(data.rebirths)
	if data.rebirths < GameConfig.BoxRebirths or data.goo < amount * price then
		Net.fireClient("Notify", player, ("Cada caja requiere %d renacimientos y cuesta %s Bombo."):format(GameConfig.BoxRebirths, Format.number(price)))
		cooldowns[player] = now + 1
		return
	end

	local results = {}
	for _ = 1, amount do
		if data.goo < price then break end
		data.goo -= price
		local owned = newPet(rollPetId(),player)
		table.insert(data.pets, owned)
		table.insert(results, owned)
	end

	if #results == 0 then return end
	cooldowns[player] = now + GameConfig.EggCooldown
	Net.fireClient("HatchResult", player, results)

	local ach = Registry.tryGet("AchievementService")
	if ach then
		ach:bump(player, "petsHatched", #results)
		local legendary = 0
		for _, o in results do
			local d = GameConfig.getPet(o.id)
			if d and d.rarity == "Legendary" then legendary += 1 end
		end
		if legendary > 0 then ach:bump(player, "legendariesHatched", legendary) end
	end

	-- Legendary announcements make the whole server want to hatch. Free marketing.
	for _, owned in results do
		local def = GameConfig.getPet(owned.id)
		if def and def.rarity == "Legendary" then
			Net.fireAll("Announce", ("¡%s consiguió %s%s!"):format(player.DisplayName, def.name, if owned.trait then "\n" .. (Rules.TraitEmoji[owned.trait] or "") else ""))
		end
	end
	local traits = {}
	for _, owned in results do
		if owned.trait then traits[owned.trait] = (traits[owned.trait] or 0) + 1 end
	end
	for trait, count in traits do
		Net.fireClient("Notify", player, ("%s %d con trait %s: su bono vale x%s"):format(
			Rules.TraitEmoji[trait] or "", count, Rules.TraitName[trait] or trait, tostring(Rules.TraitMult[trait] or 1)))
	end
	return true
end

function PetService.adminPigs(player,fill)
	local data = DataManager.get(player)
	if not data or DataManager.trading(player) then return "Espera a que termine el intercambio." end
	local count = Rules.adminPigs(data,GameConfig.MaxPets,fill,function() return HttpService:GenerateGUID(false) end)
	if count==0 then return "Inventario lleno. No se añadieron mascotas." end
	Net.fireClient("PetInventory",player,data.pets,data.equipped)
	return ("Recibiste %d cerdito(s) 🌮🐂🦀 · %d/%d"):format(count,Rules.usedSlots(data.pets),GameConfig.MaxPets)
end

function PetService.grantPet(player: Player, petId: string)
	local data = DataManager.get(player)
	if not data or not GameConfig.getPet(petId) or not PetService.hasSpace(player, 1) then return end
	local owned = newPet(petId,player)
	table.insert(data.pets, owned)
	Net.fireClient("HatchResult", player, { owned })
end

function PetService.grantRandomOfRarity(player: Player, rarity: string)
	local candidates = {}
	for _, p in GameConfig.Pets do
		if p.rarity == rarity then table.insert(candidates, p) end
	end
	if #candidates == 0 then return end
	PetService.grantPet(player, candidates[rng:NextInteger(1, #candidates)].id)
end

function PetService.maxSlots(_player: Player): number
	return GameConfig.BasePetSlots
end

function PetService.equip(player: Player, uid: any)
	local data = DataManager.get(player)
	if DataManager.trading(player) or not data or typeof(uid) ~= "string" then return end

	-- Verify ownership. Never trust a uid from the client.
	local owns = false
	for _, p in data.pets do
		if p.uid == uid then owns = true break end
	end
	if not owns then return end

	for i, e in data.equipped do
		if e == uid then
			table.remove(data.equipped, i)
			Net.fireClient("EquipUpdate", player, data.equipped)
			PetService.publishEquipped(player)
			return
		end
	end

	if #data.equipped >= PetService.maxSlots(player) then
		Net.fireClient("Notify", player, "Puedes equipar hasta 3 mascotas. Desequipa una primero.")
		return
	end

	table.insert(data.equipped, uid)
	Net.fireClient("EquipUpdate", player, data.equipped)
	PetService.publishEquipped(player)
end

return PetService
