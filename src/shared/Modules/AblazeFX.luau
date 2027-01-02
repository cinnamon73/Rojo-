--!strict
--[[
	AblazeFX — what a Zealot at full heat looks like: the burst as they catch fire, the wave
	a cleave throws, and the ground going up under a slam.

	Parts, particles and Roblox's own fire texture, on your own screen, and they clear up
	after themselves. Where a wave goes is SunPath's.
]]

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local PartPool = require(script.Parent.PartPool)
local SunPath = require(script.Parent.SunPath)
local SunfallFX = require(script.Parent.SunfallFX)
local VFX = require(script.Parent.VFX)

local AblazeFX = {}

local WHITE, GOLD, ORANGE, RED = Color3.fromRGB(255, 240, 190), Color3.fromRGB(255, 190, 64), Color3.fromRGB(255, 112, 26), Color3.fromRGB(226, 48, 14)

-- The wave's rows of flames: how many, how far round they bend, and how they stand. The
-- brightest is at the back, where whoever threw it sees it.
local BEND = math.rad(70)
local ROWS = {
	{ Count = 11, Wide = 3.5, Tall = 6, Deep = 0.3, Color = RED, Clear = 0.15, Back = 0, Lean = 14 },
	{ Count = 12, Wide = 2.7, Tall = 4.1, Deep = 0.35, Color = ORANGE, Clear = 0.05, Back = 0.6, Lean = 18 },
	{ Count = 11, Wide = 1.9, Tall = 2.3, Deep = 0.4, Color = WHITE, Clear = 0, Back = 1.2, Lean = 22 },
}
local OPEN = 0.13 -- seconds to fan out

local function part(size: Vector3, color: Color3, clear: number, kind: PartPool.Kind?): BasePart
	local made = PartPool.Take(kind or "Block", size, color, clear)
	made.Name = "Ablaze"
	return made
end

local function tween(item: Instance, seconds: number, style: Enum.EasingStyle, goal: { [string]: any })
	TweenService:Create(item, TweenInfo.new(seconds, style, Enum.EasingDirection.Out), goal):Play()
end

local function fire(parent: Instance, size: number, rate: number): ParticleEmitter
	local flames = VFX.Flames(parent, size)
	flames.Rate = rate
	flames.Enabled = true
	return flames
end

local function light(parent: Instance, range: number, brightness: number): PointLight
	local made = Instance.new("PointLight")
	made.Color, made.Range, made.Brightness = GOLD, range, brightness
	made.Parent = parent
	return made
end

--[[ A flame that comes to a point: two wedges back to back. `foot` is under its middle, and
     it stands across it. ]]
type Tongue = { Left: BasePart, Right: BasePart, Deep: number }

local function tongue(deep: number, color: Color3, clear: number): Tongue
	local made = { Left = part(Vector3.one, color, clear, "Wedge"), Right = part(Vector3.one, color, clear, "Wedge"), Deep = deep }
	return made
end

local LEFT, RIGHT = CFrame.Angles(0, math.pi / 2, 0), CFrame.Angles(0, -math.pi / 2, 0)

local function halves(foot: CFrame, wide: number, tall: number): (CFrame, CFrame)
	return foot * CFrame.new(-wide / 4, tall / 2, 0) * LEFT, foot * CFrame.new(wide / 4, tall / 2, 0) * RIGHT
end

local function stand(it: Tongue, foot: CFrame, wide: number, tall: number, clear: number)
	local size = Vector3.new(it.Deep, math.max(tall, 0.05), wide / 2)
	it.Left.Size, it.Right.Size = size, size
	it.Left.CFrame, it.Right.CFrame = halves(foot, wide, size.Y)
	it.Left.Transparency, it.Right.Transparency = clear, clear
end

--[[ Calls `draw` every frame with how far along it is, 0 to 1, and then puts `parts` back. ]]
local function play(parts: { BasePart }, seconds: number, draw: (number) -> ())
	local began = os.clock()
	local running: RBXScriptConnection
	draw(0)
	running = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - began) / seconds
		if t >= 1 then
			running:Disconnect()
			for _, each in ipairs(parts) do
				PartPool.Give(each)
			end
		else
			draw(t)
		end
	end)
end

--[[ A glowing crack in the ground, from one place to another. ]]
local function crack(from: Vector3, to: Vector3, wide: number, color: Color3, seconds: number)
	local long = (to - from).Magnitude
	if long > 0.1 then
		local made = part(Vector3.new(wide, 0.1, long), color, 0.1)
		made.CFrame = CFrame.lookAt((from + to) / 2, to)
		tween(made, seconds, Enum.EasingStyle.Quad, { Transparency = 1, Color = RED, Size = Vector3.new(0.05, 0.1, long) })
		PartPool.Give(made, seconds + 0.1)
	end
end

local LIFT = Vector3.new(0, 0.1, 0)

--[[ A crescent of flames running along `places`, `wide` studs to each side. ]]
function AblazeFX.Wave(from: Vector3, places: { SunPath.Place }, wide: number, speed: number)
	if #places == 0 then
		return
	end
	local parts: { BasePart } = {}
	local stands: { { Foot: CFrame, Wide: number, Tall: number, Beat: number } } = {}
	for _, row in ipairs(ROWS) do
		for i = 1, row.Count do
			local turn = BEND * (2 * (i - 1) / (row.Count - 1) - 1)
			-- Tallest in the middle, and no two alike.
			local tall = row.Tall * (0.22 + 0.78 * math.cos(turn) ^ 1.4) * (0.78 + 0.44 * math.random())
			local across = row.Wide * wide / 8
			local foot = CFrame.new(0, -3.4, wide + row.Back) * CFrame.Angles(0, -turn, 0) * CFrame.new(0, 0, -wide)
				* CFrame.Angles(math.rad(row.Lean), 0, math.rad(math.random(-9, 9)) - turn * 0.25)
			local made = tongue(row.Deep, row.Color, row.Clear)
			stand(made, CFrame.new(from), across, tall, row.Clear)
			table.insert(parts, made.Left)
			table.insert(parts, made.Right)
			table.insert(stands, { Foot = foot, Wide = across, Tall = tall, Beat = math.random() * 6 })
		end
	end
	local heart = part(Vector3.new(wide, 0.4, 0.4), ORANGE, 1)
	table.insert(parts, heart)
	for _, each in ipairs(parts) do
		each.Name = "SunWave"
	end
	local flames = fire(heart, 3, 90)
	light(heart, 30, 6)
	VFX.Sound("Swing", heart, { 0.75, 1.1 })

	local points = { from }
	for _, place in ipairs(places) do
		table.insert(points, place.At)
	end
	local cracks: { { Side: number, Last: Vector3? } } = { { Side = -0.55 }, { Side = 0 }, { Side = 0.55 } }
	local seconds, passed = #places * SunPath.Step / speed, 0
	local frames = table.create(#parts) :: { CFrame }
	local last = 0.15 -- the share of the way it spends sinking
	play(parts, seconds / (1 - last), function(t)
		local along = math.min(t / (1 - last), 1) * #places
		local sunk = math.clamp((t - 1 + last) / last, 0, 1)
		local i = math.min(math.floor(along), #places - 1)
		local a, b = points[i + 1], points[i + 2]
		local way = (b - a).Unit
		local middle = a:Lerp(b, along - i)
		-- The ground splits behind it.
		while passed < math.floor(along) do
			passed += 1
			local ground = places[passed].Ground
			local side = Vector3.new(-way.Z, 0, way.X)
			for _, each in ipairs(cracks) do
				local at = if ground then ground + LIFT + side * (each.Side * wide + math.random() * 2 - 1) else nil
				if at and each.Last then
					crack(each.Last, at, if each.Side == 0 then 0.6 else 0.35, if each.Side == 0 then GOLD else ORANGE, 0.9)
				end
				each.Last = at
			end
		end
		local now = t * seconds
		local open = 0.35 + 0.65 * math.min(now / OPEN, 1) -- it fans out as it leaves the axe
		local at = CFrame.lookAt(middle, middle + Vector3.new(way.X, way.Y * 0.5, way.Z))
		for k, each in ipairs(stands) do
			local bob = 0.35 * math.sin(now * 34 + each.Beat) - each.Tall * sunk - 0.3 * (1 - open)
			local foot = at * (each.Foot.Rotation + each.Foot.Position * Vector3.new(open, 1, open) + Vector3.new(0, bob, 0))
			frames[2 * k - 1], frames[2 * k] = halves(foot, each.Wide, each.Tall)
		end
		frames[#parts] = at * CFrame.new(0, -1.5, 0.5)
		if sunk > 0 then
			flames.Enabled = false
		end
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end)
end

--[[ How tall a flame is that leaps up and dies down. ]]
local function leap(t: number): number
	return if t < 0.25 then 1 - (1 - t / 0.25) ^ 3 else (1 - (t - 0.25) / 0.75) ^ 1.5
end

--[[ The ground going up under a slam: flames thrown outwards, and cracks running from it. ]]
function AblazeFX.Erupt(at: Vector3, radius: number)
	local solid = SunPath.Solid()
	local foot = SunPath.Ground(at, solid) or at
	local bed = part(Vector3.new(radius * 0.7, 0.4, radius * 0.7), ORANGE, 1)
	bed.Position = foot + Vector3.new(0, 0.3, 0)
	local flames = fire(bed, 4, 0)
	flames.Speed = NumberRange.new(14, 30)
	flames.SpreadAngle = Vector2.new(26, 26)
	flames.Lifetime = NumberRange.new(0.3, 0.65)
	local glow = light(bed, 34, 7)
	flames:Emit(30)
	tween(glow, 0.5, Enum.EasingStyle.Quad, { Brightness = 0 })
	PartPool.Give(bed, 1)
	VFX.Sound("Blast", bed, { 0.85, 0.7 })

	local parts: { BasePart } = {}
	local all: { { It: Tongue, Foot: CFrame, Wide: number, Tall: number } } = {}
	for ring, set in ipairs({ { 9, 0.5, 0.42, RED }, { 8, 0.3, 0.5, ORANGE }, { 5, 0.12, 0.4, WHITE } }) do
		for i = 1, set[1] :: number do
			local turn = CFrame.Angles(0, (i + math.random() * 0.5 + ring / 3) * math.pi * 2 / (set[1] :: number), 0)
			local made = tongue(0.3, set[4] :: Color3, 0.1)
			table.insert(parts, made.Left)
			table.insert(parts, made.Right)
			table.insert(all, {
				It = made,
				Foot = CFrame.new(foot) * turn * CFrame.new(0, -0.1, -radius * (set[2] :: number)) * CFrame.Angles(math.rad(-34 + ring * 8), 0, math.rad(math.random(-10, 10))),
				Wide = radius * (0.27 - ring * 0.035), Tall = radius * (set[3] :: number) * (0.8 + math.random() * 0.5),
			})
		end
	end
	play(parts, 0.45, function(t)
		for _, each in ipairs(all) do
			stand(each.It, each.Foot, each.Wide * (1 - 0.5 * t), each.Tall * leap(t), 0.1 + 0.7 * t * t)
		end
	end)
	for i = 1, 7 do
		local way = CFrame.Angles(0, (i + math.random() * 0.5) * math.pi * 2 / 7, 0).LookVector
		local bend = foot + way * radius * 0.45 + Vector3.new(way.Z, 0, -way.X) * (math.random() * 2 - 1)
		crack(foot + LIFT, bend + LIFT, 0.55, GOLD, 1.1)
		crack(bend + LIFT, foot + way * radius * (0.8 + math.random() * 0.3) + LIFT, 0.3, ORANGE, 0.9)
	end
end

--[[ Catching fire: a ring of flames running out from their feet. `own` is when you are
     standing in it, and a pillar would blind you. ]]
function AblazeFX.Ignite(at: Vector3, radius: number, own: boolean)
	local solid = SunPath.Solid()
	local foot = SunPath.Ground(at, solid) or at - Vector3.new(0, 3, 0)
	local core = part(Vector3.new(4, 0.4, 4), ORANGE, 1)
	core.Position = foot + Vector3.new(0, 0.5, 0)
	local glow = light(core, 50, 9)
	tween(glow, 0.9, Enum.EasingStyle.Quad, { Brightness = 0 })
	PartPool.Give(core, 2)
	VFX.Sound("Slam", core, { 0.45, 1.3 })
	VFX.Sound("Swing", core, { 0.5, 1.6 })
	VFX.Sound("Blast", core, { 0.9, 0.7 })
	if not own then
		SunfallFX.Pillar(foot, 7, 70, 0.6)
	end

	local parts: { BasePart } = {}
	local all: { { It: Tongue, Turn: CFrame, Row: number, Wide: number, Tall: number, Drop: number } } = {}
	for row, set in ipairs({ { 22, 7, RED }, { 22, 4.8, ORANGE }, { 22, 2.6, WHITE } }) do
		for i = 1, set[1] :: number do
			local turn = CFrame.Angles(0, (i + row / 3) * math.pi * 2 / (set[1] :: number), 0)
			local rim = SunPath.Ground(foot + turn.LookVector * radius + Vector3.new(0, 4, 0), solid)
			local made = tongue(0.35, set[3] :: Color3, 0.1)
			table.insert(parts, made.Left)
			table.insert(parts, made.Right)
			if i % 4 == row then
				local flames = fire(made.Left, 3, 50)
				task.delay(0.4, function()
					flames.Enabled = false
				end)
			end
			table.insert(all, {
				It = made, Turn = turn, Row = row, Drop = if rim then rim.Y - foot.Y else 0,
				Wide = 6.6 - row * 1.1, Tall = (set[2] :: number) * (0.75 + math.random() * 0.5),
			})
		end
	end
	play(parts, 0.6, function(t)
		local out = 1 - (1 - t) ^ 2.2
		for _, each in ipairs(all) do
			local away = 3 + (radius - 3) * out - each.Row * 0.6
			local base = CFrame.new(foot + Vector3.new(0, each.Drop * out - 0.2, 0)) * each.Turn * CFrame.new(0, 0, -away) * CFrame.Angles(math.rad(24 - each.Row * 5), 0, 0)
			stand(each.It, base, each.Wide * (0.35 + 0.65 * out), each.Tall * math.min(t / 0.12, 1) * (1 - t) ^ 0.6, 0.1 + 0.75 * t ^ 3)
		end
	end)
	for i = 1, 11 do
		local way = CFrame.Angles(0, (i + math.random() * 0.4) * math.pi * 2 / 11, 0).LookVector
		local half = foot + way * radius * 0.4 + Vector3.new(way.Z, 0, -way.X) * (math.random() * 3 - 1.5)
		crack(foot + way * 2 + LIFT, half + LIFT, 0.6, GOLD, 1.2)
		crack(half + LIFT, foot + way * radius * (0.7 + math.random() * 0.3) + LIFT, 0.35, ORANGE, 1)
	end
end

--[[ Fire coming off someone else, head to foot, for as long as it is there. ]]
function AblazeFX.Aflame(root: BasePart): Attachment
	local holder = Instance.new("Attachment")
	holder.Name = "AblazeGlow"
	holder.Position = Vector3.new(0, -1.5, 0)
	local flames = fire(holder, 2.4, 40)
	flames.Lifetime = NumberRange.new(0.35, 0.7)
	light(holder, 22, 3.5)
	holder.Parent = root
	return holder
end

return AblazeFX
