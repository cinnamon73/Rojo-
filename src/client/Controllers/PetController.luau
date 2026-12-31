--!strict
--[[
	PetController — everyone's pets: following, fighting, and what they throw.

	Which pets are out is the Pets attribute on each Player. PetService decides what they
	do and says so on the FXEvent bus as "Pet"; things fly here for exactly as long as the
	server waits before doing the damage. It also says who each pet is after, and the way
	there is found here: see stepBody. A pet is only ever on your screen: it has no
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
local RunPhase = require(Modules.RunPhase)
local ShopConfig = require(ReplicatedStorage:WaitForChild("Config").ShopConfig)
local VFX = require(Modules.VFX)

local CosmeticController = require(script.Parent.CosmeticController)
local HordeController = require(script.Parent.HordeController)

local PetController = {}

local player = Players.LocalPlayer

-- Where they go, from their owner. Yours run ahead of you, one to each side, where you
-- can see them past your guns; other people's keep to their heels.
local AHEAD = { Vector3.new(-9.5, 0, -12), Vector3.new(9.5, 0, -12), Vector3.new(0, 0, -17) }
local BESIDE = { Vector3.new(-4.5, 0, 2.5), Vector3.new(4.5, 0, 2.5), Vector3.new(0, 0, 5.5) }
-- On the island they walk in a line at your back, out of your way.
local BEHIND = { Vector3.new(-1.2, 0, 6.5), Vector3.new(1.2, 0, 11), Vector3.new(-1.2, 0, 15.5) }
local GLANCE = 1.5 -- seconds you can look round at them before they move behind you again
local LOST = 1100 -- further from its place than this, it is simply put there
local HOVER = 3.4 -- how high a flying one keeps
local SEEN = 1200
local ACT_SECONDS = 0.55
-- Ways to try when something solid is ahead, the side that worked last time first.
local STEER_RIGHT = { 0, 0.6, 1.2, -0.6, -1.2, 1.8, -1.8 }
local STEER_LEFT = { 0, -0.6, -1.2, 0.6, 1.2, -1.8, 1.8 }

type Piece = { Part: BasePart, Rest: CFrame, Turn: Vector3, Name: string }
type Dart = { From: Vector3, To: Vector3, Id: number?, At: number, Seconds: number, High: number, Blow: string? }
type Body = {
	Id: string, Owner: Player, Slot: number, Pet: PetConfig.Pet, Model: Model, Pieces: { Piece }, Scale: number,
	Position: Vector3, Ground: number, LookAt: number, Yaw: number, Speed: number, Step: number, Seed: number,
	ActAt: number, Face: Vector3?, FaceUntil: number, Dart: Dart?,
	Enemy: number?, Friend: number?, Seen: Vector3?, SeenHalf: number, Around: number,
	Spot: Vector3?, -- a crystal
	Roam: Vector3, RoamAt: number, Hop: boolean, Velocity: Vector3, Rise: number, Bank: number, LastLook: Vector3,
	Steer: number, SteerAt: number, LastTurn: number, Trail: Trail?, Streak: { any }?, WhirlAt: number, WhirlFor: number,
	Health: number, Dead: boolean, FellAt: number, Bar: BillboardGui?, Fill: Frame?, -- see "Hurt, dead and back"
}

local bodies: { Body } = {}
local pieces: { BasePart }, places: { CFrame } = {}, {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

--========================================================================
-- Posing, which the hatchery and the pet window use too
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
	elseif string.sub(name, 1, 3) == "Fan" then
		-- One of nine tails, each a beat behind the one before. They spread when it fires.
		local place = (tonumber(string.sub(name, 4)) or 5) - 5
		return CFrame.Angles(math.sin(now * 1.7 + place * 0.8) * 0.09 + go * 0.22, 0, math.sin(now * 1.3 + place * 0.6) * 0.07 - act * place * 0.07)
	elseif name == "Halo" then
		return CFrame.Angles(0, 0, now * (0.5 + act * 4))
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
		elseif id == "Whale" and piece.Name ~= "Body" then
			-- Slow and heavy, up and down, like the real thing.
			local side = if piece.Name == "WingL" then -1 else 1
			turn = if piece.Name == "Tail" then CFrame.Angles(math.sin(now * (1.8 + act * 3)) * 0.2 - 0.05, math.sin(now * 0.9) * 0.08, 0)
				else CFrame.Angles(0, side * math.cos(now * 1.8) * 0.1, side * (math.sin(now * 1.8) * 0.26 + go * 0.12 + act * 0.5))
		elseif id == "Sun" and piece.Name == "Tail" then
			turn = CFrame.Angles(0, 0, now * 0.5 + act * 2) -- its rays
		end
		table.insert(parts, piece.Part)
		table.insert(frames, at * CFrame.new(piece.Turn) * turn * CFrame.new(-piece.Turn) * piece.Rest)
	end
end

--========================================================================
-- Who has which
--========================================================================

local health: (Player, boolean?) -> ()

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

--========================================================================
-- Hurt, dead and back
--========================================================================

local FALL = 0.55 -- seconds it takes to topple over

--[[ A little bar over a pet that is hurt. ]]
local function showBar(body: Body)
	local on = body.Model:FindFirstChild("Body") :: BasePart?
	if not body.Bar and on and body.Health < 1 then
		local bar = Instance.new("BillboardGui")
		bar.Name = "Health"
		bar.Size = UDim2.fromScale(2.6, 0.32)
		bar.StudsOffsetWorldSpace = Vector3.new(0, 2.1 * body.Scale + 0.6, 0)
		bar.MaxDistance = 130
		bar.LightInfluence = 0
		local back = Instance.new("Frame")
		back.Size = UDim2.fromScale(1, 1)
		back.BackgroundColor3 = Color3.fromRGB(18, 15, 24)
		back.BackgroundTransparency = 0.2
		back.BorderSizePixel = 0
		back.Parent = bar
		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.AnchorPoint = Vector2.new(0, 0.5)
		fill.Position = UDim2.fromScale(0.025, 0.5)
		fill.BorderSizePixel = 0
		fill.Parent = back
		bar.Parent = on
		body.Bar, body.Fill = bar, fill
	end
	local bar, fill = body.Bar, body.Fill
	if bar and fill then
		bar.Enabled = body.Health < 1 and not body.Dead
		fill.Size = UDim2.fromScale(0.95 * math.max(body.Health, 0.02), 0.66)
		fill.BackgroundColor3 = Color3.fromRGB(235, 62, 66):Lerp(Color3.fromRGB(120, 226, 96), math.clamp(body.Health * 1.3 - 0.2, 0, 1))
	end
end

local function fall(body: Body)
	body.Enemy, body.Friend, body.Spot, body.Dart, body.Face = nil, nil, nil, nil, nil
	body.FellAt = os.clock()
	local model, at = body.Model, body.Position
	if body.Owner == player then
		VFX.Sound("SkullBreak", model.PrimaryPart :: BasePart, { 0.75, 0.7 })
	end
	task.delay(FALL, function()
		if not body.Dead or not model.Parent then
			return
		end
		at = body.Position
		VFX.Burst(at + Vector3.new(0, 1, 0), body.Pet.Color, 1.2)
		VFX.GroundRing(at + Vector3.new(0, 0.3, 0), body.Pet.Color, 5, 0.5)
		model.Parent = nil
		-- What is left of it goes up.
		local soul = Instance.new("Part")
		soul.Name = "PetSoul"
		soul.Shape = Enum.PartType.Ball
		soul.Size = Vector3.one * 0.7
		soul.Material = Enum.Material.Neon
		soul.Color = body.Pet.Color:Lerp(Color3.new(1, 1, 1), 0.35)
		soul.Anchored, soul.CanCollide, soul.CanQuery, soul.CanTouch, soul.CastShadow = true, false, false, false, false
		soul.Position = at + Vector3.new(0, 1, 0)
		soul.Parent = Workspace
		TweenService:Create(soul, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = at + Vector3.new(0, 11, 0), Size = Vector3.one * 0.15, Transparency = 0.6 }):Play()
		Debris:AddItem(soul, 1.6)
	end)
end

--[[ Drops in beside its owner, as good as new. ]]
local function rise(body: Body)
	local root = rootOf(body.Owner)
	body.FellAt = -10
	body.Velocity, body.Rise = Vector3.zero, 0
	if root then
		local angle = body.Seed * 2
		body.Position = root.Position + Vector3.new(math.cos(angle) * 5, 7, math.sin(angle) * 5)
		body.Ground = root.Position.Y - 3
		VFX.Burst(body.Position, body.Pet.Color, 1.3)
		VFX.GroundRing(Vector3.new(body.Position.X, body.Ground + 0.3, body.Position.Z), body.Pet.Color, 7, 0.7)
	end
	body.Model.Parent = Workspace
	if body.Owner == player then
		VFX.Sound("LevelUp", body.Model.PrimaryPart :: BasePart, { 1.5, 0.6 })
	end
end

--[[ `quiet` for one that has only just been made: no falling over again. ]]
function health(owner: Player, quiet: boolean?)
	local states = PetConfig.ReadHealth(owner:GetAttribute("PetHealth"))
	for _, body in ipairs(bodies) do
		if body.Owner == owner then
			local state = states[body.Slot]
			local dead = state ~= nil and state.Back ~= nil
			body.Health = if state then state.Health else 1
			if dead ~= body.Dead then
				body.Dead = dead
				if quiet then
					body.Model.Parent = if dead then nil else Workspace
				elseif dead then
					fall(body)
				else
					rise(body)
				end
			end
			showBar(body)
		end
	end
end

local function dress(owner: Player)
	drop(owner)
	for slot, out in ipairs(PetConfig.Read(owner:GetAttribute("Pets"))) do
		local pet = PetConfig.Get(out.Id) :: PetConfig.Pet
		-- A little bigger with every level, and glittering at the last.
		local scale = pet.Scale * PetConfig.Bigger * (1 + 0.05 * (out.Level - 1))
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
		-- The trail its owner has bought and put on, or else a wisp of its own colour when it dashes.
		local bought = ShopConfig.Cosmetics[owner:GetAttribute("Trail") or ""]
		local streak: Trail? = nil
		local fancy = if body and bought then CosmeticController.Streak(bought, body, (if bought.Grand then 0.7 else 1.15) * scale, Vector3.zero) else nil
		if body and not fancy then
			local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
			top.Position, bottom.Position = Vector3.new(0, 0.55 * scale, 0), Vector3.new(0, -0.55 * scale, 0)
			top.Parent, bottom.Parent = body, body
			local trail = Instance.new("Trail")
			trail.Attachment0, trail.Attachment1 = top, bottom
			trail.Color = ColorSequence.new(pet.Color)
			trail.LightEmission = 0.7
			trail.Lifetime = 0.22
			trail.Transparency = NumberSequence.new(0.45, 1)
			trail.WidthScale = NumberSequence.new(1, 0)
			trail.FaceCamera = true
			trail.Enabled = false
			trail.Parent = body
			streak = trail
		end
		local root = rootOf(owner)
		model.Parent = Workspace
		table.insert(bodies, {
			Id = out.Id, Owner = owner, Slot = slot, Pet = pet, Model = model, Pieces = list, Scale = scale,
			Position = if root then root.Position else Vector3.zero, Ground = if root then root.Position.Y - 3 else 0,
			LookAt = 0, Yaw = 0, Speed = 0, Step = 0, Seed = slot * 2.7 + owner.UserId % 7, ActAt = -10, Face = nil, FaceUntil = 0, Dart = nil,
			Enemy = nil, Friend = nil, Spot = nil, Seen = nil, SeenHalf = 1, Around = math.random() * 6,
			Roam = Vector3.zero, RoamAt = 0, Hop = false, Velocity = Vector3.zero, Rise = 0, Bank = 0, LastLook = Vector3.zAxis,
			Steer = 0, SteerAt = 0, LastTurn = 1, Trail = streak, Streak = fancy, WhirlAt = -10, WhirlFor = 1,
			Health = 1, Dead = false, FellAt = -10, Bar = nil, Fill = nil,
		})
	end
	health(owner, true)
end

--========================================================================
-- Every frame
--========================================================================

-- Which way each owner on the island was last going, and since when they have been looking back.
local headings: { [Player]: { Way: Vector3, BackAt: number? } } = {}

--[[ The way an owner's line of pets faces. It turns with them as they walk; standing still
     they can turn round for a look at their pets before the line moves. ]]
local function headingOf(owner: Player, look: Vector3, walking: boolean, now: number): Vector3
	local heading = headings[owner]
	if not heading then
		heading = { Way = look, BackAt = nil }
		headings[owner] = heading
	end
	if walking then
		heading.Way, heading.BackAt = look, nil
	elseif heading.Way:Dot(look) > -0.2 then
		heading.BackAt = nil
	else
		local since = heading.BackAt or now
		heading.BackAt = since
		if now - since > GLANCE then
			heading.Way, heading.BackAt = look, nil
		end
	end
	return heading.Way
end

--[[ Where it would like to be with nothing to do. While its owner runs it keeps to its
     place beside them; when they stop it wanders about where they can see it. ]]
local function homeOf(body: Body, root: BasePart, now: number): Vector3
	local look = root.CFrame.LookVector
	local level = CFrame.lookAt(root.Position, root.Position + Vector3.new(look.X, 0, look.Z).Unit)
	local slot = math.min(body.Slot, #AHEAD)
	local mine = body.Owner == player
	local want: Vector3
	local going = root.AssemblyLinearVelocity
	local walking = going.X * going.X + going.Z * going.Z > 36
	if RunPhase.Of(body.Owner) == "Lobby" then
		local way = headingOf(body.Owner, level.LookVector, walking, now)
		want = CFrame.lookAt(root.Position, root.Position + way) * BEHIND[math.min(body.Slot, #BEHIND)]
		body.RoamAt = 0
	elseif walking then
		want = level * (if mine then AHEAD else BESIDE)[slot]
		body.RoamAt = 0
	else
		if now >= body.RoamAt then
			body.RoamAt = now + 1.6 + math.random() * 3
			local angle = if mine then (if slot == 3 then (math.random() - 0.5) * math.rad(36) else (if slot == 1 then 1 else -1) * math.rad(18 + math.random() * 62)) else math.random() * 2 * math.pi
			body.Roam = (level.Rotation * CFrame.Angles(0, angle, 0)).LookVector * (if mine then 9 + math.random() * 10 else 5 + math.random() * 6)
			body.Hop = math.random() < 0.3 -- jumps for joy when it gets there
		end
		want = root.Position + body.Roam
	end
	local wall = Workspace:Raycast(root.Position, want - root.Position, rayParams)
	if wall then
		want = wall.Position - (want - root.Position).Unit * 1.6
	end
	return want
end

--[[ Which way to go round something solid, or straight on if every way is shut. ]]
local function wayRound(body: Body, way: Vector3, now: number): Vector3
	if now >= body.SteerAt then
		body.SteerAt = now + 0.12
		body.Steer = 0
		local from = body.Position + Vector3.new(0, if body.Pet.Flies then 0 else 2.2, 0)
		for _, turn in ipairs(body.LastTurn > 0 and STEER_RIGHT or STEER_LEFT) do
			if not Workspace:Raycast(from, CFrame.Angles(0, turn, 0) * way * 7, rayParams) then
				body.Steer = turn
				if turn ~= 0 then
					body.LastTurn = turn
				end
				break
			end
		end
	end
	return if body.Steer == 0 then way else CFrame.Angles(0, body.Steer, 0) * way
end

local function findGround(body: Body, feet: number, now: number)
	if now < body.LookAt then
		return
	end
	body.LookAt = now + 0.1
	local ignore: { Instance } = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	rayParams.FilterDescendantsInstances = ignore
	-- The ground under it, or where it is going if it is over a hole.
	local from = Vector3.new(body.Position.X, math.max(body.Position.Y - (if body.Pet.Flies then HOVER else 0), feet) + 5, body.Position.Z)
	local hit = Workspace:Raycast(from, Vector3.new(0, -30, 0), rayParams)
	body.Ground = if hit and hit.Position.Y > feet - 14 then hit.Position.Y else feet
end

local function stepBody(body: Body, eye: Vector3, now: number, dt: number)
	if body.Dead then
		local over = (now - body.FellAt) / FALL
		if over < 1 then
			-- Over on its side, round its own feet.
			local tip = over * over * math.rad(95)
			body.Position = Vector3.new(body.Position.X, body.Position.Y + (body.Ground - body.Position.Y) * (1 - math.exp(-dt * 12)), body.Position.Z)
			local at = CFrame.new(body.Position + Vector3.new(0, 0.45 * body.Scale * math.min(over * 2, 1), 0)) * CFrame.Angles(0, body.Yaw, 0) * CFrame.Angles(0, 0, tip)
			PetController.Pose(body.Id, body.Pieces, at, now + body.Seed, body.Step, 0, 0, pieces, places)
		end
		return
	end
	local root = rootOf(body.Owner)
	if not root then
		return
	end
	-- Where to: someone to hit, someone to heal, or home.
	local feet = root.Position.Y - 3
	local want: Vector3
	local quarry: Vector3? = nil
	if body.Enemy then
		local stand, half = HordeController.StandOf(body.Enemy)
		if stand then
			body.Seen, body.SeenHalf = stand, half
		end
		if body.Seen then
			local out = body.SeenHalf + 2.2 * body.Scale
			quarry = body.Seen
			want = body.Seen + Vector3.new(math.cos(body.Around) * out, 0, math.sin(body.Around) * out)
			feet = body.Seen.Y
		end
	elseif body.Friend then
		local friend = Players:GetPlayerByUserId(body.Friend)
		local theirs = friend and rootOf(friend)
		if theirs then
			local level = CFrame.new(theirs.Position) * CFrame.Angles(0, math.atan2(-theirs.CFrame.LookVector.X, -theirs.CFrame.LookVector.Z), 0)
			want = level * Vector3.new(4.5, 0, -6)
			feet = theirs.Position.Y - 3
		end
	end
	if not want and body.Spot then
		want, feet = body.Spot, body.Spot.Y
	end
	local home = want == nil
	if home then
		want = homeOf(body, root, now)
	end
	findGround(body, feet, now)

	local before = body.Position
	local flat = Vector3.new(want.X - before.X, 0, want.Z - before.Z)
	local far = flat.Magnitude
	local flies = body.Pet.Flies
	local high = body.Ground
	if flies then
		high = math.max(body.Ground + HOVER, feet + HOVER * 0.6) + math.sin(now * 1.8 + body.Seed) * 0.4
	end
	local moved: Vector3
	local dart = body.Dart
	local along = 0
	if dart then
		-- In the air, on its way to land on someone.
		local t = math.min((now - dart.At) / dart.Seconds, 1)
		along = t
		local to = dart.To
		if dart.Id then
			local stand, half = HordeController.StandOf(dart.Id)
			local centre = HordeController.CentreOf(dart.Id)
			if stand and centre then
				-- Onto its skin, not into its middle.
				local out = Vector3.new(dart.From.X - centre.X, 0, dart.From.Z - centre.Z)
				out = if out.Magnitude > 0.1 then out.Unit * half * 0.8 else Vector3.zero
				to = Vector3.new(centre.X + out.X, if flies then centre.Y + 0.5 else math.max(centre.Y - 1.5 * body.Scale, stand.Y), centre.Z + out.Z)
				dart.To = to
			end
		end
		moved = dart.From:Lerp(to, t * t * 0.4 + t * 0.6) + Vector3.new(0, dart.High * 4 * t * (1 - t), 0)
		if t >= 1 then
			body.Dart = nil
			-- Bounces off, and comes at them from somewhere else next time.
			local back = Vector3.new(dart.From.X - to.X, 0, dart.From.Z - to.Z)
			body.Velocity = if back.Magnitude > 0.1 then back.Unit * 20 else Vector3.zero
			body.Rise = if flies then 9 else 14
			body.Around += (if math.random() < 0.5 then -1 else 1) * (0.7 + math.random() * 1.1)
		end
	elseif home and far > LOST or math.abs(high - before.Y) > LOST or far > LOST * 2 then
		moved = Vector3.new(want.X, high, want.Z)
		body.Velocity = Vector3.zero
	else
		local quick = if home then math.min(far * 2.6, math.max(65, root.AssemblyLinearVelocity.Magnitude * 1.5)) else math.min(far * 6, (if flies then PetConfig.Fly else PetConfig.Run) * 1.15)
		if home and root.AssemblyLinearVelocity.Magnitude < 6 then
			quick = math.min(quick, 15) -- a trot
		end
		local way = if far > 0.05 then flat / far else Vector3.zero
		if far > 5 then
			way = wayRound(body, way, now)
		end
		body.Velocity += (way * quick - body.Velocity) * (1 - math.exp(-dt * 7))
		moved = before + body.Velocity * dt
		-- Up in a bounce, down by gravity; otherwise it keeps to the ground.
		body.Rise -= dt * 70
		local y = before.Y + body.Rise * dt
		if y <= high or body.Rise < -50 or flies and body.Rise < 0 then
			body.Rise = 0
			y = before.Y + (high - before.Y) * (1 - math.exp(-dt * (if flies then 6 else 14)))
		end
		moved = Vector3.new(moved.X, y, moved.Z)
		if home and body.Hop and far < 1.5 then
			body.Hop = false
			body.Rise = 15
		end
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
	if dart then
		look = dart.To - dart.From
	elseif face and now < body.FaceUntil then
		look = face - moved
	elseif quarry and far < 9 then
		look = quarry - moved
	elseif go > 0.2 then
		look = gone
	elseif home then
		look = body.LastLook
	end
	body.LastLook = look
	local turn = 0
	if look.X * look.X + look.Z * look.Z > 1e-6 then
		turn = (math.atan2(-look.X, -look.Z) - body.Yaw + math.pi) % (2 * math.pi) - math.pi
		body.Yaw += turn * (1 - math.exp(-dt * 12))
	end
	body.Bank += (math.clamp(turn, -1, 1) * go * (if flies then 0.55 else 0.25) - body.Bank) * (1 - math.exp(-dt * 8))
	if body.Streak then
		CosmeticController.Run(body.Streak, dart ~= nil or body.Speed > 3)
	elseif body.Trail then
		body.Trail.Enabled = dart ~= nil or body.Speed > 24
	end

	if (moved - eye).Magnitude > SEEN then
		return
	end
	local since = (now - body.ActAt) / ACT_SECONDS
	local act = if since < 1 then math.sin(math.min(since * 1.35, 1) * math.pi) else 0
	local hop = if flies or dart then 0 else math.abs(math.sin(body.Step)) * 0.55 * go * body.Scale
	local breathe = math.sin(now * 2.4 + body.Seed) * 0.03 * (1 - go)
	local at = CFrame.new(moved + Vector3.new(0, hop + breathe + (if dart then 0 else act * 0.4), 0)) * CFrame.Angles(0, body.Yaw, 0)
		* CFrame.Angles(-go * (if flies then 0.22 else 0.1) - act * 0.18, 0, body.Bank + (if flies then 0 else math.sin(body.Step) * 0.07 * go))
	if dart and dart.Blow then
		-- Head over heels, or rearing up and coming down on them, about its own middle.
		local middle = CFrame.new(0, 1.3 * body.Scale, 0)
		local tip = if dart.Blow == "Spin" then -along * 4 * math.pi
			elseif dart.Blow == "Charge" then -0.25
			elseif dart.Blow == "Shell" then 0
			elseif dart.Blow == "Smash" then math.sin(along * math.pi) * 0.7 - along * 0.5
			elseif dart.Blow == "Swoop" then -math.sin(along * math.pi) * 0.7
			else math.sin(along * math.pi * 1.4) * 0.45
		at *= middle * CFrame.Angles(tip, if dart.Blow == "Shell" then along * 8 * math.pi else 0, 0) * middle:Inverse()
	end
	local whirl = (now - body.WhirlAt) / body.WhirlFor
	if whirl < 1 then
		at *= CFrame.Angles(0, whirl * 6 * math.pi, 0)
	end
	PetController.Pose(body.Id, body.Pieces, at, now + body.Seed, body.Step, go, act, pieces, places)
end

local function step(
dt: number)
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
	showHealed(payload.Healed, body.Pet.Color, from)
end

draw.Bite = function(body, payload)
	body.Dart = { From = body.Position, To = payload.Pos, Id = payload.Id, At = os.clock(), Seconds = payload.Time, High = 1, Blow = "Swoop" }
	task.delay(payload.Time, function()
		VFX.Burst(HordeController.CentreOf(payload.Id) or payload.Pos, body.Pet.Color, 0.8)
		showHealed(payload.Healed, body.Pet.Color, body.Position)
	end)
end

draw.Quills = function(body, payload, from)
	for _, shot in ipairs(payload.Shots) do
		throw(from, shot.Pos, shot.Id, shot.Wait, shot.Time, 0.6, 0.55, body.Pet.Color)
	end
end

--[[ Thorny roots that shoot up out of the ground in a ring, and sink back. ]]
draw.Roots = function(body, payload)
	local bark, green = Color3.fromRGB(96, 66, 46), Color3.fromRGB(86, 150, 72)
	for _, shot in ipairs(payload.Shots) do
		task.delay(shot.Wait, function()
			local radius = payload.Radius
			VFX.GroundRing(shot.Pos + Vector3.new(0, 0.3, 0), body.Pet.Color, radius, 0.6)
			VFX.Burst(shot.Pos + Vector3.new(0, 2, 0), body.Pet.Color, 1.6)
			local turn = math.random() * 6
			for i = 0, 10 do
				local angle = turn + i * 2.4
				local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local tall = 4 + (i * 7 % 5) * 0.9
				local root = Instance.new("WedgePart")
				root.Name = "Root"
				root.Size = Vector3.new(0.7, tall, 1.3)
				root.Color = if i % 3 == 0 then green else bark
				root.Material = Enum.Material.Wood
				root.Anchored = true
				root.CanCollide, root.CanQuery, root.CanTouch, root.CastShadow = false, false, false, false
				local foot = shot.Pos + out * radius * (0.2 + 0.055 * i)
				-- Leaning in over whoever is standing there.
				local up = CFrame.lookAt(foot, foot + out) * CFrame.Angles(math.rad(22), 0, 0)
				root.CFrame = up * CFrame.new(0, -tall * 0.6, 0)
				root.Parent = Workspace
				TweenService:Create(root, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CFrame = up * CFrame.new(0, tall * 0.4, 0) }):Play()
				task.delay(1.1 + i * 0.03, function()
					TweenService:Create(root, TweenInfo.new(0.35), { CFrame = up * CFrame.new(0, -tall * 0.6, 0) }):Play()
				end)
				Debris:AddItem(root, 1.9)
			end
			VFX.Sound("Slam", body.Model.PrimaryPart :: BasePart, { 1.2, 0.5 })
		end)
	end
end

draw.Heal = function(body, payload, from)
	body.Rise = 16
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
	body.Dart = { From = body.Position, To = payload.Pos, Id = nil, At = os.clock(), Seconds = payload.Time, High = 13, Blow = "Smash" }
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

--[[
	Nine Souls. A nine-pointed star of light opens high over a crowd, with its shadow on the
	ground under it. A ghost fox leaps out of each point, goes through someone, and runs
	round the crowd with the others, higher and higher, until the star drops down through
	all of them as a pillar of light.
]]
local SPIRITS = { Color3.fromRGB(40, 190, 255), Color3.fromRGB(255, 184, 44), Color3.fromRGB(172, 60, 255) }
local SKY = 26 -- how high it opens
type Soul = { Model: Model, Pieces: { Piece }, Color: Color3, From: Vector3, At: number, Shot: any, Hit: boolean, Turn: number, Last: Vector3, Look: Vector3, Trail: Trail }

local function light(parent: Instance, size: Vector3, color: Color3, clear: number, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Shape = shape or Enum.PartType.Block
	part.Size, part.Color, part.Transparency, part.Material = size, color, clear, Enum.Material.Neon
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Parent = parent
	return part
end

--[[ A flat ring, or a star with as many points as count if it skips some, in places of its own round the middle. ]]
local function wheel(parent: Instance, radius: number, count: number, skip: number, thick: number, color: Color3, clear: number): { { Part: Part, Rest: CFrame } }
	local list = {}
	for i = 0, count - 1 do
		local a, b = i / count * 2 * math.pi, (i + skip) / count * 2 * math.pi
		local from, to = Vector3.new(math.cos(a), 0, math.sin(a)) * radius, Vector3.new(math.cos(b), 0, math.sin(b)) * radius
		table.insert(list, { Part = light(parent, Vector3.new(thick, thick * 0.5, (to - from).Magnitude + thick * 0.4), color, clear), Rest = CFrame.lookAt((from + to) / 2, to) })
	end
	return list
end

draw.Souls = function(body, payload)
	local middle, radius = payload.Pos, payload.Radius
	local floor = middle + Vector3.new(0, 0.7, 0)
	local began = os.clock()
	local finale = PetConfig.SoulsFinale
	local folder = Instance.new("Folder")
	folder.Name = "NineSouls"
	folder.Parent = Workspace
	Debris:AddItem(folder, finale + 2)
	local root = body.Model.PrimaryPart :: BasePart
	local gold, pale = Color3.fromRGB(255, 176, 36), Color3.fromRGB(255, 226, 150)

	-- What turns: the outer rim, the star in it, and a small ring going the other way.
	local wheels = {
		{ List = wheel(folder, radius, 36, 1, 0.7, gold, 0), Spin = 0.7, High = 1 },
		{ List = wheel(folder, radius * 0.97, 9, 4, 0.45, pale, 0.05), Spin = 0.7, High = 1 },
		{ List = wheel(folder, radius * 0.56, 24, 1, 0.5, SPIRITS[1], 0), Spin = -1.6, High = 1 },
		{ List = wheel(folder, radius * 1.18, 27, 1, 0.3, SPIRITS[3], 0.1), Spin = -0.9, High = 1 },
		{ List = wheel(folder, radius, 30, 1, 0.35, gold, 0.35), Spin = 0.7, High = 0 },
		{ List = wheel(folder, radius * 0.97, 9, 4, 0.25, SPIRITS[1], 0.5), Spin = 0.7, High = 0 },
	}
	VFX.Sound("Cast", root, { 0.55, 1 })
	VFX.GroundRing(floor, gold, radius * 1.2, 0.6)

	local souls: { Soul } = {}
	for i, shot in ipairs(payload.Shots) do
		-- Ghosts of itself, with three tails each and no halo.
		local model, whole = PetController.Copy("Kitsune", 0.95)
		if model then
			local list: { Piece } = {}
			for _, piece in ipairs(whole) do
				if piece.Name == "Halo" or string.match(piece.Name, "^Fan[124689]$") then
					piece.Part:Destroy()
				else
					table.insert(list, piece)
				end
			end
			local color = SPIRITS[(i - 1) % #SPIRITS + 1]
			for _, piece in ipairs(list) do
				piece.Part.Material = Enum.Material.Neon
				piece.Part.Color = color:Lerp(Color3.new(1, 1, 1), 0.1)
				piece.Part.Transparency = 0.15
				piece.Part.CastShadow = false
			end
			local ribs = (model:FindFirstChild("Body") or list[1].Part) :: BasePart
			local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
			top.Position, bottom.Position = Vector3.new(0, 0.75, 0.6), Vector3.new(0, -0.75, 0.6)
			top.Parent, bottom.Parent = ribs, ribs
			local trail = Instance.new("Trail")
			trail.Attachment0, trail.Attachment1 = top, bottom
			trail.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35), color)
			trail.Brightness, trail.LightEmission, trail.LightInfluence = 1.2, 0.25, 0
			trail.Lifetime, trail.FaceCamera = 0.55, true
			trail.Transparency, trail.WidthScale = NumberSequence.new(0.1, 1), NumberSequence.new(1, 0)
			trail.Parent = ribs
			local glow = Instance.new("PointLight")
			glow.Color, glow.Range, glow.Brightness, glow.Shadows = color, 12, 1.2, false
			glow.Parent = ribs
			local turn = i / #payload.Shots * 2 * math.pi
			local from = middle + Vector3.new(math.cos(turn) * radius * 0.9, SKY, math.sin(turn) * radius * 0.9)
			table.insert(souls, { Model = model, Pieces = list, Color = color, From = from, At = shot.Wait, Shot = shot, Hit = false, Turn = turn, Last = from, Look = -Vector3.yAxis, Trail = trail })
		end
	end

	task.spawn(function()
		local movers: { BasePart }, spots: { CFrame } = {}, {}
		while folder.Parent do
			local now = os.clock()
			local t = now - began
			if t >= finale then
				break
			end
			table.clear(movers)
			table.clear(spots)
			if t < 1 and body.Model.Parent then
				body.Face, body.FaceUntil, body.ActAt = middle, now + 0.4, now - 0.15
			end
			-- It opens with a snap, and drops at the very end.
			local open = math.min(t / (PetConfig.SoulsOpen * 0.8), 1)
			open = 1 - (1 - open) ^ 3
			local drop = math.clamp((t - (finale - 0.16)) / 0.16, 0, 1)
			for _, ring in ipairs(wheels) do
				local at = CFrame.new(floor + Vector3.new(0, ring.High * SKY * (1 - drop * drop), 0)) * CFrame.Angles(0, ring.Spin * t * (1 + t * 0.7) + (1 - open) * 3, 0)
				for _, bit in ipairs(ring.List) do
					table.insert(movers, bit.Part)
					table.insert(spots, at * (bit.Rest.Rotation + bit.Rest.Position * open))
				end
			end
			for _, soul in ipairs(souls) do
				local since = t - soul.At
				if since >= 0 then
					if not soul.Model.Parent then
						soul.Model.Parent = folder
						VFX.Sound("Leap", root, { 1.3 + soul.Turn * 0.08, 0.4 })
					end
					local prey = (not soul.Hit and HordeController.CentreOf(soul.Shot.Id)) or soul.Shot.Pos
					local spot: Vector3
					if since < PetConfig.SoulsDive then
						soul.Shot.Pos = prey
						local k = since / PetConfig.SoulsDive
						-- Out and over, then down on them.
						local out = soul.From + Vector3.new(math.cos(soul.Turn), 0.5, math.sin(soul.Turn)) * 9
						spot = soul.From:Lerp(out, k):Lerp(out:Lerp(prey, k), k)
					else
						if not soul.Hit then
							soul.Hit = true
							VFX.Burst(prey, soul.Color, 1.3)
							VFX.GroundRing(Vector3.new(prey.X, floor.Y, prey.Z), soul.Color, 6, 0.4)
							VFX.Sound("Thud", root, { 1.4, 0.35 })
						end
						-- Round and round the crowd, climbing, and into the middle for the end.
						local k = math.clamp((since - PetConfig.SoulsDive) / (finale - soul.At - PetConfig.SoulsDive), 0, 1)
						local angle = soul.Turn + t * 5.5
						local wide = radius * 0.85 * (1 - k ^ 5)
						local lap = middle + Vector3.new(math.cos(angle) * wide, 2.5 + k * k * (SKY - 5), math.sin(angle) * wide)
						spot = prey:Lerp(lap, math.min((since - PetConfig.SoulsDive) / 0.3, 1))
					end
					local step = spot - soul.Last
					if step.Magnitude > 0.05 then
						soul.Look = soul.Look:Lerp(step.Unit, 0.4)
					end
					soul.Last = spot
					local up = if math.abs(soul.Look.Unit.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis
					local at = CFrame.lookAt(spot, spot + soul.Look, up) * CFrame.new(0, -1.5, 0)
					PetController.Pose("Kitsune", soul.Pieces, at, now, now * 22 + soul.Turn, 1, 0, movers, spots)
				end
			end
			Workspace:BulkMoveTo(movers, spots, Enum.BulkMoveMode.FireCFrameChanged)
			RunService.RenderStepped:Wait()
		end
		if not folder.Parent then
			return
		end

		-- Down it comes.
		for _, soul in ipairs(souls) do
			soul.Model:Destroy()
		end
		VFX.Blast(floor, radius, gold)
		VFX.GroundRing(floor, SPIRITS[1], radius * 1.7, 0.7)
		VFX.GroundRing(floor + Vector3.new(0, 0.2, 0), gold, radius * 1.25, 0.5)
		VFX.Sound("Slam", root, { 0.65, 1 })
		VFX.Sound("LevelUp", root, { 0.6, 0.5 })
		for _, ring in ipairs(wheels) do
			for _, bit in ipairs(ring.List) do
				local part = bit.Part
				local away = part.Position - floor
				TweenService:Create(part, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = part.CFrame + Vector3.new(away.X, 0, away.Z) * 0.45, Transparency = 1 }):Play()
			end
		end
		for i, layer in ipairs({ { 0.2, Color3.fromRGB(255, 250, 226), 0.05 }, { 0.42, SPIRITS[1], 0.55 }, { 0.68, gold, 0.75 } }) do
			local tall = 90
			local pillar = light(folder, Vector3.new(tall, 1, 1), layer[2] :: Color3, layer[3] :: number, Enum.PartType.Cylinder)
			pillar.CFrame = CFrame.new(floor + Vector3.new(0, tall / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
			local wide = radius * 2 * (layer[1] :: number)
			TweenService:Create(pillar, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(tall, wide, wide) }):Play()
			task.delay(0.2 + i * 0.05, function()
				TweenService:Create(pillar, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.new(tall, 0.1, 0.1), Transparency = 1 }):Play()
			end)
		end
		local pin = light(folder, Vector3.new(radius, 0.2, radius), gold, 1)
		pin.CFrame = CFrame.new(floor)
		for _, color in ipairs(SPIRITS) do
			local stars = Instance.new("ParticleEmitter")
			stars.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			stars.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4), color)
			stars.LightEmission, stars.LightInfluence, stars.Brightness = 0.5, 0, 1.8
			stars.Lifetime, stars.Speed, stars.Drag = NumberRange.new(0.7, 1.5), NumberRange.new(14, 40), 2.5
			stars.EmissionDirection, stars.SpreadAngle = Enum.NormalId.Top, Vector2.new(38, 38)
			stars.Size = NumberSequence.new(1.3, 0)
			stars.Rotation, stars.RotSpeed = NumberRange.new(0, 360), NumberRange.new(-200, 200)
			stars.Rate = 0
			stars.Parent = pin
			stars:Emit(26)
		end
	end)
end

draw.Bomb = function(body, payload, from)
	for _, shot in ipairs(payload.Shots) do
		throw(from, shot.Pos, nil, shot.Wait, PetConfig.LobSeconds, 10, 1.5, Color3.fromRGB(255, 240, 210))
	end
end

draw.Charge = function(body, payload)
	body.Dart = { From = body.Position, To = payload.Pos, Id = nil, At = os.clock(), Seconds = payload.Time, High = 0, Blow = if body.Pet.Blow == "Spin" then "Shell" else "Charge" }
	VFX.Sound("Leap", body.Model.PrimaryPart :: BasePart, { 1.1, 0.5 })
	-- Dust and a ring at its heels all the way.
	task.spawn(function()
		for i = 1, 6 do
			if not body.Model.Parent then
				return
			end
			local at = Vector3.new(body.Position.X, body.Ground + 0.4, body.Position.Z)
			VFX.Burst(at, body.Pet.Color:Lerp(Color3.fromRGB(200, 180, 150), 0.5), 0.55)
			if i % 2 == 0 then
				VFX.GroundRing(at, body.Pet.Color, 4.5, 0.35)
			end
			task.wait(payload.Time / 6)
		end
	end)
end

draw.Whirl = function(body, payload)
	body.WhirlAt, body.WhirlFor = os.clock(), payload.Time
	for i = 0, 2 do
		task.delay(i * payload.Time / 3, function()
			if body.Model.Parent then
				VFX.GroundRing(Vector3.new(body.Position.X, body.Ground + 0.6 + i * 0.7, body.Position.Z), body.Pet.Color, payload.Radius, 0.3)
				VFX.Sound("Leap", body.Model.PrimaryPart :: BasePart, { 2 + i * 0.2, 0.3 })
			end
		end)
	end
end

draw.Roar = function(body)
	local floor = Vector3.new(body.Position.X, body.Ground + 0.3, body.Position.Z)
	VFX.GroundRing(floor, body.Pet.Color, body.Pet.Range, 0.6)
	VFX.GroundRing(floor, Color3.fromRGB(255, 96, 40), body.Pet.Range * 0.6, 0.45)
	VFX.Sound("Roar", body.Model.PrimaryPart :: BasePart, { 0.9, 1 })
end

--[[ A burst of drops, for as long as the emitter is left on. ]]
local function drops(parent: Instance, look: { [string]: any }): ParticleEmitter
	local spray = Instance.new("ParticleEmitter")
	spray.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	spray.LightEmission = 0.6
	spray.Transparency = NumberSequence.new(0.1, 1)
	for name, value in look do
		(spray :: any)[name] = value
	end
	spray.Parent = parent
	return spray
end

--[[
	A jet of water out of its mouth, like a hose turned up too high: links of water that swell
	and sway on their way out, two strands of bubbles winding round them, and a splash
	wherever it lands. It shoots out, holds and runs dry from the back.
]]
local WATER, FOAM, DEEP = Color3.fromRGB(26, 104, 214), Color3.fromRGB(176, 226, 246), Color3.fromRGB(128, 84, 226)
local BUBBLES, LINKS = 22, 28 -- in each strand; of the jet
local function jet(body, payload)
	local head = body.Model:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "WaterJet"
	local function piece(shape: Enum.PartType, color: Color3, clear: number): BasePart
		local part = ball(1, color) :: Part
		part.Shape = shape
		part.Transparency = clear
		part:ClearAllChildren()
		part.Size = Vector3.one * 0.05
		part.CFrame = head.CFrame
		part.Parent = folder
		return part
	end
	local links = {}
	for i = 1, LINKS do
		links[i] = { Core = piece(Enum.PartType.Cylinder, Color3.fromRGB(84, 172, 232), 0), Sleeve = piece(Enum.PartType.Cylinder, WATER, 0.5) }
	end
	-- Spray coming off it all the way along.
	local sprays = {}
	for i = 2, LINKS, 3 do
		table.insert(sprays, drops(links[i].Core, {
			Color = ColorSequence.new(FOAM, WATER), Rate = 34, Lifetime = NumberRange.new(0.3, 0.6), Speed = NumberRange.new(2, 7), SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, -34, 0), Size = NumberSequence.new(0.8, 0.1),
		}))
	end
	local bubbles = {}
	for i = 1, BUBBLES * 2 do
		bubbles[i] = piece(Enum.PartType.Ball, if i % 2 == 0 then FOAM else DEEP, 0.15)
	end
	local ending = piece(Enum.PartType.Ball, WATER, 1)
	local splash = drops(ending, {
		Color = ColorSequence.new(FOAM, Color3.fromRGB(60, 150, 240)), Rate = 220, Lifetime = NumberRange.new(0.35, 0.7), Speed = NumberRange.new(14, 30), SpreadAngle = Vector2.new(75, 75),
		Acceleration = Vector3.new(0, -60, 0), Size = NumberSequence.new(1.9, 0.3), EmissionDirection = Enum.NormalId.Top,
	})
	local muzzle = drops(piece(Enum.PartType.Ball, WATER, 1), {
		Color = ColorSequence.new(FOAM, DEEP), Rate = 70, Lifetime = NumberRange.new(0.2, 0.4), Speed = NumberRange.new(4, 11), SpreadAngle = Vector2.new(180, 180), Size = NumberSequence.new(0.9, 0),
	})
	folder.Parent = Workspace
	VFX.Sound("SkullCast", body.Model.PrimaryPart :: BasePart, { 1.25, 0.9 })
	VFX.Sound("Splat", ending, { 0.8, 0.7 })
	task.spawn(function()
		local began, rung = os.clock(), 0
		while head.Parent do
			local now = os.clock()
			local t = (now - began) / payload.Time
			if t >= 1 then
				break
			end
			body.Face, body.FaceUntil, body.ActAt = payload.Pos, now + 0.4, now - 0.15
			local from = head.Position
			local gap = payload.Pos - from
			if gap.Magnitude < 1 then
				break
			end
			-- Out past whoever it is after, but not under the ground.
			local along = gap.Unit
			local reach = math.min(gap.Magnitude + 14, body.Pet.Range)
			if along.Y < -0.02 then
				reach = math.min(reach, (gap.Y - 2.5) / along.Y)
			end
			local first, last = reach * math.clamp((t - 0.82) / 0.18, 0, 1), reach * math.min(t / 0.14, 1)
			local long = math.max(last - first, 0.05)
			local frame = CFrame.lookAt(from, from + along)
			local function sway(far: number): Vector3
				local loose = math.min(far / 25, 1) * 0.6
				return (frame * CFrame.new(math.sin(far * 0.2 - t * 26) * loose, math.cos(far * 0.15 - t * 21) * loose, -far)).Position
			end
			for i, link in ipairs(links) do
				local a, b = sway(first + long * (i - 1) / LINKS), sway(first + long * i / LINKS)
				local lying = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0)
				-- Bulges run down it, and it fans out a little at the far end.
				local thick = (1 + 0.22 * math.sin(i * 0.8 - t * 48)) * (0.75 + 0.5 * i / LINKS)
				local size = (b - a).Magnitude
				link.Core.Size, link.Core.CFrame = Vector3.new(size + 0.2, thick, thick), lying
				link.Sleeve.Size, link.Sleeve.CFrame = Vector3.new(size, thick * 1.9, thick * 1.9), lying
			end
			for i, bubble in ipairs(bubbles) do
				local far = ((i // 2) / BUBBLES + t * 2.6) % 1 * reach
				local turn = far * 0.3 - t * 26 + (if i % 2 == 0 then math.pi else 0)
				local size = if far >= first and far <= last then 0.4 + 0.22 * math.sin(i * 2.4) else 0.05
				bubble.Size = Vector3.one * size
				bubble.CFrame = frame * CFrame.new(math.cos(turn) * 1.45, math.sin(turn) * 1.45, -far)
			end
			ending.CFrame = CFrame.new(from + along * last)
			;(muzzle.Parent :: BasePart).CFrame = CFrame.new(from + along * 1.2)
			if t > 0.14 and now - rung > 0.2 then
				rung = now
				VFX.GroundRing(ending.Position, WATER, 6, 0.45)
			end
			RunService.RenderStepped:Wait()
		end
		-- The last drops are left to fall.
		splash.Enabled, muzzle.Enabled = false, false
		for _, spray in ipairs(sprays) do
			spray.Enabled = false
		end
		for _, part in ipairs(folder:GetChildren()) do
			(part :: BasePart).Transparency = 1
		end
		task.wait(0.8)
		folder:Destroy()
	end)
end

--[[
	A pool of night sky opens on the ground, stars and all. The whale comes up out of it four
	times its size, hangs there, and falls flat on everyone. Then the pool closes over it.
]]
draw.Breach = function(body, payload)
	local spot, radius = payload.Pos, payload.Radius
	local rise, crash = PetConfig.BreachRise, PetConfig.BreachCrash
	local root = body.Model.PrimaryPart :: BasePart
	local folder = Instance.new("Folder")
	folder.Name = "Breach"
	folder.Parent = Workspace
	Debris:AddItem(folder, crash + 3)
	local night, blue, pale = Color3.fromRGB(16, 22, 92), Color3.fromRGB(60, 160, 255), Color3.fromRGB(190, 236, 255)
	local floor = spot + Vector3.new(0, 0.35, 0)
	local flat = CFrame.Angles(0, 0, math.rad(90))
	local pool = light(folder, Vector3.new(0.3, 0.1, 0.1), night, 0.05, Enum.PartType.Cylinder)
	local core = light(folder, Vector3.new(0.34, 0.1, 0.1), Color3.fromRGB(38, 40, 170), 0.35, Enum.PartType.Cylinder)
	pool.CFrame, core.CFrame = CFrame.new(floor) * flat, CFrame.new(floor + Vector3.new(0, 0.05, 0)) * flat
	local rims = {
		{ List = wheel(folder, radius * 0.95, 30, 1, 0.5, pale, 0), Spin = 1.2 },
		{ List = wheel(folder, radius * 0.7, 14, 5, 0.22, blue, 0.35), Spin = -0.8 },
	}
	local pin = light(folder, Vector3.new(radius, 0.2, radius), blue, 1)
	pin.CFrame = CFrame.new(floor)
	local stars = drops(pin, {
		Color = ColorSequence.new(Color3.fromRGB(255, 244, 190), pale), Rate = 60, Lifetime = NumberRange.new(0.5, 1), Speed = NumberRange.new(3, 9), EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(12, 12), Size = NumberSequence.new(0.9, 0), RotSpeed = NumberRange.new(-120, 120),
	})
	local function splash(count: number, hard: number)
		local water = drops(pin, {
			Color = ColorSequence.new(pale, Color3.fromRGB(40, 120, 240)), Rate = 0, Lifetime = NumberRange.new(0.6, 1.2), Speed = NumberRange.new(hard * 0.45, hard), EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(42, 42), Acceleration = Vector3.new(0, -70, 0), Size = NumberSequence.new(2.4, 0.3),
		})
		water:Emit(count)
	end

	local model, whole = PetController.Copy("Whale", radius * 0.23)
	local ahead = Vector3.new(spot.X - body.Position.X, 0, spot.Z - body.Position.Z)
	ahead = if ahead.Magnitude > 1 then ahead.Unit else Vector3.xAxis
	if model then
		for _, piece in ipairs(whole) do
			piece.Part.CastShadow = false
		end
		local glow = Instance.new("PointLight")
		glow.Color, glow.Range, glow.Brightness, glow.Shadows = blue, 26, 0.35, false
		glow.Parent = whole[1].Part
	end
	VFX.Sound("Cast", root, { 0.6, 0.9 })
	VFX.GroundRing(floor, blue, radius * 1.1, 0.5)

	task.spawn(function()
		local began = os.clock()
		local movers: { BasePart }, spots: { CFrame } = {}, {}
		local out, down = false, false
		local under, top = -radius * 1.5, radius * 0.75
		local closed = crash + 0.75
		while folder.Parent do
			local now = os.clock()
			local t = now - began
			if t >= closed then
				break
			end
			if t < 0.8 and body.Model.Parent then
				body.Face, body.FaceUntil, body.ActAt = spot, now + 0.4, now - 0.15
			end
			table.clear(movers)
			table.clear(spots)
			local open = 1 - (1 - math.min(t / 0.35, 1)) ^ 3
			open *= 1 - math.clamp((t - crash - 0.35) / 0.4, 0, 1) ^ 2
			pool.Size = Vector3.new(0.3, math.max(radius * 1.9 * open, 0.05), math.max(radius * 1.9 * open, 0.05))
			core.Size = Vector3.new(0.34, math.max(radius * 1.15 * open, 0.05), math.max(radius * 1.15 * open, 0.05))
			for _, rim in ipairs(rims) do
				local at = CFrame.new(floor + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, rim.Spin * t, 0)
				for _, bit in ipairs(rim.List) do
					table.insert(movers, bit.Part)
					table.insert(spots, at * (bit.Rest.Rotation + bit.Rest.Position * open))
				end
			end
			if model and t > rise - 0.3 then
				if not model.Parent then
					model.Parent = folder
				end
				-- Fast out of the water, slow at the top, fast down again.
				local high, pitch, along
				local peak = rise + (crash - rise) * 0.55
				if t < peak then
					local k = (t - rise + 0.3) / (peak - rise + 0.3)
					high = under + (top - under) * (1 - (1 - k) ^ 2.2)
					pitch = 82 - 60 * k ^ 3
					along = -0.3 + 0.3 * k
				elseif t < crash then
					local k = (t - peak) / (crash - peak)
					high = top - (top + radius * 0.12) * k ^ 2.2
					pitch = 22 - 34 * k
					along = 0.12 * k
				else
					local k = math.clamp((t - crash) / 0.6, 0, 1)
					high = -radius * 0.12 - radius * 1.5 * k ^ 1.6
					pitch, along = -12 - 14 * k, 0.12
				end
				local at = CFrame.lookAt(spot, spot + ahead) * CFrame.new(0, high, -along * radius) * CFrame.Angles(math.rad(pitch), 0, math.sin(t * 3) * 0.12)
				PetController.Pose("Whale", whole, at, now * 3, 0, 0, if t < crash then 0.8 else 0, movers, spots)
			end
			if not out and t >= rise then
				out = true
				splash(70, 62)
				VFX.GroundRing(floor, pale, radius * 1.25, 0.5)
				VFX.Burst(floor + Vector3.new(0, 3, 0), blue, 3)
				VFX.Sound("Splat", pin, { 0.55, 1 })
				VFX.Sound("Roar", pin, { 1.5, 0.5 })
			elseif not down and t >= crash then
				down = true
				stars.Enabled = false
				splash(130, 80)
				VFX.Blast(floor, radius * 0.9, blue)
				VFX.GroundRing(floor, pale, radius * 1.7, 0.7)
				VFX.GroundRing(floor + Vector3.new(0, 0.2, 0), blue, radius * 1.2, 0.5)
				VFX.Sound("Slam", pin, { 0.6, 1 })
				VFX.Sound("Splat", pin, { 0.45, 1 })
			end
			Workspace:BulkMoveTo(movers, spots, Enum.BulkMoveMode.FireCFrameChanged)
			RunService.RenderStepped:Wait()
		end
		if model then
			model:Destroy()
		end
		pool:Destroy()
		core:Destroy()
		for _, rim in ipairs(rims) do
			for _, bit in ipairs(rim.List) do
				bit.Part:Destroy()
			end
		end
	end)
end

draw.Beam = function(body, payload)
	if body.Pet.Water then
		jet(body, payload)
		return
	end
	local face = body.Model:FindFirstChild("Body") :: BasePart?
	local core, glow = ball(1, Color3.fromRGB(255, 246, 205)), ball(1, body.Pet.Color)
	for _, part in ipairs({ core, glow }) do
		(part :: Part).Shape = Enum.PartType.Cylinder
		part:ClearAllChildren()
		part.Parent = Workspace
	end
	glow.Transparency = 0.55
	VFX.Sound("Zap", body.Model.PrimaryPart :: BasePart, { 0.8, 0.8 })
	task.spawn(function()
		local began = os.clock()
		while face and face.Parent do
			local t = (os.clock() - began) / payload.Time
			if t >= 1 then
				break
			end
			body.Face, body.FaceUntil, body.ActAt = payload.Pos, os.clock() + 0.4, os.clock() - 0.15
			local from = face.Position
			local along = (payload.Pos - from).Unit
			local long = body.Pet.Range
			local wide = math.min(t * 8, (1 - t) * 5, 1) * (1 + 0.15 * math.sin(began + t * 60))
			local at = CFrame.lookAt(from, from + along) * CFrame.new(0, 0, -long / 2) * CFrame.Angles(0, math.rad(90), 0)
			core.Size, core.CFrame = Vector3.new(long, 0.9 * wide, 0.9 * wide), at
			glow.Size, glow.CFrame = Vector3.new(long, 2.6 * wide, 2.6 * wide), at
			RunService.RenderStepped:Wait()
		end
		core:Destroy()
		glow:Destroy()
	end)
end

--[[ Jumps on someone. How it looks goes by its Blow. ]]
local function strike(body: Body, id: number, pos: Vector3)
	local blow = body.Pet.Blow or "Pounce"
	local color = body.Pet.Color
	body.Dart = {
		From = body.Position, To = pos, Id = id, At = os.clock(), Seconds = PetConfig.StrikeSeconds,
		High = if blow == "Smash" then 4 elseif blow == "Pounce" then 2.2 elseif blow == "Spin" then 1.4 else -0.6, Blow = blow,
	}
	task.delay(PetConfig.StrikeSeconds, function()
		if not body.Model.Parent then
			return
		end
		local at = HordeController.CentreOf(id) or pos
		VFX.Burst(at, color, if blow == "Smash" then 1 else 0.7)
		if blow == "Smash" then
			VFX.GroundRing(Vector3.new(body.Position.X, body.Ground + 0.3, body.Position.Z), color, 5, 0.35)
		end
		if body.Owner == player then
			VFX.Sound(if blow == "Smash" then "Slam" else "Thud", body.Model.PrimaryPart :: BasePart, { if blow == "Smash" then 1.6 else 1.25, 0.22 })
		end
	end)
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
		if body.Owner.UserId == payload.UserId and body.Id == payload.Pet and not body.Dead then
			local now = os.clock()
			if payload.Goal or payload.Strike then
				if payload.Id ~= body.Enemy then
					body.Enemy, body.Seen = payload.Id, nil
					local stand = payload.Id and HordeController.StandOf(payload.Id)
					if stand then
						body.Around = math.atan2(body.Position.Z - stand.Z, body.Position.X - stand.X)
					end
				end
				body.Friend, body.Spot = payload.Friend, payload.Spot
				if payload.Goal then
					return
				end
			end
			body.ActAt = now
			if payload.Strike then
				strike(body, payload.Id, payload.Pos)
				return
			end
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
		owner:GetAttributeChangedSignal("Trail"):Connect(function()
			dress(owner)
		end)
		owner:GetAttributeChangedSignal("PetHealth"):Connect(function()
			health(owner)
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
		Players.PlayerRemoving:Connect(function(owner)
			drop(owner)
			headings[owner] = nil
		end)
	end)
	;(Remotes.Get("FXEvent") :: RemoteEvent).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and payload.Kind == "Pet" then
			onPet(payload)
		end
	end)
	HordeController.SetPetNear(function(userId, spot)
		local best, nearest = nil, math.huge
		for _, body in ipairs(bodies) do
			local away = (body.Position - spot).Magnitude
			if body.Owner.UserId == userId and away < nearest then
				best, nearest = body.Model:FindFirstChild("Body") :: BasePart?, away
			end
		end
		return best
	end)
	RunService.RenderStepped:Connect(function(dt)
		step(dt)
		stepShots()
	end)
end

return PetController
