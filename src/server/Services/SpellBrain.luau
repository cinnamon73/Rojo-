--!strict
--[[
	SpellBrain — the bone warlock's magic. EnemyService asks it first, for any
	enemy with a Magic state, and carries on as usual when it answers no.

	  Raise            slams the staff down and small skeletons climb out in front.
	                   They are his: they fall apart when he dies
	  Vanish, Appear   every time he loses a good part of his health, he sinks into
	                   the ground and comes up somewhere else
	  Rise             what a small skeleton does first: climb out. Not a choice

	It stands still for all of these. His skulls are an ordinary attack; see Chase
	in EnemyConfig. Timing comes from EnemyAnimation, like every other enemy's.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local EnemyAnimation = require(Modules.EnemyAnimation)
local EnemyConfig = require(Config.EnemyConfig)
local EnemyNet = require(Modules.EnemyNet)

local random = Random.new()

local SpellBrain = {}

export type State = {
	Cast: string?, At: number, Done: boolean,
	NextRaiseAt: number, NextBlinkAt: number,
	BlinkBelow: number, -- the share of health at which it next slips away
}

--[[ What EnemyService lends it. ]]
export type Tools = {
	Push: (op: number, id: number, a: number?, b: number?, c: number?, d: number?) -> (),
	Face: (enemy: any, dx: number, dz: number, dt: number) -> (),
	Lane: (enemy: any, s: number, lane: number) -> (number, number),
	Ground: (x: number, y: number, z: number) -> number?,
	RoadLength: (enemy: any) -> number,
	-- How many of its own it has standing, and how many there are altogether.
	Count: (owner: any) -> (number, number),
	World: RaycastParams,
}

-- For EnemyService to spawn once it is done looping over everyone.
export type Call = { Kind: string, Owner: any, Position: Vector3, At: number }
local calls: { Call } = {}

function SpellBrain.New(cast: string?, now: number): State
	return { Cast = cast, At = now, Done = false, NextRaiseAt = now + 2, NextBlinkAt = 0, BlinkBelow = 1 }
end

local function secondsOf(enemy: any, cast: string): number
	return (EnemyAnimation.Get(enemy.Kind).Moves :: any)[cast].Seconds
end

local function begin(enemy: any, magic: State, cast: string, now: number, tools: Tools)
	magic.Cast, magic.At, magic.Done = cast, now, false
	SpellBrain.Announce(enemy, cast, tools)
end

--[[ Tells everyone what it is doing, and where, because it may have just moved. ]]
function SpellBrain.Announce(enemy: any, cast: string, tools: Tools)
	tools.Push(EnemyNet.Op.Cast, enemy.Id, table.find(EnemyAnimation.MoveOrder, cast), enemy.X, enemy.Y, enemy.Z)
end

local CHEST = Vector3.new(0, 3, 0)

--[[ The ground at x, z if it is level with `from` and nothing is in between. ]]
local function openGround(from: Vector3, x: number, z: number, tools: Tools): Vector3?
	local ground = tools.Ground(x, from.Y, z)
	if not ground or math.abs(ground - from.Y) > 5 then
		return nil
	end
	local to = Vector3.new(x, ground, z)
	-- A little past it, so nobody comes up half inside a wall.
	local way = to - from
	if Workspace:Raycast(from + CHEST, way + way.Unit * 2, tools.World) then
		return nil
	end
	return to
end

local function raiseDead(enemy: any, config: EnemyConfig.Spells, now: number, tools: Tools)
	local own, all = tools.Count(enemy)
	local count = math.min(config.RaiseCount, config.RaiseMost - own, config.RaiseMostOfAll - all)
	local from = Vector3.new(enemy.X, enemy.Y, enemy.Z)
	for i = 1, count do
		local angle = enemy.Yaw + (i - (count + 1) / 2) * 0.72
		local at = openGround(from, enemy.X - math.sin(angle) * 7.5, enemy.Z - math.cos(angle) * 7.5, tools)
		table.insert(calls, {
			Kind = config.Raise, Owner = enemy, At = now + (i - 1) * 0.12,
			Position = at or from + Vector3.new(random:NextNumber(-2, 2), 0, random:NextNumber(-2, 2)),
		})
	end
end

--[[ Somewhere else to stand. On the road, unless it is already off it after someone. ]]
local function elsewhere(enemy: any, config: EnemyConfig.Spells, prey: { any }, tools: Tools): Vector3?
	local from = Vector3.new(enemy.X, enemy.Y, enemy.Z)
	local best: Vector3?, bestGap = nil, -1
	for _ = 1, 10 do
		local x, z
		if enemy.State == "Chase" then
			local angle, far = random:NextNumber(0, 2 * math.pi), random:NextNumber(config.BlinkNear, config.BlinkFar)
			x, z = enemy.X + math.cos(angle) * far, enemy.Z + math.sin(angle) * far
		else
			local s = enemy.S + random:NextNumber(-0.8, 0.8) * config.BlinkFar
			x, z = tools.Lane(enemy, math.clamp(s, 0, tools.RoadLength(enemy)), random:NextNumber(-0.9, 0.9))
		end
		local at = openGround(from, x, z, tools)
		if at and (at - from).Magnitude > config.BlinkNear * 0.5 then
			-- As far from the nearest player as it can get.
			local gap = 60
			for _, p in ipairs(prey) do
				gap = math.min(gap, (p.Position - at).Magnitude)
			end
			if gap > bestGap then
				best, bestGap = at, gap
			end
		end
	end
	return best
end

--[[ True if it is busy with a spell, so it should do nothing else. ]]
function SpellBrain.Step(enemy: any, now: number, dt: number, prey: { any }, tools: Tools): boolean
	local magic = enemy.Magic :: State
	local config = enemy.Definition.Spells :: EnemyConfig.Spells?
	local cast = magic.Cast

	if cast then
		local age = now - magic.At
		if cast == "Raise" and config then
			for _, p in ipairs(prey) do
				if p.Player == enemy.Target and not magic.Done then
					tools.Face(enemy, p.Position.X - enemy.X, p.Position.Z - enemy.Z, dt)
				end
			end
			if not magic.Done and age >= (EnemyAnimation.Get(enemy.Kind).RaiseAt or 0) then
				magic.Done = true
				raiseDead(enemy, config, now, tools)
			end
		end
		if age < secondsOf(enemy, cast) then
			return true
		end
		magic.Cast = nil
		if cast == "Vanish" and config then
			local to = elsewhere(enemy, config, prey, tools)
			if to then
				enemy.X, enemy.Y, enemy.Z = to.X, to.Y, to.Z
				for _, p in ipairs(prey) do
					if p.Player == enemy.Target then
						enemy.Yaw = math.atan2(to.X - p.Position.X, to.Z - p.Position.Z)
					end
				end
			end
			begin(enemy, magic, "Appear", now, tools)
			return true
		end
		return false
	end

	-- Never in the middle of a throw.
	if not config or enemy.LandAt then
		return false
	end
	local health = enemy.Health / enemy.MaxHealth
	if magic.BlinkBelow == 1 then
		magic.BlinkBelow = 1 - config.BlinkEvery
	end
	if health <= magic.BlinkBelow and now >= magic.NextBlinkAt then
		magic.BlinkBelow = health - config.BlinkEvery
		magic.NextBlinkAt = now + config.BlinkCooldown
		begin(enemy, magic, "Vanish", now, tools)
		return true
	end
	local fighting = enemy.State == "Chase" or enemy.State == "Siege" or health < 1
	if fighting and now >= magic.NextRaiseAt then
		local own, all = tools.Count(enemy)
		-- Not worth it for one.
		if config.RaiseMost - own >= 2 and config.RaiseMostOfAll - all >= 2 then
			magic.NextRaiseAt = now + config.RaiseCooldown * random:NextNumber(0.9, 1.2)
			begin(enemy, magic, "Raise", now, tools)
			return true
		end
		magic.NextRaiseAt = now + 1.5
	end
	return false
end

--[[ Everyone due out of the ground by now. ]]
function SpellBrain.TakeCalls(now: number): { Call }
	local ready = {}
	for i = #calls, 1, -1 do
		if now >= calls[i].At then
			table.insert(ready, table.remove(calls, i) :: Call)
		end
	end
	return ready
end

function SpellBrain.Clear()
	table.clear(calls)
end

return SpellBrain
