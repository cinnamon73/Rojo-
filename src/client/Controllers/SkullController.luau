--!strict
--[[
	SkullController — the haunted skulls a skeleton mage and a bone warlock throw, and the
	Bone Lord's fireballs, which fly just the same.

	The server steers them (EnemyService) and says where they are ten times a
	second. This glides them between those points, lets bullets find them, and
	shatters them. One bullet is enough. A skull you shoot breaks on your screen
	at once; if the server disagrees it comes back a moment later.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local EnemyNet = require(Modules.EnemyNet)
local VFX = require(Modules.VFX)

local SkullController = {}

local INTERVAL = 1 / EnemyNet.Rate
local STORAGE = CFrame.new(0, -500, 0)
-- How big a target it is. Bigger than it looks, because it is coming at you.
local RADIUS = 1.1
-- How long a shot skull stays hidden waiting for the server to agree.
local DOUBT_SECONDS = 0.7
local MAX_SHARDS = 110

-- How each thrower's skulls look. Parts are which pieces of its body to copy.
type Style = {
	Kind: string, Parts: { string }, Size: number, Ball: boolean?, -- a ball of fire, not a copy of anything
	 Glow: Color3, Pale: Color3, Trail: ColorSequence,
}
local MAGE: Style = {
	Kind = "Skeleton", Parts = { "Bolt" }, Size = 1,
	Glow = Color3.fromRGB(184, 72, 255), Pale = Color3.fromRGB(255, 205, 255),
	Trail = ColorSequence.new(Color3.fromRGB(230, 130, 255), Color3.fromRGB(90, 20, 170)),
}
local WARLOCK: Style = {
	Kind = "BoneWarlock", Parts = { "SkullA", "SkullB", "SkullC" }, Size = 1.15,
	Glow = Color3.fromRGB(70, 235, 90), Pale = Color3.fromRGB(205, 255, 205),
	Trail = ColorSequence.new(Color3.fromRGB(130, 255, 130), Color3.fromRGB(10, 110, 50)),
}
SkullController.Warlock = WARLOCK
local FIREBALL: Style = {
	Kind = "BoneLord", Parts = {}, Size = 2.3, Ball = true,
	Glow = Color3.fromRGB(255, 120, 30), Pale = Color3.fromRGB(255, 225, 130),
	Trail = ColorSequence.new(Color3.fromRGB(255, 190, 70), Color3.fromRGB(200, 30, 10)),
}
local BLUEFIRE: Style = {
	Kind = "BoneLord", Parts = {}, Size = 2.3, Ball = true,
	Glow = Color3.fromRGB(60, 150, 255), Pale = Color3.fromRGB(200, 245, 255),
	Trail = ColorSequence.new(Color3.fromRGB(150, 230, 255), Color3.fromRGB(20, 40, 200)),
}
SkullController.Spirit = BLUEFIRE

type Look = { Part: BasePart, Trail: Trail, Light: PointLight, Style: Style }
type Skull = {
	Look: Look, From: Vector3, To: Vector3, At: number, Born: number,
	Position: Vector3, Facing: CFrame, HiddenUntil: number,
}
type Shard = { Part: BasePart, From: Vector3, Velocity: Vector3, At: number, Size: number }

local skulls: { [number]: Skull } = {}
local spare: { [Style]: { Look } } = { [MAGE] = {}, [WARLOCK] = {}, [FIREBALL] = {}, [BLUEFIRE] = {} }
local shards: { Shard } = {}
local spareShards: { BasePart } = {}

local function ghost(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = STORAGE
	part.Parent = Workspace
end

local function makeLook(style: Style): Look
	-- The same skull that forms in the magic circle, or floats round the warlock.
	local bodies = ReplicatedStorage:FindFirstChild("EnemyBodies")
	local mage = bodies and bodies:FindFirstChild(style.Kind)
	local bolt = not style.Ball and mage and mage:FindFirstChild(style.Parts[math.random(#style.Parts)])
	local part: BasePart
	if bolt and bolt:IsA("BasePart") then
		part = bolt:Clone()
		-- Its paint stays; joints and the like go.
		for _, child in ipairs(part:GetChildren()) do
			if not child:IsA("SurfaceAppearance") then
				child:Destroy()
			end
		end
		part.Size = bolt.Size * style.Size
	else
		part = Instance.new("Part")
		part.Size = Vector3.new(1, 1, 1.4)
		part.Color = style.Glow
		part.Material = Enum.Material.Neon
		if style.Ball then
			(part :: Part).Shape = Enum.PartType.Ball
			part.Size = Vector3.one * style.Size
			part.Color = style.Pale
			local e = Instance.new("ParticleEmitter")
			e.Name = "Flames"
			e.Texture = "rbxasset://textures/particles/fire_main.dds"
			e.Color = ColorSequence.new(style.Pale, style.Glow)
			e.LightEmission = 1
			e.Rate = 30
			e.Lifetime = NumberRange.new(0.25, 0.45)
			e.Speed = NumberRange.new(1, 3)
			e.SpreadAngle = Vector2.new(180, 180)
			e.Rotation = NumberRange.new(0, 360)
			e.Size = NumberSequence.new(2.4, 0.4)
			e.Transparency = NumberSequence.new(0.2, 1)
			e.Parent = part
		end
	end
	part.Name = "HauntedSkull"
	part.Transparency = 0
	ghost(part)

	local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
	local wide = if style.Ball then 0.9 else 0.35
	top.Position, bottom.Position = Vector3.new(0, wide, 0.3), Vector3.new(0, -wide, 0.3)
	top.Parent, bottom.Parent = part, part
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = top, bottom
	trail.Lifetime = 0.45
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Color = style.Trail
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.WidthScale = NumberSequence.new(1, 0.1)
	trail.Enabled = false
	trail.Parent = part
	local light = Instance.new("PointLight")
	light.Color = style.Glow
	light.Range = 9
	light.Brightness = 1
	light.Shadows = false
	light.Parent = part
	return { Part = part, Trail = trail, Light = light, Style = style }
end

local function show(look: Look, on: boolean)
	look.Part.Transparency = if on then 0 else 1
	look.Light.Enabled = on
	look.Trail.Enabled = on
	local flames = look.Part:FindFirstChild("Flames") :: ParticleEmitter?
	if flames then
		flames.Enabled = on
	end
	if not on then
		look.Trail:Clear()
	end
end

--[[ Breaks into glowing splinters. ]]
local function shatter(position: Vector3, power: number, style: Style)
	local loudest: BasePart? = nil
	-- One that breaks on your face must not blind you.
	local camera = Workspace.CurrentCamera
	local gap = if camera then position - camera.CFrame.Position else Vector3.zero
	local close = camera ~= nil and gap.Magnitude < 7
	if close and camera then
		position = camera.CFrame.Position + camera.CFrame.LookVector * 5 - Vector3.new(0, 1.6, 0)
	end
	for i = 1, if close then 8 else 14 do
		if #shards >= MAX_SHARDS then
			break
		end
		local part = table.remove(spareShards)
		if not part then
			part = Instance.new("Part")
			part.Name = "SkullShard"
			part.Material = Enum.Material.Neon
			ghost(part)
		end
		local out = Vector3.new(math.random() - 0.5, math.random() - 0.3, math.random() - 0.5)
		if close and camera then
			out += camera.CFrame.LookVector * 0.6
		end
		part.Color = if i % 3 == 0 then style.Pale else style.Glow
		part.CFrame = CFrame.new(position)
		part.Transparency = 0
		loudest = part
		table.insert(shards, {
			Part = part, From = position, At = os.clock(), Size = (0.7 + math.random() * 0.6) * (if close then 0.35 else 1),
			Velocity = (if out.Magnitude > 0.05 then out.Unit else Vector3.yAxis) * power * (0.5 + math.random() * 0.5),
		})
	end
	if not close then
		VFX.MuzzleFlash(position, style.Glow, 2)
	end
	if loudest then
		VFX.Sound("SkullBreak", loudest)
	end
end

--[[ A burst of splinters in some thrower's colours, for a teleport. ]]
SkullController.Shatter = shatter

local THROWN: { [string]: Style } = { BoneWarlock = WARLOCK, BoneLord = FIREBALL, BoneHandR = FIREBALL, BoneHandL = FIREBALL }

--[[ `kind` is who threw it. ]]
function SkullController.Spawn(id: number, position: Vector3, kind: string?, blue: boolean?)
	if skulls[id] then
		return
	end
	local style = if blue then BLUEFIRE else THROWN[kind or ""] or MAGE
	local look = table.remove(spare[style]) or makeLook(style)
	local now = os.clock()
	look.Part.CFrame = CFrame.new(position)
	show(look, true)
	skulls[id] = {
		Look = look, From = position, To = position, At = now, Born = now,
		Position = position, Facing = CFrame.identity, HiddenUntil = 0,
	}
	VFX.Sound("SkullCast", look.Part)
end

--[[ True if that number is a skull, so HordeController need not look further. ]]
function SkullController.Moved(id: number, position: Vector3): boolean
	local skull = skulls[id]
	if not skull then
		return false
	end
	skull.From = skull.Position
	skull.To = position
	skull.At = os.clock()
	return true
end

function SkullController.Pop(id: number, position: Vector3)
	local skull = skulls[id]
	if not skull then
		return
	end
	skulls[id] = nil
	-- Already in pieces if it was us who shot it.
	if skull.HiddenUntil == 0 then
		shatter(position, 13, skull.Look.Style)
	end
	show(skull.Look, false)
	skull.Look.Part.CFrame = STORAGE
	table.insert(spare[skull.Look.Style], skull.Look)
end

--[[ One of our bullets reached it. False if that number is not a skull. ]]
function SkullController.Strike(id: number): boolean
	local skull = skulls[id]
	if not skull then
		return false
	end
	if skull.HiddenUntil == 0 then
		skull.HiddenUntil = os.clock() + DOUBT_SECONDS
		show(skull.Look, false)
		shatter(skull.Position, 13, skull.Look.Style)
	end
	return true
end

--[[ Adds every skull a line passes through to `found`, as HordeController.Along
     lists enemies. ]]
function SkullController.Along(found: { any }, origin: Vector3, direction: Vector3, reach: number, fat: number)
	local size = RADIUS + fat
	for id, skull in pairs(skulls) do
		if skull.HiddenUntil == 0 then
			local gap = skull.Position - origin
			local along = math.clamp(gap:Dot(direction), 0, reach)
			if (gap - direction * along).Magnitude <= size then
				table.insert(found, { Id = id, Pos = skull.Position, Distance = along })
			end
		end
	end
end

--[[ Calls back with the middle of every skull still flying. ]]
function SkullController.ForEach(each: (Vector3) -> ())
	for _, skull in pairs(skulls) do
		if skull.HiddenUntil == 0 then
			each(skull.Position)
		end
	end
end

local function step(dt: number)
	local now = os.clock()
	for _, skull in pairs(skulls) do
		local t = math.clamp((now - skull.At) / INTERVAL, 0, 1.3)
		skull.Position = skull.From + (skull.To - skull.From) * t
		if skull.HiddenUntil > 0 and now > skull.HiddenUntil then
			skull.HiddenUntil = 0
			show(skull.Look, true)
		end
		local along = skull.To - skull.From
		if along.Magnitude > 0.2 then
			skull.Facing = skull.Facing:Lerp(CFrame.lookAt(Vector3.zero, along), math.min(1, dt * 14))
		end
		-- Bobs and rocks on its way.
		local age = now - skull.Born
		skull.Look.Part.CFrame = CFrame.new(skull.Position + Vector3.new(0, math.sin(age * 9) * 0.15, 0))
			* skull.Facing
			* CFrame.Angles(0, 0, math.sin(age * 6) * 0.25)
	end

	for i = #shards, 1, -1 do
		local shard = shards[i]
		local age = now - shard.At
		if age > 0.5 then
			table.remove(shards, i)
			shard.Part.CFrame = STORAGE
			table.insert(spareShards, shard.Part)
		else
			local at = shard.From + shard.Velocity * age - Vector3.new(0, 12 * age * age, 0)
			local size = shard.Size * (1 - age * 1.9)
			shard.Part.Size = Vector3.new(size * 0.36, size * 0.36, size)
			shard.Part.CFrame = CFrame.lookAt(at, at + shard.Velocity)
		end
	end
end

local started = false

function SkullController.Start()
	if started then
		return
	end
	started = true
	RunService.RenderStepped:Connect(step)
end

return SkullController
