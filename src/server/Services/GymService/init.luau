local Players = game:GetService("Players")
local modules = game:GetService("ReplicatedStorage"):WaitForChild("Modules")
local Net = require(modules.Net)
local Registry = require(modules.ServiceRegistry)
local GameConfig = require(modules.GameConfig)
local Gym = require(script.Gym)
local Rules = require(script.Rules)
local Service = {}
local clock = function() return workspace:GetServerTimeNow() end
local active, signup, nextAt
local center = Gym.origin
local economy, data
local function send(player, ...)
	if player and player.Parent == Players then Net.fireClient("GymState",player,...) end
end

local function bot()
	local model = Instance.new("Model")
	model.Name = "Entrenador"
	local function block(name,pos,size,color)
		local p = Instance.new("Part")
		p.Name,p.Size,p.Position,p.Color = name,size,pos,color
		p.Anchored,p.CanCollide,p.Parent = true,false,model
		return p
	end
	local skin = Color3.fromRGB(202,142,98)
	local shirt = Color3.fromRGB(255,175,41)
	local v = Vector3.new
	model.PrimaryPart = block("Torso",v(0,0,0),v(2,2,1),shirt)
	block("Head",v(0,1.5,0),v(1.4,1.2,1.2),skin)
	block("Banda",v(0,1.9,0),v(1.5,.3,1.3),shirt)
	for _,s in {-1,1} do
		block("Ojo",v(s*.32,1.5,-.61),v(.14,.19,.06),Color3.new())
		block("Brazo",v(s*1.4,0,-.35),v(.8,1.7,.9),skin)
		block("Pierna",v(s*.52,-2,0),v(.95,2,1),Color3.fromRGB(25,45,99))
	end
	model.Parent = workspace
	return model
end

local function display(f)
	f.label.Text = ("%s  ·  %d / %d"):format(f.name,f.hp,f.maxHp)
	f.label.TextColor3 = if f.hp > f.maxHp*.25 then Color3.fromRGB(255,232,122) else Color3.fromRGB(255,112,98)
end

local function place(f,position)
	local char = f.char
	if f.player then f.player:SetAttribute("InGym",true) end
	f.home = char:GetPivot()
	f.root = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
	char:PivotTo(CFrame.lookAt(position,Vector3.new(center.X,position.Y,center.Z)))
	f.root.AssemblyLinearVelocity = Vector3.zero
	local tag = Instance.new("BillboardGui")
	tag.Size,tag.StudsOffset,tag.AlwaysOnTop = UDim2.fromOffset(165,28),Vector3.new(0,4,0),true
	if f.player then tag.PlayerToHideFrom = f.player end
	tag.Parent = f.root
	local label = Instance.new("TextLabel")
	label.Size,label.BackgroundTransparency,label.BackgroundColor3 = UDim2.fromScale(1,1),.18,Color3.fromRGB(20,27,51)
	label.Font,label.TextSize,label.Parent = Enum.Font.GothamBold,14,tag
	f.tag,f.label = tag,label
	display(f)
	send(f.player,"fight",active.deadline,active.practice,f.maxHp)
end

local function leave(f)
	if f.returned then return end
	f.returned = true
	if f.tag then f.tag:Destroy() end
	if not f.player then f.char:Destroy(); return end
	f.player:SetAttribute("InGym",false)
	if f.player.Character == f.char and f.root and f.root.Parent and f.home then
		f.char:PivotTo(f.home)
		f.root.AssemblyLinearVelocity = Vector3.zero
	end
	send(f.player,"exit")
end

local function atSchool(p)
	return p and p.Character and p.Character:GetAttribute("StMary")
end
local pipeActive = false
function Service.blockForPipe(blocked)
	pipeActive = blocked
	if not blocked then
		nextAt = clock()+Rules.period
		return
	end
	if signup and not signup.school then
		signup = nil
		Net.fireAll("GymState","close")
	end
	local round = active
	if round and round.school then return end
	active = nil
	if round then
		for _,f in round.roster do
			local ok,err = pcall(leave,f)
			if not ok then warn("Salida del Gym",err) end
		end
	end
end

local function blocked(p)
	if not pipeActive or atSchool(p) then return false end
	if p then Net.fireClient("AdminFeedback",p,"Derroten a Pipe Cruz para reabrir el Gym.") end
	return true
end

local function eliminate(f)
	if f.out ~= math.huge then return end
	active.out += 1
	f.out = active.out
	leave(f)
end

local function strike(f)
	local now = clock()
	if not active or f.returned or now < f.ready or now >= active.deadline or not f.root.Parent then return end
	local target, range = nil, 9
	for _,other in active.roster do
		if other ~= f and not other.returned and other.root.Parent then
			local distance = (other.root.Position-f.root.Position).Magnitude
			if distance < range then target,range = other,distance end
		end
	end
	if not target then send(f.player,"miss"); return end
	f.ready = now + (if f.player then .55 else 1.7)
	local dealt = math.min(target.hp,f.power)
	target.hp -= dealt
	display(target)
	send(f.player,"hit",target.name,target.hp,dealt)
	send(target.player,"hurt",target.hp)
	local flash = Instance.new("Highlight")
	flash.FillColor,flash.OutlineTransparency,flash.Parent = Color3.fromRGB(255,70,43),1,target.char
	game:GetService("Debris"):AddItem(flash,.18)
	if target.hp == 0 then
		f.kills += 1
		eliminate(target)
	end
end

-- Every input path shares membership, distance and cooldown checks.
function Service.tryStrike(p)
	if not active then return false end
	for _,f in active.roster do
		if f.player == p and not f.returned then
			if p.Character==f.char then strike(f) end
			return true
		end
	end
	return false
end

local function finish(round)
	table.sort(round.roster,Rules.before)
	local rows = {}
	for rank,f in round.roster do
		leave(f)
		local prize = 0
		if f.player and f.player.Parent == Players and data.get(f.player) and not round.practice then
			prize = Rules.reward(#round.roster,rank,economy.getMultiplier(f.player),false,economy.farmPerSecond(f.player))
			if prize > 0 then prize = economy.addExtra(f.player,prize) end
		end
		table.insert(rows,{name=f.name,kills=f.kills,prize=prize})
	end
	for _,f in round.roster do send(f.player,"results",rows,round.practice) end
end

local function battle(round)
	local count = #round.roster
	for i,f in round.roster do
		local angle = i*math.pi*2/count
		local radius = if round.practice then 3.75 else 21
		place(f,center+Vector3.new(math.cos(angle)*radius,3.1,math.sin(angle)*radius))
	end
	while clock() < round.deadline and count-round.out > 1 do
		task.wait(.1)
		if active ~= round then return end
		for _,f in round.roster do
			if f.returned then continue end
			if f.player then
				local h = f.char:FindFirstChildOfClass("Humanoid")
				if f.player.Character ~= f.char or not h or h.Health <= 0 or not f.root.Parent
					or (f.root.Position-center).Magnitude > 72 then eliminate(f) end
			else
				local opponent = round.roster[1]
				if opponent.returned then break end
				local pos, goal = f.root.Position,opponent.root.Position
				local flat = Vector3.new(goal.X,pos.Y,goal.Z)
				if (pos-flat).Magnitude > 5 then
					f.char:PivotTo(CFrame.lookAt(pos,flat)*CFrame.new(0,0,-.8))
				end
				strike(f)
			end
		end
	end
	finish(round)
end

local function begin(entries,practice,school)
	local now = clock()
	local round = {school=school,practice=practice, roster={}, out=0, deadline=if practice then math.min(now+Rules.duration,nextAt) else now+Rules.duration}
	local function add(player,char,name,profile)
		local health,power = 100,10
		if profile then
			local stats = profile.stats
			health,power = Rules.stats(profile.rebirths,GameConfig.streetRankLevel(stats.streetRank),stats.bomboWeapon or 1)
		end
		table.insert(round.roster,{player=player,char=char,name=name,hp=health,maxHp=health,power=power,kills=0,
			seed=math.random(),ready=if player then now else now+2,out=math.huge})
	end
	for p in entries do
		local char = p.Character
		local h = char and char:FindFirstChildOfClass("Humanoid")
		local profile = data.get(p)
		if p.Parent==Players and h and h.Health>0 and char:FindFirstChild("HumanoidRootPart") and profile then
			h.Sit = false
			h:UnequipTools()
			add(p,char,p.DisplayName,profile)
		end
	end
	if practice and #round.roster==1 then add(nil,bot(),"Entrenador") end
	if #round.roster < 2 then
		for p in entries do send(p,"cancel") end
		return false
	end
	active = round
	task.spawn(function()
		local ok,err = pcall(battle,round)
		if not ok then
			warn("Gimnasio",err)
			for _,f in round.roster do pcall(leave,f) end
		end
		if active == round then active = nil end
	end)
	return true
end

-- Both the timer and the authorized admin panel share a single signup window.
function Service.openSignup(p)
	if blocked(p) then return false end
	local now = clock()
	if signup then
		-- Retrying from the panel never resets the timer or opens a second round.
		if p then send(p,"invite",signup.deadline) end
		return false
	end
	if not nextAt or active then
		if p then Net.fireClient("AdminFeedback",p,if active then "Hay una pelea en curso." else "El gimnasio no está listo.") end
		return false
	end
	nextAt = now + Rules.period
	local window = {school=atSchool(p),entries={},deadline=now+Rules.signup}
	signup = window
	for _,other in Players:GetPlayers() do
		if not pipeActive or atSchool(other) then send(other,"invite",window.deadline) end
	end
	task.delay(Rules.signup,function()
		if signup ~= window then return end
		signup = nil
		Net.fireAll("GymState","close")
		begin(window.entries,false,window.school)
	end)
	return true
end

function Service.practice(p)
	if blocked(p) then return false end
	if active or signup or not nextAt or nextAt-clock()<15 then
		Net.fireClient("AdminFeedback",p,"Hay una pelea en curso o está por abrir la convocatoria.")
		return false
	end
	return begin({[p]=true},true,atSchool(p))
end

local function updateWaiting()
	local count = 0
	for _ in signup.entries do count += 1 end
	for p in signup.entries do send(p,"waiting",signup.deadline,count) end
end

function Service:onPlayerAdded(p)
	if signup and (not pipeActive or atSchool(p)) then send(p,"invite",signup.deadline) end
end
function Service:onPlayerRemoving(p)
	if signup and signup.entries[p] then signup.entries[p]=nil; updateWaiting() end
	if active then
		for _,f in active.roster do
			if f.player==p then eliminate(f); f.player=nil end
		end
	end
end

function Service:start()
	economy,data = Registry.get("EconomyService"),Registry.get("DataManager")
	Gym.build()
	nextAt = clock()+Rules.period
	Net.onServer("GymJoin",function(p,answer)
		if signup and clock()<signup.deadline and (not pipeActive or atSchool(p)) then
			signup.entries[p] = if answer=="yes" then true else nil
			updateWaiting()
		end
	end)
	Net.onServer("GymStrike",function(p) Service.tryStrike(p) end)
	task.spawn(function()
		while true do
			task.wait(math.max(.25,nextAt-clock()))
			if pipeActive then nextAt = clock()+Rules.period
			elseif clock() >= nextAt then Service.openSignup(nil) end
		end
	end)
end
return Service
