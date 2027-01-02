--!strict
--[[
	EnemyConfig — every enemy in the game, as data.

	Adding an enemy means adding an entry here and placing a spawn marker with
	a matching EnemyId attribute. No new scripts, no new models required — the
	Build field describes a placeholder rig that EnemyService assembles, and
	swapping in a real model later means setting ModelId instead.

	Balance intent for Verdant Fields: a level-1 player in starter gear kills a
	Slime in a handful of hits, loses to a Goblin Warrior, and needs real
	equipment before the Goblin King is survivable. Numbers below are tuned
	against the starting pistol (22 damage) and 100 player health. Waves scale
	health and damage up from these; see WaveConfig.
]]

export type EnemyAppearance = {
	-- "Blob" | "Biped" | "Quadruped" — which placeholder rig to assemble.
	Build: string,
	BodyColor: Color3,
	AccentColor: Color3,
	Material: Enum.Material,
	-- Overall scale multiplier applied to the rig.
	Scale: number,
	-- Set to use a real model from ServerStorage instead of a placeholder.
	ModelId: string?,
	--[[
		Name of an articulated rig in EnemyService.RIG_BUILDERS. When set, that rig is
		built INSTEAD of the `Build` placeholder above — jointed with Motor6Ds
		so it can be animated, rather than welded rigid.

		`Build` is still read as the fallback, so an enemy without a Rig keeps
		its old body exactly as it was.
	]]
	Rig: string?,
	--[[
		What bullets hit, in studs, centred on the root. Required because every
		sculpted body part has CanQuery off, so a bullet's raycast passes clean
		through the model. EnemyService adds one invisible box this size.
	]]
	Hitbox: Vector3,
	HitboxOffset: Vector3?,
}

--[[
	For shots that fly in an arc and can be seen coming. Dodge is then how close the
	ball has to pass to hit. Lead is how much of your running it allows for: 0 aims
	where you are, 1 where you will be. Slow is the share of your speed a direct hit
	takes, and Hurt multiplies the enemy's Damage for one.

	Hit or miss, it leaves a Pool, which slows whoever stands in it and for Linger
	seconds after. A pool does no damage.
]]
export type Pool = { Radius: number, Seconds: number, Slow: number, Linger: number }
export type Lob = { Speed: number, Lead: number, Slow: number, SlowSeconds: number, Hurt: number, Pool: Pool }

--[[
	For shots that chase their target. Turn is how sharply, in radians a second:
	Speed / Turn is the tightest circle one can fly, so cutting inside that dodges
	it. It gives up after Seconds, breaks on walls, and one bullet destroys it.
	Dodge is how close counts as a hit. MaxPerPlayer caps how many hunt one person.
]]
export type Chase = { Speed: number, Turn: number, Seconds: number, MaxPerPlayer: number }

--[[
	For enemies that leap at you from a way off. MinRange and Range are how far
	away it will do it from. It aims as it takes off, Lead of the way to where you
	are heading (1 is all of it), so turning or stopping dodges it. Reach is how
	close its claws must pass. Shot in the air, it crashes and lies there stunned
	for as long as its Knocked animation lasts. MaxPerPlayer caps how many can be
	leaping at one person. For a boss, one bullet is not enough: it takes Stagger of its
	health from the crouch to the landing. Claws is how far in front of it they are.
]]
export type Pounce = {
	MinRange: number, Range: number, Cooldown: number,
	Speed: number, Height: number, Lead: number,
	Reach: number, DamageScale: number, MaxPerPlayer: number, Stagger: number?, Claws: number?,
}

--[[
	For a boss, run by BossBrain. Damage here is for one hit, before the wave's
	scaling. Rifle: Dodge and Track work as they do in Ranged. Grenades: Flight is
	how long the warning circle gives you, Lead how much of your running it allows
	for. Slam: Range is how close someone must be to set it off, and the shockwave
	runs out to Reach at Speed. Siege is what one whole move does to the ward.
	Anger starts Below a share of health: everything Rate times faster.

	That is the Goblin King. A boss with a Style has a brain of its own by that name,
	and settings only that brain reads; each says what they are in its own entry. Stages
	is the share of health at which its second and third stage start, Rate and Rest are
	for each stage in turn, and Cries what goes across the screen as each begins.
]]
export type Boss = {
	Style: string?,
	Cries: { string }?,
	Rifle: { Range: number, Cooldown: number, Damage: number, AimLock: number, Dodge: number, Track: number },
	Grenades: {
		MinRange: number, Range: number, Cooldown: number, Damage: number,
		Radius: number, Flight: number, Lead: number, Scatter: number,
	},
	Slam: { Range: number, Cooldown: number, Damage: number, Speed: number, Reach: number },
	Rest: number, -- seconds of walking between moves
	Siege: number, SiegeReach: number,
	Anger: { Below: number, Rate: number, Rest: number, Call: string, Count: number, PerExtraPlayer: number },
}

--[[
	For spellcasters, run by SpellBrain. Raise is which enemy it pulls out of the
	ground, RaiseCount at a time, up to RaiseMost of its own and RaiseMostOfAll on
	the field. It teleports each time it loses BlinkEvery of its health, to
	somewhere between BlinkNear and BlinkFar studs off.
]]
export type Spells = {
	Raise: string, RaiseCount: number, RaiseMost: number, RaiseMostOfAll: number, RaiseCooldown: number,
	BlinkEvery: number, BlinkCooldown: number, BlinkNear: number, BlinkFar: number,
}

--[[
	For a war machine, run by CatapultBrain. Spots are the places in the field it can
	set up, as x and z. Throws is which enemy it throws over the wall, every Cooldown
	seconds. Arc and ArcPerStud are how high they go.
]]
export type Thrower = {
	Throws: string, Cooldown: number, Spots: { Vector2 },
	Arc: number, ArcPerStud: number, FlightSeconds: number, SecondsPerStud: number,
}

export type EnemyDefinition = {
	Id: string,
	Name: string,
	Level: number,

	Health: number,
	Damage: number,
	Defense: number,

	WalkSpeed: number,
	AggroRange: number,
	-- Stops chasing beyond this; prevents a train of enemies across the map.
	LeashRange: number,
	AttackRange: number,
	AttackCooldown: number,
	--[[
		Set for enemies that shoot. Cooldown is between shots at a player; the
		ward still uses AttackCooldown. The aim locks AimLock seconds before the
		shot leaves, and anyone Dodge studs clear of that line by then is missed.
		Track is for bursts: how many studs a second the aim still creeps after you
		once it is firing. Anyone faster than that runs out of the line.
		Sharp is the share of shots aimed at where you will be and not where you are, so
		that running straight on is not enough to be missed. Turning is.
	]]
	Ranged: { Cooldown: number, AimLock: number, Dodge: number, Track: number?, Sharp: number?, Lob: Lob?, Chase: Chase? }?,
	Pounce: Pounce?,
	Boss: Boss?,
	Spells: Spells?,
	Thrower: Thrower?,
	-- How far its middle stays from a player, so a long body is not in your face.
	Standoff: number?,

	XPReward: number,
	CoinReward: number,
	-- Chance this enemy drops an item roll on death, 0-1.
	LootChance: number,

	RespawnSeconds: number,
	Appearance: EnemyAppearance,
	IsBoss: boolean,
}

local EnemyConfig = {}

local definitions: { [string]: EnemyDefinition } = {}

local function define(definition: EnemyDefinition)
	assert(not definitions[definition.Id], "EnemyConfig: duplicate enemy id " .. definition.Id)
	definitions[definition.Id] = definition
end

--========================================================================
-- Verdant Fields
--========================================================================

define({
	Id = "Slime",
	Name = "Slime",
	Level = 1,
	Health = 56,
	Damage = 4,
	Defense = 0,
	WalkSpeed = 7,
	AggroRange = 26,
	LeashRange = 70,
	AttackRange = 50,
	AttackCooldown = 2.0,
	Ranged = {
		Cooldown = 3.6, AimLock = 0.15, Dodge = 2.4,
		Lob = {
			Speed = 52, Lead = 0.75, Slow = 0.45, SlowSeconds = 2.5, Hurt = 1.5,
			Pool = { Radius = 5, Seconds = 5, Slow = 0.35, Linger = 0.5 },
		},
	},
	XPReward = 12,
	CoinReward = 11,
	LootChance = 0.05,
	RespawnSeconds = 8,
	Appearance = {
		-- Soft body from ServerStorage.EnemyModels, posed by SpitSlimeMoves. Its bone
		-- cage is measured in studs, so keep Scale at 1.
		Rig = "Slime",
		Hitbox = Vector3.new(4.6, 3.2, 4.6),
		Build = "Blob",
		BodyColor = Color3.fromRGB(120, 210, 140),
		AccentColor = Color3.fromRGB(168, 240, 184),
		Material = Enum.Material.SmoothPlastic,
		Scale = 1.0,
	},
	IsBoss = false,
})

define({
	Id = "Goblin",
	Name = "Goblin",
	Level = 3,
	Health = 115,
	Damage = 9,
	Defense = 2,
	WalkSpeed = 12,
	AggroRange = 34,
	LeashRange = 90,
	AttackRange = 66,
	AttackCooldown = 1.6,
	Ranged = { Cooldown = 3.2, AimLock = 0.15, Dodge = 3.8, Sharp = 0.5 },
	XPReward = 26,
	CoinReward = 24,
	LootChance = 0.10,
	RespawnSeconds = 12,
	Appearance = {
		-- Articulated: sculpted body from ServerStorage.EnemyModels, posed by GunGoblinMoves.
		-- `Build` is kept only as the fallback if the rig ever fails to load.
		Rig = "Goblin",
		Hitbox = Vector3.new(3.6, 5.4, 2.8),
		Build = "Biped",
		BodyColor = Color3.fromRGB(118, 158, 92),
		AccentColor = Color3.fromRGB(84, 66, 48),
		Material = Enum.Material.SmoothPlastic,
		Scale = 1,
	},
	IsBoss = false,
})

define({
	Id = "Wolf",
	Name = "Wolf",
	Level = 5,
	Health = 145,
	Damage = 14,
	Defense = 3,
	-- Faster than the player's base 16 so it closes distance, but slow enough
	-- that movement speed gear is a real answer to it.
	WalkSpeed = 18,
	AggroRange = 42,
	LeashRange = 110,
	AttackRange = 8,
	AttackCooldown = 1.2,
	Standoff = 6.2,
	Pounce = {
		MinRange = 14, Range = 58, Cooldown = 5,
		Speed = 54, Height = 7, Lead = 0.75,
		Reach = 3.8, DamageScale = 1.5, MaxPerPlayer = 3,
	},
	XPReward = 44,
	CoinReward = 40,
	LootChance = 0.14,
	RespawnSeconds = 16,
	Appearance = {
		-- Sculpted wolf: ServerStorage.EnemyModels.Wolf, posed by WarWolfMoves.
		-- `Build` is kept only as the fallback if the rig ever fails to load.
		Rig = "Wolf",
		Hitbox = Vector3.new(3.4, 5, 6.4),
		HitboxOffset = Vector3.new(0, 0.4, 0),
		Build = "Quadruped",
		BodyColor = Color3.fromRGB(112, 112, 122),
		AccentColor = Color3.fromRGB(72, 72, 82),
		Material = Enum.Material.SmoothPlastic,
		Scale = 1.0,
	},
	IsBoss = false,
})

--[[
	Skeleton — the barrow camp in the south-west of Zone 1.

	A mage. It hangs back and throws a haunted skull that hunts you down. Shoot
	the skull, put a wall in its way, or turn inside it.
]]
define({
	Id = "Skeleton",
	Name = "Skeleton",
	Level = 6,
	Health = 180,
	Damage = 18,
	Defense = 1,
	WalkSpeed = 11,
	AggroRange = 36,
	LeashRange = 95,
	AttackRange = 74,
	AttackCooldown = 2.2,
	Ranged = {
		Cooldown = 4.2, AimLock = 0, Dodge = 2.6,
		Chase = { Speed = 34, Turn = 1.9, Seconds = 4.5, MaxPerPlayer = 4 },
	},
	XPReward = 58,
	CoinReward = 53,
	LootChance = 0.16,
	RespawnSeconds = 18,
	Appearance = {
		-- Sculpted mage from ServerStorage.EnemyModels, posed by MageMoves.
		-- `Build` is kept only as the fallback if the template is missing.
		Rig = "Skeleton",
		Hitbox = Vector3.new(3.4, 6.6, 3),
		Build = "Biped",
		BodyColor = Color3.fromRGB(226, 222, 206),
		AccentColor = Color3.fromRGB(84, 80, 74),
		Material = Enum.Material.SmoothPlastic,
		Scale = 1.0,
	},
	IsBoss = false,
})

define({
	Id = "GoblinWarrior",
	Name = "Goblin Warrior",
	Level = 8,
	Health = 275,
	Damage = 5, -- for each bullet, and a burst is six
	Defense = 8,
	WalkSpeed = 13,
	AggroRange = 38,
	LeashRange = 100,
	AttackRange = 64,
	AttackCooldown = 2.6,
	Ranged = { Cooldown = 4.4, AimLock = 0.12, Dodge = 2.4, Track = 17, Sharp = 0.6 },
	XPReward = 90,
	CoinReward = 86,
	LootChance = 0.22,
	RespawnSeconds = 25,
	Appearance = {
		-- Sculpted body from ServerStorage.EnemyModels, posed by SmgWarriorMoves.
		-- `Build` is kept only as the fallback if the template is missing.
		Rig = "GoblinWarrior",
		Build = "Biped",
		BodyColor = Color3.fromRGB(96, 134, 78),
		Hitbox = Vector3.new(4, 6.2, 3.2),
		HitboxOffset = Vector3.new(0, 0.1, 0),
		AccentColor = Color3.fromRGB(158, 120, 60),
		Material = Enum.Material.SmoothPlastic,
		Scale = 1,
	},
	IsBoss = false,
})

--[[
	Bone Warlock — the skeleton's master. Skulls three at a time, helpers out of
	the ground, and gone in a puff of green when you hurt him. Kill him first:
	everything he raised falls apart with him.
]]
define({
	Id = "BoneWarlock",
	Name = "Bone Warlock",
	Level = 11,
	Health = 680,
	Damage = 16, -- for each skull
	Defense = 3,
	WalkSpeed = 7,
	AggroRange = 60,
	LeashRange = 120,
	AttackRange = 84,
	AttackCooldown = 5,
	Ranged = {
		Cooldown = 5.5, AimLock = 0, Dodge = 2.6,
		Chase = { Speed = 32, Turn = 1.8, Seconds = 4.5, MaxPerPlayer = 6 },
	},
	Spells = {
		Raise = "Boneling", RaiseCount = 3, RaiseMost = 6, RaiseMostOfAll = 18, RaiseCooldown = 10,
		BlinkEvery = 0.3, BlinkCooldown = 4, BlinkNear = 14, BlinkFar = 24,
	},
	XPReward = 220,
	CoinReward = 210,
	LootChance = 0.4,
	RespawnSeconds = 40,
	Appearance = {
		-- Sculpted body from ServerStorage.EnemyModels, posed by WarlockMoves.
		Rig = "BoneWarlock",
		Hitbox = Vector3.new(4.4, 7.4, 3.8),
		HitboxOffset = Vector3.new(0, 0.7, 0),
		Build = "Biped",
		BodyColor = Color3.fromRGB(226, 222, 206),
		AccentColor = Color3.fromRGB(70, 235, 90),
		Material = Enum.Material.SmoothPlastic,
		Scale = 1,
	},
	IsBoss = false,
})

--[[
	Goblin Catapult — sets up in the field and throws goblins over the wall behind you
	until someone goes out and breaks it. WaveConfig.Catapults says how often.
]]
define({
	Id = "Catapult",
	Name = "Goblin Catapult",
	Level = 9,
	Health = 1200,
	Damage = 0,
	Defense = 4,
	WalkSpeed = 5,
	AggroRange = 0,
	LeashRange = 0,
	AttackRange = 0,
	AttackCooldown = 9,
	Thrower = {
		Throws = "Goblin", Cooldown = 8,
		Spots = { Vector2.new(-6.5, 34), Vector2.new(6.5, 42), Vector2.new(6.5, 4) },
		Arc = 30, ArcPerStud = 0.16, FlightSeconds = 1.3, SecondsPerStud = 0.009,
	},
	XPReward = 200,
	CoinReward = 150,
	LootChance = 0,
	RespawnSeconds = 40,
	Appearance = {
		-- Sculpted body from ServerStorage.EnemyModels, posed by CatapultMoves.
		Rig = "Catapult",
		Hitbox = Vector3.new(6.4, 7, 7),
		HitboxOffset = Vector3.new(0, 0.5, 0),
		Build = "Quadruped",
		BodyColor = Color3.fromRGB(92, 58, 38),
		AccentColor = Color3.fromRGB(190, 40, 34),
		Material = Enum.Material.Wood,
		Scale = 1,
	},
	IsBoss = false,
})

--[[ Boneling — what he raises. Runs straight at you and swings. ]]
define({
	Id = "Boneling",
	Name = "Boneling",
	Level = 5,
	Health = 42,
	Damage = 9,
	Defense = 0,
	WalkSpeed = 13,
	AggroRange = 60,
	LeashRange = 120,
	AttackRange = 6,
	AttackCooldown = 1.4,
	Standoff = 4.6,
	XPReward = 4,
	CoinReward = 1,
	LootChance = 0,
	RespawnSeconds = 10,
	Appearance = {
		-- Sculpted body from ServerStorage.EnemyModels, posed by BonelingMoves.
		Rig = "Boneling",
		Hitbox = Vector3.new(2.8, 4, 2.6),
		Build = "Biped",
		BodyColor = Color3.fromRGB(226, 222, 206),
		AccentColor = Color3.fromRGB(70, 235, 90),
		Material = Enum.Material.SmoothPlastic,
		Scale = 1,
	},
	IsBoss = false,
})

--========================================================================
-- Zone 1 boss
--========================================================================

define({
	Id = "GoblinKing",
	Name = "Goblin King",
	Level = 15,
	Health = 6700,
	Damage = 1, -- multiplies the damage of each move below
	Defense = 8,
	WalkSpeed = 6, -- exactly this: the wave's speed-up is not for him
	AggroRange = 60,
	LeashRange = 200,
	AttackRange = 10,
	AttackCooldown = 2.2,
	Boss = {
		Rifle = { Range = 100, Cooldown = 6, Damage = 5, AimLock = 0.15, Dodge = 2.2, Track = 15 },
		Grenades = {
			MinRange = 12, Range = 120, Cooldown = 9, Damage = 34,
			Radius = 9, Flight = 1.6, Lead = 0.5, Scatter = 13,
		},
		Slam = { Range = 15, Cooldown = 5, Damage = 38, Speed = 26, Reach = 32 },
		Rest = 1.8,
		Siege = 500, SiegeReach = 16,
		Anger = { Below = 0.5, Rate = 1.25, Rest = 0.8, Call = "GoblinWarrior", Count = 4, PerExtraPlayer = 0 },
	},
	XPReward = 1400,
	CoinReward = 1200,
	LootChance = 1.0,
	RespawnSeconds = 120,
	Appearance = {
		-- Sculpted body from ServerStorage.EnemyModels, posed by KingMoves.
		Rig = "GoblinKing",
		Build = "Biped",
		BodyColor = Color3.fromRGB(64, 104, 56),
		Hitbox = Vector3.new(7.6, 11.4, 7),
		HitboxOffset = Vector3.new(0, 0.7, 0),
		AccentColor = Color3.fromRGB(226, 184, 84),
		Material = Enum.Material.Metal,
		Scale = 1,
	},
	IsBoss = true,
})

--========================================================================
-- The other bosses. Damage multiplies the damage of each move, as for the king
--========================================================================

local function boss(id: string, name: string, health: number, defense: number, speed: number, rig: string, hitbox: Vector3, color: Color3, config: any, more: any?)
	local definition: any = {
		Id = id, Name = name, Level = 15, Health = health, Damage = 1, Defense = defense,
		WalkSpeed = speed, AggroRange = 60, LeashRange = 200, AttackRange = 10, AttackCooldown = 2.2,
		Boss = config, XPReward = 1400, CoinReward = 1200, LootChance = 1, RespawnSeconds = 120,
		Appearance = {
			-- Sculpted bodies from ServerStorage.EnemyModels, one for each stage. BossPublisher makes them.
			Rig = rig, Hitbox = hitbox, Build = "Biped", BodyColor = color, AccentColor = color,
			Material = Enum.Material.SmoothPlastic, Scale = 1,
		},
		IsBoss = true,
	}
	for key, value in pairs(more or {}) do
		definition[key] = value
	end
	define(definition)
end

-- See BoneLordBrain. Ball is a fireball: Turn, Speed and Seconds as in Chase, Reach how
-- close is a hit. Hover is how far up it keeps. Open is how many times the usual damage it
-- takes with its mouth wide.
boss("BoneLord", "Bone Lord", 4750, 6, 5.5, "BoneLord", Vector3.new(9, 10.8, 9), Color3.fromRGB(226, 214, 190), {
	Style = "BoneLord",
	Stages = { 0.66, 0.33 }, Rate = { 1, 1.15, 1.35 }, Rest = { 1.8, 1.2, 0.7 },
	Cries = { "THE BONE LORD LOSES ITS HANDS", "THE BONE LORD BURNS BLUE" },
	Hover = 9, Glide = 22,
	Ball = { Speed = 36, Turn = 1, Seconds = 4.5, Damage = 13, Reach = 2.8, Range = 120, Cooldown = 4 },
	Hands = { Out = 11, Height = 15, Speed = 34, Warning = 0.75, Radius = 7, Damage = 28, WaveSpeed = 24, Reach = 18, Rest = 2.4, Range = 90 },
	Swoop = { Cooldown = 9, Range = 95, Damage = 32, Reach = 6, Low = 0.8, Lead = 0.35, Past = 26, Open = 1.75 },
	Ring = { Cooldown = 11, Range = 34, Count = 3, Gap = 0.5, Speed = 24, Reach = 38, Damage = 24 },
	Burn = { Radius = 6, Seconds = 5, Damage = 6 },
	Siege = 420, SiegeReach = 26,
})
for _, hand in ipairs({ "BoneHandR", "BoneHandL" }) do
	boss(hand, "Bone Lord's Hand", 700, 4, 6, hand, Vector3.new(6.4, 6, 7), Color3.fromRGB(226, 214, 190), nil,
		{ IsBoss = false, CoinReward = 60, XPReward = 100 })
end

-- See AlphaBrain. Cone is how far round to each side its claws reach: 1 is straight ahead
-- only, 0 all of what is in front. Land is the shockwave it comes down with. Blink is how
-- far from someone its ghost comes out of nowhere. Leaps are its Pounce.
boss("Alpha", "Alpha", 5200, 6, 9, "Alpha", Vector3.new(9, 9.5, 11), Color3.fromRGB(120, 130, 150), {
	Style = "Alpha",
	Stages = { 0.66, 0.33 }, Rate = { 1, 1.15, 1.3 }, Rest = { 1.3, 1, 0.8 },
	Cries = { "THE ALPHA IS ON FIRE", "THE ALPHA WILL NOT STAY DEAD" },
	Slash = { Range = 13, Reach = 15, Cone = 0.2, Damage = 26, Cooldown = 3 },
	LeapEvery = 6,
	Land = { Damage = 22, Speed = 26, Reach = 22 },
	Burn = { Radius = 8, Seconds = 6, Damage = 6 },
	Howl = { Kind = "Wolf", Count = 3, PerExtraPlayer = 1, Most = 6, Cooldown = 22 },
	Blink = { Cooldown = 9, Range = 110, Near = 18, Far = 28 },
	Siege = 420, SiegeReach = 20,
}, {
	Standoff = 6,
	Pounce = {
		MinRange = 0, Range = 62, Cooldown = 0, Speed = 46, Height = 11, Lead = 0.5,
		Reach = 6, DamageScale = 34, MaxPerPlayer = 99, Stagger = 0.035, Claws = 7,
	},
})

-- See MegaSlimeBrain. Hop: Radius is the circle it lands on, Damage what that does and
-- Wave what the shockwave does. Shed is the little ones that fall off it, Count of them
-- for Every share of its health. Grenades work as the king's do.
local function hop(size: number): any
	return {
		Range = 34 * size + 8, Height = 10 + 6 * size, Lead = 0.45, Cooldown = 4.5,
		Radius = 9.5 * size, Damage = 38 * size, Wave = 24 * size, Speed = 24, Reach = 14 + 16 * size,
	}
end
local GOO = { Range = 110, Cooldown = 7, Damage = 26, Radius = 7.5, Flight = 1.5, Lead = 0.5, Scatter = 13 }
boss("MegaSlime", "Gorger", 6000, 4, 5, "MegaSlime", Vector3.new(14, 9, 14), Color3.fromRGB(160, 70, 200), {
	Style = "MegaSlime",
	Stages = { 0.66, 0.33 }, Rate = { 1, 1.15, 1.2 }, Rest = { 1.7, 1.2 },
	Cries = { "THE GORGER BOILS OVER", "THE GORGER BURSTS IN THREE" },
	Hop = hop(1),
	Grenades = GOO,
	Burn = { Seconds = 6, Damage = 6 },
	Shed = { Kind = "Slime", Every = 0.08, Count = 2, Most = 12 },
	Split = { Kind = "MegaSlimeSplit", Count = 3, Out = 7 },
	Siege = 420, SiegeReach = 24,
})
boss("MegaSlimeSplit", "Gorger", 840, 4, 6.5, "MegaSlimeSplit", Vector3.new(8.4, 5.6, 8.4), Color3.fromRGB(160, 70, 200), {
	Style = "MegaSlime", Piece = true,
	Rate = { 1.2 }, Rest = { 1.4 },
	Hop = hop(0.6),
	Grenades = GOO, -- only at the castle: a piece never gets to stage 2
	Siege = 160, SiegeReach = 20,
}, { IsBoss = false, CoinReward = 0, XPReward = 0 })

--========================================================================
-- Lookups
--========================================================================

EnemyConfig.Definitions = definitions

function EnemyConfig.Get(enemyId: string): EnemyDefinition?
	return definitions[enemyId]
end

--[[ How long a lobbed shot is in the air. Both sides use it, so it lands on time. ]]
function EnemyConfig.FlightSeconds(lob: Lob, distance: number): number
	return math.max(0.3, distance / lob.Speed)
end

--[[ Where a lobbed shot is, 0 to 1 of the way there. ]]
function EnemyConfig.LobAt(from: Vector3, to: Vector3, t: number): Vector3
	local lift = math.min(5, (to - from).Magnitude * 0.12)
	return from:Lerp(to, t) + Vector3.new(0, t * (1 - t) * 4 * lift, 0)
end

function EnemyConfig.Count(): number
	local count = 0
	for _ in pairs(definitions) do
		count += 1
	end
	return count
end

--[[
	Damage an attack of `rawDamage` deals to this enemy.

	A percentage, not a flat subtraction. Flat defense was fine for one sword
	blow a second, but it would delete fast guns outright: an SMG round does 12,
	and a Goblin Warrior's defense of 8 would eat two thirds of every one.
]]
function EnemyConfig.ApplyDefense(rawDamage: number, defense: number): number
	return math.max(1, rawDamage * 50 / (50 + defense))
end

return EnemyConfig
