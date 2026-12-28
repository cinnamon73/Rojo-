--!strict
--[[
	CatapultBrain — what a goblin catapult does instead of marching.

	It rolls up the main road, and only that one, to a free spot in the field, well short of the wall, and stays
	there. Then it turns to face somewhere in the town and throws a goblin over the wall
	into it, again and again, until somebody destroys it. It never hurts anyone itself.

	EnemyService calls Step and does the actual throwing: see "Thrown" in there.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyConfig = require(ReplicatedStorage:WaitForChild("Config").EnemyConfig)
local CatapultMoves: any = require(ReplicatedStorage:WaitForChild("Modules").CatapultMoves)

local CatapultBrain = {}

export type State = {
	Slot: number,
	NextAt: number, -- when it may throw again
	Aim: Landing?, -- where the next one is going
	ThrowAt: number?, -- set while the arm is on its way up
	BusyUntil: number, -- winding back down and loading
}
-- A place on a road where someone can come down.
export type Landing = { Position: Vector3, Road: any, S: number }

export type Tools = {
	Swing: (enemy: any) -> (),
	Lane: (enemy: any, s: number, lane: number) -> (number, number),
	Speed: (enemy: any) -> number,
	-- Is that spot in the field free?
	Free: (slot: number) -> boolean,
	-- Somewhere in the town it can reach, or nil if nothing came up this time.
	Landing: (from: Vector3) -> Landing?,
}

export type Throw = { Owner: any, From: Vector3, To: Landing, Kind: string }
local throws: { Throw } = {}

--[[ Everything thrown since last asked. ]]
function CatapultBrain.TakeThrows(): { Throw }
	local list = throws
	throws = {}
	return list
end

--[[ Turns like something on four wheels. True once it faces that way. ]]
local function turnTo(enemy: any, dx: number, dz: number, rate: number, dt: number): boolean
	local gap = (math.atan2(-dx, -dz) - enemy.Yaw + math.pi) % (2 * math.pi) - math.pi
	enemy.Yaw += math.clamp(gap, -rate * dt, rate * dt)
	return math.abs(gap) < 0.05
end

local function newState(config: EnemyConfig.Thrower, now: number, tools: Tools): State
	local slot = #config.Spots
	for i = 1, #config.Spots do
		if tools.Free(i) then
			slot = i
			break
		end
	end
	return { Slot = slot, NextAt = now, Aim = nil, ThrowAt = nil, BusyUntil = 0 }
end

function CatapultBrain.Step(enemy: any, now: number, dt: number, tools: Tools)
	local config = enemy.Definition.Thrower :: EnemyConfig.Thrower
	local state: State = enemy.Machine or newState(config, now, tools)
	enemy.Machine = state

	if state.ThrowAt then
		if now >= state.ThrowAt and state.Aim then
			-- That is his middle, and everything here goes by the feet.
			local from: Vector3 = CatapultMoves.ThrowFrom - Vector3.new(0, 3, 0)
			local at = Vector3.new(enemy.X, enemy.Y, enemy.Z) + CFrame.Angles(0, enemy.Yaw, 0) * from
			table.insert(throws, { Owner = enemy, From = at, To = state.Aim, Kind = config.Throws })
			state.ThrowAt, state.Aim = nil, nil
		end
		return
	end
	if now < state.BusyUntil then
		return
	end

	local spot = config.Spots[state.Slot]
	local dx, dz = spot.X - enemy.X, spot.Y - enemy.Z
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance > 1 then
		-- Down the middle of the road until it is nearly there: that is the part with
		-- nothing on it to catch on.
		if dz > 16 then
			local x, z = tools.Lane(enemy, enemy.S + 8, 0)
			dx, dz = x - enemy.X, z - enemy.Z
		end
		turnTo(enemy, dx, dz, 1.4, dt)
		local move = math.min(distance, tools.Speed(enemy) * dt)
		-- Rolls the way it is pointing, more or less, so it curves in and does not slide.
		local way = Vector3.new(dx, 0, dz).Unit
		enemy.X += way.X * move
		enemy.Z += way.Z * move
		return
	end

	enemy.State = "Siege"
	if now < state.NextAt then
		return
	end
	local aim = state.Aim
	if not aim then
		aim = tools.Landing(Vector3.new(enemy.X, enemy.Y + 7, enemy.Z))
		state.Aim = aim
		if not aim then
			state.NextAt = now + 0.5
			return
		end
	end
	if turnTo(enemy, aim.Position.X - enemy.X, aim.Position.Z - enemy.Z, 0.7, dt) then
		state.ThrowAt = now + CatapultMoves.ThrowAt
		state.BusyUntil = now + CatapultMoves.AttackDuration
		state.NextAt = now + config.Cooldown
		tools.Swing(enemy)
	end
end

return CatapultBrain
