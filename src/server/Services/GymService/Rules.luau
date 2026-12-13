local Rules = { period = 240, signup = 30, duration = 120 }
local prizes = { 1, .5, .25 }

-- Combat uses its own curve. Income boosts and passes never change a duel.
-- After rebirth 7 the bonus tapers toward a limit, so veterans cannot one-shot beginners.
function Rules.stats(rebirths, rankLevel, tier)
	local r = math.max(0,rebirths)
	local extra = math.max(0,r-7)
	local progress = 1 + .16 * math.min(r,7) + .72 * extra / (extra+5)
	local scale = progress * (1 + .035 * math.clamp(rankLevel,0,13))
	local bonus = math.clamp(tier,1,4) - 1
	return math.round(100*scale), math.round(22*scale) + bonus
end

-- The last place never gets a prize (letting yourself die must not pay).
-- `performance` is 120 s of max farming (+15 s per extra fighter).
function Rules.reward(count, place, multiplier, practice, farmRate)
	if practice or count < 2 or place >= count or not prizes[place] then return 0 end
	local base = 100000 * (count - 1) * multiplier
	local performance = (farmRate or 0) * (120 + 15 * (count - 2))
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
