--[[
	MapService: the "🗺️ Mapas" panel. Teleports a player to a map.

	Maps live in GameConfig.Maps. St Mary is a server-authorized admin preview.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules.GameConfig)
local Net = require(Modules.Net)

local MapService = {}
local nextTravel: { [Player]: number } = {}

local Registry = require(Modules.ServiceRegistry)
local school = game:GetService("ServerScriptService"):WaitForChild("StMary")

local function populate()
	for _, room in school:GetChildren() do
		if not room.Name:match("^Aula ") then continue end
		local ok, err = pcall(function()
			local desc = Instance.new("HumanoidDescription")
			desc.TorsoColor = Color3.fromRGB(230,236,245)
			desc.LeftLegColor = Color3.fromRGB(34,49,82)
			desc.RightLegColor = desc.LeftLegColor
			local npc = Players:CreateHumanoidModelFromDescriptionAsync(desc, Enum.HumanoidRigType.R6)
			desc:Destroy()
			npc.Name = "Estudiante"
			npc.HumanoidRootPart.Anchored = true
			npc.Humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			npc:PivotTo(room.Suelo.CFrame * CFrame.new(1,3.2,-12) * CFrame.Angles(0,math.pi,0))
			npc.Parent = room
		end)
		if not ok then warn("St Mary",err) end
	end
end

local function travel(player: Player, mapId: string)
	local map
	for _, entry in GameConfig.Maps do
		if entry.id == mapId then map = entry end
	end
	local preview = mapId == "stmary"
	if preview and not Registry.get("AdminEvents").canHost(player) then return end
	if not map or (not map.open and not preview) then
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
	if preview and school.Parent ~= workspace then
		school.Parent = workspace
		task.defer(populate)
	end
	local spawn = if preview then school:FindFirstChild(map.spawn) else workspace:FindFirstChild(map.spawn, true)
	if not spawn or not spawn:IsA("BasePart") then return end
	local pos = spawn.Position + Vector3.new(0, 4, 0)
	char:PivotTo(if preview then CFrame.lookAt(pos,pos-Vector3.xAxis) else spawn.CFrame + Vector3.yAxis*4)
	char:SetAttribute("StMary",preview)
	if preview then Net.fireClient("SchoolView",player,pos) end
	Net.fireClient("Notify", player, "Bienvenido a " .. map.name)
end

function MapService:start()
	Net.onServer("TravelMap", travel)
end

function MapService:onPlayerRemoving(player: Player)
	nextTravel[player] = nil
end

return MapService
