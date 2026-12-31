--!strict
--[[
	BoneLordBrain — how the Bone Lord fights. BossBrain runs it. It is a skull and two
	loose hands, and never touches the ground. Every fireball can be shot down.

	  1  Drifts down the road spitting fireballs, a hand on each side. The hands are
	     enemies of their own with their own health: one makes a fist and falls on you,
	     or shows you its palm and fires. Break both, and it is straight into stage 2
	  2  No hands. Angrier, and it swoops at people with its mouth wide open, which is
	     when it can be hurt most
	  3  No jaw either, and it burns blue: faster again, sets the ground alight where it
	     swoops, and spins rings of fire out along the street

	X, Y and Z are where the bottom of it is. It has no use for the ground, so it keeps
	its own place along the road and EnemyService leaves its height alone.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local BoneLordMoves = require(Modules.BoneLordMoves)
local BossKit = require(script.Parent.BossKit)
local WaveConfig = require(Config.WaveConfig)

local BoneLordBrain = {}

type Prey = BossKit.Prey
type Tools = BossKit.Tools

local HANDS = { { Kind = "BoneHandR", Side = 1 }, { Kind = "BoneHandL", Side = -1 } }

--[[ Toward a point, no faster than `speed`, and gently at the end. ]]
local function fly(enemy: any, to: Vector3, speed: number, dt: number)
	local here = BossKit.Here(enemy)
	local gap = to - here
	local step = math.min(gap.Magnitude * math.min(1, 4 * dt), speed * dt)
	if gap.Magnitude > 0.01 then
		local at = here + gap.Unit * step
		enemy.X, enemy.Y, enemy.Z = at.X, at.Y, at.Z
	end
end

--[[ `out` studs in front of it and `up` from the bottom of it. ]]
local function before(enemy: any, out: number, up: number): Vector3
	return BossKit.Here(enemy) + Vector3.new(-math.sin(enemy.Yaw) * out, up, -math.cos(enemy.Yaw) * out)
end

local function look(enemy: any, at: Vector3, dt: number, tools: Tools)
	tools.Face(enemy, at.X - enemy.X, at.Z - enemy.Z, dt)
end

--[[ Throws `count` fireballs, from `First` on, `Gap` apart. ]]
local function volley(enemy: any, boss: BossKit.State, count: number, first: number, gap: number, from: () -> Vector3, ball: any, siege: number, t: number, prey: { Prey }, blue: number, tools: Tools)
	while boss.Fired < count and t >= first + boss.Fired * gap do
		boss.Fired += 1
		if not boss.Target then
			tools.Cast(enemy, from(), nil, ball, siege * enemy.Damage / count, ball.Reach, blue)
		else
			-- The first is for whoever it is looking at, and the rest are shared out.
			local p = if boss.Fired == 1 then BossKit.Find(prey, boss.Target) else BossKit.Anyone(enemy, prey, ball.Range)
			if p then
				tools.Cast(enemy, from(), p, ball, ball.Damage * enemy.Damage, ball.Reach, blue)
			end
		end
	end
end

--========================================================================
-- The hands
--========================================================================

local function handsLeft(boss: BossKit.State, tools: Tools): number
	local count = 0
	for _, hand in ipairs(boss.Data.Hands or {}) do
		if tools.Alive(hand) then
			count += 1
		end
	end
	return count
end

local function growHands(enemy: any, boss: BossKit.State, config: any)
	boss.Data.Hands = {}
	for _, entry in ipairs(HANDS) do
		local options = table.clone(enemy.Options)
		options.InAir = true
		BossKit.Call({
			Kind = entry.Kind, S = enemy.S, Options = options,
			At = before(enemy, 0, 1) + Vector3.new(math.cos(enemy.Yaw), 0, -math.sin(enemy.Yaw)) * config.Hands.Out * entry.Side,
			Done = function(hand)
				hand.Master, hand.Side, hand.Flying = enemy, entry.Side, true
				hand.Yaw = enemy.Yaw
				hand.Hand = BossKit.New()
				hand.Hand.RestUntil = hand.ThinkAt + 2.5 + entry.Side
				table.insert(boss.Data.Hands, hand)
			end,
		})
	end
end

function BoneLordBrain.StepHand(enemy: any, now: number, dt: number, prey: { Prey }, tools: Tools)
	local skull = enemy.Master
	local boss = enemy.Hand :: BossKit.State
	local config = skull.Definition.Boss :: any
	local hands = config.Hands
	if (skull.Boss :: BossKit.State).Shield then
		return
	end
	local right = Vector3.new(math.cos(skull.Yaw), 0, -math.sin(skull.Yaw))
	local home = before(skull, 3, 0.6 + math.sin(now * 1.3 + enemy.Side) * 1.2) + right * hands.Out * enemy.Side

	local move = boss.Move
	if move then
		local t = now - boss.At
		local target = BossKit.Find(prey, boss.Target)
		if move == "Pound" then
			local falls = BoneLordMoves.SlamDuration * BoneLordMoves.SlamImpactPhase
			if boss.Fired == 0 then
				-- Over them, following, until it picks its spot.
				if target then
					local floor = BossKit.Lead(target, 0.15, tools)
					fly(enemy, floor + Vector3.new(0, hands.Height, 0), hands.Speed, dt)
					look(enemy, target.Position, dt, tools)
					boss.Aim = floor
				end
				if t >= falls - hands.Warning then
					boss.Fired = 1
					local at = Vector3.new(enemy.X, tools.Ground(enemy.X, enemy.Y - 6, enemy.Z) or (boss.Aim or home).Y, enemy.Z)
					boss.Aim = at
					boss.Data.From = BossKit.Here(enemy)
					BossKit.Mark(enemy, at, hands.Radius, falls - t, tools)
					BossKit.Shell(boss.At + falls, at, hands.Damage * enemy.Damage, hands.Radius)
				end
			elseif boss.Fired == 1 then
				local u = math.clamp((t - falls + 0.22) / 0.22, 0, 1)
				local at = boss.Data.From:Lerp(boss.Aim :: Vector3, u * u)
				enemy.X, enemy.Y, enemy.Z = at.X, at.Y, at.Z
				if u >= 1 then
					boss.Fired = 2
					BossKit.Wave(enemy, at, now, hands.WaveSpeed, hands.Reach, hands.Damage * 0.6 * enemy.Damage, tools)
				end
			elseif t > falls + 0.7 then
				fly(enemy, home, hands.Speed * 0.6, dt)
			end
		else
			if target then
				look(enemy, target.Position, dt, tools)
			end
			fly(enemy, home, hands.Speed, dt)
			volley(enemy, boss, BoneLordMoves.PalmShots, BoneLordMoves.PalmFirst, BoneLordMoves.PalmGap, function()
				return before(enemy, 3, 4)
			end, config.Ball, 0, t, prey, 0, tools)
		end
		if t < BossKit.Seconds(enemy, move) then
			return
		end
		boss.Move = nil
		boss.RestUntil = now + hands.Rest
	end

	fly(enemy, home, hands.Speed, dt)
	local p = BossKit.Anyone(skull, prey, hands.Range)
	if p then
		look(enemy, p.Position, dt, tools)
	else
		tools.Face(enemy, -math.sin(skull.Yaw), -math.cos(skull.Yaw), dt)
	end
	-- One at a time. The other waits its turn.
	if p and now >= boss.RestUntil then
		for _, other in ipairs((skull.Boss :: BossKit.State).Data.Hands) do
			if other ~= enemy and tools.Alive(other) and other.Hand.Move == "Pound" then
				return
			end
		end
		boss.WardNext = not boss.WardNext
		-- Nothing over their head, or the fist would come through a roof.
		local open = BossKit.Sees(p.Position, p.Position + Vector3.new(0, hands.Height, 0), tools)
		BossKit.Begin(enemy, boss, if boss.WardNext or not open then "Palm" else "Pound", p.Player, now, tools)
	end
end

--========================================================================
-- The skull
--========================================================================

--[[ Where it hangs in the air, if left alone: over the road, swaying across it. ]]
local function perch(enemy: any, config: any, now: number, tools: Tools): Vector3
	local x, z = tools.Lane(enemy, enemy.S, (enemy.Side or 0) + math.sin(now * 0.55) * (if (enemy.Side or 0) == 0 then 0.6 else 0.2))
	return Vector3.new(x, tools.RoadY(enemy, enemy.S) + config.Hover + math.sin(now * 0.9) * 1.4, z)
end

local function during(enemy: any, boss: BossKit.State, config: any, t: number, now: number, dt: number, prey: { Prey }, tools: Tools)
	local move = boss.Move
	local target = BossKit.Find(prey, boss.Target)
	local home = perch(enemy, config, now, tools)
	local blue = if boss.Stage >= 3 then 100 else 0
	if move == "Spit" then
		fly(enemy, home, config.Glide, dt)
		look(enemy, if target then target.Position else WaveConfig.WardPosition, dt, tools)
		volley(enemy, boss, BoneLordMoves.SpitShots, BoneLordMoves.SpitFirst, BoneLordMoves.SpitGap, function()
			return before(enemy, 5.5, 3)
		end, config.Ball, config.Siege, t, prey, blue, tools)
	elseif move == "Swoop" then
		local swoop = config.Swoop
		local data = boss.Data
		if t < BoneLordMoves.SwoopReady then
			fly(enemy, home, config.Glide, dt)
			if target then
				look(enemy, target.Position, dt, tools)
			end
		elseif t < BoneLordMoves.SwoopEnd then
			-- The mouth is open from here on. Shoot into it.
			enemy.Open = swoop.Open
			if boss.Fired == 0 then
				boss.Fired = 1
				data.From = BossKit.Here(enemy)
				data.Hit = {}
				data.Burnt = 0
				local at = if target then BossKit.Lead(target, swoop.Lead, tools) else home
				local way = Vector3.new(at.X - enemy.X, 0, at.Z - enemy.Z)
				way = if way.Magnitude > 1 then way.Unit else before(enemy, 1, 0) - BossKit.Here(enemy)
				-- Through where they are and out the other side.
				data.Low = at + Vector3.new(0, swoop.Low, 0)
				data.Out = at + way * swoop.Past + Vector3.new(0, config.Hover, 0)
				enemy.Yaw = math.atan2(-way.X, -way.Z)
			end
			local u = (t - BoneLordMoves.SwoopReady) / (BoneLordMoves.SwoopEnd - BoneLordMoves.SwoopReady)
			local was = BossKit.Here(enemy)
			-- A curve that starts and ends high and passes low through the middle.
			local a, b = data.From:Lerp(data.Low * 2 - data.From:Lerp(data.Out, 0.5), u), (data.Low * 2 - data.From:Lerp(data.Out, 0.5)):Lerp(data.Out, u)
			local at = a:Lerp(b, u)
			enemy.X, enemy.Y, enemy.Z = at.X, at.Y, at.Z
			local middle = Vector3.new(0, 4, 0)
			for _, p in ipairs(prey) do
				local path = at - was
				local along = math.clamp((p.Position - was - middle):Dot(path) / math.max(path:Dot(path), 0.01), 0, 1)
				if not data.Hit[p.Player] and (p.Position - was - middle - path * along).Magnitude <= swoop.Reach then
					data.Hit[p.Player] = true
					tools.Hurt(p, swoop.Damage * enemy.Damage, now, was)
				end
			end
			if boss.Stage >= 3 and u > 0.2 + data.Burnt * 0.2 and data.Burnt < 4 then
				data.Burnt += 1
				local ground = tools.Ground(at.X, at.Y - 2, at.Z)
				if ground then
					local burn = config.Burn
					BossKit.Burn(enemy.Id, Vector3.new(at.X, ground, at.Z), burn.Radius, burn.Seconds, burn.Damage * enemy.Damage, now, tools)
				end
			end
		else
			fly(enemy, home, config.Glide * 1.6, dt)
		end
	elseif move == "Ring" then
		local ring = config.Ring
		local x, z = tools.Lane(enemy, enemy.S, enemy.Side or 0)
		fly(enemy, Vector3.new(x, tools.RoadY(enemy, enemy.S) + 2.5, z), config.Glide, dt)
		while boss.Fired < ring.Count and t >= BoneLordMoves.RingAt + boss.Fired * ring.Gap do
			boss.Fired += 1
			BossKit.Wave(enemy, Vector3.new(enemy.X, tools.RoadY(enemy, enemy.S), enemy.Z), now, ring.Speed, ring.Reach, ring.Damage * enemy.Damage, tools)
		end
	else
		fly(enemy, home, config.Glide, dt)
	end
end

local function choose(enemy: any, boss: BossKit.State, config: any, now: number, prey: { Prey }, tools: Tools): boolean
	if now < boss.RestUntil then
		return false
	end
	local function go(move: string, target: Player?, cooldown: number): boolean
		boss.ReadyAt[move] = now + cooldown / boss.Rate
		BossKit.Begin(enemy, boss, move, target, now, tools)
		return true
	end
	local nearest, gap = BossKit.Nearest(enemy, prey)
	if boss.Stage >= 3 and nearest and gap <= config.Ring.Range and now >= (boss.ReadyAt.Ring or 0) then
		return go("Ring", nearest.Player, config.Ring.Cooldown)
	end
	if boss.Stage >= 2 and now >= (boss.ReadyAt.Swoop or 0) then
		local p = BossKit.Anyone(enemy, prey, config.Swoop.Range)
		if p and BossKit.Sees(before(enemy, 0, 4), p.Position, tools) then
			return go("Swoop", p.Player, config.Swoop.Cooldown)
		end
	end
	local p = BossKit.Anyone(enemy, prey, config.Ball.Range)
	if enemy.State == "Siege" then
		boss.WardNext = not boss.WardNext
		if not boss.WardNext or not p then
			return go("Spit", nil, 0)
		end
	end
	if p and now >= (boss.ReadyAt.Spit or 0) then
		return go("Spit", p.Player, config.Ball.Cooldown)
	end
	return false
end

function BoneLordBrain.Step(enemy: any, now: number, dt: number, prey: { Prey }, tools: Tools)
	local boss = enemy.Boss :: BossKit.State
	local config = enemy.Definition.Boss :: any
	enemy.Open = nil
	if not boss.Arrived then
		boss.Arrived = true
		BossKit.SetFloor(enemy, config.Stages)
		growHands(enemy, boss, config)
		BossKit.Begin(enemy, boss, "Roar", nil, now, tools)
	end

	-- It keeps coming whatever it is doing, only slower while it is busy.
	local left = tools.RoadLength(enemy) - config.SiegeReach - (enemy.Back or 0) - enemy.S
	enemy.State = if left <= 0 then "Siege" else "March"
	if left > 0 and not boss.Shield then
		enemy.S += math.min(left, tools.Speed(enemy) * dt * (if boss.Move then 0.45 else 1))
	end

	local move = boss.Move
	if move then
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

	local hands = boss.Data.Hands
	if boss.Stage == 1 and hands and #hands == #HANDS and handsLeft(boss, tools) == 0 then
		-- Both broken: that is this stage over, however much health it has left.
		enemy.Health = math.min(enemy.Health, enemy.Floor)
	end
	if BossKit.Beaten(enemy) then
		for _, hand in ipairs(hands or {}) do
			if tools.Alive(hand) then
				tools.Remove(hand)
			end
		end
		BossKit.Advance(enemy, boss, config.Stages, config.Rate[boss.Stage + 1], "Change", now, tools)
		return
	end
	if choose(enemy, boss, config, now, prey, tools) then
		return
	end
	fly(enemy, perch(enemy, config, now, tools), config.Glide, dt)
	if enemy.State == "Siege" then
		look(enemy, WaveConfig.WardPosition, dt, tools)
	else
		-- Watches people as it goes, or the road if there is nobody.
		local p, gap = BossKit.Nearest(enemy, prey)
		local x, z = tools.Lane(enemy, enemy.S + 10, 0)
		look(enemy, if p and gap < config.Ball.Range then p.Position else Vector3.new(x, 0, z), dt * 0.4, tools)
	end
end

return BoneLordBrain
