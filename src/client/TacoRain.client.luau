--[[
	TacoRain: the "🌮 Lluvia de tacos" admin event, on the client.

	AdminEvents (server) sets workspace.TacoEventStart / TacoEventUntil. While
	the event lasts, every client draws tacos with trails falling around its own
	character (local parts, nothing replicates) and plays "It's Raining Tacos".
	Players who join during the event see and hear it too.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))
local AudioEngine = require(script.Parent:WaitForChild("AudioEngine"))

local player = Players.LocalPlayer
local rng = Random.new()
local running: any = nil

local TRAIL_COLOR = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 214, 92)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 140, 40)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(120, 200, 80)),
})

local function dropTaco(folder: Folder, center: Vector3)
	local angle = rng:NextNumber(0, math.pi * 2)
	local distance = rng:NextNumber(4, 85)
	local x = center.X + math.cos(angle) * distance
	local z = center.Z + math.sin(angle) * distance
	local top = center.Y + rng:NextNumber(55, 85)
	local bottom = center.Y - 6
	local drift = Vector3.new(rng:NextNumber(-8, 8), 0, rng:NextNumber(-8, 8))

	local taco = Instance.new("Part")
	taco.Name = "Taco"
	taco.Size = Vector3.new(1, 1, 1)
	taco.Transparency = 1
	taco.Anchored = true
	taco.CanCollide = false
	taco.CanQuery = false
	taco.CanTouch = false
	taco.CastShadow = false
	taco.Position = Vector3.new(x, top, z)

	local left = Instance.new("Attachment")
	left.Position = Vector3.new(-0.9, 0, 0)
	left.Parent = taco
	local right = Instance.new("Attachment")
	right.Position = Vector3.new(0.9, 0, 0)
	right.Parent = taco
	local trail = Instance.new("Trail")
	trail.Attachment0 = left
	trail.Attachment1 = right
	trail.Color = TRAIL_COLOR
	trail.Transparency = NumberSequence.new(0.15, 1)
	trail.Lifetime = 0.7
	trail.FaceCamera = true
	trail.LightEmission = 0.6
	trail.Parent = taco

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromScale(4.5, 4.5)
	billboard.LightInfluence = 0
	billboard.MaxDistance = 220
	billboard.Parent = taco
	local emoji = Instance.new("TextLabel")
	emoji.Size = UDim2.fromScale(1, 1)
	emoji.BackgroundTransparency = 1
	emoji.Text = "🌮"
	emoji.TextScaled = true
	emoji.Rotation = rng:NextNumber(-35, 35)
	emoji.Parent = billboard

	taco.Parent = folder
	local fall = rng:NextNumber(2.2, 3.4)
	TweenService:Create(taco, TweenInfo.new(fall, Enum.EasingStyle.Linear),
		{ Position = Vector3.new(x, bottom, z) + drift }):Play()
	TweenService:Create(emoji, TweenInfo.new(fall, Enum.EasingStyle.Linear),
		{ Rotation = emoji.Rotation + rng:NextNumber(-360, 360) }):Play()
	task.delay(fall + 0.1, function() taco:Destroy() end)
end

local function stop()
	if not running then return end
	running.active = false
	running.folder:Destroy()
	running = nil

end

local function start(startedAt: number, untilAt: number)
	stop()
	local folder = Instance.new("Folder")
	folder.Name = "LluviaDeTacos"
	folder.Parent = workspace
	local this = { active = true, folder = folder }
	running = this
	task.spawn(function()
		while this.active and workspace:GetServerTimeNow() < untilAt do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and not player:GetAttribute("InGym") then
				dropTaco(folder, root.Position)
				dropTaco(folder, root.Position)
			end
			task.wait(0.2)
		end
		if running == this then stop() end
	end)
end

local function sync()
	local startedAt = workspace:GetAttribute("TacoEventStart")
	local untilAt = workspace:GetAttribute("TacoEventUntil")
	if typeof(startedAt) == "number" and typeof(untilAt) == "number" and workspace:GetServerTimeNow() < untilAt then
		if not running or running.untilAt ~= untilAt then
			start(startedAt, untilAt)
			if running then running.untilAt = untilAt end
		end
	else
		stop()
	end
end

workspace:GetAttributeChangedSignal("TacoEventUntil"):Connect(sync)
sync()

-- Independent visuals share a single event channel. Newer manual plays win.
local track
local function syncMusic()
	local now = workspace:GetServerTimeNow()
	local latest = AudioEngine.lastManualPlay or 0
	local selected
	for _,name in {"TacoEvent","CrabEvent"} do
		local at = workspace:GetAttribute(name.."Start") or 0
		if at > latest and now < (workspace:GetAttribute(name.."Until") or 0) then
			selected,latest = name,at
		end
	end
	local key = selected and selected..tostring(latest)
	if track == key then return end
	track = key
	if not selected then AudioEngine.stopEventSong(); return end
	local ids = if selected=="TacoEvent" then table.clone(GameConfig.TacoEvent.songIds) else {5410086218}
	local chosen = workspace:GetAttribute(selected.."Song")
	if chosen and chosen>0 and not table.find(ids,chosen) then table.insert(ids,1,chosen) end
	AudioEngine.playEventSong(ids,latest)
end

local fallback = require(ReplicatedStorage.Modules.EventModels).build(nil,true)
fallback:ScaleTo(fallback:GetScale()*.32)
local function crab(pos,life,travel)
	local model = (ReplicatedStorage:FindFirstChild("CrabSkin") or fallback):Clone()
	local base = CFrame.new(pos)*CFrame.Angles(0,rng:NextNumber(-3,3),0)
	model:PivotTo(base)
	model.Parent = workspace
	local startAt = os.clock()
	task.spawn(function()
		while model.Parent and workspace:GetServerTimeNow() < (workspace:GetAttribute("CrabEventUntil") or 0) do
			local t = (os.clock()-startAt)/life
			if t>=1 then break end
			model:PivotTo(base*CFrame.new(travel*t,math.abs(math.sin(t*14))*.3,0))
			task.wait(.05)
		end
		model:Destroy()
	end)
end

local nextSpawn = 0
while task.wait(.2) do
	syncMusic()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root and not player:GetAttribute("InGym") and workspace:GetServerTimeNow() < (workspace:GetAttribute("CrabEventUntil") or 0) then
		crab((root.CFrame*CFrame.new(0,-2.4,2)).Position,1.4,0)
		if os.clock()>=nextSpawn then
			nextSpawn = os.clock()+.8
			local spot = root.Position+Vector3.new(rng:NextNumber(-20,20),5,rng:NextNumber(-20,20))
			local hit = workspace:Raycast(spot,Vector3.new(0,-25,0))
			if hit then crab(hit.Position+Vector3.yAxis*.45,5,6) end
		end
	end
end
