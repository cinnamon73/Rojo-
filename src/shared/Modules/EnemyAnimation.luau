--!strict
--[[
	EnemyAnimation — looks up the animation set for an articulated enemy.

	The poses live in their own modules: GoblinMoves, SlimeMoves, SkeletonMoves
	and WolfMoves. Each poses its rig as an offset from the `RestC0` attribute
	stored on every joint, never by compounding onto the live value.
]]

local GoblinMoves = require(script.Parent.GoblinMoves)
local SkeletonMoves = require(script.Parent.SkeletonMoves)
local SlimeMoves = require(script.Parent.SlimeMoves)
local WolfMoves = require(script.Parent.WolfMoves)

local EnemyAnimation = {}

export type Joints = { [string]: Motor6D }

--========================================================================
-- Dispatch
--========================================================================

export type Set = {
	Idle: (Joints, number, number) -> (),
	Walk: (Joints, number, number) -> (),
	Attack: (Joints, number, number) -> (),
	Flinch: (Joints, number, number) -> (),
	AttackDuration: number,
	AttackImpactPhase: number,
}

--[[
	One entry per articulated rig, keyed by the `Rig` name in EnemyConfig.
]]
-- Declared as locals first: Luau will not parse a `::` cast applied to a table
-- constructor that is itself a field of another table.
local SlimeSet: Set = {
	Idle = SlimeMoves.Idle,
	Walk = SlimeMoves.Walk,
	Attack = SlimeMoves.Attack,
	Flinch = SlimeMoves.Flinch,
	AttackDuration = SlimeMoves.AttackDuration,
	AttackImpactPhase = SlimeMoves.AttackImpactPhase,
}
local GoblinSet: Set = {
	Idle = GoblinMoves.Idle,
	Walk = GoblinMoves.Walk,
	Attack = GoblinMoves.Attack,
	Flinch = GoblinMoves.Flinch,
	AttackDuration = GoblinMoves.AttackDuration,
	AttackImpactPhase = GoblinMoves.AttackImpactPhase,
}
local SkeletonSet: Set = {
	Idle = SkeletonMoves.Idle,
	Walk = SkeletonMoves.Walk,
	Attack = SkeletonMoves.Attack,
	Flinch = SkeletonMoves.Flinch,
	AttackDuration = SkeletonMoves.AttackDuration,
	AttackImpactPhase = SkeletonMoves.AttackImpactPhase,
}

local WolfSet: Set = {
	Idle = WolfMoves.Idle,
	Walk = WolfMoves.Walk,
	Attack = WolfMoves.Attack,
	Flinch = WolfMoves.Flinch,
	AttackDuration = WolfMoves.AttackDuration,
	AttackImpactPhase = WolfMoves.AttackImpactPhase,
}

EnemyAnimation.Sets = {
	Goblin = GoblinSet,
	Slime = SlimeSet,
	Skeleton = SkeletonSet,
	Wolf = WolfSet,
}

--[[
	Returns the pose set for a rig name. An unknown or missing name falls back
	to the goblin's rather than erroring — a typo in a config should make an
	enemy animate oddly, not stop the client's animation loop for every enemy
	on screen.
]]
function EnemyAnimation.Get(rigName: string?): Set
	if rigName then
		local found = EnemyAnimation.Sets[rigName]
		if found then
			return found
		end
	end
	return EnemyAnimation.Sets.Goblin
end

return EnemyAnimation
