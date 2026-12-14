local Rules = {}

-- Exact mean of 600 seconds, with a long tail and no back-to-back raids.
function Rules.delay(roll)
	return ({450, 480, 510, 540, 540, 540, 540, 540, 900, 960})[roll]
end

-- Per Chacal de Tauro. Raids now bring groups of 5 again and again for 1:45
-- (~30-40 kills solo), so one kill pays like the toughest Aldo district.
-- Extras (Aldos, Chacales, Gym, El Bombo) pay in full until `earned` reaches
-- `budget`; whatever goes past it pays `overflow` (a fraction). Returns the pay.
function Rules.extraPay(amount: number, earned: number, budget: number, overflow: number): number
	local full = math.clamp(budget - earned, 0, amount)
	return math.floor(full + (amount - full) * overflow)
end

function Rules.raidReward(multiplier, farmRate)
	return math.floor(3600 * multiplier + 12 * farmRate)
end

-- Traits are optional fields on a saved pet. Old pets have none (= x1).
Rules.TraitMult = { taco = 2, toro = 1.5 }
Rules.TraitEmoji = { taco = "🌮", toro = "🐂" }
Rules.TraitName = { taco = "Taco", toro = "Toro" }

-- Stable keys keep legacy single traits compatible with saves and trades.
local order = {"taco","toro","crab","besito"}
Rules.TraitMult.crab, Rules.TraitMult.besito = 2, 1.10
Rules.TraitEmoji.crab, Rules.TraitEmoji.besito = "🦀", "💋"
Rules.TraitName.crab, Rules.TraitName.besito = "Crab", "💋"
function Rules.combine(a,b)
	local result = {}
	local keys = "+"..(a or "").."+"..(b or "").."+"
	for _, key in order do
		if string.find(keys,"+"..key.."+",1,true) then table.insert(result,key) end
	end
	return if #result > 0 then table.concat(result,"+") else nil
end
for mask = 1,15 do
	local keys, names, icons, mult = {}, {}, {}, 1
	for i,key in order do
		if bit32.btest(mask,2^(i-1)) then
			table.insert(keys,key)
			table.insert(names,Rules.TraitName[key])
			table.insert(icons,Rules.TraitEmoji[key])
			mult *= Rules.TraitMult[key]
		end
	end
	local id = table.concat(keys,"+")
	Rules.TraitMult[id], Rules.TraitName[id], Rules.TraitEmoji[id] = mult, table.concat(names," + "), table.concat(icons)
end

function Rules.pipeRequired(count)
	return math.max(2,math.ceil(count*7/10))
end

-- Only the original giver can transfer the kiss pig. Detect older gifts on load too.
function Rules.boundGift(pet,userId)
	return pet.id=="apple_pig" and pet.trait and string.find(pet.trait,"besito",1,true) ~= nil
		and (pet.boundTo ~= nil or (userId ~= nil and userId ~= 402034317))
end

function Rules.usedSlots(pets,userId)
	local count = 0
	for _,pet in pets do
		if not Rules.boundGift(pet,userId) then count += 1 end
	end
	return count
end

function Rules.slotsAfter(pets,outgoing,incoming,userId)
	return Rules.usedSlots(pets,userId)-Rules.usedSlots(outgoing,userId)+Rules.usedSlots(incoming,userId)
end

Rules.TradeSlots = 4
function Rules.adminPigs(data,capacity,fill,uid)
	local n = math.max(0,math.min(capacity-Rules.usedSlots(data.pets),if fill then capacity else 1))
	for _=1,n do
		table.insert(data.pets,{id="apple_pig",uid=uid(),trait="taco+toro+crab"})
	end
	return n
end

function Rules.pigGift(data,capacity,uid)
	if data.pigGiftV1 then return end
	local pigs = {}
	for i=1,capacity do
		pigs[i] = {id="apple_pig",uid=uid(),trait=if i==1 then "taco+toro+crab+besito" else "taco+toro+crab"}
	end
	data.pigGiftV1 = {pets=data.pets,equipped=data.equipped}
	data.pets, data.equipped = pigs, {}
end

function Rules.bonus(pet, base)
	return base * 2 ^ (pet.stage or 0) * (Rules.TraitMult[pet.trait] or 1)
end

-- Removes one unequipped pet. Returns it, or nil.
function Rules.discard(data, uid)
	local pet, i = Rules.find(data, uid)
	if not pet then return nil end
	table.remove(data.pets, i)
	return pet
end

function Rules.find(data, uid)
	for i, pet in data.pets do
		if pet.uid == uid and not Rules.boundGift(pet) and not table.find(data.equipped, uid) then return pet, i end
	end
end

function Rules.evolve(data, uid)
	local pet = Rules.find(data, uid)
	if not pet or (pet.stage or 0) >= 2 then return false end
	local remove = {}
	for i, other in data.pets do
		if other.id == pet.id and other.uid ~= uid and (other.stage or 0) == (pet.stage or 0)
			and not Rules.boundGift(other) and not table.find(data.equipped, other.uid) then
			table.insert(remove, i)
			if #remove == 2 then
				-- A trait (🌮 Taco, 🐂 Toro) on any of the three carries over to the result.
				for _, j in remove do
					pet.trait = Rules.combine(pet.trait,data.pets[j].trait)
				end
				table.remove(data.pets, remove[2])
				table.remove(data.pets, remove[1])
				pet.stage = (pet.stage or 0) + 1
				return true
			end
		end
	end
	return false
end

function Rules.replace(data, uid, incoming)
	local pet, i = Rules.find(data, uid)
	if not pet or not incoming then return false end
	for _, other in data.pets do
		if other.uid == incoming.uid then return false end
	end
	data.pets[i] = incoming
	return true
end

return Rules
