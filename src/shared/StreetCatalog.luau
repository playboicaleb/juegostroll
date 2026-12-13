local GameConfig = require(script.Parent.GameConfig)
local Format = require(script.Parent.Format)
local Catalog = {}

Catalog.BossRequiredRebirths = 10
Catalog.Weapons = {
	{ name = "Espada de la Siesta", mesh = 483368738, texture = 483368752, originalHeight = 957.6954, length = 3.5, cost = 0, damage = 75, focus = 1, capacity = 30 },
	{ name = "Sable Chancletazo", mesh = 497833725, texture = 497833727, originalHeight = 4.9808874, length = 4.4, cost = 6000, damage = 145, focus = 3, capacity = 90 },
	{ name = "Mandoble Ya Voy", mesh = 494650965, texture = 494650969, originalHeight = 4.014943, length = 4.5, cost = 85000, damage = 260, focus = 7, capacity = 210 },
	{ name = "Rompebombos", mesh = 497301002, texture = 497301004, originalHeight = 5.615202, length = 5.5, cost = 2500000, damage = 425, focus = 15, capacity = 450 },
}

function Catalog.get(title, player, balance, rebirths)
	local rows = {}
	if title == "Armería" then
		local current = player:GetAttribute("ShopEquipped") or 1
		local owned = player:GetAttribute("ShopWeapons") or 1
		for id, weapon in Catalog.Weapons do
			local locked = id == #Catalog.Weapons and rebirths < Catalog.BossRequiredRebirths
			local purchased = bit32.band(owned, bit32.lshift(1, id - 1)) ~= 0
			rows[id] = {
				id = id, title = weapon.name,
				detail = ("%d daño base%s"):format(weapon.damage, if locked then " · 10 renacimientos" else ""),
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
			table.insert(rows, { id = count, title = if count == 1 then "Una caja" else "Diez cajas",
				detail = ("%d renacimientos"):format(GameConfig.BoxRebirths),
				action = Format.number(cost) .. " Bombo", enabled = rebirths >= GameConfig.BoxRebirths and balance >= cost })
		end
		return "Peces 88% · Ronnie 11% · 🐷🍎 1%", rows
	elseif title == "Tienda de rangos" then
		local current = player:GetAttribute("ShopRank") or 0
		for id, rank in GameConfig.StreetRanks do
			rows[id] = { id = id, title = ("%s · %d×"):format(rank.name, rank.mult),
				detail = ("%d renacimientos · +%d vida"):format(rank.rebirths, rank.health),
				action = if current >= id then "Adquirido" else Format.number(rank.cost) .. " Bombo",
				enabled = id == current + 1 and rebirths >= rank.rebirths and balance >= rank.cost }
		end
		return "Tu rango dura hasta el próximo renacimiento.", rows
	end
	return nil, nil
end

return Catalog
