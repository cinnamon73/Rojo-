--!strict
--[[
	HordeController — draws the enemies and crystals the server describes.

	The server sends positions ten times a second; this glides each body between
	them every frame. Bodies are kept and reused, because building one costs far
	more than moving one.

	Everything here is local. Nothing it does can hurt or save an enemy.
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local EnemyAnimation = require(Modules.EnemyAnimation)
local ElementConfig = require(Config.ElementConfig)
local EnemyConfig = require(Config.EnemyConfig)
local KillConfig = require(Config.KillConfig)
local EnemyNet = require(Modules.EnemyNet)
local GunMeshes = require(Modules.GunMeshes)
local Quality = require(Modules.Quality)
local Remotes = require(Modules.Remotes)
local VFX = require(Modules.VFX)
local WaveConfig = require(Config.WaveConfig)

local Animation = require(script.Parent.EnemyAnimationController)
local Boss = require(script.Parent.BossController)
local Circles = require(script.Parent.CircleController)
local Goo = require(script.Parent.GooController)
local Shards = require(script.Parent.ShardController)
local Skulls = require(script.Parent.SkullController)

local HordeController = {}

local INTERVAL = 1 / EnemyNet.Rate
local CORPSE_SECONDS = 0.7
-- For enemies with a death of their own: how long they lie there, then sink.
local LIE_SECONDS, SINK_SECONDS = 0.7, 0.5
-- Deaths further off than this are not animated.
local DEATH_DISTANCE = 200
local SHOT_COLOR = Color3.fromRGB(255, 84, 28)
local STORAGE = CFrame.new(0, -400, 0)
local STOCK_TIME = 0.002 -- seconds of a frame that may go on building bodies ahead of time

type Body = {
	Model: Model,
	Root: BasePart,
	Hitbox: BasePart,
	Rigged: Animation.Rigged,
	Kind: string,
	Lift: number, -- root height above the ground under its feet
	From: Vector3, To: Vector3,
	FromYaw: number, ToYaw: number,
	At: number, -- when To arrived
	Position: Vector3,
	Fling: Vector3?, -- set once dead
	Thrown: Vector3?, -- set once dead if it plays its own death: where the blow sends it
	Lying: number?, -- set once dead if it plays its own death: seconds until gone
	BurstAt: number?, -- seconds after death at which it still has to burst
	Shape: string, -- which body: its kind, or that and the number of a later stage
	Muzzle: Attachment?,
	Dust: ParticleEmitter?, -- made the first time it lands from a leap
	Ice: BasePart?, -- made the first time it freezes solid
	Leaping: boolean, -- it may be off the ground
	Ground: number?, -- set if it died in the air: how high the ground below is
	FallAfter: number, -- seconds after death that it starts to drop
	DiedAt: number,
	Spin: number,
	Boss: EnemyConfig.Boss?,
	Rate: number, -- how fast a boss is doing its move
	Quiet: number, -- a boss does not flash or flinch again until then
	Steady: number,
	Fire: ParticleEmitter?, Frost: ParticleEmitter?, -- made the first time it burns or freezes
	Aura: ParticleEmitter?, Glow: Highlight?, -- made the first time it is an elite
	Shades: { BasePart }, -- the pieces that cast a shadow
	Shaded: boolean, -- and whether they do just now
}

local BLUE = Color3.fromRGB(90, 190, 255)

local folder: Folder
local bodies: { [number]: Body } = {}
local corpses: { Body } = {}
local spare: { [string]: { Body } } = {}

type Crystal = { Part: BasePart, Home: Vector3, Seed: number, Taker: Player?, TakenAt: number, GoneAt: number?, Pet: BasePart? }
local crystals: { [number]: Crystal } = {}
local taken: { Crystal } = {}
local spareCrystals: { BasePart } = {}
local CRYSTAL_LOOK = {
	{ Color = Color3.fromRGB(70, 190, 255), Size = 0.9 },
	{ Color = Color3.fromRGB(90, 255, 130), Size = 1.15 },
	{ Color = Color3.fromRGB(255, 80, 110), Size = 1.5 },
}

-- Highlights are capped by the engine at 31, so a few are passed around.
local flashes: { Highlight } = {}
local nextFlash = 1
local frame = 0

--========================================================================
-- Bodies
--========================================================================

local function makeBody(kind: string, shape: string): Body?
	local store = ReplicatedStorage:FindFirstChild("EnemyBodies")
	local template = store and store:FindFirstChild(shape)
	if not template then
		return nil
	end
	local model = template:Clone() :: Model
	local root = model.PrimaryPart :: BasePart
	local shades: { BasePart } = {}
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") and part.CastShadow then
			table.insert(shades, part)
		end
	end
	return {
		Model = model,
		Shades = shades,
		Shaded = true,
		Root = root,
		Hitbox = model:FindFirstChild("Hitbox") :: BasePart,
		Rigged = Animation.Rig(model),
		Kind = kind,
		Shape = shape,
		FallAfter = 0,
		Lift = ((model:GetAttribute("HipHeight") :: number?) or 1) + root.Size.Y / 2,
		From = Vector3.zero, To = Vector3.zero, FromYaw = 0, ToYaw = 0, At = 0,
		Position = Vector3.zero,
		Leaping = false,
		Fling = nil, DiedAt = 0, Spin = 0,
		Boss = Boss.ConfigOf(kind), Rate = 1, Quiet = 0, Steady = 0,
		Muzzle = model:FindFirstChild("Muzzle", true) :: Attachment?,
	}
end

--[[ One that is spare, or a new one. ]]
local function takeBody(kind: string, shape: string): Body?
	local pool = spare[shape]
	return if pool and #pool > 0 then table.remove(pool) else makeBody(kind, shape)
end

--[[ A shadow far off is paid for and hardly seen. ]]
local function shade(body: Body, distance: number)
	-- A little further to lose it than to gain it, so it does not flicker at the edge.
	local shaded = distance < Quality.Now.Shadows + (if body.Shaded then 8 else 0) and Quality.Now.Shadows > 0
	if shaded ~= body.Shaded then
		body.Shaded = shaded
		for _, part in ipairs(body.Shades) do
			part.CastShadow = shaded
		end
	end
end

--[[ Puts one away for the next of its shape. ]]
local function keepBody(body: Body)
	body.Model.Parent = nil
	body.Root.CFrame = STORAGE
	spare[body.Shape] = spare[body.Shape] or {}
	table.insert(spare[body.Shape], body)
end

local function spawn(id: number, typeNumber: number, position: Vector3)
	if bodies[id] then
		return
	end
	local kind = WaveConfig.Order[typeNumber]
	local body = takeBody(kind, kind)
	if not body then
		return
	end
	body.From, body.To, body.Position = position, position, position
	body.FromYaw, body.ToYaw = 0, 0
	body.At = os.clock()
	body.Fling = nil
	body.Thrown = nil
	body.Lying = nil
	body.BurstAt = nil
	body.Leaping = false
	body.Ground = nil
	body.Steady = 0
	body.FallAfter = 0
	body.Rigged.OneShot = nil
	body.Rigged.Speed = 0
	if body.Boss then
		body.Rate, body.Quiet, body.Steady = 1, 0, 0
		Boss.SetAngry(body.Hitbox, false)
	end
	body.Hitbox.CanQuery = true
	body.Root.CFrame = CFrame.new(position + Vector3.new(0, body.Lift, 0))
	body.Model:SetAttribute("EnemyId", id)
	body.Model.Parent = folder
	bodies[id] = body
end

local function emitter(body: Body, element: string): ParticleEmitter
	local fire = element == "Fire"
	local e = Instance.new("ParticleEmitter")
	e.Name = element
	e.Texture = if fire then "rbxasset://textures/particles/fire_main.dds" else "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new((ElementConfig.Get(element) :: ElementConfig.Element).Color)
	e.LightEmission = if fire then 1 else 0.6
	e.Rate = if fire then 14 else 10
	e.Lifetime = NumberRange.new(0.35, 0.6)
	e.Speed = if fire then NumberRange.new(3, 5) else NumberRange.new(0.3, 1)
	e.Rotation = NumberRange.new(0, 360)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if fire then 1.7 else 0.55), NumberSequenceKeypoint.new(1, 0.1),
	})
	e.Transparency = NumberSequence.new(0.2, 1)
	-- Comes off its whole body, which the hitbox is the shape of.
	e.Parent = body.Hitbox
	return e
end

local function showElite(body: Body, bits: number)
	local color: Color3? = nil
	for _, elite in pairs(WaveConfig.Elites) do
		if bit32.band(bits, elite.Bit) ~= 0 then
			color = elite.Color
		end
	end
	local aura = body.Aura
	if color and not aura then
		aura = emitter(body, "Fire")
		aura.Name = "Aura"
		aura.Rate = 26
		aura.LightEmission = 0.8
		aura.Lifetime = NumberRange.new(0.5, 0.9)
		aura.Speed = NumberRange.new(2, 4)
		aura.LockedToPart = true
		aura.Shape = Enum.ParticleEmitterShape.Cylinder
		aura.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		body.Aura = aura
		local made = Instance.new("Highlight")
		made.Name = "Glow"
		made.DepthMode = Enum.HighlightDepthMode.Occluded
		made.FillTransparency = 0.62
		made.OutlineTransparency = 0
		made.Adornee = body.Model
		made.Parent = body.Model
		body.Glow = made
	end
	local glow = body.Glow
	if aura and glow then
		if color then
			aura.Color = ColorSequence.new(color)
			glow.FillColor, glow.OutlineColor = color, color
		end
		aura.Enabled = color ~= nil
		glow.Enabled = color ~= nil
	end
end

--[[ Alight, frozen, both or neither. ]]
local function showStatus(body: Body, bits: number)
	showElite(body, bits)
	local burning = bit32.band(bits, ElementConfig.Burning) ~= 0
	local frozen = bit32.band(bits, ElementConfig.Frozen) ~= 0
	local solid = bit32.band(bits, ElementConfig.Solid) ~= 0
	if solid and not body.Ice then
		local ice = Instance.new("Part")
		ice.Name = "Ice"
		ice.Size = body.Hitbox.Size * 1.08 + Vector3.one * 0.4
		ice.Color = Color3.fromRGB(84, 176, 255)
		ice.Material = Enum.Material.SmoothPlastic
		ice.Anchored = true
		ice.CanCollide, ice.CanQuery, ice.CanTouch, ice.CastShadow = false, false, false, false
		ice.Parent = body.Model
		body.Ice = ice
	end
	if body.Ice then
		if body.Ice.Transparency < 1 ~= solid then
			VFX.Burst(body.Hitbox.Position, body.Ice.Color, 1.2)
		end
		body.Ice.Transparency = if solid then 0.45 else 1
		body.Ice.CFrame = body.Hitbox.CFrame
	end
	if burning and not body.Fire then
		body.Fire = emitter(body, "Fire")
	end
	if frozen and not body.Frost then
		body.Frost = emitter(body, "Frost")
	end
	if body.Fire then
		body.Fire.Enabled = burning
	end
	if body.Frost then
		body.Frost.Enabled = frozen
	end
end

local function statusOf(body: Body): number
	return (if body.Fire and body.Fire.Enabled then ElementConfig.Burning else 0)
		+ (if body.Frost and body.Frost.Enabled then ElementConfig.Frozen else 0)
		+ (if body.Ice and body.Ice.Transparency < 1 then ElementConfig.Solid else 0)
end

--[[ A boss's next stage has a body of its own. It carries on from wherever this one is,
     in the middle of the same move. ]]
local function change(id: number, stage: number)
	local old = bodies[id]
	local shape = old.Kind .. (if stage > 1 then "_" .. stage else "")
	if shape == old.Shape then
		return
	end
	local body = takeBody(old.Kind, shape)
	if not body then
		return -- it has no other body, like the king
	end
	for _, name in ipairs({ "From", "To", "FromYaw", "ToYaw", "At", "Position", "Rate", "Quiet", "Steady", "Leaping" }) do
		(body :: any)[name] = (old :: any)[name]
	end
	for _, name in ipairs({ "Phase", "Speed", "OneShot", "OneShotT", "OneShotLength", "Move" }) do
		(body.Rigged :: any)[name] = (old.Rigged :: any)[name]
	end
	body.Fling, body.Lying, body.BurstAt, body.Ground, body.FallAfter = nil, nil, nil, nil, 0
	body.Hitbox.CanQuery = true
	body.Root.CFrame = old.Root.CFrame
	body.Model:SetAttribute("EnemyId", id)
	body.Model.Parent = folder
	bodies[id] = body
	showStatus(body, statusOf(old))
	showStatus(old, 0)
	keepBody(old)
end

local belowParams = RaycastParams.new()
belowParams.FilterType = Enum.RaycastFilterType.Exclude
belowParams.RespectCanCollide = true

local function groundUnder(position: Vector3): number?
	local ignore: { Instance } = { folder }
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	belowParams.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(position + Vector3.new(0, 2, 0), Vector3.new(0, -160, 0), belowParams)
	return if hit then hit.Position.Y else nil
end

--[[ How far the blow that killed something throws it: less if it is big, and not through a
     wall or off a ledge. ]]
local function thrownBy(body: Body, way: Vector3): Vector3
	local far = KillConfig.Thrown / math.max(body.Hitbox.Size.Y / 5, 1)
	local chest = body.Position + Vector3.new(0, 2.5, 0)
	local ground = groundUnder(body.Position + way * far) -- which also sets up belowParams
	local wall = Workspace:Raycast(chest, way * (far + 1.5), belowParams)
	if wall then
		far = math.max((wall.Position - chest).Magnitude - 1.5, 0)
		ground = body.Position.Y
	end
	if not ground or math.abs(ground - body.Position.Y) > 3 then
		return Vector3.zero
	end
	return way * far + Vector3.new(0, ground - body.Position.Y, 0)
end

local function kickDust(body: Body, amount: number)
	local dust = body.Dust
	if not dust then
		dust = Instance.new("ParticleEmitter")
		dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
		dust.Color = ColorSequence.new(Color3.fromRGB(120, 104, 84))
		dust.Size = NumberSequence.new(1.2, 4)
		dust.Transparency = NumberSequence.new(0.45, 1)
		dust.Lifetime = NumberRange.new(0.4, 0.8)
		dust.Speed = NumberRange.new(5, 10)
		dust.Drag = 4
		dust.Rotation = NumberRange.new(0, 360)
		dust.SpreadAngle = Vector2.new(85, 85)
		dust.Enabled = false
		local at = Instance.new("Attachment")
		at.Position = Vector3.new(0, 0.4 - body.Lift, -1)
		at.Parent = body.Root
		dust.Parent = at
		body.Dust = dust
	end
	dust:Emit(amount)
end

--[[ The next part of a leap: crouching, flying, landing, or shot out of the air. ]]
local function leap(body: Body, phase: number, seconds: number)
	local thrown = body.Rigged.Set.Thrown
	if thrown and phase >= EnemyNet.Leap.Thrown then
		local up = phase == EnemyNet.Leap.Thrown
		body.Leaping = up
		Animation.Play(body.Rigged, if up then thrown.Fly else thrown.Land, seconds)
		local view = Workspace.CurrentCamera
		if view and (body.Position - view.CFrame.Position).Magnitude < 220 then
			-- The arm hitting its stop, and then him hitting the street.
			VFX.Sound("Thud", body.Root)
			if up then
				VFX.Sound("Leap", body.Root)
			else
				kickDust(body, 14)
			end
		end
		return
	end
	local poses = body.Rigged.Set.Pounce
	if not poses then
		return
	end
	local Phase = EnemyNet.Leap
	body.Leaping = phase ~= Phase.Ready
	local camera = Workspace.CurrentCamera
	local near = camera and (body.Position - camera.CFrame.Position).Magnitude < 160
	if phase == Phase.Ready then
		Animation.Play(body.Rigged, poses.Ready, seconds)
	elseif phase == Phase.Fly then
		Animation.Play(body.Rigged, poses.Fly, seconds)
		if near then
			VFX.Sound("Leap", body.Root)
			kickDust(body, 8)
		end
	else
		local knocked = phase == Phase.Knocked
		Animation.Play(body.Rigged, if knocked then poses.Knocked else poses.Land, seconds)
		if near then
			-- Knocked out of the air, it still has to fall.
			task.delay(if knocked then 0.4 else 0.1, function()
				if body.Model.Parent then
					VFX.Sound("Thud", body.Root)
					kickDust(body, 14)
				end
			end)
		end
	end
end

--[[ Turns one white for a moment. ]]
local function light(body: Body, seconds: number)
	local highlight = flashes[nextFlash]
	nextFlash = nextFlash % #flashes + 1
	highlight.Adornee = body.Model
	highlight.Enabled = true
	highlight:SetAttribute("Until", os.clock() + seconds)
end

local function die(id: number)
	local body = bodies[id]
	if not body then
		return
	end
	bodies[id] = nil
	local elite = body.Glow ~= nil and body.Glow.Enabled
	showStatus(body, 0)
	if body.Boss then
		Boss.SetAngry(body.Hitbox, false)
		VFX.Sound("Roar", body.Root)
	end
	if body.Rigged.Set.Flies then
		VFX.Sound("Slam", body.Root)
		VFX.Burst(body.Position + Vector3.new(0, body.Lift, 0), Color3.fromRGB(255, 150, 60), 2)
	elseif body.Rigged.Set.Heavy then
		VFX.Sound("Slam", body.Root)
		VFX.Burst(body.Position + Vector3.new(0, 3, 0), Color3.fromRGB(160, 104, 60), 2)
	end
	-- Stops soaking up bullets meant for the living.
	body.Hitbox.CanQuery = false

	local camera = Workspace.CurrentCamera
	local away = if camera then body.Position - camera.CFrame.Position else Vector3.zAxis
	away = Vector3.new(away.X, 0, away.Z)
	body.DiedAt = os.clock()
	table.insert(corpses, body)

	-- The same for all of them, whatever they do after it. See KillConfig.
	local way = if away.Magnitude > 1 then away.Unit else Vector3.zAxis
	local air = body.Leaping or body.Rigged.Set.Flies
	if air then
		body.Ground = groundUnder(body.Position)
	end
	local config = EnemyConfig.Get(body.Kind)
	if config and away.Magnitude < KillConfig.Far then
		light(body, KillConfig.Lit)
		local tall = body.Hitbox.Size.Y
		Shards.Burst(body.Position + Vector3.new(0, tall * 0.55, 0), body.Ground or body.Position.Y, way, math.clamp(tall / 5, 0.8, 2.6),
			elite or body.Boss ~= nil or body.Rigged.Set.Heavy == true, config.Appearance.BodyColor, config.Appearance.AccentColor)
	end
	if (body.Boss or away.Magnitude < DEATH_DISTANCE) and Animation.Die(body.Rigged) then
		body.FallAfter = body.Rigged.Set.FallAfter or 0
		body.Lying = (body.Rigged.Set.DeathDuration or 1) + LIE_SECONDS + SINK_SECONDS
		local burst = body.Rigged.Set.BurstPhase
		body.BurstAt = if burst then burst * (body.Rigged.Set.DeathDuration or 1) else nil
		-- Swings round to face you, so the shot always throws it backwards.
		body.FromYaw = body.ToYaw
		-- Too big to spin on the spot.
		if away.Magnitude > 1 and not body.Boss and not body.Rigged.Set.Heavy then
			body.ToYaw = math.atan2(away.X, away.Z)
			if not air and away.Magnitude < KillConfig.Near then
				body.Thrown = thrownBy(body, way)
			end
		end
		return
	end
	body.Fling = way * (14 + math.random() * 12)
		+ Vector3.new(0, 20 + math.random() * 12, 0)
	body.Spin = (math.random() - 0.5) * 8
end

local lastBang = 0

--[[ An enemy's gun going off: flash, bolt, and where it lands. ]]
local function shoot(id: number, body: Body, finish: Vector3)
	local camera = Workspace.CurrentCamera
	local distance = if camera then (body.Position - camera.CFrame.Position).Magnitude else 0
	if distance > 300 then
		return
	end
	local from = if body.Muzzle and distance < 200
		then body.Muzzle.WorldPosition
		else body.Position + Vector3.new(0, 2.6, 0)
	local definition = EnemyConfig.Get(body.Kind)
	local lob = definition and definition.Ranged and definition.Ranged.Lob
	if lob then
		Goo.Throw(id, from, finish, EnemyConfig.FlightSeconds(lob, (finish - from).Magnitude))
		return
	end
	-- Bursts are lighter and sharper than a goblin's one big shot.
	local burst = body.Rigged.Set.Burst ~= nil
	VFX.MuzzleFlash(from, SHOT_COLOR, if burst then 1 else 1.3)
	VFX.Tracer(from, finish, SHOT_COLOR, if burst then 0.13 else 0.28)
	VFX.Spark(finish, SHOT_COLOR)
	-- A whole crowd firing at once would only be noise.
	local now = os.clock()
	if distance < 160 and now - lastBang > 0.07 then
		lastBang = now
		VFX.Sound("Shot", body.Root, if burst then { 2.5, 0.22 } else { 1.7, 0.3 })
	end
end

--[[ One shot of a burst. The server tells us a moment early, so each one can wait
     for its own kick of the gun. ]]
local function shootOnKick(id: number, finish: Vector3, shot: number)
	local body = bodies[id]
	local set = body.Rigged.Set
	local wait = 0
	if set.Burst and (body.Rigged.OneShot == "Attack" or body.Boss and body.Rigged.OneShot == "Move") then
		local due = (set.AttackDuration * set.AttackImpactPhase + shot * set.Burst.Gap) / body.Rate
		wait = math.clamp(due - body.Rigged.OneShotT, 0, 0.25)
	end
	if wait < 0.01 then
		shoot(id, body, finish)
		return
	end
	task.delay(wait, function()
		-- It may have died, and its body may be someone else's by now.
		if bodies[id] == body then
			shoot(id, body, finish)
		end
	end)
end

--[[ A boss starts a move. ]]
local function act(id: number, number: number, rate: number, worse: number)
	local body = bodies[id]
	local config = body.Boss
	local set = body.Rigged.Set
	local name = EnemyAnimation.MoveOrder[number]
	local move = set.Moves and set.Moves[name]
	if not move then
		return
	end
	body.Rate = rate
	Animation.Play(body.Rigged, move.Play, move.Seconds / rate)
	if not config then
		return -- a boss's hand
	end
	-- The others show it in their bodies.
	Boss.SetAngry(body.Hitbox, worse > 0 and not config.Style)
	if move.SwapAt then
		task.delay(move.SwapAt / rate, function()
			if bodies[id] == body then
				change(id, worse + 1)
				local now = bodies[id]
				VFX.Sound("Roar", now.Root, { 0.8, 1.4 })
				VFX.Blast(now.Position + Vector3.new(0, now.Lift, 0), 12, if worse > 1 and name ~= "Gulp" then BLUE else nil)
			end
		end)
	elseif name == "Howl" or name == "Split" then
		task.delay(move.Seconds * 0.35 / rate, function()
			if bodies[id] == body then
				VFX.Sound("Roar", body.Root, if name == "Howl" then { 1.5, 1.1 } else { 0.7, 1.2 })
			end
		end)
		if name == "Split" then
			task.delay(move.Seconds * 0.92 / rate, function()
				if bodies[id] == body then
					Goo.Burst(body.Position + Vector3.new(0, 4, 0), 24, 30)
					VFX.Sound("Splat", body.Root)
				end
			end)
		end
	elseif name == "Hop" then
		task.delay(move.Seconds * 0.35 / rate, function()
			if bodies[id] == body then
				VFX.Sound("Leap", body.Root)
			end
		end)
	end
	if name == "Roar" then
		task.delay(move.Seconds * 0.3 / rate, function()
			if bodies[id] == body then
				VFX.Sound("Roar", body.Root)
			end
		end)
	elseif name == "Slam" then
		task.delay((set.SlamAt or 0) / rate, function()
			if bodies[id] == body then
				Boss.Slam(body.Position, config.Slam.Speed, config.Slam.Reach)
			end
		end)
	end
end

--[[ A warlock casts a spell, or something climbs out of the ground. ]]
local function cast(id: number, number: number, position: Vector3)
	local body = bodies[id]
	local name = EnemyAnimation.MoveOrder[number]
	local set = body.Rigged.Set
	local move = set.Moves and set.Moves[name]
	if not move then
		return
	end
	local camera = Workspace.CurrentCamera
	local near = camera ~= nil and (position - camera.CFrame.Position).Magnitude < 200
	local style = if body.Boss then Skulls.Spirit else Skulls.Warlock
	if name == "Rise" then
		-- Under the ground before anyone sees it standing there.
		move.Play(body.Rigged.Joints, 0)
		if near then
			Circles.Open(position, move.Seconds)
		end
	elseif name == "Appear" then
		-- It is somewhere else now. Never glides there.
		body.From, body.To, body.Position = position, position, position
		body.At = os.clock()
		move.Play(body.Rigged.Joints, 0)
	end
	Animation.Play(body.Rigged, move.Play, move.Seconds)
	if not near then
		return
	end
	if name == "Raise" then
		task.delay(set.RaiseAt or 0, function()
			if bodies[id] == body then
				VFX.Sound("Slam", body.Root, { 0.9, 0.7 })
				Skulls.Shatter(body.Position + Vector3.new(0, 0.6, 0), 11, Skulls.Warlock)
			end
		end)
	elseif name ~= "Rise" then
		task.delay(if name == "Vanish" then move.Seconds * 0.5 else move.Seconds * 0.25, function()
			if bodies[id] == body then
				VFX.Sound("SkullCast", body.Root)
				Skulls.Shatter(body.Position + Vector3.new(0, if body.Boss then 4 else 1.2, 0), 15, style)
			end
		end)
	end
end

--[[ A boss's grenade. Leaves on the kick of the launcher, like shootOnKick. ]]
local function lobShell(id: number, to: Vector3, shot: number)
	local body = bodies[id]
	local config = body.Boss
	local lobs = body.Rigged.Set.Lobs
	if not config or not lobs then
		return
	end
	local atWard = shot >= 100
	local wait = 0
	if body.Rigged.OneShot == "Move" then
		wait = math.clamp((lobs.First + (shot % 100) * lobs.Gap) / body.Rate - body.Rigged.OneShotT, 0, 0.25)
	end
	local muzzle = (body.Model:FindFirstChild("LauncherMuzzle", true) or body.Muzzle) :: Attachment?
	Boss.Shell(function()
		return if muzzle then muzzle.WorldPosition else body.Position + Vector3.new(0, 7, 0)
	end, to, wait, config.Grenades.Flight, config.Grenades.Radius, not atWard)
end

local function flash(body: Body)
	-- Eight guns would keep a boss solid white and twitching.
	if body.Boss then
		local now = os.clock()
		if now < body.Quiet then
			return
		end
		body.Quiet = now + 0.22
	end
	light(body, 0.07)
end

local function moved(id: number, x: number, y: number, z: number, yaw: number)
	local body = bodies[id]
	if not body then
		Skulls.Moved(id, Vector3.new(x, y, z))
		return
	end
	local now = os.clock()
	-- Start from where it is drawn now, not where it should have been, so a
	-- late packet bends the path instead of snapping it.
	body.From = body.Position
	body.FromYaw = body.ToYaw
	body.To = Vector3.new(x, y, z)
	body.ToYaw = yaw
	body.At = now
	local gap = body.To - body.From
	body.Rigged.Speed = Vector3.new(gap.X, 0, gap.Z).Magnitude / INTERVAL
	if gap.Magnitude > 40 then
		body.From = body.To
	end
end

--========================================================================
-- Crystals
--========================================================================

local function makeCrystal(): BasePart
	local part: BasePart = GunMeshes.Copy("Crystal", 1, CFrame.identity)[1]
	if not part then
		part = Instance.new("Part")
		part.Size = Vector3.new(0.8, 1.5, 0.8)
	end
	part.Name = "Crystal"
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part:SetAttribute("FullSize", part.Size)
	return part
end

local function dropCrystal(id: number, tier: number, position: Vector3)
	local crystal = crystals[id]
	if not crystal then
		local part = table.remove(spareCrystals) or makeCrystal()
		crystal = { Part = part, Home = position, Seed = math.random() * 6, Taker = nil, TakenAt = 0 }
		crystals[id] = crystal
	end
	local look = CRYSTAL_LOOK[tier] or CRYSTAL_LOOK[1]
	crystal.Home = position + Vector3.new(0, 1.4, 0)
	crystal.Part.Color = look.Color
	crystal.Part.Transparency = 0
	crystal.Part.Size = (crystal.Part:GetAttribute("FullSize") :: Vector3) * look.Size
	crystal.Part.CFrame = CFrame.new(crystal.Home)
	crystal.Part.Parent = Workspace
end

--[[ Its time is nearly up. ]]
local function fadeCrystal(id: number, seconds: number)
	if crystals[id] then
		crystals[id].GoneAt = os.clock() + seconds
	end
end

-- PetController answers which of someone's pets is near a spot.
local petNear: ((number, Vector3) -> BasePart?)? = nil
function HordeController.SetPetNear(find: (number, Vector3) -> BasePart?)
	petNear = find
end

local function takeCrystal(id: number, userId: number)
	local crystal = crystals[id]
	if not crystal then
		return
	end
	crystals[id] = nil
	crystal.Taker = Players:GetPlayerByUserId(userId)
	-- To its owner if they are close, or else it was their pet.
	local theirs = crystal.Taker and crystal.Taker.Character and crystal.Taker.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	crystal.Pet = if petNear and theirs and (theirs.Position - crystal.Home).Magnitude > 25 then petNear(userId, crystal.Home) else nil
	crystal.TakenAt = os.clock()
	crystal.Part.Transparency = 0
	crystal.Home = crystal.Part.Position
	table.insert(taken, crystal)
end

--========================================================================
-- Every frame
--========================================================================

local GRAVITY = Vector3.new(0, -90, 0)

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local now = os.clock()
	frame += 1
	Animation.NextFrame()

	for _, body in pairs(bodies) do
		-- Runs a touch past the last known point rather than stopping dead when
		-- a packet is late.
		local t = math.clamp((now - body.At) / INTERVAL, 0, 1.3)
		body.Position = body.From + (body.To - body.From) * t
		local turn = (body.ToYaw - body.FromYaw + math.pi) % (2 * math.pi) - math.pi
		local yaw = body.FromYaw + turn * math.min(t, 1)
		local distance = (body.Position - eye).Magnitude
		shade(body, if body.Boss then distance * 0.5 else distance)
		-- Far away, every other frame is plenty.
		if distance < 130 or (body.Rigged.Slot + frame) % 2 == 0 then
			body.Root.CFrame = CFrame.new(body.Position + Vector3.new(0, body.Lift, 0)) * CFrame.Angles(0, yaw, 0)
		end
		-- A boss is big enough to see from further off.
		local ice = body.Ice
		if ice and ice.Transparency < 1 then
			ice.CFrame = body.Hitbox.CFrame -- and it holds whatever pose it was in
		else
			Animation.Pose(body.Rigged, if body.Boss then distance * 0.5 else distance, dt)
		end
	end

	for i = #corpses, 1, -1 do
		local body = corpses[i]
		local age = now - body.DiedAt
		local lying = body.Lying
		if lying and #corpses - i >= Quality.Now.Corpses and not body.Boss then
			age = lying + 1
		end
		if age > (lying or CORPSE_SECONDS) then
			table.remove(corpses, i)
			if lying then
				Animation.Reset(body.Rigged)
			end
			keepBody(body)
		elseif lying then
			local burstAt = body.BurstAt
			if burstAt and age >= burstAt then
				body.BurstAt = nil
				Goo.Burst(body.Position + Vector3.new(0, 1.5, 0), 12, 16)
				VFX.Sound("Splat", body.Root)
			end
			local turn = (body.ToYaw - body.FromYaw + math.pi) % (2 * math.pi) - math.pi
			local yaw = body.FromYaw + turn * math.min(age / 0.12, 1)
			local sink = math.max(0, age - (lying - SINK_SECONDS)) / SINK_SECONDS
			local fallen = body.Position
			local thrown = body.Thrown
			if thrown then
				local t = math.min(age / KillConfig.ThrownSeconds, 1)
				fallen += thrown * (1 - (1 - t) ^ 3) + Vector3.new(0, math.sin(t * math.pi) * KillConfig.Hop, 0)
			end
			if body.Ground then
				local falling = math.max(age - body.FallAfter, 0)
				fallen = Vector3.new(fallen.X, math.max(math.min(body.Ground, fallen.Y), fallen.Y - 40 * falling * falling), fallen.Z)
			end
			body.Root.CFrame = CFrame.new(fallen + Vector3.new(0, body.Lift - sink * sink * (if body.Boss then 6 else math.max(2.4, body.Hitbox.Size.Y * 0.5)), 0))
				* CFrame.Angles(0, yaw, 0)
			Animation.Pose(body.Rigged, (body.Position - eye).Magnitude, dt)
		else
			local fling = body.Fling :: Vector3
			local at = body.Position + fling * age + GRAVITY * (age * age / 2)
			body.Root.CFrame = CFrame.new(at.X, math.max(at.Y, body.Position.Y - age * 2) + body.Lift, at.Z)
				* CFrame.Angles(0, body.ToYaw + body.Spin * age, 0)
				* CFrame.Angles(math.min(age * 5, 1.5), 0, 0)
		end
	end

	for _, crystal in pairs(crystals) do
		if (crystal.Home - eye).Magnitude < 200 then
			local wave = now * 2.2 + crystal.Seed
			crystal.Part.CFrame = CFrame.new(crystal.Home + Vector3.new(0, math.sin(wave) * 0.25, 0))
				* CFrame.Angles(0, wave, 0)
			if crystal.GoneAt then
				-- Slow blinks that quicken as it runs out.
				local left = math.max(crystal.GoneAt - now, 0)
				local blink = math.sin((WaveConfig.CrystalFlicker - left) ^ 1.6 * 5)
				crystal.Part.Transparency = if blink > 0 then 0.85 else 0
			end
		end
	end

	-- Collected crystals fly to whoever took them.
	for i = #taken, 1, -1 do
		local crystal = taken[i]
		local t = (now - crystal.TakenAt) / 0.28
		local character = crystal.Taker and crystal.Taker.Character
		local root = crystal.Pet or character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if t >= 1 or not root or not root.Parent then
			table.remove(taken, i)
			crystal.Part.Parent = nil
			table.insert(spareCrystals, crystal.Part)
			if root and crystal.Taker == Players.LocalPlayer then
				VFX.Sound("Crystal", root)
			end
		else
			local lift = Vector3.new(0, math.sin(t * math.pi) * 3, 0)
			crystal.Part.CFrame = CFrame.new(crystal.Home:Lerp(root.Position, t * t) + lift) * CFrame.Angles(0, now * 12, 0)
		end
	end

	for _, highlight in ipairs(flashes) do
		if highlight.Enabled and now > ((highlight:GetAttribute("Until") :: number?) or 0) then
			highlight.Enabled = false
		end
	end
end

--[[
	Every enemy and flying skull a straight line passes through, nearest first, as
	{ Id, Pos, Distance }. `fat` widens the enemies a little, to be forgiving.

	Plain arithmetic against an upright box round each body. A hundred bullets a
	second through a hundred enemies would be too much for the physics engine.
]]
function HordeController.Along(origin: Vector3, direction: Vector3, reach: number, fat: number): { any }
	local found = {}
	local ox, oy, oz = origin.X, origin.Y, origin.Z
	local dx, dy, dz = direction.X, direction.Y, direction.Z
	for id, body in pairs(bodies) do
		local at, size = body.Position, body.Hitbox.Size
		local half = math.max(size.X, size.Z) / 2 + fat
		-- Cheap first: is it anywhere near the line?
		local cx, cy, cz = at.X - ox, at.Y + size.Y / 2 - oy, at.Z - oz
		local along = cx * dx + cy * dy + cz * dz
		if along > -half and along < reach + half then
			local ex, ey, ez = cx - dx * along, cy - dy * along, cz - dz * along
			local tall = size.Y / 2 + fat
			if ex * ex + ey * ey + ez * ez < half * half * 2 + tall * tall then
				local enter, leave = 0, reach
				for _, axis in ipairs({ { cx, dx, half }, { cy, dy, tall }, { cz, dz, half } }) do
					local c, d, h = axis[1], axis[2], axis[3]
					if math.abs(d) < 1e-6 then
						if math.abs(c) > h then
							leave = -1
						end
					else
						local a, b = (c - h) / d, (c + h) / d
						enter = math.max(enter, math.min(a, b))
						leave = math.min(leave, math.max(a, b))
					end
				end
				if enter <= leave then
					table.insert(found, { Id = id, Pos = origin + direction * enter, Distance = enter })
				end
			end
		end
	end
	Skulls.Along(found, origin, direction, reach, fat)
	table.sort(found, function(a, b)
		return a.Distance < b.Distance
	end)
	return found
end

--[[ Middles of the few enemies or skulls closest to a line of sight, closest first. ]]
function HordeController.Near(origin: Vector3, look: Vector3, range: number, degrees: number, count: number): { Vector3 }
	local widest = math.cos(math.rad(degrees))
	local found = {}
	local function consider(centre: Vector3)
		local away = centre - origin
		local distance = away.Magnitude
		local along = if distance > 0.1 then away:Dot(look) / distance else -1
		if distance <= range and along >= widest then
			table.insert(found, { Pos = centre, Along = along })
		end
	end
	for _, body in pairs(bodies) do
		consider(body.Position + Vector3.new(0, body.Hitbox.Size.Y / 2, 0))
	end
	Skulls.ForEach(consider)
	table.sort(found, function(a, b)
		return a.Along > b.Along
	end)
	local list = {}
	for i = 1, math.min(#found, count) do
		list[i] = found[i].Pos
	end
	return list
end

--[[ Every enemy within `reach` of a point, counted to its side, and within `degrees` of
     the way `look` points along the ground. As { Id, Pos }. ]]
function HordeController.Within(origin: Vector3, look: Vector3, reach: number, degrees: number): { any }
	local widest = math.cos(math.rad(degrees))
	local found = {}
	for id, body in pairs(bodies) do
		local size = body.Hitbox.Size
		local half = math.max(size.X, size.Z) / 2
		local centre = body.Position + Vector3.new(0, size.Y / 2, 0)
		local away = centre - origin
		local level = Vector3.new(away.X, 0, away.Z)
		if level.Magnitude <= reach + half and math.abs(away.Y) <= reach * 0.7 + size.Y / 2
			-- Someone this close is never beside the swing.
			and (level.Magnitude < half + 2 or level:Dot(look) / level.Magnitude >= widest)
		then
			table.insert(found, { Id = id, Pos = centre })
		end
	end
	return found
end

--[[ The middle of a living enemy, or nil. ]]
function HordeController.CentreOf(id: number): Vector3?
	local body = bodies[id]
	return if body then body.Position + Vector3.new(0, body.Hitbox.Size.Y / 2, 0) else nil
end

--[[ Where an enemy stands, and half how wide it is. ]]
function HordeController.StandOf(id: number): (Vector3?, number)
	local body = bodies[id]
	if not body then
		return nil, 0
	end
	return body.Position, math.max(body.Hitbox.Size.X, body.Hitbox.Size.Z) / 2
end

--[[ Calls back with every enemy and every crystal on the ground, for the map. ]]
function HordeController.ForEach(enemy: (Vector3) -> (), crystal: (Vector3) -> ())
	for _, body in pairs(bodies) do
		enemy(body.Position)
	end
	for _, item in pairs(crystals) do
		crystal(item.Home)
	end
end

local started = false

--[[ The server has told us that we killed this one. Word of it to everyone is a little
     slower, and it should fall as the kill is marked, not after. ]]
function HordeController.Fell(id: number)
	die(id)
end

--[[ Builds bodies ahead of time, a few each frame, and has their meshes fetched. ]]
local function stock()
	local store = ReplicatedStorage:WaitForChild("EnemyBodies", 60)
	if not store then
		return
	end
	for _, kind in ipairs(WaveConfig.Order) do
		local template = store:FindFirstChild(kind)
		local many = WaveConfig.Ready[kind]
		if not template or not many then
			continue
		end
		local whole = template:GetAttribute("Whole")
		local tries = 0
		while #template:GetDescendants() ~= whole and tries < 40 do
			tries += 1
			task.wait(0.25)
		end
		if #template:GetDescendants() ~= whole then
			continue -- made when they are needed, as ever
		end
		task.spawn(function()
			ContentProvider:PreloadAsync({ template })
		end)
		local began = os.clock()
		for _ = 1, many do
			local body = makeBody(kind, kind)
			if body then
				keepBody(body)
			end
			if os.clock() - began > STOCK_TIME then
				task.wait()
				began = os.clock()
			end
		end
	end
end

function HordeController.Start()
	if started then
		return
	end
	started = true

	-- A body copied before all of it has arrived would stay broken for good.
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end

	folder = Instance.new("Folder")
	folder.Name = "Horde"
	folder.Parent = Workspace

	for i = 1, 12 do
		local highlight = Instance.new("Highlight")
		highlight.FillColor = Color3.new(1, 1, 1)
		highlight.FillTransparency = 0.35
		highlight.OutlineTransparency = 1
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Enabled = false
		highlight.Parent = folder
		flashes[i] = highlight
	end

	local Op = EnemyNet.Op
	;(Remotes.Get("EnemyEvents") :: RemoteEvent).OnClientEvent:Connect(function(list)
		for i = 1, #list, EnemyNet.EventSize do
			local op, id, a = list[i], list[i + 1], list[i + 2]
			if op == Op.Spawn then
				spawn(id, a, Vector3.new(list[i + 3], list[i + 4], list[i + 5]))
			elseif op == Op.Die then
				die(id)
			elseif op == Op.Swing then
				if bodies[id] then
					Animation.Swing(bodies[id].Rigged)
				end
			elseif op == Op.Shot then
				if bodies[id] then
					shootOnKick(id, Vector3.new(a, list[i + 3], list[i + 4]), list[i + 5])
				end
			elseif op == Op.Act then
				if bodies[id] then
					act(id, a, list[i + 3], list[i + 4])
				end
			elseif op == Op.Stage then
				if bodies[id] then
					change(id, a)
				end
			elseif op == Op.Mark or op == Op.Wave or op == Op.Burn then
				local at = Vector3.new(a, list[i + 3], list[i + 4])
				local first, second = EnemyNet.UnpackPair(list[i + 5])
				if op == Op.Mark then
					Boss.Mark(at, first, second)
				elseif op == Op.Wave then
					Boss.Slam(at, second, first)
				else
					Boss.Burn(at, first, second)
				end
			elseif op == Op.Goo then
				local radius, seconds = EnemyNet.UnpackPair(list[i + 5])
				Goo.Land(id, Vector3.new(a, list[i + 3], list[i + 4]), radius, seconds)
			elseif op == Op.Cast then
				if bodies[id] then
					cast(id, a, Vector3.new(list[i + 3], list[i + 4], list[i + 5]))
				end
			elseif op == Op.Shell then
				if bodies[id] then
					lobShell(id, Vector3.new(a, list[i + 3], list[i + 4]), list[i + 5])
				end
			elseif op == Op.Leap then
				if bodies[id] then
					leap(bodies[id], a, list[i + 3])
				end
			elseif op == Op.Skull then
				local style = list[i + 5]
				Skulls.Spawn(id, Vector3.new(a, list[i + 3], list[i + 4]), WaveConfig.Order[style % 100], style >= 100)
			elseif op == Op.Pop then
				Skulls.Pop(id, Vector3.new(a, list[i + 3], list[i + 4]))
			elseif op == Op.Hurt then
				if bodies[id] then
					local body = bodies[id]
					flash(body)
					local now = os.clock()
					if not body.Boss and not body.Rigged.Set.Heavy then
						Animation.Flinch(body.Rigged)
					elseif now >= body.Steady then
						body.Steady = now + (if body.Boss then 5 else 2)
						Animation.Flinch(body.Rigged)
					end
				end
			elseif op == Op.Status then
				if bodies[id] then
					showStatus(bodies[id], a)
				end
			elseif op == Op.Drop then
				dropCrystal(id, a, Vector3.new(list[i + 3], list[i + 4], list[i + 5]))
			elseif op == Op.Fade then
				fadeCrystal(id, a)
			elseif op == Op.Take then
				takeCrystal(id, a)
			end
		end
	end)
	;(Remotes.Get("EnemyMoved") :: any).OnClientEvent:Connect(function(packet)
		EnemyNet.ReadMoves(packet, moved)
	end)

	RunService.RenderStepped:Connect(step)
	;(Remotes.Get("EnemySync") :: RemoteEvent):FireServer()
	task.spawn(stock)
end

return HordeController
