--!strict
--[[
	RunHudController — everything on screen about the run: castle, wave, health,
	ammo, powers, crosshair, the class picker, the card picker and the end screen.

	In the lobby LobbyController does the talking. Joining a run already under way
	opens with the classes side by side: a number key picks one.
	Levelling up shows three cards along the bottom without stopping the fight:
	1, 2 or 3 takes one, or a tap on a touch screen. They wait until you do.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")
local UIModules = Modules:WaitForChild("UI")

local Create = require(UIModules.Create)
local Theme = require(UIModules.Theme)
local ClassConfig = require(Config.ClassConfig)
local ElementConfig = require(Config.ElementConfig)
local EnemyConfig = require(Config.EnemyConfig)
local EvolutionConfig = require(Config.EvolutionConfig)
local EventConfig = require(Config.EventConfig)
local LairConfig = require(Config.LairConfig)
local PactConfig = require(Config.PactConfig)
local RelicConfig = require(Config.RelicConfig)
local GunConfig = require(Config.GunConfig)
local GunMeshes = require(Modules.GunMeshes)
local PowerConfig = require(Config.PowerConfig)
local Remotes = require(Modules.Remotes)
local UpgradeConfig = require(Config.UpgradeConfig)
local VFX = require(Modules.VFX)

local AbilityController = require(script.Parent.AbilityController)
local CameraController = require(script.Parent.CameraController)
local GunController = require(script.Parent.GunController)
local LairController = require(script.Parent.LairController)
local MovementController = require(script.Parent.MovementController)
local ViewModelController = require(script.Parent.ViewModelController)

local player = Players.LocalPlayer

local RunHudController = {}

local client: any = nil
local runState: Instance
local gui: ScreenGui
local ui: { [string]: any } = {}
local shownOffer: any = nil
local shownAt = 0
local choosing = false
local choosingRun = 0
local ownClass = "" -- what the panel above the health bar is drawn for
local lastLevel = 1

-- Shown during the first wave.
local CONTROLS = {
	Keys = "F %s   Shift sprint   Space twice double jump   Right click zoom   R reload   T automatic fire   L stats",
	Pad = "L1 %s   Push the stick to sprint   A twice double jump   L2 zoom   X reload   Y automatic fire",
	Touch = "Push the stick to sprint   Jump twice double jump   %s has its own button",
}
-- What takes a card, and which. The D-pad's fourth is only for the fourth class.
local PICKS = {
	[Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3, [Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.DPadLeft] = 1, [Enum.KeyCode.DPadUp] = 2, [Enum.KeyCode.DPadRight] = 3, [Enum.KeyCode.DPadDown] = 4,
}
-- A key already on its way down when cards appear must not take one.
local PICK_DELAY = 0.35

local CENTRE = Enum.TextXAlignment.Center
-- Tall enough for a line along the bottom about evolving.
local CARD_HEIGHT = 114
local EVOLVED = Color3.fromRGB(255, 205, 80)

--========================================================================
-- Pieces
--========================================================================

local function text(name: string, parent: Instance, size: UDim2, position: UDim2, textSize: number, props: any?): TextLabel
	local merged: any = {
		Name = name, Size = size, Position = position, TextSize = textSize,
		Font = Theme.Font.Bold, TextStrokeTransparency = 0.6, Parent = parent,
	}
	for key, value in pairs(props or {}) do
		merged[key] = value
	end
	return Create.Label("", merged)
end

--[[ What this player is holding right now, for the help line: "Keys", "Pad" or "Touch". ]]
local function device(): string
	local last = UserInputService:GetLastInputType()
	if last == Enum.UserInputType.Gamepad1 then
		return "Pad"
	elseif UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		return "Touch"
	end
	return "Keys"
end

--[[ A bar with a fill. Returns the fill, to be resized by scale. ]]
local function bar(name: string, parent: Instance, size: UDim2, position: UDim2, color: Color3): Frame
	local fill = Create.new("Frame", {
		Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, BorderSizePixel = 0,
	}, { Create.Corner(Theme.Radius.Small) }) :: Frame
	Create.new("Frame", {
		Name = name, Size = size, Position = position, BackgroundColor3 = Theme.Color.Backdrop,
		BackgroundTransparency = 0.25, BorderSizePixel = 0, Parent = parent,
	}, { Create.Corner(Theme.Radius.Small), Create.Stroke(Theme.Color.Divider), fill })
	return fill
end

local function build()
	gui = Create.new("ScreenGui", {
		Name = "RunHud", ResetOnSpawn = false, IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}) :: ScreenGui

	-- Top: wave and castle.
	local top = Create.new("Frame", {
		Name = "Top", Size = UDim2.fromOffset(420, 90), Position = UDim2.new(0.5, -210, 0, 14),
		BackgroundTransparency = 1, Parent = gui,
	})
	ui.top = top
	ui.wave = text("Wave", top, UDim2.new(1, 0, 0, 28), UDim2.new(), 24, { Font = Theme.Font.Display, TextXAlignment = CENTRE })
	ui.castleFill = bar("Castle", top, UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 34), Color3.fromRGB(90, 190, 255))
	ui.castleBar = ui.castleFill.Parent
	ui.castle = text("CastleText", top, UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 34), 12, { TextXAlignment = CENTRE, ZIndex = 3 })
	ui.status = text("Status", top, UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 56), 15,
		{ TextXAlignment = CENTRE, TextColor3 = Theme.Color.TextMuted })

	-- Under it: the boss, while there is one.
	local boss = Create.new("Frame", {
		Name = "Boss", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.new(0.44, 0, 0, 50), Position = UDim2.new(0.5, 0, 0, 98),
		BackgroundTransparency = 1, Visible = false, Parent = gui,
	}, { Create.new("UISizeConstraint", { MaxSize = Vector2.new(720, 50) }) })
	ui.boss = boss
	ui.bossName = text("Name", boss, UDim2.new(1, 0, 0, 24), UDim2.new(), 22,
		{ TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = Color3.fromRGB(255, 205, 90) })
	ui.bossFill = bar("Bar", boss, UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 27), Color3.fromRGB(214, 52, 44))
	-- Where the king loses his temper, or the others go on to their next stage.
	ui.bossMarks = {}
	for i = 1, 2 do
		ui.bossMarks[i] = Create.new("Frame", {
			Name = "Mark" .. i, AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(2, 18), Position = UDim2.new(0.5, 0, 0, 27),
			BackgroundColor3 = Color3.fromRGB(255, 205, 90), BackgroundTransparency = 0.35, BorderSizePixel = 0, ZIndex = 3, Parent = boss,
		})
	end

	-- Bottom left: health.
	local left = Create.new("Frame", {
		Name = "Health", Size = UDim2.fromOffset(260, 44), Position = UDim2.new(0, 20, 1, -64),
		BackgroundTransparency = 1, Parent = gui,
	})
	ui.health = text("Text", left, UDim2.new(1, 0, 0, 22), UDim2.new(), 18)
	ui.healthFill = bar("Bar", left, UDim2.new(1, 0, 0, 14), UDim2.fromOffset(0, 26), Theme.Color.Positive)

	-- Above it: your class, what its passive is worth now, and F.
	local class = Create.new("Frame", {
		Name = "Class", Size = UDim2.fromOffset(260, 66), Position = UDim2.new(0, 20, 1, -138),
		BackgroundTransparency = 1, Visible = false, Parent = gui,
	})
	ui.class = class
	ui.className = text("Name", class, UDim2.new(1, 0, 0, 20), UDim2.new(), 17, { Font = Theme.Font.Display })
	ui.classStatus = text("Status", class, UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 20), 13,
		{ TextColor3 = Theme.Color.TextMuted })
	ui.ability = text("Ability", class, UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 40), 14)
	ui.abilityFill = bar("AbilityBar", class, UDim2.new(1, 0, 0, 6), UDim2.fromOffset(0, 58), Color3.new(1, 1, 1))

	-- Above that: the relics you carry and what they do.
	ui.relic = text("Relic", gui, UDim2.fromOffset(420, 34), UDim2.new(0, 20, 1, -178), 14, { TextWrapped = true })

	-- And the pacts you have made.
	ui.pacts = text("Pacts", gui, UDim2.fromOffset(420, 18), UDim2.new(0, 20, 1, -160), 14, { RichText = true })

	-- Ammo and charge are written on the things themselves; see drawTags.
	ui.tags = Create.new("Frame", {
		Name = "Tags", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = gui,
	})
	ui.gunTags = {}
	ui.powerTags = {}
	ui.auto = text("Auto", gui, UDim2.fromOffset(120, 18), UDim2.new(0.5, -60, 0.5, 34), 13,
		{ TextXAlignment = CENTRE, TextColor3 = Theme.Color.Warning })

	-- Crosshair.
	local cross = Create.new("Frame", {
		Name = "Crosshair", Size = UDim2.fromOffset(0, 0), Position = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 1, Parent = gui,
	})
	ui.cross = cross
	ui.arms = {}
	for i = 1, 4 do
		local upright = i <= 2
		ui.arms[i] = Create.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0,
			Size = if upright then UDim2.fromOffset(2, 9) else UDim2.fromOffset(9, 2),
			BackgroundColor3 = Color3.new(1, 1, 1), Parent = cross,
		}, { Create.Stroke(Color3.new(0, 0, 0), 1, 0.6) })
	end
	-- All that is left of it while zoomed in.
	ui.dot = Create.new("Frame", {
		Name = "Dot", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(3, 3), BorderSizePixel = 0,
		BackgroundColor3 = Color3.new(1, 1, 1), Visible = false, Parent = cross,
	}, { Create.Corner(Theme.Radius.Pill) })
	-- Lights up when F would catch on something.
	ui.hookRing = Create.new("Frame", {
		Name = "HookRing", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(40, 40),
		BackgroundTransparency = 1, Parent = cross,
	}, { Create.Corner(Theme.Radius.Pill) })
	ui.hookStroke = Create.Stroke(Color3.fromRGB(150, 215, 255), 2, 1)
	ui.hookStroke.Parent = ui.hookRing
	ui.hit = {}
	for i = 1, 4 do
		local angle = math.rad(45 + 90 * (i - 1))
		ui.hit[i] = Create.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(11, 2), BorderSizePixel = 0,
			Position = UDim2.fromOffset(math.cos(angle) * 14, math.sin(angle) * 14),
			Rotation = 45 + 90 * (i - 1), BackgroundTransparency = 1, Parent = cross,
		})
	end

	-- Bottom middle: level.
	local level = Create.new("Frame", {
		Name = "Level", Size = UDim2.new(0.36, 0, 0, 34), Position = UDim2.new(0.32, 0, 1, -46),
		BackgroundTransparency = 1, Parent = gui,
	})
	ui.level = text("Text", level, UDim2.new(1, 0, 0, 18), UDim2.new(), 15, { TextXAlignment = CENTRE })
	ui.levelFill = bar("Bar", level, UDim2.new(1, 0, 0, 10), UDim2.fromOffset(0, 21), Color3.fromRGB(70, 190, 255))

	ui.prompt = text("Prompt", gui, UDim2.new(1, 0, 0, 26), UDim2.new(0, 0, 1, -82), 16,
		{ TextXAlignment = CENTRE, TextColor3 = Theme.Color.TextMuted })
	ui.banner = text("Banner", gui, UDim2.new(1, 0, 0, 60), UDim2.fromScale(0, 0.2), 46,
		{ TextXAlignment = CENTRE, Font = Theme.Font.Display, TextTransparency = 1, TextStrokeTransparency = 1 })

	-- Cards: low and small, so the fight stays in view.
	ui.cards = Create.new("Frame", {
		Name = "Cards", AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(860, 32 + CARD_HEIGHT),
		Position = UDim2.new(0.5, 0, 1, -58), BackgroundTransparency = 1, Visible = false, ZIndex = 10, Parent = gui,
	})
	ui.cardTitle = text("Title", ui.cards, UDim2.new(1, 0, 0, 26), UDim2.new(), 20,
		{ TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = Theme.Color.Warning })
	ui.cardRow = Create.new("Frame", {
		Name = "Row", Size = UDim2.new(1, 0, 0, CARD_HEIGHT), Position = UDim2.fromOffset(0, 32),
		BackgroundTransparency = 1, Parent = ui.cards,
	})
	ui.cardScale = Create.new("UIScale", { Parent = ui.cards })

	-- Class picker: nothing is happening yet, so it can take the whole screen.
	ui.classes = Create.new("Frame", {
		Name = "Classes", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Color.Backdrop,
		BackgroundTransparency = 0.35, Visible = false, ZIndex = 15, Parent = gui,
	})
	ui.classBox = Create.new("Frame", {
		Name = "Box", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(1272, 440), BackgroundTransparency = 1, Parent = ui.classes,
	}, { Create.new("UIScale", { Name = "Fit" }) })
	text("Title", ui.classBox, UDim2.new(1, 0, 0, 44), UDim2.new(), 34,
		{ TextXAlignment = CENTRE, Font = Theme.Font.Display }).Text = "CHOOSE YOUR CLASS"
	text("Hint", ui.classBox, UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 44), 15,
		{ TextXAlignment = CENTRE, TextColor3 = Theme.Color.TextMuted }).Text = "Press 1, 2, 3 or 4. Any class can use any gun."

	-- End screen.
	ui.ended = Create.new("Frame", {
		Name = "Ended", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(30, 6, 8),
		BackgroundTransparency = 0.35, Visible = false, ZIndex = 20, Parent = gui,
	})
	text("Title", ui.ended, UDim2.new(1, 0, 0, 60), UDim2.new(0, 0, 0.5, -90), 52,
		{ TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = Theme.Color.Negative }).Text = "THE CASTLE HAS FALLEN"
	ui.endedText = text("Body", ui.ended, UDim2.new(1, 0, 0, 30), UDim2.fromScale(0, 0.5), 22, { TextXAlignment = CENTRE })

	local playerGui = player:WaitForChild("PlayerGui")
	local old = playerGui:FindFirstChild("RunHud")
	if old then
		old:Destroy()
	end
	gui.Parent = playerGui
end

--========================================================================
-- Cards
--========================================================================

local function choose(index: number)
	if not shownOffer or not shownOffer[index] or os.clock() - shownAt < PICK_DELAY then
		return
	end
	-- Cleared at once, so a double press cannot also take from the next offer.
	shownOffer = nil
	ui.cards.Visible = false
	VFX.Sound("Pick", Workspace.CurrentCamera)
	;(Remotes.Get("PickRequest") :: RemoteEvent):FireServer(index)
end

local function chooseClass(index: number)
	local id = ClassConfig.Order[index]
	if not choosing or not id or os.clock() - shownAt < PICK_DELAY then
		return
	end
	choosing = false
	ui.classes.Visible = false
	VFX.Sound("Pick", Workspace.CurrentCamera)
	;(Remotes.Get("ClassRequest") :: RemoteEvent):FireServer(id)
end

--[[ The card's picture: the real model, side on. ]]
local function preview(mesh: string, parent: Instance, tint: Color3?, size: UDim2?, position: UDim2?)
	local viewport = Create.new("ViewportFrame", {
		Size = size or UDim2.fromOffset(104, 76), Position = position or UDim2.fromOffset(6, 10), BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(170, 170, 180), LightColor = Color3.new(1, 1, 1),
		LightDirection = Vector3.new(-1, -1, -0.5), Parent = parent,
	}) :: ViewportFrame
	local model = Instance.new("Model")
	for _, part in ipairs(GunMeshes.Copy(mesh, 1, CFrame.identity, tint)) do
		part.Anchored = true
		part.Parent = model
	end
	model.Parent = viewport

	local centre, extents = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	-- Side on, from slightly above, far enough back to fit the longest gun.
	local away = math.max(extents.Z, extents.Y * 1.4) * 1.5 + 0.6
	local from = Vector3.new(away, away * 0.18, -away * 0.25)
	camera.CFrame = CFrame.lookAt(centre.Position + from, centre.Position)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

local function drawClasses()
	for _, child in ipairs(ui.classBox:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	local width, gap = 300, 24
	local total = #ClassConfig.Order * width + (#ClassConfig.Order - 1) * gap
	for index, id in ipairs(ClassConfig.Order) do
		local class = ClassConfig.Get(id) :: ClassConfig.Class
		local gun = GunConfig.Get(class.Gun) :: GunConfig.Gun
		local button = Create.new("TextButton", {
			Name = id, Text = "", AutoButtonColor = true, BorderSizePixel = 0,
			Size = UDim2.fromOffset(width, 350), Position = UDim2.new(0.5, -total / 2 + (index - 1) * (width + gap), 0, 84),
			BackgroundColor3 = Theme.Color.Panel, BackgroundTransparency = 0.05, Parent = ui.classBox,
		}, { Create.Corner(Theme.Radius.Medium), Create.Stroke(class.Color, 2, 0.1) }) :: TextButton

		local wide = UDim2.new(1, -36, 0, 20)
		local function heading(message: string, y: number)
			text("Heading", button, wide, UDim2.fromOffset(18, y), 12, { TextColor3 = class.Color }).Text = message
		end
		local function body(message: string, y: number, tall: number)
			text("Body", button, UDim2.new(1, -36, 0, tall), UDim2.fromOffset(18, y), 15, {
				Font = Theme.Font.Medium, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top,
			}).Text = message
		end
		text("Key", button, UDim2.fromOffset(34, 34), UDim2.new(1, -46, 0, 12), 28,
			{ Font = Theme.Font.Display, TextXAlignment = CENTRE }).Text = tostring(index)
		text("Name", button, UDim2.new(1, -60, 0, 34), UDim2.fromOffset(18, 12), 28,
			{ Font = Theme.Font.Display, TextColor3 = class.Color }).Text = string.upper(class.Name)
		preview(class.Gun, button, nil, UDim2.new(1, -36, 0, 104), UDim2.fromOffset(18, 48))
		heading("STARTS WITH THE " .. string.upper(gun.Name), 154)
		body(class.Passive, 176, 78)
		heading("F   " .. string.upper(class.Ability.Name), 256)
		body(class.Ability.Blurb, 278, 62)

		button.Activated:Connect(function()
			chooseClass(index)
		end)
	end
end

--[[ Only for someone who joins once a run has started, until they have a class. ]]
local function showClasses()
	local loadout = client.Loadout
	local phase = runState:GetAttribute("Phase")
	local up = loadout.Run > 0 and loadout.Class == nil and (phase == "Starting" or phase == "Wave")
	-- A second run is a new choice, even if the last one was never answered.
	if up and choosingRun ~= loadout.Run then
		choosingRun = loadout.Run
		choosing = true
		shownAt = os.clock()
		drawClasses()
	elseif not up then
		choosing = false
	end
	ui.classes.Visible = choosing
end

--[[ The line along the bottom of a card: what it could lead to, if anything. ]]
local function pathOf(card: any): string?
	local needed = EvolutionConfig.MarkFor(client.Loadout)
	if card.Kind == "Pact" then
		return nil
	elseif card.Kind == "Gun" or card.Kind == "Mark" then
		local evolution = EvolutionConfig.For(card.Id)
		if evolution and EvolutionConfig.CanReach(card.Mark or 1, client.Loadout) then
			local need = EvolutionConfig.NeedName(evolution)
			local has = EvolutionConfig.HasNeed(evolution, client.Loadout)
			return if has and (card.Mark or 1) >= needed then "Then evolves: " .. evolution.Name
				elseif has then string.format("Mark %d = %s", needed, evolution.Name)
				else string.format("Mark %d + %s = %s", needed, need, evolution.Name)
		end
	elseif card.Kind ~= "Evolve" then
		local gun = EvolutionConfig.WaitingFor(card.Id, client.Loadout)
		if gun and EvolutionConfig.CanReach(gun.Mark, client.Loadout) then
			local name = (GunConfig.Get(gun.Id) :: GunConfig.Gun).Name
			return if gun.Mark >= needed then "Evolves your " .. name
				else string.format("Evolves your %s at Mark %d", name, needed)
		end
	end
	return nil
end

local function drawCards(offer: { any })
	for _, child in ipairs(ui.cardRow:GetChildren()) do
		child:Destroy()
	end

	local width, gap = 276, 14
	local total = #offer * width + (#offer - 1) * gap
	for index, card in ipairs(offer) do
		local title, blurb, tag, color
		local picture: string?, tint: Color3? = nil, nil
		local evolves = card.Kind == "Evolve"
		local pact = if card.Kind == "Pact" then PactConfig.Get(card.Id) else nil
		if pact then
			title, blurb, color, tag = pact.Name, pact.Blurb, pact.Color, "PACT  " .. (if pact.Rules then "CHANGES THE RULES" else "FOR THE WHOLE RUN")
		elseif evolves then
			title, blurb = GunConfig.NameOf(card.Id, card.Element), (GunConfig.Get(card.Id) :: GunConfig.Gun).Blurb
			color, picture, tag = EVOLVED, card.Id, "EVOLUTION"
			tint = GunConfig.ColorOf(card.Id, card.Element)
		elseif card.Kind == "Gun" or card.Kind == "Mark" then
			local gun = GunConfig.Get(card.Id) :: GunConfig.Gun
			local element = ElementConfig.Get(card.Element)
			title, color = GunConfig.NameOf(card.Id, card.Element), GunConfig.ColorOf(card.Id, card.Element)
			blurb, picture, tint = gun.Blurb, card.Id, color
			if card.Kind == "Mark" then
				tag = "MARK " .. card.Mark
				blurb = string.format("One you carry gets stronger: +%d%% damage", GunConfig.DamagePerMark * 100)
			else
				local have = 0
				for _, owned in ipairs(client.Loadout.Guns) do
					have += if owned.Id == card.Id then 1 else 0
				end
				if PactConfig.Rule(client.Loadout, "DoubleGuns") and #client.Loadout.Guns < GunConfig.MaxGuns - 1 then
					title ..= " x2"
				end
				tag = if have > 0 then "ANOTHER ONE" elseif gun.Book then "SPELL BOOK" else "NEW GUN"
				if element then
					tag ..= "  " .. element.Name
					-- A book's own words already say what it does.
					blurb = if gun.Element then blurb else element.Blurb
				end
			end
		elseif card.Kind == "Power" then
			local power = PowerConfig.Get(card.Id) :: PowerConfig.Power
			title, blurb, color, picture = power.Name, power.Blurb, power.Color, power.Thrown
			if card.Mark > 1 then
				tag = "MARK " .. card.Mark
				blurb = string.format("+%d%% damage", PowerConfig.DamagePerMark * 100)
					.. (if card.Mark == 3 or card.Mark == 5 then ", and one more each time" else "")
			else
				tag = "FIRES BY ITSELF"
			end
		else
			local upgrade = UpgradeConfig.Get(card.Id) :: UpgradeConfig.Upgrade
			title, blurb, color = upgrade.Name, upgrade.Blurb, upgrade.Color
			tag = string.format("UPGRADE  %d/%d", (client.Loadout.Upgrades[card.Id] or 0) + 1, upgrade.Max)
		end

		local button = Create.new("TextButton", {
			Name = "Card" .. index, Text = "", AutoButtonColor = true, BorderSizePixel = 0,
			Size = UDim2.fromOffset(width, CARD_HEIGHT),
			Position = UDim2.new(0.5, -total / 2 + (index - 1) * (width + gap), 0, 0),
			BackgroundColor3 = Theme.Color.Panel, BackgroundTransparency = 0.12, Parent = ui.cardRow,
		}, { Create.Corner(Theme.Radius.Medium), Create.Stroke(if evolves then EVOLVED else color, if evolves then 4 else 2, if evolves then 0 else 0.2) }) :: TextButton

		local left = 58
		if picture then
			left = 114
			preview(picture, button, tint)
		else
			Create.new("Frame", {
				Size = UDim2.fromOffset(24, 24), Position = UDim2.fromOffset(18, 36), Rotation = 45,
				BackgroundColor3 = color, BorderSizePixel = 0, Parent = button,
			}, { Create.Corner(Theme.Radius.Small) })
		end
		local wide = UDim2.new(1, -left - 8, 0, 20)
		text("Tag", button, wide, UDim2.fromOffset(left, 8), 12, { TextColor3 = color }).Text = tag
		-- "Charged Siege Cannon" is longer than there is room for at full size.
		text("Title", button, wide, UDim2.fromOffset(left, 26), 18, { TextScaled = true }).Text = title
		text("Blurb", button, UDim2.new(1, -left - 8, 0, if pact then 60 else 38), UDim2.fromOffset(left, 49), 13, {
			Font = Theme.Font.Medium, TextColor3 = Theme.Color.TextMuted, TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
		}).Text = blurb
		local path = pathOf(card)
		if path then
			text("Path", button, UDim2.new(1, -16, 0, 15), UDim2.fromOffset(8, CARD_HEIGHT - 21), 13, {
				TextColor3 = EVOLVED, TextScaled = true, TextXAlignment = CENTRE,
			}).Text = path
		end
		text("Key", button, UDim2.fromOffset(30, 24), UDim2.new(1, -34, 0, 6), 20, {
			Font = Theme.Font.Display, TextXAlignment = CENTRE,
		}).Text = tostring(index)

		button.Activated:Connect(function()
			choose(index)
		end)
	end
end

local function showOffer()
	showClasses()
	local offer = client.Loadout.Offer
	if offer == shownOffer then
		return
	end
	shownOffer = offer
	local up = offer ~= nil and #offer > 0
	ui.cards.Visible = up
	if up then
		shownAt = os.clock()
		drawCards(offer)
	end
end

--========================================================================
-- Live values
--========================================================================

-- Were you in a lair when the boss bar was last drawn?
local wasInside = false

local function drawRun()
	local phase = runState:GetAttribute("Phase")
	local wave = runState:GetAttribute("Wave") or 1
	local health = runState:GetAttribute("CastleHealth") or 0
	local max = math.max(runState:GetAttribute("CastleMax") or 1, 1)

	-- Nothing to defend in the lobby.
	local fighting = phase ~= "Lobby" and phase ~= "Waiting"
	ui.castle.Visible = fighting
	ui.castleBar.Visible = fighting
	ui.castle.Text = string.format("CASTLE WARD  %d / %d", math.ceil(health), max)
	ui.castleFill.Size = UDim2.fromScale(math.clamp(health / max, 0, 1), 1)
	ui.castleFill.BackgroundColor3 = Theme.Color.Negative:Lerp(Color3.fromRGB(90, 190, 255), math.clamp(health / max, 0, 1))
	ui.wave.Text = if not fighting then "" elseif runState:GetAttribute("Horde") and (runState:GetAttribute("Boss") or "") ~= "" then string.format("WAVE %d  THE %s", wave, string.upper(runState:GetAttribute("Boss"))) else "WAVE " .. wave
	ui.wave.TextColor3 = if runState:GetAttribute("Horde") then Theme.Color.Warning else Theme.Color.Text

	local boss, angry = runState:GetAttribute("Boss") or "", runState:GetAttribute("BossAngry") == true
	local bossHealth, kind = runState:GetAttribute("BossHealth") or 0, runState:GetAttribute("BossKind") or ""
	-- In a lair, its boss is the one that matters.
	wasInside = LairController.Inside()
	local lair = LairConfig.Get(runState:GetAttribute("Lair"))
	if lair and wasInside and runState:GetAttribute("LairPhase") == "Fight" then
		boss, angry = (EnemyConfig.Get(lair.Boss) :: EnemyConfig.EnemyDefinition).Name, runState:GetAttribute("LairAngry") == true
		bossHealth, kind = runState:GetAttribute("LairHealth") or 0, lair.Boss
	end
	ui.boss.Visible = boss ~= "" and phase == "Wave"
	ui.bossName.Text = string.upper(boss) .. (if angry then "  ENRAGED" else "")
	ui.bossFill.Size = UDim2.fromScale(math.clamp(bossHealth, 0, 1), 1)
	ui.bossFill.BackgroundColor3 = if angry then Color3.fromRGB(255, 96, 30) else Color3.fromRGB(214, 52, 44)
	local definition = EnemyConfig.Get(kind)
	local stages = definition and definition.Boss and (definition.Boss :: any).Stages or { 0.5 }
	for i, mark in ipairs(ui.bossMarks) do
		mark.Visible = stages[i] ~= nil and bossHealth > stages[i]
		mark.Position = UDim2.new(stages[i] or 0, 0, 0, 27)
	end

	local level = runState:GetAttribute("Level") or 1
	local experience = runState:GetAttribute("Experience") or 0
	local needed = math.max(runState:GetAttribute("ExperienceNeeded") or 1, 1)
	ui.level.Text = "LEVEL " .. level
	ui.levelFill.Size = UDim2.fromScale(math.clamp(experience / needed, 0, 1), 1)

	ui.ended.Visible = phase == "Ended"
	if phase == "Ended" then
		ui.endedText.Text = string.format("You held until wave %d. Back to the island in a moment.", wave)
	end
end

type Tag = { Frame: Frame, Text: TextLabel, Fill: Frame }

--[[ A small number with a bar under it, centred on a point. ]]
local function makeTag(name: string, color: Color3): Tag
	local frame = Create.new("Frame", {
		Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(46, 24),
		BackgroundTransparency = 1, Parent = ui.tags,
	}) :: Frame
	local label = text("Text", frame, UDim2.new(1, 0, 0, 17), UDim2.new(), 16, {
		TextXAlignment = CENTRE, Font = Theme.Font.Display, TextStrokeTransparency = 0.25,
	})
	return { Frame = frame, Text = label, Fill = bar("Bar", frame, UDim2.new(1, 0, 0, 5), UDim2.fromOffset(0, 18), color) }
end

--[[ Ammo on each gun and charge under each power, wherever they are on screen. ]]
local function drawTags(hidden: boolean)
	ui.tags.Visible = not hidden
	local guns = GunController.GetGuns()
	for slot = 1, math.max(#guns, #ui.gunTags) do
		local gun = guns[slot]
		local tag: Tag? = ui.gunTags[slot]
		if gun and not tag then
			tag = makeTag("Gun" .. slot, Color3.new(1, 1, 1))
			ui.gunTags[slot] = tag
		end
		if tag then
			local at = gun and ViewModelController.GunLabel(slot)
			tag.Frame.Visible = at ~= nil
			if gun and at then
				-- Never pushed off the edge by zooming or a narrow screen.
				tag.Frame.Position = UDim2.fromScale(math.clamp(at.X, 0.03, 0.97), math.clamp(at.Y, 0.05, 0.965))
				-- One that never runs out has nothing to count.
				local endless = (GunConfig.Get(gun.Id) :: GunConfig.Gun).Endless
				tag.Text.Text = if gun.Reload or endless then "" else tostring(gun.Ammo)
				tag.Text.TextColor3 = if gun.Ammo <= gun.Magazine * 0.25 then Theme.Color.Negative else Theme.Color.Text
				tag.Fill.BackgroundColor3 = if gun.Reload then Theme.Color.Warning else GunConfig.ColorOf(gun.Id, gun.Element)
				tag.Fill.Size = UDim2.fromScale(gun.Reload or gun.Ammo / gun.Magazine, 1)
			end
		end
	end

	for _, id in ipairs(PowerConfig.Order) do
		local at = ViewModelController.PowerLabel(id)
		local tag: Tag? = ui.powerTags[id]
		if at and not tag then
			tag = makeTag(id, (PowerConfig.Get(id) :: PowerConfig.Power).Color)
			ui.powerTags[id] = tag
		end
		if tag then
			tag.Frame.Visible = at ~= nil
			if at then
				tag.Frame.Position = UDim2.fromScale(math.clamp(at.X, 0.03, 0.97), math.clamp(at.Y, 0.05, 0.965))
				tag.Fill.Size = UDim2.fromScale(ViewModelController.Charge(id), 1)
			end
		end
	end
end

--[[ Your class, what its passive adds up to right now, and F. ]]
local function drawClass()
	local class = ClassConfig.Get(client.Loadout.Class)
	ui.class.Visible = class ~= nil and not choosing
	if not class then
		return
	end
	if ownClass ~= class.Id then
		ownClass = class.Id
		ui.className.Text = string.upper(class.Name)
		ui.className.TextColor3 = class.Color
	end
	ui.classStatus.Text = class.Status(client.Stats, client.Loadout)
	local active, charge = AbilityController.Active(), AbilityController.Charge()
	ui.ability.Text = "F  " .. string.upper(class.Ability.Name)
	ui.ability.TextColor3 = if active > 0 or charge >= 1 then Theme.Color.Text else Theme.Color.TextMuted
	ui.abilityFill.BackgroundColor3 = if active > 0 then Theme.Color.Warning else class.Color
	ui.abilityFill.Size = UDim2.fromScale(if active > 0 then active else charge, 1)
end

local hookCheckAt = 0

local function step()
	local now = os.clock()

	-- Status line: the countdown needs a clock, not just attribute changes.
	local phase = runState:GetAttribute("Phase")
	local endsAt = runState:GetAttribute("PhaseEndsAt") or 0
	if phase == "Wave" then
		ui.status.Text = string.format("%s%d enemies   next wave in %d",
			if (runState:GetAttribute("Relief") or 0) > 0 then "The horde falters   " else "", runState:GetAttribute("Remaining") or 0, math.max(math.ceil(endsAt - Workspace:GetServerTimeNow()), 0))
	elseif phase == "Starting" and endsAt > 0 then
		ui.status.Text = string.format("Keep them out of the castle. They are coming in %d", math.max(math.ceil(endsAt - Workspace:GetServerTimeNow()), 0))
	else
		ui.status.Text = ""
	end
	drawClass()
	if LairController.Inside() ~= wasInside then
		drawRun()
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local health, max = 0, 100
	if humanoid then
		health, max = humanoid.Health, math.max(humanoid.MaxHealth, 1)
	end
	ui.health.Text = string.format("%d / %d", math.ceil(health), math.floor(max))
	ui.healthFill.Size = UDim2.fromScale(math.clamp(health / max, 0, 1), 1)

	drawTags(phase == "Ended" or health <= 0)
	ui.auto.Text = if GunController.IsAutomatic() then (if device() == "Keys" then "AUTO FIRE  (T)" else "AUTO FIRE") else ""

	ui.cross.Visible = phase ~= "Ended" and not choosing
	local aiming = CameraController.IsAiming()
	ui.dot.Visible = aiming
	for _, arm in ipairs(ui.arms) do
		arm.Visible = not aiming
	end
	local open = 6 + GunController.GetSpread() * 5
	ui.arms[1].Position = UDim2.fromOffset(0, -open)
	ui.arms[2].Position = UDim2.fromOffset(0, open)
	ui.arms[3].Position = UDim2.fromOffset(-open, 0)
	ui.arms[4].Position = UDim2.fromOffset(open, 0)

	-- A long raycast, so ten times a second rather than every frame.
	if now >= hookCheckAt then
		hookCheckAt = now + 0.1
		local class = ClassConfig.Get(client.Loadout.Class)
		local ready = class ~= nil and class.Ability.Id == "Grapple" and MovementController.GrappleCooldown() <= 0
		local target = ready and not MovementController.IsGrappling() and MovementController.FindHook()
		ui.hookStroke.Transparency = if target then 0.25 else 1
	end

	local picks = client.Loadout.Picks
	local first = client.Loadout.Offer and client.Loadout.Offer[1]
	local dealing = first ~= nil and first.Kind == "Pact"
	ui.cardTitle.Text = if dealing then "MAKE A PACT   it lasts the whole run"
		elseif picks > 1 then string.format("LEVEL UP   take a card   (%d waiting)", picks) else "LEVEL UP   take a card"
	if device() == "Pad" then
		ui.cardTitle.Text ..= "   (D-pad left, up, right)"
	end
	local class = ClassConfig.Get(client.Loadout.Class)
	local help = class and runState:GetAttribute("Wave") == 1 and phase ~= "Ended" and not ui.cards.Visible
	ui.prompt.Text = if class and help then string.format(CONTROLS[device()], if device() == "Touch" then class.Ability.Name else string.lower(class.Ability.Name)) else ""
end

local hitToken = 0
local function showHit(killed: boolean)
	hitToken += 1
	local token = hitToken
	for _, arm in ipairs(ui.hit) do
		arm.BackgroundColor3 = if killed then Theme.Color.Negative else Color3.new(1, 1, 1)
		arm.BackgroundTransparency = 0
	end
	task.delay(if killed then 0.22 else 0.09, function()
		if token == hitToken then
			for _, arm in ipairs(ui.hit) do
				arm.BackgroundTransparency = 1
			end
		end
	end)
end

local bannerToken = 0
local function banner(message: string, color: Color3)
	bannerToken += 1
	local token = bannerToken
	ui.banner.Text = message
	ui.banner.TextColor3 = color
	TweenService:Create(ui.banner, TweenInfo.new(0.15), { TextTransparency = 0, TextStrokeTransparency = 0.4 }):Play()
	task.delay(1.6, function()
		if token == bannerToken then
			TweenService:Create(ui.banner, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

-- What was in each slot last time.
local lastGuns: { string } = {}

--[[ Says so when one of your guns has just evolved. ]]
local function noticeEvolved()
	for slot, owned in ipairs(client.Loadout.Guns) do
		local gun = GunConfig.Get(owned.Id)
		if gun and gun.Base and lastGuns[slot] ~= owned.Id then
			banner(string.upper(gun.Name), EVOLVED)
			VFX.Sound("LevelUp", Workspace.CurrentCamera)
		end
	end
	table.clear(lastGuns)
	for slot, owned in ipairs(client.Loadout.Guns) do
		lastGuns[slot] = owned.Id
	end
end

-- Relics already announced.
local toldRelics = 0

local function noticeRelic()
	local relics: { string } = client.Loadout.Relics or {}
	local lines = {}
	for _, id in ipairs(relics) do
		local relic = RelicConfig.Get(id)
		if relic then
			table.insert(lines, string.upper(relic.Name) .. "\n" .. relic.Short)
			ui.relic.TextColor3 = relic.Color
		end
	end
	ui.relic.Text = table.concat(lines, "\n")
	if #relics > toldRelics then
		local relic = RelicConfig.Get(relics[#relics])
		if relic then
			banner(string.upper(relic.Name), relic.Color)
			VFX.Sound("LevelUp", Workspace.CurrentCamera)
		end
	end
	toldRelics = #relics
end

-- Pacts already announced.
local toldPacts = 0

local function noticePact()
	local pacts: { string } = client.Loadout.Pacts or {}
	local names = {}
	for _, id in ipairs(pacts) do
		local pact = PactConfig.Get(id)
		if pact then
			table.insert(names, string.format('<font color="#%s">%s</font>', pact.Color:ToHex(), string.upper(pact.Name)))
		end
	end
	ui.pacts.Text = table.concat(names, "   ")
	-- Above the relics, if there are any.
	ui.pacts.Position = UDim2.new(0, 20, 1, if ui.relic.Text == "" then -160 else -198)
	if #pacts > toldPacts then
		local pact = PactConfig.Get(pacts[#pacts])
		if pact then
			banner(string.upper(pact.Name), pact.Color)
			VFX.Sound("LevelUp", Workspace.CurrentCamera)
		end
	end
	toldPacts = #pacts
end

-- The time to the next wave can move, but a wave is only announced once.
local toldWave = 0
local lairPhase = ""

local function noticeLair()
	local lair = LairConfig.Get(runState:GetAttribute("Lair"))
	local phase = runState:GetAttribute("LairPhase") or ""
	if phase == lairPhase then
		return
	end
	if lair and phase == "Open" and lairPhase == "" then
		banner(lair.Opens, lair.Color)
		VFX.Sound("Roar", Workspace.CurrentCamera)
	elseif lair and phase == "Relic" then
		banner(lair.Take, lair.Color)
	elseif phase == "" and lairPhase == "Open" and runState:GetAttribute("Phase") == "Wave" then
		banner("THE CAMP HAS CLOSED", Theme.Color.TextMuted)
	end
	lairPhase = phase
end

local townPhase = ""
local catapults = 0

local function noticeTown()
	local event = EventConfig.Get(runState:GetAttribute("Town"))
	local phase = runState:GetAttribute("TownPhase") or ""
	if phase == townPhase then
		return
	end
	townPhase = phase
	if not event then
		return
	end
	if phase == "On" then
		banner(event.Opens, event.Color)
		VFX.Sound("Roar", Workspace.CurrentCamera)
	elseif phase == "Won" then
		banner(event.Won .. "\n" .. event.Prize, event.Color)
		VFX.Sound("LevelUp", Workspace.CurrentCamera)
	elseif phase == "Lost" then
		banner(event.Lost, Theme.Color.Negative)
	end
end

local function onRunChanged(name: string)
	drawRun()
	if name == "PhaseEndsAt" and runState:GetAttribute("Phase") == "Wave" then
		-- Written last when a wave begins, so the wave number is already right.
		local wave = runState:GetAttribute("Wave") or 1
		if wave == toldWave then
			return
		end
		toldWave = wave
		banner("WAVE " .. wave, Theme.Color.Text)
	elseif name == "Boss" and (runState:GetAttribute("Boss") or "") ~= "" then
		-- Right behind the wave's own banner, and takes its place.
		banner("THE " .. string.upper(runState:GetAttribute("Boss")) .. " IS COMING", Theme.Color.Warning)
	elseif name == "BossStage" and (runState:GetAttribute("BossStage") or 1) > 1 then
		local definition = EnemyConfig.Get(runState:GetAttribute("BossKind") or "")
		local cries = definition and definition.Boss and definition.Boss.Cries
		banner(cries and cries[runState:GetAttribute("BossStage") - 1]
			or "THE " .. string.upper(runState:GetAttribute("Boss") or "") .. " IS ENRAGED", Theme.Color.Negative)
	elseif name == "LairAngry" and runState:GetAttribute("LairAngry") and LairController.Inside() then
		banner("THE GOBLIN KING IS ENRAGED", Theme.Color.Negative)
	elseif name == "Catapults" then
		local count = runState:GetAttribute("Catapults") or 0
		if count > catapults then
			banner("A CATAPULT IS IN THE FIELD", Theme.Color.Warning)
		elseif count < catapults and runState:GetAttribute("Phase") == "Wave" then
			banner("CATAPULT DESTROYED", Theme.Color.Text)
		end
		catapults = count
	elseif name == "LairPhase" then
		noticeLair()
	elseif name == "TownPhase" then
		noticeTown()
	elseif name == "Phase" then
		showClasses()
		if runState:GetAttribute("Phase") ~= "Wave" then
			toldWave = 0
		end
	elseif name == "Level" then
		local level = runState:GetAttribute("Level") or 1
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if level > lastLevel and root then
			VFX.Sound("LevelUp", root)
			VFX.GroundRing(root.Position - Vector3.new(0, 2.8, 0), Color3.fromRGB(110, 210, 255), 12, 0.5)
		end
		lastLevel = level
	end
end

function RunHudController.Start(clientState: any)
	client = clientState
	runState = ReplicatedStorage:WaitForChild("RunState")
	lastLevel = runState:GetAttribute("Level") or 1
	build()

	runState.AttributeChanged:Connect(onRunChanged)
	drawRun()
	client.LoadoutChanged:Connect(showOffer)
	client.LoadoutChanged:Connect(noticeEvolved)
	client.LoadoutChanged:Connect(noticeRelic)
	client.LoadoutChanged:Connect(noticePact)
	noticeRelic()
	noticePact()
	showOffer()

	UserInputService.InputBegan:Connect(function(input, processed)
		local index = PICKS[input.KeyCode]
		if index and not processed then
			if choosing then
				chooseClass(index)
			else
				choose(index)
			end
		end
	end)
	-- The pictures on the class cards need the models, which may come later.
	GunMeshes.Ready:Connect(function(name)
		for _, id in ipairs(ClassConfig.Order) do
			if choosing and (ClassConfig.Get(id) :: ClassConfig.Class).Gun == name then
				drawClasses()
			end
		end
	end)

	GunController.HitConfirmed:Connect(showHit)

	local function rescale()
		ui.cardScale.Scale = math.clamp(gui.AbsoluteSize.X / 900, 0.55, 1)
		ui.classBox.Fit.Scale = math.clamp(math.min(gui.AbsoluteSize.X / 1320, gui.AbsoluteSize.Y / 470), 0.4, 1.25)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)
	rescale()

	RunService.RenderStepped:Connect(step)
end

return RunHudController
