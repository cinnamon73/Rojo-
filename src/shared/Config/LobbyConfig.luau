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

LobbyConfig.Spawn = at(0, 0, 156)
-- Where a run begins, in the town. Everyone gets a place of their own round it.
LobbyConfig.Town = Vector3.new(0, 1, 360)
LobbyConfig.ArrivalRing = 7

-- The dais in front of the portal. The run starts once EVERYONE has stood on it for
-- Countdown, or Patience after the first of them did. Whoever is not on it by then stays
-- on the island, and can join later by standing on it for JoinSeconds.
LobbyConfig.Circle = at(0, 1.9, -44)
LobbyConfig.Radius = 15
LobbyConfig.Countdown = 5
LobbyConfig.Patience = 30
LobbyConfig.JoinSeconds = 3

-- The class shrines, in ClassConfig.Order.
LobbyConfig.Stands = {} :: { Vector3 }
for i = 0, 3 do
	local angle = math.rad(33 - 22 * i)
	LobbyConfig.Stands[i + 1] = at(-48 * math.cos(angle), 1.35, 14 + 48 * math.sin(angle))
end
LobbyConfig.StandReach = 6.5

-- Seconds the screen takes to go, and to come back, when you travel.
LobbyConfig.Fade = 0.45

-- Where the best player of each leaderboard stands, by the board's Id, and what they face.
LobbyConfig.Champions = { Wave = Vector3.new(39, 500, 5002.6), Kills = Vector3.new(39, 500, 5025.4) } :: { [string]: Vector3 }
LobbyConfig.ChampionsFace = Vector3.new(4, 500, 5014)
LobbyConfig.PedestalTop = 3
-- The donators' stand, facing the path, and where on it the best three stand: how far
-- along, and how high the step is.
LobbyConfig.DonorStand = CFrame.lookAt(Vector3.new(23, 500, 5077), Vector3.new(0, 500, 5066))
LobbyConfig.Donors = { Vector3.new(0, 4.6, 0), Vector3.new(6.5, 3.4, 0), Vector3.new(-6.5, 2.6, 0) }

-- Who keeps the shop, and what he says. What he sells is ShopConfig. The first line
-- is always the first thing you hear.
LobbyConfig.Merchant = {
	Name = "Fergus Pennywhistle",
	Hears = 24, -- studs from him to where he starts talking
	Says = 3.4, -- seconds a line stays up
	Lines = {
		"We're open! Finally! Come in, come in!",
		"No refunds. Don't even ask.",
		"The potions are safe. Mostly. I tried one once.",
		"New deals every day. My accountant is crying.",
		"See the big coin? Not for sale. Everything else is.",
		"That trail? Looks better on you than on me.",
		"Buy two, pay for two. Can't beat that.",
	},
}

-- The wheel of luck, across the court from the eggs and facing them.
LobbyConfig.Wheel = CFrame.lookAt(at(26, 0, 120), at(0, 0, 120))
LobbyConfig.WheelReach = 30 -- the server's idea of standing at it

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
