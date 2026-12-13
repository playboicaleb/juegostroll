--!strict
local AldoRules = {}

-- farmRate already includes ranks, rebirths, pets and active boosts.
function AldoRules.reward(base: number, district: number, multiplier: number, farmRate: number): number
	return math.floor(base * multiplier + 3 * district * farmRate)
end

-- District rivals share a short recovery window per player. This keeps groups
-- from bypassing the resistance curve by landing six hits on the same frame.
function AldoRules.incoming(base: number, rebirths: number, elapsed: number): number
	local progress = math.clamp(rebirths / 9, 0, 1)
	if elapsed < progress * progress then return 0 end
	return math.max(1, math.round(base / (1 + 4 * progress * progress)))
end

return AldoRules
