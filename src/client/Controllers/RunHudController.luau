--!strict
--[[
	RunHudController — everything on screen about the run: castle, wave, health,
	ammo, crosshair, the class picker, the level-up choices and the end screen.

	The fight screen is kept bare on purpose; the user asked for it to be as limited
	as an old console game. Before adding to it, ask whether it belongs on the page
	you hold Tab for instead (BuildController). Each class has a screen of its own, Skin,
	with the same few things on it. Until its pictures have loaded, or without a class, it is
	the plain one built here, whose look is Worn and Theme.Worn.

	In the lobby LobbyController does the talking. Joining a run already under way
	opens with the classes side by side: a number key picks one.
	Levelling up shows three choices along the bottom without stopping the fight:
	1, 2 or 3 takes one, or a tap on a touch screen. They wait until you do.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local RunPhase = require(Modules.RunPhase)
local Config = ReplicatedStorage:WaitForChild("Config")
local UIModules = Modules:WaitForChild("UI")

local Create = require(UIModules.Create)
local Theme = require(UIModules.Theme)
local Skin = require(UIModules.Skin)
local Worn = require(UIModules.Worn)
local CharmConfig = require(Config.CharmConfig)
local ClassConfig = require(Config.ClassConfig)
local DifficultyConfig = require(Config.DifficultyConfig)
local ElementConfig = require(Config.ElementConfig)
local EnemyConfig = require(Config.EnemyConfig)
local EventConfig = require(Config.EventConfig)
local EvolutionConfig = require(Config.EvolutionConfig)
local HudConfig = require(Config.HudConfig)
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
local BuildController = require(script.Parent.BuildController)
local CameraController = require(script.Parent.CameraController)
local GunController = require(script.Parent.GunController)
local HitController = require(script.Parent.HitController)
local DifficultyController = require(script.Parent.DifficultyController)
local LairController = require(script.Parent.LairController)
local MinimapController = require(script.Parent.MinimapController)
local MovementController = require(script.Parent.MovementController)
local StoreKit = require(script.Parent.StoreKit)
local PerkController = require(script.Parent.PerkController)
local PotionController = require(script.Parent.PotionController)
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
local lastLevel = 1

-- Shown during the first wave.
local CONTROLS = {
	Keys = "F %s   Shift sprint   Space twice double jump   Right click zoom   R reload   T automatic fire   Hold Tab your build",
	Pad = "L1 %s   Push the stick to sprint   A twice double jump   L2 zoom   X reload   Y automatic fire   Hold down your build",
	Touch = "Push the stick to sprint   Jump twice double jump   %s has its own button",
}
-- What takes a card, and which. Past the third they are only for classes.
local PICKS = {
	[Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3, [Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5, [Enum.KeyCode.Six] = 6, [Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.DPadLeft] = 1, [Enum.KeyCode.DPadUp] = 2, [Enum.KeyCode.DPadRight] = 3, [Enum.KeyCode.DPadDown] = 4,
}
-- A key already on its way down when cards appear must not take one.
local PICK_DELAY = 0.35

local CENTRE = Enum.TextXAlignment.Center
local LOOK = Theme.Worn
-- The next wave is only counted down when it is this close.
local WARN_SECONDS = 10
-- How long turning automatic fire on or off stays on screen.
local AUTO_SECONDS = 2
-- One level-up choice.
local CHOICE_WIDTH, CHOICE_GAP, PICTURE = 300, 14, 104
-- On a phone the choices go above the health bar instead of beside it, so the
-- pictures are smaller to stay clear of the crosshair.
local NARROW, NARROW_PICTURE = 1800, 54
local LOW, ABOVE_HEALTH = 28, 90
-- The line of help during the first wave, above the health bar, and above a class's own.
local HELP_UP, HELP_UP_SKIN = 160, 226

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

local function tokens(): number
	return client.Profile and client.Profile.Shop and client.Profile.Shop.Items.Reroll or 0
end

local function swapCards()
	if shownOffer and shownOffer[1].Kind ~= "Pact" and tokens() > 0 and os.clock() - shownAt >= PICK_DELAY then
		shownAt = os.clock()
		task.spawn(StoreKit.Ask, "Use", "Reroll")
	end
end

local function build()
	gui = Create.new("ScreenGui", {
		Name = "RunHud", ResetOnSpawn = false, IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}) :: ScreenGui

	-- Everything but the crosshair is laid out as if on a 1920 by 1080 screen.
	local sheet = Worn.Sheet(gui, function(width, top)
		task.defer(function()
			ui.top.Position = UDim2.fromOffset(52, top + 20)
			ui.narrow = width < NARROW
			local up = if ui.narrow then ABOVE_HEALTH else LOW
			ui.cards.Position = UDim2.new(0.5, 0, 1, -up)
			ui.cards.Size = UDim2.fromOffset(1060, if ui.narrow then 182 else 232)
			-- The shadow always reaches the bottom of the screen.
			ui.cardShade.Position = UDim2.new(0.5, 0, 1, up)
			ui.cardShade.Size = UDim2.new(1, 160, 1, up + 62)
		end)
	end)

	-- Top left: wave and castle.
	local top = Create.new("Frame", {
		Name = "Top", Size = UDim2.fromOffset(260, 60), Position = UDim2.fromOffset(52, 78), BackgroundTransparency = 1, Parent = sheet,
	})
	ui.top = top
	ui.wave = Worn.Line("Wave", top, UDim2.new(1, 0, 0, 34), UDim2.new(), 30)
	ui.castleBar, ui.castleFill = Worn.Bar("Castle", top, 210, 9, UDim2.fromOffset(0, 42), LOOK.Castle)

	-- Top middle: the boss, while there is one.
	local boss = Create.new("Frame", {
		Name = "Boss", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(480, 60), Position = UDim2.new(0.5, 0, 0, 32),
		BackgroundTransparency = 1, Visible = false, Parent = sheet,
	})
	ui.boss = boss
	ui.bossName = Worn.Line("Name", boss, UDim2.new(1, 0, 0, 38), UDim2.new(), 34, { TextXAlignment = CENTRE })
	local bossBar
	bossBar, ui.bossFill = Worn.Bar("Bar", boss, 480, 11, UDim2.fromOffset(0, 44), LOOK.Boss)
	ui.bossBar = bossBar
	-- One each instead, when several came.
	ui.bossMany = {}
	for i = 1, 4 do
		local bar, fill = Worn.Bar("Bar" .. i, boss, 480, 11, UDim2.fromOffset(0, 44), LOOK.Boss)
		bar.Visible = false
		local name = Worn.Line("Name", bar, UDim2.new(1, 60, 0, 26), UDim2.fromOffset(-30, -31), 23, { TextXAlignment = CENTRE })
		ui.bossMany[i] = { Bar = bar, Fill = fill, Name = name }
	end
	-- Where the king loses his temper, or the others go on to their next stage.
	ui.bossMarks = {}
	for i = 1, 2 do
		ui.bossMarks[i] = Create.new("Frame", {
			Name = "Mark" .. i, AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.new(0, 2, 1, 0),
			BackgroundColor3 = LOOK.Bone, BorderSizePixel = 0, ZIndex = 4, Parent = bossBar,
		})
	end
	-- Under it: the odd word about what is coming.
	ui.status = Worn.Line("Status", sheet, UDim2.fromOffset(900, 32), UDim2.new(0.5, -450, 0, 104), 26, { TextXAlignment = CENTRE })

	-- Bottom left: health, how far to the next level, and F.
	local vitals = Create.new("Frame", {
		Name = "Vitals", Size = UDim2.fromOffset(390, 44), Position = UDim2.new(0, 56, 1, -90), BackgroundTransparency = 1, Parent = sheet,
	})
	ui.vitals = vitals
	-- All of it goes away when the class has a screen of its own.
	local plain = Create.new("Frame", { Name = "Plain", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = vitals })
	ui.plain = plain
	local _
	_, ui.healthFill = Worn.Bar("Health", plain, 300, 17, UDim2.fromOffset(0, 5), LOOK.Health)
	_, ui.levelFill = Worn.Bar("Level", plain, 300, 4, UDim2.fromOffset(0, 33), LOOK.Experience)
	-- A square on its corner that fills from the bottom as F comes back.
	ui.ability = Create.new("Frame", {
		Name = "Ability", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(354, 22), Size = UDim2.fromOffset(31, 31),
		Rotation = 45, BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Parent = plain,
	})
	ui.abilityFill = Create.new("UIGradient", { Rotation = 45, Parent = ui.ability })
	ui.abilityStroke = Create.Stroke(LOOK.Bone, 2)
	ui.abilityStroke.Parent = ui.ability
	ui.abilityKey = Worn.Line("Key", plain, UDim2.fromOffset(44, 44), UDim2.fromOffset(332, 0), 26, { TextXAlignment = CENTRE, ZIndex = 2 })
	-- Beside it, what F is and how long until it is back. Under that a few words, for a class
	-- with something to keep an eye on.
	ui.abilityName = Worn.Line("AbilityName", plain, UDim2.fromOffset(260, 28), UDim2.fromOffset(392, -6), 24)
	ui.perk = Worn.Line("Perk", plain, UDim2.fromOffset(240, 28), UDim2.fromOffset(392, 22), 22)

	-- Ammo is written on the guns themselves; see drawTags.
	ui.tags = Create.new("Frame", {
		Name = "Tags", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = sheet,
	})
	ui.gunTags = {}
	ui.auto = Worn.Line("Auto", sheet, UDim2.fromOffset(300, 28), UDim2.new(0.5, -150, 0.5, 46), 24, { TextXAlignment = CENTRE })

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
	HitController.Mount(cross)

	ui.prompt = Worn.Line("Prompt", sheet, UDim2.new(1, 0, 0, 30), UDim2.new(0, 0, 1, -HELP_UP), 24, { TextXAlignment = CENTRE, TextColor3 = LOOK.Dim })
	ui.banner = Worn.Line("Banner", sheet, UDim2.new(1, 0, 0, 130), UDim2.new(0, 0, 0.2, 0), 58,
		{ TextXAlignment = CENTRE, TextTransparency = 1, TextStrokeTransparency = 1 })

	-- Level-up choices: low, and with no boxes, so the fight stays in view.
	ui.cards = Create.new("Frame", {
		Name = "Cards", AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(1060, 232),
		Position = UDim2.new(0.5, 0, 1, -LOW), BackgroundTransparency = 1, Visible = false, ZIndex = 10, Parent = sheet,
	})
	-- A shadow to read them against, gone before its edges. Only a CanvasGroup can fade both ways.
	ui.cardShade = Create.new("CanvasGroup", {
		Name = "Shade", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, LOW), Size = UDim2.new(1, 160, 1, 90),
		BackgroundTransparency = 1, BorderSizePixel = 0, Parent = ui.cards,
	}, {
		Create.new("UIGradient", { Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0), NumberSequenceKeypoint.new(0.7, 0), NumberSequenceKeypoint.new(1, 1),
		}) }),
		Create.new("Frame", { Name = "Dark", Size = UDim2.fromScale(1, 1), BackgroundColor3 = LOOK.Pit, BorderSizePixel = 0 }, {
			Create.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 0.15),
			}) }),
		}),
	})
	-- Reroll Tokens from the shop. ShopService swaps the cards.
	ui.swap = Create.new("TextButton", {
		Name = "Swap", Text = "", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(300, 32), Position = UDim2.new(1, 0, 0, -34), ZIndex = 3, Visible = false,
		Font = Theme.Worn.Font, TextSize = 24, TextColor3 = Theme.Worn.Gold, TextXAlignment = Enum.TextXAlignment.Right, TextStrokeTransparency = 0.5, Parent = ui.cards,
	})
	ui.swap.Activated:Connect(swapCards)
	ui.cardTitle = Worn.Line("Title", ui.cards, UDim2.new(1, 0, 0, 30), UDim2.fromOffset(0, -32), 24, { TextXAlignment = CENTRE, ZIndex = 2 })
	ui.cardRow = Create.new("Frame", {
		Name = "Row", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2, Parent = ui.cards,
	})

	-- Class picker: nothing is happening yet, so it can take the whole screen.
	ui.classes = Create.new("Frame", {
		Name = "Classes", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Color.Backdrop,
		BackgroundTransparency = 0.35, Visible = false, ZIndex = 15, Parent = gui,
	})
	ui.classBox = Create.new("Frame", {
		Name = "Box", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(1272, 808), BackgroundTransparency = 1, Parent = ui.classes,
	}, { Create.new("UIScale", { Name = "Fit" }) })
	text("Title", ui.classBox, UDim2.new(1, 0, 0, 44), UDim2.new(), 34,
		{ TextXAlignment = CENTRE, Font = Theme.Font.Display }).Text = "CHOOSE YOUR CLASS"
	text("Hint", ui.classBox, UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 44), 15,
		{ TextXAlignment = CENTRE, TextColor3 = Theme.Color.TextMuted }).Text = "Press a number, or click one."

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

--[[ BossBars or LairBars, read. See WaveService. ]]
type BossBar = { Kind: string, Name: string, Left: number, Stage: number, Angry: boolean }
local function readBars(attribute: string): { BossBar }
	local list = {}
	for kind, left, stage, angry in string.gmatch(runState:GetAttribute(attribute) or "", "(%a+):([^:,]+):(%d+):(%d)") do
		local definition = EnemyConfig.Get(kind)
		table.insert(list, { Kind = kind, Name = if definition then definition.Name else kind, Left = math.clamp(tonumber(left) or 0, 0, 1), Stage = tonumber(stage) or 1, Angry = angry == "1" })
	end
	return list
end

local BOSS_BARS = { 480, 260, 200, 160 } -- how wide each boss's bar is, by how many there are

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
	local pass = (ClassConfig.Get(id) :: ClassConfig.Class).Pass
	if pass and not StoreKit.Has(pass) then
		StoreKit.Offer(pass)
		return
	end
	choosing = false
	ui.classes.Visible = false
	VFX.Sound("Pick", Workspace.CurrentCamera)
	;(Remotes.Get("ClassRequest") :: RemoteEvent):FireServer(id)
end

local preview = GunMeshes.Picture

local function drawClasses()
	for _, child in ipairs(ui.classBox:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	local width, gap, tall, across = 300, 24, 350, 4
	for index, id in ipairs(ClassConfig.Order) do
		local class = ClassConfig.Get(id) :: ClassConfig.Class
		local gun = GunConfig.Get(class.Gun) :: GunConfig.Gun
		local row, place = (index - 1) // across, (index - 1) % across
		local many = math.min(#ClassConfig.Order - row * across, across)
		local total = many * width + (many - 1) * gap
		local sold = class.Pass ~= nil and not StoreKit.Has(class.Pass)
		local button = Create.new("TextButton", {
			Name = id, Text = "", AutoButtonColor = true, BorderSizePixel = 0,
			Size = UDim2.fromOffset(width, tall), Position = UDim2.new(0.5, -total / 2 + place * (width + gap), 0, 84 + row * (tall + gap)),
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
		heading(if sold then "BOUGHT WITH ROBUX" else "STARTS WITH THE " .. string.upper(gun.Name), 154)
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
	local phase = RunPhase.Of(player)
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

--[[ Does this card bring one of your guns to where it evolves? ]]
local function evolves(card: any): boolean
	if card.Kind == "Evolve" then
		return true
	elseif ClassConfig.Rule(client.Loadout, "Cursed") then
		return false
	elseif card.Kind == "Mark" or card.Kind == "Swap" then
		local evolution = EvolutionConfig.For(card.Id)
		return evolution ~= nil and card.Mark >= EvolutionConfig.MarkFor(client.Loadout) and EvolutionConfig.HasNeed(evolution, client.Loadout)
	elseif card.Kind == "Upgrade" or card.Kind == "Power" then
		local gun = EvolutionConfig.WaitingFor(card.Id, client.Loadout)
		return gun ~= nil and gun.Mark >= EvolutionConfig.MarkFor(client.Loadout)
	end
	return false
end

type Choice = { Title: string, Line: string, Mesh: string?, Tint: Color3?, Front: boolean? }

--[[ What a card says: a name, a line, and the model to show. ]]
local function describe(card: any): Choice
	if card.Kind == "Pact" then
		local pact = PactConfig.Get(card.Id) :: PactConfig.Pact
		return { Title = pact.Name, Line = pact.Blurb }
	elseif card.Kind == "Evolve" then
		return {
			Title = GunConfig.NameOf(card.Id, card.Element), Line = (GunConfig.Get(card.Id) :: GunConfig.Gun).Blurb,
			Mesh = card.Id, Tint = GunConfig.ColorOf(card.Id, card.Element),
		}
	elseif card.Kind == "Gun" or card.Kind == "Mark" or card.Kind == "Swap" then
		local gun = GunConfig.Get(card.Id) :: GunConfig.Gun
		local element = ElementConfig.Get(card.Element)
		local title, line = GunConfig.NameOf(card.Id, card.Element), gun.Blurb
		if card.Kind == "Mark" then
			line = string.format("Mark %d, +%d%% damage", card.Mark, GunConfig.DamagePerMark * 100)
			if ClassConfig.Rule(client.Loadout, "Cursed") then
				title, line = "The Cursed Gun", line .. ", whatever it turns into"
			end
		elseif card.Kind == "Swap" then
			local old = client.Loadout.Guns[card.Slot]
			line = string.format("In place of your %s, and it stays Mark %d", if old then GunConfig.NameOf(old.Id, old.Element) else "book", card.Mark)
		else
			if PactConfig.Rule(client.Loadout, "DoubleGuns") and #client.Loadout.Guns < ClassConfig.MaxGuns(client.Loadout) - 1 then
				title ..= " x2"
			end
			-- A book's own words already say what its element does.
			if element and not gun.Element then
				line = element.Blurb
			end
		end
		return { Title = title, Line = line, Mesh = card.Id, Tint = GunConfig.ColorOf(card.Id, card.Element) }
	elseif card.Kind == "Power" then
		local power = PowerConfig.Get(card.Id) :: PowerConfig.Power
		local line = power.Blurb
		if card.Mark > 1 then
			line = string.format("Mark %d, +%d%% damage", card.Mark, PowerConfig.DamagePerMark * 100)
				.. (if card.Mark == 3 or card.Mark == 5 then ", and one more each time" else "")
		end
		return { Title = power.Name, Line = line, Mesh = power.Thrown }
	end
	local upgrade = UpgradeConfig.Get(card.Id) :: UpgradeConfig.Upgrade
	return { Title = upgrade.Name, Line = upgrade.Blurb, Mesh = CharmConfig.MeshOf(card.Id), Front = true }
end

--[[ A model on its own, filling the picture. Trinkets are made to be seen from the front, guns side on. ]]
local function picture(choice: Choice, parent: Instance)
	local size = Vector2.new(190, if ui.narrow then NARROW_PICTURE else PICTURE)
	local viewport = Create.new("ViewportFrame", {
		Name = "Picture", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundTransparency = 1, Ambient = Color3.fromRGB(150, 146, 140), LightColor = Color3.fromRGB(255, 244, 226),
		LightDirection = Vector3.new(-1, -1, -0.6), Parent = parent,
	}) :: ViewportFrame
	local model = Instance.new("Model")
	for _, part in ipairs(GunMeshes.Copy(choice.Mesh :: string, 1, CFrame.identity, choice.Tint)) do
		part.Anchored = true
		part.Parent = model
	end
	model.Parent = viewport

	local centre, extents = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 20
	local from = if choice.Front then Vector3.new(0.3, 0.2, 1).Unit else Vector3.new(1, 0.2, -0.2).Unit
	local across = if choice.Front then extents.X + extents.Z * 0.3 else extents.Z + extents.X * 0.2
	local reach = math.max(extents.Y * 1.1, across * size.Y / size.X) / 2 / math.tan(math.rad(10))
	camera.CFrame = CFrame.lookAt(centre.Position + from * (reach * 1.06 + extents.Magnitude / 4), centre.Position)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

local function drawCards(offer: { any })
	for _, child in ipairs(ui.cardRow:GetChildren()) do
		child:Destroy()
	end

	-- Pacts have no picture and more to say.
	local pacts = offer[1].Kind == "Pact"
	local width = if pacts then CHOICE_WIDTH + 30 else CHOICE_WIDTH
	local below = if pacts then 40 else (if ui.narrow then NARROW_PICTURE else PICTURE) + 4
	local total = #offer * width + (#offer - 1) * CHOICE_GAP
	local keys = if device() == "Pad" then { "Left", "Up", "Right" } else { "1", "2", "3" }
	for index, card in ipairs(offer) do
		local choice = describe(card)
		local button = Create.new("TextButton", {
			Name = "Card" .. index, Text = "", BackgroundTransparency = 1, Size = UDim2.new(0, width, 1, 0),
			Position = UDim2.new(0.5, -total / 2 + (index - 1) * (width + CHOICE_GAP), 0, 0), Parent = ui.cardRow,
		}) :: TextButton
		if choice.Mesh and GunMeshes.Has(choice.Mesh) then
			picture(choice, button)
		end
		local title = choice.Title
		if keys[index] and device() ~= "Touch" then
			title = string.format('<font color="#%s">%s.</font> %s', LOOK.Dim:ToHex(), keys[index], title)
		end
		-- "Charged Siege Cannon" is longer than there is room for at full size.
		local name = Worn.Line("Title", button, UDim2.new(1, 0, 0, 40), UDim2.fromOffset(0, below), 33, {
			Text = title, TextXAlignment = CENTRE, TextColor3 = if evolves(card) then LOOK.Gold else LOOK.Bright, TextScaled = true,
		})
		Create.new("UITextSizeConstraint", { MaxTextSize = 33, Parent = name })
		Worn.Line("Line", button, UDim2.new(1, -12, 0, 130), UDim2.fromOffset(6, below + 42), 22, {
			Text = choice.Line, TextXAlignment = CENTRE, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true,
		})

		button.Activated:Connect(function()
			choose(index)
		end)
	end
	ui.cardRow.Position = UDim2.fromOffset(0, 18)
	TweenService:Create(ui.cardRow, Theme.Tween.Normal, { Position = UDim2.new() }):Play()
end

local function showOffer()
	showClasses()
	-- Cards pile up for someone sitting a run out, until they join it.
	local offer = if player:GetAttribute("Waiting") then nil else client.Loadout.Offer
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
local toldStage: { number } = {} -- how far on each boss was when last looked at

-- What the castle's picture is coloured when it is nearly down.
local HURT_CASTLE = Color3.fromRGB(255, 96, 78)
local drawRun: () -> ()

local skin: any = nil
local skinned: string? = nil -- whose screen it is
local wanted: string? = nil -- whose it is going to be
local skinSize = 0

--[[ How big the class's corner should be: smaller while cards need the room. ]]
local function fitSkin(seconds: number)
	local touch = device() == "Touch"
	local rest = if touch then HudConfig.Touch else HudConfig.Scale
	Skin.Rest(rest)
	local tucked = if ui.narrow then HudConfig.TuckedNarrow else HudConfig.Tucked
	local size = if ui.cards.Visible then math.min(rest, tucked) else rest
	if size ~= skinSize then
		skinSize = size
		skin:Resize(size, seconds)
	end
end

local function undress()
	if skin then
		skin:Destroy()
		skin, skinned, skinSize = nil, nil, 0
	end
	ui.plain.Visible, ui.castleBar.Visible = true, true
	ui.prompt.Position = UDim2.new(0, 0, 1, -HELP_UP)
	MinimapController.Wear(nil)
end

--[[ Puts on the screen of the class you are, once its pictures are here. ]]
local function dress()
	local class = client.Loadout.Class
	if class == wanted then
		return
	end
	wanted = class
	task.spawn(function()
		local good = Skin.Load(class)
		if wanted ~= class then
			return -- changed again meanwhile
		end
		undress()
		if not good then
			return
		end
		-- Its place is from the vitals' corner, which is 56 in and 46 up.
		skin = Skin.new(class, ui.vitals, UDim2.new(0, -24, 1, 19), ui.top, ui.wave, ui.cross)
		skinned = class
		ui.plain.Visible, ui.castleBar.Visible = false, false
		ui.prompt.Position = UDim2.new(0, 0, 1, -HELP_UP_SKIN)
		fitSkin(0)
		MinimapController.Wear(class)
		drawRun()
	end)
end

function drawRun()
	local phase = RunPhase.Of(player)
	local wave = runState:GetAttribute("Wave") or 1
	local health = runState:GetAttribute("CastleHealth") or 0
	local max = math.max(runState:GetAttribute("CastleMax") or 1, 1)

	-- Nothing to defend in the lobby.
	local fighting = phase ~= "Lobby" and phase ~= "Waiting"
	ui.vitals.Visible = fighting
	ui.castleFill.Size = UDim2.fromScale(math.clamp(health / max, 0, 1), 1)
	ui.castleFill.BackgroundColor3 = LOOK.Health:Lerp(LOOK.Castle, math.clamp(health / max * 2, 0, 1))
	local id = runState:GetAttribute("Difficulty") or DifficultyConfig.Default
	local words = "Wave " .. wave .. (if id ~= DifficultyConfig.Default then ", " .. DifficultyConfig.Get(id).Name else "")
	ui.wave.Text = if skinned then Skin.Words(skinned, words) else words
	if skin then
		skin:Castle(math.clamp(health / max, 0, 1), HURT_CASTLE:Lerp(Color3.new(1, 1, 1), math.clamp(health / max * 2, 0, 1)))
	end

	local bars = readBars("BossBars")
	-- In a lair, its boss is the one that matters.
	wasInside = LairController.Inside()
	local lair = LairConfig.Get(runState:GetAttribute("Lair"))
	if lair and wasInside and runState:GetAttribute("LairPhase") == "Fight" then
		bars = readBars("LairBars")
	end
	local several = #bars > 1
	ui.boss.Visible = #bars > 0 and phase == "Wave"
	ui.bossName.Visible, ui.bossBar.Visible = not several, not several
	for i, one in ipairs(ui.bossMany) do
		local bar = bars[i]
		-- A dead one's goes, and the others stay where they are.
		one.Bar.Visible = several and bar ~= nil and bar.Left > 0
		if one.Bar.Visible then
			local wide, gap = BOSS_BARS[#bars] or BOSS_BARS[#BOSS_BARS], 40
			one.Bar.Size = UDim2.fromOffset(wide, 11)
			one.Bar.Position = UDim2.fromOffset(240 - (wide * #bars + gap * (#bars - 1)) / 2 + (i - 1) * (wide + gap), 44)
			one.Fill.Size = UDim2.fromScale(bar.Left, 1)
			one.Fill.BackgroundColor3 = if bar.Angry then LOOK.Angry else LOOK.Boss
			one.Name.Text = bar.Name
			one.Name.TextColor3 = if bar.Angry then LOOK.Ember else LOOK.Bone
		end
	end
	if #bars == 1 then
		local only = bars[1]
		ui.bossName.Text = "The " .. only.Name
		ui.bossName.TextColor3 = if only.Angry then LOOK.Ember else LOOK.Bone
		ui.bossFill.Size = UDim2.fromScale(only.Left, 1)
		ui.bossFill.BackgroundColor3 = if only.Angry then LOOK.Angry else LOOK.Boss
		local definition = EnemyConfig.Get(only.Kind)
		local stages = definition and definition.Boss and (definition.Boss :: any).Stages or { 0.5 }
		for i, mark in ipairs(ui.bossMarks) do
			mark.Visible = stages[i] ~= nil and only.Left > stages[i]
			mark.Position = UDim2.fromScale(stages[i] or 0, 0)
		end
	end

	local experience = runState:GetAttribute("Experience") or 0
	local needed = math.max(runState:GetAttribute("ExperienceNeeded") or 1, 1)
	ui.levelFill.Size = UDim2.fromScale(math.clamp(experience / needed, 0, 1), 1)

	ui.ended.Visible = phase == "Ended"
	if phase == "Ended" then
		ui.endedText.Text = string.format("You held until wave %d on %s. Back to the island in a moment.", wave, DifficultyConfig.Get(id).Name)
	end
end

type Tag = { Frame: Frame, Text: TextLabel, Fill: Frame }

--[[ A small number, or a thin line in its place while reloading, centred on a point. ]]
local function makeTag(name: string): Tag
	local frame = Create.new("Frame", {
		Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(60, 40),
		BackgroundTransparency = 1, Parent = ui.tags,
	}) :: Frame
	local label = Worn.Line("Text", frame, UDim2.fromScale(1, 1), UDim2.new(), 36, { TextXAlignment = CENTRE })
	local fill = Create.new("Frame", {
		Name = "Reload", Position = UDim2.new(0, 0, 0.5, -2), Size = UDim2.new(0, 0, 0, 4),
		BackgroundColor3 = LOOK.Bone, BorderSizePixel = 0, Parent = frame,
	}, { Create.Stroke(LOOK.Pit, 1, 0.3) }) :: Frame
	return { Frame = frame, Text = label, Fill = fill }
end

--[[ How far down a number may go at `across` before it would sit on the controls line.
     Both are shares of the screen. ]]
local function lowest(across: number): number
	local line, all = ui.prompt :: TextLabel, ui.tags :: Frame
	local size = all.AbsoluteSize
	if line.Text == "" or size.X <= 0 or size.Y <= 0 then
		return 0.965
	end
	local middle = line.AbsolutePosition.X + line.AbsoluteSize.X / 2 - all.AbsolutePosition.X
	if math.abs(across * size.X - middle) > line.TextBounds.X / 2 + 24 then
		return 0.965
	end
	return math.min((line.AbsolutePosition.Y - all.AbsolutePosition.Y - 12) / size.Y, 0.965)
end

--[[ Ammo on each gun, wherever it is on screen. ]]
local function drawTags(hidden: boolean)
	ui.tags.Visible = not hidden
	local guns = GunController.GetGuns()
	-- A Blood Knight pays with the health bar.
	local bottomless = client.Stats.BloodCost > 0
	for slot = 1, math.max(#guns, #ui.gunTags) do
		local gun = guns[slot]
		local tag: Tag? = ui.gunTags[slot]
		if gun and not tag then
			tag = makeTag("Gun" .. slot)
			ui.gunTags[slot] = tag
		end
		if tag then
			local at = gun and ViewModelController.GunLabel(slot)
			tag.Frame.Visible = at ~= nil
			if gun and at then
				-- Never pushed off the edge by zooming or a narrow screen.
				tag.Frame.Position = UDim2.fromScale(math.clamp(at.X, 0.03, 0.97), math.clamp(at.Y, 0.05, lowest(at.X)))
				-- One that never runs out has nothing to count.
				local endless = bottomless
					or ((GunConfig.Get(gun.Id) :: GunConfig.Gun).Endless and not ClassConfig.Rule(client.Loadout, "Cursed"))
				tag.Text.Text = if gun.Reload or endless then "" else tostring(gun.Ammo)
				tag.Text.TextColor3 = if gun.Ammo <= gun.Magazine * 0.25 then LOOK.Ember else LOOK.Bone
				tag.Fill.Visible = gun.Reload ~= nil
				tag.Fill.Size = UDim2.new(gun.Reload or 0, 0, 0, 4)
			end
		end
	end
end

local ABILITY_KEYS = { Keys = "F", Pad = "L1", Touch = "" }
local shownCharge = -1

--[[ F: full and bright when it is ready, gold while it runs. ]]
local function drawAbility()
	local class = ClassConfig.Get(client.Loadout.Class)
	ui.ability.Visible = class ~= nil
	ui.abilityKey.Visible = class ~= nil
	ui.abilityName.Visible = class ~= nil
	local perk, good = PerkController.Line()
	ui.perk.Text = perk
	ui.perk.TextColor3 = if good then LOOK.Gold else LOOK.Dim
	if not class then
		return
	end
	local active, charge = AbilityController.Active(), AbilityController.Charge()
	local ready = active > 0 or charge >= 1
	ui.abilityKey.Text = ABILITY_KEYS[device()]
	ui.abilityKey.TextColor3 = if ready then LOOK.Bright else LOOK.Dim
	local wait = AbilityController.Wait()
	ui.abilityName.Text = if active <= 0 and wait >= 1 then string.format("%s  %d", class.Ability.Name, math.ceil(wait)) else class.Ability.Name
	ui.abilityName.TextColor3 = if active > 0 then LOOK.Gold elseif ready then LOOK.Bright else LOOK.Dim
	ui.abilityStroke.Color = if active > 0 then LOOK.Gold elseif ready then LOOK.Bone else LOOK.Metal
	-- A gradient is rebuilt to change it, so only when it would show.
	local share = math.clamp(math.floor((if active > 0 then active else charge) * 50) / 50, 0, 1)
	if share ~= shownCharge then
		shownCharge = share
		local full, edge = Color3.fromRGB(158, 112, 46), math.clamp(1 - share, 0.001, 0.998)
		ui.abilityFill.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, LOOK.Dark), ColorSequenceKeypoint.new(edge, if share >= 1 then full else LOOK.Dark),
			ColorSequenceKeypoint.new(edge + 0.001, if share <= 0 then LOOK.Dark else full), ColorSequenceKeypoint.new(1, if share <= 0 then LOOK.Dark else full),
		})
	end
end

local NOTHING_LIT = {}
local lit: { [string]: boolean } = NOTHING_LIT
local litFor: any = nil

--[[ Which elements a Warlock has books of. Worked out again only when the guns change. ]]
local function elements(): { [string]: boolean }
	local guns = client.Loadout.Guns
	if guns ~= litFor then
		litFor, lit = guns, {}
		for _, gun in ipairs(guns) do
			local kind = GunConfig.Get(gun.Id)
			if kind and kind.Book then
				lit[gun.Element or kind.Element or "Arcane"] = true
			end
		end
	end
	return lit
end

local function drawSkin(health: number, dt: number)
	local class = ClassConfig.Get(client.Loadout.Class)
	if not class then
		return
	end
	local experience = runState:GetAttribute("Experience") or 0
	local needed = math.max(runState:GetAttribute("ExperienceNeeded") or 1, 1)
	local wait = AbilityController.Wait()
	local active = AbilityController.Active()
	local big, small, good, share = PerkController.Reading()
	if skinned == "Jester" then
		big, small = "", "" -- the cards say it
	end
	fitSkin(0.2)
	skin:Step({
		Health = health, Level = experience / needed, Charge = AbilityController.Charge(), Left = active, Key = ABILITY_KEYS[device()],
		Name = if active <= 0 and wait >= 1 then string.format("%s  %d", class.Ability.Name, math.ceil(wait)) else class.Ability.Name,
		Big = big, Small = small, Good = good, Share = share,
		Count = if skinned == "Jester" then #(client.Loadout.Past or {}) else #client.Loadout.Guns,
		Lit = if skinned == "Warlock" then elements() else NOTHING_LIT,
	}, dt)
end

local autoWas = false
local autoUntil = 0

local hookCheckAt = 0

local function step(dt: number)
	local now = os.clock()

	-- The countdown needs a clock, not just attribute changes.
	local phase = RunPhase.Of(player)
	local endsAt = runState:GetAttribute("PhaseEndsAt") or 0
	local left = math.max(math.ceil(endsAt - Workspace:GetServerTimeNow()), 0)
	ui.status.Text = if phase == "Starting" and endsAt > 0 then string.format("Keep them out of the castle. They are coming in %d", left)
		elseif phase ~= "Wave" then ""
		elseif (runState:GetAttribute("Relief") or 0) > 0 then "The horde falters"
		elseif left > 0 and left <= WARN_SECONDS then string.format("Next wave in %d", left)
		else ""
	if not skin then
		drawAbility()
	end
	-- The page is written over this corner.
	ui.top.Visible = ui.vitals.Visible and not BuildController.IsOpen()
	if LairController.Inside() ~= wasInside then
		drawRun()
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local health, max = 0, 100
	if humanoid then
		health, max = humanoid.Health, math.max(humanoid.MaxHealth, 1)
	end
	ui.healthFill.Size = UDim2.fromScale(math.clamp(health / max, 0, 1), 1)
	if skin then
		drawSkin(math.clamp(health / max, 0, 1), dt)
	end

	drawTags(phase == "Ended" or health <= 0 or BuildController.IsOpen())
	local auto = GunController.IsAutomatic()
	if auto ~= autoWas then
		autoWas, autoUntil = auto, now + AUTO_SECONDS
	end
	ui.auto.Text = if now >= autoUntil then "" elseif auto then "Automatic fire" else "Automatic fire off"

	ui.cross.Visible = phase ~= "Ended" and not choosing and health > 0
	local aiming = CameraController.IsAiming()
	ui.dot.Visible = aiming
	for _, arm in ipairs(ui.arms) do
		arm.Visible = not aiming and not skin
	end
	local spread = GunController.GetSpread() * 5
	if skin then
		skin:Aim(spread, HitController.Showing(), aiming)
	end
	local open = 6 + spread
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
	ui.cardTitle.Text = if dealing then "Make a pact. It lasts the whole run."
		elseif picks > 1 then string.format("%d more after this", picks - 1) else ""
	ui.swap.Visible = first ~= nil and not dealing and tokens() > 0
	ui.swap.Text = string.format(if device() == "Touch" then "Swap cards (%d)" else "4. Swap cards (%d)", tokens())
	local class = ClassConfig.Get(client.Loadout.Class)
	local help = class and runState:GetAttribute("Wave") == 1 and phase ~= "Ended" and not ui.cards.Visible and not DifficultyController.Choosing()
	ui.prompt.Text = if class and help then string.format(CONTROLS[device()], if device() == "Touch" then class.Ability.Name else string.lower(class.Ability.Name)) else ""
end

local bannerToken = 0
local function banner(message: string, color: Color3)
	if player:GetAttribute("Waiting") then
		return -- somebody else's fight
	end
	bannerToken += 1
	local token = bannerToken
	ui.banner.Text = Worn.Calm(message)
	-- Colours made for the old look are softened towards this one.
	ui.banner.TextColor3 = color:Lerp(LOOK.Bone, 0.35)
	TweenService:Create(ui.banner, TweenInfo.new(0.15), { TextTransparency = 0, TextStrokeTransparency = 0.4 }):Play()
	task.delay(1.6, function()
		if token == bannerToken then
			TweenService:Create(ui.banner, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

--[[ A line across the top for a moment, for other controllers. ]]
function RunHudController.Banner(message: string, color: Color3)
	banner(message, color)
end

-- What was in each slot last time.
local lastGuns: { string } = {}

--[[ Says so when one of your guns has just evolved. ]]
local function noticeEvolved()
	for slot, owned in ipairs(client.Loadout.Guns) do
		local gun = GunConfig.Get(owned.Id)
		if gun and gun.Base and lastGuns[slot] ~= owned.Id then
			banner(gun.Name, LOOK.Gold)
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
	if #relics > toldRelics then
		local relic = RelicConfig.Get(relics[#relics])
		if relic then
			banner(relic.Name .. "\n" .. relic.Short, relic.Color)
			VFX.Sound("LevelUp", Workspace.CurrentCamera)
		end
	end
	toldRelics = #relics
end

-- Pacts already announced.
local toldPacts = 0

local function noticePact()
	local pacts: { string } = client.Loadout.Pacts or {}
	if #pacts > toldPacts then
		local pact = PactConfig.Get(pacts[#pacts])
		if pact then
			banner(pact.Name, pact.Color)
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
	elseif phase == "" and lairPhase == "Open" and RunPhase.Of(player) == "Wave" then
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
	if name == "PhaseEndsAt" and RunPhase.Of(player) == "Wave" then
		-- Written last when a wave begins, so the wave number is already right.
		local wave = runState:GetAttribute("Wave") or 1
		if wave == toldWave then
			return
		end
		toldWave = wave
		banner("WAVE " .. wave, Theme.Color.Text)
	elseif name == "Boss" and (runState:GetAttribute("Boss") or "") ~= "" then
		-- Right behind the wave's own banner, and takes its place.
		local many = #readBars("BossBars")
		local names = string.upper(runState:GetAttribute("Boss"))
		banner(if many > 1 then many .. " BOSSES ARE COMING\n" .. names else "THE " .. names .. " IS COMING", Theme.Color.Warning)
	elseif name == "BossBars" then
		local bars = readBars("BossBars")
		for i, bar in ipairs(bars) do
			if bar.Left > 0 and bar.Stage > 1 and bar.Stage > (toldStage[i] or 1) then
				local definition = EnemyConfig.Get(bar.Kind)
				local cries = definition and definition.Boss and definition.Boss.Cries
				banner(cries and cries[bar.Stage - 1] or "THE " .. string.upper(bar.Name) .. " IS ENRAGED", Theme.Color.Negative)
			end
			toldStage[i] = bar.Stage
		end
		if #bars == 0 then
			table.clear(toldStage)
		end
	elseif name == "LairAngry" and runState:GetAttribute("LairAngry") and LairController.Inside() then
		banner("THE GOBLIN KING IS ENRAGED", Theme.Color.Negative)
	elseif name == "Catapults" then
		local count = runState:GetAttribute("Catapults") or 0
		if count > catapults then
			banner("A CATAPULT IS IN THE FIELD", Theme.Color.Warning)
		elseif count < catapults and RunPhase.Of(player) == "Wave" then
			banner("CATAPULT DESTROYED", Theme.Color.Text)
		end
		catapults = count
	elseif name == "LairPhase" then
		noticeLair()
	elseif name == "TownPhase" then
		noticeTown()
	elseif name == "Phase" then
		showClasses()
		if RunPhase.Of(player) ~= "Wave" then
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
	RunPhase.Changed(player, function()
		drawRun()
		showOffer()
	end)
	drawRun()
	client.LoadoutChanged:Connect(showOffer)
	for _, id in ipairs(ClassConfig.Order) do
		local pass = (ClassConfig.Get(id) :: ClassConfig.Class).Pass
		if pass then
			player:GetAttributeChangedSignal("Pass_" .. pass):Connect(function()
				if choosing then
					drawClasses()
				end
			end)
		end
	end
	client.LoadoutChanged:Connect(dress)
	dress()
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
			elseif not shownOffer then
				-- The keyboard has keys of its own for these. DPadDown shows your build.
				if input.UserInputType ~= Enum.UserInputType.Keyboard and input.KeyCode ~= Enum.KeyCode.DPadDown then
					PotionController.Drink(index)
				end
			elseif index == 4 then
				swapCards()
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

	local function rescale()
		ui.classBox.Fit.Scale = math.clamp(math.min(gui.AbsoluteSize.X / 1320, gui.AbsoluteSize.Y / 840), 0.4, 1.25)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)
	rescale()

	RunService.RenderStepped:Connect(step)
end

return RunHudController
