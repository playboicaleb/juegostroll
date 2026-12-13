local player = game:GetService("Players").LocalPlayer
local modules = game:GetService("ReplicatedStorage"):WaitForChild("Modules")
local Net = require(modules:WaitForChild("Net"))
local Format = require(modules:WaitForChild("Format"))
local UI = require(script.Parent:WaitForChild("UI"))
local controls = game:GetService("ContextActionService")
local gui = Instance.new("ScreenGui")
gui.Name,gui.DisplayOrder,gui.ResetOnSpawn = "Gym de St Mary",9,false
gui.Parent = player:WaitForChild("PlayerGui")
local ink,blue,gold = Color3.fromRGB(17,30,60),Color3.fromRGB(27,112,189),Color3.fromRGB(255,207,73)
local function panel(width,height,y)
	local f = Instance.new("Frame")
	f.Size,f.Position,f.AnchorPoint = UDim2.new(.9,0,0,height),UDim2.fromScale(.5,y),Vector2.new(.5,.5)
	f.BackgroundColor3,f.Visible,f.Parent = ink,false,gui
	local cap = Instance.new("UISizeConstraint")
	cap.MaxSize,cap.Parent = Vector2.new(width,height),f
	UI.corner(f,14)
	UI.stroke(f,blue,2)
	return f
end
local function label(parent,text,pos,size,color)
	local item = UI.label({parent=parent,text=text,position=pos,size=size,colour=color})
	item.RichText = false
	return item
end
local selection = game:GetService("GuiService")
local input = game:GetService("UserInputService")
local invite = panel(380,156,.5)
invite.Active = true
local title = label(invite,"",UDim2.fromOffset(12,12),UDim2.new(1,-24,0,30),gold)
label(invite,"¿Quieres participar en la pelea?",UDim2.fromOffset(16,51),UDim2.new(1,-32,0,30))
local yes = UI.button({parent=invite,text="Sí",position=UDim2.fromOffset(12,96),size=UDim2.new(.5,-18,0,48),colour=blue})
local no = UI.button({parent=invite,text="No",position=UDim2.new(.5,6,0,96),size=UDim2.new(.5,-18,0,48)})
yes.NextSelectionRight,no.NextSelectionLeft = no,yes
local function dismiss(answer)
	if not invite.Visible then return end
	invite.Visible = false
	if selection.SelectedObject==yes or selection.SelectedObject==no then selection.SelectedObject=nil end
	if answer then Net.fireServer("GymJoin",answer) end
end
yes.Activated:Connect(function() dismiss("yes") end)
no.Activated:Connect(function() dismiss("no") end)
local function cornerPanel(width,height)
	local f = panel(width,height,0)
	f.AnchorPoint = Vector2.new(1,0)
	f.Position = UDim2.new(1,-10,0,6)
	return f
end
local waiting = cornerPanel(138,36)
local function alignWaiting()
	local camera = workspace.CurrentCamera
	if not camera then return end
	local scale = math.clamp(camera.ViewportSize.Y/800,.7,1.4)
	local narrow = input.TouchEnabled and gui.AbsoluteSize.X < 440
	local barBottom = if narrow then 62+70*scale else 80*scale
	local offset = math.max(6,math.ceil(barBottom-selection:GetGuiInset().Y+5))
	-- Keep the compact timer clear of the admin toggle on tall phones.
	if narrow and offset+36 >= 114 then offset = 164 end
	if not input.TouchEnabled and offset+36 >= 88 then offset = 138 end
	waiting.Position = UDim2.new(1,-10,0,offset)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(alignWaiting)
alignWaiting()
local waitingText = label(waiting,"",UDim2.fromOffset(8,8),UDim2.new(1,-16,1,-16),gold)
local entrants = 0
local hud = cornerPanel(205,46)
local status = label(hud,"",UDim2.fromOffset(6,3),UDim2.new(1,-12,0,20),gold)
local tip = label(hud,"",UDim2.fromOffset(8,25),UDim2.new(1,-16,0,16))
local attack = UI.button({parent=gui,text="Golpear",size=UDim2.fromOffset(100,60),position=UDim2.new(1,-125,.5,-20),colour=blue})
attack.Visible = false
local function strike()
	if hud.Visible then Net.fireServer("GymStrike") end
end
attack.Activated:Connect(strike)
input.TouchTapInWorld:Connect(function(_,processed)
	if not processed and not selection.MenuIsOpen then strike() end
end)
input.InputBegan:Connect(function(key,processed)
	if not processed and key.UserInputType==Enum.UserInputType.MouseButton1 then strike() end
end)
local board = panel(460,390,.5)
board.Size = UDim2.fromScale(.9,.84)
local heading = label(board,"",UDim2.fromOffset(12,9),UDim2.new(1,-70,0,32),gold)
local close = UI.button({parent=board,text="×",position=UDim2.new(1,-50,0,4),size=UDim2.fromOffset(44,44)})
close.Activated:Connect(function() board.Visible=false end)
local function columns(parent,values,color)
	for i,x in {0,.48,.68} do
		local width = ({.48,.20,.32})[i]
		label(parent,values[i],UDim2.new(x,4,0,3),UDim2.new(width,-8,1,-6),color)
	end
end
local header = Instance.new("Frame")
header.Position,header.Size,header.BackgroundTransparency,header.Parent = UDim2.fromOffset(10,50),UDim2.new(1,-20,0,24),1,board
columns(header,{"Puesto · Jugador","Kills","Bombo"},gold)
local list = UI.scrollList(board,UDim2.new(1,-20,1,-88),UDim2.fromOffset(10,78),4)
local deadline,ending,hp,practice = 0,0,100,false
local function tickHud()
	local now = workspace:GetServerTimeNow()
	local seconds = math.max(0,math.ceil(deadline-now))
	if invite.Visible then
		title.Text = ("Gym de St Mary · %d s"):format(seconds)
		if seconds==0 then dismiss(nil) end
	end
	if waiting.Visible then
		waitingText.Text = ("%d %s · %d s"):format(entrants,if entrants==1 then "inscrito" else "inscritos",seconds)
		if seconds==0 then waiting.Visible=false end
	end
	if hud.Visible then status.Text = ("%s  ·  %d s  ·  ♥ %d"):format(if practice then "Prueba" else "Gym",seconds,hp) end
	if board.Visible and now>ending then board.Visible=false end
end
Net.onClient("GymState",function(kind,a,b,c)
	if kind=="invite" then
		waiting.Visible,board.Visible = false,false
		deadline,invite.Visible = a,true
		if input:GetLastInputType().Name:match("^Gamepad") then selection.SelectedObject=yes end
	elseif kind=="waiting" then
		deadline,entrants,waiting.Visible = a,b,true
	elseif kind=="close" then
		waiting.Visible = false
		dismiss(nil)
	elseif kind=="cancel" then
		game:GetService("StarterGui"):SetCore("SendNotification",{Title="Gym de St Mary",Text="Faltan participantes. Sin premio."})
	elseif kind=="fight" then
		board.Visible,invite.Visible = false,false
		deadline,practice,hp = a,b,c or 100
		hud.Visible,attack.Visible = true,true
		tip.Text = "Golpear · F · R2"
		player:SetAttribute("InGym",true)
		controls:BindActionAtPriority("GymHit",function(_,state)
			if state==Enum.UserInputState.Begin then strike() end
			return Enum.ContextActionResult.Sink
		end,false,Enum.ContextActionPriority.High.Value+10,Enum.KeyCode.F,Enum.KeyCode.ButtonR2)
	elseif kind=="hit" then
		require(script.Parent.AudioEngine).play("purchase",1.45,.5)
		tip.Text = ("−%d · %s · ♥ %d"):format(c or 0,a,b)
	elseif kind=="hurt" then
		hp = a
	elseif kind=="miss" then
		tip.Text = "Acércate al rival"
	elseif kind=="exit" then
		hud.Visible,attack.Visible = false,false
		player:SetAttribute("InGym",false)
		controls:UnbindAction("GymHit")
	elseif kind=="results" then
		for _,row in list:GetChildren() do if row:IsA("Frame") then row:Destroy() end end
		heading.Text = if b then "Prueba · Sin premios" else "Gym de St Mary · Resultados"
		for rank,result in a do
			local row = Instance.new("Frame")
			row.Size,row.LayoutOrder = UDim2.new(1,-8,0,36),rank
			row.BackgroundColor3 = if rank<=3 then blue else ink
			row.Parent = list
			UI.corner(row,7)
			columns(row,{rank..". "..result.name,tostring(result.kills),"+"..Format.number(result.prize)},if rank==1 then gold else Color3.new(1,1,1))
		end
		list.CanvasPosition = Vector2.zero
		board.Visible,ending = true,workspace:GetServerTimeNow()+25
	end
	tickHud()
end)
while task.wait(.25) do tickHud() end
