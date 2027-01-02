--!strict
--[[
	BoonController — the boons lying on the field, and the ones your team has.

	Each turns in a shaft of its own light with its name above it, and flickers before it
	goes. The ones that last are listed above your health, with a bar running down, and
	tint the world a little. BoonService decides everything; see BoonConfig.
]]

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local UIModules = Modules:WaitForChild("UI")

local BoonConfig = require(ReplicatedStorage:WaitForChild("Config").BoonConfig)
local Create = require(UIModules.Create)
local Remotes = require(Modules.Remotes)
local RunPhase = require(Modules.RunPhase)
local Theme = require(UIModules.Theme)
local VFX = require(Modules.VFX)
local Skin = require(UIModules.Skin)
local Worn = require(UIModules.Worn)

local CameraController = require(script.Parent.CameraController)
local PetController = require(script.Parent.PetController)
local PotionController = require(script.Parent.PotionController)
local RunHudController = require(script.Parent.RunHudController)

local BoonController = {}

local player = Players.LocalPlayer

local SHAFT = 70
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)
local FLOAT = 1.6 -- off the ground
local SIGN_AT = 7.6
local TURN = 1.4 -- radians a second
local BIG = 1.15

type Lying = {
	Boon: BoonConfig.Boon, At: Vector3, GoesAt: number, Holder: Model, Model: Model?, Body: BasePart?,
	Core: BasePart, Glow: BasePart, Disc: BasePart, Sign: BillboardGui, Far: TextLabel, Seed: number,
}
local lying: { [Instance]: Lying } = {}

local runState: Instance
local sheet: Frame
type Row = { Frame: Frame, Fill: Frame }
local rows: { [string]: Row } = {}
local tint: ColorCorrectionEffect
local tinted = ""

local function neon(name: string, shape: Enum.PartType, size: Vector3, color: Color3, clear: number, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Transparency = clear
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Parent = parent
	return part
end

--========================================================================
-- On the ground
--========================================================================

local function show(item: Instance)
	local boon = BoonConfig.Get(item.Name)
	local at = item:GetAttribute("At") :: Vector3?
	if not boon or not at or lying[item] then
		return
	end
	local holder = Instance.new("Model")
	holder.Name = "Boon_" .. boon.Id
	local core = neon("Core", Enum.PartType.Cylinder, Vector3.new(SHAFT, 0.22, 0.22), boon.Color:Lerp(Color3.new(1, 1, 1), 0.2), 0.7, holder)
	local glow = neon("Glow", Enum.PartType.Cylinder, Vector3.new(SHAFT, 2.2, 2.2), boon.Color, 0.86, holder)
	local disc = neon("Disc", Enum.PartType.Cylinder, Vector3.new(0.12, 6, 6), boon.Color, 0.7, holder)
	-- The bright line starts over it, or it could not be made out.
	core.CFrame = CFrame.new(at + Vector3.new(0, SIGN_AT + 1 + SHAFT / 2, 0)) * UPRIGHT
	glow.CFrame = CFrame.new(at + Vector3.new(0, SHAFT / 2, 0)) * UPRIGHT

	local motes = Instance.new("ParticleEmitter")
	motes.Color = ColorSequence.new(boon.Color)
	motes.LightEmission = 0.7
	motes.Lifetime = NumberRange.new(0.8, 1.6)
	motes.Rate = 16
	motes.Speed = NumberRange.new(3, 6)
	motes.SpreadAngle = Vector2.new(12, 12)
	motes.EmissionDirection = Enum.NormalId.Right
	motes.Size = NumberSequence.new(0.35, 0)
	motes.Parent = disc

	local model = PetController.Copy(boon.Id, BIG)
	local body: BasePart? = nil
	if model then
		body = model:FindFirstChild("Body") :: BasePart?
		model.Parent = holder
		if body then
			local light = Instance.new("PointLight")
			light.Color = boon.Color
			light.Range = 10
			light.Brightness = 0.25
			light.Shadows = false
			light.Parent = body
		end
	end

	local post = neon("Post", Enum.PartType.Ball, Vector3.one * 0.2, boon.Color, 1, holder)
	post.Position = at + Vector3.new(0, SIGN_AT, 0)
	local sign = Create.new("BillboardGui", {
		Name = "Sign", Size = UDim2.fromOffset(320, 64), AlwaysOnTop = true, LightInfluence = 0, MaxDistance = 400, Parent = post,
	}) :: BillboardGui
	local name = Worn.Line("Name", sign, UDim2.new(1, 0, 0, 34), UDim2.new(), 30, { TextXAlignment = Enum.TextXAlignment.Center })
	name.Text = boon.Name
	name.TextColor3 = boon.Color:Lerp(Theme.Worn.Bright, 0.35)
	local far = Worn.Line("Far", sign, UDim2.new(1, 0, 0, 26), UDim2.fromOffset(0, 32), 21, { TextXAlignment = Enum.TextXAlignment.Center })

	holder.Parent = Workspace
	VFX.GroundRing(at + Vector3.new(0, 0.3, 0), boon.Color, 14, 0.8)
	VFX.Sound("Cast", disc, { 0.6, 0.8 })
	lying[item] = {
		Boon = boon, At = at, GoesAt = item:GetAttribute("GoesAt") :: number, Holder = holder, Model = model, Body = body,
		Core = core, Glow = glow, Disc = disc, Sign = sign, Far = far, Seed = math.random() * 6,
	}
end

local function hide(item: Instance)
	local one = lying[item]
	if one then
		lying[item] = nil
		one.Holder:Destroy()
	end
end

local function stepLying(now: number)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local eye = Workspace.CurrentCamera and Workspace.CurrentCamera.CFrame.Position or Vector3.zero
	local server = Workspace:GetServerTimeNow()
	local away = RunPhase.Of(player) == "Lobby"
	for _, one in pairs(lying) do
		local left = one.GoesAt - server
		local beat = 0.5 + 0.5 * math.sin((now + one.Seed) * 3)
		-- It flickers faster and faster before it goes.
		local dim = left < BoonConfig.WarnSeconds and math.sin(left * left * 2.2) < -0.2
		if one.Model then
			one.Model:PivotTo(CFrame.new(one.At + Vector3.new(0, FLOAT + math.sin((now + one.Seed) * 2) * 0.35, 0)) * CFrame.Angles(0, now * TURN + one.Seed, 0))
		end
		if one.Body then
			one.Body.Transparency = if dim then 0.75 else 0
		end
		one.Core.Transparency = if dim then 0.95 else 0.68 + 0.1 * beat
		one.Glow.Transparency = if dim then 0.97 else 0.85 + 0.05 * beat
		local wide = 5.4 + 0.8 * beat
		one.Disc.Size = Vector3.new(0.12, wide, wide)
		one.Disc.CFrame = CFrame.new(one.At + Vector3.new(0, 0.15, 0)) * UPRIGHT
		one.Sign.Enabled = not away
		local gap = (one.At - (if root then root.Position else eye)).Magnitude
		one.Far.Text = if gap < 45 then one.Boon.Blurb else string.format("%d studs", gap)
	end
end

--========================================================================
-- What the team has
--========================================================================

local function makeRow(boon: BoonConfig.Boon): Row
	local frame = Create.new("Frame", {
		Name = boon.Id, AnchorPoint = Vector2.new(0, 1), Size = UDim2.fromOffset(300, 58), BackgroundTransparency = 1, Visible = false, Parent = sheet,
	}) :: Frame
	local view = Create.new("ViewportFrame", {
		Name = "Picture", Size = UDim2.fromOffset(62, 62), Position = UDim2.fromOffset(-6, -4), BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(170, 170, 180), LightColor = Color3.new(1, 1, 1), LightDirection = Vector3.new(1, -1, 1), Parent = frame,
	}) :: ViewportFrame
	local model = PetController.Copy(boon.Id, 1)
	if model then
		model:PivotTo(CFrame.new())
		model.Parent = view
		local middle, size = model:GetBoundingBox()
		local camera = Instance.new("Camera")
		camera.FieldOfView = 30
		-- Its front is towards -Z.
		camera.CFrame = CFrame.lookAt(middle.Position + Vector3.new(-0.35, 0.18, -1).Unit * size.Magnitude * 1.75, middle.Position)
		camera.Parent = view
		view.CurrentCamera = camera
	end
	local name = Worn.Line("Name", frame, UDim2.fromOffset(230, 30), UDim2.fromOffset(66, 2), 26)
	name.Text = boon.Name
	name.TextColor3 = boon.Color:Lerp(Theme.Worn.Bright, 0.35)
	local _, fill = Worn.Bar("Left", frame, 190, 7, UDim2.fromOffset(70, 40), boon.Color:Lerp(Theme.Worn.Bone, 0.15))
	return { Frame = frame, Fill = fill }
end

local function stepRows()
	local place = 0
	local fighting = RunPhase.Of(player) == "Wave"
	local strongest = ""
	for _, boon in ipairs(BoonConfig.List) do
		if boon.Seconds then
			local left = if fighting then BoonConfig.Left(boon.Id) else 0
			local row = rows[boon.Id]
			if left > 0 and not row then
				row = makeRow(boon)
				rows[boon.Id] = row
			end
			if row then
				row.Frame.Visible = left > 0
				if left > 0 then
					row.Frame.Position = UDim2.new(0, 56, 1, -Skin.Room() - PotionController.Room() - place * 62)
					row.Fill.Size = UDim2.fromScale(math.clamp(left / boon.Seconds, 0, 1), 1)
					place += 1
					strongest = boon.Id
				end
			end
		end
	end
	if strongest ~= tinted then
		tinted = strongest
		local boon = BoonConfig.Get(strongest)
		TweenService:Create(tint, TweenInfo.new(0.6), {
			TintColor = if boon then Color3.new(1, 1, 1):Lerp(boon.Color, 0.13) else Color3.new(1, 1, 1),
		}):Play()
	end
end

--========================================================================
-- Taking one
--========================================================================

--[[ A ghost of the bell, high over where it lay, swings twice; a ring goes out from under it. ]]
local function tollBell(at: Vector3, color: Color3)
	local holder = Instance.new("Model")
	holder.Name = "Doombell"
	local bell = PetController.Copy("Doombell", 7)
	local body = bell and bell:FindFirstChild("Body") :: BasePart?
	if bell and body then
		body.Transparency = 0.25
		bell.Parent = holder
	end
	local segments = {}
	for i = 1, 56 do
		segments[i] = neon("Ring", Enum.PartType.Block, Vector3.one, color, 0.2, holder)
	end
	holder.Parent = Workspace
	local ear = neon("Ear", Enum.PartType.Ball, Vector3.one, color, 1, holder)
	ear.Position = at
	local rung = 0
	local began = os.clock()
	local seconds = 2.6
	while os.clock() - began < seconds do
		local t = os.clock() - began
		if bell and body then
			-- From its handle, which is about 3 of its own studs up.
			local swing = math.sin(t * math.pi * 1.55) * 0.5 * (1 - t / seconds * 0.5)
			bell:PivotTo(CFrame.new(at + Vector3.new(0, 22 + 21, 0)) * CFrame.Angles(0, 0, swing) * CFrame.new(0, -21, 0))
			body.Transparency = 0.2 + 0.8 * math.clamp((t - 1.5) / 1.1, 0, 1)
		end
		if t >= rung * 0.65 and rung < 3 then
			rung += 1
			VFX.Sound("Slam", ear, { 0.42, 1.6 })
			VFX.Sound("Crystal", Workspace.CurrentCamera, { 0.28, 1.6 })
			CameraController.Kick(1.6)
		end
		local reach = t * BoonConfig.BellSpeed
		local clear = 0.15 + 0.85 * (t / seconds)
		for i, part in ipairs(segments) do
			local way = CFrame.Angles(0, i / #segments * 2 * math.pi, 0)
			part.Size = Vector3.new(reach * 2 * math.pi / #segments * 1.03, 0.6 + 2.6 * (1 - t / seconds), 0.7)
			part.CFrame = CFrame.new(at + Vector3.new(0, 1.2, 0)) * way * CFrame.new(0, 0, -reach)
			part.Transparency = clear
		end
		RunService.RenderStepped:Wait()
	end
	for _, part in ipairs(segments) do
		part:Destroy()
	end
	if bell then
		bell:Destroy()
	end
	Debris:AddItem(holder, 1)
end

local function taken(payload: any)
	local boon = BoonConfig.Get(payload.Id)
	if not boon or RunPhase.Of(player) == "Lobby" then
		return
	end
	local at = payload.Pos
	VFX.Burst(at + Vector3.new(0, 3, 0), boon.Color, 1.6)
	VFX.GroundRing(at + Vector3.new(0, 0.3, 0), boon.Color, 34, 0.7)
	VFX.Sound("LevelUp", Workspace.CurrentCamera, { 0.65, 1 })
	RunHudController.Banner(boon.Name .. "\n" .. boon.Blurb, boon.Color)
	-- A flash of its colour, and then stepRows settles it.
	tint.TintColor = Color3.new(1, 1, 1):Lerp(boon.Color, 0.45)
	tinted = "?"
	if boon.Id == "Doombell" then
		task.spawn(tollBell, at, boon.Color)
	elseif boon.Id == "Stillglass" then
		VFX.Sound("SkullBreak", Workspace.CurrentCamera, { 0.7, 0.8 })
	end
end

local started = false

function BoonController.Start()
	if started then
		return
	end
	started = true
	runState = ReplicatedStorage:WaitForChild("RunState")

	local gui = Create.new("ScreenGui", { Name = "Boons", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") }) :: ScreenGui
	sheet = Worn.Sheet(gui)
	tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "BoonTint"
	tint.Parent = Lighting

	task.spawn(function()
		ReplicatedStorage:WaitForChild("PetModels")
		local folder = runState:WaitForChild("Boons")
		folder.ChildAdded:Connect(show)
		folder.ChildRemoved:Connect(hide)
		for _, item in ipairs(folder:GetChildren()) do
			show(item)
		end
	end)
	;(Remotes.Get("FXEvent") :: RemoteEvent).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and payload.Kind == "Boon" then
			taken(payload)
		end
	end)
	RunService.RenderStepped:Connect(function()
		stepLying(os.clock())
		stepRows()
	end)
end

return BoonController
