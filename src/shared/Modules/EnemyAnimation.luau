--!strict
--[[
	EnemyAnimation — looks up the animation set for an articulated enemy.

	The poses live in their own modules: GunGoblinMoves, SpitSlimeMoves, MageMoves
	and WarWolfMoves. GoblinMoves, SkeletonMoves and WolfMoves belong to the old
	bodies, and nothing plays them. Each poses its rig as an offset from the `RestC0` attribute
	stored on every joint, never by compounding onto the live value.
]]

local GunGoblinMoves = require(script.Parent.GunGoblinMoves)
local MageMoves = require(script.Parent.MageMoves)
local SpitSlimeMoves = require(script.Parent.SpitSlimeMoves)
local WarWolfMoves = require(script.Parent.WarWolfMoves)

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
	-- Optional. Without one, HordeController flings the body away instead.
	Death: ((Joints, number) -> ())?,
	DeathDuration: number?,
	-- Set if it bursts: when, as a share of the death. The splash goes then.
	BurstPhase: number?,
	-- Only for enemies with a Pounce in EnemyConfig. How long it flies depends on
	-- how far, so that is not here.
	Pounce: {
		Ready: (Joints, number) -> (), Fly: (Joints, number) -> (),
		Land: (Joints, number) -> (), Knocked: (Joints, number) -> (),
		ReadySeconds: number, LandSeconds: number, KnockedSeconds: number,
	}?,
}

--[[
	One entry per articulated rig, keyed by the `Rig` name in EnemyConfig.
]]
-- Declared as locals first: Luau will not parse a `::` cast applied to a table
-- constructor that is itself a field of another table.
local SlimeSet: Set = {
	Idle = SpitSlimeMoves.Idle,
	Walk = SpitSlimeMoves.Walk,
	Attack = SpitSlimeMoves.Attack,
	Flinch = SpitSlimeMoves.Flinch,
	AttackDuration = SpitSlimeMoves.AttackDuration,
	AttackImpactPhase = SpitSlimeMoves.AttackImpactPhase,
	Death = SpitSlimeMoves.Death,
	DeathDuration = SpitSlimeMoves.DeathDuration,
	BurstPhase = SpitSlimeMoves.BurstPhase,
}
local GoblinSet: Set = {
	Idle = GunGoblinMoves.Idle,
	Walk = GunGoblinMoves.Walk,
	Attack = GunGoblinMoves.Attack,
	Flinch = GunGoblinMoves.Flinch,
	AttackDuration = GunGoblinMoves.AttackDuration,
	AttackImpactPhase = GunGoblinMoves.AttackImpactPhase,
	Death = GunGoblinMoves.Death,
	DeathDuration = GunGoblinMoves.DeathDuration,
}
local SkeletonSet: Set = {
	Idle = MageMoves.Idle,
	Walk = MageMoves.Walk,
	Attack = MageMoves.Attack,
	Flinch = MageMoves.Flinch,
	AttackDuration = MageMoves.AttackDuration,
	AttackImpactPhase = MageMoves.AttackImpactPhase,
	Death = MageMoves.Death,
	DeathDuration = MageMoves.DeathDuration,
}

local WolfSet: Set = {
	Idle = WarWolfMoves.Idle,
	Walk = WarWolfMoves.Walk,
	Attack = WarWolfMoves.Attack,
	Flinch = WarWolfMoves.Flinch,
	AttackDuration = WarWolfMoves.AttackDuration,
	AttackImpactPhase = WarWolfMoves.AttackImpactPhase,
	Death = WarWolfMoves.Death,
	DeathDuration = WarWolfMoves.DeathDuration,
	Pounce = {
		Ready = WarWolfMoves.PounceReady, Fly = WarWolfMoves.PounceFly,
		Land = WarWolfMoves.PounceLand, Knocked = WarWolfMoves.Knocked,
		ReadySeconds = WarWolfMoves.ReadySeconds, LandSeconds = WarWolfMoves.LandSeconds,
		KnockedSeconds = WarWolfMoves.KnockedSeconds,
	},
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
