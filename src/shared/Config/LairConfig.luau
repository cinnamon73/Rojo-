--!strict
--[[
	LairConfig — the places in the forest where a boss waits with a relic.

	Now and then one opens for a while. Only people inside its ring can hurt what
	lives there, and it never leaves. LairService runs them.
]]

export type Guard = { Kind: string, At: Vector3 } -- At is from the lair's Centre
export type Lair = {
	Id: string,
	Name: string,
	Opens: string, -- said across the screen
	Take: string,
	Boss: string,
	Relic: string,
	Centre: Vector3, -- its height is only roughly right; the ground is measured
	Radius: number,
	Home: Vector3, -- where the boss stands, from Centre. The relic drops here too
	Leash: number, -- how far from there he will walk
	Guards: { Guard },
	Color: Color3,
}

local LairConfig = {}

-- The first opens as wave 6 begins, right after a boss wave, and then every fifth
-- wave until its relic is taken.
LairConfig.FirstWave = 6
LairConfig.EveryWaves = 5
LairConfig.Delay = 3 -- seconds into the wave, so its banner is not lost under the wave's
LairConfig.OpenSeconds = 120
-- It stays open past that while anyone is inside, and this long after they leave.
LairConfig.LeaveSeconds = 6
LairConfig.TakeReach = 8

-- Next to what the same enemy has on the road that wave.
LairConfig.BossHealth = 0.6
LairConfig.GuardHealth = 1
-- There is one boss for each player. Where they stand, from the lair's Home.
LairConfig.BossSpots = { Vector3.zero, Vector3.new(-6, 0, 13), Vector3.new(-6, 0, -13), Vector3.new(-22, 0, 0) }

--[[
	The horde falters while its king is under attack: fewer arrive, the next wave
	waits, and the ward takes less. This is the share taken off with the whole team
	in the lair; with half of them there, half as much. Without it a lone player
	loses the castle on the way back.
]]
LairConfig.Relief = 0.85
LairConfig.ReliefAfter = 20 -- and for this long afterwards, to get home in

LairConfig.List = {
	{
		Id = "GoblinCamp",
		Name = "Goblin King's Camp",
		Opens = "THE GOBLIN KING'S CAMP IS OPEN",
		Take = "TAKE HIS CROWN",
		Boss = "GoblinKing",
		Relic = "Crown",
		-- The fire in the middle of the palisade. The gate is 25 studs to the east.
		Centre = Vector3.new(-166, 12, -198),
		Radius = 50,
		Home = Vector3.new(12, 0, 1),
		Leash = 8,
		-- Clear of the tents, the racks and the totem.
		Guards = {
			{ Kind = "GoblinWarrior", At = Vector3.new(21, 0, 7) },
			{ Kind = "GoblinWarrior", At = Vector3.new(21, 0, -5) },
			{ Kind = "Goblin", At = Vector3.new(0, 0, 7) },
			{ Kind = "Goblin", At = Vector3.new(-1, 0, -7) },
			{ Kind = "Goblin", At = Vector3.new(-7, 0, -4) },
			{ Kind = "Goblin", At = Vector3.new(-6, 0, 3) },
			{ Kind = "Goblin", At = Vector3.new(7, 0, -6) },
		},
		Color = Color3.fromRGB(255, 150, 50),
	},
} :: { Lair }

function LairConfig.Get(id: any): Lair?
	for _, lair in ipairs(LairConfig.List) do
		if lair.Id == id then
			return lair
		end
	end
	return nil
end

function LairConfig.OpensOn(wave: number): boolean
	return wave >= LairConfig.FirstWave and (wave - LairConfig.FirstWave) % LairConfig.EveryWaves == 0
end

--[[ Is a point inside the ring? Height does not count: hang off a tree if you like. ]]
function LairConfig.Inside(lair: Lair, position: Vector3): boolean
	local dx, dz = position.X - lair.Centre.X, position.Z - lair.Centre.Z
	return dx * dx + dz * dz <= lair.Radius * lair.Radius
end

return LairConfig
