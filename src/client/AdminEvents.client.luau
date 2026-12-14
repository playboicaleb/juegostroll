local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Modules = ReplicatedStorage:WaitForChild("Modules")
local Net = require(Modules.Net)
local ownerId = require(Modules.GameConfig).EventOwnerUserId
local UI = require(script.Parent:WaitForChild("UI"))
local AudioEngine = require(script.Parent:WaitForChild("AudioEngine"))
local player = Players.LocalPlayer

local gui
local closePanel
local feedback
local accessList
local renderAccess
local currentRole
local renderMusic
local musicSongs, musicNow = {}, nil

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

local function syncAdminOverlay()
	if not gui then return end
	local blocked = player:GetAttribute("StreetMenuOpen") or player:GetAttribute("InGym")
	gui.Enabled = not blocked
	if blocked and closePanel then closePanel() end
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
	local function fitPanel()
		-- Keep the right thumb area free for farming in landscape.
		if UserInputService.TouchEnabled then
			toggle.Position = if gui.AbsoluteSize.X < 440
				then UDim2.new(1, -130, 0, 114)
				else UDim2.new(1, -270, 0, 62)
		end
		local short = gui.AbsoluteSize.Y < 400
		frame.Size = UDim2.new(0.89, 0, if short then 0.93 else 0.77, 0)
	end
	fitPanel()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitPanel)
	frame.BackgroundColor3 = Color3.fromRGB(35, 34, 51)
	frame.Visible = false
	frame.Parent = gui
	UI.corner(frame, 14)
	UI.stroke(frame, Color3.fromRGB(144, 127, 209), 2)
	local size = Instance.new("UISizeConstraint")
	size.MaxSize = Vector2.new(450, 510)
	size.Parent = frame

	local heading = UI.label({ parent = frame, text = "Cabina de La Siesta", size = UDim2.new(1, -68, 0, 30),
		position = UDim2.fromOffset(14, 10), align = Enum.TextXAlignment.Left })
	local close = UI.button({ parent = frame, text = "×", size = UDim2.fromOffset(42, 42),
		position = UDim2.new(1, -52, 0, 8) })
	local eventsTab = UI.button({ parent = frame, text = "⚡ Comandos", size = UDim2.new(0.3, 0, 0, 40),
		position = UDim2.fromOffset(14, 54), colour = Color3.fromRGB(81, 65, 116) })
	local musicTab = UI.button({ parent = frame, text = "🎵 Música", size = UDim2.new(0.3, 0, 0, 40),
		position = UDim2.new(0.35, 0, 0, 54), colour = Color3.fromRGB(58, 96, 120) })
	local accessTab
	if role == "owner" then
		accessTab = UI.button({ parent = frame, text = "🔑 Acceso", size = UDim2.new(0.3, 0, 0, 40),
			position = UDim2.new(0.67, 0, 0, 54) })
	end
	local events = Instance.new("ScrollingFrame")
	events.Size = UDim2.new(1, -28, 1, -159)
	events.Position = UDim2.fromOffset(14, 105)
	events.BackgroundTransparency = 1
	events.BorderSizePixel = 0
	events.ScrollBarThickness = 3
	events.CanvasSize = UDim2.fromOffset(0, 545)
	events.Active = true
	events.ScrollingDirection = Enum.ScrollingDirection.Y
	events.Parent = frame

	-- A fixed touch target avoids competing with vertical scrolling on phones.
	local startGym = UI.button({parent=frame,text="Iniciar Gym de St Mary",position=UDim2.fromOffset(14,5),
		size=UDim2.new(1,-78,0,44),colour=Color3.fromRGB(30,110,157)})
	events:GetPropertyChangedSignal("Visible"):Connect(function()
		startGym.Visible = events.Visible
		heading.Visible = not events.Visible
	end)
	heading.Visible = false
	startGym.Activated:Connect(function()
		local pending = "Solicitando convocatoria…"
		local status = feedback
		status.Text = pending
		Net.fireServer("AdminEvent","tournament")
		task.delay(5,function()
			if status.Parent and frame.Visible and events.Visible and status.Text==pending then
				status.Text = "Sin respuesta. Vuelve a tocar Iniciar o escribe ;gym."
			end
		end)
	end)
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
		{ id = "pig", title = "Recibir 1 cerdito", syntax = ";cerdito" },
		{ id = "pigs", title = "Llenar espacios libres", syntax = ";llenar" },
		{ id = "gym", title = "Probar con NPC", syntax = ";npc" },
		{ id = "quad", title = "⚡ Bombo ×4", syntax = ";cuadruple" },
		{ id = "boost", title = "⚡ Doble Bombo", syntax = ";doble" },
		{ id = "boss", title = "🥁 Llamar a El Bombo", syntax = ";bombo" },
		{ id = "crab", title = "🦀 Crab Rage", syntax = ";crab" },
		{ id = "pipe", title = "☄️ Pipe Cruz", syntax = ";pipe" },
		{ id = "tauro", title = "🐺 Chacales de Tauro", syntax = ";tauro" },
		{ id = "tacos", title = "🌮 Lluvia de tacos", syntax = ";tacos" },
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

	-- ---------------------------------------------------- 🎵 Música (playlist for all servers)
	local music = Instance.new("ScrollingFrame")
	music.ScrollingDirection = Enum.ScrollingDirection.Y
	music.Active = true
	music.ScrollingEnabled = true
	music.ClipsDescendants = true
	music.ScrollBarThickness = 8
	music.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
	music.BorderSizePixel = 0
	music.Size = events.Size
	music.Position = events.Position
	music.BackgroundTransparency = 1
	music.Visible = false
	music.Parent = frame

	-- Keep touch navigation outside the moving canvas, even on short screens.
	local up = UI.button({ parent = frame, text = "▲", size = UDim2.fromOffset(44, 44),
		position = UDim2.new(1, -108, 1, -48) })
	local down = UI.button({ parent = frame, text = "▼", size = UDim2.fromOffset(44, 44),
		position = UDim2.new(1, -58, 1, -48) })
	local function updateArrows()
		local needed = music.Visible and music.AbsoluteCanvasSize.Y > music.AbsoluteWindowSize.Y
		up.Visible = needed
		down.Visible = needed
		feedback.Size = UDim2.new(1, if needed then -130 else -28, 0, 44)
	end
	for _, property in { "Visible", "AbsoluteCanvasSize", "AbsoluteWindowSize" } do
		music:GetPropertyChangedSignal(property):Connect(updateArrows)
	end
	updateArrows()
	local function stepMusic(direction)
		local limit = math.max(0, music.AbsoluteCanvasSize.Y - music.AbsoluteWindowSize.Y)
		local y = math.clamp(music.CanvasPosition.Y + direction * 49, 0, limit)
		music.CanvasPosition = Vector2.new(0, y)
	end
	up.Activated:Connect(function() stepMusic(-1) end)
	down.Activated:Connect(function() stepMusic(1) end)

	local add = UI.button({ parent = music, text = "+ Añadir", size = UDim2.new(0.27, 0, 0, 44),
		position = UDim2.fromOffset(0, 0), colour = Color3.fromRGB(62, 120, 103) })
	local stop = UI.button({ parent = music, text = "⏹ Parar", position = UDim2.new(0.29, 0, 0, 0),
		size = UDim2.new(0.23, 0, 0, 44), colour = Color3.fromRGB(120, 66, 85) })
	stop.Activated:Connect(function() Net.fireServer("MusicAction", "stop") end)
	local nowLabel = UI.label({ parent = music, text = "Nada sonando", size = UDim2.new(0.46, -6, 0, 44),
		position = UDim2.new(0.54, 0, 0, 0), align = Enum.TextXAlignment.Left, scaled = false, textSize = 14 })
	nowLabel.RichText = false
	nowLabel.TextWrapped = true
	nowLabel.TextTruncate = Enum.TextTruncate.AtEnd

	local songs = Instance.new("Frame")
	songs.Position = UDim2.fromOffset(0, 50)
	songs.BackgroundTransparency = 1
	songs.Parent = music
	local form = Instance.new("Frame")
	form.Size = UDim2.new(1, -6, 0, 94)
	form.Position = UDim2.fromOffset(0, 50)
	form.BackgroundTransparency = 1
	form.Parent = music
	local songId = inputBox(form, "ID o enlace de audio de Roblox", 1, UDim2.fromOffset(0, 0))
	local songName = inputBox(form, "Nombre opcional", 0.64, UDim2.fromOffset(0, 50))
	local save = UI.button({ parent = form, text = "Guardar", position = UDim2.new(0.66, 0, 0, 50),
		size = UDim2.new(0.34, 0, 0, 44), colour = Color3.fromRGB(62, 120, 103) })

	local function resizeMusic()
		local height = math.max(1, #musicSongs) * 49
		songs.Size = UDim2.new(1, 0, 0, height)
		music.CanvasSize = UDim2.fromOffset(0, 50 + (if form.Visible then 100 else height))
	end
	local function showForm(editing)
		form.Visible = editing
		songs.Visible = not editing
		add.Text = if editing then "‹ Lista" else "+ Añadir"
		if not editing then
			songId:ReleaseFocus()
			songName:ReleaseFocus()
		end
		resizeMusic()
		music.CanvasPosition = Vector2.zero
	end
	add.Activated:Connect(function()
		showForm(not form.Visible)
		feedback.Text = if form.Visible then "Pega el ID del audio y pulsa Guardar." else "Pulsa ▶ para reproducir."
	end)
	save.Activated:Connect(function()
		songId:ReleaseFocus()
		songName:ReleaseFocus()
		local raw = songId.Text:lower()
		local id = raw:match("^%s*(%d+)%s*$") or raw:match("rbxassetid://(%d+)")
			or raw:match("/asset/(%d+)") or raw:match("/library/(%d+)") or raw:match("[?&]id=(%d+)")
		if not id or #id > 16 or not tonumber(id) or tonumber(id) < 1 then
			feedback.Text = "Usa un ID de audio de Roblox o vuelve a Lista para escuchar."
			return
		end
		local name = songName.Text:match("^%s*(.-)%s*$")
		Net.fireServer("MusicAction", "add", id, if name ~= "" then name:sub(1, 40) else nil)
		showForm(false)
		feedback.Text = "Guardando…"
	end)
	local songLayout = Instance.new("UIListLayout")
	songLayout.SortOrder = Enum.SortOrder.LayoutOrder
	songLayout.Padding = UDim.new(0, 5)
	songLayout.Parent = songs
	renderMusic = function()
		resizeMusic()
		nowLabel.Text = if musicNow then ("🎵 %s · puesta por %s"):format(musicNow.name, musicNow.by) else "Nada sonando"
		for _, row in songs:GetChildren() do if row:IsA("Frame") then row:Destroy() end end
		for index, song in musicSongs do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -5, 0, 44)
			row.BackgroundColor3 = if musicNow and musicNow.id == song.id then Color3.fromRGB(52, 84, 70) else Color3.fromRGB(47, 45, 68)
			row.LayoutOrder = if song.pinned then 0 else index
			row.Parent = songs
			UI.corner(row, 8)
			local label = UI.label({ parent = row, text = ("%s  ·  %d  ·  %s"):format(song.name, song.id, song.by or "?"),
				size = UDim2.new(0.6, -8, 1, 0), position = UDim2.fromOffset(8, 0), align = Enum.TextXAlignment.Left,
				scaled = false, textSize = 14 })
			label.RichText = false
			label.TextTruncate = Enum.TextTruncate.AtEnd
			local play = UI.button({ parent = row, text = "▶", size = UDim2.new(0.18, 0, 1, 0),
				position = UDim2.new(0.61, 0, 0, 0), colour = Color3.fromRGB(62, 120, 103) })
			play.Activated:Connect(function() Net.fireServer("MusicAction", "play", tostring(song.id)) end)
			if song.pinned then
				UI.label({parent = row, text = "🔒 Fija", size = UDim2.new(.18,0,1,0),
					position = UDim2.new(.81,0,0,0), scaled = false, textSize = 14})
				continue
			end
			local remove = UI.button({ parent = row, text = "🗑", size = UDim2.new(0.18, 0, 1, 0),
				position = UDim2.new(0.81, 0, 0, 0), colour = Color3.fromRGB(120, 66, 85) })
			remove.Activated:Connect(function() Net.fireServer("MusicAction", "remove", tostring(song.id)) end)
		end
		if #musicSongs == 0 then
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -5, 0, 42)
			row.BackgroundTransparency = 1
			row.Parent = songs
			UI.label({ parent = row, text = "Pulsa + Añadir para guardar tu primera canción.", size = UDim2.fromScale(1, 1) })
		end
	end
	musicTab.Activated:Connect(function()
		events.Visible = false
		music.Visible = true
		if access then access.Visible = false end
		showForm(false)
		feedback.Text = "Pulsa ▶ para reproducir en todos los servidores."
		renderMusic()
		Net.fireServer("MusicRequest")
	end)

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
				row.Size = UDim2.new(1, -5, 0, 44)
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
			music.Visible = false
			access.Visible = true
			feedback.Text = "Solo Calepi19 administra la lista."
			if accessList then renderAccess(accessList) end
			Net.fireServer("AdminAccess", "list", "")
		end)
	end
	eventsTab.Activated:Connect(function()
		events.Visible = true
		music.Visible = false
		if access then access.Visible = false end
		feedback.Text = "Los eventos y avisos se envían a este servidor."
	end)

	local function setVisible(value)
		frame.Visible = value
		if UserInputService.TouchEnabled then toggle.Visible = not value end
		if not value then
			command:ReleaseFocus()
			showForm(false)
		end
		if string.match(UserInputService:GetLastInputType().Name, "^Gamepad") then
			GuiService.SelectedObject = if value then eventsTab else nil
		end
	end
	closePanel = function() if frame.Visible then setVisible(false) end end
	toggle.Activated:Connect(function() setVisible(not frame.Visible) end)
	close.Activated:Connect(closePanel)
	ContextActionService:BindActionAtPriority("ToggleStreetAdmin", function(_, inputState)
		if not gui.Enabled or UserInputService:GetFocusedTextBox() then return Enum.ContextActionResult.Pass end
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
		gui, feedback, accessList, renderAccess, closePanel, renderMusic = nil, nil, nil, nil, nil, nil
		ContextActionService:UnbindAction("ToggleStreetAdmin")
	end
	if role == "owner" or role == "admin" then
		mount(role)
		syncAdminOverlay()
	end
end

player:GetAttributeChangedSignal("StreetAdminRole"):Connect(updateRole)
updateRole()
player:GetAttributeChangedSignal("InGym"):Connect(syncAdminOverlay)
player:GetAttributeChangedSignal("StreetMenuOpen"):Connect(syncAdminOverlay)
Net.onClient("GymState",function(kind)
	if kind=="invite" and closePanel then closePanel() end
end)
Net.onClient("AdminFeedback", function(message)
	if feedback then feedback.Text = message end
end)
Net.onClient("AdminAccessList", function(users)
	if currentRole ~= "owner" then return end
	accessList = users
	if renderAccess then renderAccess(users) end
end)

Net.onClient("MusicList", function(songs, now)
	musicSongs = songs or {}
	musicNow = now
	if renderMusic then renderMusic() end
end)
-- Everyone (not only admins) hears the playlist.
Net.onClient("MusicNow", function(now)
	musicNow = now
	if now then
		AudioEngine.playMusic(now.id, now.at, function()
			if currentRole ~= "owner" and currentRole ~= "admin" then return end
			local text = ("No suena \"%s\" (%d): Roblox no cargó ese audio. Suele pasar si es privado; usa uno público (Toolbox → Audio)."):format(tostring(now.name), now.id)
			if feedback then feedback.Text = text end
			pcall(function()
				game:GetService("StarterGui"):SetCore("SendNotification", { Title = "🎵 Música", Text = text, Duration = 8 })
			end)
		end)
	else
		AudioEngine.stopMusic()
	end
	if renderMusic then renderMusic() end
end)
