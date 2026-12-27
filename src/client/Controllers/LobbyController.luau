--!strict
--[[
	LobbyController — the plaza between runs, as you see it.

	A stand for each class with its gun turning over it, and a ring of light to step
	into when you are ready. Walking up to a stand asks to be that class, and so does
	its number key. All of it is only on this screen, and gone once a run starts:
	LobbyService and LoadoutService decide everything.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")
local UIModules = Modules:WaitForChild("UI")

local ClassConfig = require(Config.ClassConfig)
local Create = require(UIModules.Create)
local GunConfig = require(Config.GunConfig)
local GunMeshes = require(Modules.GunMeshes)
local LobbyConfig = require(Config.LobbyConfig)
local Remotes = require(Modules.Remotes)
local Theme = require(UIModules.Theme)
local VFX = require(Modules.VFX)

local LobbyController = {}

local player = Players.LocalPlayer

local WAITING = Color3.fromRGB(255, 205, 92)
local READY = Color3.fromRGB(110, 235, 130)
local STONE = Color3.fromRGB(92, 92, 100)
local RIM_PARTS = 28
local GUN_LENGTH = 4.4 -- every gun is shown about this big
local GUN_HEIGHT = 4.1
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

type Stand = {
	Class: string, Base: Vector3, Color: Color3,
	Rim: BasePart, Light: PointLight, Tag: TextLabel, Status: string,
	Gun: { { Part: BasePart, Offset: CFrame } },
}

local client: any
local runState: Instance

local folder: Folder? = nil
local stands: { Stand } = {}
local rim: { BasePart } = {}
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

--[[ A round, flat thing on the ground. ]]
local function disc(name: string, at: Vector3, across: number, tall: number, color: Color3, material: Enum.Material, transparency: number): BasePart
	local p = part(name, color, material, transparency)
	;(p :: Part).Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(tall, across, across)
	p.CFrame = CFrame.new(at + Vector3.new(0, tall / 2, 0)) * UPRIGHT
	return p
end

local below = RaycastParams.new()
below.FilterType = Enum.RaycastFilterType.Exclude
below.RespectCanCollide = true

local function ground(at: Vector3): Vector3
	local ignore: { Instance } = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	below.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(at + Vector3.new(0, 5, 0), Vector3.new(0, -12, 0), below)
	return if hit then hit.Position else at
end

--[[ Words standing in the air, measured in studs so they never overlap. ]]
local function sign(at: Vector3, size: Vector2): (string, number, number, Color3, Enum.Font) -> TextLabel
	local post = part("Sign", Color3.new(), Enum.Material.SmoothPlastic, 1)
	post.Size = Vector3.one * 0.2
	post.CFrame = CFrame.new(at)
	local board = Create.new("BillboardGui", {
		Name = "Words", Size = UDim2.fromScale(size.X, size.Y), LightInfluence = 0, MaxDistance = 120, Parent = post,
	})
	return function(name, from, tall, color, font)
		return Create.new("TextLabel", {
			Name = name, Size = UDim2.fromScale(1, tall), Position = UDim2.fromScale(0, from), BackgroundTransparency = 1,
			Font = font, TextScaled = true, TextWrapped = true, TextColor3 = color, TextStrokeTransparency = 0.35, Text = "", Parent = board,
		}) :: TextLabel
	end
end

--[[ Puts the class's gun over its stand, once its model is here. ]]
local function hang(stand: Stand)
	local class = ClassConfig.Get(stand.Class) :: ClassConfig.Class
	if #stand.Gun > 0 or not GunMeshes.Has(class.Gun) then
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
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(stands)
	table.clear(rim)
	title, detail = nil, nil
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
		local at = LobbyConfig.Stands[index]
		if not at then
			break
		end
		local class = ClassConfig.Get(id) :: ClassConfig.Class
		local gun = GunConfig.Get(class.Gun) :: GunConfig.Gun
		local base = ground(at)
		disc("Step", base, 5.4, 0.45, STONE, Enum.Material.Slate, 0)
		local glow = disc("Rim", base + Vector3.new(0, 0.45, 0), 4.6, 0.12, class.Color, Enum.Material.Neon, 0.3)
		disc("Top", base + Vector3.new(0, 0.45, 0), 4, 0.5, STONE, Enum.Material.Slate, 0)

		local light = Instance.new("PointLight")
		light.Color = class.Color
		light.Range = 12
		light.Parent = glow

		local write = sign(base + Vector3.new(0, 8.6, 0), Vector2.new(8.6, 4.2))
		write("Name", 0, 0.32, class.Color, Theme.Font.Display).Text = string.format("%d  %s", index, string.upper(class.Name))
		write("Gun", 0.32, 0.15, Theme.Color.Text, Theme.Font.Bold).Text = string.format("%s   F %s", gun.Name, class.Ability.Name)
		write("Passive", 0.49, 0.34, Theme.Color.Text, Theme.Font.Medium).Text = class.Passive
		local stand: Stand = {
			Class = id, Base = base, Color = class.Color, Rim = glow, Light = light, Status = "",
			Tag = write("Tag", 0.85, 0.15, READY, Theme.Font.Bold), Gun = {},
		}
		stands[index] = stand
		hang(stand)
	end

	local middle = ground(LobbyConfig.Circle)
	disc("Circle", middle, LobbyConfig.Radius * 2, 0.08, WAITING, Enum.Material.Neon, 0.82)
	for i = 1, RIM_PARTS do
		local angle = 2 * math.pi * i / RIM_PARTS
		local p = part("Edge", WAITING, Enum.Material.Neon, 0.1)
		p.Size = Vector3.new(0.35, 0.3, 2 * math.pi * LobbyConfig.Radius / RIM_PARTS * 0.7)
		p.CFrame = CFrame.new(middle + Vector3.new(math.cos(angle), 0, math.sin(angle)) * LobbyConfig.Radius + Vector3.new(0, 0.15, 0))
			* CFrame.Angles(0, -angle, 0)
		rim[i] = p
	end
	local write = sign(middle + Vector3.new(0, 7.5, 0), Vector2.new(11, 3.4))
	title = write("Title", 0, 0.6, WAITING, Theme.Font.Display)
	detail = write("Detail", 0.62, 0.36, Theme.Color.Text, Theme.Font.Medium)
end

local function ask(index: number)
	local id = ClassConfig.Order[index]
	if id and client.Loadout.Class ~= id then
		VFX.Sound("Pick", Workspace.CurrentCamera)
		;(Remotes.Get("ClassRequest") :: RemoteEvent):FireServer(id)
	end
end

local function step()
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
		stand.Rim.Transparency = if yours then 0 else 0.55
		stand.Light.Brightness = if yours then 3 else 0.8
		stand.Tag.Text = if yours then "THIS IS YOU" else ""
		local at = CFrame.new(stand.Base + Vector3.new(0, GUN_HEIGHT + math.sin(now * 1.6 + index) * 0.18, 0))
			* CFrame.Angles(0, now * (if yours then 1.5 else 0.6) + index, 0)
		for _, piece in ipairs(stand.Gun) do
			table.insert(moved, piece.Part)
			table.insert(places, at * piece.Offset)
		end
	end
	if #moved > 0 then
		Workspace:BulkMoveTo(moved, places, Enum.BulkMoveMode.FireCFrameChanged)
	end

	local color = if inside then READY else WAITING
	for _, p in ipairs(rim) do
		p.Color = color
	end
	local here, ready = runState:GetAttribute("Here") or 1, runState:GetAttribute("Ready") or 0
	local endsAt = runState:GetAttribute("PhaseEndsAt") or 0
	local left = if endsAt > 0 then math.max(math.ceil(endsAt - Workspace:GetServerTimeNow()), 0) else 0
	if title and detail then
		title.TextColor3 = color
		title.Text = if endsAt > 0 then string.format("STARTING IN %d", left) else "STEP IN TO START"
		detail.Text = if here > 1 then string.format("%d of %d ready", ready, here)
			elseif client.Loadout.Class then "" else "Walk up to a stand to choose your class"
	end
	if endsAt > 0 and left ~= countdown and left <= 3 and left > 0 then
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

	local function onPhase()
		local open = runState:GetAttribute("Phase") == "Lobby"
		if open and not folder then
			build()
		elseif not open and folder then
			clear()
		end
	end
	runState:GetAttributeChangedSignal("Phase"):Connect(onPhase)
	onPhase()

	-- The guns may arrive after the stands are up.
	GunMeshes.Ready:Connect(function()
		for _, stand in ipairs(stands) do
			hang(stand)
		end
	end)

	local keys = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four }
	UserInputService.InputBegan:Connect(function(input, processed)
		local index = table.find(keys, input.KeyCode)
		if index and folder and not processed then
			ask(index)
		end
	end)

	RunService.RenderStepped:Connect(step)
end

return LobbyController
