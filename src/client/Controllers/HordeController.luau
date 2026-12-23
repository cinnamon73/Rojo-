--!strict
--[[
	HordeController — draws the enemies and crystals the server describes.

	The server sends positions ten times a second; this glides each body between
	them every frame. Bodies are kept and reused, because building one costs far
	more than moving one.

	Everything here is local. Nothing it does can hurt or save an enemy.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local ElementConfig = require(Config.ElementConfig)
local EnemyNet = require(Modules.EnemyNet)
local GunMeshes = require(Modules.GunMeshes)
local Remotes = require(Modules.Remotes)
local VFX = require(Modules.VFX)
local WaveConfig = require(Config.WaveConfig)

local Animation = require(script.Parent.EnemyAnimationController)

local HordeController = {}

local INTERVAL = 1 / EnemyNet.Rate
local CORPSE_SECONDS = 0.7
local STORAGE = CFrame.new(0, -400, 0)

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
	DiedAt: number,
	Spin: number,
	Fire: ParticleEmitter?, Frost: ParticleEmitter?, -- made the first time it burns or freezes
}

local folder: Folder
local bodies: { [number]: Body } = {}
local corpses: { Body } = {}
local spare: { [string]: { Body } } = {}

type Crystal = { Part: BasePart, Home: Vector3, Seed: number, Taker: Player?, TakenAt: number }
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

local function makeBody(kind: string): Body?
	local store = ReplicatedStorage:FindFirstChild("EnemyBodies")
	local template = store and store:FindFirstChild(kind)
	if not template then
		return nil
	end
	local model = template:Clone() :: Model
	local root = model.PrimaryPart :: BasePart
	return {
		Model = model,
		Root = root,
		Hitbox = model:FindFirstChild("Hitbox") :: BasePart,
		Rigged = Animation.Rig(model),
		Kind = kind,
		Lift = ((model:GetAttribute("HipHeight") :: number?) or 1) + root.Size.Y / 2,
		From = Vector3.zero, To = Vector3.zero, FromYaw = 0, ToYaw = 0, At = 0,
		Position = Vector3.zero,
		Fling = nil, DiedAt = 0, Spin = 0,
	}
end

local function spawn(id: number, typeNumber: number, position: Vector3)
	if bodies[id] then
		return
	end
	local kind = WaveConfig.Order[typeNumber]
	local pool = spare[kind]
	local body = if pool and #pool > 0 then table.remove(pool) else makeBody(kind)
	if not body then
		return
	end
	body.From, body.To, body.Position = position, position, position
	body.FromYaw, body.ToYaw = 0, 0
	body.At = os.clock()
	body.Fling = nil
	body.Rigged.OneShot = nil
	body.Rigged.Speed = 0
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

--[[ Alight, frozen, both or neither. ]]
local function showStatus(body: Body, bits: number)
	local burning = bit32.band(bits, ElementConfig.Burning) ~= 0
	local frozen = bit32.band(bits, ElementConfig.Frozen) ~= 0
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

local function die(id: number)
	local body = bodies[id]
	if not body then
		return
	end
	bodies[id] = nil
	showStatus(body, 0)
	-- Stops soaking up bullets meant for the living.
	body.Hitbox.CanQuery = false

	local camera = Workspace.CurrentCamera
	local away = if camera then body.Position - camera.CFrame.Position else Vector3.zAxis
	away = Vector3.new(away.X, 0, away.Z)
	body.Fling = (if away.Magnitude > 1 then away.Unit else Vector3.zAxis) * (14 + math.random() * 12)
		+ Vector3.new(0, 20 + math.random() * 12, 0)
	body.Spin = (math.random() - 0.5) * 8
	body.DiedAt = os.clock()
	table.insert(corpses, body)
end

local function flash(body: Body)
	local highlight = flashes[nextFlash]
	nextFlash = nextFlash % #flashes + 1
	highlight.Adornee = body.Model
	highlight.Enabled = true
	highlight:SetAttribute("Until", os.clock() + 0.07)
end

local function moved(id: number, x: number, y: number, z: number, yaw: number)
	local body = bodies[id]
	if not body then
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
	crystal.Part.Size = (crystal.Part:GetAttribute("FullSize") :: Vector3) * look.Size
	crystal.Part.CFrame = CFrame.new(crystal.Home)
	crystal.Part.Parent = Workspace
end

local function takeCrystal(id: number, userId: number)
	local crystal = crystals[id]
	if not crystal then
		return
	end
	crystals[id] = nil
	crystal.Taker = Players:GetPlayerByUserId(userId)
	crystal.TakenAt = os.clock()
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
		-- Far away, every other frame is plenty.
		if distance < 130 or (body.Rigged.Slot + frame) % 2 == 0 then
			body.Root.CFrame = CFrame.new(body.Position + Vector3.new(0, body.Lift, 0)) * CFrame.Angles(0, yaw, 0)
		end
		Animation.Pose(body.Rigged, distance, dt)
	end

	for i = #corpses, 1, -1 do
		local body = corpses[i]
		local age = now - body.DiedAt
		if age > CORPSE_SECONDS then
			table.remove(corpses, i)
			body.Model.Parent = nil
			body.Root.CFrame = STORAGE
			spare[body.Kind] = spare[body.Kind] or {}
			table.insert(spare[body.Kind], body)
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
		end
	end

	-- Collected crystals fly to whoever took them.
	for i = #taken, 1, -1 do
		local crystal = taken[i]
		local t = (now - crystal.TakenAt) / 0.28
		local character = crystal.Taker and crystal.Taker.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if t >= 1 or not root then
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
	Every enemy a straight line passes through, nearest first, as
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
	table.sort(found, function(a, b)
		return a.Distance < b.Distance
	end)
	return found
end

--[[ Middles of the few enemies closest to a line of sight, closest first. ]]
function HordeController.Near(origin: Vector3, look: Vector3, range: number, degrees: number, count: number): { Vector3 }
	local widest = math.cos(math.rad(degrees))
	local found = {}
	for _, body in pairs(bodies) do
		local centre = body.Position + Vector3.new(0, body.Hitbox.Size.Y / 2, 0)
		local away = centre - origin
		local distance = away.Magnitude
		local along = if distance > 0.1 then away:Dot(look) / distance else -1
		if distance <= range and along >= widest then
			table.insert(found, { Pos = centre, Along = along })
		end
	end
	table.sort(found, function(a, b)
		return a.Along > b.Along
	end)
	local list = {}
	for i = 1, math.min(#found, count) do
		list[i] = found[i].Pos
	end
	return list
end

--[[ The middle of a living enemy, or nil. ]]
function HordeController.CentreOf(id: number): Vector3?
	local body = bodies[id]
	return if body then body.Position + Vector3.new(0, body.Hitbox.Size.Y / 2, 0) else nil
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
			elseif op == Op.Hurt then
				if bodies[id] then
					flash(bodies[id])
					Animation.Flinch(bodies[id].Rigged)
				end
			elseif op == Op.Status then
				if bodies[id] then
					showStatus(bodies[id], a)
				end
			elseif op == Op.Drop then
				dropCrystal(id, a, Vector3.new(list[i + 3], list[i + 4], list[i + 5]))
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
end

return HordeController
