--!strict
--[[
	PetMenuController — the pets you own: who comes along, what each one does, and taking
	copies apart for coins.

	It is a little picture at the side of the screen on the lobby island. P opens it, since
	the mouse is locked in first person; a tap works on a touch screen. Only between runs.
	Hatching eggs is HatcheryController. The server has the last word (see PetService).
]]

local ContentProvider = game:GetService("ContentProvider")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local RunPhase = require(Modules.RunPhase)
local UIModules = Modules:WaitForChild("UI")
local Create = require(UIModules.Create)
local LobbyConfig = require(ReplicatedStorage:WaitForChild("Config").LobbyConfig)
local PetConfig = require(ReplicatedStorage:WaitForChild("Config").PetConfig)
local Remotes = require(Modules.Remotes)
local Theme = require(UIModules.Theme)
local VFX = require(Modules.VFX)

local CameraController = require(script.Parent.CameraController)
local PetController = require(script.Parent.PetController)
local StoreKit = require(script.Parent.StoreKit)

local PetMenuController = {}

local KEY = Enum.KeyCode.P
local LEFT, CENTRE, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Center, Enum.TextXAlignment.Right
local WIDE, TALL = 1160, 800
local COLUMNS = 4
local CARD = Vector2.new(180, 152)
local HEAD = 60 -- the tabs over the pets, one for each egg
local GAP = 10

type Card = { Button: TextButton, Stroke: UIStroke, Color: Color3 }

local player = Players.LocalPlayer
local client: any = nil

local panel: Frame
local icon: TextButton
local iconBox: Frame -- the picture in it
local iconFit: UIScale
local coins: TextLabel
local count: TextLabel
local grid: Frame
local detail: Frame

local cards: { [string]: Card } = {}
local chosen: string? = nil
local tab = PetConfig.PageOrder[1] -- the egg whose pets are showing
local sure: string? = nil -- the button that has been pressed once
local posing: { Id: string, Pieces: { any } }? = nil -- the pet in the big picture
local pictured = "" -- the pet in the icon
local parts: { BasePart }, frames: { CFrame } = {}, {}

local function text(words: string, parent: Instance, size: UDim2, position: UDim2, textSize: number, props: any?): TextLabel
	local merged: any = { Size = size, Position = position, TextSize = textSize, Font = Theme.Font.Bold, Parent = parent, TextXAlignment = LEFT }
	for key, value in pairs(props or {}) do
		merged[key] = value
	end
	return Create.Label(words, merged)
end

local function comma(value: number): string
	local grouped = string.reverse((string.gsub(string.reverse(tostring(math.floor(value))), "(%d%d%d)", "%1,")))
	return (string.gsub(grouped, "^,", ""))
end

local function pets(): any
	return client.Profile and client.Profile.Pets or { Owned = {}, Equipped = {}, Eggs = 1, Pity = 0 }
end

local function purse(): number
	local profile = client.Profile
	return profile and profile.Currency and profile.Currency.Coins or 0
end

local function onIsland(): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return RunPhase.Of(player) == "Lobby" and root ~= nil and LobbyConfig.OnIsland(root.Position)
end

--[[ A little stage with a pet or an egg on it, seen from in front and a bit to one side. ]]
local function stage(id: string, parent: Instance, size: UDim2, position: UDim2, near: number?): (ViewportFrame, { any })
	local view = Create.new("ViewportFrame", {
		Name = "View", Size = size, Position = position, BackgroundTransparency = 1, Ambient = Color3.fromRGB(150, 146, 168),
		LightColor = Color3.fromRGB(255, 248, 236), LightDirection = Vector3.new(0.5, -0.8, 0.9), Parent = parent,
	}) :: ViewportFrame
	local model, list = PetController.Copy(id, 1)
	if model then
		model.Parent = view
		local box, extents = model:GetBoundingBox()
		local camera = Instance.new("Camera")
		camera.FieldOfView = 26
		local away = math.max(extents.Y, extents.X * 0.86, extents.Z * 0.8) * (near or 2.45)
		camera.CFrame = CFrame.lookAt(box.Position + Vector3.new(-0.42, 0.24, -1).Unit * away, box.Position)
		camera.Parent = view
		view.CurrentCamera = camera
	end
	return view, list
end

--========================================================================
-- The window
--========================================================================

local drawDetail: () -> ()

--[[ A button that has to be pressed twice when what it does cannot be undone cheaply. ]]
local function twice(name: string, words: string, warning: string?, y: number, color: Color3, hover: Color3, act: () -> ())
	local asking = sure == name
	Create.Button(if asking and warning then warning else words, {
		Name = name, Size = UDim2.new(1, -40, 0, 46), Position = UDim2.fromOffset(20, y), Parent = detail, TextSize = 15,
		BackgroundColor3 = if asking then Theme.Color.Negative else color, HoverColor = if asking then Theme.Color.Negative:Lerp(Color3.new(1, 1, 1), 0.15) else hover,
	}, function()
		if warning and not asking then
			sure = name
			drawDetail()
			return
		end
		sure = nil
		act()
	end)
end

function drawDetail()
	detail:ClearAllChildren()
	posing = nil
	Create.Corner(Theme.Radius.Medium).Parent = detail
	local pet = PetConfig.Get(chosen)
	if not pet then
		return
	end
	local mine = pets()
	local copies = mine.Owned[pet.Id] or 0
	local level = PetConfig.LevelOf(copies)
	local color = PetConfig.RarityColor[pet.Rarity]

	local view, list = stage(pet.Id, detail, UDim2.fromOffset(340, 206), UDim2.fromOffset(6, 8), 2.6)
	if level == 0 then
		view.ImageColor3, view.ImageTransparency = Color3.new(0, 0, 0), 0.35
	else
		posing = { Id = pet.Id, Pieces = list }
	end
	text(if level > 0 then pet.Name else "???", detail, UDim2.new(1, -40, 0, 30), UDim2.fromOffset(20, 216), 25, { Font = Theme.Font.Display, TextXAlignment = CENTRE })
	text(string.upper(pet.Rarity) .. "  ·  " .. pet.Role, detail, UDim2.new(1, -40, 0, 20), UDim2.fromOffset(20, 246), 14, { TextColor3 = color, TextXAlignment = CENTRE })
	text(if PetConfig.From[pet.Id] then pet.Blurb .. " " .. PetConfig.From[pet.Id] .. "." else pet.Blurb, detail, UDim2.new(1, -36, 0, 52), UDim2.fromOffset(18, 270), 14,
		{ TextWrapped = true, Font = Theme.Font.Medium, TextColor3 = Theme.Color.TextMuted, TextYAlignment = Enum.TextYAlignment.Top, TextXAlignment = CENTRE })
	-- What it can do: at level 1, for one you have not found.
	for i, fact in ipairs(PetConfig.Facts(pet, math.max(level, 1))) do
		local tile = Create.new("Frame", {
			Name = fact.Name, Size = UDim2.fromOffset(102, 43), Position = UDim2.fromOffset(17 + (i - 1) % 3 * 108, 370 + (i - 1) // 3 * 49),
			BackgroundColor3 = Theme.Color.Backdrop, BackgroundTransparency = 0.35, BorderSizePixel = 0, Parent = detail,
		}, { Create.Corner(Theme.Radius.Small) }) :: Frame
		text(fact.Name, tile, UDim2.new(1, -6, 0, 13), UDim2.fromOffset(3, 5), 10, { TextXAlignment = CENTRE, TextColor3 = Theme.Color.TextMuted })
		text(fact.Value, tile, UDim2.new(1, -6, 0, 20), UDim2.fromOffset(3, 19), 15, { TextXAlignment = CENTRE, TextColor3 = if i == 1 then color else Theme.Color.Text })
	end
	if level == 0 then
		local from = {}
		for _, id in ipairs(PetConfig.PageOrder) do
			local egg = PetConfig.GetPage(id) :: PetConfig.Egg
			if table.find(egg.Pets, pet.Id) then
				table.insert(from, egg.Name)
			end
		end
		text("Comes from: " .. table.concat(from, ", "), detail, UDim2.new(1, -40, 0, 30), UDim2.fromOffset(20, 328), 14, { TextWrapped = true, TextXAlignment = CENTRE })
		return
	end

	-- How far along it is to the next level.
	local nextAt = PetConfig.Copies[level + 1]
	local here = PetConfig.Copies[level]
	text("Level " .. level, detail, UDim2.fromOffset(120, 20), UDim2.fromOffset(20, 328), 15)
	text(if nextAt then string.format("%d of %d copies", copies, nextAt) else "Highest level", detail, UDim2.fromOffset(180, 20), UDim2.new(1, -200, 0, 328), 14,
		{ TextXAlignment = RIGHT, TextColor3 = Theme.Color.TextMuted })
	local bar = Create.new("Frame", { Name = "Bar", Size = UDim2.new(1, -40, 0, 8), Position = UDim2.fromOffset(20, 352), BackgroundColor3 = Theme.Color.Backdrop, BorderSizePixel = 0, Parent = detail }, { Create.Corner(Theme.Radius.Pill) })
	Create.new("Frame", {
		Name = "Fill", Size = UDim2.fromScale(if nextAt then math.clamp((copies - here) / (nextAt - here), 0.03, 1) else 1, 1), BackgroundColor3 = color, BorderSizePixel = 0, Parent = bar,
	}, { Create.Corner(Theme.Radius.Pill) })

	local out = table.find(mine.Equipped, pet.Id) ~= nil
	twice("Equip", if out then "UNEQUIP" else "EQUIP", nil, 526, if out then Theme.Color.PanelHover else Theme.Color.Accent, if out then Theme.Color.Divider else Theme.Color.AccentHover, function()
		(Remotes.Get("PetRequest") :: RemoteEvent):FireServer(pet.Id)
		VFX.Sound("Pick", SoundService, { 1.6, 0.8 })
	end)
	if pet.Owner then
		return
	end
	local worth = PetConfig.ScrapOf(pet)
	local function scrap(all: boolean)
		(Remotes.Get("PetScrap") :: RemoteEvent):FireServer(pet.Id, all)
		VFX.Sound("SkullBreak", SoundService, { 1.2, 0.8 })
	end
	local dull, lit = Theme.Color.PanelHover, Theme.Color.Divider
	if copies > 1 then
		local drops = PetConfig.LevelOf(copies - 1) < level
		twice("One", string.format("DISMANTLE ONE COPY   +%s", comma(worth)), if drops then "SURE? IT GOES DOWN A LEVEL" else nil, 580, dull, lit, function()
			scrap(false)
		end)
	end
	twice("All", string.format("DISMANTLE%s   +%s", if copies > 1 then " ALL " .. copies else "", comma(worth * copies)), "SURE? YOU LOSE THIS PET", if copies > 1 then 634 else 580, dull, lit, function()
		scrap(true)
	end)
end

--[[ The ring round each card: white for the one you are looking at. ]]
local function mark()
	for id, card in pairs(cards) do
		local out = table.find(pets().Equipped, id) ~= nil
		card.Stroke.Color = if id == chosen then Theme.Color.Text else card.Color
		card.Stroke.Thickness = if id == chosen then 3 elseif out then 2 else 1
	end
end

local function drawGrid()
	grid:ClearAllChildren()
	table.clear(cards)
	local mine = pets()
	if not chosen then
		chosen = mine.Equipped[1] or (PetConfig.GetPage(tab) :: PetConfig.Egg).Pets[1]
	end
	local have, all = 0, 0
	local function addCard(id: string, x: number, y: number)
		local pet = PetConfig.Get(id) :: PetConfig.Pet
		local copies = mine.Owned[id] or 0
		local level = PetConfig.LevelOf(copies)
		local out = table.find(mine.Equipped, id) ~= nil
		local color = PetConfig.RarityColor[pet.Rarity]
		local stroke = Create.Stroke(color, 1) :: UIStroke
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		local card = Create.new("TextButton", {
			Name = id, Text = "", AutoButtonColor = true, BorderSizePixel = 0, Parent = grid,
			Size = UDim2.fromOffset(CARD.X, CARD.Y), Position = UDim2.fromOffset(x, y),
			BackgroundColor3 = if out then color:Lerp(Theme.Color.Panel, 0.7) else Theme.Color.PanelRaised,
		}, { Create.Corner(Theme.Radius.Medium), stroke }) :: TextButton
		local view = stage(id, card, UDim2.new(1, -20, 0, 92), UDim2.fromOffset(10, 18))
		if level == 0 then
			view.ImageColor3 = Color3.new(0, 0, 0)
			view.ImageTransparency = 0.35
		else
			text("Lv " .. level, card, UDim2.fromOffset(50, 16), UDim2.fromOffset(9, 7), 13, { TextColor3 = Theme.Color.TextMuted })
		end
		if out then
			text("EQUIPPED", card, UDim2.fromOffset(80, 16), UDim2.new(1, -89, 0, 7), 11, { TextXAlignment = RIGHT, TextColor3 = Theme.Color.Positive })
		elseif copies > 1 then
			text("x" .. copies, card, UDim2.fromOffset(60, 16), UDim2.new(1, -69, 0, 7), 13, { TextXAlignment = RIGHT, TextColor3 = Theme.Color.TextMuted })
		end
		text(if level > 0 then pet.Name else "???", card, UDim2.new(1, -8, 0, 20), UDim2.fromOffset(4, 111), 15, { TextXAlignment = CENTRE })
		text(pet.Role, card, UDim2.new(1, -8, 0, 14), UDim2.fromOffset(4, 130), 12, { TextXAlignment = CENTRE, TextColor3 = color })
		cards[id] = { Button = card, Stroke = stroke, Color = color }
		card.Activated:Connect(function()
			chosen, sure = id, nil
			mark()
			drawDetail()
			VFX.Sound("Pick", SoundService, { 1.9, 0.5 })
		end)
	end
	local wide = (COLUMNS * (CARD.X + GAP) - GAP - (#PetConfig.PageOrder - 1) * GAP) / #PetConfig.PageOrder
	for place, eggId in ipairs(PetConfig.PageOrder) do
		local egg = PetConfig.GetPage(eggId) :: PetConfig.Egg
		local found, shown = 0, PetConfig.Shown(egg, mine.Owned)
		all += #shown
		for _, id in ipairs(shown) do
			found += if (mine.Owned[id] or 0) > 0 then 1 else 0
		end
		have += found
		local on = tab == eggId
		local line = Create.Stroke(egg.Color, if on then 3 else 1) :: UIStroke
		line.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		line.Transparency = if on then 0 else 0.6
		local button = Create.new("TextButton", {
			Name = eggId, Text = "", AutoButtonColor = true, BorderSizePixel = 0, Parent = grid,
			Size = UDim2.fromOffset(wide, HEAD - 14), Position = UDim2.fromOffset((place - 1) * (wide + GAP) + 3, 2),
			BackgroundColor3 = if on then egg.Color:Lerp(Theme.Color.Panel, 0.72) else Theme.Color.PanelRaised,
		}, { Create.Corner(Theme.Radius.Medium), line }) :: TextButton
		text(egg.Name, button, UDim2.new(1, -70, 1, 0), UDim2.fromOffset(14, 0), 17, { TextColor3 = egg.Color })
		text(string.format("%d/%d", found, #shown), button, UDim2.new(0, 60, 1, 0), UDim2.new(1, -72, 0, 0), 14, { TextXAlignment = RIGHT, TextColor3 = if on then Theme.Color.Text else Theme.Color.TextMuted })
		button.Activated:Connect(function()
			if tab ~= eggId then
				tab, chosen, sure = eggId, egg.Pets[1], nil
				drawGrid()
				drawDetail()
				VFX.Sound("Pick", SoundService, { 1.5, 0.6 })
			end
		end)
		if on then
			for index, id in ipairs(shown) do
				addCard(id, (index - 1) % COLUMNS * (CARD.X + GAP) + 3, HEAD + (index - 1) // COLUMNS * (CARD.Y + GAP))
			end
		end
	end
	mark()
	count.Text = string.format("%d of %d found   ·   %d of %d equipped", have, all, #mine.Equipped, PetConfig.MaxOut)
end

local function draw()
	coins.Text = comma(purse()) .. " coins"
	drawGrid()
	drawDetail()
end

local function show(open: boolean)
	if open == panel.Visible then
		return
	end
	sure = nil
	if open then
		-- On the egg the pet you have out came from.
		chosen = nil
		for _, eggId in ipairs(PetConfig.PageOrder) do
			if table.find((PetConfig.GetPage(eggId) :: PetConfig.Egg).Pets, pets().Equipped[1]) then
				tab = eggId
			end
		end
		draw()
		VFX.Sound("Pick", SoundService, { 1.3, 0.8 })
	else
		-- Nothing to draw while it is shut.
		grid:ClearAllChildren()
		detail:ClearAllChildren()
		table.clear(cards)
		posing = nil
	end
	panel.Visible = open
	CameraController.SetFree(open)
end

function PetMenuController.IsOpen(): boolean
	return panel ~= nil and panel.Visible
end

--========================================================================
-- The picture at the side
--========================================================================

local function drawIcon()
	local first = pets().Equipped[1]
	local id = if first and PetConfig.Get(first) then first else (PetConfig.GetPage(PetConfig.PageOrder[1]) :: PetConfig.Egg).Model
	if id ~= pictured and ReplicatedStorage:FindFirstChild("PetModels") then
		pictured = id
		iconBox:ClearAllChildren()
		stage(id, iconBox, UDim2.fromScale(1, 1), UDim2.new(), 2.3)
	end
end

local function build()
	local gui = Create.new("ScreenGui", {
		Name = "Pets", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 8, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}) :: ScreenGui

	iconFit = Create.new("UIScale", { Name = "Fit" }) :: UIScale
	icon = Create.new("TextButton", {
		Name = "Icon", Text = "", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 22, 0.5, 0), Size = UDim2.fromOffset(84, 84),
		BackgroundColor3 = Theme.Color.Panel, BackgroundTransparency = 0.2, BorderSizePixel = 0, Visible = false, Parent = gui,
	}, { Create.Corner(Theme.Radius.Large), iconFit }) :: TextButton
	local ring = Create.Stroke(Theme.Color.Coins, 2) :: UIStroke
	ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ring.Parent = icon
	iconBox = Create.new("Frame", { Name = "Picture", Size = UDim2.new(1, -8, 1, -8), Position = UDim2.fromOffset(4, 4), BackgroundTransparency = 1, Parent = icon }) :: Frame
	local key = Create.new("Frame", {
		Name = "Key", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -4, 0, 4), Size = UDim2.fromOffset(28, 28), BackgroundColor3 = Theme.Color.Text, BorderSizePixel = 0, ZIndex = 3, Parent = icon,
	}, { Create.Corner(Theme.Radius.Small) }) :: Frame
	text("P", key, UDim2.fromScale(1, 1), UDim2.new(), 18, { TextXAlignment = CENTRE, TextColor3 = Theme.Color.Backdrop, Font = Theme.Font.Display })
	key.Visible = UserInputService.KeyboardEnabled
	text("Pets", icon, UDim2.new(1, 40, 0, 22), UDim2.new(0, -20, 1, 5), 19, { TextXAlignment = CENTRE, TextStrokeTransparency = 0.4 })
	icon.Activated:Connect(function()
		show(onIsland())
	end)

	local fit = Create.new("UIScale", { Name = "Fit" }) :: UIScale
	panel = Create.new("Frame", {
		Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(WIDE, TALL),
		BackgroundColor3 = Theme.Color.Backdrop, BackgroundTransparency = 0.04, BorderSizePixel = 0, Visible = false, Parent = gui,
	}, { Create.Corner(Theme.Radius.Large), Create.Stroke(Theme.Color.Divider, 2), fit }) :: Frame
	-- While a button with Modal on is showing, first person lets go of the mouse.
	Create.new("TextButton", { Name = "Free", Modal = true, Text = "", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 0, Parent = panel })
	text("PETS", panel, UDim2.fromOffset(120, 34), UDim2.fromOffset(28, 20), 28, { Font = Theme.Font.Display })
	count = text("", panel, UDim2.fromOffset(345, 24), UDim2.fromOffset(128, 27), 15, { TextColor3 = Theme.Color.TextMuted })
	for i, entry in ipairs({ { "Best", "EQUIP BEST", PetConfig.PickBest }, { "None", "UNEQUIP ALL", PetConfig.PickNone } }) do
		local best = i == 1
		Create.Button(entry[2], {
			Name = entry[1], Size = UDim2.fromOffset(142, 40), Position = UDim2.fromOffset(482 + (i - 1) * 152, 16), Parent = panel, TextSize = 15,
			BackgroundColor3 = if best then Theme.Color.Accent else Theme.Color.PanelHover, HoverColor = if best then Theme.Color.AccentHover else Theme.Color.Divider,
		}, function()
			(Remotes.Get("PetRequest") :: RemoteEvent):FireServer(entry[3])
			VFX.Sound("Pick", SoundService, { if best then 1.7 else 1.2, 0.8 })
		end)
	end
	coins = text("", panel, UDim2.fromOffset(300, 34), UDim2.new(1, -396, 0, 20), 20, { TextXAlignment = RIGHT, TextColor3 = Theme.Color.Coins })
	Create.Button("X", {
		Name = "Close", Size = UDim2.fromOffset(44, 44), Position = UDim2.new(1, -66, 0, 14), Parent = panel,
		BackgroundColor3 = Theme.Color.PanelRaised, HoverColor = Theme.Color.Negative,
	}, function()
		show(false)
	end)
	grid = Create.new("Frame", { Name = "Grid", Size = UDim2.fromOffset(COLUMNS * (CARD.X + GAP), 700), Position = UDim2.fromOffset(25, 76), BackgroundTransparency = 1, Parent = panel }) :: Frame
	detail = Create.new("Frame", {
		Name = "Detail", Size = UDim2.fromOffset(352, 700), Position = UDim2.new(1, -376, 0, 76), BackgroundColor3 = Theme.Color.PanelRaised, BorderSizePixel = 0, Parent = panel,
	}) :: Frame

	local camera = Workspace.CurrentCamera :: Camera
	local function resize()
		local view = camera.ViewportSize
		fit.Scale = math.clamp(math.min(view.X / (WIDE + 40), view.Y / (TALL + 40)), 0.32, 1.4)
		iconFit.Scale = StoreKit.IconSize()
		icon.Position = StoreKit.IconSpot(0, iconFit.Scale)
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(resize)
	resize()
	gui.Parent = player:WaitForChild("PlayerGui")
end

local started = false

function PetMenuController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState
	build()

	client.ProfileChanged:Connect(function()
		drawIcon()
		if panel.Visible then
			draw()
		end
	end)
	-- Bound above everything else, so nothing of Roblox's own can take the press first. A bound key does not fire while you are typing in the chat.
	ContextActionService:BindActionAtPriority("RNGA_Pets", function(_, state)
		if state == Enum.UserInputState.Begin then
			show(not panel.Visible and onIsland() and not CameraController.IsFree())
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 10, KEY)
	RunService.RenderStepped:Connect(function()
		local pet = posing
		if pet and panel.Visible then
			table.clear(parts)
			table.clear(frames)
			local now = os.clock()
			PetController.Pose(pet.Id, pet.Pieces, CFrame.Angles(0, math.sin(now * 0.7) * 0.5, 0), now, 0, 0, math.max(math.sin(now * 1.1) - 0.7, 0) * 2, parts, frames)
			for i, part in ipairs(parts) do
				part.CFrame = frames[i]
			end
		end
	end)
	-- Or the first look at each one comes in a piece at a time.
	task.spawn(function()
		ContentProvider:PreloadAsync({ ReplicatedStorage:WaitForChild("PetModels") })
	end)
	task.spawn(function()
		while true do
			local here = onIsland()
			if not here then
				show(false)
			end
			icon.Visible = here and not panel.Visible and not CameraController.IsFree()
			if here then
				drawIcon()
			end
			task.wait(0.3)
		end
	end)
end

return PetMenuController
