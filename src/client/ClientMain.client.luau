--!strict
--[[
	ClientMain — a *LocalScript* in StarterPlayer/StarterPlayerScripts

	Client responsibilities ONLY:
	  * draw the UI
	  * batch taps and send a count
	  * predict the goo counter locally so the number feels instant,
	    then reconcile with the server's authoritative value 4x a second

	The client stores no truth. If an exploiter edits these numbers, their
	screen lies to them and nothing else changes.
]]

local Players = game:GetService("Players")
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local Modules = ReplicatedStorage:WaitForChild("Modules")

local GameConfig = require(Modules.GameConfig)
local Format = require(Modules.Format)
local Net = require(Modules.Net)
local Theme = require(Modules.Theme)
local UI = require(script.Parent:WaitForChild("UI"))
local AudioEngine = require(script.Parent:WaitForChild("AudioEngine"))
local UIBuilder = require(script.Parent:WaitForChild("UIBuilder"))

AudioEngine.init()

-- ============================================================ local state
local state = {
	goo = 0, crystals = 0, rebirths = 0, zone = 1,
	clickPower = 1, autoIncome = 0, mult = 1,
	rank = 0, pets = {}, equipped = {}, passes = {},
}

local displayedGoo = 0 -- smoothed for the counter animation
local pendingClicks = 0

local ui = UIBuilder.build(player)
local shopActions = {} -- filled in below (combine pets)
local dagamaraShop, openDagamaraShop, refreshDagamaraShop = require(script.Parent:WaitForChild("DagamaraShop")).new(ui.gui, Net, Format, player, state, shopActions)

-- The admin overlay is a separate ScreenGui above the catalog.
local function syncMenuVisibility()
	local opened = dagamaraShop.Visible
	for _, panel in ui.panels do
		if panel.Visible then opened = true break end
	end
	player:SetAttribute("StreetMenuOpen", opened)
	ui.vatButton.Visible = not opened
	ui.nav.Visible = not dagamaraShop.Visible
end
dagamaraShop:GetPropertyChangedSignal("Visible"):Connect(syncMenuVisibility)
for _, panel in ui.panels do
	panel:GetPropertyChangedSignal("Visible"):Connect(syncMenuVisibility)
end
syncMenuVisibility()

local nearbyShop: ProximityPrompt?
local openShop = Instance.new("TextButton")
openShop.Name = "Abrir catálogo"
openShop.Text = "🛒 Ver catálogo"
openShop.Font = Enum.Font.GothamBold
openShop.TextColor3 = Color3.new(1, 1, 1)
openShop.TextSize = 17
openShop.Size = UDim2.fromOffset(168, 45)
openShop.Position = UDim2.new(0.5, 0, 1, -82)
openShop.AnchorPoint = Vector2.new(0.5, 0.5)
openShop.BackgroundColor3 = Color3.fromRGB(75, 56, 111)
openShop.Visible = false
openShop.Parent = ui.gui
UI.corner(openShop)
local function openFromPrompt(shopPrompt: ProximityPrompt?)
	local title = shopPrompt and shopPrompt:GetAttribute("DagamaraShop")
	if typeof(title) == "string" then
		for _, panel in ui.panels do panel.Visible = false end
		openDagamaraShop(title)
	end
end
local function refreshShopButton()
	openShop.Visible = nearbyShop ~= nil and not player:GetAttribute("StreetMenuOpen")
	if openShop.Visible then
		ContextActionService:BindActionAtPriority("OpenDagamaraCatalog", function(_, inputState)
			if inputState == Enum.UserInputState.Begin then openFromPrompt(nearbyShop) end
			return Enum.ContextActionResult.Pass
		end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonX)
	else
		ContextActionService:UnbindAction("OpenDagamaraCatalog")
	end
end
ProximityPromptService.PromptShown:Connect(function(shopPrompt)
	if typeof(shopPrompt:GetAttribute("DagamaraShop")) == "string" then
		nearbyShop = shopPrompt
		refreshShopButton()
	end
end)
ProximityPromptService.PromptHidden:Connect(function(shopPrompt)
	if nearbyShop == shopPrompt then
		nearbyShop = nil
		refreshShopButton()
	end
end)
openShop.Activated:Connect(function() openFromPrompt(nearbyShop) end)
ProximityPromptService.PromptTriggered:Connect(function(shopPrompt, who)
	if (not who or who == player) and not dagamaraShop.Visible then openFromPrompt(shopPrompt) end
end)
player:GetAttributeChangedSignal("StreetMenuOpen"):Connect(refreshShopButton)

-- ============================================================ helpers
local function refreshTopBar()
	ui.gooLabel.Text = Format.number(displayedGoo) .. " " .. GameConfig.CurrencyName
	ui.crystalLabel.Text = Format.number(state.crystals) .. " 💎"
	ui.rateLabel.Text = ("+%s/s  •  x%.1f"):format(Format.number(state.autoIncome), state.mult)
end

local function refreshRanks()
	local currentLevel = GameConfig.streetRankLevel(state.rank)
	local currentRank = GameConfig.StreetRanks[state.rank]
	ui.rankSummary.Text = ("%s  ·  %d/%d rangos"):format(
		if currentRank then currentRank.name else "Sin rango", currentLevel, #GameConfig.StreetRankOrder)
	for level, id in GameConfig.StreetRankOrder do
		local row = ui.rankRows[id]
		local def = GameConfig.StreetRanks[id]
		local nextRank = level == currentLevel + 1
		local affordable = nextRank and state.rebirths >= def.rebirths and state.goo >= def.cost
		row.button.Text = if level == currentLevel then "Actual" elseif level < currentLevel then "Superado"
			elseif not nextRank then "Bloqueado" elseif state.rebirths < def.rebirths then ("%d renacim."):format(def.rebirths)
			else Format.number(def.cost) .. " Bombo"
		row.frame.BackgroundColor3 = if level == currentLevel then Color3.fromRGB(39, 70, 60)
			elseif nextRank then Color3.fromRGB(44, 43, 75) else Color3.fromRGB(24, 18, 40)
		row.button.BackgroundColor3 = if affordable then Color3.fromRGB(48, 144, 100) else Color3.fromRGB(82, 76, 97)
		row.button.AutoButtonColor = affordable
		row.button.Active = affordable
	end
	local cost = GameConfig.rebirthCost(state.rebirths)
	ui.rebirthButton.Text = ("Renacer · %s Bombo"):format(Format.number(cost))
	ui.rebirthButton.BackgroundColor3 = if state.goo >= cost then Color3.fromRGB(200, 113, 46) else Color3.fromRGB(90, 90, 100)
end

player:GetAttributeChangedSignal("ShopRank"):Connect(function()
	state.rank = player:GetAttribute("ShopRank") or 0
	refreshRanks()
end)
state.rank = player:GetAttribute("ShopRank") or 0
refreshRanks()

-- Equipped pets follow their owner. Our own come from `state`; other
-- players' come from their "EquippedPets" attribute (JSON, set by PetService),
-- so everyone sees everyone's pets.
local HttpService = game:GetService("HttpService")
local petTemplates = ReplicatedStorage:FindFirstChild("PetModels")
local followersOf: { [Player]: { Model } } = {}

local function makeFollower(owned): Model?
	local template = petTemplates and petTemplates:FindFirstChild(owned.id)
	if not template or not template:IsA("Model") then return nil end
	local follower = template:Clone()
	local stage = tonumber(owned.stage)
	if stage and stage > 0 then
		follower:ScaleTo(follower:GetScale() * (1 + .12 * stage))
		local glow = Instance.new("Highlight")
		glow.FillTransparency = .84
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.OutlineColor = if stage == 1 then Color3.fromRGB(74,223,255) else Color3.fromRGB(255,192,56)
		glow.FillColor = glow.OutlineColor
		glow.Parent = follower
	end
	local def = GameConfig.getPet(owned.id)
	if def then
		local traits = require(Modules.SiestaRules).TraitEmoji[owned.trait]
		local _, size = follower:GetBoundingBox()
		local tag = Instance.new("BillboardGui")
		tag.Name = "PetName"
		tag.Size = UDim2.fromScale(5, if traits then 1.65 else .85)
		tag.StudsOffsetWorldSpace = Vector3.new(0, size.Y / 2 + (if traits then 1.1 else .7), 0)
		tag.MaxDistance,tag.LightInfluence = 50,0
		tag.Adornee = follower:FindFirstChildWhichIsA("BasePart",true)
		tag.Parent = follower
		local function line(text,y,height)
			local l = Instance.new("TextLabel")
			l.Size,l.Position = UDim2.fromScale(1,height),UDim2.fromScale(0,y)
			l.BackgroundTransparency,l.TextStrokeTransparency = 1,.15
			l.TextColor3,l.Font = Color3.new(1,1,1),Enum.Font.GothamBold
			l.Text,l.TextScaled,l.Parent = text,true,tag
		end
		line(def.name,0,if traits then .5 else 1)
		if traits then line(traits,.52,.48) end
	end
	return follower
end

local function setFollowers(owner: Player, list)
	for _, model in followersOf[owner] or {} do model:Destroy() end
	local models = {}
	for _, owned in list do
		local follower = makeFollower(owned)
		if follower then table.insert(models, follower) end
	end
	followersOf[owner] = models
end

local function refreshFollowers()
	local list = {}
	for _, uid in state.equipped do
		for _, owned in state.pets do
			if owned.uid == uid then table.insert(list, owned) break end
		end
	end
	setFollowers(player, list)
end

local function refreshOther(other: Player)
	if other == player then return end
	local ok, list = pcall(HttpService.JSONDecode, HttpService, other:GetAttribute("EquippedPets") or "[]")
	setFollowers(other, if ok and typeof(list) == "table" then list else {})
end
local function watchPlayer(other: Player)
	if other == player then return end
	other:GetAttributeChangedSignal("EquippedPets"):Connect(function() refreshOther(other) end)
	refreshOther(other)
end
for _, other in Players:GetPlayers() do watchPlayer(other) end
Players.PlayerAdded:Connect(watchPlayer)
Players.PlayerRemoving:Connect(function(other)
	for _, model in followersOf[other] or {} do model:Destroy() end
	followersOf[other] = nil
end)

local function refreshAllFollowers()
	refreshFollowers()
	for _, other in Players:GetPlayers() do refreshOther(other) end
end
if petTemplates then petTemplates.ChildAdded:Connect(refreshAllFollowers) end
ReplicatedStorage.ChildAdded:Connect(function(child)
	if child.Name == "PetModels" and not petTemplates then
		petTemplates = child
		child.ChildAdded:Connect(refreshAllFollowers)
		refreshAllFollowers()
	end
end)
RunService.RenderStepped:Connect(function(dt)
	local time = os.clock()
	for owner, followers in followersOf do
		local root = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then continue end
		for index, pet in followers do
			local side = (index - (#followers + 1) / 2) * 2.8
			local target = root.CFrame * CFrame.new(side, 0.25 + math.sin(time * 4 + index) * 0.34, 4.4)
			if not pet.Parent or (pet:GetPivot().Position - target.Position).Magnitude > 32 then
				pet:PivotTo(target)
				pet.Parent = workspace
			else
				pet:PivotTo(pet:GetPivot():Lerp(target, 1 - math.exp(-9 * dt)))
			end
		end
	end
end)

local trade, petMode, selected
local function renderTrade()
	if ui.tradePanel.Visible then
		UIBuilder.renderTrade(ui,state,trade,function(...)
			Net.fireServer("PetAction",...)
		end)
	end
end
ui.tradePanel:GetPropertyChangedSignal("Visible"):Connect(renderTrade)
Players.PlayerAdded:Connect(renderTrade)
Players.PlayerRemoving:Connect(function() task.defer(renderTrade) end)
Net.onClient("TradeState",function(s)
	trade = s
	if s then
		for _,panel in ui.panels do panel.Visible = panel == ui.tradePanel end
	else
		ui.tradePanel.Visible = false
	end
	ui.tradeButton.Text = if s then "🔄 !" else "🔄"
	renderTrade()
end)

-- Pet panel modes: nil (tap = equip), "evolve" (3 → 1) or "discard".
-- Evolve: tap one pet, then "Confirmar". Discard: tap as many pets as you
-- want (tap again to unmark), "Todas" marks every unequipped one, then "Borrar N".
local refreshPets
local Rules = require(Modules.SiestaRules)
local marked: { [string]: boolean } = {}

local function markedList()
	local list = {}
	for _, owned in state.pets do
		if marked[owned.uid] and Rules.find(state, owned.uid) then table.insert(list, owned.uid) end
	end
	return list
end

local function updateDiscardButtons()
	local count = #markedList()
	ui.discard.Text = if count == 0 then "Cancelar" else ("Borrar %d"):format(count)
	ui.evolve.Text = "Todas"
	ui.petHint.Text = if count == 0 then "Toca las que quieres descartar"
		else ("%d marcadas · toca Borrar"):format(count)
end

local function onPetTapped(uid)
	if not petMode then
		Net.fireServer("EquipPet", uid)
		return
	end
	for _,owned in state.pets do
		if owned.uid == uid and Rules.boundGift(owned) then
			UIBuilder.toast(ui,"Esta mascota está protegida.")
			return
		end
	end
	local pet = Rules.find(state,uid)
	if not pet then UIBuilder.toast(ui,"Desequípala primero."); return end
	local def = GameConfig.getPet(pet.id)
	if not def then return end
	if petMode == "evolve" then
		if (pet.stage or 0) >= 2 then UIBuilder.toast(ui,"Nivel máximo."); return end
		selected = uid
		refreshPets()
		ui.petHint.Text = def.name.." · 3 → 1 · Nv. "..((pet.stage or 0)+2)
		ui.evolve.Text = "Confirmar"
	else
		marked[uid] = if marked[uid] then nil else true
		refreshPets()
		updateDiscardButtons()
	end
end

refreshPets = function()
	renderTrade()
	if petMode == "discard" then
		UIBuilder.renderPets(ui, state.pets, state.equipped, onPetTapped, marked, "✖ BORRAR")
	else
		UIBuilder.renderPets(ui, state.pets, state.equipped, onPetTapped, if selected then { [selected] = true } else nil)
	end
	refreshFollowers()
end

local function resetPetMode()
	petMode, selected = nil,nil
	table.clear(marked)
	ui.evolve.Text = "Evolucionar"
	ui.discard.Text = "Descartar"
	refreshPets()
end
local function startEvolve()
	if petMode == "evolve" then
		if selected then Net.fireServer("PetAction","evolve",selected,"-") end
		resetPetMode()
		return
	end
	resetPetMode()
	petMode = "evolve"
	ui.evolve.Text = "Cancelar"
	ui.petHint.Text = "Elige 3 iguales sin equipar · Toca una"
end
ui.panels.Mascotas:GetPropertyChangedSignal("Visible"):Connect(function()
	if not ui.panels.Mascotas.Visible then resetPetMode() end
end)
ui.evolve.Activated:Connect(function()
	if petMode ~= "discard" then startEvolve(); return end
	-- "Todas": mark every unequipped pet, or unmark all if they already are.
	local free = {}
	for _, owned in state.pets do
		if Rules.find(state, owned.uid) then table.insert(free, owned.uid) end
	end
	local all = #free > 0 and #markedList() == #free
	table.clear(marked)
	if not all then
		for _, uid in free do marked[uid] = true end
	end
	refreshPets()
	updateDiscardButtons()
end)
ui.discard.Activated:Connect(function()
	if petMode ~= "discard" then
		resetPetMode()
		petMode = "discard"
		refreshPets()
		updateDiscardButtons()
		return
	end
	local list = markedList()
	if #list > 0 then Net.fireServer("DiscardPets", list) end
	resetPetMode()
end)
Net.onClient("PetInventory",function(pets,equipped)
	state.pets,state.equipped = pets,equipped
	resetPetMode()
	AudioEngine.playPurchase()
end)

-- Dagamara of the pet shop ("Cajas de mascotas") has a "Combinar mascotas"
-- row: it opens the Mascotas panel straight in "Evolucionar" mode.
shopActions.combine = function()
	for _, panel in ui.panels do panel.Visible = false end
	ui.panels.Mascotas.Visible = true
	if petMode ~= "evolve" then startEvolve() end
	ui.petHint.Text = "Dagamara: elige 3 iguales sin equipar"
end

-- ============================================================ tap handling
-- Every tap is instant on screen; we send the COUNT every 0.2s. One remote call
-- per fifth of a second instead of one per tap = ~10x less network churn.
player:GetAttributeChangedSignal("InGym"):Connect(function()
	ui.gui.Enabled = not player:GetAttribute("InGym")
end)
local function onTap()
	if player:GetAttribute("InGym") then return end
	pendingClicks += 1
	displayedGoo += state.clickPower
	refreshTopBar()
	UIBuilder.popText(ui, "+" .. Format.number(state.clickPower))
	AudioEngine.playTap()
	-- squash-and-stretch feedback: cheap, and it makes the tap feel good
	local t = TweenService:Create(ui.vatButton, TweenInfo.new(0.08), { Size = ui.vatSizeDown })
	t:Play()
	t.Completed:Once(function()
		TweenService:Create(ui.vatButton, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = ui.vatSizeUp }):Play()
	end)
end

ui.vatButton.MouseButton1Down:Connect(function()
	if not dagamaraShop.Visible then onTap() end
end)
UserInputService.TouchTapInWorld:Connect(function(_, processed)
	if not processed and not player:GetAttribute("StreetMenuOpen") and not GuiService.MenuIsOpen then
		onTap()
	end
end)

-- Leave the default jump controls to Roblox.
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or dagamaraShop.Visible then return end
	local character = player.Character
	local armed = character and character:FindFirstChildOfClass("Tool")
	if input.KeyCode == Enum.KeyCode.Q and not armed then onTap() end
end)

-- Pass R2 through so the equipped Tool can still attack on the same press.
ContextActionService:BindActionAtPriority("FarmBomboWithR2", function(_, inputState)
	if inputState == Enum.UserInputState.Begin and not player:GetAttribute("StreetMenuOpen") and not GuiService.MenuIsOpen then
		onTap()
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonR2)

task.spawn(function()
	while true do
		task.wait(GameConfig.ClickBatchWindow)
		if pendingClicks > 0 then
			Net.fireServer("Click", pendingClicks)
			pendingClicks = 0
		end
	end
end)

-- ============================================================ buttons
for _, id in GameConfig.StreetRankOrder do
	ui.rankRows[id].button.Activated:Connect(function()
		local rank = GameConfig.StreetRanks[id]
		if id == GameConfig.nextStreetRank(state.rank) and state.rebirths >= rank.rebirths and state.goo >= rank.cost then
			Net.fireServer("BuyRank", id)
		end
	end)
end

local function refreshSchool()
	local role = player:GetAttribute("StreetAdminRole")
	local allowed = role == "owner" or role == "admin" or player.UserId == GameConfig.EventOwnerUserId
	local b = ui.mapButtons.stmary
	b.Text = if allowed then "TP · St Mary (prueba)" else "St Mary\nPRÓXIMAMENTE"
	b.AutoButtonColor = allowed
	b.Active = allowed
	b.Selectable = allowed
	b.BackgroundColor3 = if allowed then Color3.fromRGB(48,144,100) else Color3.fromRGB(82,76,97)
end
player:GetAttributeChangedSignal("StreetAdminRole"):Connect(refreshSchool)
refreshSchool()

-- Arrival only. Restore normal camera immediately on movement or after 3 seconds.
Net.onClient("SchoolView",function(pos)
	local camera = workspace.CurrentCamera
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not camera or not hum or camera.CameraType ~= Enum.CameraType.Custom then return end
	local original = camera.FieldOfView
	local eye = pos + Vector3.new(-1.3,1.35,0)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = 76
	camera.CFrame = CFrame.lookAt(eye,eye+Vector3.new(-100,-5,-5))
	local start = os.clock()
	repeat RunService.RenderStepped:Wait()
	until hum.MoveDirection.Magnitude > .05 or os.clock()-start > 3 or player.Character ~= char
	if camera.CameraType == Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = original
	end
end)

for id, b in ui.mapButtons do
	b.Activated:Connect(function()
		if not b.Active then return end
		Net.fireServer("TravelMap", id)
		ui.panels.Mapas.Visible = false
	end)
end

ui.rebirthButton.Activated:Connect(function()
	Net.fireServer("Rebirth")
end)

ui.dailyButton.Activated:Connect(function()
	Net.fireServer("ClaimDaily")
end)

ui.codeSubmit.MouseButton1Click:Connect(function()
	local code = ui.codeBox.Text
	if #code > 0 then
		Net.fireServer("RedeemCode", code)
	end
end)

Net.onClient("CodeResult", function(ok, message)
	ui.codeStatus.Text = message
	ui.codeStatus.TextColor3 = ok and Color3.fromRGB(120, 255, 120) or Color3.fromRGB(255, 110, 110)
	if ok then
		ui.codeBox.Text = ""
		UIBuilder.bigBanner(ui, message)
	end
end)

UIBuilder.bindShop(ui, function(kind, key)
	Net.fireServer("PromptPurchase", kind, key)
end)

-- ============================================================ server events
Net.onClient("SettingsUpdate", function(s)
	state.settings = s
	UI.applySettings(s)
	AudioEngine.applySettings(s)
end)

Net.onClient("AchievementUnlocked", function(a)
	UIBuilder.bigBanner(ui, ("%s unlocked!  +%s 💎"):format(a.name, Format.number(a.crystals)))
	AudioEngine.playReward()
end)

Net.onClient("InitialData", function(data)
	for k, v in data do state[k] = v end
	if data.leaderboard then UIBuilder.renderLeaderboard(ui, data.leaderboard) end
	if data.settings then
		UI.applySettings(data.settings)
		AudioEngine.applySettings(data.settings)
	end
	displayedGoo = data.goo
	refreshTopBar(); refreshRanks(); refreshPets()
	ui.dailyButton.Visible = data.daily ~= nil and data.daily.canClaim
	if data.daily and not data.daily.canClaim then
		task.delay(data.daily.nextIn+1,function() ui.dailyButton.Visible = true end)
	end
	if ui.dailyButton.Visible then
		UIBuilder.pulse(ui.dailyButton)
	end
	if data.isPremium then
		UIBuilder.toast(ui, ("Bono Premium: %.2fx %s"):format(GameConfig.PremiumMultiplier, GameConfig.CurrencyName))
	end
end)

Net.onClient("StateSync", function(s)
	state.goo = s.goo
	state.crystals = s.crystals
	state.rebirths = s.rebirths
	refreshDagamaraShop()
	state.zone = s.zone
	state.clickPower = s.clickPower
	state.autoIncome = s.autoIncome
	state.mult = s.mult
	-- Reconcile: if prediction drifted more than 2%, snap back to the server.
	if math.abs(displayedGoo - s.goo) > math.max(10, s.goo * 0.02) then
		displayedGoo = s.goo
	end
	refreshRanks()
end)

Net.onClient("RankBought", function(id, balance)
	state.rank = id
	state.goo = balance
	displayedGoo = balance
	refreshRanks(); refreshTopBar(); refreshDagamaraShop()
	UIBuilder.toast(ui, "Nuevo rango · " .. GameConfig.StreetRanks[id].name)
	AudioEngine.playPurchase()
end)

Net.onClient("Rebirthed", function(rebirths, crystals)
	state.rebirths = rebirths
	state.rank = 0
	state.goo = 0
	displayedGoo = 0
	refreshRanks(); refreshTopBar()
	UIBuilder.bigBanner(ui, ("REBIRTH %d!  +%s 💎"):format(rebirths, Format.number(crystals)))
end)

Net.onClient("HatchResult", function(results)
	for _, owned in results do
		table.insert(state.pets, owned)
	end
	refreshPets()
	refreshDagamaraShop()
	UIBuilder.hatchReveal(ui, results, AudioEngine.playHatch)
end)

Net.onClient("EquipUpdate", function(equipped)
	state.equipped = equipped
	refreshPets()
end)

Net.onClient("OfflineEarnings", function(amount, seconds)
	UIBuilder.offlinePopup(ui, amount, seconds)
end)

Net.onClient("ZoneUnlocked", function(zoneId)
	local z = GameConfig.Zones[zoneId]
	if z then UIBuilder.bigBanner(ui, ("UNLOCKED: %s (x%.1f)"):format(z.name, z.incomeMult)) end
end)

Net.onClient("DailyClaimed", function(day, reward, nextIn)
	ui.dailyButton.Visible = false
	task.delay(nextIn+1,function() ui.dailyButton.Visible = true end)
	UIBuilder.bigBanner(ui, ("Día %d reclamado! +%s 💎"):format(day, Format.number(reward.crystals)))
end)

Net.onClient("Announce", function(msg,priority)
	UIBuilder.announce(ui, msg,priority)
end)

local raid = Instance.new("TextLabel")
raid.AnchorPoint = Vector2.new(1,0)
raid.Position = UDim2.new(1,-12,0,84)
raid.Size = UDim2.fromOffset(218,30)
raid.Font = Enum.Font.GothamBold
raid.TextScaled = true
raid.TextColor3 = Color3.fromRGB(255,199,95)
raid.BackgroundColor3 = Color3.fromRGB(48,26,49)
raid.Visible = false
raid.Parent = ui.gui
Instance.new("UICorner",raid)
task.spawn(function()
	while raid.Parent do
		local now = workspace:GetServerTimeNow()
		local timers = {}
		for _,event in {{"CrabEventUntil","🦀 Crab"},{if player.Character and player.Character:GetAttribute("StMary") then "SchoolTauroUntil" else "TauroUntil","Tauro"}} do
			local left = math.ceil((workspace:GetAttribute(event[1]) or 0)-now)
			if left>0 then table.insert(timers,event[2].." "..left.." s") end
		end
		raid.Visible = #timers > 0 and not ui.priority and not player:GetAttribute("StreetMenuOpen")
		raid.Text = table.concat(timers,"  ·  ")
		task.wait(.5)
	end
end)

Net.onClient("Impact",function(root,damage)
	AudioEngine.play("purchase",1.45,.5)
	if not root or not root.Parent then return end
	local badge = Instance.new("BillboardGui")
	badge.Size = UDim2.fromOffset(90,34)
	badge.StudsOffsetWorldSpace = Vector3.new(1.6,2,0)
	badge.Adornee = root
	badge.Parent = player.PlayerGui
	local number = Instance.new("TextLabel")
	number.BackgroundTransparency = 1
	number.Size = UDim2.fromScale(1,1)
	number.TextScaled = true
	number.Font = Enum.Font.GothamBlack
	number.TextColor3 = Color3.fromRGB(255,202,85)
	number.TextStrokeTransparency = .2
	number.Text = "−"..damage
	number.Parent = badge
	if not (state.settings and state.settings.reducedMotion) then
		TweenService:Create(badge,TweenInfo.new(.46),{StudsOffsetWorldSpace=Vector3.new(1.6,4,0)}):Play()
	end
	TweenService:Create(number,TweenInfo.new(.48),{TextTransparency=1,TextStrokeTransparency=1}):Play()
	game:GetService("Debris"):AddItem(badge,.5)
end)

Net.onClient("AldoReward", function(name, amount, balance)
	AudioEngine.playReward()
	state.goo = balance
	displayedGoo = balance
	refreshTopBar()
	refreshRanks()
	refreshDagamaraShop()
	UIBuilder.popText(ui, "+" .. Format.number(amount))
	UIBuilder.toast(ui, ("%s vencido · +%s Bombo"):format(name, Format.number(amount)))
end)

Net.onClient("Notify", function(msg)
	UIBuilder.toast(ui, msg)
end)

Net.onClient("PurchaseSuccess", function(name)
	UIBuilder.bigBanner(ui, "Purchase complete — thank you!")
end)

local board = ui.panels["Top Players"]
board:GetPropertyChangedSignal("Visible"):Connect(function()
	if board.Visible then Net.fireServer("RequestLeaderboard") end
end)
Net.onClient("LeaderboardUpdate", function(top)
	UIBuilder.renderLeaderboard(ui, top)
end)

-- ============================================================ render loop
-- Smoothly count the number up. Runs on the client only, costs nothing on the
-- server, and makes idle income feel alive.
RunService.RenderStepped:Connect(function(dt)
	local target = state.goo
	if displayedGoo < target then
		displayedGoo = math.min(target, displayedGoo + math.max((target - displayedGoo) * dt * 4, state.autoIncome * dt))
	end
	refreshTopBar()
end)
