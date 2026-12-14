local rules = require("../src/shared/SiestaRules")
local sum = 0
for roll=1,10 do
	local t = rules.delay(roll)
	assert(t >= 450 and t <= 960)
	sum += t
end
assert(sum == 6000)
local data = { pets={},equipped={"1"} }
for i=1,9 do table.insert(data.pets,{uid=tostring(i),id="ronnie"}) end
assert(not rules.evolve(data,"1"))
assert(not rules.evolve(data,"invalid"))
assert(rules.evolve(data,"2"))
assert(rules.bonus(data.pets[2],.45) == .9)
assert(not rules.evolve(data,"2"))
assert(#data.pets == 7 and data.pets[1].uid == "1")
data.equipped = {}
assert(rules.evolve(data,"1"))
assert(rules.evolve(data,"7"))
assert(rules.evolve(data,"7"))
assert(#data.pets == 1 and rules.bonus(data.pets[1],.45) == 1.8)
for i=1,2 do table.insert(data.pets,{id="ronnie",uid="max"..i,stage=2}) end
assert(not rules.evolve(data,"7"))
assert(not rules.replace(data,"7",data.pets[2]))
assert(not rules.replace(data,"missing",data.pets[2]))
print("Tauro timing, evolution, duplicate and ownership checks passed")
local gym = require("../src/server/Services/GymService/Rules")
local aldo = require("../src/shared/AldoRules")
for _,mult in {1,3,47,360} do
	for _,rate in {10,800,3e6} do
		local payout = rules.raidReward(mult,rate)
		assert(payout >= aldo.reward(3600,4,mult,rate))
		assert(4*payout < gym.reward(2,1,mult,false,rate))
	end
end
print("Tauro and Gym payouts passed")
-- Taco trait and discard
local taco = { pets = { {uid="a",id="ronnie",trait="taco"}, {uid="b",id="ronnie",stage=1,trait="taco"}, {uid="c",id="ronnie"} }, equipped = {"c"} }
assert(rules.bonus(taco.pets[1],.45) == .9)
assert(rules.bonus(taco.pets[2],.45) == 1.8)
assert(rules.bonus(taco.pets[3],.45) == .45)
assert(rules.bonus({uid="x",id="ronnie",trait="desconocido"},.45) == .45)
assert(not rules.discard(taco,"c")) -- equipped
assert(not rules.discard(taco,"missing"))
assert(rules.discard(taco,"a").uid == "a" and #taco.pets == 2)
print("Taco trait and discard passed")
-- Evolving keeps a trait from any of the three pets
local evo = { pets = { {uid="p",id="ronnie"}, {uid="q",id="ronnie",trait="taco"}, {uid="r",id="ronnie"} }, equipped = {} }
assert(rules.evolve(evo,"p") and #evo.pets == 1 and evo.pets[1].trait == "taco" and evo.pets[1].stage == 1)
print("Trait carries over on evolve passed")
assert(math.abs(rules.bonus({uid="t",id="ronnie",trait="toro"},.4) - .6) < 1e-9)
print("Toro trait passed")
assert(rules.extraPay(100, 0, 1000, .1) == 100 and rules.extraPay(100, 950, 1000, .1) == 55 and rules.extraPay(100, 2000, 1000, .1) == 10)
print("Extras budget passed")

assert(rules.combine("crab","taco")=="taco+crab")
assert(rules.combine("taco+crab","crab")=="taco+crab")
assert(rules.bonus({trait="taco+crab"},1)==4)
for count,required in {2,2,3,3,4,5,5,6,7,7} do
	assert(rules.pipeRequired(count)==required)
end
print("Crab stacks and Pipe quorum passed")

local inventory = {pets={{uid="gift",trait="taco+toro+crab+besito"}}}
local serial = 0
local function uid()
	serial += 1
	return tostring(serial)
end
assert(rules.adminPigs(inventory,20,false,uid)==1)
assert(rules.adminPigs(inventory,20,true,uid)==18)
assert(rules.adminPigs(inventory,20,true,uid)==0)
assert(rules.adminPigs(inventory,20,false,uid)==0 and serial==19)
for i=2,20 do assert(inventory.pets[i].trait=="taco+toro+crab") end
assert(inventory.pets[1].uid=="gift")
print("Admin pigs respect capacity and never add a kiss")

local normal = rules.bonus({trait="taco+toro+crab"},2)
local gift = rules.bonus({trait="taco+toro+crab+besito"},2)
assert(math.abs(gift/normal-1.1)<1e-9)
assert(math.abs(3*rules.TraitMult.besito-3.3)<1e-9)
