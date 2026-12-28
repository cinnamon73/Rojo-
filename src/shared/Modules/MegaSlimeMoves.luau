--!nonstrict
--[[
	MegaSlimeMoves — the Gorger, the slimes' boss, and the three it splits into.

	Its body is one lump that stretches. Every part hangs from the middle of it, and both
	where a part sits and how big it is are stretched together, so the face stays on. The
	ground under it never moves: squash is measured from there.
]]
local BossPoses = require(script.Parent.BossPoses)
local turn, bump, hold, smooth = BossPoses.turn, BossPoses.bump, BossPoses.hold, BossPoses.smooth
local V, CF = Vector3.new, CFrame.new
local ZERO, ONE = V(0, 0, 0), V(1, 1, 1)
local G = {}

--[[
	s        stretch across, up and along       p, r      moved and turned, about its foot
	open     mouth, 0 shut to 1 as wide as it goes
	brow     brows down, in degrees             lid       eyes, 1 open to 0 shut
	look     where the pupils go                wob       how much what it carries sways
	Moved distances are shares of its height, so one that is smaller does just the same.
]]
local K = BossPoses.New({ s = ONE, p = ZERO, r = ZERO, open = 0, brow = 0, lid = 1, look = ZERO, wob = 1 })
local make, play = K.make, K.play

local CARRIED = { Sword = 1, Buds = 0.5, Boot = 0.7, Loot = 0.6, Arrows = 0.8, Skull = -0.7, Core = -1, Bubbles = 0.4 }
local FACE = { EyeR = 1, EyeL = -1, EyeM = 0, PupilR = 1, PupilL = -1, PupilM = 0 }

local cache = setmetatable({}, { __mode = "k" })
local function restOf(j)
	local rest = cache[j]
	if not rest then
		if not j.Body then
			return nil
		end
		rest = { Full = {}, At = {} }
		for name, joint in pairs(j) do
			rest.Full[name] = joint:GetAttribute("Full") or joint.Part1.Size
			rest.At[name] = joint:GetAttribute("RestC0").Position
		end
		rest.Tall = rest.Full.Body.Y
		rest.Foot = rest.At.Body - V(0, rest.Tall / 2, 0)
		cache[j] = rest
	end
	return rest
end

local function pose(j, o, t)
	local rest = restOf(j)
	if not rest then
		return
	end
	local tall, s = rest.Tall, o.s
	-- About its foot: stretched, then turned, then moved.
	local whole = CF(rest.Foot + o.p * tall) * turn(o.r)
	j.Body.C0 = whole * CF(0, tall / 2 * s.Y, 0)
	j.Body.Part1.Size = rest.Full.Body * s
	for name, joint in pairs(j) do
		if name ~= "Body" then
			local at, rotation, size = rest.At[name], CF(), s
			local sway = CARRIED[name]
			if sway then
				rotation = CFrame.Angles(math.rad(math.sin(t * 2.3 + sway) * 4 * sway * o.wob), 0, math.rad(math.sin(t * 1.9 + sway * 2) * 5 * sway * o.wob))
				-- Bits of wood and bone do not stretch.
				size = if name == "Buds" or name == "Bubbles" then s else ONE
			elseif name == "MouthU" then
				at += V(0, 0.05 * tall * o.open, 0)
			elseif name == "MouthD" then
				at -= V(0, 0.13 * tall * o.open, 0)
			elseif name == "Maw" then
				at -= V(0, 0.04 * tall * o.open, 0)
				size = V(s.X, s.Y * (1 + 0.5 * o.open), s.Z)
			elseif name == "BrowR" or name == "BrowL" then
				local side = if name == "BrowR" then 1 else -1
				at += V(0, -0.0016 * tall * o.brow, 0)
				rotation = CFrame.Angles(0, 0, math.rad(side * o.brow))
			elseif FACE[name] then
				size = V(s.X, s.Y * math.max(o.lid, 0.06), s.Z)
				if string.sub(name, 1, 5) == "Pupil" then
					at += o.look * tall
				end
			end
			joint.C0 = CF(at * s) * rotation
			joint.Part1.Size = rest.Full[name] * size
		end
	end
end

--[[ Stretched to `k` times as tall, and thinner or fatter to match. ]]
local function tallness(k)
	local wide = 1 / math.sqrt(k)
	return V(wide, k, wide)
end

local function blink(t)
	return 1 - bump(t % 4.3, 1, 1.16) - bump(t % 7.1, 5, 5.2)
end

function G.Idle(j, t)
	local breath = math.sin(t * 1.9)
	pose(j, make({
		s = tallness(1 + breath * 0.045), r = V(0, 0, math.sin(t * 0.9) * 2), open = 0.12 + breath * 0.1, lid = blink(t),
		look = V(math.sin(t * 0.7) * 0.012, math.sin(t * 1.1) * 0.006, 0), brow = math.sin(t * 0.8) * 3,
	}), t)
end

-- Heaves itself along: gathers up, then pours forward.
function G.Walk(j, t)
	local w = t * 3.6
	local heave = math.sin(w)
	pose(j, make({
		s = V(1 - heave * 0.05, 1 + heave * 0.09, 1 - heave * 0.07 + math.max(0, -heave) * 0.06), p = V(0, 0, math.cos(w) * 0.03),
		r = V(-5 * math.cos(w), 0, math.sin(w * 0.5) * 3), open = 0.2 + heave * 0.12, lid = blink(t), wob = 1.6,
	}), t)
end

--========================================================================
-- Hop: sinks, leaps, and lands on whoever is there. The Gorger's brain does the flying
--========================================================================

G.HopDuration, G.HopLeaves, G.HopLands = 2.7, 0.95, 1.75
local HOP = {
	{ 0, make({}), "s" }, { 0.27, make({ s = V(1.24, 0.6, 1.24), open = 0, brow = 12, lid = 0.7, look = V(0, 0.02, 0) }), "s" },
	{ 0.35, make({ s = V(1.28, 0.55, 1.28), open = 0, brow = 14, lid = 0.6, look = V(0, 0.02, 0) }), "s" },
	{ 0.4, make({ s = V(0.82, 1.42, 0.82), open = 0.8, brow = -6, r = V(-10, 0, 0) }), "o" }, { 0.52, make({ s = V(0.95, 1.1, 0.95), open = 1, brow = 6, look = V(0, -0.02, 0) }), "s" },
	{ 0.64, make({ s = V(0.86, 1.3, 0.86), open = 1, brow = 14, look = V(0, -0.02, 0), r = V(6, 0, 0) }), "i" },
	{ 0.69, make({ s = V(1.42, 0.44, 1.42), open = 0.1, brow = 16, lid = 0.3 }), "o" }, { 0.79, make({ s = V(0.9, 1.22, 0.9), open = 0.3 }), "s" },
	{ 0.88, make({ s = V(1.08, 0.88, 1.08) }), "s" }, { 1, make({}), "s" },
}
function G.Hop(j, u)
	local o = play(HOP, u)
	local tremble = math.sin(u * 150) * hold(u, 0.24, 0.3, 0.33, 0.37)
	o.r += V(0, 0, tremble * 1.6)
	o.wob = 1 + 4 * hold(u, 0.36, 0.4, 0.8, 1)
	pose(j, o, u * G.HopDuration * 2)
end

--========================================================================
-- Spit: swells, and coughs up what it has eaten
--========================================================================

G.SpitDuration, G.SpitFirst, G.SpitGap, G.SpitShots = 2.6, 0.95, 0.36, 3
local SPIT = {
	{ 0, make({}), "s" }, { 0.3, make({ s = V(1.16, 1.12, 1.16), r = V(14, 0, 0), brow = -10, lid = 1.1, look = V(0, 0.02, 0) }), "s" },
	{ 0.36, make({ s = V(1.02, 1.08, 1.04), r = V(8, 0, 0), open = 1, brow = 12 }), "o" }, { 0.78, make({ r = V(8, 0, 0), open = 0.9, brow = 12 }), "s" }, { 1, make({}), "s" },
}
function G.Spit(j, u)
	local o = play(SPIT, u)
	local t = u * G.SpitDuration
	for i = 0, G.SpitShots - 1 do
		local since = t - G.SpitFirst - i * G.SpitGap
		if since > -0.12 and since < G.SpitGap then
			local kick = if since < 0 then 1 + since / 0.12 else 1 - smooth(since / G.SpitGap)
			o.s += V(0.1, -0.2, 0.1) * kick
			o.r += V(-20, 0, 0) * kick
			o.open += 0.3 * kick
		end
	end
	o.wob = 2.4
	pose(j, o, t * 2)
end

G.RoarDuration = 2.3
local ROAR = {
	{ 0, make({}), "s" }, { 0.24, make({ s = V(1.18, 0.7, 1.18), brow = 16, lid = 0.6 }), "s" },
	{ 0.38, make({ s = V(0.92, 1.26, 0.92), r = V(10, 0, 0), open = 1.2, brow = 14 }), "o" }, { 0.76, make({ s = V(0.94, 1.2, 0.94), r = V(8, 0, 0), open = 1.1, brow = 14 }), "s" }, { 1, make({}), "s" },
}
function G.Roar(j, u)
	local o = play(ROAR, u)
	local shake = math.sin(u * 120) * hold(u, 0.32, 0.4, 0.7, 0.82)
	o.s += V(shake * 0.03, shake * -0.04, shake * 0.03)
	o.r += V(0, 0, shake * 2)
	o.open += shake * 0.12
	o.wob = 3
	pose(j, o, u * G.RoarDuration * 2)
end

-- Gulps its tower down, and what was inside catches light.
G.GulpDuration, G.GulpAt = 3, 1.7
local GULP = {
	{ 0, make({}), "s" }, { 0.12, make({ s = V(1.2, 0.72, 1.2), brow = -14, lid = 0.4 }), "o" }, { 0.36, make({ s = V(0.86, 1.36, 0.86), r = V(20, 0, 0), open = 1.3, brow = -8 }), "s" },
	{ 0.5, make({ s = V(0.88, 1.32, 0.88), r = V(22, 0, 0), open = 1.4 }), "s" }, { 0.57, make({ s = V(1.34, 0.62, 1.34), open = 0, brow = 18, lid = 0.2 }), "i" },
	{ 0.7, make({ s = V(1.1, 1.16, 1.1), open = 1, brow = 16 }), "o" }, { 0.86, make({ s = V(1.04, 1.06, 1.04), open = 0.9, brow = 14 }), "s" }, { 1, make({}), "s" },
}
function G.Gulp(j, u)
	local o = play(GULP, u)
	local boil = math.sin(u * 100) * hold(u, 0.56, 0.66, 0.86, 0.96)
	o.s += V(boil * 0.04, boil * -0.05, boil * 0.04)
	o.wob = 3
	pose(j, o, u * G.GulpDuration * 2)
end

-- Swells until it cannot hold together. Three smaller ones are where it was.
G.SplitDuration, G.SplitAt = 2.6, 2.4
function G.Split(j, u)
	local swell = smooth(math.min(u / 0.9, 1))
	local boil = math.sin(u * u * 130) * swell
	pose(j, make({
		s = V(1 + 0.28 * swell + boil * 0.07, 1 + 0.12 * swell - boil * 0.08, 1 + 0.28 * swell + boil * 0.07), r = V(0, 0, boil * 5),
		open = 0.4 + 0.6 * swell, brow = -18 * swell, lid = 1 + 0.25 * swell, wob = 1 + 5 * swell,
	}), u * G.SplitDuration * 3)
end

function G.Flinch(j, u)
	local k = bump(u, 0, 1) * math.cos(u * 14)
	pose(j, make({ s = V(1 + 0.1 * k, 1 - 0.14 * k, 1 + 0.1 * k), brow = -12 * bump(u, 0, 1), lid = 1 - 0.7 * bump(u, 0, 0.5), open = 0.3 * bump(u, 0, 0.8) }), u * 2)
end

-- Sags, swells once more, and bursts.
G.DeathDuration, G.BurstPhase = 1.7, 0.72
local DEATH = {
	{ 0, make({}), "s" }, { 0.16, make({ s = V(1.26, 0.6, 1.26), brow = -20, lid = 0.4, open = 0.6 }), "o" }, { 0.4, make({ s = V(1.3, 0.5, 1.3), brow = -20, lid = 0.2 }), "s" },
	{ 0.72, make({ s = V(1.3, 1.24, 1.3), brow = -20, lid = 1.2, open = 1.2 }), "i" }, { 0.78, make({ s = V(1.7, 0.03, 1.7), lid = 0.1 }), "o" }, { 1, make({ s = V(0.4, 0.01, 0.4), lid = 0.1 }), "s" },
}
function G.Death(j, u)
	pose(j, play(DEATH, u), u * G.DeathDuration)
end

return G
