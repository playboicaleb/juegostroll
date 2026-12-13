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
		assert(payout > aldo.reward(3600,4,mult,rate))
		assert(4*payout < gym.reward(2,1,mult,false,rate))
	end
end
print("Tauro and Gym payouts passed")
