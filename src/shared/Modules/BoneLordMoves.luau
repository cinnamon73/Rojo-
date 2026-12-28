--!nonstrict
--[[
	BoneLordMoves — the Bone Lord: a giant skull that never lands, and its two loose hands.

	The skull and each hand are separate enemies with bodies of their own, so each has
	its own moves here. BoneLordBrain flies them about; these only say how they are held.
	Positions are in studs, turns in degrees. Pitch up is +X, and forward is -Z.
]]
local BossPoses = require(script.Parent.BossPoses)
local put, turn, bump, hold, smooth = BossPoses.put, BossPoses.turn, BossPoses.bump, BossPoses.hold, BossPoses.smooth
local V = Vector3.new
local ZERO = V(0, 0, 0)
local G = {}

--========================================================================
-- The skull
--========================================================================

--[[ p, r: where the skull is and how it is turned.  jaw: degrees open.
     fire: how much the flames thrash.  sweep: how far they stream back. ]]
local S = BossPoses.New({ p = ZERO, r = ZERO, jaw = 14, fire = 1, sweep = 0 })
local make, play = S.make, S.play

-- Its fire is out for good once a pose has none.
local out = setmetatable({}, { __mode = "k" })
local function burn(j, o)
	local dead = o.fire < 0.02
	if (out[j] or false) ~= dead then
		out[j] = dead
		for _, name in ipairs({ "Flame", "FlameIn", "Glow" }) do
			if j[name] then
				j[name].Part1.Transparency = if dead then 1 else 0
			end
		end
	end
end

local function pose(j, o, t)
	if not j.Skull then
		return
	end
	burn(j, o)
	put(j.Skull, o.p, turn(o.r))
	if j.Jaw then
		put(j.Jaw, ZERO, CFrame.Angles(math.rad(-o.jaw), 0, 0))
	end
	-- Two layers of flame, never swaying together.
	for name, k in pairs({ Flame = 1, FlameIn = -0.8 }) do
		if j[name] then
			local a, b = math.sin(t * 9 * k), math.sin(t * 13 + k * 2)
			put(j[name], ZERO, CFrame.Angles(math.rad((a * 3.4 + o.sweep * -14) * o.fire), math.rad(b * 3 * o.fire), math.rad(math.sin(t * 7 * k + 1) * 3 * o.fire)))
		end
	end
end

local function hover(t)
	return V(math.sin(t * 0.8) * 0.35, math.sin(t * 1.7) * 0.55, 0),
		V(math.sin(t * 1.7 - 0.6) * 2.6, math.sin(t * 0.63) * 3, math.sin(t * 0.8 - 0.5) * 3.4)
end

function G.Idle(j, t)
	local p, r = hover(t)
	-- Clacks its teeth every so often.
	local c = t % 7
	local clack = (bump(c, 4.0, 4.16) + bump(c, 4.22, 4.38) + bump(c, 4.44, 4.6)) * 16
	pose(j, make({ p = p, r = r + V(0, 0, clack * 0.3), jaw = 10 + math.sin(t * 1.7) * 4 + clack }), t)
end

function G.Walk(j, t)
	local p, r = hover(t)
	pose(j, make({ p = p, r = r + V(-9, 0, 0), jaw = 13 + math.sin(t * 1.7) * 4, sweep = 1 }), t)
end

-- Wide open, one ball from the mouth on each jerk of the head.
G.SpitDuration, G.SpitFirst, G.SpitGap, G.SpitShots = 2.2, 0.75, 0.32, 3
local WIDE = make({ p = V(0, 0.8, 2.2), r = V(20, 0, 0), jaw = 46, fire = 2 })
local SPIT = {
	{ 0, make({}), "s" }, { 0.2, make({ p = V(0, -0.4, 0.6), r = V(-10, 0, 0), jaw = 2 }), "s" },
	{ 0.31, WIDE, "o" }, { 0.72, WIDE, "s" }, { 1, make({}), "s" },
}
function G.Spit(j, u)
	local o = play(SPIT, u)
	local t = u * G.SpitDuration
	for i = 0, G.SpitShots - 1 do
		local since = t - G.SpitFirst - i * G.SpitGap
		if since > -0.12 and since < G.SpitGap then
			-- Whips forward as each one goes, then rocks back for the next.
			local kick = if since < 0 then 1 + since / 0.12 else 1 - smooth(since / G.SpitGap)
			o.p += V(0, -0.5, -2.6) * kick
			o.r += V(-26, (i - 1) * 5, 0) * kick
			o.jaw += 10 * kick
		end
	end
	pose(j, o, t)
end

G.RoarDuration = 2.4
local ROAR = {
	{ 0, make({}), "s" }, { 0.2, make({ p = V(0, -1.4, 0.8), r = V(-24, 0, 0), jaw = 0 }), "s" },
	{ 0.34, make({ p = V(0, 1.6, -0.6), r = V(22, 0, 0), jaw = 54, fire = 3 }), "o" },
	{ 0.78, make({ p = V(0, 1.2, -0.4), r = V(18, 0, 0), jaw = 48, fire = 3 }), "s" }, { 1, make({}), "s" },
}
function G.Roar(j, u)
	local o = play(ROAR, u)
	local shake = math.sin(u * 150) * hold(u, 0.28, 0.36, 0.7, 0.82)
	o.r += V(shake * 1.5, math.sin(u * 28) * 16 * hold(u, 0.3, 0.4, 0.66, 0.8), shake * 3)
	o.jaw += shake * 5
	pose(j, o, u * G.RoarDuration)
end

-- Rears back with its mouth open, comes at you, and climbs away.
G.SwoopDuration, G.SwoopReady, G.SwoopEnd = 3.1, 0.95, 2.1
local SWOOP = {
	{ 0, make({}), "s" }, { 0.2, make({ p = V(0, 1.4, 2.4), r = V(24, 0, 0), jaw = 44, fire = 2 }), "o" },
	{ 0.3, make({ p = V(0, 1.6, 3), r = V(28, 0, 0), jaw = 50, fire = 2.4 }), "s" },
	{ 0.36, make({ r = V(-8, 0, 0), jaw = 52, fire = 2.4, sweep = 2.2 }), "i" }, { 0.62, make({ r = V(4, 0, 0), jaw = 50, fire = 2.4, sweep = 2.2 }), "s" },
	{ 0.68, make({ r = V(20, 0, 0), jaw = 0, sweep = 1.4 }), "i" }, { 1, make({}), "s" },
}
function G.Swoop(j, u)
	local o = play(SWOOP, u)
	o.r += V(0, 0, math.sin(u * 40) * 4 * hold(u, 0.1, 0.18, 0.28, 0.34))
	pose(j, o, u * G.SwoopDuration)
end

-- Spins, throwing fire off all round it.
G.RingDuration, G.RingAt = 2.6, 1.35
local RING = {
	{ 0, make({}), "s" }, { 0.36, make({ p = V(0, -1.6, 0), r = V(-16, -50, 0), jaw = 0, fire = 2 }), "s" },
	{ 0.52, make({ p = V(0, 1.4, 0), r = V(10, 360, 0), jaw = 40, fire = 3.4 }), "i" },
	{ 0.72, make({ p = V(0, 0.6, 0), r = V(6, 690, 0), jaw = 34, fire = 2 }), "o" }, { 1, make({ r = V(0, 720, 0) }), "s" },
}
function G.Ring(j, u)
	pose(j, play(RING, u), u * G.RingDuration)
end

-- Something has been knocked out of it: its hands, and later its jaw.
G.ChangeDuration = 3
local CHANGE = {
	{ 0, make({}), "s" }, { 0.07, make({ p = V(0, 0.6, 3), r = V(36, 14, 22), jaw = 40 }), "o" },
	{ 0.24, make({ p = V(0.6, -3.4, 1), r = V(-34, -10, -16), jaw = 4, fire = 0.3 }), "s" },
	{ 0.46, make({ p = V(0, -3.8, 0.6), r = V(-40, 0, 0), jaw = 0, fire = 0.3 }), "s" },
	{ 0.58, make({ p = V(0, 2, -0.6), r = V(24, 0, 0), jaw = 54, fire = 4 }), "i" },
	{ 0.86, make({ p = V(0, 1.4, -0.4), r = V(16, 0, 0), jaw = 46, fire = 3 }), "s" }, { 1, make({}), "s" },
}
function G.Change(j, u)
	local o = play(CHANGE, u)
	o.r += V(math.sin(u * 170) * 2, 0, math.sin(u * 130) * 3) * (hold(u, 0.24, 0.4, 0.5, 0.56) + hold(u, 0.56, 0.6, 0.78, 0.9))
	pose(j, o, u * G.ChangeDuration)
end

function G.Flinch(j, u)
	local k = bump(u, 0, 0.9) * (1 - u * 0.4)
	pose(j, make({ p = V(0, 0.3, 1.2) * k, r = V(14, 10, 8) * k, jaw = 14 + 14 * k }), u)
end

-- Goes out, drops out of the air, cracks on the street and rolls over. HordeController
-- does the falling, because only it knows how far down the street is.
G.DeathDuration = 2.6
local FLOOR = -1
local DEATH = {
	{ 0, make({}), "s" }, { 0.12, make({ p = V(0, 1.4, 1.4), r = V(34, 20, 14), jaw = 50, fire = 3 }), "o" },
	{ 0.3, make({ p = V(0, 0.8, 0.6), r = V(10, -10, -20), jaw = 30, fire = 0.4 }), "s" },
	{ 0.52, make({ p = V(0, FLOOR, 0), r = V(-20, -30, -40), jaw = 26, fire = 0 }), "i" },
	{ 0.62, make({ p = V(0.6, FLOOR + 1.8, 0), r = V(-10, -40, -60), jaw = 40, fire = 0 }), "o" },
	{ 0.74, make({ p = V(1.2, FLOOR, 0), r = V(0, -46, -74), jaw = 20, fire = 0 }), "i" }, { 1, make({ p = V(1.3, FLOOR, 0), r = V(4, -48, -80), jaw = 30, fire = 0 }), "s" },
}
function G.Death(j, u)
	pose(j, play(DEATH, u), u * G.DeathDuration)
end

--========================================================================
-- A hand
--========================================================================

--[[ p, r: the palm.  a, b: how far the fingers curl at the first and second knuckle.
     fan: how far they spread.  ta, tb: the thumb. ]]
local H = BossPoses.New({ p = ZERO, r = ZERO, a = 14, b = 18, fan = 0, ta = 6, tb = 12, fire = 1 })
local makeHand, playHand = H.make, H.play

--[[ At rest it lies palm down with its fingers forward. ]]
local function poseHand(j, o, t, ripple)
	if not j.Palm then
		return
	end
	burn(j, o)
	local side = if j.T1a:GetAttribute("RestC0").Position.X < 0 then 1 else -1
	put(j.Palm, V(o.p.X * side, o.p.Y, o.p.Z), turn(V(o.r.X, o.r.Y * side, o.r.Z * side)))
	for i = 1, 4 do
		local wave = math.sin(t * 3.1 - (if side > 0 then i else 5 - i) * 0.75) * ripple
		put(j["F" .. i .. "a"], ZERO, CFrame.Angles(0, math.rad((2.5 - i) * o.fan), 0) * CFrame.Angles(math.rad(-o.a - wave), 0, 0))
		put(j["F" .. i .. "b"], ZERO, CFrame.Angles(math.rad(-o.b - wave * 1.3), 0, 0))
	end
	put(j.T1a, ZERO, CFrame.Angles(math.rad(-o.ta), math.rad(-side * o.ta * 0.7), 0))
	put(j.T1b, ZERO, CFrame.Angles(math.rad(-o.tb), math.rad(-side * o.tb * 0.7), 0))
	for name, k in pairs({ Flame = 1, FlameIn = -0.8 }) do
		if j[name] then
			put(j[name], ZERO, CFrame.Angles(math.rad(math.sin(t * 9 * k) * 6 * o.fire), math.rad(math.sin(t * 11 + k) * 6 * o.fire), 0))
		end
	end
end

local FLOAT = makeHand({ r = V(34, 0, -10), a = 16, b = 24, fan = 3 }) -- held up a little, knuckles to you
function G.HandIdle(j, t)
	local o = makeHand({}, FLOAT)
	o.p = V(math.sin(t * 1.1) * 0.4, math.sin(t * 1.9 + 1) * 0.7, 0)
	o.r += V(math.sin(t * 1.9) * 5, 0, math.sin(t * 1.1) * 6)
	poseHand(j, o, t, 9)
end
function G.HandWalk(j, t)
	local o = makeHand({ r = V(8, 0, -8), a = 8, b = 14 }, FLOAT)
	o.p = V(math.sin(t * 1.3) * 0.3, math.sin(t * 2.4) * 0.5, 0)
	poseHand(j, o, t, 12)
end

-- Up, a fist, hangs there, and down on you. BoneLordBrain brings it to the ground.
G.SlamDuration, G.SlamImpactPhase = 2.5, 0.56
local FIST = makeHand({ r = V(24, 0, 0), a = 84, b = 96, ta = 30, tb = 60 })
local SLAM = {
	{ 0, FLOAT, "s" }, { 0.2, makeHand({ p = V(0, 1, 1), r = V(62, 0, 0), a = 4, b = 4, fan = 9 }), "o" },
	{ 0.36, FIST, "s" }, { 0.48, makeHand({ p = V(0, 1.4, 0.6), r = V(34, 0, 0), fire = 2 }, FIST), "s" },
	{ 0.56, makeHand({ p = V(0, -0.6, 0), r = V(-6, 0, 0) }, FIST), "i" }, { 0.6, makeHand({ p = V(0, 0.5, 0), r = V(4, 0, 0) }, FIST), "o" },
	{ 0.8, makeHand({ r = V(0, 0, 0) }, FIST), "s" }, { 1, FLOAT, "s" },
}
function G.HandSlam(j, u)
	local o = playHand(SLAM, u)
	o.p += V(math.sin(u * 160), 0, math.cos(u * 140)) * 0.22 * hold(u, 0.36, 0.42, 0.46, 0.5)
	poseHand(j, o, u * G.SlamDuration, 0)
end

-- Turns its palm on you, gathers fire in it, and throws.
G.PalmDuration, G.PalmFirst, G.PalmGap, G.PalmShots = 1.9, 0.8, 0.3, 2
local PALM = makeHand({ p = V(0, 0.4, 0.8), r = V(84, 0, 0), a = -4, b = 6, fan = 10, ta = -10, tb = 0, fire = 2 })
local THROW = {
	{ 0, FLOAT, "s" }, { 0.24, makeHand({ p = V(0, 0, 2), a = 40, b = 50, fan = 0 }, PALM), "s" }, { 0.4, PALM, "o" }, { 0.74, PALM, "s" }, { 1, FLOAT, "s" },
}
function G.HandPalm(j, u)
	local o = playHand(THROW, u)
	local t = u * G.PalmDuration
	for i = 0, G.PalmShots - 1 do
		local since = t - G.PalmFirst - i * G.PalmGap
		if since > -0.1 and since < G.PalmGap then
			local kick = if since < 0 then 1 + since / 0.1 else 1 - smooth(since / G.PalmGap)
			o.p += V(0, 0.2, -2) * kick
			o.r += V(-16, 0, 0) * kick
			o.a -= 12 * kick
		end
	end
	poseHand(j, o, t, 2)
end

function G.HandFlinch(j, u)
	local k = bump(u, 0, 0.9)
	local o = makeHand({}, FLOAT)
	o.p = V(0, 0.4, 1.6) * k
	o.r += V(30, 0, 20) * k
	o.a -= 26 * k
	o.b -= 20 * k
	o.fan += 9 * k
	poseHand(j, o, u, 0)
end

-- Clenches in pain, goes limp and drops.
G.HandDeathDuration = 1.5
local HAND_DEATH = {
	{ 0, FLOAT, "s" }, { 0.16, makeHand({ p = V(0, 1.6, 0), r = V(76, 0, 30), a = 0, b = 0, fan = 14, fire = 3 }), "o" },
	{ 0.34, makeHand({ p = V(0, 1, 0), r = V(60, 0, -20), a = 90, b = 100, ta = 30, tb = 60, fire = 0 }), "s" },
	{ 0.66, makeHand({ p = V(0, 0.5, 0), r = V(-30, 20, 60), a = 30, b = 36, fire = 0 }), "i" }, { 1, makeHand({ p = V(0, 0.4, 0), r = V(-10, 30, 86), a = 40, b = 60, fire = 0 }), "o" },
}
function G.HandDeath(j, u)
	poseHand(j, playHand(HAND_DEATH, u), u * G.HandDeathDuration, 0)
end

return G
