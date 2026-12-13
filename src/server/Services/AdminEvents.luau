local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Modules = ReplicatedStorage:WaitForChild("Modules")
local Net = require(Modules.Net)
local Registry = require(Modules.ServiceRegistry)

local AdminEvents = {}
local readyAt = {}
local economy
local data

local function isCreator(player)
	return game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId
end

local function treasureDrop()
	local chest = Instance.new("Part")
	chest.Name = "Caja sorpresa de La Siesta"
	chest.Size = Vector3.new(3.4, 2.2, 2.4)
	chest.Position = Vector3.new(0, 1.55, -20)
	chest.Anchored = true
	chest.Material = Enum.Material.WoodPlanks
	chest.Color = Color3.fromRGB(179, 121, 61)
	chest.Parent = workspace

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Reclamar"
	prompt.ObjectText = "Caja sorpresa · 2.000 Bombo"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.MaxActivationDistance = 10
	prompt.Parent = chest
	local claimed = {}
	prompt.Triggered:Connect(function(player)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not chest.Parent or not root or not hum or hum.Health <= 0 or (root.Position - chest.Position).Magnitude > 11
			or claimed[player.UserId] or not data.get(player) then return end
		claimed[player.UserId] = true
		economy.addGoo(player, 2000)
		Net.fireClient("Notify", player, "Caja sorpresa · +2.000 Bombo")
	end)
	task.delay(60, function() chest:Destroy() end)
	Net.fireAll("Announce", "¡Salió una caja sorpresa en la mitad de la calle! Tienes 60 segundos.")
end

local events = {
	boost = { cooldown = 210, run = function(player) economy.grantServerBoost(player, 2, 180) end },
	chest = { cooldown = 90, run = treasureDrop },
	boss = { cooldown = 120, run = function(player)
		if not Registry.get("BossService").spawnEventBoss() then
			Net.fireClient("Notify", player, "El Bombo ya está en la arena.")
			return false
		end
	end },
}

function AdminEvents:start()
	economy = Registry.get("EconomyService")
	data = Registry.get("DataManager")
	Net.onServer("AdminEvent", function(player, eventName)
		if not isCreator(player) then return end
		local event = events[eventName]
		if not event then return end
		local now = os.clock()
		local remaining = (readyAt[eventName] or 0) - now
		if remaining > 0 then
			Net.fireClient("Notify", player, ("Disponible en %d s."):format(math.ceil(remaining)))
			return
		end
		readyAt[eventName] = now + event.cooldown
		if event.run(player) == false then readyAt[eventName] = now + 3 end
	end)
end

function AdminEvents:onPlayerAdded(player)
	if isCreator(player) then player:SetAttribute("CanHostStreetEvents", true) end
end

return AdminEvents
