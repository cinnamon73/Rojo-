--!strict
--[[
	BossBrain — how a boss fights. EnemyService runs it in place of the ordinary
	enemy's thinking, for any enemy with a Boss section in EnemyConfig.

	A boss never leaves the road, so nobody can lead it away. One in a lair stays near
	his post there instead, asleep until someone steps inside the ring. It walks at the
	castle and does one thing at a time, standing still while it does it:
	  Rifle   a long burst whose aim creeps after you
	  Lob     grenades, each with a warning circle where it will land
	  Slam    if someone is close. A shockwave runs out from it; jump over it
	  Roar    when it arrives, and when it loses its temper

	Below half health it gets angry: faster, less rest, and it calls for help.

	The moves' timing comes from EnemyAnimation, like every other enemy's.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local EnemyAnimation = require(Modules.EnemyAnimation)
local EnemyConfig = require(Config.EnemyConfig)
local EnemyNet = require(Modules.EnemyNet)
local WaveConfig = require(Config.WaveConfig)

local random = Random.new()

local BossBrain = {}

export type Prey = { Player: Player, Root: BasePart, Humanoid: Humanoid, Position: Vector3 }

--[[ What EnemyService lends it. ]]
export type Tools = {
	Push: (op: number, id: number, a: number?, b: number?, c: number?, d: number?) -> (),
	Hurt: (p: Prey, amount: number, now: number, from: Vector3, burstOf: number?) -> (),
	Siege: (amount: number) -> (),
	Face: (enemy: any, dx: number, dz: number, dt: number) -> (),
	Speed: (enemy: any) -> number,
	Lane: (enemy: any, s: number, lane: number) -> (number, number),
	Ground: (x: number, y: number, z: number) -> number?,
	RoadLength: (enemy: any) -> number,
	Prowl: (enemy: any, now: number, dt: number, prey: { Prey }) -> (),
	World: RaycastParams,
}

export type State = {
	Move: string?, At: number, Fired: number,
	Target: Player?, Aim: Vector3?, -- no Target means the ward
	Rate: number, Angry: boolean, Arrived: boolean,
	RestUntil: number, ReadyAt: { [string]: number },
	WardNext: boolean,
}

type Shell = { LandAt: number, Position: Vector3, Damage: number, Radius: number }
type Wave = {
	From: Vector3, At: number, Speed: number, Reach: number, Damage: number,
	Done: { [Player]: boolean }, InAir: { [Player]: number },
}
local shells: { Shell } = {}
local waves: { Wave } = {}

export type Call = { Kind: string, S: number, At: Vector3?, Options: any }
local calls: { Call } = {}

-- Events go this much early, so the client can wait for the right frame.
local EARLY = 1 / EnemyNet.Rate
-- How high he holds the rifle.
local GUN_HEIGHT = 5.4
-- A root stands about 3 up. Higher than this and the shockwave goes under.
local JUMPED = 4.2
-- A jump still counts this long after, because what we see of players is late.
local JUMP_GRACE = 0.2

function BossBrain.New(): State
	return {
		Move = nil, At = 0, Fired = 0, Target = nil, Aim = nil,
		Rate = 1, Angry = false, Arrived = false,
		RestUntil = 0, ReadyAt = {}, WardNext = true,
	}
end

local function begin(enemy: any, boss: State, move: string, target: Player?, now: number, tools: Tools)
	boss.Move, boss.Target = move, target
	boss.At, boss.Fired, boss.Aim = now, 0, nil
	local number = table.find(EnemyAnimation.MoveOrder, move) :: number
	tools.Push(EnemyNet.Op.Act, enemy.Id, number, boss.Rate, if boss.Angry then 1 else 0)
end

local function here(enemy: any): Vector3
	return Vector3.new(enemy.X, enemy.Y, enemy.Z)
end

local function find(prey: { Prey }, player: Player?): Prey?
	for _, p in ipairs(prey) do
		if p.Player == player then
			return p
		end
	end
	return nil
end

--[[ Somewhere on the ward, and the damage one shot of several does to it. ]]
local function hitWard(enemy: any, config: EnemyConfig.Boss, shots: number, tools: Tools): Vector3
	tools.Siege(config.Siege * enemy.Damage / shots)
	local out = WaveConfig.WardFacing
	return WaveConfig.WardPosition + Vector3.new(-out.Z, 0, out.X) * random:NextNumber(-6, 6)
		+ Vector3.new(0, random:NextNumber(-5, 3), 0)
end

--========================================================================
-- One moment of each move. `t` is seconds into it, at normal speed
--========================================================================

local function rifle(enemy: any, boss: State, config: EnemyConfig.Boss, t: number, early: number, now: number, dt: number, prey: { Prey }, tools: Tools)
	local gun = config.Rifle
	local shot = EnemyAnimation.Get(enemy.Kind).Burst :: any
	local target = find(prey, boss.Target)
	if target then
		if not boss.Aim or t < shot.First - gun.AimLock then
			boss.Aim = target.Position
		elseif boss.Fired > 0 then
			local gap = target.Position - (boss.Aim :: Vector3)
			local most = gun.Track * dt
			boss.Aim = if gap.Magnitude <= most then target.Position else (boss.Aim :: Vector3) + gap.Unit * most
		end
	end
	local aim = boss.Aim
	if aim then
		tools.Face(enemy, aim.X - enemy.X, aim.Z - enemy.Z, dt)
	end

	while boss.Fired < shot.Shots and t + early >= shot.First + boss.Fired * shot.Gap do
		local finish: Vector3
		if not boss.Target then
			finish = hitWard(enemy, config, shot.Shots, tools)
		elseif aim then
			local from = here(enemy) + Vector3.new(0, GUN_HEIGHT, 0)
			local way = aim - from
			local line = way.Unit
			-- Past the one it is aimed at, so a miss carries on into the street.
			local wall = Workspace:Raycast(from, line * gun.Range, tools.World)
			local reach = if wall then wall.Distance else gun.Range
			finish = from + line * reach
			for _, p in ipairs(prey) do
				local gap = p.Position - from
				local along = gap:Dot(line)
				if along > 0 and along < reach + 1 and (gap - line * along).Magnitude <= gun.Dodge then
					tools.Hurt(p, gun.Damage * enemy.Damage, now, from, enemy.Id)
				end
			end
		else
			return
		end
		tools.Push(EnemyNet.Op.Shot, enemy.Id, finish.X, finish.Y, finish.Z, boss.Fired)
		boss.Fired += 1
	end
end

local function lob(enemy: any, boss: State, config: EnemyConfig.Boss, t: number, early: number, now: number, dt: number, prey: { Prey }, tools: Tools)
	local nades = config.Grenades
	local shot = EnemyAnimation.Get(enemy.Kind).Lobs :: any
	local target = find(prey, boss.Target)
	local look = if target then target.Position elseif boss.Target then nil else WaveConfig.WardPosition
	if look then
		tools.Face(enemy, look.X - enemy.X, look.Z - enemy.Z, dt)
	end

	while boss.Fired < shot.Shots and t + early >= shot.First + boss.Fired * shot.Gap do
		local at: Vector3
		local flight = nades.Flight
		if not boss.Target then
			at = hitWard(enemy, config, shot.Shots, tools)
		else
			-- One each where there are friends about. Spares land around you.
			local near = {}
			for _, p in ipairs(prey) do
				if (p.Position - here(enemy)).Magnitude <= nades.Range then
					table.insert(near, p)
				end
			end
			if #near == 0 then
				return
			end
			table.sort(near, function(a, b)
				return (a.Player == boss.Target and 0 or a.Player.UserId) < (b.Player == boss.Target and 0 or b.Player.UserId)
			end)
			local p = near[boss.Fired % #near + 1]
			local v = p.Root.AssemblyLinearVelocity
			local lead = Vector3.new(v.X, 0, v.Z) * (nades.Lead * flight)
			if lead.Magnitude > 16 then
				lead = lead.Unit * 16
			end
			local angle = random:NextNumber(0, 2 * math.pi)
			local off = if boss.Fired < #near then 0 else random:NextNumber(0.6, 1) * nades.Scatter
			local x, z = p.Position.X + lead.X + math.cos(angle) * off, p.Position.Z + lead.Z + math.sin(angle) * off
			at = Vector3.new(x, tools.Ground(x, p.Position.Y - 3, z) or p.Position.Y - 3, z)
			table.insert(shells, {
				LandAt = boss.At + (shot.First + boss.Fired * shot.Gap) / boss.Rate + flight,
				Position = at, Damage = nades.Damage * enemy.Damage, Radius = nades.Radius,
			})
		end
		tools.Push(EnemyNet.Op.Shell, enemy.Id, at.X, at.Y, at.Z, if boss.Target then boss.Fired else boss.Fired + 100)
		boss.Fired += 1
	end
end

local function slam(enemy: any, boss: State, config: EnemyConfig.Boss, t: number, now: number, dt: number, prey: { Prey }, tools: Tools)
	local impact = EnemyAnimation.Get(enemy.Kind).SlamAt :: number
	local target = find(prey, boss.Target)
	if target and t < impact * 0.6 then
		tools.Face(enemy, target.Position.X - enemy.X, target.Position.Z - enemy.Z, dt)
	end
	if boss.Fired == 0 and t >= impact then
		boss.Fired = 1
		table.insert(waves, {
			From = here(enemy), At = boss.At + impact / boss.Rate, Speed = config.Slam.Speed, Reach = config.Slam.Reach,
			Damage = config.Slam.Damage * enemy.Damage, Done = {}, InAir = {},
		})
	end
end

--========================================================================
-- Choosing
--========================================================================

--[[ Starts whatever makes most sense now. False if nothing does. ]]
local function choose(enemy: any, boss: State, config: EnemyConfig.Boss, now: number, prey: { Prey }, tools: Tools): boolean
	if now < boss.RestUntil then
		return false
	end
	local function ready(move: string): boolean
		return now >= (boss.ReadyAt[move] or 0)
	end
	local function go(move: string, target: Player?, cooldown: number): boolean
		boss.ReadyAt[move] = now + cooldown / boss.Rate
		begin(enemy, boss, move, target, now, tools)
		return true
	end

	local at = here(enemy)
	local gun = at + Vector3.new(0, GUN_HEIGHT, 0)
	local nearest: Prey?, nearestGap = nil, math.huge
	local seen: Prey?, seenGap = nil, math.huge
	for _, p in ipairs(prey) do
		local gap = (p.Position - at).Magnitude
		if gap < nearestGap then
			nearest, nearestGap = p, gap
		end
		if gap < seenGap and gap <= config.Rifle.Range * 0.9 and not Workspace:Raycast(gun, p.Position - gun, tools.World) then
			seen, seenGap = p, gap
		end
	end

	if nearest and nearestGap <= config.Slam.Range and math.abs(nearest.Position.Y - 3 - enemy.Y) < 8 and ready("Slam") then
		return go("Slam", nearest.Player, config.Slam.Cooldown)
	end

	-- At the gate every other move is for the ward, however many people shoot at him.
	if enemy.State == "Siege" then
		boss.WardNext = not boss.WardNext
		if not boss.WardNext or not nearest or nearestGap > config.Grenades.Range then
			return go(if random:NextNumber() < 0.5 then "Rifle" else "Lob", nil, 0)
		end
	end

	-- Anyone behind a wall gets grenades, because those go over it.
	if nearest and nearestGap <= config.Grenades.Range and nearestGap >= config.Grenades.MinRange and ready("Lob") then
		return go("Lob", nearest.Player, config.Grenades.Cooldown)
	end
	if seen and ready("Rifle") then
		return go("Rifle", seen.Player, config.Rifle.Cooldown)
	end
	return false
end

function BossBrain.Step(enemy: any, now: number, dt: number, prey: { Prey }, tools: Tools)
	local boss = enemy.Boss :: State
	local config = enemy.Definition.Boss :: EnemyConfig.Boss
	if enemy.Lair and #prey == 0 and not boss.Move then
		tools.Prowl(enemy, now, dt, prey)
		return
	end
	if not boss.Arrived then
		boss.Arrived = true
		begin(enemy, boss, "Roar", nil, now, tools)
	end

	local move = boss.Move
	if move then
		local t = (now - boss.At) * boss.Rate
		local early = EARLY * boss.Rate
		if move == "Rifle" then
			rifle(enemy, boss, config, t, early, now, dt, prey, tools)
		elseif move == "Lob" then
			lob(enemy, boss, config, t, early, now, dt, prey, tools)
		elseif move == "Slam" then
			slam(enemy, boss, config, t, now, dt, prey, tools)
		end
		if t < (EnemyAnimation.Get(enemy.Kind).Moves :: any)[move].Seconds then
			return
		end
		boss.Move = nil
		boss.RestUntil = now + (if boss.Angry then config.Anger.Rest else config.Rest)
	end

	if not boss.Angry and enemy.Health <= enemy.MaxHealth * config.Anger.Below then
		boss.Angry = true
		boss.Rate = config.Anger.Rate
		begin(enemy, boss, "Roar", nil, now, tools)
		local count = config.Anger.Count + math.max(#prey - 1, 0) * config.Anger.PerExtraPlayer
		for i = 1, count do
			local at: Vector3? = nil
			if enemy.Lair then
				-- Out of the dark all round him.
				local angle = 2 * math.pi * i / count
				at = here(enemy) + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 8
			end
			table.insert(calls, { Kind = config.Anger.Call, S = math.max(enemy.S - 4 - i * 2, 0), At = at, Options = enemy.Options })
		end
		return
	end
	if choose(enemy, boss, config, now, prey, tools) then
		return
	end

	if enemy.Lair then
		tools.Prowl(enemy, now, dt, prey)
		return
	end

	-- On down the middle of the road.
	local left = tools.RoadLength(enemy) - config.SiegeReach - enemy.S
	if left <= 0 then
		enemy.State = "Siege"
		local out = WaveConfig.WardFacing
		tools.Face(enemy, -out.X, -out.Z, dt)
		return
	end
	enemy.State = "March"
	local x, z = tools.Lane(enemy, enemy.S + 6, 0)
	local dx, dz = x - enemy.X, z - enemy.Z
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance > 0.3 then
		local step = math.min(distance, tools.Speed(enemy) * dt)
		enemy.X += dx / distance * step
		enemy.Z += dz / distance * step
		tools.Face(enemy, dx, dz, dt * 0.5)
	end
end

--========================================================================
-- Grenades landing and shockwaves spreading. These outlive whoever sent them
--========================================================================

function BossBrain.Tick(now: number, prey: { Prey }, tools: Tools)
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
end

--[[ Helpers called for since last time, for EnemyService to spawn. ]]
function BossBrain.TakeCalls(): { Call }
	local list = calls
	calls = {}
	return list
end

function BossBrain.Clear()
	table.clear(shells)
	table.clear(waves)
	table.clear(calls)
end

return BossBrain
