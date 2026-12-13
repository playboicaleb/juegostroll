local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local DagamaraShop = {}

local function rounded(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function text(parent, value, size, position, font)
	local label = Instance.new("TextLabel")
	label.Size = size
	label.Position = position
	label.Text = value
	label.BackgroundTransparency = 1
	label.Font = font
	label.TextSize = 17
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.Parent = parent
	return label
end

function DagamaraShop.new(gui, net, format)
	local frame = Instance.new("Frame")
	frame.Name = "Tienda de Dagamara"
	frame.AnchorPoint = Vector2.new(1, 0.5)
	frame.Position = UDim2.new(1, -18, 0.47, 0)
	frame.Size = UDim2.new(0.93, 0, 0.70, 0)
	frame.BackgroundColor3 = Color3.fromRGB(42, 33, 60)
	frame.Visible = false
	frame.ZIndex = 4
	frame.Parent = gui
	rounded(frame, 16)
	local edge = Instance.new("UIStroke")
	edge.Color = Color3.fromRGB(111, 93, 140)
	edge.Thickness = 2
	edge.Parent = frame
	local clamp = Instance.new("UISizeConstraint")
	clamp.MaxSize = Vector2.new(440, 420)
	clamp.Parent = frame
	local title = text(frame, "", UDim2.new(1, -68, 0, 32), UDim2.fromOffset(16, 9), Enum.Font.Cartoon)
	title.TextSize = 26
	local caption = text(frame, "", UDim2.new(1, -32, 0, 34), UDim2.fromOffset(16, 46), Enum.Font.Cartoon)
	local balance = text(frame, "", UDim2.new(1, -32, 0, 23), UDim2.fromOffset(16, 79), Enum.Font.Cartoon)
	title.ZIndex = 5
	caption.ZIndex = 5
	balance.ZIndex = 5

	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -10, 0, 9)
	close.Size = UDim2.fromOffset(45, 38)
	close.BackgroundColor3 = Color3.fromRGB(78, 54, 73)
	close.Font = Enum.Font.Cartoon
	close.TextColor3 = Color3.new(1, 1, 1)
	close.TextStrokeTransparency = 0
	close.TextSize = 19
	close.Text = "×"
	close.ZIndex = 6
	close.Parent = frame
	rounded(close, 9)

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(12, 108)
	list.Size = UDim2.new(1, -24, 1, -120)
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 4
	list.BackgroundTransparency = 1
	list.ZIndex = 5
	list.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.Parent = list

	local function dismiss()
		if not frame.Visible then return end
		frame.Visible = false
		ContextActionService:UnbindAction("CloseDagamaraShop")
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(frame) then GuiService.SelectedObject = nil end
	end
	close.Activated:Connect(dismiss)

	local function show(name, tagline, offers, amount, isOpening)
		if not isOpening and (not frame.Visible or title.Text ~= name) then return end
		title.Text = name
		caption.Text = "Dagamara · " .. tagline
		balance.Text = format.number(amount) .. " Bombo"
		local selected = GuiService.SelectedObject
		local wanted = selected and selected:GetAttribute("OfferId")
		for _, child in list:GetChildren() do
			if child:IsA("Frame") then child:Destroy() end
		end
		local preferred
		local first
		for _, offer in offers do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -6, 0, 62)
			row.BackgroundColor3 = Color3.fromRGB(49, 40, 55)
			row.ZIndex = 6
			row.Parent = list
			rounded(row, 9)
			local nameLabel = text(row, offer.title, UDim2.new(0.58, -10, 0, 26),
				UDim2.fromOffset(10, 5), Enum.Font.Cartoon)
			local description = text(row, offer.detail, UDim2.new(0.58, -10, 0, 25),
				UDim2.fromOffset(10, 30), Enum.Font.Cartoon)
			nameLabel.ZIndex = 7
			description.ZIndex = 7
			description.TextSize = 15

			local action = Instance.new("TextButton")
			action.AnchorPoint = Vector2.new(1, 0.5)
			action.Position = UDim2.new(1, -7, 0.5, 0)
			action.Size = UDim2.new(0.4, 0, 0, 44)
			action.Text = offer.action
			action.TextWrapped = true
			action.TextSize = 16
			action.Font = Enum.Font.Cartoon
			action.ZIndex = 7
			action.TextColor3 = Color3.new(1, 1, 1)
			action.TextStrokeTransparency = 0
			action.BackgroundColor3 = if offer.enabled then Color3.fromRGB(251, 189, 105) else Color3.fromRGB(66, 60, 72)
			action.Active = offer.enabled
			action.AutoButtonColor = offer.enabled
			action.Selectable = offer.enabled
			action:SetAttribute("OfferId", offer.id)
			action.Parent = row
			rounded(action, 8)
			if offer.enabled then
				first = first or action
				if wanted == offer.id then preferred = action end
				action.Activated:Connect(function() net.fireServer("DagamaraBuy", offer.id) end)
			end
		end

		frame.Visible = true
		if isOpening then
			list.CanvasPosition = Vector2.zero
			ContextActionService:BindAction("CloseDagamaraShop", function(_, inputState)
				if inputState == Enum.UserInputState.Begin then dismiss() end
				return Enum.ContextActionResult.Sink
			end, false, Enum.KeyCode.ButtonB)
		end
		if string.match(UserInputService:GetLastInputType().Name, "^Gamepad") then
			GuiService.SelectedObject = preferred or first or close
		end
	end

	net.onClient("DagamaraCatalog", show)
	return frame
end

return DagamaraShop
