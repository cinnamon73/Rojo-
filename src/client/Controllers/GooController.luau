--!strict
--[[
	GooController — everything slime leaves behind: balls in flight, pools on the
	ground, droplets when one bursts, and what being hit by it looks like.

	All of it is for show. The server decides who was hit and where a pool is, and
	slows people with two attributes on the character, SlimedUntil and SlimedSlow.
	MovementController reads those for the speed; this reads them for the screen and
	the drips. SlimedHit is when a ball last hit them, which covers more of the screen
	than standing in a pool does.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local EnemyConfig = require(ReplicatedStorage:WaitForChild("Config").EnemyConfig)
local VFX = require(ReplicatedStorage:WaitForChild("Modules").VFX)

local GooController = {}

local COLOR = Color3.fromRGB(110, 235, 70)
local DEEP = Color3.fromRGB(48, 150, 42)
local GROW, DRY = 0.35, 0.6 -- seconds a pool takes to spread and to dry up
local BUBBLES = 3
local HIT_SECONDS = 2.5 -- how long a direct hit runs down the screen
local STORAGE = CFrame.new(0, -500, 0)

local player = Players.LocalPlayer

type Ball = { Id: number, Part: BasePart, Drops: { BasePart }, From: Vector3, To: Vector3, At: number, Seconds: number }
-- One low dome of a pool: where it lies, how wide and high it gets, and how late it spreads.
type Disc = { Part: BasePart, Place: CFrame, Wide: number, High: number, Wait: number }
type Bubble = { Part: BasePart, Place: CFrame, Big: number, Offset: number, Pace: number }
type Pool = { Discs: { Disc }, Bubbles: { Bubble }, Position: Vector3, At: number, Until: number, Settled: boolean }
type Drop = { Part: BasePart, From: Vector3, Velocity: Vector3, At: number, Size: number }

local balls: { Ball } = {}
local pools: { Pool } = {}
local drops: { Drop } = {}
local spare: { BasePart } = {}
local spareDiscs: { BasePart } = {}
local lastSplat = 0

local ground = RaycastParams.new()
ground.FilterType = Enum.RaycastFilterType.Include
ground.RespectCanCollide = true

--========================================================================
-- Blobs, kept and reused
--========================================================================

local function take(): BasePart
	local part = table.remove(spare)
	if part then
		return part
	end
	-- The slime's own faceted lump, so the ball matches what it brewed.
	local bodies = ReplicatedStorage:FindFirstChild("EnemyBodies")
	local slime = bodies and bodies:FindFirstChild("Slime")
	local lump = slime and slime:FindFirstChild("Core")
	local blob: BasePart
	if lump and lump:IsA("BasePart") then
		blob = lump:Clone()
		blob:ClearAllChildren()
	else
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		blob = ball
	end
	blob.Name = "Goo"
	blob.Color = COLOR
	blob.Material = Enum.Material.Neon
	blob.Anchored = true
	blob.CanCollide = false
	blob.CanQuery = false
	blob.CanTouch = false
	blob.CastShadow = false
	blob.CFrame = STORAGE
	blob.Parent = Workspace
	return blob
end

local function give(part: BasePart)
	part.CFrame = STORAGE
	table.insert(spare, part)
end

local function takeDisc(): BasePart
	local part = table.remove(spareDiscs)
	if part then
		return part
	end
	local disc = Instance.new("Part")
	disc.Name = "GooPool"
	disc.Material = Enum.Material.SmoothPlastic
	disc.Reflectance = 0.06
	-- A round part cannot be squashed, and this can.
	local dome = Instance.new("SpecialMesh")
	dome.MeshType = Enum.MeshType.Sphere
	dome.Parent = disc
	disc.Anchored = true
	disc.CanCollide, disc.CanQuery, disc.CanTouch, disc.CastShadow = false, false, false, false
	disc.CFrame = STORAGE
	disc.Parent = Workspace
	return disc
end

local function arc(ball: Ball, t: number): Vector3
	return EnemyConfig.LobAt(ball.From, ball.To, t)
end

--[[ Droplets flying out of a point. ]]
function GooController.Burst(position: Vector3, count: number, power: number)
	for _ = 1, count do
		if #drops > 90 then
			return
		end
		local part = take()
		part.Transparency = 0.1
		local angle = math.random() * math.pi * 2
		local out = power * (0.35 + math.random() * 0.65)
		table.insert(drops, {
			Part = part, From = position, At = os.clock(), Size = 0.22 + math.random() * 0.32,
			Velocity = Vector3.new(math.cos(angle) * out, power * (0.7 + math.random() * 0.8), math.sin(angle) * out),
		})
	end
end

--[[ Slime number `id` spits a ball, which lands `seconds` later. ]]
function GooController.Throw(id: number, from: Vector3, to: Vector3, seconds: number)
	local ball: Ball = { Id = id, Part = take(), Drops = {}, From = from, To = to, At = os.clock(), Seconds = seconds }
	ball.Part.Transparency = 0.05
	for i = 1, 3 do
		ball.Drops[i] = take()
		ball.Drops[i].Transparency = 0.15
	end
	table.insert(balls, ball)
	GooController.Burst(from, 3, 5)
	VFX.Sound("Spit", ball.Part)
end

--[[ The ground under a point, tilted the way it slopes. Nil off the edge of a wall. ]]
local function floorAt(position: Vector3): CFrame?
	local hit = Workspace:Raycast(position + Vector3.new(0, 1.6, 0), Vector3.new(0, -3.2, 0), ground)
	if not hit or hit.Normal.Y < 0.7 then
		return nil
	end
	local up = hit.Normal
	local side = if math.abs(up.X) < 0.9 then Vector3.xAxis:Cross(up).Unit else Vector3.zAxis:Cross(up).Unit
	return CFrame.fromMatrix(hit.Position, up:Cross(side), up)
end

--[[ A ball is gone: droplets and a wet slap where it was. ]]
local function pop(index: number, now: number)
	local ball = table.remove(balls, index) :: Ball
	local at = arc(ball, math.min(1, (now - ball.At) / ball.Seconds))
	give(ball.Part)
	for _, part in ipairs(ball.Drops) do
		give(part)
	end
	GooController.Burst(at + Vector3.new(0, 0.3, 0), 9, 15)
	if now - lastSplat > 0.05 then
		lastSplat = now
		VFX.Burst(at, COLOR, 1)
		local ear = Instance.new("Attachment")
		ear.Parent = Workspace.Terrain
		ear.WorldPosition = at
		VFX.Sound("Splat", ear)
		Debris:AddItem(ear, 2)
	end
end

local function clearPool(index: number)
	local pool = table.remove(pools, index) :: Pool
	for _, disc in ipairs(pool.Discs) do
		disc.Part.CFrame = STORAGE
		table.insert(spareDiscs, disc.Part)
	end
	for _, bubble in ipairs(pool.Bubbles) do
		give(bubble.Part)
	end
end

local function makePool(position: Vector3, radius: number, now: number, ends: number)
	local list: { Instance } = { Workspace.Terrain }
	local world = Workspace:FindFirstChild("World")
	if world then
		table.insert(list, world)
	end
	ground.FilterDescendantsInstances = list

	local pool: Pool = { Discs = {}, Bubbles = {}, Position = position, At = now, Until = ends, Settled = false }
	local turn = math.random() * 6
	local function lay(angle: number, out: number, wide: number, high: number, color: Color3, wait: number)
		local place = floorAt(position + Vector3.new(math.cos(angle) * out, 0, math.sin(angle) * out))
		if not place then
			return
		end
		local part = takeDisc()
		part.Color = color
		table.insert(pool.Discs, { Part = part, Place = place, Wide = wide, High = high, Wait = wait })
	end
	-- A deep middle with uneven lobes round it, then paler slime lying on top. The edge
	-- of it all is the edge of what slows you.
	lay(0, 0, radius * 1.75, 0.8, DEEP, 0)
	for i = 1, 8 do
		local wide = radius * (0.4 + 0.5 * math.random())
		lay(turn + i * 0.785 + math.random() * 0.4, radius * 1.02 - wide / 2, wide, 0.45 + 0.3 * math.random(), DEEP, 0.04 + 0.02 * (i % 3))
	end
	lay(turn, radius * 0.15, radius * 1.05, 1, COLOR:Lerp(DEEP, 0.55), 0.05)
	for i = 1, 4 do
		lay(turn + i * 1.7, radius * (0.4 + 0.1 * (i % 3)), radius * (0.24 + 0.12 * (i % 2)), 1.05 - 0.05 * i, COLOR:Lerp(DEEP, 0.35), 0.1)
	end
	for i = 1, BUBBLES do
		local angle, out = turn + i * 2.1, radius * (0.25 + 0.15 * i)
		local place = floorAt(position + Vector3.new(math.cos(angle) * out, 0, math.sin(angle) * out))
		if place then
			local part = take()
			part.Transparency = 0.15
			table.insert(pool.Bubbles, {
				Part = part, Place = place * CFrame.new(0, 0.3, 0), Big = 0.45 + math.random() * 0.45, Offset = math.random(), Pace = 0.9 + math.random() * 0.6,
			})
		end
	end
	table.insert(pools, pool)
end

--[[ The server says that slime's ball has burst, and where the pool under it is. ]]
function GooController.Land(id: number, position: Vector3, radius: number, seconds: number)
	local now = os.clock()
	for i, ball in ipairs(balls) do
		if ball.Id == id then
			pop(i, now)
			break
		end
	end
	if radius <= 0 then
		return
	end
	for _, pool in ipairs(pools) do
		if (pool.Position - position).Magnitude < 0.3 and now < pool.Until then
			pool.Until = now + seconds
			pool.Settled = false
			return
		end
	end
	makePool(position, radius, now, now + seconds)
end

--========================================================================
-- Being slimed
--========================================================================

--[[ Seconds of slime left on a character. ]]
local function slimeLeft(character: Model?): number
	local untilTime = character and character:GetAttribute("SlimedUntil")
	return if type(untilTime) == "number" then untilTime - Workspace:GetServerTimeNow() else 0
end

local overlay: ScreenGui
local edges: { Frame } = {}
type Run = { Frame: Frame, X: number, Width: number, Length: number, Speed: number }
local runs: { Run } = {}

local function buildOverlay()
	overlay = Instance.new("ScreenGui")
	overlay.Name = "Slimed"
	overlay.IgnoreGuiInset = true
	overlay.ResetOnSpawn = false
	overlay.DisplayOrder = -5 -- under every bit of the HUD
	overlay.Enabled = false

	for i, e in ipairs({
		{ UDim2.fromScale(1, 0.2), UDim2.fromScale(0, 0), 90 },
		{ UDim2.fromScale(1, 0.2), UDim2.fromScale(0, 0.8), -90 },
		{ UDim2.fromScale(0.16, 1), UDim2.fromScale(0, 0), 0 },
		{ UDim2.fromScale(0.16, 1), UDim2.fromScale(0.84, 0), 180 },
	}) do
		local frame = Instance.new("Frame")
		frame.Size, frame.Position = e[1] :: UDim2, e[2] :: UDim2
		frame.BackgroundColor3 = Color3.fromRGB(70, 200, 60)
		frame.BorderSizePixel = 0
		local fade = Instance.new("UIGradient")
		fade.Rotation = e[3] :: number
		fade.Transparency = NumberSequence.new(0.1, 1)
		fade.Parent = frame
		frame.Parent = overlay
		edges[i] = frame
	end

	-- Runs of slime down from the top edge, clear of the middle of the screen.
	local random = Random.new(5)
	for i = 1, 14 do
		local left = i % 2 == 0
		local frame = Instance.new("Frame")
		frame.BackgroundColor3 = COLOR:Lerp(Color3.fromRGB(30, 140, 60), random:NextNumber(0, 0.6))
		frame.BorderSizePixel = 0
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = frame
		frame.Parent = overlay
		local x = random:NextNumber(0, 0.3)
		runs[i] = {
			Frame = frame, X = if left then x else 1 - x,
			Width = random:NextNumber(0.012, 0.034),
			-- Longest at the sides, so they never hang over the crosshair.
			Length = random:NextNumber(0.1, 0.42) * (1 - x * 2.2) + 0.05,
			Speed = random:NextNumber(0.7, 1.5),
		}
	end
	overlay.Parent = player:WaitForChild("PlayerGui")
end

local hitAt = -math.huge
local lastHit: any = nil
local green = 0 -- how green the edges are, eased so a pool does not make them blink
local drawnAt = os.clock()

local function drawOverlay(now: number)
	local character = player.Character
	local left = slimeLeft(character)
	local mark = character and character:GetAttribute("SlimedHit")
	if mark ~= lastHit then
		if left > 0 and mark and left > 0.5 then
			hitAt = now
		end
		lastHit = mark
	end
	local goal = if left > 0 then 1 else 0
	green += (goal - green) * (1 - math.exp(-(now - drawnAt) * 9))
	drawnAt = now
	overlay.Enabled = green > 0.02
	if not overlay.Enabled then
		return
	end
	for _, edge in ipairs(edges) do
		edge.BackgroundTransparency = 1 - 0.4 * green
	end
	-- Only a ball in the face runs down the screen.
	local age = now - hitAt
	local strength = math.clamp((HIT_SECONDS - age) / 0.7, 0, 1) * green
	for _, run in ipairs(runs) do
		run.Frame.Visible = strength > 0
		local reach = run.Length * (1 - math.exp(-age * 2.4 * run.Speed))
		run.Frame.Size = UDim2.fromScale(run.Width, reach + 0.12)
		run.Frame.Position = UDim2.fromScale(run.X - run.Width / 2, -0.12)
		run.Frame.BackgroundTransparency = 1 - 0.75 * strength
	end
end

-- Teammates drip while they are slowed.
local dripping: { [Model]: ParticleEmitter } = {}

local function drawDrips()
	for character, emitter in pairs(dripping) do
		if not character.Parent then
			dripping[character] = nil
		else
			emitter.Enabled = slimeLeft(character) > 0
		end
	end
	for _, other in ipairs(Players:GetPlayers()) do
		local character = other.Character
		if other ~= player and character and not dripping[character] and slimeLeft(character) > 0 then
			local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("HumanoidRootPart")
			if torso then
				local emitter = Instance.new("ParticleEmitter")
				emitter.Name = "Slimed"
				emitter.Color = ColorSequence.new(COLOR)
				emitter.LightEmission = 0.4
				emitter.Rate = 26
				emitter.Lifetime = NumberRange.new(0.5, 0.8)
				emitter.Speed = NumberRange.new(0.5, 2)
				emitter.SpreadAngle = Vector2.new(180, 180)
				emitter.Acceleration = Vector3.new(0, -14, 0)
				emitter.Size = NumberSequence.new(0.5, 0.15)
				emitter.Transparency = NumberSequence.new(0.1, 0.6)
				emitter.Parent = torso
				dripping[character] = emitter
			end
		end
	end
end

--========================================================================
-- Every frame
--========================================================================

local function step()
	local now = os.clock()
	for i = #balls, 1, -1 do
		local ball = balls[i]
		local t = (now - ball.At) / ball.Seconds
		if t >= 1 then
			pop(i, now)
		else
			local at, ahead = arc(ball, t), arc(ball, t + 0.04)
			local wobble = 1 + math.sin(now * 28) * 0.12
			ball.Part.Size = Vector3.new(0.85 * wobble, 0.85 / wobble, 1.2)
			ball.Part.CFrame = if (ahead - at).Magnitude > 0.01 then CFrame.lookAt(at, ahead) else CFrame.new(at)
			for k, part in ipairs(ball.Drops) do
				part.Size = Vector3.one * (0.5 - k * 0.11)
				part.CFrame = CFrame.new(arc(ball, math.max(0, t - k * 0.07)))
			end
		end
	end

	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	for i = #pools, 1, -1 do
		local pool = pools[i]
		if now >= pool.Until then
			clearPool(i)
			continue
		end
		local age, left = now - pool.At, pool.Until - now
		local dry = math.min(1, left / DRY)
		-- Once it has spread it lies still, so there is nothing to move until it dries.
		if not pool.Settled or dry < 1 then
			pool.Settled = age > GROW + 0.2
			for _, disc in ipairs(pool.Discs) do
				local u = math.clamp((age - disc.Wait) / GROW, 0, 1) - 1
				-- Runs a little too far out, then settles back.
				local spread = 1 + 2.2 * u ^ 3 + 1.2 * u ^ 2
				local wide = math.max(0.05, disc.Wide * spread * dry)
				disc.Part.Size = Vector3.new(wide, math.max(0.05, disc.High * math.min(1, spread) * dry), wide)
				disc.Part.CFrame = disc.Place
			end
		end
		if (pool.Position - eye).Magnitude < 130 then
			for _, bubble in ipairs(pool.Bubbles) do
				-- Swells up out of the slime and bursts.
				local u = (age * bubble.Pace + bubble.Offset) % 1
				local size = if u < 0.85 then (u / 0.85) ^ 0.7 else 1 - (u - 0.85) / 0.15
				size = math.max(0.03, size * bubble.Big * dry * math.min(1, age / GROW))
				bubble.Part.Size = Vector3.new(size, size * 0.8, size)
				bubble.Part.CFrame = bubble.Place
			end
		end
	end

	for i = #drops, 1, -1 do
		local drop = drops[i]
		local age = now - drop.At
		local at = drop.From + drop.Velocity * age + Vector3.new(0, -32 * age * age, 0)
		if age > 1.2 or at.Y < drop.From.Y - 1.6 then
			table.remove(drops, i)
			give(drop.Part)
		else
			drop.Part.Size = Vector3.one * drop.Size
			drop.Part.CFrame = CFrame.new(at)
		end
	end

	drawOverlay(now)
	drawDrips()
end

local started = false

function GooController.Start()
	if started then
		return
	end
	started = true
	buildOverlay()
	RunService.RenderStepped:Connect(step)
end

return GooController
