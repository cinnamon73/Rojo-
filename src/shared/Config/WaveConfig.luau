--!strict
--[[
	WaveConfig — what attacks the castle, how many, how fast, and by which road.
]]

local WaveConfig = {}

WaveConfig.FirstDelay = 6 -- seconds before wave 1
WaveConfig.EndScreen = 12 -- seconds the "castle has fallen" screen stays up

-- There is no break. The next wave comes when this one is dead or when this
-- many seconds are up, whichever is first. Survivors stay on the field.
WaveConfig.WaveSeconds = 45
-- A wave arrives spread over this share of its time.
WaveConfig.SpawnShare = 0.6

WaveConfig.CastleHealth = 6000
WaveConfig.CastleRepair = 0.08 -- share restored when a wave is wiped out in time

WaveConfig.EnemiesBase = 40
WaveConfig.EnemiesPerWave = 14
-- No two runs alike: each wave's size, and how common each enemy is in it, vary
-- by up to this much either way.
WaveConfig.CountVaries = 0.12
WaveConfig.MixVaries = 2.4 -- times as many, or as few
WaveConfig.PerExtraPlayer = 0.6 -- more enemies per extra player
-- The most alive at once. Later arrivals queue. This is the performance dial.
WaveConfig.MaxAlive = 150

-- Every fifth wave is goblins only, a lot more of them, and their king.
WaveConfig.HordeEvery = 5
WaveConfig.HordeSize = 1.5
WaveConfig.Boss = "GoblinKing"

-- A horde enemy is weaker than the EnemyConfig numbers, which were set for camps.
WaveConfig.HealthBase = 0.4
WaveConfig.HealthPerWave = 0.15
WaveConfig.HealthCurve = 0.13 -- upgrades multiply, so health has to curve
-- Guns start to evolve around here, so each wave past it is this much tougher again.
WaveConfig.LateFrom = 9
WaveConfig.HealthLate = 0.12
WaveConfig.HealthPerExtraPlayer = 0.7 -- the alive cap stops numbers alone keeping up
WaveConfig.DamageBase = 0.6
-- A hundred goblins can reach the gate at once, so each blow on it counts for less.
WaveConfig.SiegeDamage = 0.4
WaveConfig.DamagePerWave = 0.04
WaveConfig.SpeedMultiplier = 1.5

type Entry = {
	FromWave: number,
	Weight: number,
	Aggro: number, -- studs at which it leaves the road for a player
	Radius: number, -- elbow room, so a crowd does not stack into one body
	Crystal: number, -- experience its crystal is worth
}

-- Only enemies with sculpted, animated bodies. Order is the wire format's type
-- number (see Modules/EnemyNet), so add to the end.
WaveConfig.Order = { "Goblin", "Slime", "Skeleton", "Wolf", "GoblinWarrior", "GoblinKing", "BoneWarlock", "Boneling" }
WaveConfig.Enemies = {
	Goblin = { FromWave = 1, Weight = 14, Aggro = 42, Radius = 1.4, Crystal = 1 },
	Slime = { FromWave = 1, Weight = 3, Aggro = 34, Radius = 2.0, Crystal = 1 },
	Wolf = { FromWave = 2, Weight = 2.5, Aggro = 80, Radius = 1.9, Crystal = 2 },
	Skeleton = { FromWave = 3, Weight = 3.5, Aggro = 48, Radius = 1.4, Crystal = 3 },
	GoblinWarrior = { FromWave = 4, Weight = 2.5, Aggro = 52, Radius = 1.7, Crystal = 3 },
	BoneWarlock = { FromWave = 6, Weight = 0.6, Aggro = 64, Radius = 2.1, Crystal = 10 },
	-- Only ever raised by a warlock. No crystal, or standing by one would be a farm.
	Boneling = { FromWave = math.huge, Weight = 0, Aggro = 60, Radius = 1.1, Crystal = 0 },
	-- Never in the ordinary mix. WaveService sends him.
	GoblinKing = { FromWave = math.huge, Weight = 0, Aggro = 0, Radius = 3.6, Crystal = 40 },
} :: { [string]: Entry }

-- How long an enemy chases before going back to the castle, and how long it
-- then ignores players. Stops one fast player kiting a whole wave away.
WaveConfig.ChaseSeconds = 8
WaveConfig.IgnoreSeconds = 4

--[[
	The road, as x,z points from the forest to the castle gate.

	NOT taken from Village._PathRoutes: that record predates the town rebuild
	and runs through Cottage_5 and the book shop. These points were found by
	searching the collidable geometry along the real street slabs. How WIDE the
	road is at each point is measured when the server starts, so the horde fills
	the street it is in. If the town layout changes, redo the points.
]]
WaveConfig.Route = {
	Vector2.new(-2, -58), Vector2.new(-4, -44), Vector2.new(0, -28), Vector2.new(0, 4), Vector2.new(0, 36),
	Vector2.new(0, 68), Vector2.new(0, 84), Vector2.new(0, 116), Vector2.new(-8, 132),
	Vector2.new(-12, 148), Vector2.new(-16, 164), Vector2.new(-16, 196), Vector2.new(-12, 212),
	Vector2.new(0, 228), Vector2.new(8, 244), Vector2.new(8, 276), Vector2.new(0, 292),
	Vector2.new(-8, 308), Vector2.new(-16, 324), Vector2.new(-20, 340), Vector2.new(-32, 356),
	Vector2.new(-36, 372), Vector2.new(-48, 388), Vector2.new(-52, 404), Vector2.new(-68, 420),
	Vector2.new(-84, 436), Vector2.new(-96, 456), Vector2.new(-103.3, 465.3),
}
WaveConfig.RoadHalfWidthMin = 2.5
WaveConfig.RoadHalfWidthMax = 13
-- Anything this close to the end of the road can hit the ward.
WaveConfig.SiegeReach = 9

--[[ The ward: a wall of light across the open castle gate. This is what the
     waves attack. Placed on the portcullis plane, facing out down the ramp. ]]
WaveConfig.WardPosition = Vector3.new(-105.7, 18.8, 468.5)
WaveConfig.WardFacing = Vector3.new(0.6, 0, -0.8)
WaveConfig.WardSize = Vector3.new(15, 16.6, 0.5)

--[[ Crystals and levels. Experience is shared: one player's pick-up counts for
     the whole team, so nobody races a friend for loot. ]]
WaveConfig.PickupRadius = 13
WaveConfig.MaxCrystals = 160 -- beyond this, new ones merge into old ones

--[[ A bigger team kills more, and every level pays every player, so it costs more. ]]
function WaveConfig.ExperienceFor(level: number, players: number): number
	return math.floor((8 + (level - 1) * 5) * (1 + math.max(players - 1, 0) * WaveConfig.PerExtraPlayer))
end

function WaveConfig.HealthMultiplier(wave: number, players: number): number
	local past = wave - 1
	local team = 1 + math.max(players - 1, 0) * WaveConfig.HealthPerExtraPlayer
	local late = 1 + math.max(wave - WaveConfig.LateFrom, 0) * WaveConfig.HealthLate
	return WaveConfig.HealthBase * team * late * (1 + past * WaveConfig.HealthPerWave + past * past * WaveConfig.HealthCurve)
end

function WaveConfig.DamageMultiplier(wave: number): number
	return WaveConfig.DamageBase * (1 + (wave - 1) * WaveConfig.DamagePerWave)
end

function WaveConfig.IsHorde(wave: number): boolean
	return wave % WaveConfig.HordeEvery == 0
end

--[[ The enemy ids for a wave, in spawn order. Pure: same random, same wave. ]]
function WaveConfig.Compose(wave: number, players: number, random: Random): { string }
	local horde = WaveConfig.IsHorde(wave)
	local count = (WaveConfig.EnemiesBase + (wave - 1) * WaveConfig.EnemiesPerWave)
		* (1 + math.max(players - 1, 0) * WaveConfig.PerExtraPlayer)
		* (if horde then WaveConfig.HordeSize else random:NextNumber(1 - WaveConfig.CountVaries, 1 + WaveConfig.CountVaries))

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
	return ids
end

return WaveConfig
