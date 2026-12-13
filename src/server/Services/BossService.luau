--[[
	BossService: the NPCs and the boss fight.

	  * Zaira, Paolo's nanny. You can talk to her, and she cooks: her food gives
	    2x Bombo for a while.
	  * Dagamara, Paolo's mom. You can talk to her.
	  * EL BOMBO, a giant boss at the end of the street. Every player gets a starter sword, with upgrades at the armory. Whoever hits him before he dies gets a huge pile of Bombo.

	Talking uses ProximityPrompts, so it works on PC, phone and console (PS5).
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Net = require(Modules.Net)
local Registry = require(Modules.ServiceRegistry)
local Format = require(Modules.Format)

local BossService = {}

-- ============================================================ TUNING
local BOSS_NAME = "EL BOMBO"
local BOSS_HEALTH = 13500
local BOSS_REQUIRED_REBIRTHS = 10
local BOSS_SCALE = 4
local BOSS_HOME = Vector3.new(0, 4, 120)
local BOSS_AGGRO_RANGE = 90 -- how far from home he chases players
local BOSS_HIT_RANGE = 14
local BOSS_DAMAGE = 25
local BOSS_ATTACK_COOLDOWN = 1.7
local BOSS_RESPAWN = 60

local WEAPONS = {
	{ name = "Espada de la Siesta", cost = 0, damage = 75, color = Color3.fromRGB(184, 222, 245) },
	{ name = "Sable Chancletazo", cost = 900, damage = 145, color = Color3.fromRGB(83, 255, 159) },
	{ name = "Mandoble Ya Voy", cost = 6500, damage = 260, color = Color3.fromRGB(205, 106, 255) },
	{ name = "Rompebombos", cost = 50000, damage = 425, color = Color3.fromRGB(255, 167, 60) },
}
local SWORD_COOLDOWN = 0.45
local SWORD_RANGE = 12 -- extra on top of the boss's size

-- Reward: a flat pile plus a lot of the player's own income, so it stays huge
-- whether you just started or have been farming for weeks.
local REWARD_FLAT = 25000
local REWARD_CLICKS = 600 -- times your click power
local REWARD_AUTO_SECONDS = 300 -- times your income per second

local FOOD_MULT = 2
local FOOD_SECONDS = 90
local FOOD_COOLDOWN = 180

local ZAIRA_LINES = {
	"¡Hola mi amor! ¿Ya comiste? Pídeme comida, que está calientita.",
	"Paolo no ha recogido su cuarto desde el 2019.",
	"Si vas a pelear con El Bombo, compra Rompebombos. Las otras espadas rebotan.",
	"Hice arroz con pollo, pero Paolo se comió todo el pollo.",
	"No le digas a la señora Dagamara que Paolo estaba jugando hasta las 4 de la mañana.",
	"Aquí en el barrio no hay agua, pero comida nunca falta.",
}
local DAGAMARA_LINES = {
	"¿Tú eres amigo de Paolo? Dile que venga a comer YA.",
	"¡PAOLO! ¿Dónde está ese muchacho?",
	"Ese Bombo no se farmea solo, ponte a trabajar.",
	"Si le ganas a El Bombo, te invito un fresco.",
	"Paolo dice que es el rey de la calle. El rey de la calle no lava ni un plato.",
	"Cuidado con El Bombo al final de la calle, está bravo hoy.",
}
local FOODS = { "Arroz con pollo", "Sancocho", "Patacones", "Hojaldras", "Carimañolas", "Arroz con frijoles" }

local npcFolder: Folder
local Economy: any
local Data: any
local foodCooldown: { [Player]: number } = {}
local swordCooldown: { [Player]: number } = {}
local gateNotice: { [Player]: number } = {}
local rivals = {}

-- ============================================================ HELPERS
local function makeAvatar(name: string, colors: { skin: Color3, shirt: Color3, pants: Color3 }, muscular: boolean?): Model?
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = colors.skin
	desc.LeftArmColor = colors.skin
	desc.RightArmColor = colors.skin
	desc.TorsoColor = colors.shirt
	desc.LeftLegColor = colors.pants
	desc.RightLegColor = colors.pants
	if muscular then
		desc.WidthScale = 1.25
		desc.DepthScale = 1.2
	end
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		warn("[BossService] could not create avatar for " .. name .. ": " .. tostring(model))
		return nil
	end
	model.Name = name
	-- poor clothes: patches sewn on, a little dirty
	local patchColors = { Color3.fromRGB(110, 80, 55), Color3.fromRGB(90, 90, 85), Color3.fromRGB(140, 120, 90) }
	for _, partName in { "UpperTorso", "LowerTorso", "LeftUpperLeg", "RightLowerLeg", "LeftUpperArm" } do
		local bp = model:FindFirstChild(partName) :: BasePart?
		if bp then
			local patch = Instance.new("Part")
			patch.Name = "Remiendo"
			patch.Size = Vector3.new(bp.Size.X * 0.45, bp.Size.Y * 0.4, 0.06)
			patch.Color = patchColors[math.random(#patchColors)]
			patch.Material = Enum.Material.Fabric
			patch.CanCollide = false
			patch.Massless = true
			patch.CFrame = bp.CFrame
				* CFrame.new(math.random(-10, 10) / 40 * bp.Size.X, math.random(-10, 10) / 40 * bp.Size.Y, -bp.Size.Z / 2 - 0.03)
				* CFrame.Angles(0, 0, math.rad(math.random(-20, 20)))
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = bp
			weld.Part1 = patch
			weld.Parent = patch
			patch.Parent = model
		end
		if bp then
			bp.Material = Enum.Material.Fabric
		end
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "Remiendo" and (d.Name:find("Foot") or d.Name:find("Hand") or d.Name == "Head") then
			d.Material = Enum.Material.SmoothPlastic
		end
	end
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.DisplayName = name
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	hum.NameDisplayDistance = 60
	return model
end

-- Speech bubble above an NPC, visible to everyone nearby.
local function makeBubble(head: BasePart): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Name = "Burbuja"
	gui.Size = UDim2.fromOffset(320, 90)
	gui.StudsOffset = Vector3.new(0, 4, 0)
	gui.MaxDistance = 60
	gui.AlwaysOnTop = true
	gui.Enabled = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	label.BackgroundTransparency = 0.1
	label.TextColor3 = Color3.fromRGB(20, 20, 20)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextWrapped = true
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = label
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = label
	label.Parent = gui
	gui.Parent = head
	return label
end

local function say(label: TextLabel, text: string)
	label.Text = text
	local gui = label.Parent :: BillboardGui
	gui.Enabled = true
	local token = tick()
	label:SetAttribute("Token", token)
	task.delay(6, function()
		if label:GetAttribute("Token") == token then
			gui.Enabled = false
		end
	end)
end

local function prompt(parent: Instance, action: string, objectText: string, key: Enum.KeyCode): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = objectText
	p.KeyboardKeyCode = key
	p.GamepadKeyCode = key == Enum.KeyCode.E and Enum.KeyCode.ButtonX or Enum.KeyCode.ButtonY
	p.MaxActivationDistance = 12
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

local function block(props)
	local p = Instance.new("Part")
	p.Anchored = true
	for k, v in props do
		if k ~= "Parent" then
			(p :: any)[k] = v
		end
	end
	p.Parent = props.Parent or npcFolder
	return p
end


local function attach(parent: Instance, anchor: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?)
	local piece = Instance.new("Part")
	piece.Name = name
	piece.Size = size
	piece.Color = color
	piece.Material = material
	piece.Shape = shape or Enum.PartType.Block
	piece.CanCollide = false
	piece.CanTouch = false
	piece.CanQuery = false
	piece.Massless = true
	piece.CFrame = anchor.CFrame * offset
	piece.Parent = parent
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = anchor
	weld.Part1 = piece
	weld.Parent = piece
	return piece
end

local function addMuscles(model: Model)
	for _, piece in model:GetChildren() do
		if piece.Name == "Remiendo" then piece:Destroy() end
	end
	for _, side in { "Left", "Right" } do
		local arm = model:FindFirstChild(side .. "UpperArm")
		if arm and arm:IsA("BasePart") then
			attach(model, arm, "Bíceps", arm.Size * Vector3.new(2.35, 1.12, 2.1),
				CFrame.new(side == "Left" and -arm.Size.X * 0.28 or arm.Size.X * 0.28, arm.Size.Y * 0.12, -arm.Size.Z * 0.25), arm.Color, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
		end
	end
	local torso = model:FindFirstChild("UpperTorso")
	if torso and torso:IsA("BasePart") then
		for _, side in { -1, 1 } do
			attach(model, torso, "Pectoral", torso.Size * Vector3.new(0.75, 0.62, 1.0),
				CFrame.new(side * torso.Size.X * 0.30, torso.Size.Y * 0.19, -torso.Size.Z * 0.45),
				torso.Color, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
		end
		for row = 1, 3 do
			for _, side in { -1, 1 } do
				attach(model, torso, "Abdominal", torso.Size * Vector3.new(0.36, 0.22, 0.40),
					CFrame.new(side * torso.Size.X * 0.19, torso.Size.Y * (0.08 - row * 0.17), -torso.Size.Z * 0.48),
					torso.Color:Lerp(Color3.fromRGB(115, 64, 43), 0.10), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
			end
		end
	end
end

local function placeNpc(model: Model, position: Vector3, lookAt: Vector3)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local height = hum.HipHeight + root.Size.Y / 2
	model:PivotTo(CFrame.lookAt(position + Vector3.new(0, height, 0), Vector3.new(lookAt.X, position.Y + height, lookAt.Z)))
	root.Anchored = true
	model.Parent = npcFolder
end

-- ============================================================ NPCs
local function buildZaira()
	local pos = Vector3.new(-9, 0.4, -128)
	local model = makeAvatar("Zaira", {
		skin = Color3.fromRGB(160, 110, 80),
		shirt = Color3.fromRGB(165, 120, 130), -- old faded pink blouse
		pants = Color3.fromRGB(85, 90, 105), -- worn-out jeans
	})
	-- her food stand
	block({ Name = "Mesa", Size = Vector3.new(8, 0.6, 4), Position = pos + Vector3.new(-1, 3, 4), Color = Color3.fromRGB(120, 80, 50), Material = Enum.Material.Wood })
	for _, o in { Vector3.new(-4.5, 1.4, 2.4), Vector3.new(2.5, 1.4, 2.4), Vector3.new(-4.5, 1.4, 5.6), Vector3.new(2.5, 1.4, 5.6) } do
		block({ Name = "Pata", Size = Vector3.new(0.5, 2.8, 0.5), Position = pos + o, Color = Color3.fromRGB(100, 65, 40), Material = Enum.Material.Wood })
	end
	local pot = block({
		Name = "Olla",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(2, 2.6, 2.6),
		CFrame = CFrame.new(pos + Vector3.new(-2, 4.3, 4)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(150, 150, 155),
		Material = Enum.Material.Metal,
	})
	local steam = Instance.new("Smoke")
	steam.Color = Color3.fromRGB(255, 255, 255)
	steam.Opacity = 0.08
	steam.RiseVelocity = 3
	steam.Size = 1
	steam.Parent = pot
	local sign = block({ Name = "Letrero", Size = Vector3.new(6, 2, 0.3), Position = pos + Vector3.new(-1, 7.5, 6), Color = Color3.fromRGB(240, 230, 200), Material = Enum.Material.Wood })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "COMIDA DE ZAIRA"
	t.Font = Enum.Font.PermanentMarker
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(180, 30, 30)
	t.Parent = sg
	sg.Parent = sign
	local sg2 = sg:Clone()
	sg2.Face = Enum.NormalId.Back
	sg2.Parent = sign

	if not model then return end
	placeNpc(model, pos, pos + Vector3.new(0, 0, -10))
	local head = model:FindFirstChild("Head") :: BasePart
	local bubble = makeBubble(head)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart

	local talk = prompt(root, "Hablar", "Zaira (la nana)", Enum.KeyCode.E)
	talk.Triggered:Connect(function(player)
		say(bubble, ZAIRA_LINES[math.random(#ZAIRA_LINES)])
	end)

	local food = prompt(root, "Pedir comida", "Zaira (la nana)", Enum.KeyCode.F)
	food.UIOffset = Vector2.new(0, 60)
	food.Triggered:Connect(function(player)
		local now = os.clock()
		local readyAt = foodCooldown[player] or 0
		if now < readyAt then
			say(bubble, ("Espérate %d segundos, que todavía se está cocinando."):format(math.ceil(readyAt - now)))
			return
		end
		foodCooldown[player] = now + FOOD_COOLDOWN
		local dish = FOODS[math.random(#FOODS)]
		say(bubble, ("¡Toma tu %s, %s! Come rápido que se enfría."):format(dish, player.DisplayName))
		Economy.grantBoost(player, FOOD_MULT, FOOD_SECONDS)
		Net.fireClient("Notify", player, ("Comiste %s: %dx Bombo por %d segundos"):format(dish, FOOD_MULT, FOOD_SECONDS))
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.Health = hum.MaxHealth
		end
	end)
end

local function buildDagamara()
	local pos = Vector3.new(9, 0.4, -126)
	local model = makeAvatar("Dagamara", {
		skin = Color3.fromRGB(175, 125, 95),
		shirt = Color3.fromRGB(175, 160, 120), -- stained house dress
		pants = Color3.fromRGB(120, 105, 95),
	})
	-- her plastic chair
	block({ Name = "Silla", Size = Vector3.new(3, 0.4, 3), Position = pos + Vector3.new(0, 2, 2.5), Color = Color3.fromRGB(245, 245, 245), Material = Enum.Material.Plastic })
	block({ Name = "Silla", Size = Vector3.new(3, 3.4, 0.4), Position = pos + Vector3.new(0, 3.9, 4), Color = Color3.fromRGB(245, 245, 245), Material = Enum.Material.Plastic })

	if not model then return end
	placeNpc(model, pos, pos + Vector3.new(0, 0, -10))
	local head = model:FindFirstChild("Head") :: BasePart
	local bubble = makeBubble(head)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local talk = prompt(root, "Hablar", "Dagamara (mamá de Paolo)", Enum.KeyCode.E)
	talk.Triggered:Connect(function(player)
		say(bubble, DAGAMARA_LINES[math.random(#DAGAMARA_LINES)])
	end)
end

-- ============================================================ BOSS
local boss: Model? = nil
local bossHum: Humanoid? = nil
local damageBy: { [Player]: number } = {}

local function rewardFor(player: Player): number
	local click = Economy.getClickPower(player)
	local auto = Economy.getAutoIncome(player)
	return math.floor(REWARD_FLAT + click * REWARD_CLICKS + auto * REWARD_AUTO_SECONDS)
end

local spawnBoss

local function onBossDied()
	local hitters = damageBy
	damageBy = {}
	for player, dmg in hitters do
		if player.Parent and dmg > 0 then
			local profile = Data.get(player)
			local firstWin = profile and not profile.stats.bomboWins
			if profile then
				profile.stats.bomboWins = (profile.stats.bomboWins or 0) + 1
				profile.crystals += if firstWin then 250 else 50
			end
			local amount = rewardFor(player)
			Economy.addGoo(player, amount)
			Net.fireClient("Notify", player, ("¡EL BOMBO cayó! +%s Bombo y %d cristales"):format(Format.number(amount), if firstWin then 250 else 50))
		end
	end
	Net.fireAll("Announce", ("¡EL BOMBO cayó! Vuelve en %d segundos..."):format(BOSS_RESPAWN))
	task.delay(4, function()
		if boss then
			boss:Destroy()
			boss = nil
		end
	end)
	task.delay(BOSS_RESPAWN, spawnBoss)
end

function spawnBoss()
	local model = makeAvatar(BOSS_NAME, {
		skin = Color3.fromRGB(181, 117, 78),
		shirt = Color3.fromRGB(181, 117, 78), -- chest
		pants = Color3.fromRGB(43, 38, 54), -- arena shorts
	}, true)
	if not model then
		task.delay(10, spawnBoss)
		return
	end
	addMuscles(model)
	model:ScaleTo(BOSS_SCALE)
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.MaxHealth = BOSS_HEALTH
	hum.Health = BOSS_HEALTH
	hum.WalkSpeed = 11
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Subject
	hum.HealthDisplayDistance = 120
	hum.NameDisplayDistance = 120
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	hum.BreakJointsOnDeath = true

	-- a big drum ("bombo") strapped to his chest
	local torso = (model:FindFirstChild("LowerTorso") or model:FindFirstChild("Torso")) :: BasePart
	if torso then
		local drum = Instance.new("Part")
		drum.Name = "Bombo"
		drum.Shape = Enum.PartType.Cylinder
		drum.Size = Vector3.new(1.2, 2.25, 2.25) * (BOSS_SCALE / 2)
		drum.Color = Color3.fromRGB(200, 30, 30)
		drum.Material = Enum.Material.SmoothPlastic
		drum.CanCollide = false
		drum.Massless = true
		drum.CFrame = torso.CFrame * CFrame.new(0, -torso.Size.Y * 0.23, -torso.Size.Z / 2 - drum.Size.X / 2) * CFrame.Angles(0, math.rad(90), 0)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = torso
		weld.Part1 = drum
		weld.Parent = drum
		drum.Parent = model
	end

	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	model:PivotTo(CFrame.new(BOSS_HOME + Vector3.new(0, hum.HipHeight + root.Size.Y / 2, 0)) * CFrame.Angles(0, math.rad(180), 0))
	model.Parent = Workspace
	root:SetNetworkOwner(nil)

	boss = model
	bossHum = hum
	damageBy = {}
	hum.Died:Once(onBossDied)
	Net.fireAll("Announce", "¡EL BOMBO apareció! Necesitas 10 renacimientos y Rompebombos.")

	-- AI: chase the closest player near home, hit whoever is close
	task.spawn(function()
		local lastAttack = 0
		local lastPulse = 0
		local enraged = false
		while boss == model and hum.Health > 0 do
			if not enraged and hum.Health <= hum.MaxHealth / 2 then
				enraged = true
				hum.WalkSpeed = 14
				hum.DisplayName = "EL BOMBO · ENFURECIDO"
				local aura = Instance.new("Highlight")
				aura.FillColor = Color3.fromRGB(255, 67, 37)
				aura.FillTransparency = 0.7
				aura.OutlineColor = Color3.fromRGB(255, 183, 54)
				aura.Parent = model
				Net.fireAll("Announce", "¡EL BOMBO se enfureció! Sus golpes ahora son más fuertes.")
			end
			local target: BasePart? = nil
			local best = math.huge
			for _, player in Players:GetPlayers() do
				local char = player.Character
				local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				local phum = char and char:FindFirstChildOfClass("Humanoid")
				if hrp and phum and phum.Health > 0 and (hrp.Position - BOSS_HOME).Magnitude < BOSS_AGGRO_RANGE then
					local d = (hrp.Position - root.Position).Magnitude
					if d < best then
						best = d
						target = hrp
					end
				end
			end
			if target then
				hum:MoveTo(target.Position)
				if enraged and best < 20 and os.clock() - lastPulse > 7 then
					lastPulse = os.clock()
					local center = Vector3.new(root.Position.X, 0.72, root.Position.Z)
					local circle = block({ Name = "Golpe sísmico", Shape = Enum.PartType.Cylinder,
						Size = Vector3.new(0.12, 30, 30), Color = Color3.fromRGB(255, 54, 26),
						Material = Enum.Material.Neon, Transparency = 0.45, CanCollide = false,
						CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90)) })
					hum:MoveTo(root.Position)
					task.wait(1.1)
					circle:Destroy()
					if hum.Health > 0 then
						for _, nearby in Players:GetPlayers() do
							local char = nearby.Character
							local victimRoot = char and char:FindFirstChild("HumanoidRootPart")
							local victim = char and char:FindFirstChildOfClass("Humanoid")
							if victimRoot and victim and (victimRoot.Position - center).Magnitude < 15 then
								victim:TakeDamage(52)
							end
						end
					end
					lastAttack = os.clock()
				elseif best < BOSS_HIT_RANGE and os.clock() - lastAttack > BOSS_ATTACK_COOLDOWN then
					lastAttack = os.clock()
					local phum = target.Parent and target.Parent:FindFirstChildOfClass("Humanoid")
					if phum then
						phum:TakeDamage(BOSS_DAMAGE)
						local away = (target.Position - root.Position) * Vector3.new(1, 0, 1)
						if away.Magnitude > 0 then
							target.AssemblyLinearVelocity = away.Unit * 46 + Vector3.new(0, 19, 0)
						end
					end
				end
			else
				hum:MoveTo(BOSS_HOME)
				if hum.Health < hum.MaxHealth then
					hum.Health = math.min(hum.MaxHealth, hum.Health + 22) -- heals if everyone runs
				end
			end
			task.wait(0.25)
		end
	end)
end

-- ============================================================ SWORD
local function makeSword(weapon): Tool
	local tool = Instance.new("Tool")
	tool.Name = weapon.name
	tool.ToolTip = ("%d de daño contra EL BOMBO"):format(weapon.damage)
	tool.CanBeDropped = false
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.32, 1.25, 0.32)
	handle.Color = Color3.fromRGB(34, 26, 43)
	handle.Material = Enum.Material.Fabric
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool
	if weapon == WEAPONS[1] then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.FileMesh
		mesh.MeshId = "rbxasset://fonts/sword.mesh"
		mesh.TextureId = "rbxasset://textures/SwordTexture.png"
		mesh.Parent = handle
		return tool
	end
	local metal = Color3.fromRGB(212, 161, 75)
	local bladeHeight = 2.6 + weapon.damage / 260
	if weapon == WEAPONS[#WEAPONS] then
		for _, side in { -1, 1 } do
			attach(tool, handle, "Guarda de dragón", Vector3.new(0.36, 1.1, 0.51),
				CFrame.new(side * 0.71, 0.9, 0) * CFrame.Angles(0, 0, math.rad(-side * 38)),
				Color3.fromRGB(69, 39, 49), Enum.Material.Metal)
			attach(tool, handle, "Filo dorado", Vector3.new(0.22, bladeHeight - 0.5, 0.32),
				CFrame.new(side * 0.37, 1.1 + bladeHeight / 2, 0), weapon.color, Enum.Material.Neon)
		end
		attach(tool, handle, "Joya", Vector3.new(0.52, 0.52, 0.49),
			CFrame.new(0, 0.7, 0) * CFrame.Angles(0, 0, math.rad(45)), weapon.color, Enum.Material.Neon)
	end
	attach(tool, handle, "Pomo", Vector3.new(0.5, 0.28, 0.5), CFrame.new(0, -0.7, 0), metal, Enum.Material.Metal)
	attach(tool, handle, "Guarda", Vector3.new(1.65, 0.29, 0.47), CFrame.new(0, 0.7, 0), metal, Enum.Material.Metal)
	attach(tool, handle, "Hoja", Vector3.new(0.68, bladeHeight, 0.24), CFrame.new(0, 0.85 + bladeHeight / 2, 0), weapon.color, Enum.Material.Metal)
	attach(tool, handle, "Filo brillante", Vector3.new(0.17, bladeHeight, 0.27), CFrame.new(0, 0.85 + bladeHeight / 2, 0), weapon.color, Enum.Material.Neon)
	attach(tool, handle, "Punta", Vector3.new(0.48, 0.55, 0.21),
		CFrame.new(0, bladeHeight + 0.92, 0) * CFrame.Angles(0, 0, math.rad(45)), weapon.color, Enum.Material.Metal)
	return tool
end

local function onSwing(player: Player, tool: Tool, weapon)
	local char = player.Character
	local fighter = char and char:FindFirstChildOfClass("Humanoid")
	if tool.Parent ~= char or not fighter or fighter.Health <= 0 then return end
	local now = os.clock()
	if now - (swordCooldown[player] or 0) < SWORD_COOLDOWN then return end
	swordCooldown[player] = now

	-- little slash: tilt the grip forward for a moment
	tool.GripForward = Vector3.new(0, -1, 0)
	task.delay(0.15, function()
		tool.GripForward = Vector3.new(0, 0, -1)
	end)

	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local bestDistance = 8
	local rival
	for _, candidate in rivals do
		local distance = (candidate.root.Position - hrp.Position).Magnitude
		if candidate.hum.Health > 0 and distance < bestDistance then
			bestDistance = distance
			rival = candidate
		end
	end
	if rival then
		rival.lastHitter = player
		rival.hum:TakeDamage(weapon.damage)
		if rival.hum.Health > 0 and bestDistance < 8 and now >= rival.nextHit then
			rival.nextHit = now + 1.5
			fighter:TakeDamage(rival.damage)
		end
		return
	end

	local model, hum = boss, bossHum
	if not model or not hum or hum.Health <= 0 then return end
	local broot = model:FindFirstChild("HumanoidRootPart")
	if not broot then return end
	local flat = (broot.Position - hrp.Position) * Vector3.new(1, 0, 1)
	if flat.Magnitude > SWORD_RANGE + BOSS_SCALE * 1.5 or math.abs(broot.Position.Y - hrp.Position.Y) > 16 then return end
	local profile = Data.get(player)
	if weapon ~= WEAPONS[#WEAPONS] or not profile or profile.rebirths < BOSS_REQUIRED_REBIRTHS then
		if now >= (gateNotice[player] or 0) then
			gateNotice[player] = now + 4
			Net.fireClient("Notify", player, "EL BOMBO bloqueó el golpe. Necesitas 10 renacimientos y Rompebombos.")
		end
		return
	end
	damageBy[player] = (damageBy[player] or 0) + math.min(hum.Health, weapon.damage)
	hum:TakeDamage(weapon.damage)
end

local function giveSword(player: Player)
	local backpack = player:WaitForChild("Backpack", 10)
	if not backpack or player.Parent ~= Players then return end
	local profile = Data.get(player)
	local weapon = WEAPONS[profile and profile.stats.bomboWeapon or 1] or WEAPONS[1]
	for _, container in { backpack, player.Character } do
		for _, old in container:GetChildren() do
			if old:IsA("Tool") and old:GetAttribute("BomboWeapon") then old:Destroy() end
		end
	end
	local tool = makeSword(weapon)
	tool:SetAttribute("BomboWeapon", true)
	tool.Activated:Connect(function()
		onSwing(player, tool, weapon)
	end)
	tool.Parent = backpack
end

local function sign(parent: Instance, text: string, offset: Vector3)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(260, 52)
	gui.StudsOffsetWorldSpace = offset
	gui.MaxDistance = 70
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(29, 21, 36)
	label.BackgroundTransparency = 0.16
	label.TextColor3 = Color3.fromRGB(255, 225, 151)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = text
	label.Parent = gui
	gui.Parent = parent
end

local function buildArmory()
	local shop = Instance.new("Model")
	shop.Name = "Armería La Siesta"
	shop.Parent = npcFolder
	local shopZ = -72
	local guide = block({ Parent = shop, Name = "Dirección a la armería", Position = Vector3.new(8, 3.3, -149),
		Size = Vector3.new(0.4, 5.6, 0.4), Color = Color3.fromRGB(47, 37, 60), Material = Enum.Material.Metal })
	sign(guide, "ARMERÍA · SIGUE LA CALLE", Vector3.new(0, 3.2, 0))
	local roof = block({ Parent = shop, Name = "Toldo", Position = Vector3.new(8, 7, shopZ),
		Size = Vector3.new(7, 0.4, 14), Color = Color3.fromRGB(122, 62, 196), Material = Enum.Material.Metal })
	sign(roof, "ARMERÍA LA SIESTA", Vector3.new(0, 1.75, 0))
	for _, z in { shopZ - 6, shopZ + 6 } do
		block({ Parent = shop, Name = "Soporte", Position = Vector3.new(11, 3.5, z),
			Size = Vector3.new(0.4, 7, 0.4), Color = Color3.fromRGB(47, 37, 60), Material = Enum.Material.Metal })
	end
	for tier = 2, #WEAPONS do
		local weapon = WEAPONS[tier]
		local pedestal = block({ Parent = shop, Name = weapon.name, Position = Vector3.new(9, 1.15, shopZ + (tier - 3) * 4.5),
			Size = Vector3.new(3.3, 2, 3.2), Color = Color3.fromRGB(47, 37, 60), Material = Enum.Material.Slate })
		local preview = makeSword(weapon)
		local display = Instance.new("Model")
		display.Name = weapon.name
		for _, piece in preview:GetChildren() do
			piece.Anchored = true
			piece.CanCollide = false
			piece.Parent = display
		end
		preview:Destroy()
		display.PrimaryPart = display.Handle
		display:PivotTo(pedestal.CFrame * CFrame.new(0, 1.85, 0) * CFrame.Angles(0, 0, math.rad(18)))
		display.Parent = shop
		sign(pedestal, ("%s\n%d daño · %s Bombo"):format(weapon.name, weapon.damage, Format.number(weapon.cost)), Vector3.new(0, 4.5, 0))
		local buy = prompt(pedestal, "Comprar / equipar", weapon.name, Enum.KeyCode.E)
		buy.MaxActivationDistance = 6
		buy.Triggered:Connect(function(player)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local profile = Data.get(player)
			if not profile or not root or (root.Position - pedestal.Position).Magnitude > 8 then return end
			if tier == #WEAPONS and profile.rebirths < BOSS_REQUIRED_REBIRTHS then
				Net.fireClient("Notify", player, ("Rompebombos se desbloquea al renacer %d veces."):format(BOSS_REQUIRED_REBIRTHS))
				return
			end
			local owned = profile.stats.bomboWeaponOwned or 1
			local mask = bit32.lshift(1, tier - 1)
			if bit32.band(owned, mask) == 0 then
				if profile.goo < weapon.cost then
					Net.fireClient("Notify", player, ("Necesitas %s Bombo"):format(Format.number(weapon.cost)))
					return
				end
				profile.goo -= weapon.cost
				profile.stats.bomboWeaponOwned = bit32.bor(owned, mask)
			end
			profile.stats.bomboWeapon = tier
			giveSword(player)
			Net.fireClient("Notify", player, ("Equipaste %s · %d de daño"):format(weapon.name, weapon.damage))
		end)
	end
end

local function buildRivals()
	local classic = Color3.fromRGB(245, 205, 48)
	local ranks = {
		{ name = "Aldo", health = 150, reward = 140, damage = 6, skin = classic,
			shirt = Color3.fromRGB(13, 105, 172), pants = Color3.fromRGB(75, 151, 75), z = -95 },
		{ name = "Aldo del Callejón", health = 290, reward = 330, damage = 9, skin = Color3.fromRGB(178, 123, 91),
			shirt = Color3.fromRGB(196, 61, 56), pants = Color3.fromRGB(42, 66, 108), z = -36 },
		{ name = "Aldo de la Esquina", health = 520, reward = 700, damage = 14, skin = Color3.fromRGB(230, 176, 128),
			shirt = Color3.fromRGB(35, 139, 109), pants = Color3.fromRGB(58, 49, 66), z = 40 },
	}
	local function spawnRival(rank, position)
		local model = makeAvatar(rank.name, rank)
		if not model then
			task.delay(8, spawnRival, rank, position)
			return
		end
		model:ScaleTo(0.95)
		local root = model:FindFirstChild("HumanoidRootPart")
		local hum = model:FindFirstChildOfClass("Humanoid")
		hum.MaxHealth = rank.health
		hum.Health = rank.health
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
		hum.HealthDisplayDistance = 35
		hum.NameDisplayDistance = 35
		placeNpc(model, position, Vector3.new(0, position.Y, position.Z))
		local rival = { root = root, hum = hum, nextHit = 0, damage = rank.damage }
		rivals[model] = rival
		hum.Died:Once(function()
			rivals[model] = nil
			local winner = rival.lastHitter
			if winner and winner.Parent == Players then
				Economy.addGoo(winner, rank.reward)
				Net.fireClient("Notify", winner, ("Venciste a %s · +%d Bombo"):format(rank.name, rank.reward))
			end
			task.delay(2, function() model:Destroy() end)
			task.delay(8, spawnRival, rank, position)
		end)
	end
	for _, rank in ranks do
		for _, side in { -1, 1 } do
			task.spawn(spawnRival, rank, Vector3.new(side * 8, 0.45, rank.z + side * 4))
		end
	end
end

-- ============================================================ LIFECYCLE
function BossService:start()
	Economy = Registry.get("EconomyService")
	Data = Registry.get("DataManager")
	npcFolder = Instance.new("Folder")
	npcFolder.Name = "NPCs"
	npcFolder.Parent = Workspace
	task.spawn(buildZaira)
	task.spawn(buildDagamara)
	buildArmory()
	buildRivals()
	task.spawn(spawnBoss)
end

function BossService:onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function()
		giveSword(player)
	end)
	if player.Character then
		task.spawn(giveSword, player)
	end
end

function BossService:onPlayerRemoving(player: Player)
	foodCooldown[player] = nil
	swordCooldown[player] = nil
	gateNotice[player] = nil
	damageBy[player] = nil
end

return BossService
