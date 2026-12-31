--!strict
--[[
	BossKit — what every boss's brain uses: starting a move, walking the road, stages,
	and the things a boss leaves behind it that outlive whoever sent them.

	  Shell   lands somewhere at a set time and hurts whoever is near
	  Wave    a shockwave running out along the ground. Jump it
	  Burn    a patch of ground that hurts for as long as you stand in it
	  Call    helpers, for EnemyService to spawn

	A brain owns one boss. This owns what is lying about.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local EnemyAnimation = require(Modules.EnemyAnimation)
local EnemyNet = require(Modules.EnemyNet)
local WaveConfig = require(Config.WaveConfig)

local random = Random.new()

local BossKit = {}

export type Prey = { Player: Player, Root: BasePart, Humanoid: Humanoid, Position: Vector3 }

--[[ What EnemyService lends a brain. ]]
export type Tools = {
	Push: (op: number, id: number, a: number?, b: number?, c: number?, d: number?) -> (),
	Hurt: (p: Prey, amount: number, now: number, from: Vector3, burstOf: number?) -> (),
	Siege: (amount: number) -> (),
	Face: (enemy: any, dx: number, dz: number, dt: number) -> (),
	Speed: (enemy: any) -> number,
	Lane: (enemy: any, s: number, lane: number) -> (number, number),
	RoadY: (enemy: any, s: number) -> number,
	Ground: (x: number, y: number, z: number) -> number?,
	RoadLength: (enemy: any) -> number,
	Prowl: (enemy: any, now: number, dt: number, prey: { Prey }) -> (),
	-- Toward a point, round whatever is in the way.
	Walk: (enemy: any, x: number, z: number, now: number, dt: number) -> (),
	-- It has been away from the road: head for the nearest bit of it.
	Back: (enemy: any) -> (),
	-- Crouches to leap at someone. False if it cannot from here.
	Leap: (enemy: any, p: Prey, now: number) -> boolean,
	-- A fireball that hunts someone, or flies at the ward if there is no target.
	Cast: (enemy: any, from: Vector3, target: Prey?, chase: any, damage: number, reach: number, look: number) -> (),
	Count: (kind: string) -> number,
	Alive: (enemy: any) -> boolean,
	Remove: (enemy: any) -> (),
	World: RaycastParams,
}

export type State = {
	Move: string?, At: number, Fired: number,
	Target: Player?, Aim: Vector3?, -- no Target means the ward
	Rate: number, Angry: boolean, Arrived: boolean,
	RestUntil: number, ReadyAt: { [string]: number },
	WardNext: boolean,
	Stage: number,
	Shield: boolean, -- nothing hurts it while it changes from one stage to the next
	Data: any, -- whatever else its own brain wants to remember
}

type Shell = { LandAt: number, Position: Vector3, Damage: number, Radius: number, Burn: number?, BurnDamage: number? }
type Wave = {
	From: Vector3, At: number, Speed: number, Reach: number, Damage: number,
	Done: { [Player]: boolean }, InAir: { [Player]: number },
}
type Burn = { Position: Vector3, Radius: number, Until: number, Damage: number, Next: { [Player]: number } }
local shells: { Shell } = {}
local waves: { Wave } = {}
local burns: { Burn } = {}

export type Call = { Kind: string, S: number, At: Vector3?, Options: any, Done: ((any) -> ())? }
local calls: { Call } = {}

-- Events go this much early, so the client can wait for the right frame.
BossKit.Early = 1 / EnemyNet.Rate
-- A root stands about 3 up. Higher than this and the shockwave goes under.
local JUMPED = 4.2
-- A jump still counts this long after, because what we see of players is late.
local JUMP_GRACE = 0.2
-- How often a burning patch bites.
local BURN_EVERY = 0.5
-- A shockwave sent as it starts would be drawn late, so it starts a moment after.
local WAVE_DELAY = 0.08

function BossKit.New(): State
	return {
		Move = nil, At = 0, Fired = 0, Target = nil, Aim = nil,
		Rate = 1, Angry = false, Arrived = false,
		RestUntil = 0, ReadyAt = {}, WardNext = true,
		Stage = 1, Shield = false, Data = {},
	}
end

--[[ Starts a move, and tells everyone. ]]
function BossKit.Begin(enemy: any, boss: State, move: string, target: Player?, now: number, tools: Tools)
	boss.Move, boss.Target = move, target
	boss.At, boss.Fired, boss.Aim = now, 0, nil
	local number = table.find(EnemyAnimation.MoveOrder, move) :: number
	tools.Push(EnemyNet.Op.Act, enemy.Id, number, boss.Rate, if boss.Angry then math.max(boss.Stage - 1, 1) else 0)
end

--[[ How long that move takes, at normal speed. ]]
function BossKit.Seconds(enemy: any, move: string): number
	return (EnemyAnimation.Get(enemy.Kind).Moves :: any)[move].Seconds
end

function BossKit.Here(enemy: any): Vector3
	return Vector3.new(enemy.X, enemy.Y, enemy.Z)
end

function BossKit.Find(prey: { Prey }, player: Player?): Prey?
	for _, p in ipairs(prey) do
		if p.Player == player then
			return p
		end
	end
	return nil
end

-- Pets are not worth a boss's time while a player is this close, or when they are further off than this.
local BOTHERS = 40

--[[ Who a boss picks its next target from. Its blows still hit any pet in the way. ]]
function BossKit.Worth(enemy: any, prey: { Prey }): { Prey }
	local players, all = {}, {}
	local near = false
	for _, p in ipairs(prey) do
		local gap = (p.Position - BossKit.Here(enemy)).Magnitude
		if not (p :: any).Pet then
			near = near or gap <= BOTHERS
			table.insert(players, p)
			table.insert(all, p)
		elseif gap <= BOTHERS then
			table.insert(all, p)
		end
	end
	return if near then players else all
end

--[[ Whoever is nearest, and how far off across the ground. ]]
function BossKit.Nearest(enemy: any, prey: { Prey }): (Prey?, number)
	local best: Prey?, gap = nil, math.huge
	for _, p in ipairs(BossKit.Worth(enemy, prey)) do
		local dx, dz = p.Position.X - enemy.X, p.Position.Z - enemy.Z
		local away = math.sqrt(dx * dx + dz * dz)
		if away < gap then
			best, gap = p, away
		end
	end
	return best, gap
end

--[[ Someone at random within reach, so a whole team is kept busy. ]]
function BossKit.Anyone(enemy: any, prey: { Prey }, range: number): Prey?
	local near = {}
	for _, p in ipairs(BossKit.Worth(enemy, prey)) do
		if (p.Position - BossKit.Here(enemy)).Magnitude <= range then
			table.insert(near, p)
		end
	end
	return if #near > 0 then near[random:NextInteger(1, #near)] else nil
end

--[[ Is there open air between two points? ]]
function BossKit.Sees(from: Vector3, to: Vector3, tools: Tools): boolean
	return Workspace:Raycast(from, to - from, tools.World) == nil
end

--[[ Somewhere on the ward, and the damage one shot of several does to it. ]]
function BossKit.HitWard(enemy: any, siege: number, shots: number, tools: Tools): Vector3
	tools.Siege(siege * enemy.Damage / shots)
	return BossKit.WardPoint()
end

function BossKit.WardPoint(): Vector3
	local out = WaveConfig.WardFacing
	return WaveConfig.WardPosition + Vector3.new(-out.Z, 0, out.X) * random:NextNumber(-6, 6)
		+ Vector3.new(0, random:NextNumber(-5, 3), 0)
end

--[[ Where someone will be in `seconds`, near enough, on the ground. ]]
function BossKit.Lead(p: Prey, seconds: number, tools: Tools): Vector3
	local v = p.Root.AssemblyLinearVelocity
	local lead = Vector3.new(v.X, 0, v.Z) * seconds
	-- Someone on a grapple would otherwise be led clean across town.
	if lead.Magnitude > 16 then
		lead = lead.Unit * 16
	end
	local x, z = p.Position.X + lead.X, p.Position.Z + lead.Z
	return Vector3.new(x, tools.Ground(x, p.Position.Y - 3, z) or p.Position.Y - 3, z)
end

--[[ On down the middle of the road. True once it is at the gate. ]]
function BossKit.March(enemy: any, reach: number, now: number, dt: number, tools: Tools): boolean
	local left = tools.RoadLength(enemy) - reach - (enemy.Back or 0) - enemy.S
	if left <= 0 and enemy.State ~= "Return" then
		enemy.State = "Siege"
		local out = WaveConfig.WardFacing
		tools.Face(enemy, -out.X, -out.Z, dt)
		return true
	end
	if enemy.State == "Return" then
		local x, z = tools.Lane(enemy, enemy.S, enemy.Side or 0)
		tools.Walk(enemy, x, z, now, dt)
		return false
	end
	enemy.State = "March"
	local x, z = tools.Lane(enemy, enemy.S + 6, enemy.Side or 0)
	local dx, dz = x - enemy.X, z - enemy.Z
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance > 0.3 then
		local step = math.min(distance, tools.Speed(enemy) * dt)
		enemy.X += dx / distance * step
		enemy.Z += dz / distance * step
		tools.Face(enemy, dx, dz, dt * 0.5)
	end
	return false
end

--========================================================================
-- Stages
--========================================================================

--[[ Its health cannot go below where the next stage starts until it is in it, so no
     gun is big enough to skip one. EnemyService reads Floor. ]]
function BossKit.SetFloor(enemy: any, stages: { number })
	local at = stages[(enemy.Boss :: State).Stage]
	enemy.Floor = if at then enemy.MaxHealth * at else nil
end

--[[ True when it is time to move on to the next stage. ]]
function BossKit.Beaten(enemy: any): boolean
	return enemy.Floor ~= nil and enemy.Health <= enemy.Floor + 0.5
end

--[[ On to the next stage, with a move that shows it. ]]
function BossKit.Advance(enemy: any, boss: State, stages: { number }, rate: number, move: string, now: number, tools: Tools)
	boss.Stage += 1
	boss.Angry = true
	boss.Shield = true
	boss.Rate = 1 -- the change itself is never hurried
	BossKit.SetFloor(enemy, stages)
	BossKit.Begin(enemy, boss, move, nil, now, tools)
	boss.Rate = rate
	boss.Data.Changing = true
end

--========================================================================
-- What it leaves behind
--========================================================================

--[[ Radius and seconds in one number. EnemyNet.Unpack takes them apart. ]]
local pack = EnemyNet.PackPair

function BossKit.Shell(landAt: number, position: Vector3, damage: number, radius: number, burn: number?, burnDamage: number?)
	table.insert(shells, { LandAt = landAt, Position = position, Damage = damage, Radius = radius, Burn = burn, BurnDamage = burnDamage })
end

--[[ A circle on the ground that fills up, so people can get out of it. ]]
function BossKit.Mark(enemy: any, position: Vector3, radius: number, seconds: number, tools: Tools)
	tools.Push(EnemyNet.Op.Mark, enemy.Id, position.X, position.Y, position.Z, pack(radius, seconds))
end

--[[ `quiet` if the client already knows, from the move. ]]
function BossKit.Wave(enemy: any, from: Vector3, at: number, speed: number, reach: number, damage: number, tools: Tools, quiet: boolean?)
	table.insert(waves, { From = from, At = if quiet then at else at + WAVE_DELAY, Speed = speed, Reach = reach, Damage = damage, Done = {}, InAir = {} })
	if not quiet then
		tools.Push(EnemyNet.Op.Wave, enemy.Id, from.X, from.Y, from.Z, pack(reach, speed))
	end
end

function BossKit.Burn(id: number, position: Vector3, radius: number, seconds: number, damage: number, now: number, tools: Tools)
	table.insert(burns, { Position = position, Radius = radius, Until = now + seconds, Damage = damage, Next = {} })
	tools.Push(EnemyNet.Op.Burn, id, position.X, position.Y, position.Z, pack(radius, seconds))
end

function BossKit.Call(call: Call)
	table.insert(calls, call)
end

function BossKit.Tick(now: number, prey: { Prey }, tools: Tools)
	for i = #shells, 1, -1 do
		local shell = shells[i]
		if now >= shell.LandAt then
			table.remove(shells, i)
			for _, p in ipairs(prey) do
				local gap = p.Position - shell.Position
				local out = math.sqrt(gap.X * gap.X + gap.Z * gap.Z)
				if out <= shell.Radius and gap.Y > -4 and gap.Y < shell.Radius + 2 then
					tools.Hurt(p, shell.Damage * (if out <= shell.Radius * 0.6 then 1 else 0.6), now, shell.Position)
				end
			end
			if shell.Burn then
				BossKit.Burn(0, shell.Position, shell.Radius * 0.8, shell.Burn, shell.BurnDamage or 0, now, tools)
			end
		end
	end

	for i = #waves, 1, -1 do
		local wave = waves[i]
		local radius = (now - wave.At) * wave.Speed
		for _, p in ipairs(prey) do
			local gap = p.Position - wave.From
			local out = math.sqrt(gap.X * gap.X + gap.Z * gap.Z)
			local ground = tools.Ground(p.Position.X, p.Position.Y - 3, p.Position.Z)
			if not ground or p.Position.Y - ground > JUMPED then
				wave.InAir[p.Player] = now
			end
			if not wave.Done[p.Player] and out <= math.min(radius, wave.Reach) then
				wave.Done[p.Player] = true
				local knee = wave.From + Vector3.new(0, 1.5, 0)
				if now - (wave.InAir[p.Player] or 0) > JUMP_GRACE
					and math.abs(gap.Y - 3) < 7
					and not Workspace:Raycast(knee, p.Position - knee, tools.World)
				then
					tools.Hurt(p, wave.Damage, now, wave.From)
				end
			end
		end
		if radius >= wave.Reach then
			table.remove(waves, i)
		end
	end

	for i = #burns, 1, -1 do
		local burn = burns[i]
		if now >= burn.Until then
			table.remove(burns, i)
			continue
		end
		for _, p in ipairs(prey) do
			local gap = p.Position - burn.Position
			-- Off the ground is out of the fire.
			if gap.X * gap.X + gap.Z * gap.Z <= burn.Radius * burn.Radius and gap.Y > -2 and gap.Y < JUMPED
				and now >= (burn.Next[p.Player] or 0)
			then
				-- One bite at a time, however many patches overlap.
				for _, other in ipairs(burns) do
					other.Next[p.Player] = now + BURN_EVERY
				end
				tools.Hurt(p, burn.Damage, now, burn.Position)
			end
		end
	end
end

--[[ Helpers called for since last time, for EnemyService to spawn. ]]
function BossKit.TakeCalls(): { Call }
	local list = calls
	calls = {}
	return list
end

function BossKit.Clear()
	table.clear(shells)
	table.clear(waves)
	table.clear(burns)
	table.clear(calls)
end

return BossKit
