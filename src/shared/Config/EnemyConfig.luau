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
	For shots that fly in an arc and can be seen coming. Dodge is then how close
	to the splat still counts as a hit. Lead is how much of your running it allows
	for: 0 aims where you are, 1 where you will be.
]]
export type Lob = { Speed: number, Lead: number, Slow: number, SlowSeconds: number }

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
	leaping at one person.
]]
export type Pounce = {
	MinRange: number, Range: number, Cooldown: number,
	Speed: number, Height: number, Lead: number,
	Reach: number, DamageScale: number, MaxPerPlayer: number,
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
	]]
	Ranged: { Cooldown: number, AimLock: number, Dodge: number, Lob: Lob?, Chase: Chase? }?,
	Pounce: Pounce?,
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
	Health = 40,
	Damage = 4,
	Defense = 0,
	WalkSpeed = 7,
	AggroRange = 26,
	LeashRange = 70,
	AttackRange = 35,
	AttackCooldown = 2.0,
	Ranged = {
		Cooldown = 3.6, AimLock = 0.15, Dodge = 4.5,
		Lob = { Speed = 52, Lead = 0.75, Slow = 0.45, SlowSeconds = 2.5 },
	},
	XPReward = 12,
	CoinReward = 8,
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
	Health = 85,
	Damage = 9,
	Defense = 2,
	WalkSpeed = 12,
	AggroRange = 34,
	LeashRange = 90,
	AttackRange = 44,
	AttackCooldown = 1.6,
	Ranged = { Cooldown = 3.2, AimLock = 0.15, Dodge = 3.8 },
	XPReward = 26,
	CoinReward = 18,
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
	Health = 120,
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
		MinRange = 14, Range = 36, Cooldown = 6,
		Speed = 40, Height = 5, Lead = 0.75,
		Reach = 3.8, DamageScale = 1.5, MaxPerPlayer = 2,
	},
	XPReward = 44,
	CoinReward = 30,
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
	Health = 150,
	Damage = 18,
	Defense = 1,
	WalkSpeed = 11,
	AggroRange = 36,
	LeashRange = 95,
	AttackRange = 50,
	AttackCooldown = 2.2,
	Ranged = {
		Cooldown = 4.2, AimLock = 0, Dodge = 2.6,
		Chase = { Speed = 30, Turn = 1.7, Seconds = 4.5, MaxPerPlayer = 4 },
	},
	XPReward = 58,
	CoinReward = 40,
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
	Health = 240,
	Damage = 22,
	Defense = 8,
	WalkSpeed = 13,
	AggroRange = 38,
	LeashRange = 100,
	AttackRange = 7.5,
	AttackCooldown = 1.8,
	XPReward = 90,
	CoinReward = 65,
	LootChance = 0.22,
	RespawnSeconds = 25,
	Appearance = {
		Build = "Biped",
		BodyColor = Color3.fromRGB(96, 134, 78),
		Hitbox = Vector3.new(3.8, 5.8, 2.2) * 1.05,
		HitboxOffset = Vector3.new(0, -0.25, 0) * 1.05,
		AccentColor = Color3.fromRGB(158, 120, 60),
		Material = Enum.Material.Metal,
		Scale = 1.05,
	},
	IsBoss = false,
})

define({
	Id = "EliteGoblin",
	Name = "Elite Goblin",
	Level = 12,
	Health = 480,
	Damage = 34,
	Defense = 14,
	WalkSpeed = 14,
	AggroRange = 44,
	LeashRange = 120,
	AttackRange = 8,
	AttackCooldown = 1.5,
	XPReward = 180,
	CoinReward = 140,
	LootChance = 0.35,
	RespawnSeconds = 45,
	Appearance = {
		Build = "Biped",
		BodyColor = Color3.fromRGB(78, 112, 64),
		Hitbox = Vector3.new(3.8, 5.8, 2.2) * 1.25,
		HitboxOffset = Vector3.new(0, -0.25, 0) * 1.25,
		AccentColor = Color3.fromRGB(212, 168, 76),
		Material = Enum.Material.Metal,
		Scale = 1.25,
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
	Health = 3200,
	Damage = 48,
	Defense = 22,
	WalkSpeed = 12,
	AggroRange = 60,
	LeashRange = 200,
	AttackRange = 10,
	AttackCooldown = 2.2,
	XPReward = 1400,
	CoinReward = 1200,
	LootChance = 1.0,
	RespawnSeconds = 120,
	Appearance = {
		Build = "Biped",
		BodyColor = Color3.fromRGB(64, 104, 56),
		Hitbox = Vector3.new(3.8, 5.8, 2.2) * 2.2,
		HitboxOffset = Vector3.new(0, -0.25, 0) * 2.2,
		AccentColor = Color3.fromRGB(226, 184, 84),
		Material = Enum.Material.Metal,
		Scale = 2.2,
	},
	IsBoss = true,
})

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
