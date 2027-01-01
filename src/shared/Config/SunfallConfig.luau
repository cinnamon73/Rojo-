--!strict
--[[
	SunfallConfig — the Zealot's F: up to the sun, and down out of it to wherever you look.

	Rise, fall, crash. SunfallController flies you and draws it, MeleeService decides what
	it was worth, and both use Fit so that they agree on where one may come down.
]]

local LairConfig = require(script.Parent.LairConfig)
local WaveConfig = require(script.Parent.WaveConfig)

local SunfallConfig = {
	-- Seconds: on the way up, and coming down. Weight is how late the speed comes: you hang
	-- there for a moment, and hit the ground at your fastest.
	Rise = 0.45, Dive = 1.6, Weight = 2.8,
	-- How fast the landing follows where you look, at the top. It gets heavier to turn as you
	-- gather speed, down to this share of it. How close is close enough to leave it, and the
	-- last moment, when it is settled.
	Steer = 1000, SteerLate = 0.12, SteerLeast = 3, Settled = 0.1,
	-- The blow: everything stops for Freeze, and you are on your knees until Stuck.
	Freeze = 0.1, Stuck = 0.4,
	TellEvery = 0.3, -- seconds between telling everyone else that it moved
	-- Where you look down from: this high, and this far towards the sun.
	Height = 215, Back = 215,
	-- The sun's middle, from there. Its face is 330 across the middle, so this is right behind you.
	SunAway = 450,
	Reach = 1100, -- how far away the ground you look at may be

	EndZ = 466, -- the castle gate: nobody is thrown in behind it

	-- The crash. Damage is next to one swing, and halves towards the rim.
	Radius = 46, Damage = 5, Heat = 0.4,
	Crater = 20, CraterDamage = 0.3, -- the ground that stays on fire
	SafeAfter = 0.8, -- nothing hurts you while you are up, nor for this long after

	OffRoad = 110, -- no further than this from a road or a lair
}

-- The longest one can take, with some left over for a slow connection.
SunfallConfig.Most = SunfallConfig.Rise + SunfallConfig.Dive + 1.5

local function nearest(a: Vector2, b: Vector2, p: Vector2): Vector2
	local along = b - a
	local length = along:Dot(along)
	return if length < 0.01 then a else a + along * math.clamp((p - a):Dot(along) / length, 0, 1)
end

--[[ The nearest place to this that one may come down on. ]]
function SunfallConfig.Fit(x: number, z: number): (number, number)
	z = math.min(z, SunfallConfig.EndZ)
	local p = Vector2.new(x, z)
	local best, least, room = p, math.huge, SunfallConfig.OffRoad
	for _, route in ipairs(WaveConfig.Routes) do
		for i = 1, #route.Points - 1 do
			local at = nearest(route.Points[i], route.Points[i + 1], p)
			local past = (p - at).Magnitude - SunfallConfig.OffRoad
			if past < least then
				best, least, room = at, past, SunfallConfig.OffRoad
			end
		end
	end
	for _, lair in ipairs(LairConfig.List) do
		local at = Vector2.new(lair.Centre.X, lair.Centre.Z)
		local past = (p - at).Magnitude - lair.Radius
		if past < least then
			best, least, room = at, past, lair.Radius
		end
	end
	if least <= 0 then
		return x, z
	end
	local fit = best + (p - best).Unit * room * 0.98
	return fit.X, math.min(fit.Y, SunfallConfig.EndZ)
end

return SunfallConfig
