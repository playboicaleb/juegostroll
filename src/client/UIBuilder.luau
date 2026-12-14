--!strict
--[[
	UIBuilder — ModuleScript inside StarterPlayerScripts, next to ClientMain.

	Builds the ENTIRE interface in code. Why: you never have to drag a Frame in
	Studio, the layout is version-controllable, and mobile scaling is handled
	once with UIScale + Scale-based UDim2 instead of pixel guesswork.

	Mobile-first rules applied here:
	  * every tap target is >= 44px tall
	  * the main vat button sits in the lower-middle (thumb zone)
	  * nav buttons are on the LEFT edge so a right thumb doesn't cover them
	  * no text smaller than 14; TextScaled where possible
]]

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Modules.GameConfig)
local Format = require(ReplicatedStorage.Modules.Format)

local Rules = require(ReplicatedStorage.Modules.SiestaRules)
local UIBuilder = {}

local PALETTE = {
	bg      = Color3.fromRGB(24, 18, 40),
	panel   = Color3.fromRGB(38, 30, 60),
	accent  = Color3.fromRGB(120, 255, 120),
	accent2 = Color3.fromRGB(255, 150, 40),
	text    = Color3.fromRGB(255, 255, 255),
	dim     = Color3.fromRGB(170, 165, 190),
}

local function corner(parent: Instance, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 12)
	c.Parent = parent
	return c
end

local function stroke(parent: Instance, colour: Color3, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = colour
	s.Thickness = thickness or 2
	s.Parent = parent
	return s
end

local function label(parent: Instance, text: string, size: UDim2, pos: UDim2)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos
	l.Font = Enum.Font.GothamBold
	l.Text = text
	l.TextColor3 = PALETTE.text
	l.TextScaled = true
	l.Parent = parent
	return l
end

local function button(parent: Instance, text: string, size: UDim2, pos: UDim2, colour: Color3)
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = colour
	b.Font = Enum.Font.GothamBold
	b.Text = text
	b.TextColor3 = PALETTE.text
	b.TextScaled = true
	b.AutoButtonColor = true
	b.Parent = parent
	corner(b)
	return b
end

function UIBuilder.build(player: Player)
	local gui = Instance.new("ScreenGui")
	gui.Name = GameConfig.Title
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")

	-- One UIScale handles phone vs tablet vs desktop in a single place.
	local scale = Instance.new("UIScale")
	scale.Parent = gui
	local function updateScale()
		local vp = workspace.CurrentCamera.ViewportSize
		scale.Scale = math.clamp(vp.Y / 800, 0.7, 1.4)
	end
	updateScale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)

	local ui: any = { gui = gui, rankRows = {} }

	-- ---------------------------------------------------- top bar
	local top = Instance.new("Frame")
	top.Size = UDim2.new(1, -20, 0, 70)
	top.Position = UDim2.new(0, 10, 0, 10)
	top.BackgroundColor3 = PALETTE.panel
	top.BackgroundTransparency = 0.1
	top.Parent = gui
	corner(top)
	if game:GetService("UserInputService").TouchEnabled then
		local function fitTop()
			-- Reserve physical pixels for Roblox's menu, chat and mic.
			local narrow = gui.AbsoluteSize.X < 440
			local left = if narrow then 10 else math.ceil(184 / scale.Scale)
			local y = if narrow then math.ceil(62 / scale.Scale) else 10
			top.Position = UDim2.fromOffset(left, y)
			top.Size = UDim2.new(1, -left - 10, 0, 70)
		end
		fitTop()
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitTop)
		scale:GetPropertyChangedSignal("Scale"):Connect(fitTop)
	end

	ui.gooLabel = label(top, "0 " .. GameConfig.CurrencyName, UDim2.new(0.5, -10, 0, 34), UDim2.new(0, 12, 0, 6))
	ui.gooLabel.TextXAlignment = Enum.TextXAlignment.Left
	ui.gooLabel.TextColor3 = PALETTE.accent

	ui.rateLabel = label(top, "+0/s", UDim2.new(0.5, -10, 0, 22), UDim2.new(0, 12, 0, 42))
	ui.rateLabel.TextXAlignment = Enum.TextXAlignment.Left
	ui.rateLabel.TextColor3 = PALETTE.dim

	ui.crystalLabel = label(top, "0 💎", UDim2.new(0.4, -12, 0, 34), UDim2.new(0.6, 0, 0, 18))
	ui.crystalLabel.TextXAlignment = Enum.TextXAlignment.Right

	-- ---------------------------------------------------- the vat (main tap)
	-- Bottom-right corner, above the phone's jump button, so it never blocks
	-- the middle of the screen. On console it is pressed with R2 instead, so it
	-- is not selectable (the controller never gets stuck on it).
	ui.vatButton = Instance.new("ImageButton")
	ui.vatButton.Size = UDim2.new(0, 140, 0, 140)
	ui.vatButton.Position = UDim2.new(1, -95, 1, -230)
	ui.vatButton.AnchorPoint = Vector2.new(0.5, 0.5)
	ui.vatButton.Selectable = false
	ui.vatButton.BackgroundColor3 = PALETTE.accent
	ui.vatButton.Image = "" -- put your slime vat image asset id here
	ui.vatButton.Parent = gui
	corner(ui.vatButton, 70)
	stroke(ui.vatButton, Color3.fromRGB(255, 255, 255), 4)
	label(ui.vatButton, "FARMEAR BOMBO (R2)", UDim2.new(0.8, 0, 0.4, 0), UDim2.new(0.1, 0, 0.3, 0)).TextColor3 = Color3.fromRGB(20, 40, 20)

	ui.vatSizeUp = UDim2.new(0, 140, 0, 140)
	ui.vatSizeDown = UDim2.new(0, 126, 0, 126)

	-- ---------------------------------------------------- side nav (left edge)
	local nav = Instance.new("Frame")
	nav.Size = UDim2.new(0, 74, 1, -116)
	nav.Position = UDim2.fromOffset(10, 104)
	local navScale = Instance.new("UIScale")
	navScale.Parent = nav
	local function fitNav()
		local vp = workspace.CurrentCamera.ViewportSize
		local y = if vp.X < 440 then 82 + math.ceil(62 / scale.Scale) else 96
		nav.Position = UDim2.fromOffset(10,y)
		navScale.Scale = math.clamp((vp.Y / scale.Scale - y - 12) / 512, .5, 1)
	end
	fitNav()
	scale:GetPropertyChangedSignal("Scale"):Connect(fitNav)
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitNav)
	nav.BackgroundTransparency = 1
	nav.Parent = gui
	ui.nav = nav
	local navLayout = Instance.new("UIListLayout")
	navLayout.SortOrder = Enum.SortOrder.LayoutOrder
	navLayout.Padding = UDim.new(0, 8)
	navLayout.Parent = nav

	local panels = {}
	local function makePanel(name: string)
		local p = Instance.new("Frame")
		p.Name = name
		p.Size = UDim2.new(0, 340, 0, 400)
		p.Position = UDim2.new(0.5, 0, 0.5, 0)
		p.AnchorPoint = Vector2.new(0.5, 0.5)
		p.BackgroundColor3 = PALETTE.panel
		p.Visible = false
		p.Parent = gui
		corner(p)
		stroke(p, PALETTE.accent, 2)
		local title = label(p, name, UDim2.new(1, -60, 0, 36), UDim2.new(0, 12, 0, 8))
		title.TextXAlignment = Enum.TextXAlignment.Left
		local close = button(p, "X", UDim2.new(0, 40, 0, 40), UDim2.new(1, -48, 0, 6), Color3.fromRGB(200, 60, 60))
		close.Activated:Connect(function() p.Visible = false end)
		panels[name] = p
		return p
	end

	local function navButton(text: string, panelName: string)
		local b = button(nav, text, UDim2.new(0, 74, 0, 56), UDim2.new(), PALETTE.panel)
		b.LayoutOrder = #nav:GetChildren() - 2
		b.Activated:Connect(function()
			for n, p in panels do p.Visible = (n == panelName) and not p.Visible end
		end)
		return b
	end

	local ranksPanel = makePanel("Rangos")
	local petsPanel = makePanel("Mascotas")
	local shopPanel = makePanel("Shop")
	local boardPanel = makePanel("Top Players")
	local codesPanel = makePanel("Codes")

	navButton("⬆️", "Rangos")
	navButton("📦", "Mascotas")
	navButton("🛒", "Shop")
	navButton("🏆", "Top Players")
	navButton("🎟️", "Codes")

	ui.tradePanel = makePanel("Trades")
	ui.tradePanel.ZIndex = 22
	ui.tradePanel.Size = UDim2.fromOffset(540,376)
	ui.tradePanel.BackgroundColor3 = Color3.fromRGB(236,231,255)
	ui.tradePanel:FindFirstChildOfClass("UIStroke").Color = Color3.fromRGB(134,88,229)
	local tradeTitle = ui.tradePanel:FindFirstChildOfClass("TextLabel")
	tradeTitle.Text,tradeTitle.TextColor3 = "Intercambio",Color3.fromRGB(85,49,156)
	local shade = Instance.new("TextButton")
	shade.Size,shade.Text,shade.AutoButtonColor = UDim2.fromScale(1,1),"",false
	shade.BackgroundColor3,shade.BackgroundTransparency = Color3.new(),.4
	shade.Visible,shade.ZIndex,shade.Selectable,shade.Parent = false,21,false,gui
	ui.tradePanel:GetPropertyChangedSignal("Visible"):Connect(function()
		shade.Visible = ui.tradePanel.Visible
	end)
	ui.tradeButton = navButton("🔄", "Trades")

	-- ---------------------------------------------------- maps panel
	local mapsPanel = makePanel("Mapas")
	navButton("🗺️", "Mapas")
	ui.mapButtons = {}
	for index, map in GameConfig.Maps do
		local b = button(mapsPanel, if map.open then map.name else map.name .. "\nPRÓXIMAMENTE",
			UDim2.new(1, -24, 0, 70), UDim2.fromOffset(12, 56 + (index - 1) * 82),
			if map.open then Color3.fromRGB(48, 144, 100) else Color3.fromRGB(82, 76, 97))
		b.AutoButtonColor = map.open
		ui.mapButtons[map.id] = b
	end
	ui.dailyButton = button(nav, "🎁", UDim2.new(0, 74, 0, 56), UDim2.new(), PALETTE.accent2)

	ui.dailyButton.Visible = false
	ui.dailyButton.LayoutOrder = 9
	-- ---------------------------------------------------- ranks panel
	ui.rankSummary = label(ranksPanel, "Sin rango", UDim2.new(1, -24, 0, 24), UDim2.fromOffset(12, 51))
	ui.rankSummary.TextXAlignment = Enum.TextXAlignment.Left
	local rankScroll = Instance.new("ScrollingFrame")
	rankScroll.Size = UDim2.new(1, -20, 1, -163)
	rankScroll.Position = UDim2.fromOffset(10, 82)
	rankScroll.BackgroundTransparency = 1
	rankScroll.ScrollBarThickness = 4
	rankScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	rankScroll.CanvasSize = UDim2.new()
	rankScroll.Parent = ranksPanel
	local rankLayout = Instance.new("UIListLayout")
	rankLayout.Padding = UDim.new(0, 8)
	rankLayout.Parent = rankScroll

	for level, id in GameConfig.StreetRankOrder do
		local def = GameConfig.StreetRanks[id]
		local row = Instance.new("Frame")
		row.LayoutOrder = level
		row.Size = UDim2.new(1, -5, 0, 67)
		row.BackgroundColor3 = PALETTE.bg
		row.Parent = rankScroll
		corner(row)
		local name = label(row, def.name, UDim2.new(0.62, -10, 0, 23), UDim2.fromOffset(8, 5))
		name.TextXAlignment = Enum.TextXAlignment.Left
		local bonus = label(row, ("%.2gx Bombo · +%d vida · +%d%% daño"):format(
			def.mult, def.health, math.round((def.damage - 1) * 100)), UDim2.new(0.62, -10, 0, 19), UDim2.fromOffset(8, 28))
		bonus.TextXAlignment = Enum.TextXAlignment.Left
		bonus.TextColor3 = PALETTE.dim
		local income = label(row, ("+%d por toque · +%d/s base"):format(def.click, def.passive),
			UDim2.new(0.62, -10, 0, 16), UDim2.fromOffset(8, 47))
		income.TextXAlignment = Enum.TextXAlignment.Left
		income.TextColor3 = PALETTE.dim
		local buy = button(row, Format.number(def.cost), UDim2.new(0.35, -2, 0, 46), UDim2.new(0.64, 0, 0, 10),
			Color3.fromRGB(90, 90, 100))
		buy.TextWrapped = true
		ui.rankRows[id] = { frame = row, button = buy }
	end

	ui.rebirthButton = button(ranksPanel, "Renacer", UDim2.new(1, -24, 0, 45), UDim2.new(0, 12, 1, -51), PALETTE.accent2)
	label(ranksPanel, "Al renacer pierdes Bombo, rango y armas. Conservas tus mascotas.",
		UDim2.new(1, -24, 0, 23), UDim2.new(0, 12, 1, -78)).TextColor3 = PALETTE.dim

	-- ---------------------------------------------------- pets panel
	local petScroll = Instance.new("ScrollingFrame")
	petScroll.Size = UDim2.new(1, -20, 1, -105)
	petScroll.Position = UDim2.new(0, 10, 0, 52)
	petScroll.BackgroundTransparency = 1
	petScroll.ScrollBarThickness = 4
	petScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	petScroll.CanvasSize = UDim2.new()
	petScroll.Parent = petsPanel
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0, 96, 0, 96)
	grid.CellPadding = UDim2.new(0, 8, 0, 8)
	grid.Parent = petScroll
	ui.petScroll = petScroll

	local petHint = label(petsPanel, "", UDim2.fromOffset(118, 40), UDim2.new(0, 10, 1, -48))
	ui.discard = button(petsPanel, "Descartar", UDim2.fromOffset(92,42), UDim2.fromOffset(134,350), Color3.fromRGB(150,62,80))
	ui.evolve = button(petsPanel, "Evolucionar", UDim2.fromOffset(104,42), UDim2.fromOffset(230,350), Color3.fromRGB(81,65,151))
	ui.petHint = petHint
	petHint.TextColor3 = PALETTE.dim

	-- ---------------------------------------------------- shop panel
	local shopScroll = Instance.new("ScrollingFrame")
	shopScroll.Size = UDim2.new(1, -20, 1, -60)
	shopScroll.Position = UDim2.new(0, 10, 0, 52)
	shopScroll.BackgroundTransparency = 1
	shopScroll.ScrollBarThickness = 4
	shopScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	shopScroll.CanvasSize = UDim2.new()
	shopScroll.Parent = shopPanel
	local shopLayout = Instance.new("UIListLayout")
	shopLayout.Padding = UDim.new(0, 8)
	shopLayout.Parent = shopScroll
	ui.shopEntries = {}

	local function shopRow(kind: string, key: string, title: string, price: number, desc: string)
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, 0, 0, 62)
		row.BackgroundColor3 = PALETTE.bg
		row.Parent = shopScroll
		corner(row)
		local t = label(row, title, UDim2.new(0.6, 0, 0, 26), UDim2.new(0, 10, 0, 6))
		t.TextXAlignment = Enum.TextXAlignment.Left
		local d = label(row, desc, UDim2.new(0.6, 0, 0, 20), UDim2.new(0, 10, 0, 34))
		d.TextXAlignment = Enum.TextXAlignment.Left
		d.TextColor3 = PALETTE.dim
		local b = button(row, ("R$ %d"):format(price), UDim2.new(0.33, 0, 0, 46), UDim2.new(0.65, 0, 0, 8), Color3.fromRGB(60, 200, 110))
		table.insert(ui.shopEntries, { kind = kind, key = key, button = b })
	end

	shopRow("pass", "DoubleGoo", GameConfig.Gamepasses.DoubleGoo.label, GameConfig.Gamepasses.DoubleGoo.price, "Permanently double all income")
	shopRow("pass", "AutoClicker", "Auto Clicker", GameConfig.Gamepasses.AutoClicker.price, "Taps for you — no more thumb ache")
	shopRow("pass", "VIP", "VIP", GameConfig.Gamepasses.VIP.price, "2x luck, chat tag, VIP zone")
	shopRow("product", "ServerBoost", "Server 2x Boost", GameConfig.Products.ServerBoost.price, "15 min for EVERYONE — be the hero")
	shopRow("product", "Boost3x", "3x Boost 30min", GameConfig.Products.Boost3x.price, "Triple income right now")
	shopRow("product", "Crystals1k", "1,000 Crystals", GameConfig.Products.Crystals1k.price, "Compra cosméticos con cristales")
	shopRow("product", "Crystals6k", "6,000 Crystals", GameConfig.Products.Crystals6k.price, "BEST VALUE")
	shopRow("product", "Crystals15k", "15,000 Crystals", GameConfig.Products.Crystals15k.price, "Whale pack")

	-- ---------------------------------------------------- leaderboard panel
	local boardScroll = Instance.new("ScrollingFrame")
	boardScroll.Size = UDim2.new(1, -20, 1, -60)
	boardScroll.Position = UDim2.new(0, 10, 0, 52)
	boardScroll.BackgroundTransparency = 1
	boardScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	boardScroll.CanvasSize = UDim2.new()
	boardScroll.ScrollBarThickness = 4
	boardScroll.Parent = boardPanel
	local bl = Instance.new("UIListLayout")
	bl.Padding = UDim.new(0, 4)
	bl.Parent = boardScroll
	ui.boardScroll = boardScroll
	boardScroll.Active = true
	bl.SortOrder = Enum.SortOrder.LayoutOrder
	label(boardScroll,"Cargando clasificación…",UDim2.new(1,-10,0,25),UDim2.new())

	-- ---------------------------------------------------- codes panel
	local codeBox = Instance.new("TextBox")
	codeBox.Size = UDim2.new(1, -20, 0, 52)
	codeBox.Position = UDim2.new(0, 10, 0, 60)
	codeBox.BackgroundColor3 = PALETTE.bg
	codeBox.Font = Enum.Font.GothamBold
	codeBox.PlaceholderText = "ENTER CODE"
	codeBox.Text = ""
	codeBox.TextColor3 = PALETTE.text
	codeBox.TextScaled = true
	codeBox.ClearTextOnFocus = false
	codeBox.Parent = codesPanel
	corner(codeBox)
	ui.codeBox = codeBox

	ui.codeSubmit = button(codesPanel, "REDEEM", UDim2.new(1, -20, 0, 48), UDim2.new(0, 10, 0, 120), PALETTE.accent2)

	ui.codeStatus = label(codesPanel, "Follow the group for new codes!", UDim2.new(1, -20, 0, 40), UDim2.new(0, 10, 0, 178))
	ui.codeStatus.TextColor3 = PALETTE.dim

	-- ---------------------------------------------------- transient layers
	ui.toastLabel = label(gui, "", UDim2.new(0, 300, 0, 40), UDim2.new(0.5, -150, 0, 90))
	ui.toastLabel.TextTransparency = 1

	ui.bannerLabel = label(gui, "", UDim2.new(0, 420, 0, 60), UDim2.new(0.5, -210, 0.3, 0))
	ui.bannerLabel.TextTransparency = 1
	ui.bannerLabel.TextColor3 = PALETTE.accent2

	ui.announceLabel = label(gui, "", UDim2.new(1, -20, 0, 30), UDim2.new(0, 10, 0, 86))
	ui.announceLabel.TextTransparency = 1
	ui.announceLabel.TextColor3 = Color3.fromRGB(255, 220, 120)

	ui.popLayer = Instance.new("Frame")
	ui.popLayer.Size = UDim2.new(1, 0, 1, 0)
	ui.popLayer.BackgroundTransparency = 1
	ui.popLayer.Parent = gui

	for _, panel in panels do
		local fit = Instance.new("UIScale")
		fit.Parent = panel
		local function resize()
			local vp = workspace.CurrentCamera.ViewportSize / scale.Scale
			local shift = if panel == ui.tradePanel then 0 else math.clamp((510 - vp.X) / 2,0,40)
			fit.Scale = math.min(1,(vp.Y-12)/panel.Size.Y.Offset,(vp.X-2*shift-12)/panel.Size.X.Offset)
			panel.Position = UDim2.new(.5,shift,.5,0)
		end
		resize()
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(resize)
		scale:GetPropertyChangedSignal("Scale"):Connect(resize)
	end
	ui.panels = panels
	return ui
end

-- ============================================================ effects
function UIBuilder.popText(ui, text: string)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(0, 120, 0, 30)
	l.Position = UDim2.new(1, -95 + math.random(-40, 40), 1, -320 + math.random(-20, 20))
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Font = Enum.Font.GothamBold
	l.Text = text
	l.TextColor3 = Color3.fromRGB(180, 255, 180)
	l.TextScaled = true
	l.Parent = ui.popLayer
	TweenService:Create(l, TweenInfo.new(0.7), {
		Position = l.Position - UDim2.new(0, 0, 0.08, 0),
		TextTransparency = 1,
	}):Play()
	task.delay(0.75, function() l:Destroy() end)
end

function UIBuilder.toast(ui, text: string)
	if ui.priority then return end
	ui.toastLabel.Text = text
	ui.toastLabel.TextTransparency = 0
	TweenService:Create(ui.toastLabel, TweenInfo.new(1.6), { TextTransparency = 1 }):Play()
end

function UIBuilder.bigBanner(ui, text: string)
	if ui.priority then return end
	ui.bannerLabel.Text = text
	ui.bannerLabel.TextTransparency = 0
	ui.bannerLabel.Size = UDim2.new(0, 300, 0, 50)
	TweenService:Create(ui.bannerLabel, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.new(0, 420, 0, 60),
	}):Play()
	task.delay(1.4, function()
		TweenService:Create(ui.bannerLabel, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
	end)
end

function UIBuilder.announce(ui, text: string,priority)
	if priority then
		local token = {}
		ui.priority = token
		ui.toastLabel.Visible,ui.bannerLabel.Visible,ui.announceLabel.Visible = false,false,false
		if ui.adminOverlay then ui.adminOverlay:Destroy() end
		local overlay = Instance.new("ScreenGui")
		ui.adminOverlay = overlay
		overlay.DisplayOrder,overlay.ResetOnSpawn = 1000,false
		overlay.Parent = ui.gui.Parent
		local notice = label(overlay,text,UDim2.new(.92,0,0,64),UDim2.new(.04,0,.14,0))
		notice.TextColor3,notice.TextStrokeTransparency,notice.TextWrapped = Color3.new(1,1,1),.1,true
		notice.BackgroundColor3,notice.BackgroundTransparency = Color3.new(),.3
		corner(notice)
		task.delay(7,function()
			overlay:Destroy()
			if ui.priority ~= token then return end
			ui.adminOverlay = nil
			ui.priority = nil
			ui.toastLabel.Visible,ui.bannerLabel.Visible,ui.announceLabel.Visible = true,true,true
		end)
		return
	end
	if ui.priority then return end
	ui.announceLabel.Text = text
	ui.announceLabel.TextTransparency = 0
	task.delay(3, function()
		TweenService:Create(ui.announceLabel, TweenInfo.new(1), { TextTransparency = 1 }):Play()
	end)
end

function UIBuilder.pulse(guiObject: GuiObject)
	task.spawn(function()
		local base = guiObject.Size
		while guiObject.Parent and guiObject.Visible do
			TweenService:Create(guiObject, TweenInfo.new(0.5), { Size = base + UDim2.new(0, 8, 0, 8) }):Play()
			task.wait(0.5)
			TweenService:Create(guiObject, TweenInfo.new(0.5), { Size = base }):Play()
			task.wait(0.5)
		end
	end)
end

-- The reel is cosmetic. Its centre card always comes from HatchResult.
function UIBuilder.hatchReveal(ui, results, playSound)
	if #results == 0 then return end
	if ui.reel then ui.reel:Destroy() end
	local frame = Instance.new("Frame")
	frame.Name = "Ruleta de mascotas"
	frame.AnchorPoint = Vector2.new(.5,.5)
	frame.Position = UDim2.fromScale(.5,.46)
	frame.Size = UDim2.new(.92,0,0,186)
	frame.BackgroundColor3 = PALETTE.panel
	frame.ZIndex = 25
	frame.Parent = ui.gui
	ui.reel = frame
	corner(frame,16)
	local cap = Instance.new("UISizeConstraint")
	cap.MaxSize,cap.Parent = Vector2.new(480,186),frame
	local title = label(frame,"CAJA DE MASCOTAS",UDim2.new(1,-16,0,26),UDim2.fromOffset(8,9))
	local window = Instance.new("Frame")
	window.Size = UDim2.new(1,-24,0,94)
	window.Position = UDim2.fromOffset(12,44)
	window.BackgroundTransparency,window.ClipsDescendants,window.Parent = 1,true,frame
	local strip = Instance.new("Frame")
	strip.BackgroundTransparency,strip.Size,strip.Parent = 1,UDim2.fromScale(1,1),window
	local cursor = Instance.new("Frame")
	cursor.Size,cursor.Position = UDim2.fromScale(.31,1),UDim2.fromScale(.345,0)
	cursor.BackgroundTransparency,cursor.ZIndex,cursor.Parent = 1,3,window
	corner(cursor,10)
	stroke(cursor,Color3.fromRGB(255,215,78),3)
	local footer = label(frame,"▼",UDim2.new(1,-18,0,29),UDim2.fromOffset(9,146))
	footer.TextColor3 = Color3.fromRGB(255,215,78)
	local icons = {paolo_fish="🐟",ronnie="🐾",apple_pig="🍎"}
	local counts,summary = {},{}
	local winner = results[1]
	local traits = {}
	for _,owned in results do
		if owned.trait then traits[owned.trait] = (traits[owned.trait] or 0)+1 end
		counts[owned.id] = (counts[owned.id] or 0)+1
		local def, best = GameConfig.getPet(owned.id), GameConfig.getPet(winner.id)
		if def and best and def.mult > best.mult then winner = owned end
	end
	for _,pet in GameConfig.Pets do
		if counts[pet.id] then table.insert(summary,("%s ×%d"):format(pet.name,counts[pet.id])) end
	end
	local names = table.concat(summary,"    ")
	table.clear(summary)
	for trait,count in traits do
		table.insert(summary,("%s %s ×%d"):format(Rules.TraitEmoji[trait] or "",Rules.TraitName[trait] or trait,count))
	end
	for i=-2,17 do
		local id = if i==15 then winner.id else GameConfig.BoxPets[(i%3)+1].id
		local pet = GameConfig.getPet(id)
		if not pet then continue end
		local card = Instance.new("Frame")
		card.Position,card.Size = UDim2.fromScale(.35+i/3,.04),UDim2.fromScale(.30,.92)
		card.BackgroundColor3 = GameConfig.Rarities[pet.rarity].colour:Lerp(PALETTE.panel,.55)
		card.Parent = strip
		corner(card,10)
		label(card,icons[id] or "⭐",UDim2.fromScale(.9,.54),UDim2.fromScale(.05,.04))
		label(card,pet.name,UDim2.fromScale(.92,.29),UDim2.fromScale(.04,.64))
	end
	local spin = TweenService:Create(strip,TweenInfo.new(2.1,Enum.EasingStyle.Quart,Enum.EasingDirection.Out),
		{Position=UDim2.fromScale(-5,0)})
	spin.Completed:Once(function()
		if not frame.Parent then return end
		title.Text = if #results>1 then "¡Tus 10 mascotas!" else "¡Nueva mascota!"
		footer.Text = names .. (if #summary>0 then "\n"..table.concat(summary,"    ") else "")
		local def = GameConfig.getPet(winner.id)
		if def then playSound(def.rarity) end
		task.delay(2.6,function() frame:Destroy() end)
	end)
	spin:Play()
end

function UIBuilder.offlinePopup(ui, amount: number, seconds: number)
	UIBuilder.bigBanner(ui, ("¡Volviste! Ganaste %s %s mientras estabas fuera (%s)")
		:format(Format.number(amount), GameConfig.CurrencyName, Format.time(seconds)))
end

local function petStats(pet,def)
	local level = (pet.stage or 0)+1
	return ("Nv. %d · +%.0f%%"):format(level,Rules.bonus(pet,def.mult)*100)
end

-- `marked` is a set of uids drawn highlighted with `markText` (pet modes).
function UIBuilder.renderPets(ui, pets, equipped, onClick, marked, markText)
	marked = marked or {}
	ui.petHint.Text = ("%d/%d mascotas · Máx. 3 activas"):format(Rules.usedSlots(pets),GameConfig.MaxPets)
	for _, c in ui.petScroll:GetChildren() do
		if c:IsA("GuiObject") then c:Destroy() end
	end
	local equippedSet = {}
	for _, uid in equipped do equippedSet[uid] = true end

	for i = #pets, 1, -1 do
		local owned = pets[i]
		local def = GameConfig.getPet(owned.id)
		if def then
			local rarity = GameConfig.Rarities[def.rarity]
			local card = Instance.new("TextButton")
			card.Size = UDim2.new(0, 96, 0, 96)
			card.BackgroundColor3 = Color3.fromRGB(30, 24, 48)
			card.Text = ""
			local name = label(card,def.name,UDim2.fromOffset(88,30),UDim2.fromOffset(4,3))
			name.TextWrapped = true
			local traits = label(card,Rules.TraitEmoji[owned.trait] or "",UDim2.fromOffset(88,20),UDim2.fromOffset(4,34))
			traits.TextColor3 = PALETTE.accent
			local stats = petStats(owned,def)
			label(card,stats,UDim2.fromOffset(88,15),UDim2.fromOffset(4,56))
			local status = if marked[owned.uid] then (markText or "ELEGIDA") elseif equippedSet[owned.uid] then "EQUIPADA" else ""
			label(card,status,UDim2.fromOffset(88,14),UDim2.fromOffset(4,76)).TextColor3 = PALETTE.accent
			card.Parent = ui.petScroll
			corner(card, 10)
			stroke(card, if marked[owned.uid] then Color3.new(1, 1, 1) else rarity.colour,
				if marked[owned.uid] or equippedSet[owned.uid] then 4 else 2)
			if marked[owned.uid] and markText then card.BackgroundColor3 = Color3.fromRGB(110, 36, 52) end
			card.Activated:Connect(function() onClick(owned.uid) end)
		end
	end
end

local function petText(pet)
	if not pet then return "Sin elegir" end
	local def = GameConfig.getPet(pet.id)
	if not def then return "Desconocida" end
	local traits = Rules.TraitEmoji[pet.trait]
	local stats = petStats(pet,def)
	return def.name .. (if traits then "\n"..traits else "") .. "\n"..stats
end

function UIBuilder.renderTrade(ui, state, s, send)
	local panel = ui.tradePanel
	panel:FindFirstChildOfClass("TextButton").Visible = not s
	local old = panel:FindFirstChild("Body")
	if old then old:Destroy() end
	local body = Instance.new("Frame")
	body.Name,body.BackgroundTransparency = "Body",1
	body.Size,body.Position = UDim2.fromOffset(516,310),UDim2.fromOffset(12,54)
	body.Parent = panel
	local purple,ink = Color3.fromRGB(123,71,220),Color3.fromRGB(69,40,125)
	local green,red = Color3.fromRGB(31,151,91),Color3.fromRGB(200,54,82)
	local function caption(text,x,y,w,h)
		local l = label(body,text,UDim2.fromOffset(w,h),UDim2.fromOffset(x,y))
		l.TextColor3 = ink
		return l
	end
	local function act(text,x,y,w,color,verb)
		local b = button(body,text,UDim2.fromOffset(w,48),UDim2.fromOffset(x,y),color)
		b.Activated:Connect(function() send(verb,"-",if s then s.token else "-") end)
	end
	local function listOf(parent)
		local list = Instance.new("ScrollingFrame")
		list.Size,list.Position = UDim2.fromOffset(500,258),UDim2.fromOffset(8,42)
		list.BackgroundTransparency,list.ScrollBarThickness = 1,6
		list.BorderSizePixel,list.Parent = 0,parent
		return list
	end
	if not s then
		local list = listOf(body)
		local players = game:GetService("Players")
		local y = 0
		for _,p in players:GetPlayers() do
			if p == players.LocalPlayer then continue end
			local b = button(list,"Invitar a @"..p.Name,UDim2.fromOffset(482,48),UDim2.fromOffset(4,y),purple)
			b.Activated:Connect(function() send("invite",p.Name,"-") end)
			y += 55
		end
		list.CanvasSize = UDim2.fromOffset(0,y)
		caption(if y==0 then "Esperando a otro jugador…" else "Elige a alguien del servidor",0,0,516,30)
		return
	end
	if s.saving then caption("Guardando intercambio…",20,120,476,40); return end
	act("Rechazar",48,260,200,red,"cancel")
	if not s.active then
		caption("@"..s.name,18,64,480,42)
		caption(if s.invited then "¿Quieres intercambiar mascotas?" else "Esperando respuesta…",12,126,492,32)
		if s.invited then act("Aceptar",268,260,200,green,"accept") end
		return
	end

	local selected = {}
	for _,pet in s.mine do selected[pet.uid] = true end
	local function pick()
		if body:FindFirstChild("Picker") then return end
		local layer = Instance.new("Frame")
		layer.Name,layer.Size,layer.ZIndex = "Picker",UDim2.fromScale(1,1),5
		layer.Active,layer.BorderSizePixel,layer.BackgroundColor3 = true,0,panel.BackgroundColor3
		layer.Parent = body
		local back = button(layer,"Volver",UDim2.fromOffset(104,36),UDim2.fromOffset(4,0),purple)
		back.Activated:Connect(function() layer:Destroy() end)
		local title = label(layer,"Elige una mascota",UDim2.fromOffset(376,32),UDim2.fromOffset(122,0))
		title.TextColor3 = ink
		local list = listOf(layer)
		local count = 0
		for _,pet in state.pets do
			if Rules.boundGift(pet) or selected[pet.uid] or table.find(state.equipped,pet.uid) then continue end
			local pos = UDim2.fromOffset(4+count%3*163,math.floor(count/3)*88+3)
			local b = button(list,petText(pet),UDim2.fromOffset(154,79),pos,purple)
			b.Activated:Connect(function() send("offer",pet.uid,s.token) end)
			count += 1
		end
		if count==0 then title.Text = "Sin mascotas disponibles para dar" end
		list.CanvasSize = UDim2.fromOffset(0,math.ceil(count/3)*88)
	end
	local function grid(x,title,pets,mine,ready)
		local color = if ready then green else purple
		caption(title..(if ready then " ✓" else ""),x,0,205,24).TextColor3 = color
		local frame = Instance.new("Frame")
		frame.Size,frame.Position = UDim2.fromOffset(205,195),UDim2.fromOffset(x,29)
		frame.BackgroundColor3,frame.Parent = color,body
		corner(frame,11)
		for index=1,Rules.TradeSlots do
			local pet = pets[index]
			local pos = UDim2.fromOffset(6+((index-1)%2)*99,6+math.floor((index-1)/2)*94)
			local cell = button(frame,if pet then "" else (if mine then "+" else ""),UDim2.fromOffset(94,89),pos,Color3.fromRGB(252,252,255))
			cell.TextColor3 = Color3.fromRGB(187,160,238)
			cell.AutoButtonColor,cell.Selectable = mine,mine
			if pet then
				local def = GameConfig.getPet(pet.id)
				local name = label(cell,if def then def.name else "Mascota",UDim2.fromOffset(86,36),UDim2.fromOffset(4,4))
				name.TextWrapped,name.TextColor3 = true,ink
				label(cell,Rules.TraitEmoji[pet.trait] or "",UDim2.fromOffset(88,22),UDim2.fromOffset(3,41)).TextColor3 = purple
				if def then label(cell,petStats(pet,def),UDim2.fromOffset(88,15),UDim2.fromOffset(3,68)).TextColor3 = ink end
			end
			if mine then
				cell.Activated:Connect(function()
					if pet then send("offer",pet.uid,s.token) else pick() end
				end)
			end
		end
	end
	grid(0,"Tú",s.mine,true,s.ready)
	grid(311,"@"..s.name,s.theirs,false,s.waiting)
	caption("⇄",212,60,92,78).TextColor3 = purple
	caption(("%d  por  %d"):format(#s.mine,#s.theirs),212,145,92,22)
	local n,m = #s.mine,#s.theirs
	local hint = "Toca + para añadir o una mascota para quitarla"
	if n>0 and m==0 then hint = "Regalas "..n.." sin recibir nada a cambio"
	elseif m>0 and n==0 then hint = "Recibes "..m.." sin dar nada a cambio"
	elseif n>0 then hint = ("Das %d y recibes %d"):format(n,m) end
	caption(s.warning or hint,6,230,504,23).TextColor3 = if s.warning then red else ink
	if s.ready then
		caption("Aceptaste ✓",268,262,200,42).TextColor3 = green
	elseif n+m>0 then
		act(if m==0 then "Regalar" else "Aceptar",268,260,200,green,"confirm")
	else
		caption("Oferta vacía",268,267,200,34)
	end
end

function UIBuilder.renderLeaderboard(ui, top)
	for _, c in ui.boardScroll:GetChildren() do
		if c:IsA("GuiObject") then c:Destroy() end
	end
	local caption = if top.global then "Global · Renacimientos" else "Este servidor · Renacimientos"
	if #top.rebirths == 0 then caption = "Esperando los datos de los jugadores…" end
	label(ui.boardScroll,caption,UDim2.new(1,-10,0,24),UDim2.new()).TextColor3 = PALETTE.accent
	for _, entry in (top.rebirths or {}) do
		local l = Instance.new("TextLabel")
		l.Size = UDim2.new(1, 0, 0, 26)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.Gotham
		l.TextSize = 15
		l.TextColor3 = Color3.fromRGB(255, 255, 255)
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.LayoutOrder = entry.rank
		l.Text = ("#%d  %s  —  %d"):format(entry.rank, entry.name, entry.value)
		l.Parent = ui.boardScroll
	end
end

function UIBuilder.bindShop(ui, onPrompt)
	for _, entry in ui.shopEntries do
		entry.button.MouseButton1Click:Connect(function()
			onPrompt(entry.kind, entry.key)
		end)
	end
end

return UIBuilder
