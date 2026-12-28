--!strict
--[[
	BossController — what a boss leaves in the world: grenades in the air, the red
	circle where each or the boss itself will land, the shockwave from a slam, ground
	that burns, and its glow when angry.

	All of it is for show. BossBrain on the server decides who is hurt.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local EnemyConfig = require(Config.EnemyConfig)
local VFX = require(Modules.VFX)
local CameraController = require(script.Parent.CameraController)

local BossController = {}

local WARN = Color3.fromRGB(255, 45, 30)
local HOT = Color3.fromRGB(255, 130, 40)
local STORAGE = CFrame.new(0, -500, 0)
local SEGMENTS = 30
local FLAT = CFrame.Angles(0, 0, math.pi / 2) -- stands a cylinder on its end

type Mark = { Rim: BasePart, Fill: BasePart, Shell: BasePart, Trail: Trail }
type Shell = {
	Mark: Mark, From: Vector3, To: Vector3, Floor: CFrame, Radius: number,
	Seen: number, Leaves: number, Lands: number, Warn: boolean,
	Bare: boolean?, -- only the circle: whatever lands there makes its own noise
}
type Fire = { Disc: BasePart, Flames: ParticleEmitter, Until: number }
type Wave = { Parts: { BasePart }, From: Vector3, At: number, Speed: number, Reach: number }

local shells: { Shell } = {}
local spareMarks: { Mark } = {}
local waves: { Wave } = {}
local spareRings: { { BasePart } } = {}
local fires: { Fire } = {}
local spareFires: { Fire } = {}

local ground = RaycastParams.new()
ground.FilterType = Enum.RaycastFilterType.Include
ground.RespectCanCollide = true

local function part(shape: Enum.PartType, color: Color3): BasePart
	local p = Instance.new("Part")
	p.Shape = shape
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.CFrame = STORAGE
	p.Parent = Workspace
	return p
end

local function makeMark(): Mark
	local shell = part(Enum.PartType.Ball, HOT)
	shell.Name = "Grenade"
	shell.Size = Vector3.one * 1.3
	local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
	top.Position, bottom.Position = Vector3.new(0, 0.5, 0), Vector3.new(0, -0.5, 0)
	top.Parent, bottom.Parent = shell, shell
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = top, bottom
	trail.Lifetime = 0.35
	trail.FaceCamera = true
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(HOT, Color3.fromRGB(120, 40, 20))
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.WidthScale = NumberSequence.new(1, 0.2)
	trail.Enabled = false
	trail.Parent = shell
	local rim, fill = part(Enum.PartType.Cylinder, WARN), part(Enum.PartType.Cylinder, WARN)
	rim.Name, fill.Name = "GrenadeWarning", "GrenadeWarning"
	return { Rim = rim, Fill = fill, Shell = shell, Trail = trail }
end

local function town(): { Instance }
	local list: { Instance } = { Workspace.Terrain }
	local world = Workspace:FindFirstChild("World")
	if world then
		table.insert(list, world)
	end
	return list
end

--[[ The ground at a point, tilted the way it slopes. ]]
local function floorAt(position: Vector3): CFrame
	ground.FilterDescendantsInstances = town()
	local hit = Workspace:Raycast(position + Vector3.new(0, 3, 0), Vector3.new(0, -12, 0), ground)
	if not hit then
		return CFrame.new(position)
	end
	local up = hit.Normal
	local side = if math.abs(up.X) < 0.9 then Vector3.xAxis:Cross(up).Unit else Vector3.zAxis:Cross(up).Unit
	return CFrame.fromMatrix(hit.Position, up:Cross(side), up)
end

--[[ A grenade. It leaves in `wait` seconds and is in the air for `flight`. The
     circle shows at once. `warn` is false for ones aimed at the castle. ]]
function BossController.Shell(from: () -> Vector3, to: Vector3, wait: number, flight: number, radius: number, warn: boolean)
	local now = os.clock()
	local shell: Shell = {
		Mark = table.remove(spareMarks) or makeMark(), From = from(), To = to, Floor = floorAt(to), Radius = radius,
		Seen = now, Leaves = now + wait, Lands = now + wait + flight, Warn = warn,
	}
	table.insert(shells, shell)
	task.delay(wait, function()
		shell.From = from()
		shell.Mark.Shell.Position = shell.From
		shell.Mark.Trail:Clear()
		shell.Mark.Trail.Enabled = true
		VFX.MuzzleFlash(shell.From, HOT, 2.4)
		VFX.Sound("Launch", shell.Mark.Shell)
	end)
end

--[[ Just the circle, for something else that is about to come down there. ]]
function BossController.Mark(to: Vector3, radius: number, seconds: number)
	local now = os.clock()
	table.insert(shells, {
		Mark = table.remove(spareMarks) or makeMark(), From = to, To = to, Floor = floorAt(to), Radius = radius,
		Seen = now, Leaves = math.huge, Lands = now + seconds, Warn = true, Bare = true,
	})
end

--[[ Ground that burns for a while. Stand in it and it hurts. ]]
function BossController.Burn(at: Vector3, radius: number, seconds: number)
	local fire = table.remove(spareFires)
	if not fire then
		local disc = part(Enum.PartType.Cylinder, HOT)
		disc.Name = "BurningGround"
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/fire_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(255, 190, 80), Color3.fromRGB(220, 50, 10))
		e.LightEmission = 0.9
		e.Lifetime = NumberRange.new(0.5, 0.9)
		e.Speed = NumberRange.new(3, 7)
		e.EmissionDirection = Enum.NormalId.Right -- the cylinder's axis, which points up
		e.Rotation = NumberRange.new(0, 360)
		e.Size = NumberSequence.new(2.6, 0.3)
		e.Transparency = NumberSequence.new(0.3, 1)
		e.Enabled = false
		e.Parent = disc
		fire = { Disc = disc, Flames = e, Until = 0 }
	end
	local f = fire :: Fire
	f.Until = os.clock() + seconds
	f.Disc.Size = Vector3.new(0.16, radius * 2, radius * 2)
	f.Disc.CFrame = floorAt(at) * CFrame.new(0, 0.1, 0) * FLAT
	f.Disc.Transparency = 0.6
	f.Flames.Rate = radius * 5
	f.Flames.Enabled = true
	table.insert(fires, f)
end

--[[ A ring of fire running out along the ground. Jump it. ]]
function BossController.Slam(from: Vector3, speed: number, reach: number)
	local ring = table.remove(spareRings)
	if not ring then
		ring = {}
		for i = 1, SEGMENTS do
			ring[i] = part(Enum.PartType.Block, HOT)
			ring[i].Name = "Shockwave"
		end
	end
	ground.FilterDescendantsInstances = town()
	table.insert(waves, { Parts = ring :: { BasePart }, From = from, At = os.clock(), Speed = speed, Reach = reach })
	VFX.GroundRing(from + Vector3.new(0, 0.3, 0), Color3.fromRGB(150, 125, 95), 13, 0.7)
	VFX.Sound("Slam", (ring :: { BasePart })[1])
	local camera = Workspace.CurrentCamera
	local gap = if camera then (camera.CFrame.Position - from).Magnitude else 1000
	if gap < 60 then
		CameraController.Kick(2.6 * (1 - gap / 60))
	end
end

--[[ Red smoke and sparks off an angry one. Made once per body, then switched. ]]
function BossController.SetAngry(hitbox: BasePart, on: boolean)
	local rage = hitbox:FindFirstChild("Rage") :: ParticleEmitter?
	if not rage then
		if not on then
			return
		end
		rage = Instance.new("ParticleEmitter")
		local e = rage :: ParticleEmitter
		e.Name = "Rage"
		e.Texture = "rbxasset://textures/particles/fire_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(255, 90, 40), Color3.fromRGB(170, 10, 10))
		e.LightEmission = 0.8
		e.Rate = 26
		e.Lifetime = NumberRange.new(0.5, 0.9)
		e.Speed = NumberRange.new(4, 8)
		e.EmissionDirection = Enum.NormalId.Top
		e.SpreadAngle = Vector2.new(20, 20)
		e.Rotation = NumberRange.new(0, 360)
		e.Size = NumberSequence.new(1.8, 0.2)
		e.Transparency = NumberSequence.new(0.45, 1)
		e.Parent = hitbox
	end
	(rage :: ParticleEmitter).Enabled = on
end

local function stepShells(now: number)
	for i = #shells, 1, -1 do
		local shell = shells[i]
		local mark = shell.Mark
		if now >= shell.Lands then
			table.remove(shells, i)
			mark.Trail.Enabled = false
			mark.Rim.CFrame, mark.Fill.CFrame, mark.Shell.CFrame = STORAGE, STORAGE, STORAGE
			table.insert(spareMarks, mark)
			if shell.Bare then
				continue
			end
			VFX.Blast(shell.To + Vector3.new(0, 1, 0), if shell.Warn then shell.Radius else 4, HOT)
			local camera = Workspace.CurrentCamera
			local gap = if camera then (camera.CFrame.Position - shell.To).Magnitude else 1000
			if gap < 30 then
				CameraController.Kick(1.4 * (1 - gap / 30))
			end
			continue
		end
		if shell.Warn then
			-- Fills up from the middle; full means now. Blinks quicker near the end.
			local t = (now - shell.Seen) / (shell.Lands - shell.Seen)
			local wide = shell.Radius * 2
			local blink = 0.5 + 0.5 * math.sin((now - shell.Seen) * (8 + 26 * t * t))
			mark.Rim.Size = Vector3.new(0.12, wide, wide)
			mark.Rim.Transparency = 0.72 - 0.14 * blink
			mark.Rim.CFrame = shell.Floor * CFrame.new(0, 0.12, 0) * FLAT
			mark.Fill.Size = Vector3.new(0.14, wide * t, wide * t)
			mark.Fill.Transparency = 0.42 - 0.14 * blink
			mark.Fill.CFrame = shell.Floor * CFrame.new(0, 0.18, 0) * FLAT
		end
		if now >= shell.Leaves then
			local u = (now - shell.Leaves) / (shell.Lands - shell.Leaves)
			local high = math.clamp((shell.To - shell.From).Magnitude * 0.3, 9, 26)
			mark.Shell.CFrame = CFrame.new(shell.From:Lerp(shell.To, u) + Vector3.new(0, 4 * high * u * (1 - u), 0))
				* CFrame.Angles(now * 9, 0, 0)
		end
	end
end

local function stepWaves(now: number)
	for i = #waves, 1, -1 do
		local wave = waves[i]
		local radius = (now - wave.At) * wave.Speed + 2
		if radius >= wave.Reach then
			table.remove(waves, i)
			for _, p in ipairs(wave.Parts) do
				p.CFrame = STORAGE
			end
			table.insert(spareRings, wave.Parts)
			continue
		end
		local t = radius / wave.Reach
		local long = 2 * radius * math.sin(math.pi / SEGMENTS) * 1.12
		local tall = 2.1 - 0.7 * t
		for k, p in ipairs(wave.Parts) do
			local angle = 2 * math.pi * k / SEGMENTS
			local at = wave.From + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
			local hit = Workspace:Raycast(at + Vector3.new(0, 4, 0), Vector3.new(0, -12, 0), ground)
			if hit then
				p.Size = Vector3.new(0.7, tall, long)
				p.Transparency = 0.15 + 0.6 * t * t
				p.CFrame = CFrame.new(at.X, hit.Position.Y + tall * 0.3, at.Z) * CFrame.Angles(0, -angle, 0)
					* CFrame.Angles(0, 0, math.rad(-18))
			else
				p.CFrame = STORAGE
			end
		end
	end
end

local function stepFires(now: number)
	for i = #fires, 1, -1 do
		local fire = fires[i]
		local left = fire.Until - now
		if left <= -1 then
			-- A second for the last flames to go out.
			table.remove(fires, i)
			fire.Disc.CFrame = STORAGE
			table.insert(spareFires, fire)
		else
			fire.Flames.Enabled = left > 0
			fire.Disc.Transparency = if left > 0 then 0.55 + 0.12 * math.sin(now * 9 + i) else 1
		end
	end
end

--[[ How big a boss's grenades and slam are, for HordeController. ]]
function BossController.ConfigOf(kind: string): EnemyConfig.Boss?
	local definition = EnemyConfig.Get(kind)
	return definition and definition.Boss
end

local started = false

function BossController.Start()
	if started then
		return
	end
	started = true
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		stepShells(now)
		stepWaves(now)
		stepFires(now)
	end)
end

return BossController
