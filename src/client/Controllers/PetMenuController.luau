--!strict
--[[
	PetMenuController — the hatchery on the lobby island: the two eggs on their stands,
	the window to buy eggs and pick who comes along, and the eggs hatching.

	E at an egg or P anywhere on the island opens the window, and only between runs. The
	server takes the coins and rolls (see PetService); this shows what it said. The stands
	are Workspace.LobbyIsland.Hatchery, each with an invisible Spot the egg sits on.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local UIModules = Modules:WaitForChild("UI")
local Create = require(UIModules.Create)
local LobbyConfig = require(ReplicatedStorage:WaitForChild("Config").LobbyConfig)
local PetConfig = require(ReplicatedStorage:WaitForChild("Config").PetConfig)
local Remotes = require(Modules.Remotes)
local Theme = require(UIModules.Theme)
local VFX = require(Modules.VFX)

local CameraController = require(script.Parent.CameraController)
local PetController = require(script.Parent.PetController)

local PetMenuController = {}

local KEY = Enum.KeyCode.P
local LEFT, CENTRE = Enum.TextXAlignment.Left, Enum.TextXAlignment.Center
local WIDE, TALL = 1120, 640
local EGG_SCALE = 1.35 -- on the stands
local SHAKE = 1.5 -- seconds an egg rocks before it cracks

type Egg = { Id: string, Model: Model, Pieces: { any }, Spot: CFrame }
type Seat = { Frame: Frame, Light: Frame, View: ViewportFrame, World: Model, Eggs: { any }, Pets: { any }, Id: string, OpensAt: number, Open: boolean, Finish: () -> () }

local player = Players.LocalPlayer
local client: any = nil
local runState: Instance

local gui: ScreenGui
local panel: Frame
local coins: TextLabel
local message: TextLabel
local detail: Frame
local grid: Frame
local eggBox: Frame
local reveal: Frame
local seatBox: Frame
local hint: TextLabel

local eggs: { Egg } = {}
local seats: { Seat } = {}
local chosen = PetConfig.Order[1]
local asking = false
local doneAt = 0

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
	return runState:GetAttribute("Phase") == "Lobby" and root ~= nil and LobbyConfig.OnIsland(root.Position)
end

local function sound(name: string, pitch: number)
	VFX.Sound(name, SoundService, { pitch, 0.8 })
end

--========================================================================
-- Looking at one in a window
--========================================================================

--[[ A little stage with a pet or an egg on it, seen from in front and a bit to one side. ]]
local function stage(id: string, parent: Instance, size: UDim2, position: UDim2): (ViewportFrame, { any })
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
		local away = math.max(extents.Y, extents.X * 0.86, extents.Z * 0.8) * 2.45
		camera.CFrame = CFrame.lookAt(box.Position + Vector3.new(-0.42, 0.24, -1).Unit * away, box.Position)
		camera.Parent = view
		view.CurrentCamera = camera
	end
	return view, list
end

--========================================================================
-- The window
--========================================================================

local function drawDetail()
	detail:ClearAllChildren()
	local pet = PetConfig.Get(chosen) :: PetConfig.Pet
	local mine = pets()
	local copies = mine.Owned[pet.Id] or 0
	local level = PetConfig.LevelOf(copies)
	local color = PetConfig.RarityColor[pet.Rarity]
	text(if level > 0 then pet.Name else "???", detail, UDim2.fromOffset(300, 26), UDim2.fromOffset(16, 9), 22, { Font = Theme.Font.Display })
	text(string.upper(pet.Rarity) .. "  ·  " .. pet.Role, detail, UDim2.fromOffset(300, 18), UDim2.fromOffset(16, 36), 13, { TextColor3 = color })
	text(pet.Blurb, detail, UDim2.new(1, -210, 0, 38), UDim2.fromOffset(16, 56), 14,
		{ TextWrapped = true, Font = Theme.Font.Medium, TextColor3 = Theme.Color.TextMuted, TextYAlignment = Enum.TextYAlignment.Top })
	if level > 0 then
		local nextAt = PetConfig.Copies[level + 1]
		text(if nextAt then string.format("Level %d   %d of %d copies for the next", level, copies, nextAt) else "Highest level", detail,
			UDim2.fromOffset(330, 18), UDim2.new(1, -346, 0, 13), 13, { TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Theme.Color.TextMuted })
		local out = table.find(mine.Equipped, pet.Id) ~= nil
		Create.Button(if out then "LEAVE BEHIND" else "BRING ALONG", {
			Name = "Bring", Size = UDim2.fromOffset(160, 44), Position = UDim2.new(1, -176, 0, 44), Parent = detail,
			BackgroundColor3 = if out then Theme.Color.PanelHover else Theme.Color.Accent,
			HoverColor = if out then Theme.Color.Divider else Theme.Color.AccentHover,
		}, function()
			(Remotes.Get("PetRequest") :: RemoteEvent):FireServer(pet.Id)
			sound("Pick", 1.6)
		end)
	end
end

local function drawGrid()
	grid:ClearAllChildren()
	local mine = pets()
	for index, id in ipairs(PetConfig.Order) do
		local pet = PetConfig.Get(id) :: PetConfig.Pet
		local level = PetConfig.LevelOf(mine.Owned[id] or 0)
		local out = table.find(mine.Equipped, id) ~= nil
		local color = PetConfig.RarityColor[pet.Rarity]
		local column, line = (index - 1) % 4, (index - 1) // 4
		local card = Create.new("TextButton", {
			Name = id, Text = "", AutoButtonColor = true, BorderSizePixel = 0, Parent = grid,
			Size = UDim2.fromOffset(146, 134), Position = UDim2.fromOffset(column * 154, line * 142),
			BackgroundColor3 = if out then color:Lerp(Theme.Color.Panel, 0.72) else Theme.Color.PanelRaised,
		}, { Create.Corner(Theme.Radius.Medium), Create.Stroke(if id == chosen then Theme.Color.Text else color, if id == chosen or out then 2 else 1) }) :: TextButton
		local view = stage(id, card, UDim2.new(1, -20, 0, 92), UDim2.fromOffset(10, 8))
		if level == 0 then
			view.ImageColor3 = Color3.new(0, 0, 0)
			view.ImageTransparency = 0.35
		end
		text(if level > 0 then pet.Name else "???", card, UDim2.new(1, -8, 0, 18), UDim2.fromOffset(4, 97), 14, { TextXAlignment = CENTRE })
		text(pet.Role, card, UDim2.new(1, -8, 0, 14), UDim2.fromOffset(4, 114), 11, { TextXAlignment = CENTRE, TextColor3 = color })
		if level > 0 then
			text("Lv " .. level, card, UDim2.fromOffset(50, 16), UDim2.fromOffset(8, 6), 12, { TextColor3 = Theme.Color.TextMuted })
		end
		if out then
			text("WITH YOU", card, UDim2.fromOffset(70, 16), UDim2.new(1, -78, 0, 6), 11, { TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Theme.Color.Positive })
		end
		card.Activated:Connect(function()
			chosen = id
			drawGrid()
			drawDetail()
		end)
	end
end

local hatch: (egg: PetConfig.Egg, count: number) -> ()

local function drawEggs()
	eggBox:ClearAllChildren()
	local mine = pets()
	for index, id in ipairs(PetConfig.EggOrder) do
		local egg = PetConfig.GetEgg(id) :: PetConfig.Egg
		local card = Create.new("Frame", {
			Name = id, Size = UDim2.new(1, 0, 0, 262), Position = UDim2.fromOffset(0, (index - 1) * 274),
			BackgroundColor3 = Theme.Color.PanelRaised, BorderSizePixel = 0, Parent = eggBox,
		}, { Create.Corner(Theme.Radius.Medium), Create.Stroke(egg.Color, 2) }) :: Frame
		stage(egg.Model, card, UDim2.fromOffset(170, 176), UDim2.fromOffset(8, 12))
		text(egg.Name, card, UDim2.fromOffset(230, 26), UDim2.fromOffset(190, 16), 21, { Font = Theme.Font.Display })
		local line = 0
		for _, rarity in ipairs(PetConfig.Rarities) do
			local odds = egg.Odds[rarity]
			if odds then
				local y = 52 + line * 24
				text(rarity, card, UDim2.fromOffset(120, 20), UDim2.fromOffset(190, y), 15, { TextColor3 = PetConfig.RarityColor[rarity] })
				text(string.format("%g%%", odds), card, UDim2.fromOffset(80, 20), UDim2.fromOffset(320, y), 15, { TextXAlignment = Enum.TextXAlignment.Right })
				line += 1
			end
		end
		for i, count in ipairs(PetConfig.Batches) do
			local free = mine.Eggs == 0 and index == 1 and count == 1
			local price = if free then 0 else egg.Price * count
			local button = Create.Button(if free then "FIRST ONE FREE" else string.format("HATCH %d   %s", count, comma(price)), {
				Name = "Hatch" .. count, Size = UDim2.fromOffset(194, 46), Position = UDim2.fromOffset(12 + (i - 1) * 202, 204), Parent = card,
				BackgroundColor3 = if free then Theme.Color.Positive else Theme.Color.Accent,
				HoverColor = if free then Theme.Color.Positive:Lerp(Color3.new(1, 1, 1), 0.2) else Theme.Color.AccentHover,
			}, function()
				hatch(egg, count)
			end)
			button.SetEnabled(purse() >= price)
		end
	end
end

local function draw()
	coins.Text = comma(purse()) .. " coins"
	local left = PetConfig.Pity - pets().Pity
	message.Text = string.format("Epic or better for sure within %d %s", left, if left == 1 then "egg" else "eggs")
	message.TextColor3 = Theme.Color.TextMuted
	drawEggs()
	drawGrid()
	drawDetail()
end

local function show(open: boolean)
	if open and not panel.Visible then
		draw()
		sound("Pick", 1.3)
	end
	panel.Visible = open
	CameraController.SetFree(open or reveal.Visible)
end

function PetMenuController.IsOpen(): boolean
	return panel.Visible or reveal.Visible
end

--========================================================================
-- Eggs hatching
--========================================================================

local function clearSeats()
	for _, seat in ipairs(seats) do
		seat.Frame:Destroy()
	end
	seats = {}
end

local function closeReveal()
	reveal.Visible = false
	clearSeats()
	show(onIsland())
end

local function seatFor(egg: PetConfig.Egg, result: any, index: number, count: number): Seat
	local pet = PetConfig.Get(result.Id) :: PetConfig.Pet
	local color = PetConfig.RarityColor[pet.Rarity]
	local wide = if count == 1 then 420 else 218
	local frame = Create.new("Frame", {
		Name = "Seat", BackgroundTransparency = 1, Size = UDim2.fromOffset(wide, wide + 120), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, (index - (count + 1) / 2) * (wide + 6), 0.5, 0), Parent = seatBox,
	}) :: Frame
	local light = Create.new("Frame", {
		Name = "Light", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(wide / 2, wide / 2), Size = UDim2.new(),
		BackgroundColor3 = color, BackgroundTransparency = 0.72, BorderSizePixel = 0, Parent = frame,
	}, { Create.Corner(Theme.Radius.Pill) }) :: Frame
	local view, eggPieces = stage(egg.Model, frame, UDim2.fromOffset(wide, wide), UDim2.new())
	local petModel, petPieces = PetController.Copy(result.Id, 1)
	local petBox, petSize = CFrame.identity, Vector3.one
	if petModel then
		petBox, petSize = petModel:GetBoundingBox()
	end
	local seat: Seat
	seat = {
		Frame = frame, Light = light, View = view, World = petModel or Instance.new("Model"), Eggs = eggPieces, Pets = petPieces, Id = result.Id,
		OpensAt = os.clock() + SHAKE + (index - 1) * 0.35, Open = false,
		Finish = function()
			seat.Open = true
			seat.World.Parent = view
			local camera = view.CurrentCamera
			if camera then
				local away = math.max(petSize.Y, petSize.X * 0.86, petSize.Z * 0.8) * 2.7
				camera.CFrame = CFrame.lookAt(petBox.Position + Vector3.new(-0.32, 0.2, -1).Unit * away, petBox.Position)
			end
			TweenService:Create(light, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(wide * 0.96, wide * 0.96) }):Play()
			local big = if count == 1 then 1.5 else 1
			text(pet.Name, frame, UDim2.new(1, 0, 0, 26 * big), UDim2.fromOffset(0, wide + 4), 20 * big, { TextXAlignment = CENTRE, Font = Theme.Font.Display })
			text(string.upper(pet.Rarity), frame, UDim2.new(1, 0, 0, 18 * big), UDim2.fromOffset(0, wide + 4 + 26 * big), 14 * big, { TextXAlignment = CENTRE, TextColor3 = color })
			local news = if result.New then "NEW"
				elseif result.Refund then string.format("%s coins back", comma(result.Refund))
				elseif result.Level > result.Before then "Now level " .. result.Level
				else "One more copy"
			text(news, frame, UDim2.new(1, 0, 0, 20 * big), UDim2.fromOffset(0, wide + 6 + 44 * big), 14 * big, { TextXAlignment = CENTRE, TextColor3 = if result.New then Theme.Color.Positive else Theme.Color.TextMuted })
			local place = table.find(PetConfig.Rarities, pet.Rarity) or 1
			sound(if place >= 3 then "LevelUp" else "Pick", 1.3 - place * 0.1)
		end,
	}
	return seat
end

function hatch(egg: PetConfig.Egg, count: number)
	if asking or reveal.Visible then
		return
	end
	asking = true
	local ok, answer = pcall(function()
		return (Remotes.Get("HatchRequest") :: RemoteFunction):InvokeServer(egg.Id, count)
	end)
	asking = false
	if not ok or type(answer) ~= "table" or not answer.Success then
		message.Text = if ok and type(answer) == "table" and answer.Error then answer.Error else "That did not work. Try again."
		message.TextColor3 = Theme.Color.Negative
		return
	end
	panel.Visible = false
	reveal.Visible = true
	CameraController.SetFree(true)
	clearSeats()
	for index, result in ipairs(answer.Results) do
		table.insert(seats, seatFor(egg, result, index, #answer.Results))
	end
	chosen = answer.Results[#answer.Results].Id
	doneAt = seats[#seats].OpensAt + 0.6
end

local parts: { BasePart }, frames: { CFrame } = {}, {}

local function stepReveal(now: number)
	for _, seat in ipairs(seats) do
		local left = seat.OpensAt - now
		table.clear(parts)
		table.clear(frames)
		if left > 0 then
			-- Rocks harder and harder.
			local far = 1 - math.min(left / SHAKE, 1)
			local rock = CFrame.Angles(0, 0, math.sin(now * (10 + far * 22)) * 0.24 * far * far)
			for _, piece in ipairs(seat.Eggs) do
				piece.Part.CFrame = rock * piece.Rest
			end
			continue
		elseif not seat.Open then
			seat.Finish()
		end
		-- The top flies off and the bottom drops away, and there it is.
		local since = -left
		for _, piece in ipairs(seat.Eggs) do
			if since > (if piece.Name == "Top" then 0.22 else 0.6) then
				piece.Part.Transparency = 1
			elseif piece.Name == "Top" then
				piece.Part.CFrame = CFrame.new(since * 3, since * 11, since * 2) * piece.Rest * CFrame.Angles(since * 5, 0, since * -4)
			else
				piece.Part.CFrame = CFrame.new(0, since * since * -16, 0) * piece.Rest
			end
		end
		local hop = math.max(math.sin(math.min(since / 0.45, 1) * math.pi), 0) * 0.9
		local act = if since < 0.9 then math.sin(since / 0.9 * math.pi) else 0
		PetController.Pose(seat.Id, seat.Pets, CFrame.new(0, hop, 0) * CFrame.Angles(0, math.sin(now * 0.9) * 0.35, 0), now, 0, 0, act, parts, frames)
		for i, part in ipairs(parts) do
			part.CFrame = frames[i]
		end
	end
end

--========================================================================
-- The eggs on their stands
--========================================================================

local function clearEggs()
	for _, egg in ipairs(eggs) do
		egg.Model:Destroy()
	end
	eggs = {}
end

local function placeEggs()
	local island = Workspace:FindFirstChild("LobbyIsland")
	local hatchery = island and island:FindFirstChild("Hatchery")
	if not hatchery or not game:IsLoaded() or not ReplicatedStorage:FindFirstChild("PetModels") then
		return
	end
	for _, id in ipairs(PetConfig.EggOrder) do
		local stand = hatchery:FindFirstChild(id)
		local spot = stand and stand:FindFirstChild("Spot") :: BasePart?
		if not spot then
			clearEggs() -- still streaming in
			return
		end
		local info = PetConfig.GetEgg(id) :: PetConfig.Egg
		local model, list = PetController.Copy(info.Model, EGG_SCALE)
		if not model then
			return
		end
		local root = model.PrimaryPart :: BasePart
		root.CFrame = spot.CFrame
		local board = Create.new("BillboardGui", {
			Name = "Price", Size = UDim2.fromOffset(260, 60), StudsOffsetWorldSpace = Vector3.new(0, 7.4, 0),
			MaxDistance = 70, LightInfluence = 0, Adornee = root, Parent = model,
		})
		text(info.Name, board, UDim2.new(1, 0, 0, 30), UDim2.new(), 24, { TextXAlignment = CENTRE, Font = Theme.Font.Display, TextStrokeTransparency = 0.3 })
		text(comma(info.Price) .. " coins", board, UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 30), 17, { TextXAlignment = CENTRE, TextColor3 = Theme.Color.Coins, TextStrokeTransparency = 0.3 })
		local hold = Instance.new("Attachment")
		hold.Position = Vector3.new(0, 3, 0)
		hold.Parent = root
		local prompt = Instance.new("ProximityPrompt")
		prompt.ObjectText = info.Name
		prompt.ActionText = "Hatch"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.MaxActivationDistance = 13
		prompt.RequiresLineOfSight = false
		prompt.Triggered:Connect(function()
			if not PetMenuController.IsOpen() then
				show(true)
			end
		end)
		prompt.Parent = hold
		model.Parent = Workspace
		table.insert(eggs, { Id = id, Model = model, Pieces = list, Spot = spot.CFrame })
	end
end

local function stepEggs(now: number)
	for index, egg in ipairs(eggs) do
		-- Every few seconds something inside gives it a kick.
		local beat = (now + index * 1.9) % 4.2
		local rock = if beat < 0.8 then math.sin(beat * 24) * 0.13 * (1 - beat / 0.8) else 0
		for _, piece in ipairs(egg.Pieces) do
			piece.Part.CFrame = egg.Spot * CFrame.Angles(0, 0, rock) * piece.Rest
		end
	end
end

--========================================================================
-- Start
--========================================================================

local function build()
	gui = Create.new("ScreenGui", {
		Name = "Pets", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 8, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}) :: ScreenGui
	hint = text("P   Pets and eggs", gui, UDim2.fromOffset(240, 24), UDim2.fromOffset(24, 108), 15, { TextStrokeTransparency = 0.5, Visible = false })

	local fit = Create.new("UIScale", { Name = "Fit" }) :: UIScale
	panel = Create.new("Frame", {
		Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(WIDE, TALL),
		BackgroundColor3 = Theme.Color.Backdrop, BackgroundTransparency = 0.04, BorderSizePixel = 0, Visible = false, Parent = gui,
	}, { Create.Corner(Theme.Radius.Large), Create.Stroke(Theme.Color.Divider, 2), fit }) :: Frame
	-- While a button with Modal on is showing, first person lets go of the mouse.
	Create.new("TextButton", { Name = "Free", Modal = true, Text = "", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 0, Parent = panel })
	text("HATCHERY", panel, UDim2.fromOffset(300, 34), UDim2.fromOffset(28, 20), 28, { Font = Theme.Font.Display })
	message = text("", panel, UDim2.fromOffset(420, 24), UDim2.fromOffset(222, 26), 14, {})
	coins = text("", panel, UDim2.fromOffset(300, 34), UDim2.new(1, -396, 0, 20), 20, { TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Theme.Color.Coins })
	Create.Button("X", {
		Name = "Close", Size = UDim2.fromOffset(44, 44), Position = UDim2.new(1, -66, 0, 14), Parent = panel,
		BackgroundColor3 = Theme.Color.PanelRaised, HoverColor = Theme.Color.Negative,
	}, function()
		show(false)
	end)
	eggBox = Create.new("Frame", { Name = "Eggs", Size = UDim2.fromOffset(420, 540), Position = UDim2.fromOffset(28, 76), BackgroundTransparency = 1, Parent = panel }) :: Frame
	grid = Create.new("Frame", { Name = "Pets", Size = UDim2.fromOffset(616, 420), Position = UDim2.fromOffset(476, 76), BackgroundTransparency = 1, Parent = panel }) :: Frame
	detail = Create.new("Frame", {
		Name = "Detail", Size = UDim2.fromOffset(608, 104), Position = UDim2.fromOffset(476, 508), BackgroundColor3 = Theme.Color.PanelRaised, BorderSizePixel = 0, Parent = panel,
	}, {}) :: Frame

	reveal = Create.new("Frame", {
		Name = "Reveal", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(10, 6, 22), BackgroundTransparency = 0.12, BorderSizePixel = 0, Visible = false, Parent = gui,
	}) :: Frame
	seatBox = Create.new("Frame", { Name = "Seats", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = reveal }) :: Frame
	local revealFit = Create.new("UIScale", { Name = "Fit" }) :: UIScale
	revealFit.Parent = seatBox
	seatBox.AnchorPoint = Vector2.new(0.5, 0.5)
	seatBox.Position = UDim2.fromScale(0.5, 0.48)
	local go = Create.new("TextButton", {
		Name = "Go", Modal = true, Text = "", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 5, Parent = reveal,
	}) :: TextButton
	text("Click to go on", go, UDim2.new(1, 0, 0, 24), UDim2.new(0, 0, 1, -64), 18, { TextXAlignment = CENTRE, TextColor3 = Theme.Color.TextMuted })
	go.Activated:Connect(function()
		if os.clock() > doneAt then
			closeReveal()
		end
	end)

	local camera = Workspace.CurrentCamera :: Camera
	local function resize()
		local view = camera.ViewportSize
		fit.Scale = math.clamp(math.min(view.X / (WIDE + 40), view.Y / (TALL + 40)), 0.32, 1.4)
		revealFit.Scale = math.clamp(math.min(view.X / 1150, view.Y / 640), 0.32, 1.5)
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
	runState = ReplicatedStorage:WaitForChild("RunState")
	build()

	client.ProfileChanged:Connect(function()
		if panel.Visible then
			draw()
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, typing: boolean)
		if input.KeyCode ~= KEY or typing or UserInputService:GetFocusedTextBox() or reveal.Visible then
			return
		end
		show(not panel.Visible and onIsland())
	end)
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		stepEggs(now)
		if reveal.Visible then
			stepReveal(now)
		end
	end)
	-- The island streams in, and everything here is put away while a run is on.
	task.spawn(function()
		while true do
			local lobby = runState:GetAttribute("Phase") == "Lobby"
			if lobby and #eggs == 0 then
				placeEggs()
			elseif not lobby and #eggs > 0 then
				clearEggs()
			end
			local here = onIsland()
			hint.Visible = here and not PetMenuController.IsOpen()
			if not here and PetMenuController.IsOpen() then
				reveal.Visible = false
				clearSeats()
				show(false)
			end
			task.wait(0.4)
		end
	end)
end

return PetMenuController
