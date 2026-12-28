--!strict
--[[
	AlphaBrain — how the Alpha fights. BossBrain runs it. Three stages:

	  1  Stalks down the road. Slashes whoever is close, leaps at whoever is not, and
	     howls for wolves. The leap lands with a shockwave. Shoot it hard enough while it
	     crouches and flies and it is knocked out of the air, stunned, taking more
	  2  On fire: leaps twice running, and burns the ground where it lands
	  3  It dies, and its ghost gets up. It vanishes and is beside you, already leaping

	A leap takes it off the road, so it walks back to it between moves. EnemyService
	flies the leap itself, the same as any wolf's.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")

local AlphaMoves = require(Modules.AlphaMoves)
local BossKit = require(script.Parent.BossKit)
local EnemyAnimation = require(Modules.EnemyAnimation)
local EnemyNet = require(Modules.EnemyNet)

local random = Random.new()

local AlphaBrain = {}

type Prey = BossKit.Prey
type Tools = BossKit.Tools

--[[ One of its claws comes across. ]]
local function rake(enemy: any, config: any, now: number, prey: { Prey }, tools: Tools)
	local slash = config.Slash
	local forward = Vector3.new(-math.sin(enemy.Yaw), 0, -math.cos(enemy.Yaw))
	local here = BossKit.Here(enemy)
	for _, p in ipairs(prey) do
		local gap = p.Position - here
		local flat = Vector3.new(gap.X, 0, gap.Z)
		if flat.Magnitude <= slash.Reach and gap.Y < 11 and gap.Y > -4
			and (flat.Magnitude < 4 or flat.Unit:Dot(forward) > slash.Cone)
			and BossKit.Sees(here + Vector3.new(0, 4, 0), p.Position, tools)
		then
			tools.Hurt(p, slash.Damage * enemy.Damage, now, here)
		end
	end
end

--[[ On the ground, in the open, a leap away from someone. ]]
local function beside(p: Prey, config: any, tools: Tools): Vector3?
	local start = random:NextNumber(0, 2 * math.pi)
	for i = 1, 10 do
		local angle = start + i * 2.4
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle)) * random:NextNumber(config.Blink.Near, config.Blink.Far)
		local x, z = p.Position.X + out.X, p.Position.Z + out.Z
		local ground = tools.Ground(x, p.Position.Y - 3, z)
		if ground and math.abs(ground - p.Position.Y + 3) < 5
			and BossKit.Sees(p.Position, Vector3.new(x, ground + 4, z), tools)
		then
			return Vector3.new(x, ground, z)
		end
	end
	return nil
end

local function cast(enemy: any, move: string, tools: Tools)
	local number = table.find(EnemyAnimation.MoveOrder, move) :: number
	tools.Push(EnemyNet.Op.Cast, enemy.Id, number, enemy.X, enemy.Y, enemy.Z)
end

local function howl(enemy: any, boss: BossKit.State, config: any, prey: { Prey }, tools: Tools)
	local call = config.Howl
	local room = call.Most + math.max(#prey - 1, 0) * call.PerExtraPlayer - tools.Count(call.Kind)
	for i = 1, math.min(call.Count + math.max(#prey - 1, 0) * call.PerExtraPlayer, room) do
		BossKit.Call({ Kind = call.Kind, S = math.max(enemy.S - 4 - i * 3, 0), Options = enemy.Options })
	end
end

--[[ One moment of the move it is in. ]]
local function during(enemy: any, boss: BossKit.State, config: any, t: number, now: number, dt: number, prey: { Prey }, tools: Tools)
	local move = boss.Move
	if move == "Slash" then
		local target = BossKit.Find(prey, boss.Target)
		if target and t < AlphaMoves.SlashAt * 0.8 then
			tools.Face(enemy, target.Position.X - enemy.X, target.Position.Z - enemy.Z, dt)
		end
		for i, at in ipairs({ AlphaMoves.SlashAt, AlphaMoves.SlashAgain }) do
			if boss.Fired < i and t >= at then
				boss.Fired = i
				if boss.Target then
					rake(enemy, config, now, prey, tools)
				else
					BossKit.HitWard(enemy, config.Siege, 2, tools)
				end
			end
		end
	elseif move == "Howl" and boss.Fired == 0 and t >= AlphaMoves.HowlAt then
		boss.Fired = 1
		howl(enemy, boss, config, prey, tools)
	elseif move == "Ignite" and boss.Fired == 0 and t >= AlphaMoves.IgniteAt then
		boss.Fired = 1
		BossKit.Wave(enemy, BossKit.Here(enemy), now, config.Land.Speed, config.Land.Reach, config.Land.Damage * enemy.Damage, tools)
	end
end

--[[ It has come down from a leap. ]]
function AlphaBrain.Landed(enemy: any, now: number, tools: Tools)
	local boss = enemy.Boss :: BossKit.State
	local config = enemy.Definition.Boss :: any
	local here = BossKit.Here(enemy)
	BossKit.Wave(enemy, here, now, config.Land.Speed, config.Land.Reach, config.Land.Damage * enemy.Damage, tools)
	if boss.Stage == 2 then
		BossKit.Burn(enemy.Id, here, config.Burn.Radius, config.Burn.Seconds, config.Burn.Damage * enemy.Damage, now, tools)
	end
end

local function choose(enemy: any, boss: BossKit.State, config: any, now: number, prey: { Prey }, tools: Tools): boolean
	if now < boss.RestUntil then
		return false
	end
	local function ready(move: string): boolean
		return now >= (boss.ReadyAt[move] or 0)
	end
	local function go(move: string, target: Player?, cooldown: number): boolean
		boss.ReadyAt[move] = now + cooldown / boss.Rate
		BossKit.Begin(enemy, boss, move, target, now, tools)
		return true
	end
	local nearest, gap = BossKit.Nearest(enemy, prey)
	local close = nearest and gap <= config.Slash.Range and math.abs(nearest.Position.Y - 3 - enemy.Y) < 8

	if boss.Data.Again and nearest then
		-- The second leap of a pair, or the one straight out of thin air.
		boss.Data.Again = nil
		local p = BossKit.Find(prey, boss.Target) or nearest
		if tools.Leap(enemy, p, now) then
			boss.ReadyAt.Leap = now + config.LeapEvery / boss.Rate
			return true
		end
	end
	if close and nearest and ready("Slash") then
		return go("Slash", nearest.Player, config.Slash.Cooldown)
	end
	-- At the gate every other move is for the ward, however many people shoot at it.
	if enemy.State == "Siege" then
		boss.WardNext = not boss.WardNext
		if not boss.WardNext or not nearest then
			return go("Slash", nil, 0)
		end
	end
	if ready("Howl") and #prey > 0 then
		return go("Howl", nil, config.Howl.Cooldown)
	end
	if boss.Stage == 3 and ready("Vanish") then
		local p = BossKit.Anyone(enemy, prey, config.Blink.Range)
		if p then
			boss.ReadyAt.Vanish = now + config.Blink.Cooldown
			boss.Move, boss.Target, boss.At, boss.Fired = "Vanish", p.Player, now, 0
			cast(enemy, "Vanish", tools)
			return true
		end
	end
	if ready("Leap") then
		local p = BossKit.Anyone(enemy, prey, enemy.Definition.Pounce.Range)
		if p and tools.Leap(enemy, p, now) then
			boss.ReadyAt.Leap = now + config.LeapEvery / boss.Rate
			boss.Target = p.Player
			boss.Data.Again = boss.Stage == 2 or nil
			return true
		end
	end
	return false
end

function AlphaBrain.Step(enemy: any, now: number, dt: number, prey: { Prey }, tools: Tools)
	local boss = enemy.Boss :: BossKit.State
	local config = enemy.Definition.Boss :: any
	enemy.Open = nil
	if not boss.Arrived then
		boss.Arrived = true
		boss.ReadyAt.Howl = now + config.Howl.Cooldown
		boss.ReadyAt.Leap = now + 4
		BossKit.SetFloor(enemy, config.Stages)
		BossKit.Begin(enemy, boss, "Howl", nil, now, tools)
		boss.Fired = 1 -- only a greeting: nobody comes to this one
	end
	if boss.Data.Leapt ~= enemy.Leaps then
		-- Back from a leap, wherever that has left it.
		boss.Data.Leapt = enemy.Leaps
		boss.RestUntil = now + (if boss.Data.Again then 0 else config.Rest[boss.Stage])
		tools.Back(enemy)
	end

	local move = boss.Move
	if move == "Vanish" or move == "Appear" then
		if now - boss.At < BossKit.Seconds(enemy, move) then
			return
		end
		local target = BossKit.Find(prey, boss.Target)
		if move == "Vanish" then
			local at = target and beside(target, config, tools)
			if at and target then
				enemy.X, enemy.Y, enemy.Z = at.X, at.Y, at.Z
				enemy.Yaw = math.atan2(at.X - target.Position.X, at.Z - target.Position.Z)
				boss.Data.Again = true
				tools.Back(enemy)
			end
			boss.Move, boss.At = "Appear", now
			cast(enemy, "Appear", tools)
			return
		end
		boss.Move = nil
		boss.RestUntil = now
	elseif move then
		local t = (now - boss.At) * (if boss.Data.Changing then 1 else boss.Rate)
		during(enemy, boss, config, t, now, dt, prey, tools)
		if t < BossKit.Seconds(enemy, move) then
			return
		end
		boss.Move = nil
		boss.Data.Changing = nil
		boss.Shield = false
		boss.RestUntil = now + config.Rest[boss.Stage]
	end

	if BossKit.Beaten(enemy) then
		boss.Data.Again = nil
		BossKit.Advance(enemy, boss, config.Stages, config.Rate[boss.Stage + 1], if boss.Stage == 1 then "Ignite" else "Arise", now, tools)
		return
	end
	if choose(enemy, boss, config, now, prey, tools) then
		return
	end
	BossKit.March(enemy, config.SiegeReach, now, dt, tools)
end

return AlphaBrain
