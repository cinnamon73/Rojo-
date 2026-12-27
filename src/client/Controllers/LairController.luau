--!strict
--[[
	LairController — how you find a lair in the forest, and its relic.

	A beam of light and a name with the distance while one is open, a ring on the
	ground showing how close you must be to hurt what lives there, and the relic
	itself once it is won. Friends wear theirs on their heads; yours is on your
	first gun (see CharmRack). All for show: LairService decides everything.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")
local UIModules = Modules:WaitForChild("UI")

local Create = require(UIModules.Create)
local Theme = require(UIModules.Theme)
local GunMeshes = require(Modules.GunMeshes)
local LairConfig = require(Config.LairConfig)
local RelicConfig = require(Config.RelicConfig)
local VFX = require(Modules.VFX)

local LairController = {}

local player = Players.LocalPlayer

local BEAM_HEIGHT = 420
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)
local RING_PARTS = 56
-- Beyond this the forest floor has not streamed in, so there is nothing to lay it on.
local RING_FROM = 260
local WORN = "WornRelic"
local HEAD_SCALE = 1.35
local RELIC_SCALE = 3.4

local runState: Folder
local client: any

local folder: Folder? = nil -- everything for the lair that is open now
local label: { Name: TextLabel, Detail: TextLabel }? = nil
local ring: { BasePart } = {}
local laid: { [number]: boolean } = {}
local layAt = 0
local relicParts: { { Part: BasePart, Offset: CFrame } } = {}
local relicAt = Vector3.zero

local function part(name: string, color: Color3, transparency: number): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Transparency = transparency
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = folder
	return p
end

local function lairNow(): LairConfig.Lair?
	return if runState then LairConfig.Get(runState:GetAttribute("Lair")) else nil
end

local function rootNow(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

--[[ Are you inside the ring of the one that is open? ]]
function LairController.Inside(): boolean
	local lair, root = lairNow(), rootNow()
	return lair ~= nil and root ~= nil and LairConfig.Inside(lair, root.Position)
end

--[[ Where the open lair is and its colour, for the minimap. ]]
function LairController.Where(): (Vector3?, Color3?)
	local lair = lairNow()
	if lair then
		return lair.Centre, lair.Color
	end
	return nil, nil
end

local function clear()
	if folder then
		folder:Destroy()
		folder = nil
	end
	label = nil
	table.clear(ring)
	table.clear(laid)
	table.clear(relicParts)
end

local function build(lair: LairConfig.Lair)
	clear()
	local new = Instance.new("Folder")
	new.Name = "Lair"
	new.Parent = Workspace
	folder = new

	local centre = (runState:GetAttribute("LairAt") :: Vector3?) or lair.Centre
	for _, look in ipairs({ { 7, 0.86 }, { 2.4, 0.5 } }) do
		local beam = part("Beam", lair.Color, look[2])
		beam.Shape = Enum.PartType.Cylinder
		beam.Size = Vector3.new(BEAM_HEIGHT, look[1], look[1])
		beam.CFrame = CFrame.new(centre + Vector3.new(0, BEAM_HEIGHT / 2 + 12, 0)) * UPRIGHT
	end

	local post = part("Sign", lair.Color, 1)
	post.Size = Vector3.one * 0.2
	post.CFrame = CFrame.new(centre + Vector3.new(0, 34, 0))
	local sign = Create.new("BillboardGui", {
		Name = "Sign", Size = UDim2.fromOffset(300, 52), AlwaysOnTop = true, LightInfluence = 0, Parent = post,
	})
	local function line(name: string, y: number, height: number, size: number, color: Color3): TextLabel
		return Create.new("TextLabel", {
			Name = name, Size = UDim2.new(1, 0, 0, height), Position = UDim2.fromOffset(0, y), BackgroundTransparency = 1,
			Font = Theme.Font.Display, TextSize = size, TextColor3 = color, TextStrokeTransparency = 0.35, Text = "", Parent = sign,
		}) :: TextLabel
	end
	label = { Name = line("Title", 0, 28, 22, lair.Color), Detail = line("Detail", 28, 22, 17, Color3.new(1, 1, 1)) }

	for i = 1, RING_PARTS do
		local p = part("Ring", lair.Color, 0.35)
		p.Size = Vector3.new(0.5, 0.5, 2 * math.pi * lair.Radius / RING_PARTS * 0.72)
		p.CFrame = CFrame.new(0, -500, 0)
		ring[i] = p
	end
	layAt = 0
end

local earth = RaycastParams.new()
earth.FilterType = Enum.RaycastFilterType.Include
earth.FilterDescendantsInstances = { Workspace.Terrain }

--[[ Puts down whichever pieces of the ring have ground under them by now. ]]
local function layRing(lair: LairConfig.Lair)
	for i, p in ipairs(ring) do
		if not laid[i] then
			local angle = 2 * math.pi * i / RING_PARTS
			local at = lair.Centre + Vector3.new(math.cos(angle), 0, math.sin(angle)) * lair.Radius
			local hit = Workspace:Raycast(at + Vector3.new(0, 50, 0), Vector3.new(0, -110, 0), earth)
			if hit then
				laid[i] = true
				p.CFrame = CFrame.new(hit.Position + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, -angle, 0)
			end
		end
	end
end

local function showRelic(lair: LairConfig.Lair)
	local relic = RelicConfig.Get(lair.Relic)
	if not relic or not folder then
		return
	end
	local centre = (runState:GetAttribute("LairAt") :: Vector3?) or lair.Centre
	relicAt = Vector3.new(centre.X + lair.Home.X, centre.Y, centre.Z + lair.Home.Z)
	local hit = Workspace:Raycast(relicAt + Vector3.new(0, 30, 0), Vector3.new(0, -70, 0), earth)
	relicAt = (if hit then hit.Position else relicAt) + Vector3.new(0, 4, 0)

	for _, copy in ipairs(GunMeshes.Copy(relic.Mesh, RELIC_SCALE, CFrame.identity)) do
		copy.Anchored = true
		copy.Parent = folder
		table.insert(relicParts, { Part = copy, Offset = copy.CFrame })
	end
	local core = part("RelicLight", relic.Color, if #relicParts > 0 then 1 else 0.1)
	core.Shape = Enum.PartType.Ball
	core.Size = Vector3.one * 1.6
	core.CFrame = CFrame.new(relicAt)
	local light = Instance.new("PointLight")
	light.Color = relic.Color
	light.Range = 24
	light.Brightness = 3
	light.Parent = core
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(relic.Color)
	sparks.Size = NumberSequence.new(0.5, 0)
	sparks.Lifetime = NumberRange.new(0.8, 1.4)
	sparks.Speed = NumberRange.new(1, 3)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 22
	sparks.LightEmission = 1
	sparks.Parent = core
end

local shownLair, shownPhase = "", ""

local function onChanged()
	local id, phase = runState:GetAttribute("Lair") or "", runState:GetAttribute("LairPhase") or ""
	local lair = LairConfig.Get(id)
	if phase == "" or not lair then
		if folder then
			clear()
		end
		shownLair, shownPhase = "", ""
		return
	end
	if id ~= shownLair then
		shownLair, shownPhase = id, ""
		build(lair)
	end
	if phase ~= shownPhase then
		shownPhase = phase
		if phase == "Relic" then
			showRelic(lair)
			VFX.Sound("LevelUp", Workspace.CurrentCamera :: Instance)
		end
	end
end

--[[ Everybody else's crown. Checked now and then: people respawn and join. ]]
local function dressFriends()
	local relics: { string } = client.Loadout.Relics or {}
	for _, other in ipairs(Players:GetPlayers()) do
		local character = other ~= player and other.Character
		local head = character and character:FindFirstChild("Head") :: BasePart?
		if not character or not head then
			continue
		end
		local worn = character:FindFirstChild(WORN)
		local relic = RelicConfig.Get(relics[1])
		if worn and not relic then
			worn:Destroy()
		elseif relic and not worn and GunMeshes.Has(relic.Mesh) then
			local hat = Instance.new("Folder")
			hat.Name = WORN
			local rest = CFrame.new(0, head.Size.Y / 2 + 0.44 * HEAD_SCALE - 0.12, 0)
			for _, copy in ipairs(GunMeshes.Copy(relic.Mesh, HEAD_SCALE, head.CFrame * rest)) do
				local weld = Instance.new("Weld")
				weld.C0 = head.CFrame:ToObjectSpace(copy.CFrame)
				weld.Part0 = head
				weld.Part1 = copy
				weld.Parent = copy
				copy.Parent = hat
			end
			hat.Parent = character
		end
	end
end

local dressAt = 0

local function step()
	local now = os.clock()
	if now >= dressAt then
		dressAt = now + 1
		dressFriends()
	end
	local lair = lairNow()
	if not lair or not folder then
		return
	end
	for _, piece in ipairs(relicParts) do
		piece.Part.CFrame = CFrame.new(relicAt + Vector3.new(0, 0.5 * math.sin(now * 2), 0))
			* CFrame.Angles(0, now * 1.4, 0) * piece.Offset
	end

	local camera = Workspace.CurrentCamera
	local root = rootNow()
	local from = if root then root.Position elseif camera then camera.CFrame.Position else lair.Centre
	local away = Vector3.new(from.X - lair.Centre.X, 0, from.Z - lair.Centre.Z).Magnitude
	if now >= layAt and away < RING_FROM then
		layAt = now + 0.7
		layRing(lair)
	end
	if label then
		local inside = away <= lair.Radius
		local left = math.max(math.ceil((runState:GetAttribute("LairEndsAt") or 0) - Workspace:GetServerTimeNow()), 0)
		label.Name.Text = if inside and shownPhase ~= "Relic" then "" else string.upper(lair.Name)
		label.Detail.Text = if shownPhase == "Relic" then "Walk into the " .. string.lower((RelicConfig.Get(lair.Relic) :: any).Name)
			elseif inside then ""
			elseif away < lair.Radius + 60 then "Step inside the ring to fight"
			elseif shownPhase == "Fight" then string.format("%d studs   a friend is fighting", away)
			else string.format("%d studs   closes in %d:%02d", away, left // 60, left % 60)
	end
end

local started = false

function LairController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState
	runState = ReplicatedStorage:WaitForChild("RunState") :: Folder
	runState:GetAttributeChangedSignal("LairPhase"):Connect(onChanged)
	runState:GetAttributeChangedSignal("Lair"):Connect(onChanged)
	onChanged()
	RunService.RenderStepped:Connect(step)
end

return LairController
