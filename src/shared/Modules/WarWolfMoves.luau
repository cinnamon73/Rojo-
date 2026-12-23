--!nonstrict
--[[
	WarWolfMoves — idle, gallop, bite, pounce, hit reaction and death for the wolf.

	A pose says where the four paws GO and how the spine bends, and Apply solves
	the legs, so a planted paw stays planted. In the air (b = 1) the paws are
	carried by the body instead.

	The pounce is three pieces, because how long it flies depends on how far:
	PounceReady, PounceFly, PounceLand. Knocked is being shot out of the air.
	None of them move the root; whoever plays them carries it along the arc.

	Everything is rebuilt from RestC0 on every call, so nothing can drift. If a
	joint is missing Apply does nothing.
]]
local Tools = require(script.Parent.GunGoblinMoves).Tools
local turn, reach, set = Tools.turn, Tools.reach, Tools.set
local V, CF = Vector3.new, CFrame.new
local G = {}

local NEEDED = {
	"Hips", "Chest", "Neck", "Head", "Jaw", "EarR", "EarL", "EyeGlow", "Hackles", "Tag", "Tail1", "Tail2", "Tail3",
	"ShoulderR", "ElbowR", "WristR", "ShoulderL", "ElbowL", "WristL", "HipR", "KneeR", "HockR", "HipL", "KneeL", "HockL",
}

--[[
	p, pr           hips move and turn     c, n, h      chest, neck and head turn
	t1, t2, t3      tail, root to tip      eL, eR       ears, X lays them back
	FL FR BL BR     paw moves              ...r         paw turns, -X is up on its toes
	jaw             degrees open           hk           hackles raised, in degrees
	b               how much the paws are carried by the body
	eye             1 is full              tag          the collar tag's swing
]]
local VECTORS = { "p", "pr", "c", "n", "h", "t1", "t2", "t3", "eL", "eR", "FL", "FR", "BL", "BR", "FLr", "FRr", "BLr", "BRr" }
local NUMBERS = { jaw = 4, hk = 0, b = 0, eye = 1, tag = 0 }

local LEGS = {
	{ "FL", "ShoulderL", "ElbowL", "WristL", 1, 0.6 }, { "FR", "ShoulderR", "ElbowR", "WristR", 1, 0.6 },
	{ "BL", "HipL", "KneeL", "HockL", -1, 0.86 }, { "BR", "HipR", "KneeR", "HockR", -1, 0.86 },
}
local GROUND = -2.1

local eyes = setmetatable({}, { __mode = "k" })

function G.Apply(j, o)
	local at = Tools.restOf(j, NEEDED)
	if not at then
		return
	end
	local function hang(parent, name, rotation)
		set(j, name, rotation)
		return parent * CF(at[name]) * rotation * CF(-at[name])
	end
	j.Hips.C0 = CF(j.Hips:GetAttribute("RestC0").Position + o.p) * turn(o.pr)
	local hips = CF(at.Hips + o.p) * turn(o.pr) * CF(-at.Hips)
	local chest = hang(hips, "Chest", turn(o.c))
	local neck = hang(chest, "Neck", turn(o.n))
	local head = hang(neck, "Head", turn(o.h))
	hang(head, "Jaw", CFrame.Angles(math.rad(-o.jaw), 0, 0))
	hang(head, "EarL", turn(o.eL))
	hang(head, "EarR", turn(o.eR))
	hang(head, "EyeGlow", CF())
	hang(chest, "Hackles", CFrame.Angles(math.rad(-o.hk), 0, 0))
	-- The tag hangs straight down whatever the neck does.
	hang(neck, "Tag", CFrame.Angles(math.rad(math.clamp(-(o.pr.X + o.c.X + o.n.X), -10, 50) * (1 - o.b) + o.tag), 0, 0))
	hang(hang(hang(hips, "Tail1", turn(o.t1)), "Tail2", turn(o.t2)), "Tail3", turn(o.t3))

	local ride = CF():Lerp(hips, o.b)
	for _, leg in ipairs(LEGS) do
		local name, upper, lower, tip = leg[1], leg[2], leg[3], leg[4]
		local rest, tilt = at[tip], turn(o[name .. "r"])
		-- Tips up on its toes, or back on its heel.
		local pivot = V(rest.X, GROUND, rest.Z - (if o[name .. "r"].X < 0 then leg[6] else -0.25))
		local spot = pivot + o[name] + tilt * (rest - pivot)
		if o.b < 0.5 then
			spot = V(spot.X, math.max(spot.Y, GROUND + 0.3), spot.Z)
		end
		local parent = if leg[5] > 0 then chest else hips
		local shin = reach(j, at, upper, lower, tip, parent, ride * spot, parent.Rotation * V(0, -0.15, leg[5]))
		set(j, tip, shin:Inverse() * ride.Rotation * tilt)
	end

	local eye = eyes[j]
	if not eye then
		eye = { Full = j.EyeGlow:GetAttribute("Full"), Shown = -1 }
		eyes[j] = eye
	end
	if math.abs(eye.Shown - o.eye) > 0.02 then
		eye.Shown = o.eye
		local part = j.EyeGlow.Part1
		part.Size = V(eye.Full.X, math.max(0.02, eye.Full.Y * o.eye), eye.Full.Z)
		part.Transparency = if o.eye < 0.06 then 1 else 0
	end
end

--========================================================================
-- Keys
--========================================================================

local ZERO = V(0, 0, 0)
local function make(t, from)
	local o = {}
	for _, f in ipairs(VECTORS) do
		o[f] = t[f] or (from and from[f]) or ZERO
	end
	for f, usual in pairs(NUMBERS) do
		o[f] = t[f] or (from and from[f]) or usual
	end
	return o
end
local function mix(a, b, u)
	local o = {}
	for _, f in ipairs(VECTORS) do
		o[f] = a[f]:Lerp(b[f], u)
	end
	for f in pairs(NUMBERS) do
		o[f] = a[f] + (b[f] - a[f]) * u
	end
	return o
end
local function smooth(t)
	return t * t * (3 - 2 * t)
end
local EASE = {
	s = smooth,
	i = function(t) return t * t end,
	o = function(t) return 1 - (1 - t) ^ 3 end,
	l = function(t) return t end,
}
local function bump(t, a, b)
	return if t <= a or t >= b then 0 else math.sin((t - a) / (b - a) * math.pi)
end
-- 0 to 1 and back, holding in between
local function hold(t, a, b, c, d)
	return smooth(math.clamp((t - a) / (b - a), 0, 1)) * (1 - smooth(math.clamp((t - c) / (d - c), 0, 1)))
end
local function play(keys, u)
	for i = 2, #keys do
		if u <= keys[i][1] or i == #keys then
			local a, b = keys[i - 1], keys[i]
			return mix(a[2], b[2], EASE[b[3]](math.clamp((u - a[1]) / (b[1] - a[1]), 0, 1)))
		end
	end
	return keys[1][2]
end

-- Head low, shoulders up, tail hanging: a wolf that has already decided.
local STANCE = make({
	p = V(0, -0.14, 0.02), pr = V(-1, 0, 0), c = V(-2, 0, 0), n = V(-12, 0, 0), h = V(10, 0, 0),
	t1 = V(22, 0, 0), t2 = V(4, 0, 0), t3 = V(-14, 0, 0),
	FL = V(-0.05, 0, -0.16), FR = V(0.05, 0, 0.12), BL = V(-0.04, 0, 0.14), BR = V(0.04, 0, -0.14),
})

--========================================================================
-- Idle: breathing, scenting, and a howl
--========================================================================

function G.Idle(j, t)
	local o = make({}, STANCE)
	local breath, sway = math.sin(t * 2.4), math.sin(t * 0.9)
	o.p += V(sway * 0.05, breath * 0.025, 0)
	o.c += V(breath * 0.9, 0, sway * 1.2)
	o.n += V(breath * -1.2, 0, 0)
	o.jaw += 3 + breath * 2.5
	o.t1 += V(math.sin(t * 1.3) * 3, math.sin(t * 1.5) * 9, 0)
	o.t2 += V(0, math.sin(t * 1.5 - 0.7) * 11, 0)
	o.t3 += V(0, math.sin(t * 1.5 - 1.4) * 13, 0)
	local c = t % 10
	-- nose down, sniffing one way then the other
	local sniff = hold(c, 0.6, 1.1, 2.9, 3.3)
	local quick = math.sin(t * 17) * sniff
	o.n += V(-24, math.sin((c - 1) * 1.9) * 20, 0) * sniff
	o.h += V(-4 + quick * 1.6, math.sin((c - 1) * 1.9) * 10, 0) * sniff
	o.p += V(0, -0.08, -0.06) * sniff
	-- head snaps up: heard something
	local alert = hold(c, 3.4, 3.6, 4.6, 5)
	o.n += V(20, -16, 0) * alert
	o.h += V(-9, -20, -7) * alert
	o.jaw -= 5 * alert
	-- the howl
	local ready, howl = hold(c, 5.3, 5.8, 8.2, 8.8), hold(c, 5.8, 6.4, 7.9, 8.5)
	local tremble = math.sin(t * 26) * howl
	o.p += V(0, -0.12, 0.12) * ready
	o.pr += V(5, 0, 0) * howl
	o.c += V(7, 0, 0) * howl
	o.n += V(-6, 0, 0) * ready + V(44, 0, 0) * howl
	o.h += V(24 + tremble * 0.8, 0, 0) * howl
	o.jaw += (20 + tremble * 2) * howl
	o.hk = 16 * howl
	o.t1 += V(-10, 0, 0) * howl
	o.eL += V(38, 0, 0) * howl
	o.eR += V(38, 0, 0) * howl
	o.eye = 1 - 0.75 * howl - 0.95 * (bump(c, 2.0, 2.16) + bump(c, 4.1, 4.26) + bump(c, 9.3, 9.46))
	-- ears turn on their own
	local flickL, flickR = bump(c, 1.6, 1.8) + bump(c, 3.7, 3.95), bump(c, 2.4, 2.6) + bump(c, 9.0, 9.2)
	o.eL += V(flickL * 14, flickL * 24, 0)
	o.eR += V(flickR * 14, flickR * -24, 0)
	G.Apply(j, o)
end

--========================================================================
-- Walk: a gallop. Hind pair, front pair, then everything gathered in the air
--========================================================================

local STEPS, PLANTED, REACH = 1.65, 0.27, 1.3
local function stride(f, lift)
	f %= 1
	if f < PLANTED then
		local u = f / PLANTED
		return V(0, 0, -REACH + 2 * REACH * u), V(-math.max(0, u - 0.5) * 80, 0, 0)
	end
	local u = (f - PLANTED) / (1 - PLANTED)
	return V(0, math.sin(u * math.pi) ^ 0.8 * lift, REACH - 2 * REACH * smooth(u)),
		V(-40 * (1 - smooth(math.min(1, u * 1.4))) - 34 * bump(u, 0, 0.75) + 16 * bump(u, 0.7, 1.02), 0, 0)
end
function G.Walk(j, t)
	local f = t * STEPS
	local w = f * math.pi * 2
	local bl, blr = stride(f, 0.62)
	local br, brr = stride(f - 0.11, 0.62)
	local fl, flr = stride(f - 0.44, 0.75)
	local fr, frr = stride(f - 0.55, 0.75)
	local gather = math.cos(w - 0.93 * math.pi * 2) -- 1 with every paw bunched under him
	local pitch = 9 * math.cos(w - 0.27 * math.pi * 2)
	local chest = -3 - 9 * gather
	local neck = -4 - pitch * 0.5 + 5 * gather
	local function wave(lag)
		return math.cos(w - 0.27 * math.pi * 2 - lag)
	end
	G.Apply(j, make({
		p = V(0, -0.2 + 0.17 * math.cos(w - 0.98 * math.pi * 2), -0.1 * gather), pr = V(pitch, 0, 1.5 * math.sin(w)),
		c = V(chest, 0, -1.5 * math.sin(w)), n = V(neck, 0, 0), h = V(-(pitch + chest + neck) * 0.9 + 1, 0, 0),
		-- Streams out level behind him, one slow ripple running down it.
		t1 = V(4 + pitch * 0.6 + 6 * wave(0.9), 2 * math.sin(w * 0.5), 0), t2 = V(1 + 7 * wave(1.7), 3 * math.sin(w * 0.5 - 0.6), 0),
		t3 = V(-2 + 8 * wave(2.5), 4 * math.sin(w * 0.5 - 1.2), 0),
		eL = V(34 + 7 * wave(1.2), 0, 0), eR = V(34 + 7 * wave(1.2), 0, 0),
		FL = fl + V(0.14, 0, 0.1), FR = fr + V(-0.14, 0, 0.1), BL = bl + V(0.12, 0, -0.35), BR = br + V(-0.12, 0, -0.35),
		FLr = flr, FRr = frr, BLr = blr, BRr = brr,
		jaw = 12 + 5 * wave(0.4), hk = 6 + 5 * wave(1.5), tag = 14 * wave(1.4),
	}))
end

--========================================================================
-- Attack: up close. Coils, snaps shut, and wrenches it sideways
--========================================================================

G.AttackDuration, G.AttackImpactPhase = 0.95, 0.42
local BITE = {
	{ 0, STANCE, "s" },
	{ 0.24, make({
		p = V(0, -0.42, 0.36), pr = V(3, 0, 0), c = V(-8, -7, 0), n = V(22, -8, 0), h = V(-14, 6, 8), jaw = 20, hk = 26,
		eL = V(48, 0, 0), eR = V(48, 0, 0), t1 = V(2, 14, 0), t2 = V(-8, 8, 0), t3 = V(-10, 6, 0) }, STANCE), "s" },
	{ 0.37, make({ -- wide open and flying forward
		p = V(0, -0.1, -0.5), pr = V(4, 0, 0), c = V(3, 4, 0), n = V(-20, 4, 0), h = V(28, 0, -4), jaw = 46, hk = 30,
		FL = V(-0.08, 0.3, -0.85), FLr = V(16, 0, 0), BR = V(0.04, 0, 0.1), BRr = V(-24, 0, 0), BLr = V(-24, 0, 0),
		eL = V(52, 0, 0), eR = V(52, 0, 0), t1 = V(18, -6, 0), t2 = V(10, 0, 0) }, STANCE), "i" },
	{ 0.42, make({ -- shut
		p = V(0, -0.24, -0.72), pr = V(-3, 0, 0), c = V(-5, 5, 0), n = V(-22, 5, 0), h = V(14, 2, -8), jaw = 0, hk = 30, eye = 1.2,
		FL = V(-0.1, 0, -0.95), BLr = V(-34, 0, 0), BRr = V(-34, 0, 0),
		eL = V(52, 0, 0), eR = V(52, 0, 0), t1 = V(30, -8, 0), t2 = V(12, 0, 0) }, STANCE), "i" },
	{ 0.72, make({
		p = V(0, -0.36, -0.42), pr = V(-2, 0, 0), c = V(-6, 0, 0), n = V(-14, 0, 0), h = V(8, 0, 0), jaw = 2, hk = 22,
		FL = V(-0.1, 0, -0.9), BLr = V(-20, 0, 0), BRr = V(-20, 0, 0), eL = V(36, 0, 0), eR = V(36, 0, 0) }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
function G.Attack(j, u)
	local o = play(BITE, u)
	local shake = math.sin((u - 0.42) * 62) * hold(u, 0.42, 0.46, 0.6, 0.76)
	o.n += V(0, shake * 13, shake * 4)
	o.h += V(0, shake * 15, shake * 14)
	o.c += V(0, shake * 5, 0)
	o.t1 += V(0, shake * -12, 0)
	o.t2 += V(0, shake * -12, 0)
	o.tag += shake * 20
	G.Apply(j, o)
end

--========================================================================
-- Pounce
--========================================================================

G.ReadySeconds, G.LandSeconds, G.KnockedSeconds = 0.85, 0.5, 1.7
local COILED = make({ -- belly to the ground, haunches loaded, eyes blazing
	p = V(0, -1.02, 0.42), pr = V(-5, 0, 0), c = V(-2, 0, 0), n = V(-14, 0, 0), h = V(20, 0, 0), jaw = 9, hk = 34, eye = 1.35,
	FL = V(-0.24, 0, -0.62), FR = V(0.24, 0, -0.5), BL = V(-0.2, 0, -0.1), BR = V(0.2, 0, -0.1), BLr = V(-12, 0, 0), BRr = V(-12, 0, 0),
	eL = V(58, 0, 0), eR = V(58, 0, 0), t1 = V(-6, 0, 0), t2 = V(-4, 0, 0), t3 = V(-12, 0, 0),
})
local LAUNCH = make({ -- everything goes into the back legs
	p = V(0, 0.1, -0.7), pr = V(22, 0, 0), c = V(5, 0, 0), n = V(-6, 0, 0), h = V(-8, 0, 0), jaw = 34, hk = 34, eye = 1.35,
	FL = V(-0.1, 1.5, -0.9), FR = V(0.1, 1.35, -0.7), FLr = V(-30, 0, 0), FRr = V(-30, 0, 0),
	BL = V(-0.1, 0, 0.3), BR = V(0.1, 0, 0.3), BLr = V(-48, 0, 0), BRr = V(-48, 0, 0),
	eL = V(58, 0, 0), eR = V(58, 0, 0), t1 = V(26, 0, 0), t2 = V(12, 0, 0), t3 = V(6, 0, 0),
})
local READY = { { 0, STANCE, "s" }, { 0.42, COILED, "o" }, { 0.86, COILED, "s" }, { 1, LAUNCH, "i" } }
function G.PounceReady(j, u)
	local o = play(READY, u)
	-- The wiggle every cat and dog does before it goes.
	local wiggle = math.sin(u * 44) * hold(u, 0.36, 0.5, 0.8, 0.88)
	o.p += V(wiggle * 0.1, 0, 0)
	o.pr += V(0, wiggle * 5, wiggle * 2)
	o.c += V(0, wiggle * -5, 0)
	o.t1 += V(0, wiggle * 12, 0)
	o.t3 += V(0, wiggle * 14, 0)
	o.jaw += math.sin(u * 120) * 2 * hold(u, 0.2, 0.4, 0.8, 0.88)
	G.Apply(j, o)
end

local STRETCH = make({ -- full length, claws out in front
	p = V(0, 0.1, 0), pr = V(12, 0, 0), c = V(5, 0, 0), n = V(-8, 0, 0), h = V(4, 0, 0), jaw = 44, hk = 30, eye = 1.35, b = 1,
	FL = V(-0.05, 1.75, -2.1), FR = V(0.05, 1.5, -1.95), FLr = V(30, 0, 0), FRr = V(30, 0, 0),
	BL = V(-0.05, 0.95, 2.9), BR = V(0.05, 0.75, 3.05), BLr = V(-78, 0, 0), BRr = V(-78, 0, 0),
	eL = V(62, 0, 0), eR = V(62, 0, 0), t1 = V(8, 0, 0), t2 = V(2, 0, 0), t3 = V(-4, 0, 0),
})
local STRIKE = make({ -- jackknifes: front paws driving down, back legs coming through
	p = V(0, 0, 0), pr = V(-20, 0, 0), c = V(-7, 0, 0), n = V(6, 0, 0), h = V(22, 0, 0), jaw = 50, hk = 34, eye = 1.35, b = 1,
	FL = V(-0.16, 1.4, -1.95), FR = V(0.16, 1.2, -1.75), FLr = V(18, 0, 0), FRr = V(18, 0, 0),
	BL = V(-0.1, 0.7, 0.5), BR = V(0.1, 0.65, 0.35), BLr = V(-46, 0, 0), BRr = V(-46, 0, 0),
	eL = V(62, 0, 0), eR = V(62, 0, 0), t1 = V(-26, 0, 0), t2 = V(-14, 0, 0), t3 = V(-10, 0, 0),
})
local FLY = { { 0, LAUNCH, "s" }, { 0.26, STRETCH, "o" }, { 0.6, STRETCH, "s" }, { 1, STRIKE, "s" } }
function G.PounceFly(j, u)
	local o = play(FLY, u)
	o.t2 += V(math.sin(u * 16) * 6, 0, 0)
	o.t3 += V(math.sin(u * 16 - 0.8) * 8, 0, 0)
	G.Apply(j, o)
end

local LAND = {
	{ 0, make({ b = 0, p = V(0, 0.1, 0.1), FL = V(-0.16, 0, -0.8), FR = V(0.16, 0, -0.65), BL = V(-0.1, 1.0, 0.3), BR = V(0.1, 0.9, 0.2) }, STRIKE), "s" },
	{ 0.24, make({ -- slams down, front end first
		p = V(0, -0.86, 0.1), pr = V(-10, 0, 0), c = V(-4, 0, 0), n = V(-12, 0, 0), h = V(22, 0, 0), jaw = 20, hk = 30, eye = 1.2,
		FL = V(-0.3, 0, -0.75), FR = V(0.3, 0, -0.6), BL = V(-0.2, 0, -0.5), BR = V(0.2, 0, -0.65),
		eL = V(50, 0, 0), eR = V(50, 0, 0), t1 = V(-34, 0, 0), t2 = V(-16, 0, 0), t3 = V(-10, 0, 0) }), "o" },
	{ 0.55, make({ p = V(0, -0.5, 0.05), h = V(14, 0, 0), jaw = 10, hk = 18, FL = V(-0.2, 0, -0.45), FR = V(0.2, 0, -0.3), t1 = V(26, 0, 0) }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
function G.PounceLand(j, u)
	G.Apply(j, play(LAND, u))
end

--[[ Shot out of the air. Spins, crashes down on his side, lies there dazed, then
     heaves himself up and shakes it off. ]]
local LIMP = make({
	b = 1, p = V(0, -1.72, 0.1), pr = V(0, 12, 86), c = V(-8, -4, 0), n = V(-12, -8, 0), h = V(6, -4, 0), jaw = 16, eye = 0.35,
	FL = V(0.42, 0.35, -0.2), FR = V(-0.3, 0.3, 0.25), BL = V(0.42, 0.3, 0.1), BR = V(-0.3, 0.4, -0.3),
	FLr = V(-30, 0, 0), FRr = V(-36, 0, 0), BLr = V(-24, 0, 0), BRr = V(-28, 0, 0),
	eL = V(26, 0, 0), eR = V(44, 0, 0), t1 = V(4, -14, 0), t2 = V(0, -8, 0), t3 = V(0, -4, 0),
})
local KNOCKED = {
	{ 0, STRETCH, "s" },
	{ 0.1, make({ p = V(0, 0.3, 0.2), pr = V(38, 20, 60), c = V(12, 8, 0), n = V(8, 0, 0), h = V(4, 14, 0), jaw = 44, eye = 0.5, b = 1,
		FL = V(0, 1.1, -0.6), FR = V(0, 0.9, -0.2), BL = V(0, 0.9, 1.1), BR = V(0, 0.6, 1.5), t1 = V(-30, 20, 0), t2 = V(-20, 0, 0) }, LIMP), "o" },
	{ 0.24, make({ pr = V(6, 14, 98), h = V(16, -10, 0), jaw = 34, FR = V(-0.2, 1.0, -0.5), BR = V(-0.2, 1.0, 0.4), t1 = V(-10, 24, 0), t2 = V(0, 20, 0) }, LIMP), "i" },
	{ 0.31, make({ p = V(0, -1.4, 0.1), pr = V(0, 12, 80), n = V(-4, 8, 0), FR = V(-0.3, 0.7, 0), BR = V(-0.3, 0.8, 0) }, LIMP), "o" },
	{ 0.38, LIMP, "i" },
	{ 0.62, LIMP, "s" },
	{ 0.74, make({ -- rolls up onto his front
		b = 0, p = V(0, -1.15, 0.2), pr = V(0, 5, 14), c = V(3, 0, 0), n = V(-10, 0, 0), h = V(2, 0, 10), jaw = 10, eye = 0.7,
		FL = V(-0.3, 0, -0.5), FR = V(0.3, 0, -0.3), BL = V(-0.3, 0, -0.3), BR = V(0.3, 0, -0.3), eL = V(30, 0, 0), eR = V(30, 0, 0) }, STANCE), "s" },
	{ 0.85, make({ p = V(0, -0.3, 0.05), n = V(-18, 0, 0), h = V(4, 0, 0), jaw = 8 }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
function G.Knocked(j, u)
	local o = play(KNOCKED, u)
	local shake = math.sin(u * 95) * hold(u, 0.8, 0.85, 0.92, 0.98)
	o.n += V(0, 0, shake * 14)
	o.h += V(0, shake * 6, shake * 20)
	o.c += V(0, 0, shake * 5)
	o.eL += V(0, 0, shake * 16)
	o.eR += V(0, 0, shake * 16)
	o.tag += shake * 24
	o.BRr += V(math.sin(u * 60) * 12 * hold(u, 0.4, 0.45, 0.55, 0.62), 0, 0)
	G.Apply(j, o)
end

--========================================================================
-- Hit reaction: a yelp. Head cracks sideways, front end buckles
--========================================================================

local HURT = {
	{ 0, STANCE, "s" },
	{ 0.2, make({
		p = V(0.06, 0.02, 0.4), pr = V(11, -7, -6), c = V(8, -11, -7), n = V(24, -20, -8), h = V(8, -24, -20), jaw = 34, eye = 0.25,
		FL = V(-0.1, 0.55, -0.3), FLr = V(-30, 0, 0), FR = V(0.12, 0, 0.2), BL = V(-0.12, 0, 0.36), BR = V(0.12, 0, 0.1),
		eL = V(60, 0, 0), eR = V(60, 0, 0), t1 = V(44, 18, 0), t2 = V(20, 10, 0), t3 = V(10, 0, 0), tag = 30 }, STANCE), "o" },
	{ 0.52, make({
		p = V(0, -0.56, 0.3), pr = V(-7, 3, 2), c = V(-6, 3, 2), n = V(-14, 8, 0), h = V(10, 6, 8), jaw = 8, hk = 24, eye = 0.8,
		FL = V(-0.26, 0, -0.2), FR = V(0.22, 0, 0.1), BL = V(-0.14, 0, 0.3), BR = V(0.14, 0, 0.05), eL = V(46, 0, 0), eR = V(46, 0, 0),
		t1 = V(36, -10, 0) }, STANCE), "s" },
	{ 0.78, make({ p = V(0, -0.24, 0.12), h = V(14, 0, -3), jaw = 14, hk = 26, eL = V(30, 0, 0), eR = V(30, 0, 0) }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
function G.Flinch(j, u)
	G.Apply(j, play(HURT, u))
end

--========================================================================
-- Death: rears up, topples, one last kick, and the eyes go out
--========================================================================

G.DeathDuration = 1.8
local GONE = make({ jaw = 22, eye = 0, h = V(12, -8, 0), t2 = V(4, -10, 0) }, LIMP)
local DEATH = {
	{ 0, STANCE, "s" },
	{ 0.13, make({ -- reared by the shot
		p = V(0, 0.1, 0.3), pr = V(34, 6, 6), c = V(8, 8, 0), n = V(6, 6, 0), h = V(4, 14, 8), jaw = 44, eye = 1.3,
		FL = V(0, 1.9, -0.2), FR = V(0, 1.6, 0.1), FLr = V(-50, 0, 0), FRr = V(-50, 0, 0), BL = V(-0.2, 0, 0.1), BR = V(0.2, 0, -0.1),
		eL = V(50, 0, 0), eR = V(50, 0, 0), t1 = V(16, -20, 0), t2 = V(20, 0, 0), tag = 30 }, STANCE), "o" },
	{ 0.24, make({ -- hangs, back legs going
		b = 0.35, p = V(-0.1, -0.35, 0.35), pr = V(26, 10, 30), c = V(6, 4, 0), n = V(4, 0, 0), h = V(4, 8, 10), jaw = 30, eye = 0.7,
		FL = V(0, 1.2, -0.2), FR = V(-0.1, 1.2, 0.1), t1 = V(20, 10, 0) }, LIMP), "s" },
	{ 0.37, make({ pr = V(4, 13, 94), n = V(8, 10, 0), h = V(10, 14, 0), jaw = 30, eye = 0.5, FR = V(-0.2, 0.9, -0.3), BR = V(-0.2, 1.0, 0.2), t1 = V(-6, 26, 0), t2 = V(0, 24, 0), t3 = V(0, 16, 0) }, LIMP), "i" },
	{ 0.45, make({ p = V(0, -1.5, 0.12), pr = V(0, 12, 82), n = V(-4, 10, 0), h = V(6, 6, 0), jaw = 14, eye = 0.4, FR = V(-0.3, 0.7, 0), BR = V(-0.3, 0.7, 0), t1 = V(4, 6, 0) }, LIMP), "o" },
	{ 0.53, make({ eye = 0.4, jaw = 20 }, LIMP), "i" },
	{ 0.72, make({ c = V(-3, -4, 0), n = V(-2, -8, 0), eye = 0.3, jaw = 26 }, LIMP), "s" }, -- a last breath
	{ 0.9, GONE, "s" },
	{ 1, GONE, "s" },
}
function G.Death(j, u)
	local o = play(DEATH, math.min(u, 1))
	local kick = math.sin(u * 85) * bump(u, 0.56, 0.74)
	o.BR += V(0, kick * 0.12, kick * 0.22)
	o.FR += V(0, 0, kick * -0.12)
	o.eye = math.max(0, o.eye + math.sin(u * 160) * 0.25 * hold(u, 0.5, 0.6, 0.76, 0.86))
	G.Apply(j, o)
end

return G
