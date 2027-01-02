--!strict
--[[
	WaveConfig — what attacks the castle, how many, how fast, and by which road.
]]

local DifficultyConfig = require(script.Parent.DifficultyConfig)

local WaveConfig = {}

-- The one in force, which every sum below goes by. Only the server sets it, as a run starts.
WaveConfig.Difficulty = DifficultyConfig.Get(DifficultyConfig.Default)
function WaveConfig.SetDifficulty(id: string)
	WaveConfig.Difficulty = DifficultyConfig.Get(id)
end

WaveConfig.FirstDelay = 6 -- seconds before wave 1
WaveConfig.EndScreen = 12 -- seconds the "castle has fallen" screen stays up

-- There is no break. The next wave comes when this one is dead or when this
-- many seconds are up, whichever is first. Survivors stay on the field.
WaveConfig.WaveSeconds = 45
-- A wave arrives spread over this share of its time.
WaveConfig.SpawnShare = 0.6

WaveConfig.CastleHealth = 3000
WaveConfig.CastlePerExtraPlayer = 500
WaveConfig.CastleRepair = 0.08 -- share restored when a wave is wiped out in time
WaveConfig.BossRepair = 0.15 -- and for killing a boss

WaveConfig.EnemiesBase = 23
WaveConfig.EnemiesPerWave = 11.25
-- No two runs alike: each wave's size, and how common each enemy is in it, vary
-- by up to this much either way.
WaveConfig.CountVaries = 0.12
WaveConfig.MixVaries = 2.4 -- times as many, or as few
-- Two players get twice as many enemies, three get three times and four get four. Every
-- boss comes once for each player as well.
WaveConfig.PerExtraPlayer = 1
-- And each enemy is this much tougher, and hits this much harder, for every extra player.
WaveConfig.ToughPerExtraPlayer = 0.1
-- More than this many in a wave would never all fit on the road, so a team's wave stops
-- here and what is left over goes into their health instead.
WaveConfig.CrowdMost = 260
-- That many more hands reach the gate too, so for a team each blow on it counts for less.
WaveConfig.SiegePerExtraPlayer = 0.5
-- The most alive at once. Later arrivals queue. These are the performance dials.
WaveConfig.MaxAlive = 150
WaveConfig.MaxAlivePerExtraPlayer = 20
-- How many bodies of each kind every player's game builds while there is nothing to do, so
-- it need not in the middle of a fight.
WaveConfig.Ready = {
	Goblin = 45, Slime = 14, Skeleton = 16, Wolf = 14, GoblinWarrior = 14, Boneling = 10, BoneWarlock = 4, Catapult = 1,
} :: { [string]: number }
-- How many of an enemy's pieces cast a shadow: its biggest. A boss's all do.
WaveConfig.ShadowPieces = 4

-- Every fifth wave is goblins only, a lot more of them, and a boss.
WaveConfig.HordeEvery = 5
WaveConfig.HordeSize = 1.5
-- They take turns, in an order that is different every run, and all have had one before
-- any comes again. One whose body is not in the place yet is left out.
WaveConfig.Bosses = { "GoblinKing", "BoneLord", "Alpha", "MegaSlime" }

--[[ How hard each wave feels, as { wave, the hardness }, with a straight line between.
     Every sum below is done on the hardness, so this alone sets how fast a run gets hard.
     Past the end it goes on climbing at the last rate. ]]
WaveConfig.Climb = { { 1, 1 }, { 5, 3.2 }, { 10, 5.1 }, { 15, 7.4 }, { 20, 10.6 }, { 30, 18 } }

-- A horde enemy is weaker than the EnemyConfig numbers, which were set for camps.
WaveConfig.HealthBase = 1.2
WaveConfig.HealthPerWave = 0.3
WaveConfig.HealthCurve = 0.17 -- upgrades multiply, so health has to curve
-- Guns start to evolve around here, so each wave past it is this much tougher again.
WaveConfig.LateFrom = 9
WaveConfig.HealthLate = 0.1
WaveConfig.DamageBase = 1
-- A hundred goblins can reach the gate at once, so each blow on it counts for less.
WaveConfig.SiegeDamage = 0.19
WaveConfig.DamagePerWave = 0.09
-- They attack this much more often each wave, down to HasteMost of the usual wait.
WaveConfig.HastePerWave = 0.035
WaveConfig.HasteMost = 0.55
WaveConfig.SpeedMultiplier = 1.5
WaveConfig.ChaseSpeed = 1.4 -- times that again while running at someone still out of reach

type Entry = {
	FromWave: number,
	Weight: number,
	Aggro: number, -- studs at which it leaves the road for a player
	Radius: number, -- elbow room, so a crowd does not stack into one body
	Crystal: number, -- experience its crystal is worth
}

-- Only enemies with sculpted, animated bodies. Order is the wire format's type
-- number (see Modules/EnemyNet), so add to the end.
WaveConfig.Order = { "Goblin", "Slime", "Skeleton", "Wolf", "GoblinWarrior", "GoblinKing", "BoneWarlock", "Boneling", "Catapult",
	"BoneLord", "BoneHandR", "BoneHandL", "Alpha", "MegaSlime", "MegaSlimeSplit" }
WaveConfig.Enemies = {
	Goblin = { FromWave = 1, Weight = 14, Aggro = 76, Radius = 1.4, Crystal = 1 },
	Slime = { FromWave = 1, Weight = 3, Aggro = 60, Radius = 2.0, Crystal = 1 },
	Wolf = { FromWave = 2, Weight = 3, Aggro = 100, Radius = 1.9, Crystal = 2 },
	Skeleton = { FromWave = 2, Weight = 4, Aggro = 82, Radius = 1.4, Crystal = 3 },
	GoblinWarrior = { FromWave = 4, Weight = 3.5, Aggro = 78, Radius = 1.7, Crystal = 3 },
	BoneWarlock = { FromWave = 6, Weight = 0.9, Aggro = 96, Radius = 2.1, Crystal = 10 },
	-- Only ever raised by a warlock. No crystal, or standing by one would be a farm.
	Boneling = { FromWave = math.huge, Weight = 0, Aggro = 60, Radius = 1.1, Crystal = 0 },
	-- None of these is ever in the ordinary mix. WaveService sends them.
	Catapult = { FromWave = math.huge, Weight = 0, Aggro = 0, Radius = 3.6, Crystal = 8 },
	GoblinKing = { FromWave = math.huge, Weight = 0, Aggro = 0, Radius = 3.6, Crystal = 40 },
	BoneLord = { FromWave = math.huge, Weight = 0, Aggro = 0, Radius = 4, Crystal = 40 },
	Alpha = { FromWave = math.huge, Weight = 0, Aggro = 0, Radius = 4, Crystal = 40 },
	MegaSlime = { FromWave = math.huge, Weight = 0, Aggro = 0, Radius = 6.5, Crystal = 40 },
	-- These belong to a boss, and come with it.
	BoneHandR = { FromWave = math.huge, Weight = 0, Aggro = 0, Radius = 3, Crystal = 8 },
	BoneHandL = { FromWave = math.huge, Weight = 0, Aggro = 0, Radius = 3, Crystal = 8 },
	MegaSlimeSplit = { FromWave = math.huge, Weight = 0, Aggro = 0, Radius = 4, Crystal = 5 },
} :: { [string]: Entry }

-- Always one on wave From, then by Chance each wave a boss is not in. A third
-- can only come when there are three or more of you, and alone you only ever get one.
WaveConfig.Catapults = { From = 4, Chance = 0.5, Most = { 1, 2, 3, 4 } }

-- Where each of several bosses walks: across the road, -1 to 1, and which row it is in.
WaveConfig.BossPlaces = {
	{ { 0, 0 } },
	{ { -0.6, 0 }, { 0.6, 0 } },
	{ { -0.65, 0 }, { 0.65, 0 }, { 0, 1 } },
	{ { -0.65, 0 }, { 0.65, 0 }, { -0.65, 1 }, { 0.65, 1 } },
}
WaveConfig.BossRowGap = 13 -- studs

-- How long an enemy chases before going back to the castle, and how long it
-- then ignores players. Stops one fast player kiting a whole wave away.
WaveConfig.ChaseSeconds = 8
WaveConfig.IgnoreSeconds = 4
-- Shoot one from up to this far off and it comes for you, if it can see you. Without this
-- a wave could be picked off from a distance and never look round.
WaveConfig.ProvokeReach = 170

--[[ Now and then one of a wave is an elite: the same body with a glow, and much worse.
     Bit is how a client is told, next to the bits in ElementConfig. The others are times
     the usual; Haste under 1 is quicker. ]]
export type Elite = { Bit: number, Color: Color3, Health: number, Damage: number, Speed: number, Haste: number }
WaveConfig.Elites = {
	Frenzied = { Bit = 8, Color = Color3.fromRGB(255, 40, 30), Health = 1.7, Damage = 1.2, Speed = 1.45, Haste = 0.55 },
	Armoured = { Bit = 16, Color = Color3.fromRGB(255, 190, 50), Health = 3.5, Damage = 1.5, Speed = 0.85, Haste = 1 },
} :: { [string]: Elite }
WaveConfig.EliteOrder = { "Frenzied", "Armoured" }
WaveConfig.EliteFrom = 3
WaveConfig.EliteChance, WaveConfig.EliteChancePerWave, WaveConfig.EliteChanceMost = 0.06, 0.012, 0.2
WaveConfig.EliteCrystal = 4 -- times what it drops
WaveConfig.EliteCoins = 3
WaveConfig.EliteHeal = 0.2 -- of the health of whoever kills it

--[[
	The ways in, as x,z points from the forest to the castle gate. Each enemy takes one
	at random, so nobody can hold the whole horde from one spot. Bosses keep
	to the first.

	NOT taken from Village._PathRoutes: that record predates the town rebuild
	and runs through Cottage_5 and the book shop. These points were found by
	searching the collidable geometry along the real street slabs. How WIDE the
	road is at each point is measured when the server starts, so the horde fills
	the street it is in. If the town layout changes, redo the points.
]]
export type Route = {
	Name: string,
	Weight: number, -- relative chance of being taken
	Never: { string }?, -- kinds that would look silly going this way
	Exact: boolean?, -- hardly rounded at the corners, for somewhere narrow
	Points: { Vector2 },
}

local STREET = {
	Vector2.new(-2, -58), Vector2.new(-4, -44), Vector2.new(0, -28), Vector2.new(0, 4), Vector2.new(0, 36),
	Vector2.new(0, 68), Vector2.new(0, 84), Vector2.new(0, 116), Vector2.new(-8, 132),
	Vector2.new(-12, 148), Vector2.new(-16, 164), Vector2.new(-16, 196), Vector2.new(-12, 212),
	Vector2.new(0, 228), Vector2.new(8, 244), Vector2.new(8, 276), Vector2.new(0, 292),
	Vector2.new(-8, 308), Vector2.new(-16, 324), Vector2.new(-20, 340), Vector2.new(-32, 356),
	Vector2.new(-36, 372), Vector2.new(-48, 388), Vector2.new(-52, 404), Vector2.new(-68, 420),
	Vector2.new(-84, 436), Vector2.new(-96, 456), Vector2.new(-103.3, 465.3),
}

local function path(numbers: { number }): { Vector2 }
	local points = {}
	for i = 1, #numbers, 2 do
		table.insert(points, Vector2.new(numbers[i], numbers[i + 1]))
	end
	return points
end

--[[ From the forest through the front gate, then these streets, then the castle. ]]
local function throughGate(streets: { number }): { Vector2 }
	local points = {
		Vector2.new(-2, -58), Vector2.new(-4, -44), Vector2.new(0, -28), Vector2.new(0, 4), Vector2.new(0, 36),
		Vector2.new(0, 68), Vector2.new(0, 84),
	}
	for i = 1, #streets, 2 do
		table.insert(points, Vector2.new(streets[i], streets[i + 1]))
	end
	table.insert(points, Vector2.new(-96, 456))
	table.insert(points, Vector2.new(-103.3, 465.3))
	return points
end

WaveConfig.Routes = {
	{ Name = "Street", Weight = 4, Points = STREET },
	{ Name = "Farm", Weight = 2, Points = throughGate({
		-16, 90, -28, 100, -32, 116, -44, 132, -56, 148, -72, 156, -85, 173, -97, 183, -110, 186, -122, 190, -126, 200, -125, 212, -124, 230,
		-120, 244, -108, 254, -104, 268, -112, 284, -112, 300, -112, 316, -112, 332, -116, 348, -120, 364,
		-120, 380, -120, 396, -120, 412, -120, 428, -104, 444,
	}) },
	{ Name = "Middle", Weight = 2, Points = throughGate({
		0, 112, 0, 128, 4, 144, 24, 146, 39, 158, 45, 176, 48, 192, 45, 208, 45, 224, 40, 240, 24, 256,
		24, 272, 24, 288, 28, 304, 32, 320, 24, 336, 8, 352, -16, 368, -37, 374, -48, 388, -52, 404,
		-68, 420, -84, 436,
	}) },
	{ Name = "East", Weight = 2, Points = throughGate({
		16, 88, 32, 88, 48, 92, 56, 108, 53, 124, 53, 140, 64, 156, 76, 172, 64, 188, 64, 204, 64, 220, 64, 236,
		76, 252, 84, 268, 84, 284, 80, 300, 76, 316, 60, 332, 52, 348, 40, 364, 31, 380, 21, 388, 19, 396, 16, 412,
		4, 428, -12, 440, -28, 456, -44, 464, -60, 464, -76, 464, -92, 456,
	}) },
	-- Out of the trees on one side, round the graveyard and through the hole in the wall.
	{ Name = "Breach", Weight = 7, Points = path({
		80, -54, 84, -44, 94, -36, 97, -26, 96, -17, 109, -13, 111, -3, 109, 8, 110, 24, 108, 40,
		100, 51, 90, 57, 84, 65, 79.6, 72.8, 74, 83, 70, 96, 61, 108, 53, 124, 53, 140, 64, 156, 76, 172,
		64, 188, 64, 204, 64, 220, 52, 232, 40, 240, 24, 256, 24, 272, 24, 288, 28, 304, 32, 320, 24, 336,
		8, 352, -16, 368, -37, 374, -48, 388, -52, 404, -68, 420, -84, 436, -96, 456, -103.3, 465.3,
	}) },
	-- Out of the trees on the other side, up the old siege tower, along the wall and down the stairs to the farm.
	{ Name = "Tower", Weight = 7, Exact = true, Never = { "Wolf", "GoblinKing", "Alpha", "MegaSlime", "MegaSlimeSplit" }, Points = path({
		-58, -54, -64, -42, -84, -30, -102, -18, -112, -2, -114, 20, -118, 38,
		-120, 50, -119.4, 58.7, -116.9, 66.3, -110.2, 87.2, -103.4, 85.2, -109.4, 66.4, -116.3, 68.4,
		-110.4, 87.2, -106.5, 99.3, -105.2, 103.2, -112, 104, -120, 105, -128, 108, -136, 111, -144, 114,
		-152, 117.5, -160, 123.5, -167.5, 129, -170, 133.5, -171.5, 137, -170, 139.4, -166, 140, -160, 139.8, -150, 134.5, -138, 128.3,
		-126, 122.3, -120, 119, -112, 116, -107, 120, -106, 130, -107, 142, -104, 154, -85, 173, -97, 183, -110, 186, -122, 190, -126, 200, -125, 212, -124, 230,
		-120, 244, -108, 254, -104, 268, -112, 284, -112, 300, -112, 316, -112, 332, -116, 348, -120, 364,
		-120, 380, -120, 396, -120, 412, -120, 428, -104, 444, -96, 456, -103.3, 465.3,
	}) },
} :: { Route }
WaveConfig.RoadHalfWidthMin = 2.5
WaveConfig.RoadHalfWidthMax = 13
WaveConfig.StairHalfWidth = 1.2 -- the least on an Exact route
-- Anything this close to the end of the road can hit the ward.
WaveConfig.SiegeReach = 17
-- The gate is shut, and nothing gets nearer to it than this and its own elbow room.
WaveConfig.GateGap = 3
-- They stop anywhere from the gate to this far back, so the front row is not all there is.
WaveConfig.StandBack = 13
WaveConfig.StandBackMelee = 3 -- those with nothing to shoot

--[[ The ward: a wall of light across the open castle gate. This is what the
     waves attack. Placed on the portcullis plane, facing out down the ramp. ]]
WaveConfig.WardPosition = Vector3.new(-105.7, 18.8, 468.5)
WaveConfig.WardFacing = Vector3.new(0.6, 0, -0.8)
WaveConfig.WardSize = Vector3.new(15, 16.6, 0.5)

--[[ Crystals and levels. Experience is shared: one player's pick-up counts for
     the whole team, so nobody races a friend for loot. ]]
WaveConfig.PickupRadius = 13
WaveConfig.PetPickupRadius = 12 -- of a pet that is out
WaveConfig.MaxCrystals = 160 -- beyond this, new ones merge into old ones
WaveConfig.CrystalSeconds = 120 -- how long one lies there before it is gone
WaveConfig.CrystalFlicker = 5 -- the last of those seconds, when it warns you

--[[ A bigger team kills more, and every level pays every player, so it costs more.
     The first few come quickly, so nobody is left behind, and then each is a real wait. ]]
WaveConfig.ExperiencePerExtraPlayer = 0.85
function WaveConfig.ExperienceFor(level: number, players: number): number
	local past = level - 1
	return math.floor((5 + past * 4.5 + past * past * 1.2) * (1 + math.max(players - 1, 0) * WaveConfig.ExperiencePerExtraPlayer))
end

--[[ How many times as many enemies come. ]]
function WaveConfig.TeamMultiplier(players: number): number
	return 1 + math.max(players - 1, 0) * WaveConfig.PerExtraPlayer
end

--[[ How many times as tough each one is, and as hard as it hits. ]]
function WaveConfig.TeamTough(players: number): number
	return 1 + math.max(players - 1, 0) * WaveConfig.ToughPerExtraPlayer
end

function WaveConfig.MaxAliveFor(players: number): number
	return WaveConfig.MaxAlive + math.max(players - 1, 0) * WaveConfig.MaxAlivePerExtraPlayer
end

--[[ The share of a blow that the castle feels. ]]
function WaveConfig.SiegeShare(players: number): number
	return WaveConfig.SiegeDamage / (1 + math.max(players - 1, 0) * WaveConfig.SiegePerExtraPlayer)
end

function WaveConfig.CastleHealthFor(players: number): number
	return WaveConfig.CastleHealth + math.max(players - 1, 0) * WaveConfig.CastlePerExtraPlayer
end

--[[ See Climb. ]]
function WaveConfig.Hardness(wave: number): number
	local climb = WaveConfig.Climb
	local i = 1
	while i < #climb - 1 and wave > climb[i + 1][1] do
		i += 1
	end
	local a, b = climb[i], climb[i + 1]
	return a[2] + (wave - a[1]) * (b[2] - a[2]) / (b[1] - a[1])
end

function WaveConfig.HealthMultiplier(wave: number, players: number): number
	local hardness = WaveConfig.Hardness(wave)
	local past = hardness - 1
	local late = 1 + math.max(hardness - WaveConfig.LateFrom, 0) * WaveConfig.HealthLate
	return WaveConfig.Difficulty.Health * WaveConfig.HealthBase * WaveConfig.TeamTough(players) * late * (1 + past * WaveConfig.HealthPerWave + past * past * WaveConfig.HealthCurve)
end

function WaveConfig.DamageMultiplier(wave: number, players: number): number
	return WaveConfig.Difficulty.Damage * WaveConfig.DamageBase * WaveConfig.TeamTough(players) * (1 + (WaveConfig.Hardness(wave) - 1) * WaveConfig.DamagePerWave)
end

--[[ What to multiply the wait between attacks by. ]]
function WaveConfig.HasteMultiplier(wave: number): number
	return WaveConfig.Difficulty.Haste * math.max(1 - (WaveConfig.Hardness(wave) - 1) * WaveConfig.HastePerWave, WaveConfig.HasteMost)
end

--[[ Which kind of elite the next arrival is, if it is one. ]]
function WaveConfig.RollElite(wave: number, random: Random): string?
	local chance = math.min(WaveConfig.EliteChance + (WaveConfig.Hardness(wave) - WaveConfig.EliteFrom) * WaveConfig.EliteChancePerWave, WaveConfig.EliteChanceMost)
		* WaveConfig.Difficulty.Elites
	if wave < WaveConfig.EliteFrom or random:NextNumber() >= chance then
		return nil
	end
	return WaveConfig.EliteOrder[random:NextInteger(1, #WaveConfig.EliteOrder)]
end

function WaveConfig.IsHorde(wave: number): boolean
	return wave % WaveConfig.HordeEvery == 0
end

--[[ The enemy ids for a wave, in spawn order, and how many times the usual health they have
     because more would not fit. Same random and difficulty, same wave. ]]
function WaveConfig.Compose(wave: number, players: number, random: Random): ({ string }, number)
	local horde = WaveConfig.IsHorde(wave)
	local alone = (WaveConfig.EnemiesBase + (WaveConfig.Hardness(wave) - 1) * WaveConfig.EnemiesPerWave)
		* (if horde then WaveConfig.HordeSize else random:NextNumber(1 - WaveConfig.CountVaries, 1 + WaveConfig.CountVaries))
	local wanted = alone * WaveConfig.Difficulty.Count * WaveConfig.TeamMultiplier(players)
	local count = math.min(wanted, math.max(WaveConfig.CrowdMost, alone))

	local total = 0
	local weights: { [string]: number } = {}
	for _, id in ipairs(WaveConfig.Order) do
		if wave >= WaveConfig.Enemies[id].FromWave then
			weights[id] = WaveConfig.Enemies[id].Weight * WaveConfig.MixVaries ^ random:NextNumber(-1, 1)
			total += weights[id]
		end
	end

	local ids: { string } = {}
	for _ = 1, math.floor(count) do
		local chosen = "Goblin"
		if not horde then
			local roll = random:NextNumber() * total
			for _, id in ipairs(WaveConfig.Order) do
				if weights[id] then
					roll -= weights[id]
					if roll <= 0 then
						chosen = id
						break
					end
				end
			end
		end
		table.insert(ids, chosen)
	end
	return ids, wanted / count
end

return WaveConfig
