--!strict
--[[
	LobbyConfig — the plaza between runs.

	Everyone spawns here. Walk up to a stand to be that class, as often as you like;
	step into the circle to start. LobbyService decides, LobbyController draws.
]]

local LobbyConfig = {}

-- Beside the spawn, clear of the lamps. Heights are found by looking down.
LobbyConfig.Circle = Vector3.new(-15, 1, 360)
LobbyConfig.Radius = 6.5

-- In a row between the spawn and the fountain, in ClassConfig.Order.
LobbyConfig.Stands = {
	Vector3.new(-21, 1, 345), Vector3.new(-11.5, 1, 343), Vector3.new(-2, 1, 343), Vector3.new(7.5, 1, 344),
}
LobbyConfig.StandFacing = Vector3.new(0, 1, 360)
LobbyConfig.StandReach = 4.5

-- Seconds until it starts once everybody is in the circle, and once anybody is, so
-- one person who has wandered off cannot hold up the rest.
LobbyConfig.AllReady = 4
LobbyConfig.LastCall = 25

function LobbyConfig.InCircle(position: Vector3): boolean
	local dx, dz = position.X - LobbyConfig.Circle.X, position.Z - LobbyConfig.Circle.Z
	return dx * dx + dz * dz <= LobbyConfig.Radius * LobbyConfig.Radius
end

--[[ Which stand someone is at, or nil. ]]
function LobbyConfig.StandAt(position: Vector3): number?
	local best: number?, bestDistance = nil, LobbyConfig.StandReach
	for index, at in ipairs(LobbyConfig.Stands) do
		local distance = Vector3.new(position.X - at.X, 0, position.Z - at.Z).Magnitude
		if distance < bestDistance then
			best, bestDistance = index, distance
		end
	end
	return best
end

return LobbyConfig
