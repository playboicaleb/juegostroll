local rules = require("../src/shared/AldoRules")
local districts = {{6,165},{12,300},{20,600},{32,1200}}
for _,d in districts do
	local previous = d[1]
	for rebirth=0,20 do
		local damage = rules.incoming(d[1], rebirth, math.huge)
		assert(damage > 0 and damage <= previous)
		if rebirth == 0 then assert(damage == d[1]) end
		if rebirth > 9 then assert(damage == previous) end
		previous = damage
	end
end
-- Simulate simultaneous and staggered groups without regeneration or rank bonuses.
for _,base in {20,32} do
	for _,spacing in {0,.25} do
		local hp,last = 190,-math.huge
		for cycle=0,60 do
			for npc=0,5 do
				local t = 1.5*cycle + npc*spacing
				local amount = rules.incoming(base,9,t-last)
				if amount>0 then last=t end
				hp -= amount
				if hp<=0 then break end
			end
			if hp<=0 then break end
		end
		assert(hp<=0 and last >= (if base==32 then 31 else 47))
		print("Base",base,"spacing",spacing,"seconds",last)
	end
end
for _,mult in {1,5.5,47,1000} do
	local last = 0
	for tier,d in districts do
		local payout = rules.reward(d[2],tier,mult,100*mult)
		assert(payout==math.floor((d[2]+100*rules.FarmSeconds[tier])*mult) and payout>last)
		assert(rules.reward(d[2],tier,mult,200*mult)>payout)
		last=payout
	end
end
assert(rules.fatigue(1) == 1 and rules.fatigue(6) == 1)
assert(rules.fatigue(12) == .5)
-- However fast you kill, a minute of Aldos pays at most ~6 full kills.
for kills=1,120 do
	local total = 0
	for k=1,kills do total += rules.fatigue(k) end
	assert(total <= 6 * (1 + math.log(math.max(1,kills/6))) + 1e-9)
end
print("Aldo resistance and income scaling passed")
