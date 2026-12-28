--!strict
--[[
	PetController — everyone's pets: following, fighting, and what they throw.

	Which pets are out is the Pets attribute on each Player. PetService decides what they
	do and says so on the FXEvent bus as "Pet"; things fly here for exactly as long as the
	server waits before doing the damage. A pet is only ever on your screen: it has no
	collisions, and bullets pass through it.

	A model is ReplicatedStorage.PetModels.<Id>: a Root, and one part for each piece that
	moves by itself. Its Turn attribute is the point it turns about.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local Debris = game:GetService("Debris")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local PetConfig = require(ReplicatedStorage:WaitForChild("Config").PetConfig)
local Remotes = require(Modules.Remotes)
local VFX = require(Modules.VFX)

local HordeController = require(script.Parent.HordeController)

local PetController = {}

local player = Players.LocalPlayer

-- Where they go, from their owner. Yours run ahead of you, one to each side, where you
-- can see them past your guns; other people's keep to their heels.
local AHEAD = { Vector3.new(-9.5, 0, -12), Vector3.new(9.5, 0, -12) }
local BESIDE = { Vector3.new(-4.5, 0, 2.5), Vector3.new(4.5, 0, 2.5) }
local LOST = 70 -- further from its place than this, it is simply put there
local HOVER = 3.4 -- how high a flying one keeps
local SEEN = 260
local ACT_SECONDS = 0.55

type Piece = { Part: BasePart, Rest: CFrame, Turn: Vector3, Name: string }
type Dart = { From: Vector3, To: Vector3, Id: number?, At: number, Seconds: number, High: number, Back: boolean }
type Body = {
	Id: string, Owner: Player, Slot: number, Pet: PetConfig.Pet, Model: Model, Pieces: { Piece }, Scale: number,
	Position: Vector3, Ground: number, LookAt: number, Yaw: number, Speed: number, Step: number, Seed: number,
	ActAt: number, Face: Vector3?, FaceUntil: number, Dart: Dart?,
}

local bodies: { Body } = {}
local pieces: { BasePart }, places: { CFrame } = {}, {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

--========================================================================
-- Posing, which the hatchery's window uses too
--========================================================================

--[[ A copy of a pet or an egg, and its pieces. ]]
function PetController.Copy(id: string, scale: number): (Model?, { Piece })
	local store = ReplicatedStorage:FindFirstChild("PetModels")
	local template = store and store:FindFirstChild(id)
	if not template then
		return nil, {}
	end
	local model = template:Clone() :: Model
	model:ScaleTo(scale)
	local root = model.PrimaryPart :: BasePart
	local list = {}
	for _, item in ipairs(model:GetChildren()) do
		if item:IsA("BasePart") and item ~= root then
			table.insert(list, {
				Part = item, Rest = root.CFrame:ToObjectSpace(item.CFrame), Name = item.Name,
				Turn = ((item:GetAttribute("Turn") :: Vector3?) or Vector3.zero) * scale,
			})
		end
	end
	return model, list
end

--[[ Which way a piece is turned just now. `step` is how far it has walked, `go` 0 to 1 how
     fast, and `act` 0 to 1 how deep it is in doing its thing. ]]
local function turned(name: string, now: number, step: number, go: number, act: number, flies: boolean): CFrame
	local side = if string.sub(name, -1) == "L" then -1 else 1
	if string.sub(name, 1, 4) == "Wing" then
		local beat = if flies then math.sin(now * (9 + go * 5 + act * 9)) * 0.55 - 0.05 else math.sin(now * 2.2) * 0.07 - go * 0.25 - act * 0.9
		return CFrame.Angles(0, if flies then side * math.cos(now * 9) * 0.12 else 0, side * -beat)
	elseif string.sub(name, 1, 3) == "Arm" then
		return CFrame.Angles(math.sin(step + (if side > 0 then math.pi else 0)) * 0.7 * go + act * 2.1, 0, side * (0.06 * math.sin(now * 2) + act * 0.35))
	elseif string.sub(name, 1, 3) == "Leg" then
		if flies then
			return CFrame.Angles(-0.35 - go * 0.5 + math.sin(now * 3 + side) * 0.08, 0, 0)
		end
		-- Four legs go in pairs, corner to corner.
		local pair = if #name == 5 and string.sub(name, 4, 4) == "B" then -side else side
		return CFrame.Angles(math.sin(step + (if pair > 0 then 0 else math.pi)) * 0.85 * go, 0, 0)
	elseif name == "Head" then
		return CFrame.Angles(math.sin(now * 1.7) * 0.05 - act * 0.35 + math.sin(step * 2) * 0.05 * go, math.sin(now * 0.8) * 0.12 * (1 - go), math.sin(now * 1.1) * 0.05)
	elseif name == "Tail" then
		return CFrame.Angles(math.sin(now * 2.3) * 0.08, math.sin(now * (3 + go * 6)) * 0.28, 0)
	elseif name == "Jaw" then
		return CFrame.Angles(-math.max(act * 0.5, math.max(math.sin(now * 0.9) - 0.85, 0) * 2), 0, 0)
	end
	return CFrame.identity
end

--[[ Puts every piece where it belongs, round `at`, which is the ground under its feet. ]]
function PetController.Pose(id: string, list: { Piece }, at: CFrame, now: number, step: number, go: number, act: number, parts: { BasePart }, frames: { CFrame })
	local pet = PetConfig.Get(id)
	local flies = pet ~= nil and pet.Flies == true
	for _, piece in ipairs(list) do
		local turn = turned(piece.Name, now, step, go, act, flies)
		if id == "Moon" and piece.Name == "Tail" then
			turn = CFrame.Angles(0.25, now * 0.9, 0) -- its own little moons
		end
		table.insert(parts, piece.Part)
		table.insert(frames, at * CFrame.new(piece.Turn) * turn * CFrame.new(-piece.Turn) * piece.Rest)
	end
end

--========================================================================
-- Who has which
--========================================================================

local function drop(owner: Player)
	for i = #bodies, 1, -1 do
		if bodies[i].Owner == owner then
			bodies[i].Model:Destroy()
			table.remove(bodies, i)
		end
	end
end

local function rootOf(owner: Player): BasePart?
	local character = owner.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function dress(owner: Player)
	drop(owner)
	for slot, out in ipairs(PetConfig.Read(owner:GetAttribute("Pets"))) do
		local pet = PetConfig.Get(out.Id) :: PetConfig.Pet
		-- A little bigger with every level, and glittering at the last.
		local scale = pet.Scale * (1 + 0.05 * (out.Level - 1))
		local model, list = PetController.Copy(out.Id, scale)
		if not model then
			continue
		end
		model.Name = "Pet_" .. out.Id
		local body = model:FindFirstChild("Body") :: BasePart?
		if body and out.Level >= PetConfig.MaxLevel then
			local glitter = Instance.new("ParticleEmitter")
			glitter.Color = ColorSequence.new(PetConfig.RarityColor[pet.Rarity])
			glitter.LightEmission = 1
			glitter.Lifetime = NumberRange.new(0.5, 1)
			glitter.Rate = 9
			glitter.Speed = NumberRange.new(0.5, 1.6)
			glitter.SpreadAngle = Vector2.new(180, 180)
			glitter.Size = NumberSequence.new(0.28, 0)
			glitter.Parent = body
		end
		if body and owner == player then
			local light = Instance.new("PointLight")
			light.Color = pet.Color
			light.Range = 9
			light.Brightness = 0.25
			light.Shadows = false
			light.Parent = body
		end
		local root = rootOf(owner)
		model.Parent = Workspace
		table.insert(bodies, {
			Id = out.Id, Owner = owner, Slot = slot, Pet = pet, Model = model, Pieces = list, Scale = scale,
			Position = if root then root.Position else Vector3.zero, Ground = if root then root.Position.Y - 3 else 0,
			LookAt = 0, Yaw = 0, Speed = 0, Step = 0, Seed = slot * 2.7 + owner.UserId % 7, ActAt = -10, Face = nil, FaceUntil = 0, Dart = nil,
		})
	end
end

--========================================================================
-- Every frame
--========================================================================

--[[ Where it would like to be: its place, unless there is a wall in the way. ]]
local function placeOf(body: Body, root: BasePart, now: number): Vector3
	local look = root.CFrame.LookVector
	local level = CFrame.lookAt(root.Position, root.Position + Vector3.new(look.X, 0, look.Z).Unit)
	local slot = math.min(body.Slot, 2)
	local want = level * (if body.Owner == player then AHEAD else BESIDE)[slot]
	if now >= body.LookAt then
		body.LookAt = now + 0.12
		local ignore: { Instance } = {}
		for _, other in ipairs(Players:GetPlayers()) do
			if other.Character then
				table.insert(ignore, other.Character)
			end
		end
		rayParams.FilterDescendantsInstances = ignore
		-- The ground under where it is, or its owner's own if it is over a hole.
		local feet = root.Position.Y - 3
		local from = Vector3.new(body.Position.X, math.max(body.Position.Y, feet) + 5, body.Position.Z)
		local hit = Workspace:Raycast(from, Vector3.new(0, -30, 0), rayParams)
		body.Ground = if hit and hit.Position.Y > feet - 14 then hit.Position.Y else feet
	end
	local wall = Workspace:Raycast(root.Position, want - root.Position, rayParams)
	if wall then
		want = wall.Position - (want - root.Position).Unit * 1.6
	end
	return want
end

local function stepBody(body: Body, eye: Vector3, now: number, dt: number)
	local root = rootOf(body.Owner)
	if not root then
		return
	end
	local want = placeOf(body, root, now)
	local before = body.Position
	local flat = Vector3.new(want.X - before.X, 0, want.Z - before.Z)
	local high = body.Ground + (if body.Pet.Flies then HOVER + math.sin(now * 1.8 + body.Seed) * 0.4 else 0)
	if body.Pet.Flies then
		high = math.max(high, root.Position.Y - 3 + HOVER * 0.6)
	end
	local moved: Vector3
	local dart = body.Dart
	if dart then
		-- Off to hit someone, and back again by the usual way.
		local t = (now - dart.At) / dart.Seconds
		local to = (dart.Id and HordeController.CentreOf(dart.Id)) or dart.To
		if t >= 1 then
			body.Dart = if dart.Back then { From = to, To = want + Vector3.new(0, high - want.Y, 0), Id = nil, At = now, Seconds = 0.35, High = 2, Back = false } else nil
			t = 1
		end
		moved = dart.From:Lerp(to, t) + Vector3.new(0, dart.High * 4 * t * (1 - t), 0)
	elseif flat.Magnitude > LOST or math.abs(high - before.Y) > LOST then
		moved = Vector3.new(want.X, high, want.Z)
	else
		-- Quicker the further behind it is, so it neither jitters nor gets lost.
		local go = 1 - math.exp(-dt * (3.5 + flat.Magnitude * 0.12))
		moved = before + flat * go
		moved = Vector3.new(moved.X, before.Y + (high - before.Y) * (1 - math.exp(-dt * 10)), moved.Z)
	end
	body.Position = moved
	local gone = Vector3.new(moved.X - before.X, 0, moved.Z - before.Z)
	local speed = if dt > 0 then gone.Magnitude / dt else 0
	body.Speed += (math.min(speed, 60) - body.Speed) * (1 - math.exp(-dt * 10))
	local go = math.clamp(body.Speed / 14, 0, 1)
	body.Step += dt * (6 + body.Speed * 0.35) * (if go > 0.08 then 1 else 0)

	-- Looks at who it is hitting, or where it is going, or where you look.
	local look = root.CFrame.LookVector
	local face = body.Face
	if face and now < body.FaceUntil then
		look = face - moved
	elseif go > 0.35 then
		look = gone
	end
	if look.X * look.X + look.Z * look.Z > 1e-6 then
		local turn = (math.atan2(-look.X, -look.Z) - body.Yaw + math.pi) % (2 * math.pi) - math.pi
		body.Yaw += turn * (1 - math.exp(-dt * 11))
	end

	if (moved - eye).Magnitude > SEEN then
		return
	end
	local since = (now - body.ActAt) / ACT_SECONDS
	local act = if since < 1 then math.sin(math.min(since * 1.35, 1) * math.pi) else 0
	local hop = if body.Pet.Flies then 0 else math.abs(math.sin(body.Step)) * 0.55 * go * body.Scale
	local breathe = math.sin(now * 2.4 + body.Seed) * 0.03 * (1 - go)
	local at = CFrame.new(moved + Vector3.new(0, hop + breathe + act * 0.4, 0)) * CFrame.Angles(0, body.Yaw, 0)
		* CFrame.Angles(-go * (if body.Pet.Flies then 0.22 else 0.1) - act * 0.18, 0, if body.Pet.Flies then 0 else math.sin(body.Step) * 0.07 * go)
	PetController.Pose(body.Id, body.Pieces, at, now + body.Seed, body.Step, go, act, pieces, places)
end

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	table.clear(pieces)
	table.clear(places)
	local now = os.clock()
	for _, body in ipairs(bodies) do
		stepBody(body, camera.CFrame.Position, now, dt)
	end
	if #pieces > 0 then
		Workspace:BulkMoveTo(pieces, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

--========================================================================
-- What they throw
--========================================================================

type Shot = { Part: BasePart, From: Vector3, To: Vector3, Id: number?, At: number, Seconds: number, High: number }
local shots: { Shot } = {}

local function ball(size: number, color: Color3): BasePart
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * size
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	local trail = Instance.new("ParticleEmitter")
	trail.Color = ColorSequence.new(color)
	trail.LightEmission = 0.8
	trail.Lifetime = NumberRange.new(0.2, 0.4)
	trail.Rate = 60
	trail.Speed = NumberRange.new(0, 1.5)
	trail.SpreadAngle = Vector2.new(180, 180)
	trail.Size = NumberSequence.new(size * 0.8, 0)
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Parent = part
	return part
end

local function throw(from: Vector3, to: Vector3, id: number?, wait: number, seconds: number, high: number, size: number, color: Color3)
	table.insert(shots, { Part = ball(size, color), From = from, To = to, Id = id, At = os.clock() + wait, Seconds = seconds, High = high })
end

local function stepShots()
	local now = os.clock()
	for i = #shots, 1, -1 do
		local shot = shots[i]
		local t = (now - shot.At) / shot.Seconds
		if t >= 1 then
			table.remove(shots, i)
			shot.Part:Destroy()
		elseif t >= 0 then
			shot.To = (shot.Id and HordeController.CentreOf(shot.Id)) or shot.To
			shot.Part.Position = shot.From:Lerp(shot.To, t) + Vector3.new(0, shot.High * 4 * t * (1 - t), 0)
			if not shot.Part.Parent then
				shot.Part.Parent = Workspace
			end
		end
	end
end

--[[ Sparkles rising off someone who has just been healed. ]]
local function sparkle(root: BasePart, color: Color3, count: number)
	local puff = Instance.new("ParticleEmitter")
	puff.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	puff.Color = ColorSequence.new(color)
	puff.LightEmission = 0.8
	puff.Lifetime = NumberRange.new(0.6, 1.1)
	puff.Speed = NumberRange.new(2, 5)
	puff.EmissionDirection = Enum.NormalId.Top
	puff.SpreadAngle = Vector2.new(50, 50)
	puff.Size = NumberSequence.new(0.8, 0)
	puff.Rate = 0
	puff.Parent = root
	puff:Emit(count)
	Debris:AddItem(puff, 1.4)
end

local function showHealed(ids: any, color: Color3, from: Vector3?)
	for _, id in ipairs(ids or {}) do
		local friend = Players:GetPlayerByUserId(id)
		local root = friend and rootOf(friend)
		if root then
			sparkle(root, color, 14)
			if from then
				throw(from, root.Position, nil, 0, 0.35, 2, 0.5, color)
			end
		end
	end
end

local draw: { [string]: (Body, any, Vector3) -> () } = {}

draw.Bolt = function(body, payload, from)
	throw(from, payload.Pos, payload.Id, 0, payload.Time, 1.5, if body.Pet.Radius then 1.4 else 1, body.Pet.Color)
	showHealed(payload.Healed, body.Pet.Color, nil)
end

draw.Bite = function(body, payload)
	body.Dart = { From = body.Position, To = payload.Pos, Id = payload.Id, At = os.clock(), Seconds = payload.Time, High = 1, Back = true }
	task.delay(payload.Time, function()
		VFX.Burst(HordeController.CentreOf(payload.Id) or payload.Pos, body.Pet.Color, 0.8)
	end)
end

draw.Heal = function(body, payload, from)
	VFX.GroundRing(Vector3.new(from.X, body.Ground + 0.2, from.Z), body.Pet.Color, 9, 0.7)
	showHealed(payload.Healed, body.Pet.Color, from)
end

draw.Zap = function(body, payload, from)
	local points = { from }
	for _, point in ipairs(payload.Points) do
		table.insert(points, point)
	end
	VFX.Arc(points, body.Pet.Color)
end

draw.Goo = function(body, payload, from)
	throw(from, payload.Pos, nil, 0, payload.Time, 9, 1.8, body.Pet.Color)
	task.delay(payload.Time, function()
		-- One big pool with smaller ones round its edge, then paler bubbles on top.
		local radius = payload.Radius
		local dark = body.Pet.Color:Lerp(Color3.fromRGB(20, 90, 40), 0.45)
		local turn = math.random() * 6
		for i = 0, 13 do
			local angle = turn + i * 0.897
			local far, wide, color = 0, radius * 1.5, dark
			if i > 7 then
				far, wide, color = radius * (0.1 + 0.11 * (i - 8)), radius * (0.12 + 0.05 * (i % 3)), body.Pet.Color
			elseif i > 0 then
				far, wide = radius * 0.7, radius * (0.42 + 0.09 * (i % 3))
			end
			local pool = Instance.new("Part")
			pool.Name = "Goo"
			pool.Shape = Enum.PartType.Cylinder
			pool.Size = Vector3.new(0.3, 0.5, 0.5)
			pool.CFrame = CFrame.new(payload.Pos + Vector3.new(math.cos(angle) * far, 0.1 + i * 0.012, math.sin(angle) * far)) * CFrame.Angles(0, 0, math.rad(90))
			pool.Color = color
			pool.Material = Enum.Material.SmoothPlastic
			pool.Anchored = true
			pool.CanCollide, pool.CanQuery, pool.CanTouch, pool.CastShadow = false, false, false, false
			pool.Parent = Workspace
			TweenService:Create(pool, TweenInfo.new(0.3 + i * 0.02, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = Vector3.new(0.3, wide, wide) }):Play()
			if i == 0 then
				VFX.Sound("Splat", pool)
			end
			task.delay(payload.Seconds - 0.4, function()
				TweenService:Create(pool, TweenInfo.new(0.4), { Size = Vector3.new(0.3, 0.3, 0.3) }):Play()
			end)
			Debris:AddItem(pool, payload.Seconds)
		end
		VFX.Burst(payload.Pos, body.Pet.Color, 1.6)
	end)
end

draw.Freeze = function(body, payload, from)
	VFX.GroundRing(Vector3.new(from.X, body.Ground + 0.2, from.Z), body.Pet.Color, 7, 0.4)
	throw(from, payload.Pos, nil, 0, payload.Time, 2, 2.2, body.Pet.Color)
	task.delay(payload.Time, function()
		VFX.Blast(payload.Pos, payload.Radius, body.Pet.Color)
	end)
	VFX.Sound("Roar", body.Model.PrimaryPart :: BasePart, { 1.3, 0.7 })
end

draw.Slam = function(body, payload)
	body.Dart = { From = body.Position, To = payload.Pos, Id = nil, At = os.clock(), Seconds = payload.Time, High = 13, Back = true }
	task.delay(payload.Time, function()
		VFX.GroundRing(payload.Pos + Vector3.new(0, 0.3, 0), body.Pet.Color, payload.Radius, 0.6)
		VFX.Sound("Slam", body.Model.PrimaryPart :: BasePart, { 0.9, 0.7 })
	end)
end

draw.Breath = function(body, payload)
	local mouth = body.Model:FindFirstChild("Head") :: BasePart?
	task.spawn(function()
		local ends = os.clock() + payload.Time
		while os.clock() < ends and mouth and mouth.Parent do
			local to = HordeController.CentreOf(payload.Id) or payload.Pos
			body.Face, body.FaceUntil, body.ActAt = to, os.clock() + 0.4, os.clock() - 0.15
			VFX.Shot("Flame", mouth.Position, to, body.Pet.Color)
			task.wait(0.05)
		end
	end)
end

draw.Meteor = function(body, payload)
	for _, shot in ipairs(payload.Shots) do
		throw(shot.Pos + Vector3.new(-26, 80, -34), shot.Pos, nil, shot.Wait, PetConfig.MeteorSeconds, 0, 3.4, body.Pet.Color)
	end
	VFX.GroundRing(body.Position, body.Pet.Color, 5, 0.5)
end

local function saved(body: Body)
	local root = rootOf(body.Owner)
	if root then
		VFX.Blast(root.Position, 16, body.Pet.Color)
		VFX.GroundRing(root.Position - Vector3.new(0, 2.6, 0), body.Pet.Color, 24, 1)
		sparkle(root, body.Pet.Color, 50)
		VFX.Sound("LevelUp", root, { 0.7, 1 })
	end
end

local function onPet(payload: any)
	for _, body in ipairs(bodies) do
		if body.Owner.UserId == payload.UserId and body.Id == payload.Pet then
			local now = os.clock()
			body.ActAt = now
			if payload.Saved then
				saved(body)
				return
			end
			local target = payload.Pos or payload.Points and payload.Points[1] or payload.Shots and payload.Shots[1].Pos
			if target then
				body.Face, body.FaceUntil = target, now + 0.8
			end
			local act = draw[body.Pet.Act]
			if act then
				local head = (body.Model:FindFirstChild("Head") or body.Model:FindFirstChild("Body")) :: BasePart
				act(body, payload, head.Position)
			end
			if body.Owner == player and (body.Pet.Act == "Bolt" or body.Pet.Act == "Zap") then
				VFX.Sound(if body.Pet.Act == "Zap" then "Zap" else "Cast", body.Model.PrimaryPart :: BasePart)
			end
			return
		end
	end
end

local started = false

function PetController.Start(_client: any)
	if started then
		return
	end
	started = true
	local function watch(owner: Player)
		owner:GetAttributeChangedSignal("Pets"):Connect(function()
			dress(owner)
		end)
		dress(owner)
	end
	task.spawn(function()
		if not game:IsLoaded() then
			game.Loaded:Wait() -- or a pet could be copied with pieces missing
		end
		ReplicatedStorage:WaitForChild("PetModels", 30)
		Players.PlayerAdded:Connect(watch)
		for _, owner in ipairs(Players:GetPlayers()) do
			watch(owner)
		end
		Players.PlayerRemoving:Connect(drop)
	end)
	;(Remotes.Get("FXEvent") :: RemoteEvent).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and payload.Kind == "Pet" then
			onPet(payload)
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		step(dt)
		stepShots()
	end)
end

return PetController
