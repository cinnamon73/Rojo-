--!strict
--[[
	EnemyAnimation — looks up the animation set for an articulated enemy.

	The poses live in their own modules: GunGoblinMoves, SpitSlimeMoves, MageMoves,
	WarWolfMoves, SmgWarriorMoves, KingMoves, WarlockMoves and BonelingMoves. GoblinMoves, SkeletonMoves and WolfMoves belong to the old
	bodies, and nothing plays them. Each poses its rig as an offset from the `RestC0` attribute
	stored on every joint, never by compounding onto the live value.
]]

local BonelingMoves = require(script.Parent.BonelingMoves)
local CatapultMoves = require(script.Parent.CatapultMoves)
local GunGoblinMoves = require(script.Parent.GunGoblinMoves)
local KingMoves = require(script.Parent.KingMoves)
local MageMoves = require(script.Parent.MageMoves)
local SmgWarriorMoves = require(script.Parent.SmgWarriorMoves)
local SpitSlimeMoves = require(script.Parent.SpitSlimeMoves)
local WarWolfMoves = require(script.Parent.WarWolfMoves)
local WarlockMoves = require(script.Parent.WarlockMoves)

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
	-- Set if one attack is several shots. The first goes at AttackImpactPhase, and
	-- the rest follow Gap seconds apart.
	Burst: { Shots: number, Gap: number, First: number? }?,
	-- For bosses, which have several attacks. See BossBrain. First is seconds into
	-- the move that the first shot goes, and SlamAt when the slam lands.
	Moves: { [string]: { Play: (Joints, number) -> (), Seconds: number } }?,
	Lobs: { Shots: number, Gap: number, First: number }?,
	SlamAt: number?,
	-- For spellcasters, whose spells are Moves too. See SpellBrain. RaiseAt is when
	-- the staff lands, and SkullsFrom where each skull of a volley leaves from:
	-- across, up and forward of its feet, in studs.
	RaiseAt: number?,
	SkullsFrom: { Vector3 }?,
	FlinchSeconds: number?,
	WalkRate: number?, -- how fast its walk is played; 1.3 if not said
	-- Set if it bursts: when, as a share of the death. The splash goes then.
	BurstPhase: number?,
	-- Only for enemies with a Pounce in EnemyConfig. How long it flies depends on
	-- how far, so that is not here.
	Pounce: {
		Ready: (Joints, number) -> (), Fly: (Joints, number) -> (),
		Land: (Joints, number) -> (), Knocked: (Joints, number) -> (),
		ReadySeconds: number, LandSeconds: number, KnockedSeconds: number,
	}?,
	-- For whatever a catapult throws.
	Thrown: { Fly: (Joints, number) -> (), Land: (Joints, number) -> (), LandSeconds: number }?,
	-- A machine: does not spin round to fall away from you, nor jump at every bullet.
	Heavy: boolean?,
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
	Thrown = { Fly = GunGoblinMoves.Fly, Land = GunGoblinMoves.Land, LandSeconds = GunGoblinMoves.LandSeconds },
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

local WarriorSet: Set = {
	Idle = SmgWarriorMoves.Idle,
	Walk = SmgWarriorMoves.Walk,
	Attack = SmgWarriorMoves.Attack,
	Flinch = SmgWarriorMoves.Flinch,
	AttackDuration = SmgWarriorMoves.AttackDuration,
	AttackImpactPhase = SmgWarriorMoves.AttackImpactPhase,
	Burst = { Shots = SmgWarriorMoves.Shots, Gap = SmgWarriorMoves.ShotGap },
	Death = SmgWarriorMoves.Death,
	DeathDuration = SmgWarriorMoves.DeathDuration,
}

local KingSet: Set = {
	Idle = KingMoves.Idle,
	Walk = KingMoves.Walk,
	-- Only bosses use Moves, but every set must have an attack.
	Attack = KingMoves.Rifle,
	Flinch = KingMoves.Flinch,
	FlinchSeconds = 0.7,
	WalkRate = 1,
	AttackDuration = KingMoves.RifleDuration,
	AttackImpactPhase = KingMoves.RifleFirst / KingMoves.RifleDuration,
	Burst = { Shots = KingMoves.RifleShots, Gap = KingMoves.RifleGap, First = KingMoves.RifleFirst },
	Lobs = { Shots = KingMoves.LobShots, Gap = KingMoves.LobGap, First = KingMoves.LobFirst },
	SlamAt = KingMoves.SlamDuration * KingMoves.SlamImpactPhase,
	Moves = {
		Rifle = { Play = KingMoves.Rifle, Seconds = KingMoves.RifleDuration },
		Lob = { Play = KingMoves.Lob, Seconds = KingMoves.LobDuration },
		Slam = { Play = KingMoves.Slam, Seconds = KingMoves.SlamDuration },
		Roar = { Play = KingMoves.Roar, Seconds = KingMoves.RoarDuration },
	},
	Death = KingMoves.Death,
	DeathDuration = KingMoves.DeathDuration,
}

local skullsFrom = {}
for _, from in pairs(WarlockMoves.VolleyFrom) do
	table.insert(skullsFrom, Vector3.new(from.X, from.Y - WarlockMoves.GroundOffset, -from.Z))
end
local WarlockSet: Set = {
	Idle = WarlockMoves.Idle,
	Walk = WarlockMoves.Walk,
	WalkRate = 1.4,
	Attack = WarlockMoves.Volley,
	AttackDuration = WarlockMoves.VolleyDuration,
	AttackImpactPhase = WarlockMoves.VolleyImpactPhase,
	SkullsFrom = skullsFrom,
	RaiseAt = WarlockMoves.RaiseDuration * WarlockMoves.RaiseImpactPhase,
	Flinch = WarlockMoves.Flinch,
	FlinchSeconds = WarlockMoves.FlinchSeconds,
	Moves = {
		Raise = { Play = WarlockMoves.Raise, Seconds = WarlockMoves.RaiseDuration },
		Vanish = { Play = WarlockMoves.Vanish, Seconds = WarlockMoves.VanishDuration },
		Appear = { Play = WarlockMoves.Appear, Seconds = WarlockMoves.AppearDuration },
	},
	Death = WarlockMoves.Death,
	DeathDuration = WarlockMoves.DeathDuration,
}

local BonelingSet: Set = {
	Idle = BonelingMoves.Idle,
	Walk = BonelingMoves.Walk,
	WalkRate = 1.6,
	Attack = BonelingMoves.Attack,
	AttackDuration = BonelingMoves.AttackDuration,
	AttackImpactPhase = BonelingMoves.AttackImpactPhase,
	Flinch = BonelingMoves.Flinch,
	FlinchSeconds = BonelingMoves.FlinchSeconds,
	Moves = {
		Rise = { Play = BonelingMoves.Rise, Seconds = BonelingMoves.RiseDuration },
	},
	Death = BonelingMoves.Death,
	DeathDuration = BonelingMoves.DeathDuration,
}

local CatapultSet: Set = {
	Idle = CatapultMoves.Idle,
	Walk = CatapultMoves.Walk,
	WalkRate = 1.37, -- its WalkSpeed in EnemyConfig, over the speed its walk was made for
	Attack = CatapultMoves.Attack,
	AttackDuration = CatapultMoves.AttackDuration,
	AttackImpactPhase = CatapultMoves.AttackImpactPhase,
	Flinch = CatapultMoves.Flinch,
	FlinchSeconds = CatapultMoves.FlinchSeconds,
	Death = CatapultMoves.Death,
	DeathDuration = CatapultMoves.DeathDuration,
	Heavy = true,
}

-- The wire format of bosses' moves and of spells, so add to the end.
EnemyAnimation.MoveOrder = { "Rifle", "Lob", "Slam", "Roar", "Raise", "Vanish", "Appear", "Rise" }

EnemyAnimation.Sets = {
	Goblin = GoblinSet,
	Slime = SlimeSet,
	Skeleton = SkeletonSet,
	Wolf = WolfSet,
	GoblinWarrior = WarriorSet,
	GoblinKing = KingSet,
	BoneWarlock = WarlockSet,
	Boneling = BonelingSet,
	Catapult = CatapultSet,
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
