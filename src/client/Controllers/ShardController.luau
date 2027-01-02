--!strict
--[[
	ShardController — what bursts out of an enemy as it dies: low-poly shards in its own
	colours, and the same embers and smoke for every kind. Every number is in KillConfig.

	All of it is kept and reused. Dozens can die in a second.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local KillConfig = require(ReplicatedStorage:WaitForChild("Config").KillConfig)
local Quality = require(ReplicatedStorage:WaitForChild("Modules").Quality)

local ShardController = {}

local STORAGE = CFrame.new(0, -450, 0)
-- Past this many, the oldest are taken for the new ones.
local MOST, PUFFS = 140, 14
local SINK = 0.25 -- seconds at the end in which one goes into the ground
local GRAVITY = 95

type Shard = { Part: BasePart, At: Vector3, Going: Vector3, Turn: CFrame, Spin: Vector3, Floor: number, Age: number }
type Puff = { At: Attachment, Embers: ParticleEmitter, Smoke: ParticleEmitter, Size: number }

local flying: { Shard } = {}
local spare: { BasePart } = {}
local puffs: { Puff } = {}
local nextPuff = 1
local folder: Folder

local function make(i: number): BasePart
	local part: BasePart
	if i % 2 == 0 then
		part = Instance.new("WedgePart")
	else
		part = Instance.new("Part")
	end
	part.Name = "Shard"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Material = Enum.Material.SmoothPlastic
	part.CFrame = STORAGE
	part.Parent = folder
	return part
end

local function emitter(at: Attachment, name: string, texture: string): ParticleEmitter
	local one = Instance.new("ParticleEmitter")
	one.Name, one.Texture = name, "rbxasset://textures/particles/" .. texture
	one.Enabled = false
	one.SpreadAngle = Vector2.new(180, 180)
	one.Rotation = NumberRange.new(0, 360)
	one.Parent = at
	return one
end

local function makePuff(holder: BasePart): Puff
	local at = Instance.new("Attachment")
	at.Parent = holder
	local smoke = emitter(at, "Smoke", "smoke_main.dds")
	smoke.Color = ColorSequence.new(Color3.fromRGB(58, 48, 50))
	smoke.Transparency = NumberSequence.new(0.35, 1)
	smoke.Lifetime = NumberRange.new(0.35, 0.65)
	smoke.Speed = NumberRange.new(4, 9)
	smoke.Drag = 4
	local embers = emitter(at, "Embers", "sparkles_main.dds")
	embers.Color = ColorSequence.new(Color3.fromRGB(255, 214, 150), KillConfig.Ember)
	embers.Transparency = NumberSequence.new(0, 1)
	embers.Lifetime = NumberRange.new(0.25, 0.55)
	embers.Speed = NumberRange.new(14, 30)
	embers.Drag = 5
	embers.LightEmission = 1
	return { At = at, Embers = embers, Smoke = smoke, Size = 0 }
end

--[[ `at` is its middle and `floor` the height of the ground there. `away` is which way it
     is thrown, `size` how big it is next to a goblin. ]]
function ShardController.Burst(at: Vector3, floor: number, away: Vector3, size: number, big: boolean, one: Color3, other: Color3)
	local camera = Workspace.CurrentCamera
	local distance = if camera then (at - camera.CFrame.Position).Magnitude else 0
	if distance > KillConfig.Far or #puffs == 0 then
		return
	end
	local share = (if distance > KillConfig.Near then 0.5 else 1) * Quality.Now.Bits

	local puff = puffs[nextPuff]
	nextPuff = nextPuff % #puffs + 1
	puff.At.WorldPosition = at
	if puff.Size ~= size then
		puff.Size = size
		puff.Smoke.Size = NumberSequence.new(1.3 * size, 3.6 * size)
		puff.Embers.Size = NumberSequence.new(0.55 * size, 0)
	end
	puff.Smoke:Emit(math.ceil(5 * share))
	puff.Embers:Emit(math.ceil((if big then 26 else 12) * share))

	for i = 1, math.ceil((if big then KillConfig.Shards.Big else KillConfig.Shards.Kill) * share) do
		local part = table.remove(spare)
		if not part then
			part = (table.remove(flying, 1) :: Shard).Part
		end
		local wide = (0.3 + math.random() * 0.45) * size
		part.Size = Vector3.new(wide, wide * (0.5 + math.random() * 0.5), wide * (0.8 + math.random() * 0.9))
		part.Color = if i % 3 == 0 then other else one
		local out = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
		table.insert(flying, {
			Part = part,
			At = at + out * 1.6 * size,
			Going = (out * 24 + away * (8 + math.random() * 14) + Vector3.new(0, 12 + math.random() * 16, 0)) * math.sqrt(size),
			Turn = CFrame.Angles(math.random() * 6, math.random() * 6, 0),
			Spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 26,
			Floor = floor + wide * 0.3,
			Age = math.random() * 0.25,
		})
	end
end

local function step(dt: number)
	if #flying == 0 then
		return
	end
	dt = math.min(dt, 0.1)
	local parts, places = {}, {}
	for i = #flying, 1, -1 do
		local shard = flying[i]
		shard.Age += dt
		if shard.Age >= KillConfig.ShardSeconds then
			table.remove(flying, i)
			table.insert(spare, shard.Part)
			table.insert(parts, shard.Part)
			table.insert(places, STORAGE)
			continue
		end
		shard.Going -= Vector3.new(0, GRAVITY * dt, 0)
		local at = shard.At + shard.Going * dt
		if at.Y < shard.Floor and shard.Going.Y < 0 then
			at = Vector3.new(at.X, shard.Floor, at.Z)
			shard.Going = Vector3.new(shard.Going.X * 0.45, -shard.Going.Y * 0.3, shard.Going.Z * 0.45)
			shard.Spin *= 0.4
		end
		shard.At = at
		shard.Turn *= CFrame.Angles(shard.Spin.X * dt, shard.Spin.Y * dt, shard.Spin.Z * dt)
		local sunk = math.max(shard.Age - (KillConfig.ShardSeconds - SINK), 0) / SINK
		table.insert(parts, shard.Part)
		table.insert(places, CFrame.new(at - Vector3.new(0, sunk * sunk * shard.Part.Size.Magnitude, 0)) * shard.Turn)
	end
	Workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
end

local started = false

function ShardController.Start()
	if started then
		return
	end
	started = true
	folder = Instance.new("Folder")
	folder.Name = "Shards"
	folder.Parent = Workspace
	for i = 1, MOST do
		spare[i] = make(i)
	end
	local holder = make(1)
	holder.Name, holder.Transparency = "Puffs", 1
	holder.CFrame = CFrame.identity
	for i = 1, PUFFS do
		puffs[i] = makePuff(holder)
	end
	RunService.RenderStepped:Connect(step)
end

return ShardController
