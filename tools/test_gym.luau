-- Run with luau tools/test_gym.luau
local rules = require("../src/server/Services/GymService/Rules")
assert(rules.period == 240 and rules.signup == 30)
for n=0,50 do
	for pos=1,50 do
		local base = rules.reward(n,pos,1,false)
		assert(rules.reward(n,pos,10,true) == 0)
		if n<2 or pos>3 or pos>=n then
			assert(base == 0)
		else
			assert(base > rules.reward(n-1,pos,1,false))
			assert(rules.reward(n,pos,3,false) == base*3)
		end
	end
end
assert(rules.reward(2,1,1,false) == 100000)
assert(rules.reward(4,2,1,false) == 150000)
assert(rules.reward(4,3,1,false) == 75000)
-- The farm rate already contains the multiplier. Never multiply it twice.
for _,rate in {40, 1000, 1500000} do
	local win = rules.reward(2,1,3,false,rate)
	assert(win == 300000 + 120*rate)
	assert(rules.reward(2,2,3,false,rate) == 0) -- last place gets nothing
	assert(rules.reward(3,1,3,false,rate) > win)
	assert(rules.reward(2,1,3,true,rate) == 0)
end
local order = {
	{out=1,kills=4,hp=0},
	{out=math.huge,kills=1,hp=75},
	{out=2,kills=0,hp=0},
	{out=math.huge,kills=2,hp=25},
	{out=math.huge,kills=1,hp=50},
}
for index,f in order do f.seed = index end
table.sort(order,rules.before)
assert(order[1].kills==2 and order[2].hp==75 and order[3].hp==50)
assert(order[4].out==2 and order[5].out==1)
print("Gym rewards and standings passed")

-- Test every tier/rank up to 100 rebirths plus a veteran stress case.
local builds = 0
for rank=0,13 do
	local lowHp,lowPower = rules.stats(1,rank,4)
	for tier=2,3 do
		local hp,power = rules.stats(2,rank,tier)
		assert(math.ceil(lowHp/power)==4 and math.ceil(hp/lowPower)==5)
		assert(hp-4*lowPower>0 and hp-4*lowPower<hp*.25)
	end
	for r=0,100 do
		local baseHp,basePower = rules.stats(r,rank,1)
		for tier=1,4 do
			local hp,power = rules.stats(r,rank,tier)
			local nextHp,nextPower = rules.stats(r+1,rank,tier)
			local rankHp,rankPower = rules.stats(r,rank+1,tier)
			assert(hp==baseHp and power==basePower+tier-1)
			assert(nextHp>=hp and nextPower>=power and rankHp>=hp and rankPower>=power)
			local equalHits = math.ceil(hp/power)
			assert(equalHits>=4 and equalHits<=5)
			builds+=1
		end
	end
end
local _,maxPower = rules.stats(1000000,13,4)
assert(maxPower<100)
print(builds,"combat builds passed, max power",maxPower)
