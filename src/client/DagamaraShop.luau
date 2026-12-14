local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Catalog = require(game:GetService("ReplicatedStorage"):WaitForChild("Modules").StreetCatalog)

local Rules = require(game:GetService("ReplicatedStorage").Modules.SiestaRules)
local DagamaraShop = {}

local function rounded(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function text(parent, value, size, position, font, color)
	local label = Instance.new("TextLabel")
	label.Size = size
	label.Position = position
	label.Text = value
	label.BackgroundTransparency = 1
	label.Font = font
	label.TextSize = 15
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.Parent = parent
	return label
end

-- `actions[id]` runs on the client for offers marked `client = true`.
function DagamaraShop.new(gui, net, format, player, state, actions)
	local cream = Color3.fromRGB(255, 234, 204)
	local gray = Color3.fromRGB(199, 192, 204)
	local frame = Instance.new("Frame")
	frame.Name = "Tienda de Dagamara"
	frame.AnchorPoint = Vector2.new(1, 0.5)
	frame.Position = UDim2.new(1, -18, 0.47, 0)
	frame.Size = UDim2.new(0.93, 0, 0.70, 0)
	frame.BackgroundColor3 = Color3.fromRGB(32, 27, 40)
	frame.Visible = false
	frame.ZIndex = 4
	frame.Parent = gui
	rounded(frame, 16)
	local clamp = Instance.new("UISizeConstraint")
	clamp.MaxSize = Vector2.new(440, 420)
	clamp.Parent = frame
	local title = text(frame, "", UDim2.new(1, -68, 0, 32), UDim2.fromOffset(16, 9), Enum.Font.GothamBold, cream)
	title.TextSize = 22
	local caption = text(frame, "", UDim2.new(1, -32, 0, 34), UDim2.fromOffset(16, 46), Enum.Font.Gotham, gray)
	local balance = text(frame, "", UDim2.new(1, -32, 0, 23), UDim2.fromOffset(16, 79), Enum.Font.GothamBold, cream)
	title.ZIndex = 5
	caption.ZIndex = 5
	balance.ZIndex = 5

	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -10, 0, 9)
	close.Size = UDim2.fromOffset(45, 38)
	close.BackgroundColor3 = Color3.fromRGB(78, 54, 73)
	close.Font = Enum.Font.GothamBold
	close.TextColor3 = cream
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

	local lastRows: string?
	local function show(name, tagline, offers, amount, isOpening)
		if not isOpening and (not frame.Visible or title.Text ~= name) then return end
		title.Text = name
		caption.Text = "Dagamara · " .. tagline
		balance.Text = format.number(amount) .. " Bombo"
		local signature = { name }
		for _, offer in offers do
			table.insert(signature, offer.action .. offer.detail .. tostring(offer.enabled))
		end
		local rendered = table.concat(signature, "|")
		if not isOpening and rendered == lastRows then return end
		lastRows = rendered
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
				UDim2.fromOffset(10, 5), Enum.Font.GothamBold, cream)
			local description = text(row, offer.detail, UDim2.new(0.58, -10, 0, 25),
				UDim2.fromOffset(10, 30), Enum.Font.Gotham, gray)
			nameLabel.ZIndex = 7
			description.ZIndex = 7
			description.TextSize = 12

			local action = Instance.new("TextButton")
			action.AnchorPoint = Vector2.new(1, 0.5)
			action.Position = UDim2.new(1, -7, 0.5, 0)
			action.Size = UDim2.new(0.4, 0, 0, 44)
			action.Text = offer.action
			action.TextWrapped = true
			action.TextSize = 13
			action.Font = Enum.Font.GothamBold
			action.ZIndex = 7
			action.TextColor3 = if offer.enabled then Color3.fromRGB(36, 26, 28) else gray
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
				action.Activated:Connect(function()
					if offer.client then
						local run = actions and actions[offer.id]
						dismiss()
						if run then run() end
					else
						net.fireServer("DagamaraBuy", name, offer.id)
					end
				end)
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

	local function render(name, isOpening)
		local tagline, offers = Catalog.get(name, player, state.goo, state.rebirths, Rules.usedSlots(state.pets))
		if offers then show(name, tagline, offers, state.goo, isOpening) end
	end
	local function open(name)
		render(name, not frame.Visible or title.Text ~= name)
	end
	local function refresh()
		if frame.Visible then render(title.Text, false) end
	end
	for _, key in { "ShopWeapons", "ShopEquipped", "ShopRank" } do
		player:GetAttributeChangedSignal(key):Connect(refresh)
	end
	net.onClient("DagamaraCatalog", open)
	return frame, open, refresh
end

return DagamaraShop
