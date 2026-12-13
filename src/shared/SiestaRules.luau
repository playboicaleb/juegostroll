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
		if pet.uid == uid and not table.find(data.equipped, uid) then return pet, i end
	end
end

function Rules.evolve(data, uid)
	local pet = Rules.find(data, uid)
	if not pet or (pet.stage or 0) >= 2 then return false end
	local remove = {}
	for i, other in data.pets do
		if other.id == pet.id and other.uid ~= uid and (other.stage or 0) == (pet.stage or 0)
			and not table.find(data.equipped, other.uid) then
			table.insert(remove, i)
			if #remove == 2 then
				-- A trait (🌮 Taco, 🐂 Toro) on any of the three carries over to the result.
				for _, j in remove do
					pet.trait = pet.trait or data.pets[j].trait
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
