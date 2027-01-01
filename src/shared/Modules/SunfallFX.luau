--!strict
--[[
	SunfallFX — what the Zealot's Sunfall looks like from the outside: the pillar going up,
	the mark on the ground, the comet out of the sun, and the crash.

	Parts, particles and Roblox's own fire texture, like everything in VFX. It is all on
	your own screen and clears up after itself.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local SunfallConfig = require(script.Parent.Parent.Config.SunfallConfig)
local VFX = require(script.Parent.VFX)

local SunfallFX = {}

local WHITE, GOLD, ORANGE, RED = Color3.fromRGB(255, 244, 206), Color3.fromRGB(255, 196, 74), Color3.fromRGB(255, 122, 30), Color3.fromRGB(255, 66, 18)
local ROCK, DUST = Color3.fromRGB(58, 44, 42), Color3.fromRGB(128, 106, 92)
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder lies along X

local function part(shape: Enum.PartType, size: Vector3, color: Color3, clear: number): Part
	local made = Instance.new("Part")
	made.Name = "Sunfall"
	made.Shape = shape
	made.Size = size
	made.Color = color
	made.Transparency = clear
	made.Material = Enum.Material.Neon
	made.Anchored = true
	made.CanCollide = false
	made.CanQuery = false
	made.CanTouch = false
	made.CastShadow = false
	return made
end

local function tween(item: Instance, seconds: number, style: Enum.EasingStyle, goal: { [string]: any })
	TweenService:Create(item, TweenInfo.new(seconds, style, Enum.EasingDirection.Out), goal):Play()
end

--[[ What a look from the sky should go through: people, enemies, leaves. ]]
function SunfallFX.Solid(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local exclude: { Instance } = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	local horde = Workspace:FindFirstChild("Horde")
	if horde then
		table.insert(exclude, horde)
	end
	params.FilterDescendantsInstances = exclude
	return params
end

--[[ A column of light, standing on a point, that narrows to nothing. ]]
function SunfallFX.Pillar(at: Vector3, width: number, height: number, seconds: number)
	for _, layer in ipairs({ { 1, 0.55, ORANGE }, { 0.45, 0.1, WHITE } }) do
		local column = part(Enum.PartType.Cylinder, Vector3.new(height, width * (layer[1] :: number), width * (layer[1] :: number)), layer[3] :: Color3, layer[2] :: number)
		column.CFrame = CFrame.new(at + Vector3.new(0, height / 2, 0)) * UPRIGHT
		column.Parent = Workspace
		tween(column, seconds, Enum.EasingStyle.Quad, { Size = Vector3.new(height, 0.1, 0.1), Transparency = 1 })
		Debris:AddItem(column, seconds + 0.1)
	end
end

export type Target = { Move: (self: Target, at: Vector3) -> (), Destroy: (self: Target) -> () }

--[[ A burning sun on the ground, as wide as the blast will be. ]]
function SunfallFX.Target(radius: number): Target
	local holder = Instance.new("Model")
	holder.Name = "SunfallTarget"
	local disc = part(Enum.PartType.Cylinder, Vector3.new(0.2, radius * 2, radius * 2), ORANGE, 0.8)
	local core = part(Enum.PartType.Cylinder, Vector3.new(0.3, radius * 0.5, radius * 0.5), GOLD, 0.45)
	local beam = part(Enum.PartType.Cylinder, Vector3.new(160, 2.4, 2.4), WHITE, 0.45)
	disc.Parent, core.Parent, beam.Parent = holder, holder, holder
	local rays: { Part } = {}
	for i = 1, 16 do
		local ray = part(Enum.PartType.Block, Vector3.new(if i % 2 == 0 then 2.2 else 1.2, 0.3, radius * (if i % 2 == 0 then 0.5 else 0.3)), GOLD, 0.25)
		ray.Parent = holder
		rays[i] = ray
	end
	holder.Parent = Workspace
	local target = {}
	function target.Move(_, at: Vector3)
		disc.CFrame = CFrame.new(at + Vector3.new(0, 0.25, 0)) * UPRIGHT
		core.CFrame = CFrame.new(at + Vector3.new(0, 0.4, 0)) * UPRIGHT
		beam.CFrame = CFrame.new(at + Vector3.new(0, 80, 0)) * UPRIGHT
		local turned = os.clock() * 0.9
		for i, ray in ipairs(rays) do
			ray.CFrame = CFrame.new(at + Vector3.new(0, 0.45, 0)) * CFrame.Angles(0, turned + i * math.pi / 8, 0) * CFrame.new(0, 0, -radius + ray.Size.Z / 2)
		end
	end
	function target.Destroy(_)
		holder:Destroy()
	end
	return target :: any
end

--[[ Fire streaming off something that is falling. ]]
local function burning(parent: Instance, size: number, rate: number)
	local fire = VFX.Flames(parent, size)
	fire.Rate = rate
	fire.Lifetime = NumberRange.new(0.35, 0.8)
	fire.Enabled = true
end

--[[ How far along a dive is, 0 to 1: slow out of the sun, and faster all the way down. ]]
function SunfallFX.Fall(t: number): number
	return math.clamp(t, 0, 1) ^ SunfallConfig.Weight
end

--[[ Where something falling from `at` towards `to` is next, having been `was` of the way and
     now being `t` of it. `to` may change as it falls: it bends over, and is there at 1. ]]
function SunfallFX.Next(at: Vector3, to: Vector3, was: number, t: number): Vector3
	local done, now = SunfallFX.Fall(was), SunfallFX.Fall(t)
	return if now >= 1 or done >= 1 then to else at:Lerp(to, (now - done) / (1 - done))
end

--[[ A ball of fire from one place to another, with a tail. Call what it returns with another
     place to send it there instead. ]]
function SunfallFX.Comet(from: Vector3, to: Vector3, seconds: number): (Vector3) -> ()
	local ball = part(Enum.PartType.Ball, Vector3.one * 11, WHITE, 0)
	local glow = part(Enum.PartType.Ball, Vector3.one * 19, ORANGE, 0.55)
	local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
	top.Position, bottom.Position = Vector3.new(0, 7, 0), Vector3.new(0, -7, 0)
	top.Parent, bottom.Parent = ball, ball
	local tail = Instance.new("Trail")
	tail.Attachment0, tail.Attachment1 = top, bottom
	tail.FaceCamera = true
	tail.Lifetime = 0.55
	tail.LightEmission = 1
	tail.LightInfluence = 0
	tail.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, WHITE), ColorSequenceKeypoint.new(0.25, GOLD), ColorSequenceKeypoint.new(1, RED) })
	tail.Transparency = NumberSequence.new(0.05, 1)
	tail.WidthScale = NumberSequence.new(1, 0.1)
	tail.Parent = ball
	local light = Instance.new("PointLight")
	light.Color, light.Brightness, light.Range = GOLD, 6, 60
	light.Parent = ball
	burning(ball, 9, 110)
	ball.CFrame, glow.CFrame = CFrame.new(from), CFrame.new(from)
	ball.Parent, glow.Parent = Workspace, Workspace
	local began, was, where = os.clock(), 0, from
	local moving: RBXScriptConnection
	moving = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - began) / seconds
		where = SunfallFX.Next(where, to, was, t)
		was = t
		local at = CFrame.new(where)
		ball.CFrame, glow.CFrame = at, at
		if t >= 1 then
			moving:Disconnect()
			ball.Transparency = 1
			light.Enabled = false
			;(ball:FindFirstChild("Flames") :: ParticleEmitter).Enabled = false
			glow:Destroy()
			Debris:AddItem(ball, 1)
		end
	end)
	return function(other: Vector3)
		to = other
	end
end

--[[ Where the ground is under a point near `at`, so nothing is drawn through a slope. ]]
local function ground(at: Vector3, solid: RaycastParams): Vector3
	local hit = Workspace:Raycast(at + Vector3.new(0, 9, 0), Vector3.new(0, -24, 0), solid)
	return if hit then hit.Position else at
end

--[[ The crash: a pillar back up to the sun, a wall of fire running out to `radius`, rock thrown
     up, and the ground left split and glowing. The plain fireball is the blast's own. ]]
function SunfallFX.Crash(at: Vector3, radius: number)
	local solid = SunfallFX.Solid()
	SunfallFX.Pillar(at, 26, 420, 0.9)

	local core = part(Enum.PartType.Ball, Vector3.one * 6, WHITE, 0)
	core.Position = at
	local light = Instance.new("PointLight")
	light.Color, light.Brightness, light.Range = GOLD, 10, 60
	light.Parent = core
	core.Parent = Workspace
	tween(core, 0.45, Enum.EasingStyle.Quint, { Size = Vector3.one * radius * 0.9, Transparency = 1 })
	tween(light, 1.4, Enum.EasingStyle.Quad, { Brightness = 0 })
	Debris:AddItem(core, 2)
	VFX.Sound("Slam", core, { 0.26, 2 })
	VFX.Sound("Slam", core, { 0.42, 1.6 })
	VFX.Sound("Blast", core, { 0.7, 1 })

	for i, color in ipairs({ WHITE, GOLD, ORANGE }) do
		task.delay((i - 1) * 0.09, VFX.GroundRing, at + Vector3.new(0, 0.3 + i * 0.1, 0), color, radius * (0.8 + i * 0.2), 0.45 + i * 0.12)
	end

	-- The wall of fire.
	for i = 1, 20 do
		local way = CFrame.Angles(0, i * math.pi / 10, 0).LookVector
		local rim = ground(at + way * radius, solid)
		local flame = part(Enum.PartType.Block, Vector3.new(radius * 0.3, 7, 1), ORANGE, 0.35)
		flame.CFrame = CFrame.lookAt(at + way * 3, at + way * 4)
		flame.Parent = Workspace
		burning(flame, 6, 40)
		tween(flame, 0.6, Enum.EasingStyle.Quad, { CFrame = CFrame.lookAt(rim, rim + way), Size = Vector3.new(radius * 0.32, 1, 1), Transparency = 1 })
		task.delay(0.6, function()
			local fire = flame:FindFirstChild("Flames") :: ParticleEmitter?
			if fire then
				fire.Enabled = false
			end
		end)
		Debris:AddItem(flame, 1.5)
	end

	-- Cracks, in the shape of the sun's own rays.
	for i = 1, 12 do
		local way = CFrame.Angles(0, i * math.pi / 6 + 0.2, 0).LookVector
		local long = radius * (if i % 2 == 0 then 0.85 else 0.5)
		local last = at
		for k = 1, 3 do
			local side = Vector3.new(-way.Z, 0, way.X) * (if k == 3 then 0 else math.random() * 5 - 2.5)
			local nextAt = ground(at + way * long * k / 3 + side, solid) + Vector3.new(0, 0.1, 0)
			local gap = (nextAt - last).Magnitude
			local crack = part(Enum.PartType.Block, Vector3.new(2.4 - k * 0.6, 0.25, gap + 0.4), if k == 1 then GOLD else ORANGE, 0)
			crack.CFrame = CFrame.lookAt(last:Lerp(nextAt, 0.5), nextAt)
			crack.Parent = Workspace
			TweenService:Create(crack, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 2), {
				Color = RED, Transparency = 1, Size = Vector3.new(0.1, 0.25, gap),
			}):Play()
			Debris:AddItem(crack, 3.7)
			last = nextAt
		end
	end

	-- The ground itself, broken and heaved up round where you hit, and dust rolling off it.
	for ring = 1, 2 do
		local many = 6 + ring * 4
		for i = 1, many do
			local turn = CFrame.Angles(0, (i + ring * 0.5) * math.pi * 2 / many, 0)
			local out = radius * (0.1 + ring * 0.13)
			local foot = ground(at + turn.LookVector * out, solid)
			local slab = part(Enum.PartType.Block, Vector3.new(4 + ring * 1.6, 2.2, 6 + math.random() * 3), ROCK, 0)
			slab.Material = Enum.Material.Slate
			local lean = CFrame.new(foot) * turn * CFrame.Angles(math.rad(26 + ring * 9 + math.random() * 12), 0, math.rad(math.random() * 16 - 8))
			slab.CFrame = lean * CFrame.new(0, -5, 0)
			slab.Parent = Workspace
			tween(slab, 0.14, Enum.EasingStyle.Back, { CFrame = lean })
			task.delay(2.4 + math.random() * 0.5, function()
				TweenService:Create(slab, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = lean * CFrame.new(0, -7, 0) }):Play()
			end)
			Debris:AddItem(slab, 4)
		end
	end
	for i = 1, 14 do
		local way = CFrame.Angles(0, i * math.pi / 7, 0).LookVector
		local dust = part(Enum.PartType.Ball, Vector3.one * 5, DUST, 0.45)
		dust.Material = Enum.Material.SmoothPlastic
		dust.Position = at + way * 5 + Vector3.new(0, 1, 0)
		dust.Parent = Workspace
		tween(dust, 1.3, Enum.EasingStyle.Quint, { Position = at + way * radius * 0.8 + Vector3.new(0, 4, 0), Size = Vector3.one * (11 + i % 3 * 4), Transparency = 1 })
		Debris:AddItem(dust, 1.5)
	end

	-- Rock. It falls back through the ground.
	for i = 1, 16 do
		local way = CFrame.Angles(0, math.random() * math.pi * 2, 0).LookVector
		local rock = part(Enum.PartType.Block, Vector3.new(1 + math.random() * 2.6, 1 + math.random() * 2, 1 + math.random() * 2.6), ROCK, 0)
		rock.Material = Enum.Material.Slate
		rock.Anchored = false
		rock.CFrame = CFrame.new(at + way * 4 + Vector3.new(0, 2, 0)) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
		rock.Parent = Workspace
		rock.AssemblyLinearVelocity = way * (24 + math.random() * 60) + Vector3.new(0, 60 + math.random() * 70, 0)
		rock.AssemblyAngularVelocity = Vector3.new(math.random() * 20 - 10, math.random() * 20 - 10, math.random() * 20 - 10)
		if i % 2 == 0 then
			burning(rock, 2.4, 30)
		end
		Debris:AddItem(rock, 1.8)
	end
end

return SunfallFX
