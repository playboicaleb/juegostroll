local GameConfig = require(script.Parent.GameConfig)
local Format = require(script.Parent.Format)
local Catalog = {}

Catalog.BossRequiredRebirths = 6
Catalog.Weapons = {
	{ name = "Espada de la Siesta", mesh = 483368738, texture = 483368752, originalHeight = 957.6954, length = 3.5, cost = 0, damage = 75, focus = 1, capacity = 30 },
	{ name = "Sable Chancletazo", mesh = 497833725, texture = 497833727, originalHeight = 4.9808874, length = 4.4, cost = 6000, damage = 145, focus = 3, capacity = 90 },
	{ name = "Mandoble Ya Voy", mesh = 494650965, texture = 494650969, originalHeight = 4.014943, length = 4.5, cost = 85000, damage = 260, focus = 7, capacity = 210 },
	{ name = "Rompebombos", mesh = 497301002, texture = 497301004, originalHeight = 5.615202, length = 5.5, cost = 2500000, damage = 425, focus = 15, capacity = 450 },
}

function Catalog.get(title, player, balance, rebirths, petCount)
	local rows = {}
	if title == "Armería" then
		local current = player:GetAttribute("ShopEquipped") or 1
		local owned = player:GetAttribute("ShopWeapons") or 1
		for id, weapon in Catalog.Weapons do
			local locked = id == #Catalog.Weapons and rebirths < Catalog.BossRequiredRebirths
			local purchased = bit32.band(owned, bit32.lshift(1, id - 1)) ~= 0
			rows[id] = {
				id = id, title = weapon.name,
				detail = ("%d daño base%s"):format(weapon.damage, if locked then (" · %d renacimientos"):format(Catalog.BossRequiredRebirths) else ""),
				action = if locked then "Bloqueada" elseif current == id then "Equipada"
					elseif purchased then "Equipar" else Format.number(weapon.cost) .. " Bombo",
				enabled = not locked and current ~= id and (purchased or balance >= weapon.cost),
			}
		end
		return "¿Con qué vas a pelear hoy?", rows
	elseif title == "Canje ninja" then
		local focus = player:GetAttribute("NinjaFocus") or 0
		return "Cada punto de concentración vale 5 Bombo.", {
			{ id = 1, title = "Concentración", detail = Format.number(focus) .. " disponible",
				action = "+" .. Format.number(focus * 5) .. " Bombo", enabled = focus > 0 },
		}
	elseif title == "Cajas de mascotas" then
		for _, count in { 1, 10 } do
			local cost = count * GameConfig.EggCost
			local full = (petCount or 0) + count > GameConfig.MaxPets
			table.insert(rows, { id = count, title = if count == 1 then "Una caja" else "Diez cajas",
				detail = ("%d renacimientos"):format(GameConfig.BoxRebirths),
				action = if full then "Sin espacio" else Format.number(cost) .. " Bombo", enabled = not full and rebirths >= GameConfig.BoxRebirths and balance >= cost })
		end
		return "Peces 88% · Ronnie 11% · 🐷🍎 1%", rows
	elseif title == "Tienda de rangos" then
		local current = player:GetAttribute("ShopRank") or 0
		local currentLevel = GameConfig.streetRankLevel(current)
		for level, id in GameConfig.StreetRankOrder do
			local rank = GameConfig.StreetRanks[id]
			rows[level] = { id = id, title = ("%s · %.2gx"):format(rank.name, rank.mult),
				detail = ("%d renacimientos · +%d vida · +%d%% daño"):format(rank.rebirths, rank.health, math.round((rank.damage - 1) * 100)),
				action = if level <= currentLevel then "Adquirido" else Format.number(rank.cost) .. " Bombo",
				enabled = level == currentLevel + 1 and rebirths >= rank.rebirths and balance >= rank.cost }
		end
		return "Sube de rango para ganar más Bombo, vida y daño.", rows
	end
	return nil, nil
end

return Catalog
