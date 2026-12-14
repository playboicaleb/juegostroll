--[[
	BossService: the NPCs and the boss fight.

	  * Zaira, Paolo's nanny. You can talk to her, and she cooks: her food gives
	    2x Bombo for a while.
	  * Dagamara, Paolo's mom. You can talk to her.
	  * EL BOMBO, a giant boss at the end of the street. Every player gets a starter sword, with upgrades at the armory. Whoever hits him before he dies gets a huge pile of Bombo.

	Talking uses ProximityPrompts, so it works on PC, phone and console (PS5).
]]

local Players = game:GetService("Players")
local ImportedModels = require(script.Parent.Parent.ImportedModels)
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Net = require(Modules.Net)
local Registry = require(Modules.ServiceRegistry)
local Format = require(Modules.Format)
local GameConfig = require(Modules.GameConfig)
local Siesta = require(Modules.SiestaRules)
local AldoRules = require(Modules.AldoRules)
local Catalog = require(Modules.StreetCatalog)
local TweenService = game:GetService("TweenService")

local BossService = {}

-- ============================================================ TUNING
local BOSS_NAME = "EL BOMBO"
local BOSS_HEALTH = 18000
local BOSS_REQUIRED_REBIRTHS = Catalog.BossRequiredRebirths
local BOSS_SCALE = 4
local BOSS_HOME = Vector3.new(0, 4, 120)
local BOSS_AGGRO_RANGE = 38 -- how far from home he chases players
local BOSS_HIT_RANGE = 14
local BOSS_DAMAGE = 25
local BOSS_ATTACK_COOLDOWN = 1.7
local BOSS_RESPAWN = 60

local WEAPONS = Catalog.Weapons
local SWORD_COOLDOWN = 0.45
local SWORD_RANGE = 12 -- extra on top of the boss's size

-- Reward: a flat pile plus a lot of the player's own income, so it stays huge
-- whether you just started or have been farming for weeks.
local REWARD_FLAT = 75000
local REWARD_SECONDS = 180
-- Team fight: every player who hit El Bombo in the last TEAM_WINDOW seconds
-- counts. Each hit is multiplied by 1 + TEAM_BONUS per extra fighter (max
-- TEAM_MAX_EXTRA), but the prize is split: 30 % + 70 % × your damage share.
local TEAM_WINDOW = 15
local TEAM_BONUS = 0.75
local TEAM_MAX_EXTRA = 4

local FOOD_MULT = 2
local FOOD_SECONDS = 90
local FOOD_COOLDOWN = 180

local ZAIRA_LINES = {
	"¡Hola mi amor! ¿Ya comiste? Pídeme comida, que está calientita.",
	"Paolo no ha recogido su cuarto desde el 2019.",
	"Si El Bombo te da pelea, un arma mejor y más renacimientos te ayudan.",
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
local lastBossHit: { [Player]: number } = {}
local aldoKills: { [Player]: { number } } = {}
local Economy: any
local Data: any
local foodCooldown: { [Player]: number } = {}
local swordCooldown: { [Player]: number } = {}
local rivals = {}
local lastAldoHit: { [Player]: number } = {}
local bossModelTemplate: Model?
local shopsByTitle = {}
local DAGAMARA_COLORS = {
	skin = Color3.fromRGB(175, 125, 95),
	shirt = Color3.fromRGB(175, 160, 120),
	pants = Color3.fromRGB(120, 105, 95),
}

-- ============================================================ HELPERS
local attackingJoints = {}
local function animateStrike(model: Model, arm: string, angle: number, windup: number)
	local joint = model:FindFirstChild(arm .. "Shoulder", true) or model:FindFirstChild(arm .. " Shoulder", true)
	if not joint or not joint:IsA("Motor6D") or attackingJoints[joint] then return end
	attackingJoints[joint] = true
	local rest = joint.C0
	local pose = TweenService:Create(joint, TweenInfo.new(windup, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ C0 = rest * CFrame.Angles(angle, 0, 0) })
	pose.Completed:Once(function()
		if not joint.Parent then
			attackingJoints[joint] = nil
			return
		end
		local recover = TweenService:Create(joint, TweenInfo.new(0.18), { C0 = rest })
		recover.Completed:Once(function() attackingJoints[joint] = nil end)
		recover:Play()
	end)
	pose:Play()
end

local function animateWalk(hum: Humanoid)
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = hum
	local animation = Instance.new("Animation")
	animation.AnimationId = "rbxassetid://507777826"
	local ok, track = pcall(animator.LoadAnimation, animator, animation)
	animation:Destroy()
	if not ok then return end
	track.Priority = Enum.AnimationPriority.Movement
	track.Looped = true
	hum.Running:Connect(function(speed)
		if speed > 0.75 and hum.Health > 0 then
			if not track.IsPlaying then track:Play(0.14) end
			track:AdjustSpeed(math.max(0.65, speed / 12))
		elseif track.IsPlaying then
			track:Stop(0.16)
		end
	end)
end

function BossService.refreshCombatHealth(player: Player)
	local profile = Data.get(player)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not profile or not hum or hum.Health <= 0 then return end
	local rank = GameConfig.StreetRanks[profile.stats.streetRank or 0]
	local maximum = 100 + profile.rebirths * GameConfig.HealthPerRebirth + (if rank then rank.health else 0)
	local ratio = hum.Health / hum.MaxHealth
	hum.MaxHealth = maximum
	hum.Health = maximum * ratio
end

local function makeAvatar(name: string, colors: { skin: Color3, shirt: Color3, pants: Color3 }, muscular: boolean?): Model?
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = colors.skin
	desc.LeftArmColor = colors.skin
	desc.RightArmColor = colors.skin
	desc.TorsoColor = colors.shirt
	desc.LeftLegColor = colors.pants
	desc.RightLegColor = colors.pants
	if muscular then
		-- Official Roblox Superhero body for a rig-compatible fallback.
		desc.Torso = 32336059
		desc.RightArm = 32336117
		desc.LeftArm = 32336182
		desc.LeftLeg = 32336243
		desc.RightLeg = 32336306
		desc.WidthScale = 1.2
		desc.DepthScale = 1.15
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
	gui.AlwaysOnTop = false
	gui.Enabled = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	label.BackgroundTransparency = 0.1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0
	label.BackgroundColor3 = Color3.fromRGB(43, 34, 59)
	label.Font = Enum.Font.Cartoon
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


local function loadBossModel(): Model?
	local source = ImportedModels.load(14871648675) -- Super Strong man
	if not source then return nil end
	local hum = source:FindFirstChildWhichIsA("Humanoid", true)
	local rig = hum and hum.Parent
	local root = rig and rig:FindFirstChild("HumanoidRootPart")
	local head = rig and rig:FindFirstChild("Head")
	if not rig or not rig:IsA("Model") or not root or not root:IsA("BasePart")
		or not head or not head:IsA("BasePart") or not rig:FindFirstChildWhichIsA("Motor6D", true) then
		warn("[BossService] Super Strong man does not have a complete movable rig")
		source:Destroy()
		return nil
	end
	local copy = rig:Clone()
	source:Destroy()
	copy.PrimaryPart = copy.HumanoidRootPart
	for _, node in copy:GetDescendants() do
		if node:IsA("BasePart") then node.Anchored = false end
	end
	return copy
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
	local pos = Vector3.new(-12, 0.5, -61)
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
	t.Text = "Comida de Zaira"
	t.Font = Enum.Font.Cartoon
	t.TextScaled = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0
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
	local model = makeAvatar("Dagamara", DAGAMARA_COLORS)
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
local function atSchool(p)
	return p.Character ~= nil and p.Character:GetAttribute("StMary") == true
end

local function announceMap(school, text)
	for _,p in Players:GetPlayers() do
		if atSchool(p) == school then Net.fireClient("Announce",p,text) end
	end
end

local boss: Model? = nil
local bossHum: Humanoid? = nil
local damageBy: { [Player]: number } = {}

local function rewardFor(player: Player, share: number): number
	local full = REWARD_FLAT * Economy.getMultiplier(player) + REWARD_SECONDS * Economy.farmPerSecond(player)
	return math.floor(full * (0.3 + 0.7 * math.clamp(share, 0, 1)))
end

local bossHintAt = {}
local function bossHint(player, message)
	local now = os.clock()
	if now < (bossHintAt[player] or 0) then return end
	bossHintAt[player] = now + 4
	Net.fireClient("Notify", player, message)
end

local function hasPartner(player, origin)
	for _, other in Players:GetPlayers() do
		if other == player then continue end
		local data = Data.get(other)
		local char = other.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if data and data.rebirths >= 5 and root and hum and hum.Health > 0 and (root.Position-origin).Magnitude <= 24 then
			return true
		end
	end
	return false
end

local spawnBoss
local bossSpawning = false

local function onBossDied()
	local hitters = damageBy
	damageBy = {}
	table.clear(lastBossHit)
	local total = 0
	for _, dmg in hitters do total += dmg end
	for player, dmg in hitters do
		if player.Parent and dmg > 0 then
			local profile = Data.get(player)
			local firstWin = profile and not profile.stats.bomboWins
			if profile then
				profile.stats.bomboWins = (profile.stats.bomboWins or 0) + 1
				profile.crystals += if firstWin then 250 else 50
			end
			local amount = Economy.addExtra(player, rewardFor(player, if total > 0 then dmg / total else 1))
			Net.fireClient("Notify", player, ("¡EL BOMBO cayó! +%s Bombo y %d cristales"):format(Format.number(amount), if firstWin then 250 else 50))
		end
	end
	announceMap(false, ("¡EL BOMBO cayó! Vuelve en %d segundos..."):format(BOSS_RESPAWN))
	local defeated = boss
	task.delay(4, function()
		if defeated then defeated:Destroy() end
		if boss == defeated then boss = nil end
	end)
	task.delay(BOSS_RESPAWN, spawnBoss)
end

function spawnBoss()
	if bossSpawning or (bossHum and bossHum.Health > 0) then return false end
	bossSpawning = true
	local model = if bossModelTemplate then bossModelTemplate:Clone() else makeAvatar(BOSS_NAME, {
		skin = Color3.fromRGB(181, 117, 78),
		shirt = Color3.fromRGB(181, 117, 78), -- chest
		pants = Color3.fromRGB(43, 38, 54), -- arena shorts
	}, true)
	if not model then
		bossSpawning = false
		task.delay(10, spawnBoss)
		return false
	end
	model.Name = BOSS_NAME
	local _, bounds = model:GetBoundingBox()
	model:ScaleTo(model:GetScale() * math.clamp(19 / math.max(1, bounds.Y), 0.5, 6))
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.DisplayName = BOSS_NAME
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
	if root:CanSetNetworkOwnership() then root:SetNetworkOwner(nil) end

	animateWalk(hum)
	boss = model
	bossHum = hum
	bossSpawning = false
	damageBy = {}
	hum.Died:Once(onBossDied)
	announceMap(false, "¡El Bombo apareció en la arena al final de la calle!")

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
				announceMap(false, "¡EL BOMBO se enfureció! Sus golpes ahora son más fuertes.")
			end
			local target: BasePart? = nil
			local best = math.huge
			for _, player in Players:GetPlayers() do
				local char = player.Character
				local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				local phum = char and char:FindFirstChildOfClass("Humanoid")
				if hrp and phum and phum.Health > 0 and hrp.Position.Z > 91 and math.abs(hrp.Position.X) < 15
					and (hrp.Position - BOSS_HOME).Magnitude < BOSS_AGGRO_RANGE then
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
					animateStrike(model, "Right", math.rad(130), 0.46)
					animateStrike(model, "Left", math.rad(130), 0.46)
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
					animateStrike(model, "Right", math.rad(95), 0.12)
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
	return true
end

-- ============================================================ SWORD
local Models = require(Modules.EventModels)
local currentWave, pipe
local PIPE_ASSET = 3317930683 -- Fat WildyThomas
local pipeSkin, loadingPipe
local function preparePipe()
	if loadingPipe or pipeSkin then return end
	loadingPipe = true
	for attempt=1,3 do
		local ok,skin = pcall(function()
			return Models.build(ImportedModels.load(PIPE_ASSET,true),false)
		end)
		if ok and skin then
			pipeSkin = skin
			break
		end
		warn("Pipe Cruz: no se pudo cargar el modelo",PIPE_ASSET,attempt,skin)
		if attempt<3 then task.wait(attempt) end
	end
	loadingPipe = false
end
local function cancelTauro()
	if not currentWave then return end
	currentWave.expires = 0
	Workspace:SetAttribute("TauroUntil",0)
	for model,rival in rivals do
		if rival.expires and not rival.school then
			rivals[model] = nil
			model:Destroy()
		end
	end
end

local center = Vector3.new(0,.65,0)
local function nearby(player,radius)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if root and hum and hum.Health > 0 and not player:GetAttribute("InGym") and (root.Position-center).Magnitude <= radius then
		return hum
	end
end

local function participants(event)
	local count = 0
	local players = {}
	for _,p in Players:GetPlayers() do
		if not atSchool(p) then table.insert(players,p) end
	end
	for _,p in players do
		if nearby(p,32) and os.clock()-(event.last[p] or -100)<10 then count += 1 end
	end
	return count,Siesta.pipeRequired(#players)
end

local function effect(pos,size,color)
	local p = Instance.new("Part")
	p.Anchored,p.CanCollide,p.CanQuery,p.CanTouch = true,false,false,false
	p.Size,p.Position,p.Color = size,pos,color
	p.Material = Enum.Material.Neon
	p.Parent = npcFolder
	return p
end

local function finishPipe(event)
	if event ~= pipe then return end
	pipe = nil
	Registry.get("GymService").blockForPipe(false)
	event.model:Destroy()
	event.ring:Destroy()
	announceMap(false,"¡Derrotaron a Pipe Cruz! Gym y Tauro disponibles.")
	for player,damage in event.damage do
		if player.Parent == Players and Data.get(player) then
			local pay = Economy.addExtra(player,10*rewardFor(player,damage/event.max))
			Net.fireClient("Notify",player,"☄️ Pipe Cruz · +"..Format.number(pay).." Bombo")
		end
	end
end

local function meteor()
	local rock = effect(center+Vector3.new(80,185,0),Vector3.one*26,Color3.fromRGB(57,35,33))
	rock.Shape,rock.Material = Enum.PartType.Ball,Enum.Material.Slate
	local fire = Instance.new("Fire")
	fire.Size,fire.Heat,fire.Parent = 30,25,rock
	TweenService:Create(rock,TweenInfo.new(4,Enum.EasingStyle.Quad,Enum.EasingDirection.In),{Position=center+Vector3.yAxis*10}):Play()
	task.delay(4,function()
		rock:Destroy()
		for i=1,14 do
			local angle = i*math.pi/7
			local chunk = effect(center+Vector3.yAxis*6,Vector3.one*4,Color3.fromRGB(245,96,25))
			TweenService:Create(chunk,TweenInfo.new(.8),{Position=center+Vector3.new(math.sin(angle)*24,i%4*4,math.cos(angle)*24),Transparency=1}):Play()
			game:GetService("Debris"):AddItem(chunk,1)
		end
	end)
end

function BossService.callPipe()
	if not npcFolder then return false,"El mapa sigue cargando." end
	if pipe then
		meteor()
		return true
	end
	-- Library access must never gate the event or delay the meteor.
	local model = if pipeSkin then pipeSkin:Clone() else Models.localPipe()
	model.Name = "Pipe Cruz"
	cancelTauro()
	local ring = effect(center,Vector3.new(.18,32,32),Color3.fromRGB(255,71,28))
	ring.Shape = Enum.PartType.Cylinder
	ring.Orientation = Vector3.new(0,0,90)
	ring.Transparency = .5
	local event = {model=model,catalog=pipeSkin~=nil,ring=ring,last={},damage={},max=BOSS_HEALTH*4}
	pipe = event
	Registry.get("GymService").blockForPipe(true)
	announceMap(false,"☄️ ¡Meteorito en el centro! Gym cerrado y Tauro solo manual hasta vencer a Pipe Cruz. «¡Ignacio, estoy furioso contigo!»")
	meteor()
	task.delay(4,function()
		-- Prefer the downloaded model if loading completed during the descent.
		if pipeSkin and not event.catalog then
			model:Destroy()
			model = pipeSkin:Clone()
			model.Name = "Pipe Cruz"
			event.model = model
		end
		model:PivotTo(CFrame.new(center+Vector3.yAxis*9.5))
		model.Parent = npcFolder
		event.hp = event.max
		local board = Instance.new("BillboardGui")
		board.Size,board.StudsOffset,board.MaxDistance = UDim2.fromOffset(290,66),Vector3.yAxis*13,140
		board.AlwaysOnTop = true
		board.Parent = ring
		local label = Instance.new("TextLabel")
		label.Size,label.BackgroundTransparency = UDim2.fromScale(1,1),.25
		label.BackgroundColor3,label.TextColor3 = Color3.fromRGB(32,20,45),Color3.new(1,1,1)
		label.Font,label.TextScaled,label.Parent = Enum.Font.GothamBold,true,board
		local bar = Instance.new("Frame")
		bar.Size,bar.Position = UDim2.new(1,0,0,12),UDim2.fromScale(0,1)
		bar.BackgroundColor3,bar.BorderSizePixel,bar.Parent = Color3.fromRGB(60,16,40),0,label
		local fill = Instance.new("Frame")
		fill.BackgroundColor3,fill.BorderSizePixel,fill.Parent = Color3.fromRGB(255,65,82),0,bar
		local start = os.clock()
		local slam,shout = start+4,start+14
		local lines = {"¡Ignacio, se me acabó la paciencia!", "¡¿Dónde está Ignacio?! ¡Sigo enojadísimo!", "¡Ignacio, hasta el meteorito se me quedó chico del coraje!"}
		local index = 1
		while event == pipe do
			local now = os.clock()
			local count,needed = participants(event)
			fill.Size = UDim2.fromScale(event.hp/event.max,1)
			label.Text = ("PIPE CRUZ   ♥ %d / %d\n%s  %d/%d"):format(event.hp,event.max,if count>=needed then "Vulnerable" else "🛡 Ataquen juntos",count,needed)
			ring.Transparency = if slam-now < 1 then .14 else .84
			if now>=slam then
				slam = now+4
				for _,p in Players:GetPlayers() do
					local hum = nearby(p,16)
					if hum then hum:TakeDamage(35) end
				end
			end
			if now>=shout then
				shout = now+28
				announceMap(false,"☄️ Pipe Cruz · "..lines[index])
				index = index%#lines+1
			end
			task.wait(.25)
		end
	end)
	return true
end

local function hitPipe(player,damage)
	local event = pipe
	if not event or not event.hp or not nearby(player,13) then return false end
	event.last[player] = os.clock()
	local count,needed = participants(event)
	if count < needed then
		bossHint(player,("Escudo de Pipe · %d/%d atacantes. Golpeen juntos cada 10 s."):format(count,needed))
		return true
	end
	local dealt = math.min(damage,event.hp)
	event.hp -= dealt
	event.damage[player] = (event.damage[player] or 0)+dealt
	Net.fireClient("Impact",player,event.ring,dealt)
	if event.hp <= 0 then finishPipe(event) end
	return true
end


local startTauroWave
function BossService.callCrab()
	local now = Workspace:GetServerTimeNow()
	local music = Registry.get("MusicService")
	Workspace:SetAttribute("CrabEventSong",music.findSong("crab") or 5410086218)
	Workspace:SetAttribute("CrabEventStart",now)
	Workspace:SetAttribute("CrabEventUntil",now+105)
	Net.fireAll("Announce","🦀 Crab Rage · 1:45 · ¡Las mascotas pueden ganar Crab ×2!")
	return true
end
local TAURO_SECONDS = 105 -- 1:45 per raid
local TAURO_GROUP = 5 -- Chacales per group; a new group comes when all die
local TAURO_HEALTH = 900
local TAURO_DAMAGE = 6 -- base, before AldoRules.incoming (rebirth resistance)
local TAURO_HIT_EVERY = 2 -- seconds between hits of one Chacal
local TAURO_SPEED = 14 -- players walk at 16, so you can run away
-- Admin panel: call the Chacales de Tauro now (this server).
function BossService.callTauro(): (boolean, string?)
	if not startTauroWave then return false, "Los Chacales todavía están cargando. Prueba en unos segundos." end
	if not startTauroWave(true) then return false, "Los Chacales de Tauro ya están en la avenida." end
	return true
end

function BossService.spawnEventBoss()
	return spawnBoss()
end

local function makeSword(weapon): Tool
	local tool = Instance.new("Tool")
	tool.Name = weapon.name
	tool.ToolTip = ("%d daño base"):format(weapon.damage)
	tool.CanBeDropped = false
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.3, weapon.length, 0.3)
	handle.Color = Color3.fromRGB(218, 221, 232)
	handle.Material = Enum.Material.Metal
	handle.CanCollide = false
	handle.CanTouch = false
	handle.CanQuery = false
	handle.Massless = true
	handle.Parent = tool
	tool.GripPos = Vector3.new(0, -weapon.length * 0.33, 0)
	-- The old store .rbxm uses legacy MeshID fields that disappear during build.
	-- Use the public geometry and texture directly so the visual survives Rojo.
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = "rbxassetid://" .. weapon.mesh
	mesh.TextureId = "rbxassetid://" .. weapon.texture
	local scale = weapon.length / weapon.originalHeight
	mesh.Scale = Vector3.new(scale, scale, scale)
	mesh.Parent = handle
	return tool
end

local function onSwing(player: Player, tool: Tool, weapon)
	local char = player.Character
	local fighter = char and char:FindFirstChildOfClass("Humanoid")
	if tool.Parent ~= char or not fighter or fighter.Health <= 0 then return end
	local now = os.clock()
	if now - (swordCooldown[player] or 0) < SWORD_COOLDOWN then return end
	swordCooldown[player] = now

	local grip = tool.Grip
	local swing = TweenService:Create(tool, TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Grip = grip * CFrame.Angles(math.rad(-65), 0, math.rad(35)) })
	swing.Completed:Once(function()
		if tool.Parent then TweenService:Create(tool, TweenInfo.new(0.16), { Grip = grip }):Play() end
	end)
	swing:Play()
	animateStrike(char, "Right", math.rad(75), 0.09)
	local profile = Data.get(player)
	if not profile or weapon ~= (WEAPONS[profile.stats.bomboWeapon or 1] or WEAPONS[1]) then return end
	local rank = GameConfig.StreetRanks[profile.stats.streetRank or 0]
	local hitDamage = math.floor(weapon.damage * (1 + 0.12 * profile.rebirths) * (if rank then rank.damage else 1))

	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	if hitPipe(player,hitDamage) then return end
	local bestDistance = 8
	local rival
	for _, candidate in rivals do
		local distance = (candidate.root.Position - hrp.Position).Magnitude
		if (not candidate.expires or now < candidate.expires) and candidate.hum.Health > 0 and distance < bestDistance then
			bestDistance = distance
			rival = candidate
		end
	end
	if rival then
		rival.lastHitter = player
		local dealt = math.min(hitDamage, rival.hum.Health)
		rival.hum:TakeDamage(hitDamage)
		Net.fireClient("Impact",player,rival.root,dealt)
		if rival.hum.Health <= 0 then rival.defeat() end
		return
	end

	local model, hum = boss, bossHum
	if not model or not hum or hum.Health <= 0 then
		return
	end
	local broot = model:FindFirstChild("HumanoidRootPart")
	if not broot then return end
	local flat = (broot.Position - hrp.Position) * Vector3.new(1, 0, 1)
	if flat.Magnitude > SWORD_RANGE + BOSS_SCALE * 1.5 or math.abs(broot.Position.Y - hrp.Position.Y) > 16 then
		return
	end
	-- Only the boss uses this progression curve. Aldos remain accessible from spawn.
	if profile.rebirths < 5 then
		bossHint(player, "El Bombo requiere 5 renacimientos en equipo o 6 en solitario.")
		return
	elseif profile.rebirths == 5 then
		if not hasPartner(player, broot.Position) then
			bossHint(player, "Necesitas un compañero con 5 o más renacimientos cerca de El Bombo.")
			return
		end
		hitDamage = math.floor(hitDamage * .62)
	elseif profile.rebirths == 6 then
		hitDamage = math.floor(hitDamage * .78)
	else
		hitDamage = math.floor(hitDamage * 1.85)
	end
	-- Fighting together makes everyone hit much harder.
	lastBossHit[player] = now
	local extra = 0
	for other, at in lastBossHit do
		if other ~= player and other.Parent == Players and now - at <= TEAM_WINDOW then extra += 1 end
	end
	hitDamage = math.floor(hitDamage * (1 + TEAM_BONUS * math.min(extra, TEAM_MAX_EXTRA)))
	damageBy[player] = (damageBy[player] or 0) + math.min(hum.Health, hitDamage)
	Net.fireClient("Impact",player,broot,math.min(hum.Health,hitDamage))
	hum:TakeDamage(hitDamage)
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
		local gym = Registry.tryGet("GymService")
		if tool.Parent == player.Character and gym and gym.tryStrike(player) then return end
		onSwing(player, tool, weapon)
	end)
	tool.Parent = backpack
end

local function syncShop(player, profile)
	player:SetAttribute("ShopWeapons", profile.stats.bomboWeaponOwned or 1)
	player:SetAttribute("ShopEquipped", profile.stats.bomboWeapon or 1)
	player:SetAttribute("ShopRank", profile.stats.streetRank or 0)
end

function BossService.resetCombat(player: Player)
	local profile = Data.get(player)
	if profile then syncShop(player, profile) end
	BossService.refreshCombatHealth(player)
	giveSword(player)
end

local function sign(parent: Instance, copy: string, offset: Vector3, large: boolean?)
	local gui = Instance.new("BillboardGui")
	gui.Size = if large then UDim2.fromOffset(252, 60) else UDim2.fromOffset(176, 42)
	gui.StudsOffsetWorldSpace = offset
	gui.MaxDistance = if large then 46 else 25
	gui.AlwaysOnTop = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.TextStrokeTransparency = 0
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.Cartoon
	label.TextScaled = true
	label.TextWrapped = true
	label.Text = copy
	local outline = Instance.new("UIStroke")
	outline.Color = Color3.new(0, 0, 0)
	outline.Thickness = if large then 3 else 2
	outline.Parent = label
	label.Parent = gui
	gui.Parent = parent
end

local function nearShop(player, anchor)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	return root and hum and hum.Health > 0 and (root.Position - anchor.Position).Magnitude <= 15
end

local function addShopClerk(anchor, position, title, buy)
	local storefront = title .. " · Dagamara"
	sign(anchor, storefront, Vector3.new(0, if title == "Armería" then 2.6 else 5, 0), true)
	local shop = { anchor = anchor, buy = buy }
	shopsByTitle[title] = shop
	-- Anchor the prompt to the counter so it remains available while the NPC asset loads.
	local post = block({ Name = "Mostrador de Dagamara", Size = Vector3.new(0.5, 0.5, 0.5),
		Position = position + Vector3.new(0, 2.5, 0), Transparency = 1, CanCollide = false, CanQuery = false })
	shop.anchor = post
	local open = prompt(post, "Ver catálogo", "Dagamara · " .. title, Enum.KeyCode.E)
	open:SetAttribute("DagamaraShop", title)
	open.ClickablePrompt = true
	open.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	open.Triggered:Connect(function(player)
		if nearShop(player, shop.anchor) then Net.fireClient("DagamaraCatalog", player, title) end
	end)
	task.spawn(function()
		local clerk = makeAvatar("Dagamara", DAGAMARA_COLORS)
		if clerk then placeNpc(clerk, position, Vector3.new(0, position.Y, position.Z)) end
	end)
end

local function buildArmory()
	local shop = Instance.new("Model")
	shop.Name = "Armería La Siesta"
	shop.Parent = npcFolder
	local shopZ = -68
	local roof = block({ Parent = shop, Name = "Toldo", Position = Vector3.new(15.2, 7, shopZ),
		Size = Vector3.new(7, 0.4, 14), Color = Color3.fromRGB(122, 62, 196), Material = Enum.Material.Metal })
	for _, z in { shopZ - 6, shopZ + 6 } do
		block({ Parent = shop, Name = "Soporte", Position = Vector3.new(18, 3.5, z),
			Size = Vector3.new(0.4, 7, 0.4), Color = Color3.fromRGB(47, 37, 60), Material = Enum.Material.Metal })
	end
	for tier = 2, #WEAPONS do
		local weapon = WEAPONS[tier]
		local pedestal = block({ Parent = shop, Name = weapon.name, Position = Vector3.new(16.1, 1.15, shopZ + (tier - 3) * 4.5),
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
	end
	addShopClerk(roof, Vector3.new(14.7, 0.6, shopZ + 8), "Armería", function(player, profile, tier)
			local weapon = WEAPONS[tier]
			if not weapon or (tier == #WEAPONS and profile.rebirths < BOSS_REQUIRED_REBIRTHS) then return end
			local owned = profile.stats.bomboWeaponOwned or 1
			local mask = bit32.lshift(1, tier - 1)
			if bit32.band(owned, mask) == 0 then
				if profile.goo < weapon.cost then return end
				profile.goo -= weapon.cost
				profile.stats.bomboWeaponOwned = bit32.bor(owned, mask)
			end
			profile.stats.bomboWeapon = tier
			giveSword(player)
		end)
end

local function buildPetCrate()
	local crate = block({ Name = "Cajas de mascotas", Position = Vector3.new(-15.7, 1.9, -81),
		Size = Vector3.new(4, 2.5, 3.3), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(109, 68, 45) })
	local lid = block({ Name = "Tapa de la caja", Position = crate.Position + Vector3.new(0, 1.31, 0),
		Size = Vector3.new(4.3, 0.28, 3.6), Material = Enum.Material.Metal, Color = Color3.fromRGB(213, 156, 58) })
	local closed = lid.CFrame
	addShopClerk(crate, Vector3.new(-15.2, 0.6, -85), "Cajas de mascotas", function(player, profile, count)
			if (count ~= 1 and count ~= 10) or profile.goo < count * GameConfig.eggCost(profile.rebirths) then return end
			if Registry.get("PetService").hatch(player, count) then
				TweenService:Create(lid, TweenInfo.new(0.18), { CFrame = closed * CFrame.new(0, 0.7, 0.4)
					* CFrame.Angles(math.rad(45), 0, 0) }):Play()
				task.delay(0.85, function()
					TweenService:Create(lid, TweenInfo.new(0.24), { CFrame = closed }):Play()
				end)
			end
		end)
end

local function buildRanks()
	local stand = block({ Name = "Rangos del barrio", Position = Vector3.new(15.5, 1.7, -50),
		Size = Vector3.new(5, 2.2, 3), Color = Color3.fromRGB(62, 44, 98), Material = Enum.Material.Slate })
	addShopClerk(stand, Vector3.new(15.2, 0.6, -46), "Tienda de rangos", function(player, _, id)
		Economy.buyRank(player, id)
	end)
	local gate = block({ Name = "Salida de La Siesta", Position = Vector3.new(0, 4, 153),
		Size = Vector3.new(19, 8, 1.1), Color = Color3.fromRGB(29, 45, 57), Material = Enum.Material.DiamondPlate })
	sign(gate, "Salida de La Siesta", Vector3.new(0, 5.6, 0))
	prompt(gate, "Ver requisitos", "Salida de La Siesta", Enum.KeyCode.E).Triggered:Connect(function(player)
		local data = Data.get(player)
		if not data then return end
		local wins = data.stats.bomboWins or 0
		local ready = data.rebirths >= 10 and wins >= 3 and GameConfig.streetRankLevel(data.stats.streetRank) >= GameConfig.streetRankLevel(3)
		Net.fireClient("Notify", player, if ready then "Requisitos completos. El siguiente mapa abrirá en otra actualización."
			else ("%d/10 renacimientos · %d/3 victorias contra El Bombo · Rango Leyenda del Barrio"):format(data.rebirths, wins))
	end)
end

local function buildRivals()
	local names = { "Aldo", "Aldo del Tanque", "Aldo del Mercado", "Aldo Pesao" }
	local skins = { Color3.fromRGB(245, 205, 48), Color3.fromRGB(178, 123, 91),
		Color3.fromRGB(230, 176, 128), Color3.fromRGB(151, 101, 71) }
	local function insideDistrict(position, center, raid)
		return math.abs(position.X - center.X) < 11 and math.abs(position.Z - center.Z) < (if raid then 33 else 17)
			and math.abs(position.Y - center.Y) < 7
	end
	local function spawnRival(rank, district, template, position)
		local model = template:Clone()
		local root = model:FindFirstChild("HumanoidRootPart")
		local hum = model:FindFirstChildOfClass("Humanoid")
		hum.MaxHealth = rank.health
		hum.Health = rank.health
		hum.WalkSpeed = 9 + rank.number
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
		hum.HealthDisplayDistance = 35
		hum.NameDisplayDistance = 35
		placeNpc(model, position, district.position)
		root.Anchored = false
		if root:CanSetNetworkOwnership() then root:SetNetworkOwner(nil) end
		animateWalk(hum)
		local rival = { root = root, hum = hum, expires = rank.expires, school = rank.school }
		if rank.expires then
			hum.WalkSpeed = TAURO_SPEED
			local outline = Instance.new("Highlight")
			outline.DepthMode = Enum.HighlightDepthMode.Occluded
			outline.FillTransparency = 1
			outline.OutlineColor = Color3.fromRGB(255,117,43)
			outline.Parent = model
			task.delay(math.max(0,rank.expires-os.clock()),function()
				if rivals[model] then
					rivals[model] = nil
					model:Destroy()
				end
			end)
		end
		local defeated = false
		function rival.defeat()
			if defeated or (rank.expires and os.clock() >= rank.expires) then return end
			defeated = true
			rivals[model] = nil
			task.delay(2, function() model:Destroy() end)
			if not rank.expires then task.delay(8, spawnRival, rank, district, template, position) end
			if rank.onDefeat then task.spawn(rank.onDefeat) end
			local winner = rival.lastHitter
			local profile = winner and winner.Parent == Players and Data.get(winner)
			if profile then
				local mult, rate = Economy.getMultiplier(winner), Economy.farmPerSecond(winner)
				local payout
				if rank.expires then
					payout = Siesta.raidReward(mult,rate)
				else
					-- Fewer Bombo per Aldo when you kill many in a row (AldoRules.fatigue).
					local now = os.clock()
					local recent = aldoKills[winner] or {}
					local kept = {}
					for _, at in recent do
						if now - at < 60 then table.insert(kept, at) end
					end
					table.insert(kept, now)
					aldoKills[winner] = kept
					payout = math.floor(AldoRules.reward(rank.reward,rank.number,mult,rate) * AldoRules.fatigue(#kept))
				end
				payout = Economy.addExtra(winner, payout)
				Net.fireClient("AldoReward", winner, rank.name, payout, profile.goo)
			end
		end
		rivals[model] = rival
		hum.Died:Once(rival.defeat)
		task.spawn(function()
			local nextHit = 0
			while hum.Health > 0 and model.Parent and (not rank.expires or os.clock() < rank.expires) do
				local target = nil
				local closest = if rank.expires then 400 else 22
				if rank.expires then
					-- Chacales de Tauro hunt the nearest player anywhere on the map.
					for _, player in Players:GetPlayers() do
						local char = player.Character
						local targetRoot = char and char:FindFirstChild("HumanoidRootPart")
						local targetHum = char and char:FindFirstChildOfClass("Humanoid")
						if targetRoot and targetHum and targetHum.Health > 0 and not player:GetAttribute("InGym") then
							local distance = (targetRoot.Position - root.Position).Magnitude
							if distance < closest then
								closest = distance
								target = { player = player, root = targetRoot, hum = targetHum }
							end
						end
					end
				elseif insideDistrict(root.Position, district.position, rank.expires) then
					for _, player in Players:GetPlayers() do
						local char = player.Character
						local targetRoot = char and char:FindFirstChild("HumanoidRootPart")
						local targetHum = char and char:FindFirstChildOfClass("Humanoid")
						if targetRoot and targetHum and targetHum.Health > 0 and insideDistrict(targetRoot.Position, district.position, rank.expires) then
							local distance = (targetRoot.Position - root.Position).Magnitude
							if distance < closest then
								closest = distance
								target = { player = player, root = targetRoot, hum = targetHum }
							end
						end
					end
				end
				if target then
					hum:MoveTo(target.root.Position)
					if closest < 4.5 and os.clock() >= nextHit then
						nextHit = os.clock() + (if rank.expires then TAURO_HIT_EVERY else 1.5)
						animateStrike(model, "Right", math.rad(88), 0.13)
						local player = target.player
						local profile = Data.get(player)
						if profile then
							local now = os.clock()
							local damage = AldoRules.incoming(rank.damage, profile.rebirths,
								now - (lastAldoHit[player] or -math.huge))
							if damage > 0 then
								lastAldoHit[player] = now
								target.hum:TakeDamage(damage)
							end
						end
					end
				elseif not rank.expires then
					hum:MoveTo(position)
				end
				task.wait(if rank.expires then 0.2 else 0.32)
			end
		end)
	end
	-- Four one-life opponents on the avenue between the two advanced courts.
	task.spawn(function()
		local rng = Random.new()
		local district = {position=Vector3.new(0,.6,51)}
		-- Tuned so 3 rebirths + Machete del Callejón (~250 per hit) kills one in
		-- 4 hits and survives a whole group of 5 (6 base damage, one hit per 2 s each).
		local rank = {name="Chacal de Tauro", number=4, health=TAURO_HEALTH, damage=TAURO_DAMAGE,
			skin=Color3.fromRGB(116, 76, 50), shirt=Color3.fromRGB(228,74,33), pants=Color3.fromRGB(33,30,48)}
		local nextStart = os.clock() + Siesta.delay(rng:NextInteger(1,10))
		local template
		repeat
			template = makeAvatar(rank.name,rank)
			if not template then task.wait(15) end
		until template
		-- Five Chacales show up a few studs from the players (round-robin) and
		-- chase them. When the five die, five more come, until the 1:45 ends.
		local function spawnGroup(wave)
			local targets = {}
			for _, player in Players:GetPlayers() do
				local char = player.Character
				local targetRoot = char and char:FindFirstChild("HumanoidRootPart")
				local targetHum = char and char:FindFirstChildOfClass("Humanoid")
				if atSchool(player) == wave.school and targetRoot and targetHum and targetHum.Health > 0 and not player:GetAttribute("InGym") then
					table.insert(targets, targetRoot.Position)
				end
			end
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local ignore = { npcFolder }
			for _, player in Players:GetPlayers() do
				if player.Character then table.insert(ignore, player.Character) end
			end
			params.FilterDescendantsInstances = ignore
			if wave.school and #targets == 0 then return end
			wave.alive = TAURO_GROUP
			for i = 1, TAURO_GROUP do
				local spot = Vector3.new(if i%2==0 then 6 else -6,.6,23+i*10)
				local lookAt = district.position
				if #targets > 0 then
					local center = targets[(i - 1) % #targets + 1]
					local angle = rng:NextNumber(0, math.pi * 2)
					local around = center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * rng:NextNumber(14, 22)
					-- The upper gallery has a roof and a narrow open side.
					if wave.school and center.Y >= 98 then
						local dx = if center.X < -1870 then 16 elseif center.X > -1780 then -16 elseif i%2==0 then 16 else -16
						around = Vector3.new(math.clamp(center.X+dx,-1940,-1752),if center.Y >= 112 then 113 else 101,6+i)
					end
					local hit = Workspace:Raycast(around + Vector3.new(0, 6, 0), Vector3.new(0, -40, 0), params)
					spot = if hit then hit.Position else around - Vector3.new(0, 3, 0)
					lookAt = center
				end
				spawnRival(wave,{position=lookAt},template,spot)
			end
		end
		-- Also used by the admin panel (AdminEvents "tauro"). False if a wave is on.
		local function startMapWave(manual, school)
			local key = if school then "SchoolTauroUntil" else "TauroUntil"
			local now = Workspace:GetServerTimeNow()
			if (pipe and not school and not manual) or (Workspace:GetAttribute(key) or 0)>now then return false end
			if school then
				local present = false
				for _,p in Players:GetPlayers() do
					if atSchool(p) and not p:GetAttribute("InGym") then present = true break end
				end
				if not present then return false end
			end
			local wave = table.clone(rank)
			wave.school = school
			if not school then currentWave = wave end
			wave.expires = os.clock()+TAURO_SECONDS
			wave.onDefeat = function()
				wave.alive -= 1
				if wave.alive > 0 then return end
				if pipe and currentWave == wave then
					wave.expires = 0
					Workspace:SetAttribute(key,0)
					return
				end
				task.delay(1.5, function()
					if (school or (not pipe and currentWave == wave)) and os.clock() < wave.expires - 3 then
						announceMap(school,"¡Vienen más Chacales de Tauro!")
						spawnGroup(wave)
					end
				end)
			end
			Workspace:SetAttribute(key,now+TAURO_SECONDS)
			announceMap(school,"¡Llegaron los Chacales de Tauro! Te van a buscar · 1:45 · 🐂 Las mascotas que saques ahora pueden salir con trait Toro")
			spawnGroup(wave)
			return true
		end
		startTauroWave = function(manual)
			local street = startMapWave(manual,false)
			local school = startMapWave(manual,true)
			return street or school
		end
		while true do
			task.wait(math.max(0,nextStart-os.clock()))
			nextStart = os.clock() + Siesta.delay(rng:NextInteger(1,10))
			startTauroWave(false)
		end
	end)
	for number, district in GameConfig.AldoDistricts do
		local rank = {
			name = names[number], number = number, health = district.health, reward = district.reward, damage = district.damage,
			skin = skins[number], shirt = district.color, pants = Color3.fromRGB(49, 61, 91),
		}
		task.spawn(function()
			local template
			repeat
				template = makeAvatar(rank.name, rank)
				if not template then task.wait(10) end
			until template
			template:ScaleTo(0.95)
			for _, x in { -4, 4 } do
				for _, z in { -10, 0, 10 } do
					spawnRival(rank, district, template, district.position + Vector3.new(x, 0, z))
				end
			end
		end)
	end
end

-- ============================================================ LIFECYCLE
function BossService:start()
	Economy = Registry.get("EconomyService")
	Data = Registry.get("DataManager")
	npcFolder = Instance.new("Folder")
	npcFolder.Name = "NPCs"
	npcFolder.Parent = Workspace
	task.spawn(preparePipe)
	task.spawn(function()
		local trail = Models.build(ImportedModels.load(84459458625535),true)
		trail:ScaleTo(trail:GetScale()*.32)
		trail.Parent = ReplicatedStorage
	end)
	Net.onServer("DagamaraBuy", function(player, title, id)
		local shop = shopsByTitle[title]
		local profile = Data.get(player)
		if not shop or not profile or not nearShop(player, shop.anchor) then
			Net.fireClient("Notify", player, "Acércate al mostrador de Dagamara.")
			return
		end
		shop.buy(player, profile, id)
		syncShop(player, profile)
	end)
	task.spawn(buildZaira)
	task.spawn(buildDagamara)
	buildArmory()
	buildRivals()
	buildRanks()
	buildPetCrate()
	task.spawn(function()
		bossModelTemplate = loadBossModel()
		spawnBoss()
	end)
end

function BossService:onPlayerAdded(player: Player)
	local profile = Data.get(player)
	if profile then syncShop(player, profile) end
	local function prepareCharacter(character)
		if character:WaitForChild("Humanoid", 8) and player.Character == character then
			BossService.refreshCombatHealth(player)
			giveSword(player)
		end
	end
	player.CharacterAdded:Connect(prepareCharacter)
	if player.Character then task.spawn(prepareCharacter, player.Character) end
end

function BossService:onPlayerRemoving(player: Player)
	foodCooldown[player] = nil
	swordCooldown[player] = nil
	lastAldoHit[player] = nil
	bossHintAt[player] = nil
	damageBy[player] = nil
	lastBossHit[player] = nil
	aldoKills[player] = nil
end

return BossService
