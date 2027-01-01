--!strict
--[[
	VFX — small, asset-free effect primitives.

	Every effect here is built from parts, particles and lights — nothing needs
	an uploaded texture or sound, so effects work on a fresh clone of the repo.
	(ParticleEmitters fall back to their default sprite when no texture is set,
	which reads as a soft spark and is exactly right for placeholder-free VFX.)

	All functions are fire-and-forget: they clean up after themselves with
	Debris or a delayed destroy, never yield, and never error on a dead target.
	Callers pass a colour — almost always the gun's — so every gun's tracers and
	sparks match it without any effect knowing which gun it was.

	Server-side use is the normal case (parts replicate to everyone). Nothing
	here touches state, so the client could reuse it for local-only flourishes.
]]

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AssetConfig = require(script.Parent.Parent.Config.AssetConfig)

local VFX = {}

local function basePart(shape: Enum.PartType, size: Vector3, color: Color3): Part
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

--[[ Soft impact flash plus a spark burst. The bread-and-butter hit effect. ]]
function VFX.Burst(position: Vector3, color: Color3, scale: number?)
	local size = (scale or 1) * 3.4

	local flash = basePart(Enum.PartType.Ball, Vector3.new(size, size, size) * 0.4, color)
	flash.Position = position
	flash.Transparency = 0.2
	flash.Parent = Workspace

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color)
	emitter.Lifetime = NumberRange.new(0.45, 0.8)
	emitter.Speed = NumberRange.new(8, 18)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5 * (scale or 1)),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new(0.1)
	emitter.LightEmission = 0.8
	emitter.Rate = 0
	emitter.Parent = flash
	emitter:Emit(math.floor(22 * (scale or 1)))

	TweenService:Create(flash, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(size, size, size),
		Transparency = 1,
	}):Play()

	Debris:AddItem(flash, 1.4)
end

--[[
	A shot line from muzzle to impact, faded out over a beat.

	Damage in this game is instant, so the tracer is drawn stretched over the
	whole flight path rather than travelling — it reads as a fast shot instead
	of lying about where the projectile is.
]]
function VFX.Tracer(from: Vector3, to: Vector3, color: Color3, thickness: number?)
	local distance = (to - from).Magnitude
	if distance < 1 then
		return
	end

	local beam = basePart(Enum.PartType.Block, Vector3.new(thickness or 0.3, thickness or 0.3, distance), color)
	beam.CFrame = CFrame.lookAt(from:Lerp(to, 0.5), to)
	beam.Transparency = 0.1
	beam.Parent = Workspace

	TweenService:Create(beam, TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Transparency = 1,
	}):Play()

	Debris:AddItem(beam, 0.7)
end

--[[ Expanding flat ring on the ground. Casts, pulses, area telegraphs. ]]
function VFX.GroundRing(position: Vector3, color: Color3, radius: number, duration: number?)
	local ring = basePart(Enum.PartType.Cylinder, Vector3.new(0.18, 1, 1), color)
	-- Cylinders lie along local X; roll 90 about Z stands the axis up so the
	-- disc lies flat. The repo's own geometry lessons, applied.
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Transparency = 0.25
	ring.Parent = Workspace

	TweenService:Create(ring, TweenInfo.new(duration or 0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.18, radius * 2, radius * 2),
		Transparency = 1,
	}):Play()

	Debris:AddItem(ring, (duration or 0.85) + 0.2)
end

-- Streaks are kept and reused: eight guns fire a hundred a second.
type Streak = { Part: BasePart, At: number, Length: number }
local STREAK_SECONDS = 0.11
local MAX_STREAKS = 150
local streaks: { Streak } = {}
local nextStreak = 1
local fading = false

local function fadeStreaks()
	local now = os.clock()
	for _, streak in ipairs(streaks) do
		if streak.At > 0 then
			local t = (now - streak.At) / STREAK_SECONDS
			if t >= 1 then
				streak.At = 0
				streak.Part.Transparency = 1
				streak.Part.CFrame = CFrame.new(0, -500, 0)
			else
				local width = 0.12 * (1 - t * 0.8)
				streak.Part.Transparency = 0.15 + 0.85 * t
				streak.Part.Size = Vector3.new(width, width, streak.Length)
			end
		end
	end
end

--[[ A bullet's path, gone almost at once. ]]
function VFX.Bullet(from: Vector3, to: Vector3, color: Color3)
	local distance = (to - from).Magnitude
	if distance < 1 then
		return
	end
	if not fading then
		fading = true
		RunService.RenderStepped:Connect(fadeStreaks)
	end
	local streak = streaks[nextStreak]
	if not streak then
		local part = basePart(Enum.PartType.Block, Vector3.one, color)
		part.Name = "Streak"
		streak = { Part = part, At = 0, Length = 0 }
		streaks[nextStreak] = streak
	end
	nextStreak = nextStreak % MAX_STREAKS + 1
	streak.At = os.clock()
	streak.Length = distance
	streak.Part.Color = color
	streak.Part.Transparency = 0.15
	streak.Part.Size = Vector3.new(0.12, 0.12, distance)
	streak.Part.CFrame = CFrame.lookAt(from:Lerp(to, 0.5), to)
	streak.Part.Parent = Workspace
end

local function scatter(size: number): Vector3
	return Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * size
end

--[[ A small shock through a list of points. Cheap: dozens can happen a second. ]]
function VFX.Zap(points: { Vector3 }, color: Color3)
	for i = 1, #points - 1 do
		local from, to = points[i], points[i + 1]
		local bend = from:Lerp(to, 0.5) + scatter((to - from).Magnitude * 0.4)
		VFX.Bullet(from, bend, color)
		VFX.Bullet(bend, to, color)
	end
end

-- A few flame throwers, used in turn so two players' do not share one.
local flames: { ParticleEmitter } = {}
local nextFlame = 1

local function flame(from: Vector3, to: Vector3, color: Color3)
	local jet = flames[nextFlame]
	if not jet then
		local part = basePart(Enum.PartType.Block, Vector3.one * 0.1, color)
		part.Name = "Flame"
		part.Transparency = 1
		part.Parent = Workspace
		jet = Instance.new("ParticleEmitter")
		jet.Texture = "rbxasset://textures/particles/fire_main.dds"
		jet.EmissionDirection = Enum.NormalId.Front
		jet.Color = ColorSequence.new(Color3.fromRGB(255, 220, 130), color)
		jet.LightEmission = 1
		jet.Rate = 0
		jet.SpreadAngle = Vector2.new(4, 4)
		jet.Rotation = NumberRange.new(0, 360)
		jet.RotSpeed = NumberRange.new(-120, 120)
		jet.Size = NumberSequence.new(0.3, 5)
		jet.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(0.6, 0.55), NumberSequenceKeypoint.new(1, 1),
		})
		jet.Parent = part
		flames[nextFlame] = jet
	end
	nextFlame = nextFlame % 12 + 1
	local speed = 95
	-- It stops where the flame does, so it never licks through a wall.
	local seconds = math.clamp((to - from).Magnitude / speed, 0.05, 0.6)
	jet.Speed = NumberRange.new(speed * 0.8, speed)
	jet.Lifetime = NumberRange.new(seconds * 0.8, seconds)
	;(jet.Parent :: BasePart).CFrame = CFrame.lookAt(from, to)
	jet:Emit(2)
end

--[[
	One shot on its way. `look` is GunConfig's: a streak unless it says
	otherwise.
]]
function VFX.Shot(look: string?, from: Vector3, to: Vector3, color: Color3)
	if (to - from).Magnitude < 1 then
		return
	end
	if look == "Flame" then
		flame(from, to, color)
	elseif look == "Bolt" then
		-- Out of the sky, not out of the book.
		VFX.Arc({ to + Vector3.new(math.random() * 12 - 6, 46, math.random() * 12 - 6), to }, color)
	elseif look == "Seeker" then
		-- Bows out to one side and comes back.
		local bow = scatter(1).Unit * (to - from).Magnitude * 0.13
		local last = from
		for k = 1, 5 do
			local t = k / 5
			local at = from:Lerp(to, t) + bow * (4 * t * (1 - t))
			VFX.Bullet(last, at, color)
			last = at
		end
	else
		VFX.Bullet(from, to, color)
	end
end

--[[ A bolt of lightning through a list of points. ]]
function VFX.Arc(points: { Vector3 }, color: Color3)
	for i = 1, #points - 1 do
		local from, to = points[i], points[i + 1]
		local steps = math.clamp(math.floor((to - from).Magnitude / 4), 2, 9)
		local last = from
		for k = 1, steps do
			local at = from:Lerp(to, k / steps)
			if k < steps then
				at += scatter(3.4)
			end
			local length = (at - last).Magnitude
			local bolt = basePart(Enum.PartType.Block, Vector3.new(0.34, 0.34, length + 0.15), color)
			bolt.CFrame = CFrame.lookAt(last:Lerp(at, 0.5), at)
			bolt.Parent = Workspace
			TweenService:Create(bolt, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Size = Vector3.new(0.03, 0.03, length), Transparency = 0.7,
			}):Play()
			Debris:AddItem(bolt, 0.25)
			last = at
		end
		VFX.Spark(to, color)
	end
end

--[[ Flames coming off something, `size` studs big. Out until they are enabled. ]]
function VFX.Flames(parent: Instance, size: number): ParticleEmitter
	local flames = Instance.new("ParticleEmitter")
	flames.Name = "Flames"
	flames.Texture = "rbxasset://textures/particles/fire_main.dds"
	flames.Color = ColorSequence.new(Color3.fromRGB(255, 190, 92), Color3.fromRGB(255, 74, 20))
	flames.Size = NumberSequence.new(size, 0)
	flames.Transparency = NumberSequence.new(0.35, 1)
	flames.Lifetime = NumberRange.new(0.25, 0.5)
	flames.Speed = NumberRange.new(size * 2, size * 4)
	flames.SpreadAngle = Vector2.new(50, 50)
	flames.EmissionDirection = Enum.NormalId.Top
	flames.Acceleration = Vector3.new(0, size * 10, 0)
	flames.Rotation = NumberRange.new(0, 360)
	flames.Rate = 34
	flames.LightEmission = 0.9
	flames.LightInfluence = 0
	flames.Enabled = false
	flames.Parent = parent
	return flames
end

--[[ The sweep of a blade: a crescent `radius` out from `at`, lying flat in it and facing
     its front, drawn from one end to the other and gone. ]]
function VFX.Slash(at: CFrame, radius: number, degrees: number, color: Color3)
	local pieces = 12
	local step = math.rad(degrees) / pieces
	for i = 1, pieces do
		local along = (i - 0.5) / pieces
		local wide = math.sin(along * math.pi) -- pointed at both ends
		local part = basePart(Enum.PartType.Block, Vector3.new(2 * radius * math.tan(step / 2) + 0.1, 0.08, 0.3 + radius * 0.16 * wide), color)
		part.CFrame = at * CFrame.Angles(0, math.rad(degrees) * (along - 0.5), 0) * CFrame.new(0, 0, -radius)
		part.Transparency = 1
		part.Parent = Workspace
		-- Left and right of it take turns, so it runs the way the axe does.
		task.delay(along * 0.07, function()
			part.Transparency = 0.25
			TweenService:Create(part, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Transparency = 1, Size = Vector3.new(part.Size.X, 0.02, 0.1),
			}):Play()
		end)
		Debris:AddItem(part, 0.3)
	end
end

--[[ A quick flash of light, for other players' shots. ]]
function VFX.MuzzleFlash(position: Vector3, color: Color3, size: number)
	local flash = basePart(Enum.PartType.Ball, Vector3.one * size, color)
	flash.Position = position
	flash.Transparency = 0.1
	flash.Parent = Workspace
	Debris:AddItem(flash, 0.05)
end

--[[ Where a bullet struck something solid. ]]
function VFX.Spark(position: Vector3, color: Color3)
	local spark = basePart(Enum.PartType.Ball, Vector3.one * 0.35, color)
	spark.Position = position
	spark.Parent = Workspace
	TweenService:Create(spark, TweenInfo.new(0.16), { Size = Vector3.one * 0.9, Transparency = 1 }):Play()
	Debris:AddItem(spark, 0.2)
end

--[[ Ground on fire for a while. ]]
function VFX.Scorch(position: Vector3, radius: number, seconds: number)
	local patch = basePart(Enum.PartType.Cylinder, Vector3.new(0.16, radius * 2, radius * 2), Color3.fromRGB(255, 96, 28))
	-- A cylinder stands along X, so on its side to lie flat.
	patch.CFrame = CFrame.new(position + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90))
	patch.Transparency = 0.55
	patch.Parent = Workspace

	-- The particles rise from a flat box; from a turned part they would go sideways.
	local bed = basePart(Enum.PartType.Block, Vector3.new(radius * 1.4, 0.2, radius * 1.4), patch.Color)
	bed.Position = position + Vector3.new(0, 0.2, 0)
	bed.Transparency = 1
	bed.Parent = patch
	local flames = Instance.new("ParticleEmitter")
	flames.Color = ColorSequence.new(Color3.fromRGB(255, 196, 80), Color3.fromRGB(255, 60, 16))
	flames.Lifetime = NumberRange.new(0.4, 0.8)
	flames.Speed = NumberRange.new(4, 9)
	flames.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 0) })
	flames.Transparency = NumberSequence.new(0.25)
	flames.LightEmission = 0.8
	flames.EmissionDirection = Enum.NormalId.Top
	flames.Rate = 34
	flames.Parent = bed

	task.delay(math.max(seconds - 0.6, 0), function()
		flames.Enabled = false
		TweenService:Create(patch, TweenInfo.new(0.6), { Transparency = 1 }):Play()
	end)
	Debris:AddItem(patch, seconds + 1)
end

--[[ An explosion the size of the area it damages. ]]
function VFX.Blast(position: Vector3, radius: number, color: Color3?)
	local ball = basePart(Enum.PartType.Ball, Vector3.one * 2, color or Color3.fromRGB(255, 170, 70))
	ball.Position = position
	ball.Transparency = 0.25
	ball.Parent = Workspace
	TweenService:Create(ball, TweenInfo.new(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		Size = Vector3.one * radius * 2,
		Transparency = 1,
	}):Play()
	VFX.Burst(position, color or Color3.fromRGB(255, 120, 50), 1.6)
	VFX.Sound("Blast", ball)
	Debris:AddItem(ball, 2)
end

--[[ Plays one of AssetConfig.Builtin on a part. `tuned` replaces its speed and
     volume, so one file can be many guns. ]]
function VFX.Sound(name: string, parent: Instance, tuned: { number }?)
	local entry = AssetConfig.Builtin[name]
	if not entry then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = entry[1]
	sound.PlaybackSpeed = (if tuned then tuned[1] else entry[2]) * (0.95 + math.random() * 0.1)
	sound.Volume = if tuned then tuned[2] else entry[3]
	sound.RollOffMaxDistance = 220
	sound.Parent = parent
	sound:Play()
	Debris:AddItem(sound, 2)
end

return VFX
