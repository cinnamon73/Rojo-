--!strict
--[[
	LobbyController — brings the lobby island to life on your screen.

	The island is in the place (Workspace.LobbyIsland). This adds what moves: the
	class on each podium, or just its gun until ClassPublisher has uploaded the bodies, the portal, and the dais that
	lights up as people get ready. Walking up to a podium asks to be that class, and so
	does its number key. It also covers the screen while you travel. LobbyService and
	LoadoutService decide everything.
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

local ClassBody = require(Modules.ClassBody)
local ClassBodyConfig = require(Config.ClassBodyConfig)
local ClassConfig = require(Config.ClassConfig)
local Create = require(UIModules.Create)
local DifficultyConfig = require(Config.DifficultyConfig)
local GunConfig = require(Config.GunConfig)
local GunMeshes = require(Modules.GunMeshes)
local LobbyConfig = require(Config.LobbyConfig)
local Remotes = require(Modules.Remotes)
local Theme = require(UIModules.Theme)
local VFX = require(Modules.VFX)

local StoreKit = require(script.Parent.StoreKit)

local LobbyController = {}

local player = Players.LocalPlayer

local WAITING = Color3.fromRGB(255, 205, 92)
local READY = Color3.fromRGB(110, 235, 130)
local SLEEPING = Color3.fromRGB(92, 78, 140) -- a portal gem nobody has lit
local VEIL, VEIL_READY = Color3.fromRGB(92, 58, 190), Color3.fromRGB(70, 190, 130)
local GEMS = 5
local GUN_LENGTH = 4.6 -- every gun is shown about this big
local GUN_HEIGHT = 3.6
local STEP = -0.65 -- the top of an old shrine's step, from its place in LobbyConfig
local FIGURE = 1.65 -- how much bigger than a player the class on a podium is
local SIGN = 12 -- from the feet to the middle of what it says about a class, clear of the tallest hat
local READ = 34 -- how near you have to be to be shown that
local PLATE = Vector3.new(0, 1.7, -9.4) -- the name, in front of the podium and low

type Stand = {
	Class: string, Base: Vector3, Color: Color3, Light: PointLight, Tag: TextLabel,
	Gun: { { Part: BasePart, Offset: CFrame } },
	Figure: Figure?,
	Size: number,
}
-- The class itself, standing there with its gun.
type Figure = {
	At: CFrame, Skin: BasePart?, Bones: { [string]: Bone }, Pieces: { { Part: BasePart, Limb: string, Offset: CFrame } },
	Gun: { { Part: BasePart, Offset: CFrame } },
}

local client: any
local pill: TextLabel
local runState: Instance

local folder: Folder? = nil
local stands: { Stand } = {}
local swirlHome: { Part: BasePart, Home: CFrame }? = nil
local coinHome: { Part: BasePart, Home: CFrame }? = nil -- the big coin over the shop
local spin = 0
local cover: Frame
local coverText: TextLabel
local title: TextLabel? = nil
local detail: TextLabel? = nil
local countdown = 0 -- the last second heard
local atStand: number? = nil

local function part(name: string, color: Color3, material: Enum.Material, transparency: number): BasePart
	local p = Instance.new("Part")
	p.Name = name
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

--[[ Words standing in the air, measured in studs so they never overlap. ]]
local function sign(at: Vector3, size: Vector2, far: number, panel: boolean?): (string, number, number, Color3, Enum.Font) -> TextLabel
	local post = part("Sign", Color3.new(), Enum.Material.SmoothPlastic, 1)
	post.Size = Vector3.one * 0.2
	post.CFrame = CFrame.new(at)
	local board = Create.new("BillboardGui", {
		Name = "Words", Size = UDim2.fromScale(size.X, size.Y), LightInfluence = 0, MaxDistance = far, Parent = post,
	})
	-- Words this small need something dark behind them.
	local parent: Instance = board
	if panel then
		local back = Create.new("Frame", {
			Name = "Back", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Color.Backdrop, BackgroundTransparency = 0.3,
			BorderSizePixel = 0, Parent = board,
		}, { Create.Corner(UDim.new(0.08, 0)) })
		parent = Create.new("Frame", {
			Name = "Inside", Size = UDim2.fromScale(0.92, 0.9), Position = UDim2.fromScale(0.04, 0.05), BackgroundTransparency = 1, Parent = back,
		})
	end
	return function(name, from, tall, color, font)
		return Create.new("TextLabel", {
			Name = name, Size = UDim2.fromScale(1, tall), Position = UDim2.fromScale(0, from), BackgroundTransparency = 1,
			Font = font, TextScaled = true, TextWrapped = true, TextColor3 = color, TextStrokeTransparency = 0.15, Text = "", Parent = parent,
		}) :: TextLabel
	end
end

--[[ Stands the class on its shrine, once its body and gun are here. False until then. ]]
local function pose(stand: Stand): boolean
	local hold = ClassBodyConfig.Stands[stand.Class]
	local body = ClassBody.Find(ReplicatedStorage, stand.Class)
	if stand.Figure or not body or not hold or not GunMeshes.Has(hold.Gun) then
		return stand.Figure ~= nil
	end
	local feet = stand.Base
	local middle = LobbyConfig.Court -- they look in at you
	local figure: Figure = {
		At = CFrame.lookAt(feet, Vector3.new(middle.X, feet.Y, middle.Z)), Skin = nil, Bones = {}, Pieces = {}, Gun = {},
	}
	local copy = body:Clone()
	copy.Name = stand.Class .. "Figure"
	copy:ScaleTo(stand.Size) -- the bones too, which changing Size would leave behind
	for _, piece in ipairs(copy:GetChildren()) do
		if piece:IsA("BasePart") then
			local offset = CFrame.new((piece:GetAttribute("Offset") :: Vector3) * stand.Size)
			if piece.Name == "Skin" then
				figure.Skin, figure.Bones = piece, ClassBody.Bones(piece)
				piece.CFrame = figure.At * offset
			else
				table.insert(figure.Pieces, { Part = piece, Limb = piece:GetAttribute("Limb") :: string, Offset = offset })
			end
		end
	end
	copy.Parent = folder
	for _, piece in ipairs(GunMeshes.Copy(hold.Gun, hold.GunSize * stand.Size, CFrame.identity)) do
		table.insert(figure.Gun, { Part = piece, Offset = piece.CFrame })
		piece.Anchored = true
		piece.CanCollide = false
		piece.CanQuery = false
		piece.CanTouch = false
		piece.Parent = copy
	end
	-- So you walk up to them and not into them.
	local solid = part("Solid", Color3.new(), Enum.Material.SmoothPlastic, 1)
	solid.Size = Vector3.new(2.4, 5.4, 2.4) * stand.Size
	solid.CFrame = figure.At * CFrame.new(0, 2.7 * stand.Size, 0)
	solid.CanCollide = true
	-- The gun is in their hands now.
	for _, piece in ipairs(stand.Gun) do
		piece.Part:Destroy()
	end
	table.clear(stand.Gun)
	stand.Figure = figure
	return true
end

--[[ Puts the class's gun over its stand, once its model is here. ]]
local function hang(stand: Stand)
	local class = ClassConfig.Get(stand.Class) :: ClassConfig.Class
	if pose(stand) or #stand.Gun > 0 or not GunMeshes.Has(class.Gun) then
		return
	end
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	local copies = GunMeshes.Copy(class.Gun, 1, CFrame.identity)
	for _, copy in ipairs(copies) do
		low = low:Min(copy.Position - copy.Size / 2)
		high = high:Max(copy.Position + copy.Size / 2)
	end
	local size = high - low
	local scale = GUN_LENGTH / math.max(size.X, size.Y, size.Z, 0.1)
	local middle = (low + high) / 2
	for _, copy in ipairs(copies) do
		local offset = CFrame.new((copy.Position - middle) * scale)
		copy.Size *= scale
		copy.Anchored = true
		copy.CanCollide = false
		copy.CanQuery = false
		copy.CanTouch = false
		copy.CFrame = CFrame.new(stand.Base + Vector3.new(0, GUN_HEIGHT, 0)) * offset
		copy.Parent = folder
		table.insert(stand.Gun, { Part = copy, Offset = offset })
	end
end

local function clear()
	if pill then
		pill.Visible = false
	end
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(stands)
	title, detail = nil, nil
	swirlHome = nil
	coinHome = nil
	countdown = 0
	atStand = nil
end

local function build()
	clear()
	local new = Instance.new("Folder")
	new.Name = "Lobby"
	new.Parent = Workspace
	folder = new

	for index, id in ipairs(ClassConfig.Order) do
		local frame = LobbyConfig.StandFrame(index)
		-- On top of the podium, or on the step of a shrine while there are no podiums.
		local up = if ReplicatedStorage:GetAttribute("ClassCourt") then LobbyConfig.CourtMiddle.Y + LobbyConfig.PodiumTops[id] else frame.Y + STEP
		local base = Vector3.new(frame.X, up, frame.Z)
		local class = ClassConfig.Get(id) :: ClassConfig.Class
		local gun = GunConfig.Get(class.Gun) :: GunConfig.Gun
		local lamp = part("Lamp", class.Color, Enum.Material.Neon, 1)
		lamp.Size = Vector3.one * 0.2
		lamp.Position = base + frame.LookVector * 7 + Vector3.new(0, 7, 0)
		local light = Instance.new("PointLight")
		light.Color = class.Color
		light.Range = 24
		light.Parent = lamp

		local size = FIGURE * (LobbyConfig.Bigger[id] or 1)
		local plate = sign((frame * CFrame.new(PLATE)).Position, Vector2.new(9, 2.2), 130)
		plate("Name", 0, 0.66, class.Color, Theme.Font.Display).Text = string.format("%d  %s", index, string.upper(class.Name))
		-- Only once you are close: seven of these at once would hide what they are about.
		local write = sign(base + Vector3.new(0, SIGN * size / FIGURE + 0.8, 0), Vector2.new(11, 5), READ, true)
		write("Gun", 0, 0.15, Theme.Color.Text, Theme.Font.Bold).Text = "Starts with: " .. gun.Name
		write("Plays", 0.17, 0.38, Theme.Color.Text, Theme.Font.Medium).Text = table.concat(class.Plays, "\n")
		write("Ability", 0.58, 0.16, class.Color, Theme.Font.Bold).Text = "F   " .. class.Ability.Name
		write("Short", 0.75, 0.25, Theme.Color.Text, Theme.Font.Medium).Text = class.Ability.Short
		local stand: Stand = {
			Class = id, Base = base, Color = class.Color, Light = light,
			Tag = plate("Tag", 0.68, 0.32, READY, Theme.Font.Bold), Gun = {}, Size = size,
		}
		stands[index] = stand
		hang(stand)
	end

	local write = sign(LobbyConfig.Circle + Vector3.new(0, 9, 0), Vector2.new(17, 5.2), 400)
	title = write("Title", 0, 0.6, WAITING, Theme.Font.Display)
	detail = write("Detail", 0.62, 0.36, Theme.Color.Text, Theme.Font.Medium)
end

--[[ The names of those who are not on the dais yet. ]]
local function missing(): string
	local names = {}
	for _, other in ipairs(Players:GetPlayers()) do
		local body = other.Character
		local root = body and body:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root or not LobbyConfig.InCircle(root.Position) then
			table.insert(names, if other == player then "you" else other.DisplayName)
		end
	end
	if #names == 0 then
		return ""
	elseif #names > 3 then
		return string.format("Waiting for %d players", #names)
	end
	return "Waiting for " .. table.concat(names, ", ")
end

--[[ The parts of the island that change. They may not have streamed in, so each is
     looked for every time. ]]
local function dress(inside: boolean, going: boolean, left: number, dt: number)
	local island = Workspace:FindFirstChild("LobbyIsland")
	local dais = island and island:FindFirstChild("Dais")
	local glow = dais and dais:FindFirstChild("Glow") :: BasePart?
	if glow then
		glow.Color = if inside or going then READY else WAITING
	end
	local shop = island and island:FindFirstChild("Shop")
	local coin = shop and shop:FindFirstChild("Coin") :: BasePart?
	if coin then
		if not coinHome or coinHome.Part ~= coin then
			coinHome = { Part = coin, Home = coin.CFrame }
		end
		local now = os.clock()
		coin.CFrame = (coinHome :: any).Home * CFrame.new(0, math.sin(now * 1.4) * 0.35, 0) * CFrame.Angles(0, now * 1.1, 0)
	end
	local portal = island and island:FindFirstChild("Portal")
	if not portal then
		return
	end
	-- One gem for each second gone, so all five are lit as it opens.
	local lit = if going then math.clamp(LobbyConfig.Countdown - left + 1, 0, GEMS) else 0
	for i = 1, GEMS do
		local gem = portal:FindFirstChild("Gem" .. i) :: BasePart?
		if gem then
			gem.Material = if i <= lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
			gem.Color = if i <= lit then READY else SLEEPING
		end
	end
	local veil = portal:FindFirstChild("Veil") :: BasePart?
	if veil then
		-- The portal is the colour of how hard it is in there. Normal is its own violet.
		local id = runState:GetAttribute("Difficulty") or DifficultyConfig.Default
		local color = if id ~= DifficultyConfig.Default then DifficultyConfig.Get(id).Color:Lerp(Color3.new(), 0.25)
			elseif going then VEIL_READY else VEIL
		veil.Color = veil.Color:Lerp(color, math.min(dt * 4, 1))
	end
	local swirl = portal:FindFirstChild("Swirl") :: BasePart?
	if swirl then
		if not swirlHome or swirlHome.Part ~= swirl then
			swirlHome = { Part = swirl, Home = swirl.CFrame }
		end
		spin += dt * (if going then 1.2 + lit * 0.9 else 0.5)
		swirl.CFrame = (swirlHome :: any).Home * CFrame.Angles(0, 0, -spin)
	end
end

--[[ Hides the jump between the island and the town. ]]
local function buildCover()
	local gui = Create.new("ScreenGui", {
		Name = "Travel", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 50,
	}) :: ScreenGui
	cover = Create.new("Frame", {
		Name = "Cover", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(28, 16, 54),
		BackgroundTransparency = 1, BorderSizePixel = 0, Parent = gui,
	}) :: Frame
	coverText = Create.new("TextLabel", {
		Name = "Where", Size = UDim2.fromScale(0.6, 0.09), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1, Font = Theme.Font.Display, TextScaled = true, TextTransparency = 1,
		TextColor3 = Color3.fromRGB(214, 196, 255), Text = "", Parent = cover,
	}) :: TextLabel
	gui.Parent = player:WaitForChild("PlayerGui")
	local callGui = Create.new("ScreenGui", {
		Name = "RunCall", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 19, Parent = player:WaitForChild("PlayerGui"),
	})
	pill = Create.new("TextLabel", {
		Name = "Call", AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 40), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 18),
		BackgroundColor3 = Theme.Color.Backdrop, BackgroundTransparency = 0.12, BorderSizePixel = 0, Font = Theme.Font.Bold, TextSize = 18, Text = "", Visible = false, Parent = callGui,
	}, {
		Create.Corner(UDim.new(1, 0)), Create.Stroke(VEIL, 2),
		Create.Padding(0, { PaddingLeft = UDim.new(0, 22), PaddingRight = UDim.new(0, 22) }),
	}) :: TextLabel
	local function onTravel()
		local going = player:GetAttribute("Travelling") == true
		if going then
			coverText.Text = if RunPhase.Of(player) == "Lobby" then "THE ISLAND" else "DEFEND THE CASTLE: " .. string.upper(DifficultyConfig.Get(runState:GetAttribute("Difficulty")).Name)
			VFX.Sound("Cast", Workspace.CurrentCamera)
		end
		local how = TweenInfo.new(LobbyConfig.Fade, Enum.EasingStyle.Quad)
		TweenService:Create(cover, how, { BackgroundTransparency = if going then 0 else 1 }):Play()
		TweenService:Create(coverText, how, { TextTransparency = if going then 0 else 1 }):Play()
	end
	player:GetAttributeChangedSignal("Travelling"):Connect(onTravel)
	if player:GetAttribute("Travelling") then
		onTravel()
	end
end

--[[ Is this class sold, and not theirs? ]]
local function locked(id: string): string?
	local pass = (ClassConfig.Get(id) :: ClassConfig.Class).Pass
	return if pass and not StoreKit.Has(pass) then pass else nil
end

local function ask(index: number)
	local id = ClassConfig.Order[index]
	local pass = id and locked(id)
	if pass then
		StoreKit.Offer(pass)
	elseif id and client.Loadout.Class ~= id then
		VFX.Sound("Pick", Workspace.CurrentCamera)
		;(Remotes.Get("ClassRequest") :: RemoteEvent):FireServer(id)
	end
end

local function step(dt: number)
	if not folder then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local inside = root ~= nil and LobbyConfig.InCircle(root.Position)

	-- Once for each time you walk up to one, so a number key can still overrule it.
	local near = if root then LobbyConfig.StandAt(root.Position) else nil
	if near ~= atStand then
		atStand = near
		if near then
			ask(near)
		end
	end

	local now = os.clock()
	local moved, places = {}, {}
	for index, stand in ipairs(stands) do
		local yours = client.Loadout.Class == stand.Class
		stand.Light.Brightness = if yours then 3 else 0.8
		local sold = not yours and locked(stand.Class) ~= nil
		stand.Tag.Text = if yours then "THIS IS YOU" elseif sold then "BOUGHT WITH ROBUX" else ""
		stand.Tag.TextColor3 = if sold then WAITING else READY
		local at = CFrame.new(stand.Base + Vector3.new(0, GUN_HEIGHT + math.sin(now * 1.6 + index) * 0.18, 0))
			* CFrame.Angles(0, now * (if yours then 1.5 else 0.6) + index, 0)
		pose(stand) -- its body may still have been on the way
		for _, piece in ipairs(stand.Gun) do
			table.insert(moved, piece.Part)
			table.insert(places, at * piece.Offset)
		end
		local figure = stand.Figure
		if figure then
			local joints, grip = ClassBody.Stand(stand.Class, figure.At, math.sin(now * 1.5 + index * 1.7), stand.Size)
			if figure.Skin then
				ClassBody.Bend(figure.Skin, figure.Bones, joints)
			end
			for _, piece in ipairs(figure.Pieces) do
				local place = joints[piece.Limb] * piece.Offset
				if piece.Part.Name == "Pupils" and Workspace.CurrentCamera then
					place *= ClassBody.Gaze(place, Workspace.CurrentCamera.CFrame.Position, stand.Size)
				end
				table.insert(moved, piece.Part)
				table.insert(places, place)
			end
			for _, piece in ipairs(figure.Gun) do
				table.insert(moved, piece.Part)
				table.insert(places, grip * piece.Offset)
			end
		end
	end
	if #moved > 0 then
		Workspace:BulkMoveTo(moved, places, Enum.BulkMoveMode.FireCFrameChanged)
	end

	local color = if inside then READY else WAITING
	local here, ready = runState:GetAttribute("Here") or 1, runState:GetAttribute("Ready") or 0
	-- While others are away on a run, what counts is when you join them.
	local late = player:GetAttribute("Waiting") == true
	local endsAt = (if late then player:GetAttribute("JoinsAt") :: number? else runState:GetAttribute("PhaseEndsAt")) or 0
	local left = if endsAt > 0 then math.max(math.ceil(endsAt - Workspace:GetServerTimeNow()), 0) else 0
	if title and detail then
		-- White over the portal, which is green by then.
		title.TextColor3 = if endsAt > 0 then Color3.new(1, 1, 1) else color
		title.Text = if endsAt > 0 then string.format(if late then "JOINING IN %d" else "STARTING IN %d", left)
			elseif late then "STAND HERE TO JOIN" else "STAND HERE TO START"
		detail.Text = if late then string.format("A run is on. They are at wave %d, on %s", runState:GetAttribute("Wave") or 1, DifficultyConfig.Get(runState:GetAttribute("Difficulty")).Name)
			elseif endsAt > 0 then (if ready >= here then "Step off to stop it" elseif inside then missing() else "It starts without you if you are not here")
			elseif client.Loadout.Class then "" else "Choose a class on the court first"
	end
	dress(inside, endsAt > 0, left, dt)
	-- For anyone who is off shopping or right under the sign, and would miss what it says.
	local call = if not root then ""
		elseif inside then (if endsAt == 0 then "" elseif late then string.format("Joining in %d", left)
			elseif ready >= here then string.format("Starting in %d.  Step off to stop it", left)
			else string.format("Starting in %d.  %s", left, missing()))
		elseif late then string.format("A run is on, wave %d.  Stand at the portal to join in", runState:GetAttribute("Wave") or 1)
		elseif endsAt > 0 then string.format("The run starts in %d.  Stand at the portal, or stay here and join later", left)
		else ""
	pill.Text = call
	pill.Visible = call ~= ""
	pill.TextColor3 = if not late and left <= 10 then WAITING else Theme.Color.Text

	if endsAt > 0 and left ~= countdown and left > 0 then
		VFX.Sound("Pick", Workspace.CurrentCamera)
	end
	countdown = left
end

local started = false

function LobbyController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState
	runState = ReplicatedStorage:WaitForChild("RunState")
	buildCover()

	local function onPhase()
		local open = RunPhase.Of(player) == "Lobby"
		if open and not folder then
			build()
		elseif not open and folder then
			clear()
		end
	end
	RunPhase.Changed(player, onPhase)
	onPhase()

	-- The guns may arrive after the shrines are up.
	GunMeshes.Ready:Connect(function()
		for _, stand in ipairs(stands) do
			hang(stand)
		end
	end)

	local keys = {
		Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five, Enum.KeyCode.Six, Enum.KeyCode.Seven,
	}
	UserInputService.InputBegan:Connect(function(input, processed)
		local index = table.find(keys, input.KeyCode)
		-- On the dais they choose how hard it will be: DifficultyController.
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if index and folder and not processed and not (root and LobbyConfig.InCircle(root.Position) and not player:GetAttribute("Waiting")) then
			ask(index)
		end
	end)

	RunService.RenderStepped:Connect(step)
end

return LobbyController
