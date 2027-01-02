--!strict
--[[
	ClassShowController — says what your class does, and shows it when it happens.

	- Who you are, for a few seconds after you pick a class and again as a run begins: how
	  it fights, and what F does.
	- While F runs: its name, what it is doing for you, how long is left, and a glow in the
	  class's colour round the edge of the screen. The Zealot's has its own, in
	  SunfallController.
	- The name of the gun a Jester's has just turned into.
	- A ring, a light and flames on anyone else who is using theirs. The server says who, in
	  the player's Using attribute.

	The words are in ClassConfig: Plays, and the ability's Short and During.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = ReplicatedStorage:WaitForChild("Config")
local ClassConfig = require(Config.ClassConfig)
local GunConfig = require(Config.GunConfig)
local Modules = ReplicatedStorage:WaitForChild("Modules")
local Create = require(Modules:WaitForChild("UI").Create)
local RunPhase = require(Modules.RunPhase)
local Theme = require(Modules.UI.Theme)
local UltFX = require(Modules.UltFX)
local VFX = require(Modules.VFX)
local Worn = require(Modules.UI.Worn)

local AbilityController = require(script.Parent.AbilityController)
local BuildController = require(script.Parent.BuildController)
local UltController = require(script.Parent.UltController)

local ClassShowController = {}

local player = Players.LocalPlayer
local LOOK = Theme.Worn
local CENTRE = Enum.TextXAlignment.Center

local CARD_SECONDS, CARD_FADE = 11, 0.6
local GUN_SECONDS = 1.4
local GLOW = 0.5 -- how strong the edges are

local client: any = nil
local card: Frame
local cardShade: CanvasGroup
local cardName: TextLabel
local cardPlays: { TextLabel } = {}
local cardKey: TextLabel
local cardShort: TextLabel
local running: Frame
local runName: TextLabel
local runSays: TextLabel
local runFill: Frame
local gunName: TextLabel
local edges: { Frame } = {}

local cardUntil, gunUntil = 0, 0
local lastClass: string? = nil
local lastPhase = ""
local lastGun: string? = nil
local lastRun: number? = nil

--[[ Something dark to read words against, gone before its edges. Only a CanvasGroup can
     fade both ways. ]]
local function shade(parent: Instance, size: UDim2, position: UDim2): CanvasGroup
	local function fade(rotation: number): Instance
		return Create.new("UIGradient", { Rotation = rotation, Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.25), NumberSequenceKeypoint.new(0.7, 0.25), NumberSequenceKeypoint.new(1, 1),
		}) })
	end
	return Create.new("CanvasGroup", {
		Name = "Shade", AnchorPoint = Vector2.new(0.5, 0.5), Position = position, Size = size, BackgroundTransparency = 1, BorderSizePixel = 0, Parent = parent,
	}, {
		fade(0),
		Create.new("Frame", { Name = "Dark", Size = UDim2.fromScale(1, 1), BackgroundColor3 = LOOK.Pit, BorderSizePixel = 0 }, { fade(90) }),
	}) :: CanvasGroup
end

local function build()
	local gui = Create.new("ScreenGui", {
		Name = "ClassShow", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 4, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}) :: ScreenGui
	-- The glow goes under everything else on the screen.
	local under = Create.new("ScreenGui", { Name = "ClassGlow", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = -5 }) :: ScreenGui
	edges = Worn.Edges(under, Color3.new(1, 1, 1), 0.2)
	local sheet = Worn.Sheet(gui)

	card = Create.new("Frame", {
		Name = "Card", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 52, 0.46, 0), Size = UDim2.fromOffset(500, 340),
		BackgroundTransparency = 1, Visible = false, Parent = sheet,
	}) :: Frame
	cardShade = shade(card, UDim2.new(1, 190, 1, 130), UDim2.new(0.5, -20, 0.5, 0))
	local function write(name: string, y: number, tall: number, size: number, color: Color3, wrapped: boolean?): TextLabel
		return Worn.Line(name, card, UDim2.new(1, -12, 0, tall), UDim2.fromOffset(6, y), size, {
			ZIndex = 2, TextColor3 = color, TextWrapped = wrapped == true, TextYAlignment = Enum.TextYAlignment.Top,
		})
	end
	cardName = write("Name", 0, 54, 46, LOOK.Bright)
	cardPlays[1] = write("Play1", 62, 64, 27, LOOK.Bright, true)
	cardPlays[2] = write("Play2", 130, 64, 27, LOOK.Bright, true)
	cardKey = write("Key", 204, 38, 32, LOOK.Gold)
	cardShort = write("Short", 243, 98, 27, LOOK.Bright, true)

	running = Create.new("Frame", {
		Name = "Running", Size = UDim2.fromOffset(640, 90), Position = UDim2.new(0.5, -320, 0.5, 78), BackgroundTransparency = 1, Visible = false, Parent = sheet,
	}) :: Frame
	shade(running, UDim2.new(1, -40, 1, 70), UDim2.fromScale(0.5, 0.5))
	runName = Worn.Line("Name", running, UDim2.new(1, 0, 0, 44), UDim2.fromOffset(0, -4), 38, { TextXAlignment = CENTRE, ZIndex = 2 })
	runSays = Worn.Line("Says", running, UDim2.new(1, 0, 0, 32), UDim2.fromOffset(0, 40), 28, { TextXAlignment = CENTRE, ZIndex = 2, TextColor3 = LOOK.Bright })
	local _
	_, runFill = Worn.Bar("Left", running, 260, 7, UDim2.new(0.5, -130, 0, 82), LOOK.Gold)

	gunName = Worn.Line("Gun", sheet, UDim2.fromOffset(500, 40), UDim2.new(0.5, -250, 0.5, 78), 32, { TextXAlignment = CENTRE, TextColor3 = LOOK.Bright, Visible = false })
	local screen = player:WaitForChild("PlayerGui")
	under.Parent, gui.Parent = screen, screen
end

local function keyName(): string
	if UserInputService:GetLastInputType() == Enum.UserInputType.Gamepad1 then
		return "L1   "
	elseif UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		return ""
	end
	return "F   "
end

local function introduce(class: ClassConfig.Class)
	cardName.Text = class.Name
	cardName.TextColor3 = class.Color:Lerp(Color3.new(1, 1, 1), 0.25)
	for i, label in ipairs(cardPlays) do
		label.Text = class.Plays[i] or ""
	end
	cardKey.Text = keyName() .. class.Ability.Name
	cardShort.Text = class.Ability.Short
	cardUntil = os.clock() + CARD_SECONDS
end

--[[ What F is doing for you right now, and whether that is good news. ]]
local function during(ability: ClassConfig.Ability): (string, boolean)
	if ability.Id == "BloodRush" then
		local left = player:GetAttribute("RushLeft")
		if left and left > 0 then
			return string.format("You can't die. Kill %d more or you go down", left), false
		elseif left then
			return "You will live. Keep killing", true
		end
	elseif ability.Id == "LastLaugh" then
		local count = #(client.Loadout.Laugh or {})
		if count > 0 then
			return string.format(if count == 1 then "%d old gun is firing with you" else "%d old guns are firing with you", count), true
		end
		return "No old guns yet. Every reload leaves you one", false
	end
	return ability.During or "", true
end

-- A Zealot at full heat: the name as they catch fire, and the edges for as long as it lasts.
local BLAZE_SECONDS, BLAZE_GLOW = 1.7, 0.3
local blazeAt: number? = nil

local function drawBlaze(class: ClassConfig.Class?, now: number): boolean
	if not class or class.Id ~= "Zealot" or player:GetAttribute("Ablaze") ~= true or BuildController.IsOpen() then
		if player:GetAttribute("Ablaze") ~= true then
			blazeAt = nil
		end
		return false
	end
	local began = blazeAt or now
	blazeAt = began
	local since, left = now - began, player:GetAttribute("Heat") or 0
	running.Visible = since < BLAZE_SECONDS
	runName.Text, runName.TextColor3 = "Ablaze", class.Color:Lerp(Color3.new(1, 1, 1), 0.25)
	runSays.Text = "Your swings throw fire"
	runFill.Size = UDim2.fromScale(left, 1)
	runFill.BackgroundColor3 = LOOK.Gold
	for _, edge in ipairs(edges) do
		edge.BackgroundColor3 = class.Color
	end
	Worn.Glow(edges, math.min(BLAZE_GLOW * (1 + 0.15 * math.sin(now * 5)) + 0.7 * math.exp(-since * 4), 1) * math.min(left / 0.15, 1))
	return true
end

local function drawRunning(class: ClassConfig.Class?, now: number)
	if drawBlaze(class, now) then
		return
	end
	local share = if class and class.Ability.Id ~= "Sunfall" then AbilityController.Active() else 0
	running.Visible = share > 0 and not BuildController.IsOpen()
	if not class or share <= 0 then
		Worn.Glow(edges, 0)
		return
	end
	local left = share * class.Ability.Seconds
	local says, good = during(class.Ability)
	runName.Text, runName.TextColor3 = class.Ability.Name, class.Color:Lerp(Color3.new(1, 1, 1), 0.25)
	runSays.Text = says
	runFill.Size = UDim2.fromScale(share, 1)
	runFill.BackgroundColor3 = if good then LOOK.Gold else LOOK.Ember
	-- In with a flash, and then a slow pulse.
	local since = class.Ability.Seconds - left
	local pulse = math.max(UltController.Pulse(), 0.25 + 0.25 * math.sin(now * 5))
	for _, edge in ipairs(edges) do
		edge.BackgroundColor3 = class.Color
	end
	Worn.Glow(edges, math.min(GLOW * (0.6 + 0.7 * pulse) + 0.5 * math.exp(-since * 5), 1) * math.min(left / 0.25, 1))
end

local function step()
	local now = os.clock()
	local class = ClassConfig.Get(client.Loadout.Class)
	local phase = RunPhase.Of(player)
	if phase ~= lastPhase then
		-- Again as the run begins: by then it is about to matter.
		if class and phase == "Starting" then
			introduce(class)
		end
		lastPhase = phase
	end
	local left = if class and phase ~= "Ended" and not BuildController.IsOpen() then cardUntil - now else 0
	card.Visible = left > 0
	if left > 0 then
		local clear = 1 - math.min(left / CARD_FADE, (CARD_SECONDS - left) / 0.25, 1)
		cardShade.GroupTransparency = clear
		for _, label in ipairs({ cardName, cardPlays[1], cardPlays[2], cardKey, cardShort }) do
			label.TextTransparency = clear
			label.TextStrokeTransparency = 0.35 + 0.65 * clear
		end
	end
	drawRunning(class, now)
	gunName.Visible = now < gunUntil and not running.Visible and phase ~= "Ended"
	if gunName.Visible then
		gunName.TextTransparency = 1 - math.min((gunUntil - now) / 0.4, 1)
		gunName.TextStrokeTransparency = 0.35 + 0.65 * gunName.TextTransparency
	end
end

local function onLoadout()
	local loadout = client.Loadout
	local class = ClassConfig.Get(loadout.Class)
	if loadout.Class ~= lastClass then
		lastClass = loadout.Class
		if class then
			introduce(class)
		else
			cardUntil = 0
		end
	end
	local first = loadout.Guns[1]
	local id = if first and ClassConfig.Rule(loadout, "Cursed") then first.Id else nil
	if id and lastGun and id ~= lastGun and loadout.Run == lastRun then
		local gun = GunConfig.Get(id)
		gunName.Text = if gun then gun.Name else ""
		gunUntil = os.clock() + GUN_SECONDS
	end
	lastGun, lastRun = id, loadout.Run
end

--========================================================================
-- Everyone else's
--========================================================================

local glowing: { [Player]: Instance } = {}

local function glow(other: Player)
	local old = glowing[other]
	if old then
		old:Destroy()
		glowing[other] = nil
	end
	local id = other:GetAttribute("Using")
	local character = other.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if other == player or not id or not root then
		return
	end
	local color, whose = Color3.new(1, 1, 1), ""
	for _, each in ipairs(ClassConfig.Order) do
		local class = ClassConfig.Get(each) :: ClassConfig.Class
		if class.Ability.Id == id then
			color, whose = class.Color, class.Id
		end
	end
	local holder = Instance.new("Attachment")
	holder.Name = "AbilityGlow"
	holder.Position = Vector3.new(0, -2, 0)
	local flames = VFX.Flames(holder, 2.6)
	flames.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35), color)
	flames.Lifetime = NumberRange.new(0.4, 0.8)
	flames.Enabled = true
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = color, 18, 3
	light.Parent = holder
	holder.Parent = root
	glowing[other] = holder
	UltFX.Burst(whose, root.CFrame, color)
	VFX.GroundRing(root.Position - Vector3.new(0, 2.8, 0), color, 14, 0.5)
	VFX.Sound("Ability", root)
end

local started = false

--[[ After AbilityController and BuildController. ]]
function ClassShowController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState
	build()
	client.LoadoutChanged:Connect(onLoadout)
	onLoadout()

	local function watch(other: Player)
		if other ~= player then
			other:GetAttributeChangedSignal("Using"):Connect(function()
				glow(other)
			end)
		end
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(other)
		glowing[other] = nil
	end)
	for _, other in ipairs(Players:GetPlayers()) do
		watch(other)
	end
	RunService.RenderStepped:Connect(step)
end

return ClassShowController
