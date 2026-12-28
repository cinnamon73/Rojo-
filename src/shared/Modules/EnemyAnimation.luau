--!strict
--[[
	EnemyAnimation — looks up the animation set for an articulated enemy.

	The poses live in their own modules: GunGoblinMoves, SpitSlimeMoves, MageMoves,
	WarWolfMoves, SmgWarriorMoves, KingMoves, WarlockMoves, BonelingMoves, BoneLordMoves,
	AlphaMoves and MegaSlimeMoves. GoblinMoves, SkeletonMoves and WolfMoves belong to the old
	bodies, and nothing plays them. Each poses its rig as an offset from the `RestC0` attribute
	stored on every joint, never by compounding onto the live value.
]]

local AlphaMoves = require(script.Parent.AlphaMoves)
local BoneLordMoves = require(script.Parent.BoneLordMoves)
local BonelingMoves = require(script.Parent.BonelingMoves)
local CatapultMoves = require(script.Parent.CatapultMoves)
local GunGoblinMoves = require(script.Parent.GunGoblinMoves)
local KingMoves = require(script.Parent.KingMoves)
local MageMoves = require(script.Parent.MageMoves)
local MegaSlimeMoves = require(script.Parent.MegaSlimeMoves)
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
	-- SwapAt is when it becomes its next stage's body, in seconds.
	Moves: { [string]: { Play: (Joints, number) -> (), Seconds: number, SwapAt: number? } }?,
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
	-- Never on the ground. FallAfter is how long into its death it drops out of the air.
	Flies: boolean?,
	FallAfter: number?,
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

local BoneLordSet: Set = {
	Idle = BoneLordMoves.Idle,
	Walk = BoneLordMoves.Walk,
	WalkRate = 1,
	Attack = BoneLordMoves.Spit,
	AttackDuration = BoneLordMoves.SpitDuration,
	AttackImpactPhase = BoneLordMoves.SpitFirst / BoneLordMoves.SpitDuration,
	Flinch = BoneLordMoves.Flinch,
	FlinchSeconds = 0.6,
	Moves = {
		Spit = { Play = BoneLordMoves.Spit, Seconds = BoneLordMoves.SpitDuration },
		Roar = { Play = BoneLordMoves.Roar, Seconds = BoneLordMoves.RoarDuration },
		Swoop = { Play = BoneLordMoves.Swoop, Seconds = BoneLordMoves.SwoopDuration },
		Ring = { Play = BoneLordMoves.Ring, Seconds = BoneLordMoves.RingDuration },
		Change = { Play = BoneLordMoves.Change, Seconds = BoneLordMoves.ChangeDuration, SwapAt = BoneLordMoves.ChangeDuration * 0.52 },
	},
	Death = BoneLordMoves.Death,
	DeathDuration = BoneLordMoves.DeathDuration,
	Flies = true,
	FallAfter = BoneLordMoves.DeathDuration * 0.32,
}
local BoneHandSet: Set = {
	Idle = BoneLordMoves.HandIdle,
	Walk = BoneLordMoves.HandWalk,
	WalkRate = 1,
	Attack = BoneLordMoves.HandSlam,
	AttackDuration = BoneLordMoves.SlamDuration,
	AttackImpactPhase = BoneLordMoves.SlamImpactPhase,
	Flinch = BoneLordMoves.HandFlinch,
	FlinchSeconds = 0.5,
	Moves = {
		Pound = { Play = BoneLordMoves.HandSlam, Seconds = BoneLordMoves.SlamDuration },
		Palm = { Play = BoneLordMoves.HandPalm, Seconds = BoneLordMoves.PalmDuration },
	},
	Death = BoneLordMoves.HandDeath,
	DeathDuration = BoneLordMoves.HandDeathDuration,
	Heavy = true,
	Flies = true,
	FallAfter = BoneLordMoves.HandDeathDuration * 0.36,
}

local AlphaSet: Set = {
	Idle = AlphaMoves.Idle,
	Walk = AlphaMoves.Walk,
	WalkRate = 9 / AlphaMoves.StepStuds, -- its WalkSpeed in EnemyConfig, so its paws do not slide
	Attack = AlphaMoves.Slash,
	AttackDuration = AlphaMoves.SlashDuration,
	AttackImpactPhase = AlphaMoves.SlashAt / AlphaMoves.SlashDuration,
	Flinch = AlphaMoves.Flinch,
	FlinchSeconds = 0.6,
	Pounce = {
		Ready = AlphaMoves.PounceReady, Fly = AlphaMoves.PounceFly,
		Land = AlphaMoves.PounceLand, Knocked = AlphaMoves.Knocked,
		ReadySeconds = AlphaMoves.ReadySeconds, LandSeconds = AlphaMoves.LandSeconds,
		KnockedSeconds = AlphaMoves.KnockedSeconds,
	},
	Moves = {
		Slash = { Play = AlphaMoves.Slash, Seconds = AlphaMoves.SlashDuration },
		Howl = { Play = AlphaMoves.Howl, Seconds = AlphaMoves.HowlDuration },
		Ignite = { Play = AlphaMoves.Ignite, Seconds = AlphaMoves.IgniteDuration, SwapAt = AlphaMoves.IgniteAt },
		Arise = { Play = AlphaMoves.Arise, Seconds = AlphaMoves.AriseDuration, SwapAt = AlphaMoves.AriseAt },
		Vanish = { Play = AlphaMoves.Vanish, Seconds = AlphaMoves.VanishDuration },
		Appear = { Play = AlphaMoves.Appear, Seconds = AlphaMoves.AppearDuration },
	},
	Death = AlphaMoves.Death,
	DeathDuration = AlphaMoves.DeathDuration,
}

local MegaSlimeSet: Set = {
	Idle = MegaSlimeMoves.Idle,
	Walk = MegaSlimeMoves.Walk,
	WalkRate = 1,
	Attack = MegaSlimeMoves.Spit,
	AttackDuration = MegaSlimeMoves.SpitDuration,
	AttackImpactPhase = MegaSlimeMoves.SpitFirst / MegaSlimeMoves.SpitDuration,
	Lobs = { Shots = MegaSlimeMoves.SpitShots, Gap = MegaSlimeMoves.SpitGap, First = MegaSlimeMoves.SpitFirst },
	Flinch = MegaSlimeMoves.Flinch,
	FlinchSeconds = 0.6,
	Moves = {
		Hop = { Play = MegaSlimeMoves.Hop, Seconds = MegaSlimeMoves.HopDuration },
		Spit = { Play = MegaSlimeMoves.Spit, Seconds = MegaSlimeMoves.SpitDuration },
		Roar = { Play = MegaSlimeMoves.Roar, Seconds = MegaSlimeMoves.RoarDuration },
		Gulp = { Play = MegaSlimeMoves.Gulp, Seconds = MegaSlimeMoves.GulpDuration, SwapAt = MegaSlimeMoves.GulpAt },
		Split = { Play = MegaSlimeMoves.Split, Seconds = MegaSlimeMoves.SplitDuration },
	},
	Death = MegaSlimeMoves.Death,
	DeathDuration = MegaSlimeMoves.DeathDuration,
	BurstPhase = MegaSlimeMoves.BurstPhase,
}

-- The wire format of bosses' moves and of spells, so add to the end.
EnemyAnimation.MoveOrder = { "Rifle", "Lob", "Slam", "Roar", "Raise", "Vanish", "Appear", "Rise",
	"Spit", "Swoop", "Ring", "Change", "Pound", "Palm", "Slash", "Howl", "Ignite", "Arise", "Hop", "Gulp", "Split" }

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
	BoneLord = BoneLordSet,
	BoneHandR = BoneHandSet,
	BoneHandL = BoneHandSet,
	Alpha = AlphaSet,
	MegaSlime = MegaSlimeSet,
	MegaSlimeSplit = MegaSlimeSet,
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
