--!strict
local AldoRules = {}

-- farmRate already includes ranks, rebirths, pets and active boosts.
-- Each kill pays 2 s of max farming per district level (district 4 = 8 s).
function AldoRules.reward(base: number, district: number, multiplier: number, farmRate: number): number
	return math.floor(base * multiplier + 2 * district * farmRate)
end

-- Aldos respawn fast, so killing them nonstop would beat farming by far.
-- Up to FULL_PER_MINUTE kills in the last 60 s pay in full; past that each
-- kill pays FULL_PER_MINUTE / recentKills (10 kills in a minute ≈ 6 full ones).
AldoRules.FULL_PER_MINUTE = 6
function AldoRules.fatigue(recentKills: number): number
	if recentKills <= AldoRules.FULL_PER_MINUTE then return 1 end
	return AldoRules.FULL_PER_MINUTE / recentKills
end

-- District rivals share a short recovery window per player. This keeps groups
-- from bypassing the resistance curve by landing six hits on the same frame.
function AldoRules.incoming(base: number, rebirths: number, elapsed: number): number
	local progress = math.clamp(rebirths / 9, 0, 1)
	if elapsed < progress * progress then return 0 end
	return math.max(1, math.round(base / (1 + 4 * progress * progress)))
end

return AldoRules
