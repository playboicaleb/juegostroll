local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Modules = ReplicatedStorage:WaitForChild("Modules")
local Net = require(Modules.Net)
local ownerId = require(Modules.GameConfig).EventOwnerUserId
local UI = require(script.Parent:WaitForChild("UI"))
local player = Players.LocalPlayer

local gui
local closePanel
local feedback
local accessList
local renderAccess
local currentRole

local function inputBox(parent, placeholder, width, position)
	local box = Instance.new("TextBox")
	box.Text = ""
	box.PlaceholderText = placeholder
	box.ClearTextOnFocus = false
	box.ShowNativeInput = true
	box.Size = UDim2.new(width, 0, 0, 44)
	box.Position = position
	box.BackgroundColor3 = Color3.fromRGB(24, 25, 36)
	box.TextColor3 = Color3.fromRGB(251, 244, 226)
	box.PlaceholderColor3 = Color3.fromRGB(174, 172, 188)
	box.Font = Enum.Font.Code
	box.TextSize = 15
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.TextTruncate = Enum.TextTruncate.AtEnd
	box.Parent = parent
	UI.corner(box, 8)
	UI.padding(box, 9)
	return box
end

local function mount(role)
	gui = Instance.new("ScreenGui")
	gui.Name = "Cabina de La Siesta"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	local toggle = UI.button({ parent = gui, text = "⚡ Eventos",
		size = UDim2.fromOffset(115, 44), position = UDim2.new(1, -130, 0, 88),
		colour = Color3.fromRGB(68, 54, 106) })
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(1, 0.5)
	frame.Position = UDim2.new(1, -14, 0.52, 0)
	frame.Size = UDim2.new(0.89, 0, 0.77, 0)
	frame.BackgroundColor3 = Color3.fromRGB(35, 34, 51)
	frame.Visible = false
	frame.Parent = gui
	UI.corner(frame, 14)
	UI.stroke(frame, Color3.fromRGB(144, 127, 209), 2)
	local size = Instance.new("UISizeConstraint")
	size.MaxSize = Vector2.new(450, 510)
	size.Parent = frame

	UI.label({ parent = frame, text = "Cabina de La Siesta", size = UDim2.new(1, -68, 0, 30),
		position = UDim2.fromOffset(14, 10), align = Enum.TextXAlignment.Left })
	local close = UI.button({ parent = frame, text = "×", size = UDim2.fromOffset(42, 42),
		position = UDim2.new(1, -52, 0, 8) })
	local eventsTab = UI.button({ parent = frame, text = "⚡ Comandos", size = UDim2.new(0.45, 0, 0, 40),
		position = UDim2.fromOffset(14, 54), colour = Color3.fromRGB(81, 65, 116) })
	local accessTab
	if role == "owner" then
		accessTab = UI.button({ parent = frame, text = "🔑 Acceso", size = UDim2.new(0.45, 0, 0, 40),
			position = UDim2.new(0.51, 0, 0, 54) })
	end
	local events = Instance.new("ScrollingFrame")
	events.Size = UDim2.new(1, -28, 1, -159)
	events.Position = UDim2.fromOffset(14, 105)
	events.BackgroundTransparency = 1
	events.BorderSizePixel = 0
	events.ScrollBarThickness = 3
	events.CanvasSize = UDim2.fromOffset(0, 200)
	events.ScrollingDirection = Enum.ScrollingDirection.Y
	events.Parent = frame

	local command = inputBox(events, "Escribe tu aviso o ;cmds", 0.74, UDim2.fromOffset(0, 0))
	local execute = UI.button({ parent = events, text = "Enviar", position = UDim2.new(0.76, 0, 0, 0),
		size = UDim2.new(0.24, 0, 0, 44), colour = Color3.fromRGB(86, 67, 137) })
	local function submit()
		local value = command.Text:match("^%s*(.-)%s*$")
		if value == "" then return end
		Net.fireServer("AdminCommand", value)
		command.Text = ""
	end
	execute.Activated:Connect(submit)
	command.FocusLost:Connect(function(enterPressed) if enterPressed then submit() end end)
	for index, event in {
		{ id = "boost", title = "⚡ Doble Bombo", syntax = ";doble" },
		{ id = "chest", title = "📦 Caja sorpresa", syntax = ";caja" },
		{ id = "boss", title = "🥁 Llamar a El Bombo", syntax = ";bombo" },
	} do
		local button = UI.button({ parent = events, text = event.title, size = UDim2.new(0.67, 0, 0, 43),
			position = UDim2.fromOffset(0, 55 + (index - 1) * 48), colour = Color3.fromRGB(73, 57, 107) })
		button.Activated:Connect(function() Net.fireServer("AdminEvent", event.id) end)
		UI.label({ parent = events, text = event.syntax, font = Enum.Font.Code,
			size = UDim2.new(0.3, 0, 0, 40), position = UDim2.new(0.70, 0, 0, 55 + (index - 1) * 48) })
	end
	feedback = UI.label({ parent = frame, text = "Los eventos y avisos se envían a este servidor.",
		size = UDim2.new(1, -28, 0, 44), position = UDim2.new(0, 14, 1, -47),
		scaled = false, textSize = 15, align = Enum.TextXAlignment.Left })
	feedback.RichText = false
	feedback.TextWrapped = true

	local access
	if accessTab then
		access = Instance.new("Frame")
		access.Size = events.Size
		access.Position = events.Position
		access.BackgroundTransparency = 1
		access.Visible = false
		access.Parent = frame
		local username = inputBox(access, "@usuario de Roblox", 0.68, UDim2.fromOffset(0, 0))
		local approve = UI.button({ parent = access, text = "Aprobar", position = UDim2.new(0.70, 0, 0, 0),
			size = UDim2.new(0.30, 0, 0, 44), colour = Color3.fromRGB(62, 120, 103) })
		approve.Activated:Connect(function()
			Net.fireServer("AdminAccess", "approve", username.Text)
		end)
		local scroller = Instance.new("ScrollingFrame")
		scroller.Size = UDim2.new(1, 0, 1, -53)
		scroller.Position = UDim2.fromOffset(0, 53)
		scroller.CanvasSize = UDim2.new()
		scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroller.ScrollBarThickness = 4
		scroller.BackgroundTransparency = 1
		scroller.Parent = access
		local layout = Instance.new("UIListLayout")
		layout.Padding = UDim.new(0, 5)
		layout.Parent = scroller
		renderAccess = function(users)
			for _, row in scroller:GetChildren() do if row:IsA("Frame") then row:Destroy() end end
			local ids = {}
			for id in users do table.insert(ids, id) end
			table.sort(ids, function(a, b) return string.lower(users[a]) < string.lower(users[b]) end)
			for _, id in ids do
				local row = Instance.new("Frame")
				row.Size = UDim2.new(1, -5, 0, 43)
				row.BackgroundColor3 = Color3.fromRGB(47, 45, 68)
				row.Parent = scroller
				UI.corner(row, 8)
				local name = UI.label({ parent = row, text = "@" .. users[id], size = UDim2.new(0.6, -8, 1, 0),
					position = UDim2.fromOffset(8, 0), align = Enum.TextXAlignment.Left })
				name.RichText = false
				local remove = UI.button({ parent = row, text = "Revocar", size = UDim2.new(0.34, 0, 1, 0),
					position = UDim2.new(0.65, 0, 0, 0), colour = Color3.fromRGB(120, 66, 85) })
				remove.Activated:Connect(function() Net.fireServer("AdminAccess", "revoke", id) end)
			end
			if #ids == 0 then
				local row = Instance.new("Frame")
				row.Size = UDim2.new(1, -5, 0, 42)
				row.BackgroundTransparency = 1
				row.Parent = scroller
				UI.label({ parent = row, text = "Todavía no hay admins aprobados.", size = UDim2.fromScale(1, 1) })
			end
		end
		accessTab.Activated:Connect(function()
			events.Visible = false
			access.Visible = true
			feedback.Text = "Solo Calepi19 administra la lista."
			if accessList then renderAccess(accessList) end
			Net.fireServer("AdminAccess", "list", "")
		end)
	end
	eventsTab.Activated:Connect(function()
		events.Visible = true
		if access then access.Visible = false end
		feedback.Text = "Los eventos y avisos se envían a este servidor."
	end)

	local function setVisible(value)
		frame.Visible = value
		if not value then command:ReleaseFocus() end
		if string.match(UserInputService:GetLastInputType().Name, "^Gamepad") then
			GuiService.SelectedObject = if value then eventsTab else nil
		end
	end
	closePanel = function() setVisible(false) end
	toggle.Activated:Connect(function() setVisible(not frame.Visible) end)
	close.Activated:Connect(closePanel)
	ContextActionService:BindActionAtPriority("ToggleStreetAdmin", function(_, inputState)
		if UserInputService:GetFocusedTextBox() then return Enum.ContextActionResult.Pass end
		if inputState == Enum.UserInputState.Begin then setVisible(not frame.Visible) end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.F8, Enum.KeyCode.DPadUp)
end

local function updateRole()
	local role = if player.UserId == ownerId then "owner" else player:GetAttribute("StreetAdminRole")
	if currentRole == role then return end
	currentRole = role
	if gui then
		closePanel()
		gui:Destroy()
		gui, feedback, accessList, renderAccess, closePanel = nil, nil, nil, nil, nil
		ContextActionService:UnbindAction("ToggleStreetAdmin")
	end
	if role == "owner" or role == "admin" then mount(role) end
end

player:GetAttributeChangedSignal("StreetAdminRole"):Connect(updateRole)
updateRole()
Net.onClient("AdminFeedback", function(message)
	if feedback then feedback.Text = message end
end)
Net.onClient("AdminAccessList", function(users)
	if currentRole ~= "owner" then return end
	accessList = users
	if renderAccess then renderAccess(users) end
end)
