--!strict
--[[
	EventController — trouble in the town, as you see it.

	A beam and a sign where it is, a panel under the map, and the people: Mad Barnaby, who
	is in his cabbage patch whether anyone is raiding it or not, and a family behind a
	boarded-up door. They are only on this screen, and Barnaby's fork hurts nobody.
	EventService decides everything; this reads what it says on RunState.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")
local UIModules = Modules:WaitForChild("UI")

local Create = require(UIModules.Create)
local EventConfig = require(Config.EventConfig)
local Theme = require(UIModules.Theme)
local VFX = require(Modules.VFX)
local Moves: any = require(Modules.VillagerMoves)

local HordeController = require(script.Parent.HordeController)

local EventController = {}

local player = Players.LocalPlayer
local runState: Folder

local BEAM_HEIGHT = 420
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)
local SEEN = 170 -- nobody is drawn moving beyond this

--========================================================================
-- People
--========================================================================

type Person = {
	Model: Model, Joints: { [string]: Motor6D }, At: Vector3, Yaw: number, Seed: number,
	Move: string, Speech: TextLabel?, SaidAt: number, Tall: number, GroundAt: number,
}

local LINES = {
	Mutter = { "Nice cabbages. Good cabbages.", "I know what you did, scarecrow.", "They come at night, mostly.", "Seventeen... eighteen... who moved you?", "Don't touch the cabbages.", "The pumpkins talk. The cabbages listen." },
	Fight = { "GET OFF MY CABBAGES!", "NOT GERTRUDE! SHE'S PRIZE-WINNING!", "I'LL PUT YOU IN THE COMPOST!", "HELP! THIEVES! GREEN ONES!", "TASTE MY FORK!", "I HAVE COUNTED THEM ALL!" },
	FarmWon = { "HA! AND STAY OUT!", "Soup for everyone!", "Gertrude lives!" },
	FarmLost = { "Gertrude... no...", "All of them. Every leaf.", "I'll grow more. Angrier ones." },
	Trapped = { "HELP!", "THEY'RE BREAKING IN!", "SOMEBODY! PLEASE!", "THE DOOR WON'T HOLD!" },
	Kid = { "I'LL FIGHT THEM!", "Mum, I've got a sword!", "HELP US!" },
	HomeWon = { "Thank you!", "You saved us!", "Bless you!" },
	KidWon = { "THAT WAS AMAZING!", "Do it again!" },
	HomeLost = { "RUN!", "TO THE CASTLE!" },
}

local ground = RaycastParams.new()
ground.FilterType = Enum.RaycastFilterType.Include
ground.RespectCanCollide = true

local function floorAt(at: Vector3): number
	local hit = Workspace:Raycast(at + Vector3.new(0, 3.5, 0), Vector3.new(0, -14, 0), ground)
	return if hit then hit.Position.Y else at.Y
end

local function person(name: string, at: Vector3, yaw: number, parent: Instance): Person?
	local people = ReplicatedStorage:FindFirstChild("Villagers")
	local template = people and people:FindFirstChild(name)
	if not template then
		return nil
	end
	local model = template:Clone() :: Model
	local joints = {}
	for _, item in ipairs(model:GetDescendants()) do
		if item:IsA("Motor6D") then
			joints[item.Name] = item
		end
	end
	local tall = if name == "Kid" then 4.6 elseif name == "Farmer" then 6.8 else 6.2
	local sign = Create.new("BillboardGui", {
		Name = "Speech", Size = UDim2.fromOffset(330, 44), StudsOffsetWorldSpace = Vector3.new(0, tall, 0),
		MaxDistance = 110, LightInfluence = 0, Parent = model,
	})
	sign.Adornee = model.PrimaryPart
	local speech = Create.new("TextLabel", {
		Name = "Line", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Theme.Font.Display, TextSize = 18,
		TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.2, TextWrapped = true, Text = "", Parent = sign,
	}) :: TextLabel
	model.Parent = parent
	return {
		Model = model, Joints = joints, At = at, Yaw = yaw, Seed = math.random() * 6,
		Move = "Idle", Speech = speech, SaidAt = os.clock() + math.random() * 2, Tall = tall, GroundAt = 0,
	}
end

--[[ Says something from a list now and then. `every` is about how many seconds between. ]]
local function chatter(who: Person, lines: { string }, every: number, now: number)
	local speech = who.Speech
	if speech and now >= who.SaidAt then
		if speech.Text == "" then
			speech.Text = lines[math.random(#lines)]
			who.SaidAt = now + 2.4
		else
			speech.Text = ""
			who.SaidAt = now + every * (0.7 + math.random() * 0.6)
		end
	end
end

local function hush(who: Person)
	if who.Speech then
		who.Speech.Text = ""
	end
	who.SaidAt = 0
end

local function face(who: Person, toward: Vector3, dt: number)
	local dx, dz = toward.X - who.At.X, toward.Z - who.At.Z
	if dx * dx + dz * dz > 0.01 then
		local turn = (math.atan2(-dx, -dz) - who.Yaw + math.pi) % (2 * math.pi) - math.pi
		who.Yaw += turn * math.min(1, 9 * dt)
	end
end

--[[ Walks toward a point. True once there. ]]
local function go(who: Person, to: Vector3, speed: number, dt: number): boolean
	local way = Vector3.new(to.X - who.At.X, 0, to.Z - who.At.Z)
	if way.Magnitude < 0.4 then
		return true
	end
	face(who, to, dt)
	who.At += way.Unit * math.min(speed * dt, way.Magnitude)
	return false
end

local function draw(who: Person, now: number, dt: number)
	if now >= who.GroundAt then
		who.GroundAt = now + 0.12
		who.Model:SetAttribute("Floor", floorAt(who.At))
	end
	local floor = (who.Model:GetAttribute("Floor") :: number?) or who.At.Y
	who.At = Vector3.new(who.At.X, who.At.Y + (floor - who.At.Y) * math.min(1, 14 * dt), who.At.Z)
	;(who.Model.PrimaryPart :: BasePart).CFrame = CFrame.new(who.At) * CFrame.Angles(0, who.Yaw, 0)
	Moves[who.Move](who.Joints, now, who.Seed)
end

--========================================================================
-- What is there while something is going on
--========================================================================

local folder: Folder? = nil
local label: { Name: TextLabel, Detail: TextLabel }? = nil
local barnaby: Person? = nil
local family: { Person } = {}
local planks: { { Part: BasePart, Goes: number } } = {} -- each one gives way below this health
local shown, shownPhase, phaseAt = "", "", 0

local panel: { Frame: Frame, Title: TextLabel, Task: TextLabel, Fill: Frame, Left: TextLabel }

local function part(name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material, transparency: number): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = material
	p.Transparency = transparency
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = folder
	return p
end

local function frameNow(): CFrame
	return (runState:GetAttribute("TownAt") :: CFrame?) or CFrame.new(EventConfig.Patch)
end

--[[ Where the trouble is and its colour, for the minimap. ]]
function EventController.Where(): (Vector3?, Color3?)
	local event = EventConfig.Get(runState and runState:GetAttribute("Town"))
	if event and shownPhase == "On" then
		return frameNow().Position, event.Color
	end
	return nil, nil
end

local function clear()
	if folder then
		folder:Destroy()
		folder = nil
	end
	label = nil
	table.clear(family)
	table.clear(planks)
end

-- Each plank across the door: how high, how far it tilts, how wide, and when it goes.
local BOARDS = {
	{ 2.0, 5, 7.6, 0.12 }, { 3.6, -7, 7.9, 0.45 }, { 5.1, 4, 7.5, 0.72 }, { 6.6, -5, 7.8, 0.28 }, { 8.0, 8, 7.0, 0.88 },
	{ 4.4, 42, 10.6, 0.6 },
}

local function buildHouse(frame: CFrame)
	for i, board in ipairs(BOARDS) do
		local shade = 0.86 + (i % 3) * 0.09
		-- The slanted one is nailed over the rest.
		local at = frame * CFrame.new(0, board[1], if i == #BOARDS then 1.15 else 1.6) * CFrame.Angles(0, 0, math.rad(board[2]))
		local plank = part("Plank", Vector3.new(board[3], 0.85, 0.4), at, Color3.fromRGB(122 * shade, 76 * shade, 46 * shade), Enum.Material.Wood, 0)
		plank.CanCollide = true
		plank.CastShadow = true
		table.insert(planks, { Part = plank, Goes = board[4] })
	end
	-- Smoke and embers off the step, so it can be picked out from down the street.
	for side = -1, 1, 2 do
		local pot = part("Fire", Vector3.new(1.4, 0.4, 1.4), frame * CFrame.new(side * 8.5, 0.3, -2), Color3.fromRGB(40, 32, 30), Enum.Material.Slate, 0)
		local fire = Instance.new("Fire")
		fire.Heat = 7
		fire.Size = 6
		fire.Parent = pot
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 150, 60)
		light.Range = 15
		light.Brightness = 0.7
		light.Parent = pot
	end
	local inside = { { "Mum", -1.7, 4.2 }, { "Dad", 1.5, 4.8 }, { "Kid", 0.3, 3.4 } }
	local _, yaw = frame:ToOrientation()
	for _, one in ipairs(inside) do
		local at = (frame * CFrame.new(one[2], 1, one[3])).Position
		local who = person(one[1], at, yaw, folder :: Folder)
		if who then
			table.insert(family, who)
		end
	end
end

local function build(event: EventConfig.Event)
	clear()
	local new = Instance.new("Folder")
	new.Name = "Town"
	new.Parent = Workspace
	folder = new

	local frame = frameNow()
	for _, look in ipairs({ { 6, 0.88 }, { 2, 0.55 } }) do
		local beam = part("Beam", Vector3.new(BEAM_HEIGHT, look[1], look[1]), CFrame.new(frame.Position + Vector3.new(0, BEAM_HEIGHT / 2 + 30, 0)) * UPRIGHT,
			event.Color, Enum.Material.Neon, look[2]) :: Part
		beam.Shape = Enum.PartType.Cylinder
	end
	local post = part("Sign", Vector3.one * 0.2, CFrame.new(frame.Position + Vector3.new(0, if event.Id == "House" then 16 else 13, 0)), event.Color, Enum.Material.Neon, 1)
	local sign = Create.new("BillboardGui", { Name = "Sign", Size = UDim2.fromOffset(320, 52), AlwaysOnTop = true, LightInfluence = 0, Parent = post })
	local function line(name: string, y: number, height: number, size: number, color: Color3): TextLabel
		return Create.new("TextLabel", {
			Name = name, Size = UDim2.new(1, 0, 0, height), Position = UDim2.fromOffset(0, y), BackgroundTransparency = 1,
			Font = Theme.Font.Display, TextSize = size, TextColor3 = color, TextStrokeTransparency = 0.35, Text = "", Parent = sign,
		}) :: TextLabel
	end
	label = { Name = line("Title", 0, 28, 22, event.Color), Detail = line("Detail", 28, 22, 17, Color3.new(1, 1, 1)) }
	if event.Id == "House" then
		buildHouse(frame)
	end
end

--[[ Knocks out a plank: it tumbles into the street and is gone. ]]
local function breakPlank(plank: BasePart)
	local frame = frameNow()
	VFX.Sound("Thud", plank)
	VFX.Burst(plank.Position, Color3.fromRGB(190, 140, 90), 0.7)
	plank.CanCollide = false
	local out = frame * CFrame.new(math.random(-4, 4), 0.4, -4 - math.random() * 4) * CFrame.Angles(0, math.random() * 6, 0)
	TweenService:Create(plank, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = out }):Play()
	task.delay(2.5, function()
		TweenService:Create(plank, TweenInfo.new(0.6), { Transparency = 1 }):Play()
	end)
end

--========================================================================
-- Every frame
--========================================================================

--[[ The nearest raider to Barnaby that is in his patch. ]]
local function nearestThief(who: Person, centre: Vector3): Vector3?
	local best: Vector3?, bestGap = nil, math.huge
	HordeController.ForEach(function(at)
		local flat = Vector3.new(at.X - centre.X, 0, at.Z - centre.Z).Magnitude
		if flat <= EventConfig.PatchRadius + 8 then
			local gap = (at - who.At).Magnitude
			if gap < bestGap then
				best, bestGap = at, gap
			end
		end
	end, function() end)
	return best
end

local wanderTo: Vector3? = nil
local wanderAt = 0

local function stepBarnaby(eye: Vector3, now: number, dt: number)
	local centre = EventConfig.Patch
	if (eye - centre).Magnitude > SEEN then
		-- The patch may not have streamed in, and nobody can see him anyway.
		if barnaby then
			barnaby.Model:Destroy()
			barnaby = nil
		end
		return
	end
	local who = barnaby
	if not who then
		barnaby = person("Farmer", centre + Vector3.new(4, 0.3, 2), 0, Workspace)
		return
	end
	local farm = shown == "Farm"
	if farm and shownPhase == "Won" then
		who.Move = "Cheer"
		face(who, eye, dt)
		chatter(who, LINES.FarmWon, 1.5, now)
	elseif farm and shownPhase == "Lost" then
		who.Move = "Mourn"
		chatter(who, LINES.FarmLost, 1.5, now)
	else
		-- He goes for anything green in his patch, event or not.
		local thief = nearestThief(who, centre)
		if thief then
			local gap = Vector3.new(thief.X - who.At.X, 0, thief.Z - who.At.Z).Magnitude
			if gap > 4.6 then
				who.Move = "Charge"
				go(who, thief, 15, dt)
			else
				who.Move = "Poke"
				face(who, thief, dt)
			end
			chatter(who, LINES.Fight, 0.8, now)
		elseif farm then
			who.Move = "Shout"
			chatter(who, LINES.Fight, 1, now)
		else
			if now >= wanderAt then
				wanderAt = now + 9 + math.random() * 6
				local a = math.random() * 6.3
				wanderTo = centre + Vector3.new(math.cos(a), 0, math.sin(a)) * math.random(4, 13)
			end
			if wanderTo and not go(who, wanderTo, 5, dt) then
				who.Move = "Run"
			else
				who.Move = "Mutter"
			end
			chatter(who, LINES.Mutter, 11, now)
		end
	end
	-- His run is slowed for a stroll by giving it slower time.
	draw(who, if who.Move == "Run" then now * 0.5 else now, dt)
end

local function stepFamily(eye: Vector3, now: number, dt: number)
	local frame = frameNow()
	if (eye - frame.Position).Magnitude > SEEN then
		return
	end
	local since = now - phaseAt
	for i, who in ipairs(family) do
		local kid = who.Model.Name == "Kid"
		if shownPhase == "On" then
			who.Move = if i == 1 then "Shout" elseif kid then "Cheer" else "Cower"
			chatter(who, if kid then LINES.Kid else LINES.Trapped, 3, now)
		elseif shownPhase == "Won" then
			local spot = (frame * CFrame.new((i - 2) * 4, 0, -6 - (i % 2) * 1.5)).Position
			if since < 0.3 + i * 0.25 then
				who.Move = "Idle"
			elseif go(who, spot, 11, dt) then
				who.Move = "Cheer"
				face(who, eye, dt)
				chatter(who, if kid then LINES.KidWon else LINES.HomeWon, 1.5, now)
			else
				who.Move = "Run"
			end
		else
			-- Out past them and away. Where to, nobody asks.
			who.Move = "Flee"
			go(who, (frame * CFrame.new((i - 2) * 14, 0, -46)).Position, 21, dt)
			if i == 1 then
				chatter(who, LINES.HomeLost, 0.6, now)
			end
			local fade = math.clamp((since - 2) / 0.8, 0, 1)
			for _, p in ipairs(who.Model:GetChildren()) do
				if p:IsA("BasePart") and p ~= who.Model.PrimaryPart then
					p.Transparency = fade
				end
			end
			if fade >= 1 and who.Speech then
				who.Speech.Visible = false
			end
		end
		draw(who, now, dt)
	end
end

local lastHealth = 1

local function step(dt: number)
	local now = os.clock()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	stepBarnaby(eye, now, dt)
	local event = EventConfig.Get(shown)
	if not event or not folder then
		return
	end
	stepFamily(eye, now, dt)

	local health = (runState:GetAttribute("TownHealth") :: number?) or 0
	for i = #planks, 1, -1 do
		if (health < planks[i].Goes and shownPhase == "On") or shownPhase == "Won" or shownPhase == "Lost" then
			breakPlank(planks[i].Part)
			table.remove(planks, i)
		end
	end
	local on = shownPhase == "On"
	panel.Frame.Visible = on
	if on then
		local left = runState:GetAttribute("TownLeft") or 0
		panel.Fill.Size = UDim2.fromScale(math.clamp(health, 0, 1), 1)
		panel.Fill.BackgroundColor3 = if health < 0.35 then Color3.fromRGB(230, 70, 50) else event.Color
		panel.Left.Text = string.format("%s   %d %s left", event.Health, left, if left == 1 then "raider" else "raiders")
		if health < lastHealth - 0.001 then
			panel.Title.TextColor3 = Color3.new(1, 1, 1)
		else
			panel.Title.TextColor3 = panel.Title.TextColor3:Lerp(event.Color, math.min(1, 6 * dt))
		end
		lastHealth = health
	end
	if label then
		local away = (eye - frameNow().Position).Magnitude
		label.Name.Text = if on and away > 26 then string.upper(event.Name) else ""
		label.Detail.Text = if on and away > 26 then string.format("%s   %d studs", event.Task, away) else ""
	end
end

--========================================================================
-- Start
--========================================================================

local function onChanged()
	local id = runState:GetAttribute("Town") or ""
	local phase = runState:GetAttribute("TownPhase") or ""
	if phase == "" or id == "" then
		clear()
		panel.Frame.Visible = false
		if shown == "Farm" and barnaby then
			hush(barnaby)
		end
		shown, shownPhase = "", ""
		return
	end
	local event = EventConfig.Get(id)
	if not event then
		return
	end
	if id ~= shown then
		shown = id
		lastHealth = 1
		panel.Title.Text = string.upper(event.Name)
		panel.Task.Text = event.Task
		build(event)
	end
	if phase ~= shownPhase then
		shownPhase, phaseAt = phase, os.clock()
		for _, who in ipairs(family) do
			hush(who)
		end
		if barnaby then
			hush(barnaby)
		end
		if phase ~= "On" and folder then
			for _, item in ipairs(folder:GetChildren()) do
				if item.Name == "Beam" or item.Name == "Fire" then
					item:Destroy()
				end
			end
		end
	end
end

local function buildPanel()
	local gui = Create.new("ScreenGui", { Name = "TownHud", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 1 }) :: ScreenGui
	-- Under the map.
	local frame = Create.new("Frame", {
		Name = "Panel", Size = UDim2.fromOffset(232, 74), Position = UDim2.fromOffset(18, 292), BackgroundTransparency = 1, Visible = false, Parent = gui,
	}) :: Frame
	local function text(name: string, y: number, height: number, size: number, color: Color3): TextLabel
		return Create.new("TextLabel", {
			Name = name, Size = UDim2.new(1, 0, 0, height), Position = UDim2.fromOffset(0, y), BackgroundTransparency = 1, Font = Theme.Font.Display,
			TextSize = size, TextColor3 = color, TextStrokeTransparency = 0.4, TextXAlignment = Enum.TextXAlignment.Left, Text = "", Parent = frame,
		}) :: TextLabel
	end
	local title = text("Title", 0, 22, 18, Color3.new(1, 1, 1))
	local task_ = text("Task", 20, 18, 15, Color3.fromRGB(225, 225, 230))
	local fill = Create.new("Frame", { Name = "Fill", Size = UDim2.fromScale(1, 1), BorderSizePixel = 0 }, { Create.Corner(Theme.Radius.Small) }) :: Frame
	Create.new("Frame", {
		Name = "Bar", Size = UDim2.new(1, 0, 0, 11), Position = UDim2.fromOffset(0, 41), BackgroundColor3 = Theme.Color.Backdrop,
		BackgroundTransparency = 0.25, BorderSizePixel = 0, Parent = frame,
	}, { Create.Corner(Theme.Radius.Small), Create.Stroke(Theme.Color.Divider), fill })
	local left = text("Left", 54, 18, 14, Color3.fromRGB(225, 225, 230))
	panel = { Frame = frame, Title = title, Task = task_, Fill = fill, Left = left }

	local playerGui = player:WaitForChild("PlayerGui")
	local old = playerGui:FindFirstChild("TownHud")
	if old then
		old:Destroy()
	end
	gui.Parent = playerGui
end

local started = false

function EventController.Start()
	if started then
		return
	end
	started = true
	runState = ReplicatedStorage:WaitForChild("RunState") :: Folder
	ground.FilterDescendantsInstances = { Workspace.Terrain, Workspace:WaitForChild("World") }
	buildPanel()
	runState:GetAttributeChangedSignal("TownPhase"):Connect(onChanged)
	runState:GetAttributeChangedSignal("Town"):Connect(onChanged)
	runState:GetAttributeChangedSignal("TownBite"):Connect(function()
		local at = runState:GetAttribute("TownBite")
		if typeof(at) == "Vector3" then
			VFX.Burst(at + Vector3.new(0, 1, 0), Color3.fromRGB(120, 220, 80), 1.1)
		end
	end)
	onChanged()
	RunService.RenderStepped:Connect(step)
end

return EventController
