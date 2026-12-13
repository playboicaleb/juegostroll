--!strict
local AldoRules = {}

-- farmRate already includes ranks, rebirths, pets and active boosts.
-- Seconds of max farming each kill adds, by district. District 1 kept its
-- old value (Caleb: "el primer aldo está bien"); 2-4 grow slowly on purpose.
AldoRules.FarmSeconds = { 3, 3.5, 4, 5 }
function AldoRules.reward(base: number, district: number, multiplier: number, farmRate: number): number
	return math.floor(base * multiplier + (AldoRules.FarmSeconds[district] or 3) * farmRate)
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
