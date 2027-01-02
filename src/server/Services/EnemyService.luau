--!strict
--[[
	EnemyService — the horde: where every enemy is, what it is doing, its health.

	ENEMIES ARE NOT INSTANCES HERE. A Humanoid each would cap a wave at a few
	dozen. Each enemy is a small table moved by plain arithmetic ten times a
	second, and Modules/EnemyNet streams the result. HordeController on each
	client draws and animates the bodies.

	Each enemy is doing one of four things:
	  March    along one of WaveConfig.Routes, in its own lane of the street
	  Siege    at the gate, hitting the ward
	  Chase    after a player who came close
	  Return   walking back to the road after losing one

	One that lives in a lair (see LairService) has nothing to do with the road: it is on
	Guard at its post, chases whoever comes inside the ring, and walks back.

	Damage is applied here and nowhere else. CombatService decides how much.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local RunPhase = require(Modules.RunPhase)
local Config = ReplicatedStorage:WaitForChild("Config")

local EnemyAnimation = require(Modules.EnemyAnimation)
local BoonConfig = require(Config.BoonConfig)
local EnemyConfig = require(Config.EnemyConfig)
local PetConfig = require(ReplicatedStorage.Config.PetConfig)
local EnemyNet = require(Modules.EnemyNet)
local Logger = require(Modules.Logger)
local Remotes = require(Modules.Remotes)
local Signal = require(Modules.Signal)
local WaveConfig = require(Config.WaveConfig)

local BossBrain = require(script.Parent.BossBrain)
local BossKit = require(script.Parent.BossKit)
local CatapultBrain = require(script.Parent.CatapultBrain)
local HurtService = require(script.Parent.HurtService)
local SpellBrain = require(script.Parent.SpellBrain)

local log = Logger.new("EnemyService")
local random = Random.new()

local EnemyService = {}

--[[ Fires (player, definition, position, kind, elite) for a kill with a killer. ]]
EnemyService.EnemyKilled = Signal.new()

--[[ A leap in progress. Phase is one of EnemyNet.Leap, and lasts Seconds from At. ]]
export type Leap = {
	Phase: number, At: number, Seconds: number, Target: Player,
	From: Vector3, To: Vector3, Hit: boolean,
	Health: number, -- what it had as it crouched
}

export type Enemy = {
	Id: number,
	Kind: string,
	TypeNumber: number,
	Definition: EnemyConfig.EnemyDefinition,
	X: number, Y: number, Z: number, -- Y is the ground under its feet
	Yaw: number,
	Speed: number,
	Radius: number,
	Aggro: number,
	Health: number,
	MaxHealth: number,
	Damage: number,
	State: string,
	Road: Road, -- which way it is taking to the castle
	Stand: number, -- how far from the end of the road it stops to attack the gate
	Stood: boolean?,
	S: number, -- distance along it
	Lane: number, -- -1 to 1 across the road
	Target: Player?,
	ChaseUntil: number,
	IgnoreUntil: number,
	ThinkAt: number,
	NextSwingAt: number,
	LandAt: number?, -- when the swing in progress connects
	LandOn: Player?, -- who it is aimed at; nil means the ward
	Leap: Leap?, -- see "Leaping"
	NextLeapAt: number,
	Aim: Vector3?, -- where a shot will go, following the target until it locks
	Fired: number, -- shots gone from the burst in progress
	DamageBy: { [Player]: number },
	-- See ElementService.
	Burn: number, BurnBy: Player?, NextBurnAt: number,
	FrostUntil: number, FrostBy: Player?, Slow: number, Status: number,
	SolidUntil: number?,
	Stunned: boolean?, StunnableAt: number?, -- held still by shock and not by ice
	ShockedUntil: number?, HexedUntil: number?, -- see PerkService
	Haste: number, Elite: WaveConfig.Elite?, -- see WaveConfig
	Boss: BossBrain.State?, -- see BossBrain
	Floor: number?, -- its health stops here until its boss's brain says so
	Open: number?, -- how many times the usual damage it takes just now
	Group: any?, -- what it shares with the others a boss burst into
	Master: Enemy?, -- the boss it is a hand of. When that goes, so does it
	Hand: BossBrain.State?, Side: number?,
	Flying: boolean?, -- its height is its own business
	Leaps: number?, -- how many leaps it has finished
	Magic: SpellBrain.State?, -- see SpellBrain
	Machine: CatapultBrain.State?, -- see CatapultBrain
	Thrown: Thrown?, -- see "Thrown"
	Owner: Enemy?, -- the warlock who raised it. When they go, so does it
	Options: SpawnOptions,
	Side: number, Back: number, -- of one of several bosses: its place across the road, and how far behind the front row it stands
	Lair: Lair?, Post: Vector3?, -- where it lives, and where it stands in there
	Prize: Vector3?, Stubborn: boolean?, -- what a raider is here for, and whether it can be drawn off
	Way: number?, WayAt: number?, -- the turn it is taking round something, and when to look again
}

-- S is how far along the main road; the start of any of them, if not said. Something climbing out of
-- the ground has an Owner, and comes up At a place instead.
-- One with a Lair comes At its post. If the lair has a Raid, it is no lair but something in
-- the town being raided: they walk to their Post, hit their Prize, and Raid hears of each blow.
export type Lair = { Id: string, Centre: Vector3, Radius: number, Leash: number, Raid: ((enemy: any) -> ())? }
export type SpawnOptions = { Health: number, Damage: number, Speed: number, S: number?, Owner: Enemy?, At: Vector3?, Lair: Lair?,
	Post: Vector3?, Prize: Vector3?, Stubborn: boolean?, Aggro: number?,
	Haste: number?, Elite: string?,
	Boss: { Nth: number, Of: number, Lane: number, Back: number, Kinds: { string }? }?, -- one of several: which, of how many, and its place on the road
	InAir: boolean? } -- At is not on the ground
-- Someone a catapult has thrown, from when they leave it until they are back on their feet.
type Thrown = { At: number, Seconds: number, From: Vector3, To: CatapultBrain.Landing, Height: number, Down: boolean }

local enemies: { [number]: Enemy } = {}
local alive = 0 -- on the road; a lair's own do not count
local nextId = 0
local events: { number } = {}
local siegeHandler: ((number) -> ())? = nil
-- One hit a player cannot take again this soon, or a crowd kills in one frame.
local HIT_GRACE = 0.3
local safeUntil: { [Player]: number } = {}
-- Whose hit that was. The rest of its own burst still counts.
local safeFrom: { [Player]: number } = {}

-- Lobbed shots still in the air, and the pools they leave.
type Ball = { Id: number, At: number, Seen: number, LandAt: number, From: Vector3, Position: Vector3, Damage: number, Reach: number, Lob: EnemyConfig.Lob }
type Pool = { Position: Vector3, Until: number, Pool: EnemyConfig.Pool }
local balls: { Ball } = {}
local pools: { Pool } = {}
local MAX_POOLS = 24

-- Haunted skulls hunting someone, or on their way to the ward. They take their
-- numbers from the enemies', so a bullet or a move can name either.
type Skull = {
	Id: number, X: number, Y: number, Z: number, Yaw: number,
	Direction: Vector3, Target: Player?, Goal: Vector3?, -- Goal is the ward
	Damage: number, Reach: number, EndsAt: number, Chase: EnemyConfig.Chase,
	Style: number, -- how it looks: the type number of whoever threw it
}
local skulls: { [number]: Skull } = {}

--========================================================================
-- The road
--========================================================================

type RoadPoint = { P: Vector2, Along: Vector2, Side: Vector2, Y: number, Left: number, Right: number }

local STEP = 4
type Road = { Points: { RoadPoint }, Length: number, Entry: WaveConfig.Route }
-- One for each of WaveConfig.Routes. The first is the main street.
local roads: { Road } = {}

local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Exclude
worldParams.RespectCanCollide = true

local function ignoreCharacters()
	local list: { Instance } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	worldParams.FilterDescendantsInstances = list
end

local function groundBelow(x: number, y: number, z: number): number?
	local hit = Workspace:Raycast(Vector3.new(x, y + 6, z), Vector3.new(0, -40, 0), worldParams)
	return if hit then hit.Position.Y else nil
end

-- From the middle of a character to the ground, and a little over.
local STANDING = 6

--[[ Is someone standing here off the ground? ]]
function EnemyService.InAir(position: Vector3): boolean
	return Workspace:Raycast(position, Vector3.new(0, -STANDING, 0), worldParams) == nil
end

--[[ How far the street stays open and level to one side of a point. ]]
local function openWidth(p: Vector2, y: number, side: Vector2, least: number): number
	local limit = WaveConfig.RoadHalfWidthMax
	local from = Vector3.new(p.X, y + 3, p.Y)
	local wall = Workspace:Raycast(from, Vector3.new(side.X, 0, side.Y) * (limit + 2), worldParams)
	local open = if wall then math.min(limit, (wall.Position - from).Magnitude - 2) else limit

	-- Stop at a ledge or a kerb too tall to walk up.
	local lastY = y
	for out = 2, open, 2 do
		local ground = groundBelow(p.X + side.X * out, lastY, p.Y + side.Y * out)
		if not ground or math.abs(ground - lastY) > 1.8 then
			open = out - 2
			break
		end
		lastY = ground
	end
	return math.clamp(open, least, limit)
end

local function surveyRoad(entry: WaveConfig.Route): Road
	local road: { RoadPoint } = {}
	local route = entry.Points
	local points: { Vector2 } = {}
	for i = 1, #route - 1 do
		local span = route[i + 1] - route[i]
		local count = math.max(1, math.round(span.Magnitude / STEP))
		for k = 0, count - 1 do
			table.insert(points, route[i] + span * (k / count))
		end
	end
	table.insert(points, route[#route])

	-- Round the corners off, so nobody turns on the spot.
	for _ = 1, if entry.Exact then 1 else 3 do
		local copy = table.clone(points)
		for i = 2, #points - 1 do
			points[i] = copy[i] * 0.5 + (copy[i - 1] + copy[i + 1]) * 0.25
		end
	end

	local least = if entry.Exact then WaveConfig.StairHalfWidth else WaveConfig.RoadHalfWidthMin
	local y = 24
	for i, p in ipairs(points) do
		local along = (points[math.min(i + 1, #points)] - points[math.max(i - 1, 1)]).Unit
		local side = Vector2.new(-along.Y, along.X)
		y = groundBelow(p.X, y, p.Y) or y
		table.insert(road, {
			P = p, Along = along, Side = side, Y = y,
			Left = openWidth(p, y, -side, least), Right = openWidth(p, y, side, least),
		})
	end

	-- Narrow early and widen late, so a crowd funnels into a gap smoothly.
	for _, key in ipairs({ "Left", "Right" }) do
		local raw = {}
		for i, point in ipairs(road) do
			raw[i] = (point :: any)[key]
		end
		for i, point in ipairs(road) do
			local least = raw[i]
			for k = math.max(i - 1, 1), math.min(i + 2, #road) do
				least = math.min(least, raw[k])
			end
			(point :: any)[key] = least
		end
	end
	return { Points = road, Length = (#road - 1) * STEP, Entry = entry }
end

local function wontTake(road: Road, kind: string): boolean
	return road.Entry.Never ~= nil and table.find(road.Entry.Never, kind) ~= nil
end

--[[ A way to the castle at random. ]]
local function pickRoad(kind: string): Road
	local open: { Road } = {}
	local total = 0
	for _, road in ipairs(roads) do
		if not wontTake(road, kind) then
			table.insert(open, road)
			total += road.Entry.Weight
		end
	end
	local roll = random:NextNumber() * total
	for _, road in ipairs(open) do
		roll -= road.Entry.Weight
		if roll <= 0 then
			return road
		end
	end
	return roads[1]
end

local function roadAt(way: Road, s: number): (RoadPoint, RoadPoint, number)
	local road = way.Points
	local at = math.clamp(s / STEP, 0, #road - 1)
	local index = math.min(math.floor(at), #road - 2)
	return road[index + 1], road[index + 2], at - index
end

--[[ Centre, sideways direction and lane offset at a distance along the road. ]]
local function lanePoint(road: Road, s: number, lane: number): (number, number)
	local a, b, t = roadAt(road, s)
	local p = a.P:Lerp(b.P, t)
	local side = a.Side:Lerp(b.Side, t)
	local width = if lane < 0 then a.Left + (b.Left - a.Left) * t else a.Right + (b.Right - a.Right) * t
	return p.X + side.X * width * lane, p.Y + side.Y * width * lane
end

--========================================================================
-- Ground height, remembered per patch so 150 enemies do not mean 150 rays
--========================================================================

local CELL = 2.5
local heights: { [number]: number } = {}

local function heightAt(x: number, y: number, z: number): number
	local key = math.floor(x / CELL + 0.5) * 8192 + math.floor(z / CELL + 0.5)
	local known = heights[key]
	-- A very different height is another storey: do not trust the memory.
	if known and math.abs(known - y) < 5 then
		return known
	end
	local ground = groundBelow(x, y, z) or y
	heights[key] = ground
	return ground
end

--========================================================================
-- Spawning, damage, death
--========================================================================

local function freeId(): number
	repeat
		nextId = nextId % 65535 + 1
	until not enemies[nextId] and not skulls[nextId]
	return nextId
end

function EnemyService.Spawn(kind: string, options: SpawnOptions): Enemy?
	local definition = EnemyConfig.Get(kind)
	local entry = WaveConfig.Enemies[kind]
	local typeNumber = table.find(WaveConfig.Order, kind)
	if not definition or not entry or not typeNumber then
		return nil
	end

	local isBoss = definition.Boss ~= nil
	local middle = isBoss or definition.Thrower ~= nil -- up the middle of the main road, whatever happens
	local s = options.S or random:NextNumber(0, 10)
	local lane = if middle then (if options.Boss then options.Boss.Lane else 0) else random:NextNumber(-1, 1)
	local owner = options.Owner
	local road = if owner then owner.Road elseif middle or options.S or options.Lair then roads[1] else pickRoad(kind)
	local x, z = lanePoint(road, s, lane)
	local y = (roadAt(road, s)).Y
	if options.At then
		x, y, z = options.At.X, options.At.Y, options.At.Z
	end
	local lair = options.Lair
	local elite = if options.Elite then WaveConfig.Elites[options.Elite] else nil
	local health = math.max(1, math.floor(definition.Health * options.Health * (if elite then elite.Health else 1) + 0.5))
	local enemy: Enemy = {
		Id = freeId(), Kind = kind, TypeNumber = typeNumber, Definition = definition,
		X = x, Y = if options.InAir then y else heightAt(x, y, z), Z = z, Yaw = if owner then owner.Yaw elseif lair then math.atan2(lair.Centre.X - x, lair.Centre.Z - z) else 0,
		-- A little variety, or a wave marches like one block.
		Speed = if isBoss then definition.WalkSpeed
			else definition.WalkSpeed * options.Speed * (if elite then elite.Speed else 1) * random:NextNumber(0.88, 1.12),
		Haste = (options.Haste or 1) * (if elite then elite.Haste else 1), Elite = elite,
		Radius = entry.Radius, Aggro = options.Aggro or (if lair then lair.Radius else entry.Aggro),
		Health = health, MaxHealth = health, Damage = definition.Damage * options.Damage * (if elite then elite.Damage else 1),
		State = if lair then "Guard" else "March", Road = road, S = s, Lane = lane,
		Stand = random:NextNumber(0, if definition.Ranged then WaveConfig.StandBack else WaveConfig.StandBackMelee),
		Target = nil, ChaseUntil = 0, IgnoreUntil = 0, ThinkAt = os.clock() + random:NextNumber(0, 0.5),
		NextSwingAt = 0, LandAt = nil, LandOn = nil, Leap = nil, NextLeapAt = 0, Aim = nil, Fired = 0, DamageBy = {},
		Burn = 0, BurnBy = nil, NextBurnAt = 0, FrostUntil = 0, FrostBy = nil, Slow = 0, Status = if elite then elite.Bit else 0,
		Boss = if isBoss then BossBrain.New() else nil, Options = options,
		Side = if isBoss and options.Boss then options.Boss.Lane else 0, Back = if isBoss and options.Boss then options.Boss.Back else 0,
		Magic = if definition.Spells or owner then SpellBrain.New(if owner then "Rise" else nil, os.clock()) else nil,
		Owner = owner, Lair = lair, Post = if lair then options.Post or Vector3.new(x, y, z) else nil,
		Prize = options.Prize, Stubborn = options.Stubborn,
	}
	if owner then
		-- Up and after whoever its master is after.
		enemy.State = if owner.Target then "Chase" else "Return"
		enemy.Target = owner.Target
		enemy.ChaseUntil = os.clock() + WaveConfig.ChaseSeconds
		enemy.ThinkAt = os.clock() + 2
	end
	if definition.Boss and (definition.Boss :: any).Hover then
		enemy.Y += (definition.Boss :: any).Hover
		enemy.Flying = true
	end
	enemies[enemy.Id] = enemy
	alive += if lair then 0 else 1
	EnemyNet.Push(events, EnemyNet.Op.Spawn, enemy.Id, typeNumber, enemy.X, enemy.Y, enemy.Z)
	if elite then
		EnemyNet.Push(events, EnemyNet.Op.Status, enemy.Id, enemy.Status)
	end
	return enemy
end

local function remove(enemy: Enemy)
	if enemies[enemy.Id] == enemy then
		enemies[enemy.Id] = nil
		alive -= if enemy.Lair then 0 else 1
		EnemyNet.Push(events, EnemyNet.Op.Die, enemy.Id)
		-- Nothing is holding these together any more.
		if enemy.Definition.Spells then
			for _, other in pairs(table.clone(enemies)) do
				if other.Owner == enemy then
					remove(other)
				end
			end
		elseif enemy.Boss then
			for _, other in pairs(table.clone(enemies)) do
				if other.Master == enemy then
					remove(other)
				end
			end
		end
	end
end

function EnemyService.Get(id: any): Enemy?
	return if type(id) == "number" then enemies[id] else nil
end

--[[ Takes one off the field with no reward, and whatever is left of the boss it was part of. ]]
function EnemyService.Discard(enemy: Enemy)
	for _, other in pairs(table.clone(enemies)) do
		if other == enemy or enemy.Group and other.Group == enemy.Group then
			remove(other)
		end
	end
end

--[[ The middle of its body, for range checks and damage numbers. ]]
function EnemyService.Centre(enemy: Enemy): Vector3
	return Vector3.new(enemy.X, enemy.Y + enemy.Definition.Appearance.Hitbox.Y / 2, enemy.Z)
end

local function inLair(lair: Lair, position: Vector3, slack: number): boolean
	local dx, dz = position.X - lair.Centre.X, position.Z - lair.Centre.Z
	return dx * dx + dz * dz <= (lair.Radius + slack) ^ 2
end

-- Someone on the line is a little further on than where we last saw them.
local RING_SLACK = 5

--[[ What lives in a lair can only be hurt from inside its ring, or it would be
     shot from a hill without ever fighting back. ]]
function EnemyService.CanHurt(enemy: Enemy, source: Player?): boolean
	local lair = enemy.Lair
	if not lair or not source or lair.Raid then
		return true
	end
	local character = source.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and inLair(lair, root.Position, RING_SLACK)
end

--[[ Applies damage and returns what was really dealt. `pure` ignores armour and the team's boons. ]]
function EnemyService.Damage(enemy: Enemy, raw: number, source: Player?, pure: boolean?): number
	if enemies[enemy.Id] ~= enemy or not EnemyService.CanHurt(enemy, source) then
		return 0
	end
	if enemy.Boss and enemy.Boss.Shield or enemy.Master and (enemy.Master.Boss :: any).Shield then
		return 0
	end
	local dealt = if pure then raw else EnemyConfig.ApplyDefense(raw, enemy.Definition.Defense) * (enemy.Open or 1)
	if not pure and raw > 0 then
		if BoonConfig.On("Wyrmblood") then
			dealt *= BoonConfig.Might
		end
		if BoonConfig.On("ReapersDue") then
			if enemy.Boss or enemy.Master or enemy.Machine or enemy.Elite then
				dealt *= BoonConfig.ReaperBoss
			else
				dealt = math.max(enemy.Health, 1)
			end
		end
	end
	if enemy.Floor then
		-- The rest of it is for the next stage.
		dealt = math.min(dealt, math.max(enemy.Health - enemy.Floor, 0))
		if dealt <= 0 then
			return 0
		end
	end
	enemy.Health -= dealt
	if source then
		enemy.DamageBy[source] = (enemy.DamageBy[source] or 0) + dealt
	end

	if enemy.Health > 0 then
		EnemyNet.Push(events, EnemyNet.Op.Hurt, enemy.Id, enemy.Health / enemy.MaxHealth)
		return dealt
	end

	remove(enemy)
	-- Whoever did the most damage gets the credit.
	local best: Player? = nil
	local most = 0
	for player, amount in pairs(enemy.DamageBy) do
		if amount > most and player.Parent then
			best, most = player, amount
		end
	end
	if best then
		local definition, kind = enemy.Definition, enemy.Kind
		if enemy.Group then
			-- The last piece of a boss is the boss.
			enemy.Group.Left -= 1
			if enemy.Group.Left <= 0 then
				kind = enemy.Group.Kind
				definition = EnemyConfig.Get(kind) :: EnemyConfig.EnemyDefinition
			end
		end
		-- What it drops is for people on the ground.
		local y = if enemy.Flying then groundBelow(enemy.X, enemy.Y, enemy.Z) or enemy.Y else enemy.Y
		EnemyService.EnemyKilled:Fire(best, definition, Vector3.new(enemy.X, y, enemy.Z), kind, enemy.Elite ~= nil)
	end
	return dealt
end

--[[ Enemies within `radius`, as a list safe to damage while looping. ]]
function EnemyService.InRadius(position: Vector3, radius: number): { Enemy }
	local found = {}
	for _, enemy in pairs(enemies) do
		if (EnemyService.Centre(enemy) - position).Magnitude <= radius + enemy.Radius then
			table.insert(found, enemy)
		end
	end
	return found
end

--[[ Is there open air between a point and an enemy? ]]
function EnemyService.Visible(from: Vector3, enemy: Enemy): boolean
	return Workspace:Raycast(from, EnemyService.Centre(enemy) - from, worldParams) == nil
end

local function speedOf(enemy: Enemy): number
	local speed = enemy.Speed
	if enemy.State == "Chase" and not enemy.Boss and not enemy.Owner then
		speed *= WaveConfig.ChaseSpeed
	end
	return if os.clock() < enemy.FrostUntil then speed * (1 - enemy.Slow) else speed
end

--[[ Where its feet will be in a moment, if it keeps going. ]]
function EnemyService.Ahead(enemy: Enemy, seconds: number): Vector3
	local go = if enemy.State == "Siege" or enemy.LandAt or enemy.Leap or enemy.Thrown or os.clock() < (enemy.SolidUntil or 0)
		or enemy.Boss and enemy.Boss.Move or enemy.Magic and enemy.Magic.Cast then 0 else speedOf(enemy) * seconds
	return Vector3.new(enemy.X - math.sin(enemy.Yaw) * go, enemy.Y, enemy.Z - math.cos(enemy.Yaw) * go)
end

local function popSkull(skull: Skull, at: Vector3?)
	if skulls[skull.Id] == skull then
		skulls[skull.Id] = nil
		local p = at or Vector3.new(skull.X, skull.Y, skull.Z)
		EnemyNet.Push(events, EnemyNet.Op.Pop, skull.Id, p.X, p.Y, p.Z)
	end
end

--[[ A bullet claims to have hit a skull at `position`. Breaks it if one was near
     there. `slack` covers how far it has flown since the shooter saw it. ]]
function EnemyService.ShootSkull(id: any, position: Vector3, slack: number): boolean
	local skull = if type(id) == "number" then skulls[id] else nil
	if skull and (Vector3.new(skull.X, skull.Y, skull.Z) - position).Magnitude <= slack then
		popSkull(skull, position)
		return true
	end
	return false
end

--[[ Breaks every skull caught in an explosion. Returns how many. ]]
function EnemyService.BlastSkulls(position: Vector3, radius: number): number
	local broken = 0
	for _, skull in pairs(table.clone(skulls)) do
		if (Vector3.new(skull.X, skull.Y, skull.Z) - position).Magnitude <= radius + 1 then
			popSkull(skull)
			broken += 1
		end
	end
	return broken
end

--[[ Knocks every skull and ball of slime near someone, and not behind them, out of the
     air. Returns where each was. ]]
function EnemyService.Deflect(from: Vector3, look: Vector3, reach: number): { Vector3 }
	local struck = {}
	local function reached(at: Vector3): boolean
		local away = at - from
		return away.Magnitude <= reach and (away.Magnitude < 4 or away.Unit:Dot(look) > 0.1)
	end
	for _, skull in pairs(table.clone(skulls)) do
		local at = Vector3.new(skull.X, skull.Y, skull.Z)
		if reached(at) then
			popSkull(skull, at)
			table.insert(struck, at)
		end
	end
	local now = os.clock()
	for i = #balls, 1, -1 do
		local ball = balls[i]
		local at = EnemyConfig.LobAt(ball.From, ball.Position, math.clamp((now - ball.At) / (ball.LandAt - ball.At), 0, 1))
		if reached(at) then
			table.remove(balls, i)
			EnemyNet.Push(events, EnemyNet.Op.Goo, ball.Id, at.X, at.Y, at.Z)
			table.insert(struck, at)
		end
	end
	return struck
end

--[[ The boss on the road, if there is one. ]]
function EnemyService.GetBoss(): Enemy?
	for _, enemy in pairs(enemies) do
		if enemy.Boss and not enemy.Lair then
			return enemy
		end
	end
	return nil
end

--[[ What to show of the boss on the road: which it is, the share of its health it has
     left and which stage it is in. One that has burst is all its pieces together.
     When several came together Bars has each of them, as in WaveService's BossBars, Name is
     all their names and Health is what they have left between them. ]]
export type Showing = { Name: string, Health: number, Angry: boolean, Bars: { string } }

--[[ "Alpha, Bone Lord and 2 Gorgers" ]]
local function namesOf(kinds: { string }): string
	local count: { [string]: number }, order = {}, {}
	for _, kind in ipairs(kinds) do
		if not count[kind] then
			table.insert(order, kind)
		end
		count[kind] = (count[kind] or 0) + 1
	end
	local words = ""
	for i, kind in ipairs(order) do
		local name = (EnemyConfig.Get(kind) :: any).Name
		words ..= (if i == 1 then "" elseif i == #order then " and " else ", ") .. (if count[kind] > 1 then count[kind] .. " " .. name .. "s" else name)
	end
	return words
end

local function showingOf(boss: Enemy): (string, number, number, boolean)
	local state = boss.Boss :: BossBrain.State
	local group = boss.Group
	if not group then
		-- The king has no stages, only a temper.
		local stage = if state.Angry then math.max(state.Stage, 2) else state.Stage
		return boss.Kind, math.max(boss.Health / boss.MaxHealth, 0), stage, state.Angry
	end
	local left = 0
	for _, enemy in pairs(enemies) do
		if enemy.Group == group then
			left += math.max(enemy.Health, 0)
		end
	end
	return group.Kind, left / group.Total * group.Share, 3, true
end

function EnemyService.BossShowing(lairId: string?): Showing?
	local found: Showing? = nil
	local left: { number } = {}
	local rest: { string } = {}
	local kinds: { string } = {}
	for _, enemy in pairs(enemies) do
		if enemy.Boss and (enemy.Lair and enemy.Lair.Id) == lairId then
			local place = enemy.Options.Boss
			local nth, of = if place then place.Nth else 1, if place then place.Of else 1
			local kind, health, stage, angry = showingOf(enemy)
			local all: Showing = found or { Name = "", Health = 0, Angry = false, Bars = {} }
			found = all
			all.Angry = all.Angry or angry
			for i = #left + 1, of do
				left[i], rest[i], kinds[i] = 0, ":1:0", if place and place.Kinds then place.Kinds[i] else kind
			end
			left[nth], rest[nth] = health, string.format(":%d:%d", stage, if angry then 1 else 0)
		end
	end
	if found then
		for i, health in ipairs(left) do
			found.Health += health / #left
			found.Bars[i] = string.format("%s:%.3g", kinds[i], health) .. rest[i]
		end
		found.Name = namesOf(kinds)
	end
	return found
end

--[[ Is there a body for this kind? A boss nobody can see is no boss. ]]
function EnemyService.HasBody(kind: string): boolean
	local folder = ReplicatedStorage:FindFirstChild("EnemyBodies")
	return folder ~= nil and folder:FindFirstChild(kind) ~= nil
end

--[[ How many are on the road. ]]
function EnemyService.CountAlive(): number
	return alive
end

--[[ Removes everything with no reward. Used when a run ends. ]]
function EnemyService.ClearAll()
	table.clear(balls)
	table.clear(pools)
	BossBrain.Clear()
	SpellBrain.Clear()
	for _, skull in pairs(table.clone(skulls)) do
		popSkull(skull)
	end
	for _, enemy in pairs(table.clone(enemies)) do
		remove(enemy)
	end
end

--[[ Whoever still lives in this lair goes with it, with no reward. ]]
function EnemyService.ClearLair(id: string)
	for _, enemy in pairs(table.clone(enemies)) do
		if enemy.Lair and enemy.Lair.Id == id then
			remove(enemy)
		end
	end
end

--[[ Registers what happens when an enemy lands a blow on the ward. ]]
function EnemyService.SetSiegeHandler(handler: ((number) -> ())?)
	siegeHandler = handler
end

--[[ Adds to the outgoing batch. CrystalService shares it, so a kill and its
     crystal always arrive together. ]]
function EnemyService.PushEvent(op: number, id: number, a: number?, b: number?, c: number?, d: number?)
	EnemyNet.Push(events, op, id, a, b, c, d)
end

--[[ Everything alive, as spawn events, for a player who has just joined. ]]
function EnemyService.List(): { number }
	local batch: { number } = {}
	for _, enemy in pairs(enemies) do
		EnemyNet.Push(batch, EnemyNet.Op.Spawn, enemy.Id, enemy.TypeNumber, enemy.X, enemy.Y, enemy.Z)
		if enemy.Status ~= 0 then
			EnemyNet.Push(batch, EnemyNet.Op.Status, enemy.Id, enemy.Status)
		end
		if enemy.Boss and enemy.Boss.Stage > 1 then
			EnemyNet.Push(batch, EnemyNet.Op.Stage, enemy.Id, enemy.Boss.Stage)
		end
	end
	for _, skull in pairs(skulls) do
		EnemyNet.Push(batch, EnemyNet.Op.Skull, skull.Id, skull.X, skull.Y, skull.Z, skull.Style)
	end
	return batch
end

--========================================================================
-- Thinking and moving
--========================================================================

-- Out of reach above or below: someone on the wall is not worth chasing.
local MAX_CHASE_HEIGHT = 10
-- Unless it can shoot, or a roof would be the safest seat in town.
local MAX_SHOOT_HEIGHT = 45

local function chaseHeight(enemy: Enemy): number
	return if enemy.Definition.Ranged then MAX_SHOOT_HEIGHT else MAX_CHASE_HEIGHT
end

type Prey = { Player: Player, Root: BasePart, Humanoid: Humanoid, Position: Vector3 }

--[[ A pet out fighting is prey too: `Player` is a stand-in that only has a UserId, and `Hurt`
     takes the blow. PetService keeps these. ]]
export type PetPrey = { Player: any, Root: any, Position: Vector3, Pet: any, Hurt: (amount: number) -> () }

local petsOut: (() -> { PetPrey })? = nil

function EnemyService.SetPets(provider: () -> { PetPrey })
	petsOut = provider
end

--[[ A blow that has landed, on a player or on a pet. ]]
local function strike(p: any, amount: number, from: Vector3)
	if p.Pet then
		p.Hurt(amount)
	else
		HurtService.Hurt(p, amount, from)
	end
end

--[[ How many are after a pet already. ]]
local function petHunters(token: any): number
	local count = 0
	for _, enemy in pairs(enemies) do
		if enemy.Target == token then
			count += 1
		end
	end
	return count
end

local function livingPlayers(): { Prey }
	local list = {}
	for _, player in ipairs(RunPhase.Playing()) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		-- Enemies forget anyone who is down.
		if root and humanoid and humanoid.Health > 0 and not HurtService.IsDown(player) then
			table.insert(list, { Player = player, Root = root :: BasePart, Humanoid = humanoid, Position = (root :: BasePart).Position })
		end
	end
	return list
end

local function canSee(enemy: Enemy, position: Vector3): boolean
	local from = Vector3.new(enemy.X, enemy.Y + 2.5, enemy.Z)
	return Workspace:Raycast(from, position - from, worldParams) == nil
end

local function giveUp(enemy: Enemy, now: number)
	local ignore = if typeof(enemy.Target) == "table" then PetConfig.IgnoreSeconds else WaveConfig.IgnoreSeconds
	enemy.Target = nil
	if enemy.Lair then
		enemy.State = "Guard"
		if enemy.Lair.Raid then
			enemy.IgnoreUntil = now + ignore
		end
		return
	end
	enemy.IgnoreUntil = now + ignore
	-- On to the nearest stretch of any road, on the level it is standing on.
	local best, bestRoad, bestDistance = enemy.S, enemy.Road, math.huge
	for _, road in ipairs(roads) do
		if not wontTake(road, enemy.Kind) then
			for i, point in ipairs(road.Points) do
				local distance = (point.P - Vector2.new(enemy.X, enemy.Z)).Magnitude + 3 * math.abs(point.Y - enemy.Y)
				if distance < bestDistance then
					best, bestRoad, bestDistance = (i - 1) * STEP, road, distance
				end
			end
		end
	end
	enemy.S = best
	enemy.Road = bestRoad
	enemy.State = "Return"
end

--[[ The raid is over: it takes to the road like everyone else. ]]
function EnemyService.Release(enemy: Enemy)
	if enemies[enemy.Id] == enemy and enemy.Lair then
		enemy.Lair, enemy.Post, enemy.Prize, enemy.Stubborn = nil, nil, nil, nil
		alive += 1
		giveUp(enemy, os.clock())
	end
end

--[[ Slow decisions, twice a second each and never all on the same tick. ]]
local function think(enemy: Enemy, now: number, prey: { Prey })
	enemy.ThinkAt = now + 0.45 + random:NextNumber(0, 0.1)
	local here = Vector3.new(enemy.X, enemy.Y + 2.5, enemy.Z)

	if enemy.State == "Chase" then
		for _, p in ipairs(prey) do
			if p.Player == enemy.Target then
				if (now < enemy.ChaseUntil or enemy.Lair and not enemy.Lair.Raid)
					and math.abs(p.Position.Y - here.Y) <= chaseHeight(enemy) * 1.5
					and canSee(enemy, p.Position)
				then
					return
				end
				break
			end
		end
		giveUp(enemy, now)
		return
	end

	if now < enemy.IgnoreUntil or enemy.Stubborn then
		return
	end
	local closest: Prey? = nil
	local closestDistance = enemy.Aggro
	for _, p in ipairs(prey) do
		local distance = (p.Position - here).Magnitude
		local pet = (p :: any).Pet
		-- A pet only counts right beside them, and only a few at a time turn on one, or three
		-- pets would hold the whole horde.
		if pet and distance > (if enemy.Definition.Ranged then PetConfig.ShotFrom else PetConfig.FoughtFrom) then
			continue
		end
		distance *= if pet then PetConfig.LessWanted else 1
		if distance < closestDistance and math.abs(p.Position.Y - here.Y) <= chaseHeight(enemy)
			and (not pet or petHunters(p.Player) < PetConfig.Hunters)
		then
			closest, closestDistance = p, distance
		end
	end
	if closest and canSee(enemy, closest.Position) then
		enemy.State = "Chase"
		enemy.Target = closest.Player
		enemy.ChaseUntil = now + (if (closest :: any).Pet then PetConfig.HuntedSeconds else WaveConfig.ChaseSeconds)
	end
end

--[[ A bullet found it. If it can see who fired, it leaves the road for them. ]]
function EnemyService.Provoke(enemy: Enemy, player: Player)
	local now = os.clock()
	if enemies[enemy.Id] ~= enemy or enemy.Boss or enemy.Master or enemy.Machine or enemy.Thrown or enemy.Lair or enemy.Stubborn
		or enemy.State == "Chase" and now < enemy.ChaseUntil - WaveConfig.ChaseSeconds / 2
	then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local here = Vector3.new(enemy.X, enemy.Y + 2.5, enemy.Z)
	if (root.Position - here).Magnitude > WaveConfig.ProvokeReach
		or math.abs(root.Position.Y - here.Y) > chaseHeight(enemy)
		or not canSee(enemy, root.Position)
	then
		return
	end
	enemy.State, enemy.Target = "Chase", player
	enemy.ChaseUntil = now + WaveConfig.ChaseSeconds
end

-- Tried in this order, on the side it last turned to first.
local TURNS = { 0.6, 1.2, 1.8 }
local LOOK_EVERY = 0.2

--[[
	Turns a step aside when something solid is in the way, so off the road an
	enemy goes round walls and barricades and not through them. If every way is
	shut it walks straight on: better that than one stuck for good.
]]
local function wayRound(enemy: Enemy, dx: number, dz: number, distance: number, now: number): (number, number)
	local x, z = dx / distance, dz / distance
	if now >= (enemy.WayAt or 0) then
		enemy.WayAt = now + LOOK_EVERY
		local from = Vector3.new(enemy.X, enemy.Y + 1.7, enemy.Z)
		local reach = math.min(distance, enemy.Radius + 2.6)
		local function shut(turn: number): boolean
			local c, s = math.cos(turn), math.sin(turn)
			local hit = Workspace:Raycast(from, Vector3.new(x * c - z * s, 0, x * s + z * c) * reach, worldParams)
			return hit ~= nil and hit.Normal.Y < 0.6 -- a slope is not a wall
		end
		local last = if (enemy.Way or 0) == 0 then (if enemy.Id % 2 == 0 then 1 else -1) else math.sign(enemy.Way :: number)
		local way = 0
		if shut(0) then
			for _, turn in ipairs(TURNS) do
				if not shut(turn * last) then
					way = turn * last
					break
				elseif not shut(-turn * last) then
					way = -turn * last
					break
				end
			end
		end
		enemy.Way = way
	end
	local way = enemy.Way or 0
	if way == 0 then
		return dx, dz
	end
	local c, s = math.cos(way), math.sin(way)
	return (x * c - z * s) * distance, (x * s + z * c) * distance
end

--[[
	Starts a swing. The delay before it lands is the animation's own duration
	times its impact phase, both read from EnemyAnimation, so the hit cannot
	drift away from the picture.
]]
local function swing(enemy: Enemy, now: number, target: Player?)
	if now < enemy.NextSwingAt then
		return
	end
	local poses = EnemyAnimation.Get(enemy.Kind)
	local ranged = enemy.Definition.Ranged
	local wait = if ranged and target
		then ranged.Cooldown * random:NextNumber(0.85, 1.15)
		else enemy.Definition.AttackCooldown
	enemy.NextSwingAt = now + math.max(wait * (if target then enemy.Haste else 1), poses.AttackDuration)
	enemy.Aim = nil
	enemy.Fired = 0
	enemy.LandAt = now + poses.AttackDuration * poses.AttackImpactPhase
	enemy.LandOn = target
	EnemyNet.Push(events, EnemyNet.Op.Swing, enemy.Id)
end

-- How high its gun is held.
local GUN_HEIGHT = 2.6

-- Where a slime's mouth is.
local MOUTH_HEIGHT = 1.3

--[[ Where to lob at someone: at their feet, some of the way to where they are
     heading, so running straight gets you hit and turning does not. ]]
local function lobAim(enemy: Enemy, p: Prey, lob: EnemyConfig.Lob): Vector3
	local gap = (p.Position - Vector3.new(enemy.X, enemy.Y, enemy.Z)).Magnitude
	local v = p.Root.AssemblyLinearVelocity
	local lead = Vector3.new(v.X, 0, v.Z) * (lob.Lead * EnemyConfig.FlightSeconds(lob, gap))
	-- Someone on a grapple would otherwise be led clean across town.
	if lead.Magnitude > 16 then
		lead = lead.Unit * 16
	end
	return p.Position + lead
end

--[[ Where to point a gun at someone. Some shots are at where they will be when it goes
     off; see Sharp in EnemyConfig. Which ones stays the same for the whole of one shot. ]]
local function gunAim(enemy: Enemy, p: Prey, sharp: number, now: number): Vector3
	local due = enemy.LandAt :: number
	if (enemy.Id * 7 + math.floor(due)) % 10 >= sharp * 10 then
		return p.Position
	end
	local v = p.Root.AssemblyLinearVelocity
	local lead = Vector3.new(v.X, 0, v.Z) * (due - now)
	return p.Position + (if lead.Magnitude > 12 then lead.Unit * 12 else lead)
end

--[[ A slime ball leaves. Whoever it runs into on the way is hit. ]]
local function lobShot(enemy: Enemy, now: number, lob: EnemyConfig.Lob)
	local from = Vector3.new(enemy.X, enemy.Y + MOUTH_HEIGHT, enemy.Z)
	local aim = enemy.Aim
	if not enemy.LandOn then
		local out = WaveConfig.WardFacing
		aim = WaveConfig.WardPosition + Vector3.new(-out.Z, 0, out.X) * random:NextNumber(-6, 6)
			+ Vector3.new(0, random:NextNumber(-6, -1), 0)
		if siegeHandler then
			siegeHandler(enemy.Damage)
		end
	elseif aim then
		local wall = Workspace:Raycast(from, aim - from, worldParams)
		if wall then
			aim = wall.Position
		else
			aim = Vector3.new(aim.X, groundBelow(aim.X, aim.Y - 4, aim.Z) or aim.Y - 3, aim.Z)
		end
		table.insert(balls, {
			Id = enemy.Id, At = now, Seen = now, LandAt = now + EnemyConfig.FlightSeconds(lob, (aim - from).Magnitude),
			From = from, Position = aim, Damage = enemy.Damage, Reach = (enemy.Definition.Ranged :: any).Dodge, Lob = lob,
		})
	end
	if aim then
		EnemyNet.Push(events, EnemyNet.Op.Shot, enemy.Id, aim.X, aim.Y, aim.Z)
	end
end

--[[ Slows someone. A weaker slow never replaces a stronger one that is still on. ]]
local function slime(character: Instance, slow: number, seconds: number)
	local now = Workspace:GetServerTimeNow()
	local left = ((character:GetAttribute("SlimedUntil") :: number?) or 0) - now
	local on = if left > 0 then (character:GetAttribute("SlimedSlow") :: number?) or 0 else 0
	-- Standing in a pool asks ten times a second. Only send it when it is running down.
	if on > slow or (on == slow and left > seconds * 0.5) then
		return
	end
	character:SetAttribute("SlimedSlow", slow)
	character:SetAttribute("SlimedUntil", now + seconds)
end

--[[ Who a ball ran into between two moments, if anyone. ]]
local function ballHit(ball: Ball, from: number, to: number, prey: { Prey }): (Prey?, Vector3)
	local flight = ball.LandAt - ball.At
	local steps = math.max(1, math.ceil((to - from) * ball.Lob.Speed / 1.2))
	local at = ball.Position
	for i = 1, steps do
		at = EnemyConfig.LobAt(ball.From, ball.Position, math.clamp((from + (to - from) * i / steps - ball.At) / flight, 0, 1))
		for _, p in ipairs(prey) do
			-- A body is a line from the feet to the head, with the root in the middle.
			local nearest = p.Position + Vector3.new(0, math.clamp(at.Y - p.Position.Y, -2.5, 1.8), 0)
			if (at - nearest).Magnitude <= ball.Reach then
				return p, at
			end
		end
	end
	return nil, at
end

--[[ A ball has burst at a point. It leaves a pool on the ground under it. ]]
local function burst(ball: Ball, at: Vector3, now: number)
	local config = ball.Lob.Pool
	local ground = Workspace:Raycast(at + Vector3.new(0, 1, 0), Vector3.new(0, -12, 0), worldParams)
	if not ground or ground.Normal.Y < 0.6 then
		EnemyNet.Push(events, EnemyNet.Op.Goo, ball.Id, at.X, at.Y, at.Z)
		return
	end
	local spot = ground.Position
	-- On top of another one it tops that up instead, or a crowd would cover the town.
	local pool: Pool? = nil
	for _, other in ipairs(pools) do
		if (other.Position - spot).Magnitude <= config.Radius * 0.5 then
			pool = other
			break
		end
	end
	if pool then
		pool.Until = now + config.Seconds
		spot = pool.Position
	else
		if #pools >= MAX_POOLS then
			table.remove(pools, 1)
		end
		table.insert(pools, { Position = spot, Until = now + config.Seconds, Pool = config })
	end
	EnemyNet.Push(events, EnemyNet.Op.Goo, ball.Id, spot.X, spot.Y, spot.Z, EnemyNet.PackPair(config.Radius, config.Seconds))
end

local function stepGoo(now: number, prey: { Prey })
	for i = #balls, 1, -1 do
		local ball = balls[i]
		local p, at = ballHit(ball, ball.Seen, math.min(now, ball.LandAt), prey)
		ball.Seen = now
		if p or now >= ball.LandAt then
			table.remove(balls, i)
			burst(ball, at, now)
		end
		if p then
			local character = not (p :: any).Pet and p.Root.Parent
			if character then
				slime(character, ball.Lob.Slow, ball.Lob.SlowSeconds)
				character:SetAttribute("SlimedHit", Workspace:GetServerTimeNow())
			end
			if now >= (safeUntil[p.Player] or 0) then
				safeUntil[p.Player] = now + HIT_GRACE
				strike(p, ball.Damage * ball.Lob.Hurt, ball.From)
			end
		end
	end

	for i = #pools, 1, -1 do
		local pool = pools[i]
		if now >= pool.Until then
			table.remove(pools, i)
			continue
		end
		for _, p in ipairs(prey) do
			local gap = p.Position - pool.Position
			-- A root sits about 3 above the ground, so jumping clears it.
			if not (p :: any).Pet and gap.X * gap.X + gap.Z * gap.Z <= pool.Pool.Radius ^ 2 and gap.Y > -1 and gap.Y < 4.4 then
				local character = p.Root.Parent
				if character then
					slime(character, pool.Pool.Slow, pool.Pool.Linger)
				end
			end
		end
	end
end

--[[ How many skulls are after someone, or about to be. ]]
local function huntedBy(player: Player): number
	local count = 0
	for _, skull in pairs(skulls) do
		if skull.Target == player then
			count += 1
		end
	end
	for _, enemy in pairs(enemies) do
		local ranged = enemy.Definition.Ranged
		if enemy.LandAt and enemy.LandOn == player and ranged and ranged.Chase then
			count += #(EnemyAnimation.Get(enemy.Kind).SkullsFrom or { 1 })
		end
	end
	return count
end

--[[ A skull leaves the magic circle in front of a mage. `place` is where from, if
     not there: across, up and forward of its feet, in studs. ]]
local function castSkull(enemy: Enemy, now: number, prey: { Prey }, chase: EnemyConfig.Chase, place: Vector3?)
	local forward = Vector3.new(-math.sin(enemy.Yaw), 0, -math.cos(enemy.Yaw))
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local chest = Vector3.new(enemy.X, enemy.Y + 3.1, enemy.Z)
	-- Matches where MageMoves draws it. Not through a wall it is hugging.
	local out = if place
		then forward * place.Z + right * place.X + Vector3.new(0, place.Y - 3.1, 0)
		else forward * 2.6 + right * 0.5
	local from = if Workspace:Raycast(chest, out, worldParams) then chest else chest + out

	local goal: Vector3? = nil
	local direction = forward
	if enemy.LandOn then
		for _, p in ipairs(prey) do
			if p.Player == enemy.LandOn then
				direction = (p.Position - from).Unit
				-- Several fan out first, then close in.
				if place then
					direction = CFrame.Angles(0, -place.X * 0.22, 0) * direction
				end
			end
		end
	else
		local facing = WaveConfig.WardFacing
		goal = WaveConfig.WardPosition + Vector3.new(-facing.Z, 0, facing.X) * random:NextNumber(-6, 6)
			+ Vector3.new(0, random:NextNumber(-5, 2), 0)
		direction = ((goal :: Vector3) - from).Unit
	end
	local skull: Skull = {
		Id = freeId(), X = from.X, Y = from.Y, Z = from.Z, Yaw = enemy.Yaw,
		Direction = direction, Target = enemy.LandOn, Goal = goal, Damage = enemy.Damage,
		Reach = (enemy.Definition.Ranged :: any).Dodge, EndsAt = now + chase.Seconds, Chase = chase,
		Style = enemy.TypeNumber,
	}
	skulls[skull.Id] = skull
	EnemyNet.Push(events, EnemyNet.Op.Skull, skull.Id, from.X, from.Y, from.Z, skull.Style)
end

local function flySkull(skull: Skull, now: number, dt: number, prey: { Prey })
	local from = Vector3.new(skull.X, skull.Y, skull.Z)
	local goal = skull.Goal
	if not goal then
		for _, p in ipairs(prey) do
			if p.Player == skull.Target then
				goal = p.Position
			end
		end
	end
	-- With nobody left to hunt it flies straight on until it runs out.
	if goal and (goal - from).Magnitude > 0.1 then
		local want = (goal - from).Unit
		local angle = math.acos(math.clamp(skull.Direction:Dot(want), -1, 1))
		if angle > 1e-3 then
			local axis = skull.Direction:Cross(want)
			axis = if axis.Magnitude > 1e-3 then axis.Unit else Vector3.yAxis
			skull.Direction = CFrame.fromAxisAngle(axis, math.min(angle, skull.Chase.Turn * dt)) * skull.Direction
		end
	end

	local move = skull.Direction * skull.Chase.Speed * dt
	local wall = Workspace:Raycast(from, move, worldParams)
	local reach = if wall then wall.Distance else move.Magnitude

	if skull.Goal then
		if wall or (skull.Goal - from).Magnitude <= reach + 1 then
			if siegeHandler then
				siegeHandler(skull.Damage)
			end
			popSkull(skull, if wall then wall.Position else skull.Goal)
			return
		end
	else
		-- Anyone in its way will do, not only the one it is after.
		for _, p in ipairs(prey) do
			local along = math.clamp((p.Position - from):Dot(skull.Direction), 0, reach)
			local nearest = from + skull.Direction * along
			if (p.Position - nearest).Magnitude <= skull.Reach then
				if now >= (safeUntil[p.Player] or 0) then
					safeUntil[p.Player] = now + HIT_GRACE
					strike(p, skull.Damage, from - skull.Direction * 6)
				end
				popSkull(skull, nearest)
				return
			end
		end
	end
	if wall or now >= skull.EndsAt then
		popSkull(skull, if wall then wall.Position else nil)
		return
	end
	skull.X, skull.Y, skull.Z = from.X + move.X, from.Y + move.Y, from.Z + move.Z
	skull.Yaw = math.atan2(-skull.Direction.X, -skull.Direction.Z)
end

--[[ A shot leaves. It goes where it was aimed, not where the target is now, and
     stops at the first wall. ]]
local function fire(enemy: Enemy, now: number, prey: { Prey })
	local from = Vector3.new(enemy.X, enemy.Y + GUN_HEIGHT, enemy.Z)
	local aim = enemy.Aim
	local raid = enemy.Lair and enemy.Lair.Raid
	if not enemy.LandOn and raid then
		aim = (enemy.Prize or enemy.Lair.Centre) + Vector3.new(random:NextNumber(-1, 1), random:NextNumber(-1, 1), random:NextNumber(-1, 1))
		if enemy.Fired == 0 then
			raid(enemy)
		end
	elseif not enemy.LandOn then
		local out = WaveConfig.WardFacing
		local across = Vector3.new(-out.Z, 0, out.X) * random:NextNumber(-6, 6)
		aim = WaveConfig.WardPosition + across + Vector3.new(0, random:NextNumber(-5, 2), 0)
		if siegeHandler then
			siegeHandler(enemy.Damage)
		end
	elseif aim then
		local wall = Workspace:Raycast(from, aim - from, worldParams)
		if wall then
			aim = wall.Position
		else
			for _, p in ipairs(prey) do
				if p.Player == enemy.LandOn then
					local line = (aim - from).Unit
					local gap = p.Position - from
					local beside = (gap - line * gap:Dot(line)).Magnitude
					local ranged = enemy.Definition.Ranged :: any
					if beside <= ranged.Dodge
						and gap.Magnitude <= enemy.Definition.AttackRange + 8
						and (now >= (safeUntil[p.Player] or 0) or enemy.Fired > 0 and safeFrom[p.Player] == enemy.Id)
					then
						safeUntil[p.Player] = now + HIT_GRACE
						safeFrom[p.Player] = enemy.Id
						strike(p, enemy.Damage, from)
					end
					break
				end
			end
		end
	end
	if aim then
		EnemyNet.Push(events, EnemyNet.Op.Shot, enemy.Id, aim.X, aim.Y, aim.Z, enemy.Fired)
	end
end

local function land(enemy: Enemy, now: number, prey: { Prey })
	local due = enemy.LandAt
	enemy.LandAt = nil
	local ranged = enemy.Definition.Ranged
	local burst = EnemyAnimation.Get(enemy.Kind).Burst
	if ranged and burst and due then
		fire(enemy, now, prey)
		enemy.Fired += 1
		if enemy.Fired < burst.Shots then
			enemy.LandAt = due + burst.Gap
		end
		return
	end
	if ranged and ranged.Lob then
		lobShot(enemy, now, ranged.Lob)
		return
	elseif ranged and ranged.Chase then
		local places = EnemyAnimation.Get(enemy.Kind).SkullsFrom
		if places then
			for _, place in ipairs(places) do
				castSkull(enemy, now, prey, ranged.Chase, place)
			end
		else
			castSkull(enemy, now, prey, ranged.Chase)
		end
		return
	elseif ranged then
		fire(enemy, now, prey)
		return
	end
	if not enemy.LandOn then
		if siegeHandler then
			siegeHandler(enemy.Damage)
		end
		return
	end
	for _, p in ipairs(prey) do
		if p.Player == enemy.LandOn then
			-- Checked again at impact, so stepping back dodges it.
			local gap = (p.Position - Vector3.new(enemy.X, enemy.Y + 2.5, enemy.Z)).Magnitude
			if gap <= enemy.Definition.AttackRange + 2.5 and now >= (safeUntil[p.Player] or 0) then
				safeUntil[p.Player] = now + HIT_GRACE
				strike(p, enemy.Damage, Vector3.new(enemy.X, enemy.Y + 2.5, enemy.Z))
			end
			return
		end
	end
end

local function face(enemy: Enemy, dx: number, dz: number, dt: number)
	if dx * dx + dz * dz < 0.01 then
		return
	end
	local want = math.atan2(-dx, -dz)
	local turn = (want - enemy.Yaw + math.pi) % (2 * math.pi) - math.pi
	enemy.Yaw += turn * math.min(1, 9 * dt)
end

--========================================================================
-- Leaping: crouch, fly an arc, land. Or be shot out of the air
--========================================================================

-- A bullet that hit it in the air on someone's screen can arrive just after it
-- has landed here.
local LATE_SHOT = 0.2
-- How far in front of its middle the claws are.
local CLAWS = 3
-- A boss on its back takes this many times the usual damage.
local STUNNED = 1.5
local bossTools: BossBrain.Tools -- further down

local function leapPhase(enemy: Enemy, leap: Leap, phase: number, seconds: number, now: number)
	leap.Phase, leap.At, leap.Seconds = phase, now, seconds
	EnemyNet.Push(events, EnemyNet.Op.Leap, enemy.Id, phase, seconds)
end

local function inTheAir(enemy: Enemy): boolean
	local leap = enemy.Leap
	if enemy.Flying then
		return true
	elseif enemy.Thrown then
		return not enemy.Thrown.Down
	end
	return leap ~= nil and (leap.Phase == EnemyNet.Leap.Fly or leap.Phase == EnemyNet.Leap.Knocked)
end

local function leapersAt(player: Player): number
	local count = 0
	for _, enemy in pairs(enemies) do
		local leap = enemy.Leap
		if leap and leap.Target == player and leap.Phase <= EnemyNet.Leap.Fly then
			count += 1
		end
	end
	return count
end

--[[ Crouches to leap at someone, if they are the right distance off and in the open. ]]
local function tryLeap(enemy: Enemy, now: number, p: Prey, distance: number): boolean
	local pounce = enemy.Definition.Pounce
	local poses = EnemyAnimation.Get(enemy.Kind).Pounce
	if not pounce or not poses or enemy.LandAt or now < enemy.NextLeapAt
		or distance < pounce.MinRange or distance > pounce.Range
		or leapersAt(p.Player) >= pounce.MaxPerPlayer
		or not canSee(enemy, p.Position)
	then
		return false
	end
	local here = Vector3.new(enemy.X, enemy.Y, enemy.Z)
	local leap: Leap = { Phase = 0, At = now, Seconds = 0, Target = p.Player, From = here, To = here, Hit = false, Health = enemy.Health }
	enemy.Leap = leap
	enemy.NextLeapAt = now + pounce.Cooldown * enemy.Haste * random:NextNumber(0.85, 1.25)
	leapPhase(enemy, leap, EnemyNet.Leap.Ready, poses.ReadySeconds, now)
	return true
end

--[[ Where to come down for someone, and how long it takes. Nil if a wall or a
     drop is in the way. ]]
local function planLeap(enemy: Enemy, p: Prey, pounce: EnemyConfig.Pounce): (Vector3?, number)
	local from = Vector3.new(enemy.X, enemy.Y, enemy.Z)
	local gap = Vector3.new(p.Position.X - from.X, 0, p.Position.Z - from.Z)
	local v = p.Root.AssemblyLinearVelocity
	local lead = Vector3.new(v.X, 0, v.Z) * (pounce.Lead * gap.Magnitude / pounce.Speed)
	if lead.Magnitude > 14 then
		lead = lead.Unit * 14
	end
	local way = gap + lead
	if way.Magnitude < 1 then
		return nil, 0
	end
	-- Claws on the target, not its belly.
	local far = math.clamp(way.Magnitude - (enemy.Definition.Standoff or CLAWS), 4, pounce.Range + 6)
	local flat = from + way.Unit * far
	local ground = groundBelow(flat.X, p.Position.Y, flat.Z)
	if not ground or math.abs(ground - from.Y) > MAX_CHASE_HEIGHT then
		return nil, 0
	end
	local to = Vector3.new(flat.X, ground, flat.Z)
	local chest = Vector3.new(0, 2.5, 0)
	local top = from:Lerp(to, 0.5) + Vector3.new(0, pounce.Height, 0)
	if Workspace:Raycast(from + chest, top - from, worldParams) or Workspace:Raycast(top + chest, to - top, worldParams) then
		return nil, 0
	end
	return to, math.max(0.4, far / pounce.Speed)
end

local function stepLeap(enemy: Enemy, leap: Leap, now: number, dt: number, prey: { Prey })
	local pounce = enemy.Definition.Pounce :: EnemyConfig.Pounce
	local poses = EnemyAnimation.Get(enemy.Kind).Pounce :: any
	local Phase = EnemyNet.Leap
	local age = now - leap.At

	if leap.Phase == Phase.Ready then
		local target: Prey? = nil
		for _, p in ipairs(prey) do
			if p.Player == leap.Target then
				target = p
			end
		end
		if not target then
			enemy.Leap = nil
			return
		end
		face(enemy, target.Position.X - enemy.X, target.Position.Z - enemy.Z, dt)
		if age >= leap.Seconds then
			local to, seconds = planLeap(enemy, target, pounce)
			if not to then
				enemy.Leap = nil
				return
			end
			leap.From, leap.To = Vector3.new(enemy.X, enemy.Y, enemy.Z), to
			enemy.Yaw = math.atan2(leap.From.X - to.X, leap.From.Z - to.Z)
			leapPhase(enemy, leap, Phase.Fly, seconds, now)
		end
	elseif leap.Phase == Phase.Fly then
		local u = math.min(age / leap.Seconds, 1)
		local at = leap.From:Lerp(leap.To, u) + Vector3.new(0, 4 * pounce.Height * u * (1 - u), 0)
		local forward = Vector3.new(-math.sin(enemy.Yaw), 0, -math.cos(enemy.Yaw)) * (pounce.Claws or CLAWS) + Vector3.new(0, 2.5, 0)
		local before = Vector3.new(enemy.X, enemy.Y, enemy.Z) + forward
		local path = at + forward - before
		enemy.X, enemy.Y, enemy.Z = at.X, at.Y, at.Z
		if not leap.Hit then
			for _, p in ipairs(prey) do
				-- Nearest it came to them on the way here, not only where it is now.
				local along = math.clamp((p.Position - before):Dot(path) / math.max(path:Dot(path), 0.01), 0, 1)
				if (p.Position - before - path * along).Magnitude <= pounce.Reach then
					leap.Hit = true
					if now >= (safeUntil[p.Player] or 0) then
						safeUntil[p.Player] = now + HIT_GRACE
						strike(p, enemy.Damage * pounce.DamageScale, before)
					end
					break
				end
			end
		end
		if u >= 1 then
			leapPhase(enemy, leap, Phase.Land, poses.LandSeconds, now)
			if enemy.Boss then
				BossBrain.Landed(enemy, now, bossTools)
			end
		end
	elseif age >= leap.Seconds then
		enemy.Leap = nil
		enemy.Leaps = (enemy.Leaps or 0) + 1
		enemy.NextSwingAt = math.max(enemy.NextSwingAt, now + 0.25)
	elseif leap.Phase == Phase.Knocked then
		-- Drops, and slides on a little the way it was going.
		local at = leap.From:Lerp(leap.To, 1 - math.exp(-3 * age))
		local ground = groundBelow(at.X, enemy.Y, at.Z) or leap.To.Y
		enemy.X, enemy.Z = at.X, at.Z
		enemy.Y = math.max(ground, leap.From.Y - 30 * age * age)
	end
end

--[[ A bullet or a blast has hit it. In the air, that brings it down. ]]
function EnemyService.KnockDown(enemy: Enemy): boolean
	local leap = enemy.Leap
	local poses = EnemyAnimation.Get(enemy.Kind).Pounce
	local now = os.clock()
	if not leap or not poses or enemies[enemy.Id] ~= enemy
		or not (leap.Phase == EnemyNet.Leap.Fly
			or leap.Phase == EnemyNet.Leap.Land and now - leap.At < LATE_SHOT)
	then
		return false
	end
	local stagger = (enemy.Definition.Pounce :: EnemyConfig.Pounce).Stagger
	if stagger then
		-- Too big for one bullet to stop. And once it is down it has landed.
		if leap.Phase ~= EnemyNet.Leap.Fly or leap.Health - enemy.Health < enemy.MaxHealth * stagger then
			return false
		end
		enemy.Open = STUNNED
	end
	local here = Vector3.new(enemy.X, enemy.Y, enemy.Z)
	local left = Vector3.new(leap.To.X - here.X, 0, leap.To.Z - here.Z)
	leap.From = here
	leap.To = here + (if left.Magnitude > 5 then left.Unit * 5 else left)
	leapPhase(enemy, leap, EnemyNet.Leap.Knocked, poses.KnockedSeconds, now)
	return true
end

-- A boss in his lair walks no nearer than this, which is where he can slam.
local CLOSE_ENOUGH = 10

-- What BossBrain may use of this module.
bossTools = {
	Push = function(op, id, a, b, c, d)
		EnemyNet.Push(events, op, id, a, b, c, d)
	end,
	Hurt = function(p, amount, now, from, burstOf)
		-- A grenade or a slam always counts, or a goblin's shot just before would
		-- save you from it.
		if not burstOf or now >= (safeUntil[p.Player] or 0) or safeFrom[p.Player] == burstOf then
			safeUntil[p.Player] = now + HIT_GRACE
			safeFrom[p.Player] = burstOf or 0
			strike(p, amount, from)
		end
	end,
	Siege = function(amount)
		if siegeHandler then
			siegeHandler(amount)
		end
	end,
	Face = face,
	Speed = speedOf,
	Lane = function(enemy, s, lane)
		return lanePoint(enemy.Road, s, lane)
	end,
	Ground = groundBelow,
	RoadLength = function(enemy)
		return enemy.Road.Length
	end,
	RoadY = function(enemy, s)
		return (roadAt(enemy.Road, s)).Y
	end,
	Back = function(enemy)
		-- To its own road. A boss keeps to the main street.
		local best = math.huge
		for i, point in ipairs(enemy.Road.Points) do
			local distance = (point.P - Vector2.new(enemy.X, enemy.Z)).Magnitude
			if distance < best then
				best, enemy.S = distance, (i - 1) * STEP
			end
		end
		enemy.State = "Return"
	end,
	Leap = function(enemy, p, now)
		local dx, dz = p.Position.X - enemy.X, p.Position.Z - enemy.Z
		return math.abs(p.Position.Y - 3 - enemy.Y) <= MAX_CHASE_HEIGHT and tryLeap(enemy, now, p, math.sqrt(dx * dx + dz * dz))
	end,
	Cast = function(enemy, from, target, chase, damage, reach, look)
		local goal = if target then nil else BossKit.WardPoint()
		local start = Vector3.new(enemy.X, from.Y, enemy.Z)
		-- Not through a wall it is up against.
		from = if Workspace:Raycast(start, from - start, worldParams) then start else from
		local skull: Skull = {
			Id = freeId(), X = from.X, Y = from.Y, Z = from.Z, Yaw = enemy.Yaw,
			Direction = ((goal or (target :: Prey).Position) - from).Unit, Target = if target then target.Player else nil, Goal = goal,
			Damage = damage, Reach = reach, EndsAt = os.clock() + chase.Seconds, Chase = chase,
			Style = enemy.TypeNumber + look,
		}
		skulls[skull.Id] = skull
		EnemyNet.Push(events, EnemyNet.Op.Skull, skull.Id, from.X, from.Y, from.Z, skull.Style)
	end,
	Count = function(kind)
		return EnemyService.CountKind(kind)
	end,
	Alive = function(enemy)
		return enemies[enemy.Id] == enemy
	end,
	Remove = remove,
	Prowl = function() end, -- set further down, once they can be
	Walk = function() end,
	World = worldParams,
}

-- What SpellBrain may use of this module.
local spellTools: SpellBrain.Tools = {
	Push = bossTools.Push,
	Face = face,
	Lane = bossTools.Lane,
	Ground = groundBelow,
	RoadLength = bossTools.RoadLength,
	Count = function(owner)
		local own, all = 0, 0
		for _, enemy in pairs(enemies) do
			if enemy.Owner then
				all += 1
				if enemy.Owner == owner then
					own += 1
				end
			end
		end
		return own, all
	end,
	World = worldParams,
}

--========================================================================
-- Thrown: over the wall from a catapult, then on to the castle from there
--========================================================================

-- Every stretch of street with nothing above it. Measured once, at the start.
local landings: { CatapultBrain.Landing } = {}
-- Not on the castle's doorstep, and not outside the front wall.
local LANDING_FROM_GATE, LANDING_Z = 75, 108
-- They come down this far from someone, on the castle's side of them if they can.
local LANDING_NEAR, LANDING_FAR = 20, 75

local function surveyLandings()
	for _, road in ipairs(roads) do
		if not road.Entry.Exact then
			for i, point in ipairs(road.Points) do
				local at = Vector3.new(point.P.X, point.Y, point.P.Y)
				local sky = Workspace:Raycast(at + Vector3.new(0, 160, 0), Vector3.new(0, -170, 0), worldParams)
				if at.Z > LANDING_Z and (at - WaveConfig.WardPosition).Magnitude > LANDING_FROM_GATE
					and sky and math.abs(sky.Position.Y - at.Y) < 1.5
				then
					table.insert(landings, { Position = at, Road = road, S = (i - 1) * STEP })
				end
			end
		end
	end
end

local function arcOf(config: EnemyConfig.Thrower, from: Vector3, to: Vector3): number
	return config.Arc + config.ArcPerStud * (to - from).Magnitude
end

local function arcAt(from: Vector3, to: Vector3, height: number, u: number): Vector3
	return from:Lerp(to, u) + Vector3.new(0, 4 * height * u * (1 - u), 0)
end

--[[ Would they get there without hitting a tower or a roof? ]]
local function arcClear(from: Vector3, to: Vector3, height: number): boolean
	local last = arcAt(from, to, height, 0.05)
	for i = 1, 10 do
		local at = arcAt(from, to + Vector3.new(0, 1.5, 0), height, 0.05 + 0.095 * i)
		if Workspace:Raycast(last, at - last, worldParams) then
			return false
		end
		last = at
	end
	return true
end

local throwTools: CatapultBrain.Tools = {
	Swing = function(enemy)
		EnemyNet.Push(events, EnemyNet.Op.Swing, enemy.Id)
	end,
	Lane = bossTools.Lane,
	Speed = speedOf,
	Free = function(slot)
		for _, enemy in pairs(enemies) do
			if enemy.Machine and enemy.Machine.Slot == slot then
				return false
			end
		end
		return true
	end,
	Landing = function(from)
		local prey = livingPlayers()
		local someone = if #prey > 0 then prey[random:NextInteger(1, #prey)].Position else nil
		local ward = WaveConfig.WardPosition
		local good = {}
		for _, landing in ipairs(landings) do
			if someone then
				local gap = (landing.Position - someone).Magnitude
				if gap >= LANDING_NEAR and gap <= LANDING_FAR and (landing.Position - ward).Magnitude < (someone - ward).Magnitude then
					table.insert(good, landing)
				end
			end
		end
		local config = (EnemyConfig.Get("Catapult") :: any).Thrower
		for try = 1, 8 do
			-- Anywhere in the town will do if there is nowhere near them.
			local list = if #good > 0 and try <= 5 then good else landings
			local landing = list[random:NextInteger(1, math.max(#list, 1))]
			if landing and arcClear(from, landing.Position, arcOf(config, from, landing.Position)) then
				return landing
			end
		end
		return nil
	end,
}

local function throw(order: CatapultBrain.Throw, now: number)
	local owner: Enemy = order.Owner
	-- Broken before it let go, or the field is full.
	if enemies[owner.Id] ~= owner or alive >= WaveConfig.MaxAliveFor(RunPhase.TeamSize()) then
		return
	end
	local config = owner.Definition.Thrower :: EnemyConfig.Thrower
	local options = table.clone(owner.Options)
		options.Elite = nil
	options.At, options.InAir = order.From, true
	local enemy = EnemyService.Spawn(order.Kind, options)
	if not enemy then
		return
	end
	local to = order.To.Position
	local seconds = config.FlightSeconds + config.SecondsPerStud * (to - order.From).Magnitude
	enemy.Road, enemy.S = order.To.Road, order.To.S
	enemy.Yaw = math.atan2(order.From.X - to.X, order.From.Z - to.Z)
	enemy.Thrown = { At = now, Seconds = seconds, From = order.From, To = order.To, Height = arcOf(config, order.From, to), Down = false }
	EnemyNet.Push(events, EnemyNet.Op.Leap, enemy.Id, EnemyNet.Leap.Thrown, seconds)
end

local function stepThrown(enemy: Enemy, thrown: Thrown, now: number)
	local age = now - thrown.At
	local poses = EnemyAnimation.Get(enemy.Kind).Thrown
	local landSeconds = if poses then poses.LandSeconds else 0.5
	if thrown.Down then
		if age >= landSeconds then
			enemy.Thrown = nil
		end
		return
	end
	local u = math.min(age / thrown.Seconds, 1)
	local at = arcAt(thrown.From, thrown.To.Position, thrown.Height, u)
	enemy.X, enemy.Y, enemy.Z = at.X, at.Y, at.Z
	if u >= 1 then
		thrown.Down, thrown.At = true, now
		EnemyNet.Push(events, EnemyNet.Op.Leap, enemy.Id, EnemyNet.Leap.Down, landSeconds)
	end
end

--[[ How many of a kind are on the field. ]]
function EnemyService.CountKind(kind: string): number
	local count = 0
	for _, enemy in pairs(enemies) do
		if enemy.Kind == kind then
			count += 1
		end
	end
	return count
end

--[[ Moves toward a point, round whatever is in the way. ]]
local function walk(enemy: Enemy, x: number, z: number, now: number, dt: number)
	local dx, dz = x - enemy.X, z - enemy.Z
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance > 0.3 then
		dx, dz = wayRound(enemy, dx, dz, distance, now)
		local move = math.min(distance, speedOf(enemy) * dt)
		enemy.X += dx / distance * move
		enemy.Z += dz / distance * move
		face(enemy, dx, dz, dt)
	end
end

bossTools.Walk = walk

--[[ A boss at home between moves: toward the nearest of them, but never far from
     his post, and back to it once they have gone. ]]
function bossTools.Prowl(enemy: Enemy, now: number, dt: number, prey: { Prey })
	local lair, post = enemy.Lair :: Lair, enemy.Post :: Vector3
	local nearest: Prey?, best = nil, math.huge
	for _, p in ipairs(prey) do
		local gap = (p.Position - Vector3.new(enemy.X, enemy.Y, enemy.Z)).Magnitude
		if gap < best then
			nearest, best = p, gap
		end
	end
	if not nearest then
		walk(enemy, post.X, post.Z, now, dt)
		return
	end
	local out = Vector3.new(nearest.Position.X - post.X, 0, nearest.Position.Z - post.Z)
	if out.Magnitude > lair.Leash then
		out = out.Unit * lair.Leash
	end
	if best > CLOSE_ENOUGH then
		walk(enemy, post.X + out.X, post.Z + out.Z, now, dt)
	end
	face(enemy, nearest.Position.X - enemy.X, nearest.Position.Z - enemy.Z, dt)
end

local function step(enemy: Enemy, now: number, dt: number, prey: { Prey })
	local lair = enemy.Lair
	if lair then
		-- Whatever is outside the ring is none of its business.
		local inside, anyone = {}, false
		for _, p in ipairs(prey) do
			-- Nor is a pet in there by itself. Players come first in the list.
			if inLair(lair, p.Position, 0) and (not (p :: any).Pet or anyone) then
				anyone = true
				table.insert(inside, p)
			end
		end
		prey = inside
	end
	if enemy.Thrown then
		stepThrown(enemy, enemy.Thrown, now)
		return
	end
	if enemy.Boss then
		if enemy.Leap then
			stepLeap(enemy, enemy.Leap, now, dt, prey)
		else
			BossBrain.Step(enemy, now, dt, prey, bossTools)
		end
		return
	elseif enemy.Master then
		BossBrain.StepPuppet(enemy, now, dt, prey, bossTools)
		return
	end
	if enemy.Definition.Thrower then
		CatapultBrain.Step(enemy, now, dt, throwTools)
		return
	end
	local leap = enemy.Leap
	if leap then
		stepLeap(enemy, leap, now, dt, prey)
		return
	end
	if now < (enemy.SolidUntil or 0) then
		return
	end
	if enemy.Magic and SpellBrain.Step(enemy, now, dt, prey, spellTools) then
		return
	end
	if now >= enemy.ThinkAt then
		think(enemy, now, prey)
	end
	local ranged = enemy.Definition.Ranged
	local burst = ranged and EnemyAnimation.Get(enemy.Kind).Burst
	if ranged and enemy.LandAt and enemy.LandOn and enemy.Fired > 0 then
		-- Mid-burst the aim only creeps after them.
		for _, p in ipairs(prey) do
			if p.Player == enemy.LandOn and enemy.Aim then
				local gap = p.Position - enemy.Aim
				local most = (ranged.Track or 0) * dt
				enemy.Aim = if gap.Magnitude <= most then p.Position else enemy.Aim + gap.Unit * most
			end
		end
	elseif ranged and enemy.LandAt and enemy.LandOn and now < enemy.LandAt - ranged.AimLock then
		for _, p in ipairs(prey) do
			if p.Player == enemy.LandOn then
				enemy.Aim = if ranged.Lob then lobAim(enemy, p, ranged.Lob) else gunAim(enemy, p, ranged.Sharp or 0, now)
			end
		end
	end
	-- Bursts go up to a tick early. The client holds each shot back until the gun
	-- kicks, and it can only do that if it hears in time.
	local early = if burst then 1 / EnemyNet.Rate else 0
	while enemy.LandAt and now + early >= enemy.LandAt do
		land(enemy, now, prey)
	end

	local goalX, goalZ = enemy.X, enemy.Z
	if enemy.State == "Chase" then
		for _, p in ipairs(prey) do
			if p.Player == enemy.Target then
				local dx, dz = p.Position.X - enemy.X, p.Position.Z - enemy.Z
				if tryLeap(enemy, now, p, math.sqrt(dx * dx + dz * dz)) then
					return
				end
				local close = math.sqrt(dx * dx + dz * dz) <= enemy.Definition.AttackRange * 0.85
				-- A gun needs a clear line. Keep walking until there is one.
				if close and ranged and not enemy.LandAt and now >= enemy.NextSwingAt then
					close = canSee(enemy, p.Position)
				end
				if close then
					face(enemy, dx, dz, dt)
					local chase = ranged and ranged.Chase
					if not chase or huntedBy(p.Player) < chase.MaxPerPlayer then
						swing(enemy, now, p.Player)
					end
				elseif enemy.Y - p.Position.Y < MAX_CHASE_HEIGHT then
					goalX, goalZ = p.Position.X, p.Position.Z
				else
					giveUp(enemy, now) -- up on the wall and out of range: march on, do not walk off it
				end
				break
			end
		end
	elseif lair then
		local post = enemy.Post :: Vector3
		goalX, goalZ = post.X, post.Z
		local prize = lair.Raid and enemy.Prize
		if prize and (post.X - enemy.X) ^ 2 + (post.Z - enemy.Z) ^ 2 < 16 then
			face(enemy, prize.X - enemy.X, prize.Z - enemy.Z, dt)
			swing(enemy, now, nil)
			goalX, goalZ = enemy.X, enemy.Z
		end
	else
		if enemy.S >= enemy.Road.Length - WaveConfig.SiegeReach then
			enemy.State = "Siege"
			swing(enemy, now, nil)
		end
		goalX, goalZ = lanePoint(enemy.Road, enemy.S + 6, enemy.Lane)
		-- Jostled a little, it stays put rather than shuffling back and forth.
		enemy.Stood = enemy.State == "Siege" and enemy.S >= enemy.Road.Length - 1 - enemy.Stand - (if enemy.Stood then 2.5 else 0)
		if enemy.Stood then
			local out = WaveConfig.WardFacing
			face(enemy, -out.X, -out.Z, dt)
			goalX, goalZ = enemy.X, enemy.Z
		end
	end

	-- Planted while a blow is in the air.
	if not enemy.LandAt then
		-- On the inside of a sharp corner the way ahead is where it already stands,
		-- and it would stop there for good. So the road always moves on a little.
		if enemy.State == "March" then
			local x, z = lanePoint(enemy.Road, enemy.S, enemy.Lane)
			if (x - enemy.X) ^ 2 + (z - enemy.Z) ^ 2 < 200 then
				enemy.S = math.min(enemy.S + 0.35 * speedOf(enemy) * dt, enemy.Road.Length)
			end
		end
		local dx, dz = goalX - enemy.X, goalZ - enemy.Z
		local distance = math.sqrt(dx * dx + dz * dz)
		if distance > 0.3 then
			if enemy.State == "Chase" or enemy.State == "Return" or lair then
				dx, dz = wayRound(enemy, dx, dz, distance, now)
			end
			local move = math.min(distance, speedOf(enemy) * dt)
			enemy.X += dx / distance * move
			enemy.Z += dz / distance * move
			face(enemy, dx, dz, dt)
		end
	end
end

--[[
	Elbow room, then keep everyone on the road. Uses a grid so each enemy only
	looks at its neighbours.
]]
local GRID = 4

--[[ The castle gate is shut. A crowd shoving from behind must not push anyone through it. ]]
local function holdAtGate(enemy: Enemy)
	local gate, out = WaveConfig.WardPosition, WaveConfig.WardFacing
	local dx, dz = enemy.X - gate.X, enemy.Z - gate.Z
	local gap = dx * out.X + dz * out.Z
	local least = WaveConfig.GateGap + enemy.Radius
	if gap < least and gap > -25 and math.abs(dx * out.Z - dz * out.X) < WaveConfig.WardSize.X and math.abs(enemy.Y - gate.Y) < 16 then
		enemy.X += out.X * (least - gap)
		enemy.Z += out.Z * (least - gap)
	end
end

local function settle(dt: number, prey: { Prey })
	local cells: { [number]: { Enemy } } = {}
	for _, enemy in pairs(enemies) do
		if inTheAir(enemy) then
			continue
		end
		local key = math.floor(enemy.X / GRID) * 8192 + math.floor(enemy.Z / GRID)
		local cell = cells[key]
		if cell then
			table.insert(cell, enemy)
		else
			cells[key] = { enemy }
		end
	end

	for _, enemy in pairs(enemies) do
		if inTheAir(enemy) then
			continue
		end
		local cx, cz = math.floor(enemy.X / GRID), math.floor(enemy.Z / GRID)
		local pushX, pushZ = 0, 0
		for gx = cx - 1, cx + 1 do
			for gz = cz - 1, cz + 1 do
				for _, other in ipairs(cells[gx * 8192 + gz] or {}) do
					-- A crowd parts round a boss or a catapult and never shoves it.
					-- Someone a floor up in the siege tower is not in the way.
					if other ~= enemy and not enemy.Boss and not enemy.Machine and math.abs(other.Y - enemy.Y) < 5 then
						local dx, dz = enemy.X - other.X, enemy.Z - other.Z
						local distance = math.sqrt(dx * dx + dz * dz)
						local want = enemy.Radius + other.Radius
						if distance < want then
							if distance < 0.05 then
								dx, dz, distance = enemy.Id - other.Id, 0.5, math.abs(enemy.Id - other.Id) + 0.5
							end
							local push = (want - distance) / want / distance
							pushX += dx * push
							pushZ += dz * push
						end
					end
				end
			end
		end
		local strength = math.min(1, 7 * dt)
		enemy.X += math.clamp(pushX * 1.6, -2, 2) * strength
		enemy.Z += math.clamp(pushZ * 1.6, -2, 2) * strength

		local standoff = enemy.Definition.Standoff
		if standoff and enemy.State == "Chase" then
			for _, p in ipairs(prey) do
				local dx, dz = enemy.X - p.Position.X, enemy.Z - p.Position.Z
				local distance = math.sqrt(dx * dx + dz * dz)
				if distance < standoff and distance > 0.05 and math.abs(p.Position.Y - enemy.Y) < 8 then
					local out = (standoff - distance) / distance * math.min(1, 9 * dt)
					local toX, toZ = enemy.X + dx * out, enemy.Z + dz * out
					-- Never through a wall it is backed up against.
					local from = Vector3.new(enemy.X, enemy.Y + 2.5, enemy.Z)
					if not Workspace:Raycast(from, Vector3.new(dx, 0, dz) / distance * 2.5, worldParams) then
						enemy.X, enemy.Z = toX, toZ
					end
				end
			end
		end

		-- Bosses that came together do not stand in each other. No crowd ever moves one.
		if enemy.Boss then
			for _, other in pairs(enemies) do
				if other ~= enemy and other.Boss and not inTheAir(other) and other.Lair == enemy.Lair and not (enemy.Group and enemy.Group == other.Group) then
					local dx, dz = enemy.X - other.X, enemy.Z - other.Z
					local distance = math.sqrt(dx * dx + dz * dz)
					local want = enemy.Radius + other.Radius
					if distance < want then
						if distance < 0.05 then
							dx, dz, distance = enemy.Id - other.Id, 0.5, math.abs(enemy.Id - other.Id) + 0.5
						end
						local out = (want - distance) / distance * math.min(1, 2 * dt)
						if not Workspace:Raycast(Vector3.new(enemy.X, enemy.Y + 3, enemy.Z), Vector3.new(dx, 0, dz) / distance * (enemy.Radius + 1), worldParams) then
							enemy.X += dx * out
							enemy.Z += dz * out
						end
					end
				end
			end
		end

		if enemy.State ~= "Chase" and not enemy.Lair then
			local a, b, t = roadAt(enemy.Road, enemy.S)
			local centre = a.P:Lerp(b.P, t)
			local dx, dz = enemy.X - centre.X, enemy.Z - centre.Y
			local gained = dx * a.Along.X + dz * a.Along.Y
			if enemy.State == "March" then
				gained = math.max(gained, 0) -- never back: see the corners in `step`
			end
			enemy.S = math.clamp(enemy.S + gained, 0, enemy.Road.Length)
			local off = dx * a.Side.X + dz * a.Side.Y
			local low, high = -a.Left, a.Right
			if off >= low and off <= high then
				if enemy.State == "Return" then
					enemy.State = "March"
					enemy.Lane = if off < 0 then off / a.Left else off / a.Right
				end
			elseif enemy.State ~= "Return" then
				local fix = math.clamp(off, low, high) - off
				enemy.X += a.Side.X * fix
				enemy.Z += a.Side.Y * fix
			end
		end

		holdAtGate(enemy)

		-- Climbs and drops are eased, so steps read as steps and not teleports.
		local ground = heightAt(enemy.X, enemy.Y, enemy.Z)
		enemy.Y += (ground - enemy.Y) * math.min(1, 12 * dt)
	end
end

local function send()
	local moved = Remotes.Get("EnemyMoved") :: any
	local happened = Remotes.Get("EnemyEvents") :: RemoteEvent

	if #events > 0 then
		local batch = events
		events = {}
		happened:FireAllClients(batch)
	end
	local list = {}
	for _, enemy in pairs(enemies) do
		table.insert(list, enemy)
	end
	for _, skull in pairs(skulls) do
		table.insert(list, skull :: any)
	end
	for _, packet in ipairs(EnemyNet.PackMoves(list :: any)) do
		moved:FireAllClients(packet)
	end
end

--========================================================================
-- Bodies
--========================================================================

--[[
	Clients cannot see ServerStorage, so copies of the sculpted bodies are put in
	ReplicatedStorage while the game runs. The originals are never touched.
]]
local function shareBodies()
	local old = ReplicatedStorage:FindFirstChild("EnemyBodies")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "EnemyBodies"

	local models = ServerStorage:FindFirstChild("EnemyModels")
	-- A boss with stages has a body for each: Alpha, Alpha_2 and Alpha_3.
	local wanted: { { string } } = {}
	for _, kind in ipairs(WaveConfig.Order) do
		table.insert(wanted, { kind, kind })
		for stage = 2, 3 do
			local name = kind .. "_" .. stage
			if models and models:FindFirstChild(name) then
				table.insert(wanted, { kind, name })
			end
		end
	end
	for _, entry in ipairs(wanted) do
		local kind, name = entry[1], entry[2]
		local template = models and models:FindFirstChild(name)
		local definition = EnemyConfig.Get(kind)
		if template and template:IsA("Model") and template.PrimaryPart and definition then
			local body = template:Clone()
			body:SetAttribute("Rig", kind)
			for _, part in ipairs(body:GetDescendants()) do
				if part:IsA("BasePart") then
					part.Anchored = false
					part.CanCollide = false
					part.CanTouch = false
					part.CanQuery = false
					part.Massless = true
				end
			end
			-- Every piece that casts a shadow is drawn twice, and there may be 150 of these.
			if not definition.Boss then
				local casting: { BasePart } = {}
				for _, part in ipairs(body:GetDescendants()) do
					if part:IsA("BasePart") and part.CastShadow and part ~= body.PrimaryPart then
						table.insert(casting, part)
					end
				end
				table.sort(casting, function(a, b)
					return a.Size.X * a.Size.Y * a.Size.Z > b.Size.X * b.Size.Y * b.Size.Z
				end)
				for i = WaveConfig.ShadowPieces + 1, #casting do
					casting[i].CastShadow = false
				end
			end
			local root = body.PrimaryPart :: BasePart
			root.Anchored = true
			root.Transparency = 1
			root.CastShadow = false

			-- The one part bullets can hit; the sculpted parts are too fiddly.
			local hitbox = Instance.new("Part")
			hitbox.Name = "Hitbox"
			hitbox.Size = definition.Appearance.Hitbox
			hitbox.Transparency = 1
			hitbox.CanCollide = false
			hitbox.CanTouch = false
			hitbox.CanQuery = true
			hitbox.CastShadow = false
			hitbox.Massless = true
			local weld = Instance.new("Weld")
			weld.C0 = CFrame.new(definition.Appearance.HitboxOffset or Vector3.zero)
			weld.Part0 = root
			weld.Part1 = hitbox
			weld.Parent = hitbox
			hitbox.Parent = body
			body:SetAttribute("Whole", #body:GetDescendants()) -- so a player can tell it has all arrived
			body.Parent = folder
		else
			log:Warn("ServerStorage.EnemyModels.%s is missing; it will be invisible", kind)
		end
	end
	folder.Parent = ReplicatedStorage
end

--========================================================================
-- Start
--========================================================================

local started = false

function EnemyService.Start()
	if started then
		return
	end
	started = true

	shareBodies()
	ignoreCharacters()
	for _, entry in ipairs(WaveConfig.Routes) do
		table.insert(roads, surveyRoad(entry))
	end
	surveyLandings()

	Players.PlayerRemoving:Connect(function(player)
		safeUntil[player] = nil
		safeFrom[player] = nil
	end)

	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(1 / EnemyNet.Rate)
			local now = os.clock()
			local dt = math.min(now - last, 0.25)
			last = now

			ignoreCharacters()
			local players = livingPlayers()
			local prey = table.clone(players)
			if petsOut then
				for _, pet in ipairs(petsOut()) do
					table.insert(prey, pet :: any)
				end
			end
			stepGoo(now, prey)
			for _, skull in pairs(table.clone(skulls)) do
				flySkull(skull, now, dt, prey)
			end
			for _, enemy in pairs(table.clone(enemies)) do
				local ok, err = pcall(step, enemy, now, dt, prey)
				if not ok then
					log:Warn("AI error on %s: %s", enemy.Kind, tostring(err))
				end
			end
			-- After the loop above, which may not have enemies added under it.
			BossBrain.Tick(now, prey, bossTools)
			for _, call in ipairs(BossBrain.TakeCalls()) do
				local options = table.clone(call.Options)
				options.S = call.S
				options.At = call.At
				local helper = EnemyService.Spawn(call.Kind, options)
				if helper and call.Done then
					call.Done(helper)
				end
			end
			for _, order in ipairs(CatapultBrain.TakeThrows()) do
				throw(order, now)
			end
			for _, call in ipairs(SpellBrain.TakeCalls(now)) do
				local owner = call.Owner
				-- He may have been killed in the middle of it.
				if enemies[owner.Id] == owner then
					local options = table.clone(owner.Options)
		options.Elite = nil
					options.S, options.Owner, options.At = owner.S, owner, call.Position
					local risen = EnemyService.Spawn(call.Kind, options)
					if risen then
						SpellBrain.Announce(risen, "Rise", spellTools)
					end
				end
			end
			settle(dt, players)
			send()
		end
	end)

	log:Info("started (%d roads, %d landings)", #roads, #landings)
end

return EnemyService
