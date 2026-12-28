--!strict
--[[
	MegaSlimeBrain — how the Gorger fights. BossBrain runs it. Three stages:

	  1  Oozes down the road and hops at people. A circle shows where it will land; get
	     out of it, and jump the shockwave. Little slimes fall off it as it is hurt
	  2  Swallows its tower and boils over: as before, and it spits burning lumps
	  3  Bursts into three smaller ones, each its own enemy with the same bar between
	     them. All three have to go

	A hop takes it off the road, so it oozes back to it between moves.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")

local BossKit = require(script.Parent.BossKit)
local EnemyNet = require(Modules.EnemyNet)
local MegaSlimeMoves = require(Modules.MegaSlimeMoves)

local random = Random.new()

local MegaSlimeBrain = {}

type Prey = BossKit.Prey
type Tools = BossKit.Tools

--[[ Up, over and down on someone. It aims as it leaves the ground. ]]
local function hop(enemy: any, boss: BossKit.State, config: any, t: number, now: number, dt: number, prey: { Prey }, tools: Tools)
	local hops = config.Hop
	local data = boss.Data
	local target = BossKit.Find(prey, boss.Target)
	local leaves, lands = MegaSlimeMoves.HopLeaves, MegaSlimeMoves.HopLands
	if t < leaves then
		if target then
			tools.Face(enemy, target.Position.X - enemy.X, target.Position.Z - enemy.Z, dt)
		end
		return
	end
	if boss.Fired == 0 then
		boss.Fired = 1
		local from = BossKit.Here(enemy)
		local to = from
		if target then
			to = BossKit.Lead(target, hops.Lead * (lands - leaves) / boss.Rate, tools)
			local way = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
			if way.Magnitude > hops.Range then
				local x, z = from.X + way.Unit.X * hops.Range, from.Z + way.Unit.Z * hops.Range
				to = Vector3.new(x, tools.Ground(x, to.Y, z) or to.Y, z)
			end
			-- Never into a wall or onto a roof: it lands where it stands instead.
			local top = from:Lerp(to, 0.5) + Vector3.new(0, hops.Height + 3, 0)
			if math.abs(to.Y - from.Y) > 8 or not BossKit.Sees(from + Vector3.new(0, 4, 0), top, tools)
				or not BossKit.Sees(top, to + Vector3.new(0, 4, 0), tools)
			then
				to = from
			end
		end
		data.From, data.To = from, to
		local seconds = (lands - t) / boss.Rate
		BossKit.Mark(enemy, to, hops.Radius, seconds, tools)
		BossKit.Shell(now + seconds, to, hops.Damage * enemy.Damage, hops.Radius)
		enemy.Flying = true
	end
	if boss.Fired == 1 then
		local u = math.min((t - leaves) / (lands - leaves), 1)
		local at = data.From:Lerp(data.To, u) + Vector3.new(0, 4 * hops.Height * u * (1 - u), 0)
		enemy.X, enemy.Y, enemy.Z = at.X, at.Y, at.Z
		if u >= 1 then
			boss.Fired = 2
			enemy.Flying = false
			tools.Back(enemy)
			BossKit.Wave(enemy, data.To, now, hops.Speed, hops.Reach, hops.Wave * enemy.Damage, tools)
		end
	end
end

local function spit(enemy: any, boss: BossKit.State, config: any, t: number, now: number, dt: number, prey: { Prey }, tools: Tools)
	local lumps = config.Grenades
	local target = BossKit.Find(prey, boss.Target)
	if target then
		tools.Face(enemy, target.Position.X - enemy.X, target.Position.Z - enemy.Z, dt)
	end
	while boss.Fired < MegaSlimeMoves.SpitShots and t + BossKit.Early * boss.Rate >= MegaSlimeMoves.SpitFirst + boss.Fired * MegaSlimeMoves.SpitGap do
		local at: Vector3
		if not boss.Target then
			at = BossKit.HitWard(enemy, config.Siege, MegaSlimeMoves.SpitShots, tools)
		else
			local p = if boss.Fired == 0 then target else BossKit.Anyone(enemy, prey, lumps.Range)
			if not p then
				return
			end
			at = BossKit.Lead(p, lumps.Lead * lumps.Flight, tools)
			local angle, off = random:NextNumber(0, 2 * math.pi), if boss.Fired == 0 then 0 else random:NextNumber(0.4, 1) * lumps.Scatter
			local x, z = at.X + math.cos(angle) * off, at.Z + math.sin(angle) * off
			at = Vector3.new(x, tools.Ground(x, at.Y, z) or at.Y, z)
			local burn = if boss.Stage >= 2 then config.Burn else nil
			BossKit.Shell(boss.At + (MegaSlimeMoves.SpitFirst + boss.Fired * MegaSlimeMoves.SpitGap) / boss.Rate + lumps.Flight, at,
				lumps.Damage * enemy.Damage, lumps.Radius, burn and burn.Seconds, burn and burn.Damage * enemy.Damage)
		end
		tools.Push(EnemyNet.Op.Shell, enemy.Id, at.X, at.Y, at.Z, if boss.Target then boss.Fired else boss.Fired + 100)
		boss.Fired += 1
	end
end

--[[ It cannot hold together. Three smaller ones are where it was. ]]
local function split(enemy: any, boss: BossKit.State, config: any, tools: Tools)
	local count = config.Split.Count
	local health = enemy.Health / count
	-- What all three have between them, for the bar.
	local group = { Total = enemy.Health, Share = config.Stages[2], Left = count, Kind = enemy.Kind }
	for i = 1, count do
		local angle = enemy.Yaw + 2 * math.pi * i / count
		local x, z = enemy.X + math.sin(angle) * config.Split.Out, enemy.Z + math.cos(angle) * config.Split.Out
		BossKit.Call({
			Kind = config.Split.Kind, S = enemy.S, At = Vector3.new(x, tools.Ground(x, enemy.Y, z) or enemy.Y, z), Options = enemy.Options,
			Done = function(piece)
				piece.Health, piece.MaxHealth, piece.Group = health, health, group
				piece.DamageBy = table.clone(enemy.DamageBy)
				piece.Boss.Angry = true
				piece.Boss.RestUntil = piece.ThinkAt + 0.5 * i
				tools.Back(piece)
			end,
		})
	end
	tools.Remove(enemy)
end

--[[ Little ones come away as it is hurt. ]]
local function shed(enemy: any, boss: BossKit.State, config: any, tools: Tools)
	local sheds = config.Shed
	local data = boss.Data
	data.ShedAt = data.ShedAt or enemy.MaxHealth * (1 - sheds.Every)
	if enemy.Health > data.ShedAt then
		return
	end
	data.ShedAt = enemy.Health - enemy.MaxHealth * sheds.Every
	for _ = 1, math.min(sheds.Count, sheds.Most - tools.Count(sheds.Kind)) do
		local angle = random:NextNumber(0, 2 * math.pi)
		BossKit.Call({ Kind = sheds.Kind, S = enemy.S, Options = enemy.Options,
			At = BossKit.Here(enemy) + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (enemy.Radius + 1) })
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
	local p = BossKit.Anyone(enemy, prey, config.Hop.Range + 6)
	if enemy.State == "Siege" then
		boss.WardNext = not boss.WardNext
		if not boss.WardNext or not p then
			return go("Spit", nil, 0)
		end
	end
	-- Its first way of getting at you, and then the other.
	if config.Grenades and boss.Stage >= 2 and now >= (boss.ReadyAt.Spit or 0) then
		local far = BossKit.Anyone(enemy, prey, config.Grenades.Range)
		if far then
			return go("Spit", far.Player, config.Grenades.Cooldown)
		end
	end
	if p and now >= (boss.ReadyAt.Hop or 0) then
		return go("Hop", p.Player, config.Hop.Cooldown)
	end
	return false
end

function MegaSlimeBrain.Step(enemy: any, now: number, dt: number, prey: { Prey }, tools: Tools)
	local boss = enemy.Boss :: BossKit.State
	local config = enemy.Definition.Boss :: any
	if not boss.Arrived then
		boss.Arrived = true
		if not config.Piece then
			BossKit.SetFloor(enemy, config.Stages)
			BossKit.Begin(enemy, boss, "Roar", nil, now, tools)
		end
	end

	local move = boss.Move
	if move then
		local t = (now - boss.At) * (if boss.Data.Changing then 1 else boss.Rate)
		if move == "Hop" then
			hop(enemy, boss, config, t, now, dt, prey, tools)
		elseif move == "Spit" then
			spit(enemy, boss, config, t, now, dt, prey, tools)
		elseif move == "Split" and t >= MegaSlimeMoves.SplitAt then
			split(enemy, boss, config, tools)
			return
		elseif move == "Gulp" and boss.Fired == 0 and t >= MegaSlimeMoves.GulpAt then
			boss.Fired = 1
			BossKit.Wave(enemy, BossKit.Here(enemy), now, config.Hop.Speed, config.Hop.Reach, config.Hop.Wave * enemy.Damage, tools)
		end
		if t < BossKit.Seconds(enemy, move) then
			return
		end
		boss.Move = nil
		boss.Data.Changing = nil
		boss.Shield = false
		boss.RestUntil = now + config.Rest[math.min(boss.Stage, #config.Rest)]
	end

	if BossKit.Beaten(enemy) then
		BossKit.Advance(enemy, boss, config.Stages, config.Rate[boss.Stage + 1], if boss.Stage == 1 then "Gulp" else "Split", now, tools)
		return
	end
	if config.Shed then
		shed(enemy, boss, config, tools)
	end
	if choose(enemy, boss, config, now, prey, tools) then
		return
	end
	BossKit.March(enemy, config.SiegeReach, now, dt, tools)
end

return MegaSlimeBrain
