local Rules = { period = 240, signup = 30, duration = 120 }
local prizes = { 1, .5, .25 }

function Rules.reward(count, place, multiplier, practice, farmRate)
	if practice or count < 2 or place > count or not prizes[place] then return 0 end
	local base = 100000 * (count - 1) * multiplier
	local performance = (farmRate or 0) * (300 + 30 * (count - 2))
	return math.floor((base + performance) * prizes[place])
end

-- Last standing wins. At timeout, break ties by eliminations then health.
function Rules.before(a,b)
	if a.out ~= b.out then return a.out > b.out end
	if a.kills ~= b.kills then return a.kills > b.kills end
	if a.hp ~= b.hp then return a.hp > b.hp end
	return a.seed < b.seed
end
return Rules
