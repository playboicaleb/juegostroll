--[[
	MapService: the "🗺️ Mapas" panel. Teleports a player to a map.

	Maps live in GameConfig.Maps. Only La Siesta is open; St Mary says
	PRÓXIMAMENTE and the server refuses it anyway.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules.GameConfig)
local Net = require(Modules.Net)

local MapService = {}
local nextTravel: { [Player]: number } = {}

local function travel(player: Player, mapId: string)
	local map
	for _, entry in GameConfig.Maps do
		if entry.id == mapId then map = entry end
	end
	if not map or not map.open then
		Net.fireClient("Notify", player, "Ese mapa todavía no está abierto. ¡Próximamente!")
		return
	end
	if player:GetAttribute("InGym") then
		Net.fireClient("Notify", player, "Termina el Gym primero.")
		return
	end
	local now = os.clock()
	if now < (nextTravel[player] or 0) then return end
	nextTravel[player] = now + 3
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum or hum.Health <= 0 then return end
	local spawn = workspace:FindFirstChild(map.spawn, true)
	if not spawn or not spawn:IsA("BasePart") then return end
	char:PivotTo(spawn.CFrame + Vector3.new(0, 4, 0))
	Net.fireClient("Notify", player, "Bienvenido a " .. map.name)
end

function MapService:start()
	Net.onServer("TravelMap", travel)
end

function MapService:onPlayerRemoving(player: Player)
	nextTravel[player] = nil
end

return MapService
