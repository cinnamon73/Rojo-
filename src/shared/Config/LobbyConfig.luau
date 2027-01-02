--!strict
--[[
	LobbyConfig — the island everyone waits on between runs.

	It floats far from the town and the forest. The island itself is in the place, as
	Workspace.LobbyIsland and the terrain under it, NOT in this repo; these are the
	spots on it that the game needs to know. LobbyService decides, LobbyController
	draws, RangeController runs the targets.
]]

local ClassConfig = require(script.Parent.ClassConfig)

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

-- The class court, west of the plaza: a podium for every class round an open floor. It is
-- drawn by tools/blender_court.py, which has the same middle, reaches and angles in it.
LobbyConfig.CourtMiddle = at(-61, 0.35, 14) -- the top of the floor
LobbyConfig.CourtReach = Vector3.new(41.4, 0, 34.3) -- half of it, each way
local PODIUMS = Vector3.new(35, 0, 29)
local TURNS = { Scout = -118, Sheriff = -77, Gunner = -38, Zealot = 0, Warlock = 38, BloodKnight = 77, Jester = 118 }

-- Where each class stands, in ClassConfig.Order.
LobbyConfig.Stands = {} :: { Vector3 }
for index, id in ipairs(ClassConfig.Order) do
	local turn = math.rad(TURNS[id])
	LobbyConfig.Stands[index] = at(-61 - math.cos(turn) * PODIUMS.X, 1.35, 14 - math.sin(turn) * PODIUMS.Z)
end
-- How high each podium is, from the floor, and who is drawn bigger than the rest.
LobbyConfig.PodiumTops = { Scout = 4.6, Sheriff = 2.3, Gunner = 2.5, Warlock = 3.3, BloodKnight = 2.7, Jester = 2.55, Zealot = 4.4 } :: { [string]: number }
LobbyConfig.Bigger = { Zealot = 1.32 } :: { [string]: number }
-- They all look in at this.
LobbyConfig.Court = at(-54, 1.35, 14)
LobbyConfig.StandReach = 10

-- The four shrines the island was built with. They go when the court goes up; until it has
-- been uploaded they stand in for the podiums.
function LobbyConfig.OldShrine(index: number): CFrame
	local angle = math.rad(33 - 22 * (index - 1))
	return CFrame.lookAt(at(-48 * math.cos(angle), 1.35, 14 + 48 * math.sin(angle)), at(0, 1.35, 14))
end

-- Seconds the screen takes to go, and to come back, when you travel.
LobbyConfig.Fade = 0.45

-- Where the best player of each leaderboard stands, by the board's Id, and what they face.
LobbyConfig.Champions = { Wave = Vector3.new(39, 500, 5002.6), Kills = Vector3.new(39, 500, 5025.4) } :: { [string]: Vector3 }
LobbyConfig.WavePicker = Vector3.new(42.6, 504.5, 4992.3) -- where E changes the difficulty on its board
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

--[[ Is a point over the class court, give or take? 1 is the edge of the floor. ]]
function LobbyConfig.OverCourt(position: Vector3): number
	local away = position - LobbyConfig.CourtMiddle
	return math.sqrt((away.X / LobbyConfig.CourtReach.X) ^ 2 + (away.Z / LobbyConfig.CourtReach.Z) ^ 2)
end

--[[ A class's place, facing the middle of the court. ]]
function LobbyConfig.StandFrame(index: number): CFrame
	return CFrame.lookAt(LobbyConfig.Stands[index], LobbyConfig.Court)
end

function LobbyConfig.OnIsland(position: Vector3): boolean
	local away = position - LobbyConfig.Origin
	return away.X * away.X + away.Z * away.Z <= LobbyConfig.Reach * LobbyConfig.Reach
end

--[[ Which class someone is at, or nil. ]]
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
