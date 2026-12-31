--!strict
--[[
	BossBrain — how a boss fights. EnemyService runs it in place of the ordinary
	enemy's thinking, for any enemy with a Boss section in EnemyConfig. This is the
	Goblin King. The others have a Style in that section, and a brain each:
	BoneLordBrain, AlphaBrain and MegaSlimeBrain. BossKit is what they all share.

	The king never leaves the road, so nobody can lead it away. In a lair he stays near
	his post there instead, asleep until someone steps inside the ring. He walks at the
	castle and does one thing at a time, standing still while he does it:
	  Rifle   a long burst whose aim creeps after you
	  Lob     grenades, each with a warning circle where it will land
	  Slam    if someone is close. A shockwave runs out from it; jump over it
	  Roar    when he arrives, and when he loses his temper

	Below half health he gets angry: faster, less rest, and he calls for help.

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

local AlphaBrain = require(script.Parent.AlphaBrain)
local BoneLordBrain = require(script.Parent.BoneLordBrain)
local BossKit = require(script.Parent.BossKit)
local MegaSlimeBrain = require(script.Parent.MegaSlimeBrain)

local random = Random.new()

local BossBrain = {}

export type Prey = BossKit.Prey
export type Tools = BossKit.Tools
export type State = BossKit.State

local EARLY = BossKit.Early
-- How high he holds the rifle.
local GUN_HEIGHT = 5.4

local begin, here, find = BossKit.Begin, BossKit.Here, BossKit.Find

local STYLES = { BoneLord = BoneLordBrain, Alpha = AlphaBrain, MegaSlime = MegaSlimeBrain } :: { [string]: any }

BossBrain.New = BossKit.New
BossBrain.Tick = BossKit.Tick
BossBrain.TakeCalls = BossKit.TakeCalls
BossBrain.Clear = BossKit.Clear

local function hitWard(enemy: any, config: EnemyConfig.Boss, shots: number, tools: Tools): Vector3
	return BossKit.HitWard(enemy, config.Siege, shots, tools)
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
			for _, p in ipairs(BossKit.Worth(enemy, prey)) do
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
			BossKit.Shell(boss.At + (shot.First + boss.Fired * shot.Gap) / boss.Rate + flight, at, nades.Damage * enemy.Damage, nades.Radius)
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
		BossKit.Wave(enemy, here(enemy), boss.At + impact / boss.Rate, config.Slam.Speed, config.Slam.Reach, config.Slam.Damage * enemy.Damage, tools, true)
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
	for _, p in ipairs(BossKit.Worth(enemy, prey)) do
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
	local style = config.Style and STYLES[config.Style]
	if style then
		style.Step(enemy, now, dt, prey, tools)
		return
	end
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
			BossKit.Call({ Kind = config.Anger.Call, S = math.max(enemy.S - 4 - i * 2, 0), At = at, Options = enemy.Options })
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

	BossKit.March(enemy, config.SiegeReach, now, dt, tools)
end

--[[ Something that belongs to a boss and thinks through it: the Bone Lord's hands. ]]
function BossBrain.StepPuppet(enemy: any, now: number, dt: number, prey: { Prey }, tools: Tools)
	BoneLordBrain.StepHand(enemy, now, dt, prey, tools)
end

--[[ A boss that leaps has come down. ]]
function BossBrain.Landed(enemy: any, now: number, tools: Tools)
	local style = STYLES[enemy.Definition.Boss.Style or ""]
	if style and style.Landed then
		style.Landed(enemy, now, tools)
	end
end

return BossBrain
