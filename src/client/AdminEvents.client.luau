local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Net = require(ReplicatedStorage:WaitForChild("Modules").Net)
local UI = require(script.Parent:WaitForChild("UI"))
local player = Players.LocalPlayer

local function mount()
	if player:GetAttribute("CanHostStreetEvents") ~= true then return end

	local gui = Instance.new("ScreenGui")
	gui.Name = "Eventos de La Siesta"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	local toggle = UI.button({ parent = gui, text = "⚡ Eventos",
		size = UDim2.fromOffset(115, 44), position = UDim2.new(1, -130, 0, 88),
		colour = Color3.fromRGB(68, 54, 106) })
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(1, 0)
	frame.Position = UDim2.new(1, -15, 0, 138)
	frame.Size = UDim2.new(0.86, 0, 0, 265)
	frame.BackgroundColor3 = Color3.fromRGB(32, 31, 54)
	frame.Visible = false
	frame.Parent = gui
	UI.corner(frame, 14)
	UI.stroke(frame, Color3.fromRGB(155, 132, 224), 2)
	local size = Instance.new("UISizeConstraint")
	size.MaxSize = Vector2.new(335, 265)
	size.Parent = frame

	UI.label({ parent = frame, text = "Eventos de La Siesta", size = UDim2.new(1, -66, 0, 30),
		position = UDim2.fromOffset(14, 10), align = Enum.TextXAlignment.Left })
	UI.label({ parent = frame, text = "Servidor actual", size = UDim2.new(1, -28, 0, 22),
		position = UDim2.fromOffset(14, 42), align = Enum.TextXAlignment.Left })
	local close = UI.button({ parent = frame, text = "×", size = UDim2.fromOffset(42, 42),
		position = UDim2.new(1, -52, 0, 8) })

	local focusButton: TextButton?
	for index, event in {
		{ id = "boost", title = "⚡ Doble Bombo · 3 minutos" },
		{ id = "chest", title = "📦 Caja sorpresa · 60 segundos" },
		{ id = "boss", title = "🥁 Llamar a El Bombo" },
	} do
		local button = UI.button({ parent = frame, text = event.title, size = UDim2.new(1, -28, 0, 47),
			position = UDim2.fromOffset(14, 74 + (index - 1) * 56), colour = Color3.fromRGB(73, 57, 107) })
		button.Activated:Connect(function() Net.fireServer("AdminEvent", event.id) end)
		focusButton = focusButton or button
	end

	local function setVisible(value)
		frame.Visible = value
		if string.match(UserInputService:GetLastInputType().Name, "^Gamepad") then
			GuiService.SelectedObject = if value then focusButton else nil
		end
	end
	toggle.Activated:Connect(function() setVisible(not frame.Visible) end)
	close.Activated:Connect(function() setVisible(false) end)
	ContextActionService:BindAction("ToggleStreetAdmin", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then setVisible(not frame.Visible) end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.F8, Enum.KeyCode.DPadUp)
end

if player:GetAttribute("CanHostStreetEvents") == true then
	mount()
else
	player:GetAttributeChangedSignal("CanHostStreetEvents"):Once(mount)
end
