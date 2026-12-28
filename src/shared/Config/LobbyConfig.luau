--!strict
--[[
	LobbyConfig — the island everyone waits on between runs.

	It floats far from the town and the forest. The island itself is in the place, as
	Workspace.LobbyIsland and the terrain under it, NOT in this repo; these are the
	spots on it that the game needs to know. LobbyService decides, LobbyController
	draws, RangeController runs the targets.
]]

local LobbyConfig = {}

LobbyConfig.Origin = Vector3.new(0, 500, 5000)
-- Anyone further from the middle than this is not on the island.
LobbyConfig.Reach = 700
-- Below this you have fallen off, and are put back.
LobbyConfig.FallenBelow = 430

local function at(x: number, y: number, z: number): Vector3
	return LobbyConfig.Origin + Vector3.new(x, y, z)
end

LobbyConfig.Spawn = at(0, 0, 74)
-- Where a run begins, in the town. Everyone gets a place of their own round it.
LobbyConfig.Town = Vector3.new(0, 1, 360)
LobbyConfig.ArrivalRing = 7

-- The dais in front of the portal. The run starts once EVERYONE has stood on it for
-- this long; one step off and the count is over.
LobbyConfig.Circle = at(0, 1.9, -44)
LobbyConfig.Radius = 15
LobbyConfig.Countdown = 5

-- The class shrines, in ClassConfig.Order.
LobbyConfig.Stands = {} :: { Vector3 }
for i = 0, 3 do
	local angle = math.rad(33 - 22 * i)
	LobbyConfig.Stands[i + 1] = at(-48 * math.cos(angle), 1.35, 14 + 48 * math.sin(angle))
end
LobbyConfig.StandReach = 6.5

-- Seconds the screen takes to go, and to come back, when you travel.
LobbyConfig.Fade = 0.45

-- Who keeps the shop, and what he says while there is nothing to sell. The first line
-- is always the first thing you hear.
LobbyConfig.Merchant = {
	Name = "Fergus Pennywhistle",
	Hears = 24, -- studs from him to where he starts talking
	Says = 3.4, -- seconds a line stays up
	Lines = {
		"We ain't open yet!",
		"Come back later. And bring coins.",
		"No refunds. No sales either, mind you.",
		"Don't touch the potions. I dunno what's in 'em.",
		"Opening soon! I've been saying that for years.",
		"See the big coin? Not for sale. Everything else will be.",
		"Go shoot some goblins. I'll be here.",
	},
}

-- The shooting range. It is only for fun: nothing here is kept.
LobbyConfig.Range = {
	Health = 60, -- of a target
	Bullseye = 2, -- times the damage
	Down = 2.2, -- seconds until it stands up again
	Challenge = 30, -- seconds, from the first one you knock over
	Score = at(72, 12, -51),
}

function LobbyConfig.InCircle(position: Vector3): boolean
	local away = position - LobbyConfig.Circle
	return away.X * away.X + away.Z * away.Z <= LobbyConfig.Radius * LobbyConfig.Radius and math.abs(away.Y) < 14
end

function LobbyConfig.OnIsland(position: Vector3): boolean
	local away = position - LobbyConfig.Origin
	return away.X * away.X + away.Z * away.Z <= LobbyConfig.Reach * LobbyConfig.Reach
end

--[[ Which shrine someone is at, or nil. ]]
function LobbyConfig.StandAt(position: Vector3): number?
	local best: number?, bestDistance = nil, LobbyConfig.StandReach
	for index, stand in ipairs(LobbyConfig.Stands) do
		local distance = Vector3.new(position.X - stand.X, 0, position.Z - stand.Z).Magnitude
		if distance < bestDistance then
			best, bestDistance = index, distance
		end
	end
	return best
end

return LobbyConfig
