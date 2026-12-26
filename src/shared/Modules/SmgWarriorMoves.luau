--!nonstrict
--[[
	SmgWarriorMoves — idle, run, burst fire, hit reaction and death for the goblin
	warrior.

	A pose says where things GO, in studs and degrees from how he was modelled. The
	gun is placed first, then both hands are solved onto it, so he never lets go
	unless a pose says so (`s` at 0).

	Everything is rebuilt from RestC0 on every call, so nothing can drift. The limb
	solver is the goblin's. None of the poses are.
]]
local Tools = require(script.Parent.GunGoblinMoves).Tools
local turn, reach, restOf, set = Tools.turn, Tools.reach, Tools.restOf, Tools.set
local V, CF = Vector3.new, CFrame.new
local W = {}

local NEEDED = {
	"Pelvis", "Waist", "Head", "EarL", "EarR", "Ribbon", "Cloth", "Grip",
	"ShoulderL", "ElbowL", "WristL", "ShoulderR", "ElbowR", "WristR",
	"HipL", "KneeL", "AnkleL", "HipR", "KneeR", "AnkleR",
}

-- How the gun lies in the model: across his chest, pointing to his left.
local ACROSS = V(-10, 62, 0)
local UNREST = turn(ACROSS):Inverse()
-- The sole, seen from the ankle.
local SOLE, TOE, HEEL = 0.6, 1.14, 0.49

--[[
	p, pr    pelvis move and turn        w, h     waist and head turn
	G, A     grip move, gun aim          L, Lw    left hand when it is off the gun
	FL, FR   feet moves                  FLr, FRr feet turns
	eL, eR   ears                        c, r     loincloth, headband tails
	k        how much the gun rides the chest
	s        left hand on the gun, 1, or off it, 0
	g, Q, Qr how loose the gun is, and where a loose gun is
]]
local VECTORS = { "p", "pr", "w", "h", "G", "A", "L", "Lw", "FL", "FR", "FLr", "FRr", "eL", "eR", "c", "r", "Q", "Qr" }
local NUMBERS = { "k", "s", "g" }

function W.Apply(j, o)
	local at = restOf(j, NEEDED)
	if not at then
		return
	end
	local function hang(parent, name, rotation)
		set(j, name, rotation)
		return parent * CF(at[name]) * rotation * CF(-at[name])
	end
	j.Pelvis.C0 = CF(j.Pelvis:GetAttribute("RestC0").Position + o.p) * turn(o.pr)
	local pelvis = CF(at.Pelvis + o.p) * turn(o.pr) * CF(-at.Pelvis)
	local chest = hang(pelvis, "Waist", turn(o.w))
	local head = hang(chest, "Head", turn(o.h))
	hang(head, "EarL", turn(o.eL))
	hang(head, "EarR", turn(o.eR))
	hang(head, "Ribbon", turn(o.r))
	hang(pelvis, "Cloth", turn(o.c))

	for _, s in ipairs({ "L", "R" }) do
		local sx = if s == "L" then -1 else 1
		local move, tilt = o["F" .. s], math.rad(o["F" .. s .. "r"].X)
		-- A tilted foot stands on its toes or heel, so the ankle has to rise.
		local rise = SOLE * math.cos(tilt) + (if tilt < 0 then TOE else HEEL) * math.abs(math.sin(tilt)) - SOLE
		local foot = at["Ankle" .. s] + V(move.X, math.max(move.Y, rise), move.Z)
		local shin = reach(j, at, "Hip" .. s, "Knee" .. s, "Ankle" .. s, pelvis, foot, V(sx * 0.3, 0.45, -1))
		set(j, "Ankle" .. s, shin:Inverse() * turn(o["F" .. s .. "r"]))
	end

	local carry = CF():Lerp(chest, o.k)
	local arm = chest.Rotation
	local aim = turn(o.A) * UNREST -- the gun's turn away from how it was modelled
	local wrist = carry * (at.Grip + o.G) + aim * (at.WristR - at.Grip)
	local right, real = reach(j, at, "ShoulderR", "ElbowR", "WristR", chest, wrist, arm * V(1, -0.5, 0.5))
	set(j, "WristR", right:Inverse() * aim)

	-- The left hand goes to where the gun really is, not where it was asked to be.
	local held = CF(real) * aim * CF(-at.WristR)
	local off = chest * CF(at.WristL + o.L) * turn(o.Lw)
	local palm = off:Lerp(held * CF(at.WristL), o.s)
	local left = reach(j, at, "ShoulderL", "ElbowL", "WristL", chest, palm.Position, arm * V(-1, -0.6, 0.3))
	set(j, "WristL", left:Inverse() * palm.Rotation)

	if o.g > 0 then
		local grip = held * CF(at.Grip)
		local loose = CF(at.Grip + o.Q) * turn(o.Qr) * UNREST
		j.Grip.C0 = CF(j.Grip:GetAttribute("RestC0").Position) * (grip:Inverse() * grip:Lerp(loose, o.g))
	else
		set(j, "Grip", CF())
	end
end

local ZERO = V(0, 0, 0)
local function make(t, from)
	local o = {}
	for _, f in ipairs(VECTORS) do
		o[f] = t[f] or (from and from[f]) or ZERO
	end
	for _, f in ipairs(NUMBERS) do
		o[f] = t[f] or (from and from[f]) or 0
	end
	return o
end
local function mix(a, b, u)
	local o = {}
	for _, f in ipairs(VECTORS) do
		o[f] = a[f]:Lerp(b[f], u)
	end
	for _, f in ipairs(NUMBERS) do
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

-- Chest out, feet planted wide, gun across him.
local STANCE = make({
	p = V(0, -0.12, 0), pr = V(-2, 5, 0), w = V(-3, 3, 0), h = V(4, -8, 0),
	A = ACROSS, FL = V(-0.18, 0, -0.14), FR = V(0.18, 0, 0.14), FLr = V(0, 12, 0), FRr = V(0, -12, 0), k = 0.85, s = 1,
})
W.Stance = STANCE

--[[ A ten second loop: breathes, looks about, props the gun on his shoulder to
     thump his chest twice, then cracks his neck each way. ]]
function W.Idle(j, t)
	local o = make({}, STANCE)
	local breath, sway = math.sin(t * 2.1), math.sin(t * 0.63)
	o.p += V(sway * 0.07, breath * 0.03, 0)
	o.pr += V(0, sway * 2, -sway)
	o.w += V(breath * 2.2, 0, sway)
	o.h += V(-breath * 1.6, 0, sway)
	o.G += V(0, breath * 0.03, 0)
	o.A += V(breath * 1.5, sway * 2, 0)
	o.c += V(breath * 1.5, 0, sway * 2)
	o.r += V(0, math.sin(t * 1.7) * 7 - 8, math.sin(t * 2.6) * 6 - 6)
	local c = t % 10
	local look = hold(c, 0.7, 0.9, 1.7, 1.95) - hold(c, 1.95, 2.2, 3.0, 3.3)
	o.h += V(-math.abs(look) * 3, look * 30, look * 4)
	o.w += V(0, look * 9, 0)
	o.r += V(0, look * -14, 0)

	local up = hold(c, 3.7, 4.15, 5.75, 6.25)
	local windA, windB = hold(c, 4.2, 4.45, 4.46, 4.58), hold(c, 4.72, 4.95, 4.96, 5.08)
	local hit = bump(c, 4.55, 4.8) + bump(c, 5.05, 5.35)
	o.G += V(0.8, 0.42, 0.05) * up
	o.A = o.A:Lerp(V(66, -30, -8), up)
	o.s = 1 - hold(c, 3.75, 4.0, 5.8, 6.2)
	o.L = V(0.05, 0.58, 0.26) * up + V(-0.75, 0.15, -0.75) * (windA + windB)
	o.Lw = V(34, -28, 0) * up
	o.w += V(8, 8, 0) * up + V(-7, 0, 0) * hit
	o.h += V(6, -4, 0) * up + V(9, 0, 0) * hit
	o.p += V(0, 0.04 * up - 0.07 * hit, 0)
	o.eL += V(0, 10 * hit, -12 * hit)
	o.eR += V(0, -10 * hit, 12 * hit)
	o.r += V(0, 0, 20 * hit)

	local crack = hold(c, 7.0, 7.3, 7.6, 7.9) - hold(c, 7.95, 8.2, 8.5, 8.9)
	local snap = bump(c, 7.3, 7.42) - bump(c, 8.2, 8.32)
	o.h += V(-4 * math.abs(crack), crack * -6, crack * 20 + snap * 7)
	o.w += V(0, 0, crack * -4)
	o.eL += V(0, 0, -5 * breath - 14 * (bump(c, 1.1, 1.3) + bump(c, 9.2, 9.4)))
	o.eR += V(0, 0, 5 * breath + 14 * (bump(c, 2.3, 2.5) + bump(c, 9.25, 9.45)))
	W.Apply(j, o)
end

--[[ A heavy, stomping run: shoulders roll, the gun pumps across his chest, and
     the headband tails stream out behind. ]]
local STEPS, PLANTED, REACH = 2.3, 0.35, 0.8
local function stride(ph)
	ph %= 1
	if ph < PLANTED then
		local u = ph / PLANTED
		return V(0, 0, -REACH + 2 * REACH * u), V(16 * (1 - math.min(1, u * 5)) - math.max(0, u - 0.6) * 85, 0, 0)
	end
	local u = (ph - PLANTED) / (1 - PLANTED)
	return V(0, math.sin(u * math.pi) * 0.68, REACH - 2 * REACH * smooth(u)),
		V(-34 * (1 - math.min(1, u * 1.5)) - 24 * bump(u, 0, 0.75) + 16 * smooth(math.clamp((u - 0.6) / 0.4, 0, 1)), 0, 0)
end
function W.Walk(j, t)
	local ph = t * STEPS
	local a = ph * math.pi * 2
	local fl, flr = stride(ph)
	local fr, frr = stride(ph + 0.5)
	local swing = math.cos(a - 0.3)
	local down = math.cos((a - PLANTED * math.pi) * 2) -- 1 with a foot flat underneath him
	local late = math.cos((a - PLANTED * math.pi) * 2 - 1.2)
	W.Apply(j, make({
		p = V(-0.1 * math.sin(a), -0.2 - 0.11 * down, 0), pr = V(-13, swing * 13, math.sin(a) * 6),
		w = V(-7 + down * 3, swing * -22, math.sin(a) * -7), h = V(17 - late * 4, swing * 9, math.sin(a) * -1),
		G = V(-0.02 + swing * 0.08, 0.2 + late * 0.1, -0.1), A = V(16 + late * 7, 60 - swing * 10, swing * 6),
		FL = fl + V(0.08, 0, 0), FR = fr + V(-0.08, 0, 0), FLr = flr, FRr = frr,
		eL = V(0, 26 + late * 5, -late * 11), eR = V(0, -26 - late * 5, late * 11),
		r = V(0, -58 + math.sin(t * 17) * 9, -8 + math.sin(t * 23) * 9), c = V(22 + late * 14, 0, swing * 6), k = 0.85, s = 1,
	}))
end

--[[ Swings the gun up to his shoulder, plants a foot and empties a burst, fought
     back harder by each round, then drops the muzzle and shakes it off. The first
     round leaves at AttackImpactPhase, and one more every ShotGap after that. ]]
W.AttackDuration, W.FirstShot, W.Shots, W.ShotGap = 2, 0.6, 6, 0.11
W.AttackImpactPhase = W.FirstShot / W.AttackDuration
local AIMED = make({
	p = V(0, -0.3, -0.1), pr = V(-6, -26, 0), w = V(-7, -15, 0), h = V(10, 38, 5),
	G = V(-0.5, 0.5, 0.3), A = V(0, 0, 0), FL = V(-0.12, 0, -0.62), FR = V(0.24, 0, 0.5), FLr = V(0, 2, 0), FRr = V(0, -38, 0),
	eL = V(0, 14, 5), eR = V(0, -14, -5), r = V(0, -20, -6), c = V(4, 0, 0), k = 0, s = 1,
}, STANCE)
local function aimed(t)
	return make(t, AIMED)
end
local BURST = {
	{ 0, STANCE, "s" },
	{ 0.24, aimed({ -- drops his weight and winds away from it
		p = V(0.05, -0.36, 0.14), pr = V(-4, 8, 0), w = V(-12, 12, -3), h = V(13, -14, 0), G = V(-0.12, 0.06, 0.2), A = V(-17, 54, 0),
		FL = V(-0.16, 0.3, -0.36), FLr = V(12, 6, 0), FR = V(0.2, 0, 0.3), FRr = V(0, -22, 0), eL = V(0, -4, -10), eR = V(0, 4, 10), k = 0.6, r = V(0, 12, 10) }), "s" },
	{ 0.42, aimed({ -- stamps, and the gun snaps in
		p = V(0, -0.4, -0.2), G = V(-0.52, 0.56, 0.22), A = V(5, -3, 0), r = V(0, -40, 14), eL = V(0, -10, 12), eR = V(0, 10, -12), c = V(20, 0, 0) }), "o" },
	{ 0.6, AIMED, "s" },
	{ 1.2, aimed({ -- leaning into it by the end
		p = V(0.02, -0.34, 0.06), pr = V(-2, -23, 0), w = V(-2, -12, 0), h = V(4, 33, 6), G = V(-0.46, 0.6, 0.38), A = V(5, 1, 0) }), "l" },
	{ 1.38, aimed({ -- the gun swings up, light and empty
		p = V(0.03, -0.16, 0.16), pr = V(4, -14, 0), w = V(5, -8, 0), h = V(-2, 20, -4), G = V(-0.3, 0.62, 0.36), A = V(34, 14, 6),
		eL = V(0, 0, -12), eR = V(0, 0, 12), r = V(0, 8, 16) }), "o" },
	{ 1.66, aimed({ -- and drops back across him
		p = V(0.02, -0.26, 0.06), pr = V(-5, 2, 0), w = V(-7, 4, 0), h = V(9, -6, 0), G = V(0, -0.1, 0), A = V(-20, 58, 0),
		FL = V(-0.18, 0.14, -0.36), FR = V(0.2, 0, 0.3), FRr = V(0, -22, 0), k = 0.6, r = V(0, -6, -14) }), "s" },
	{ 2, STANCE, "s" },
}
function W.Attack(j, u)
	local t = u * W.AttackDuration
	local o = play(BURST, t)
	local kick, side = 0, 0
	for i = 0, W.Shots - 1 do
		local since = t - W.FirstShot - i * W.ShotGap
		if since >= 0 then
			local e = math.min(1, since / 0.016) * math.exp(-since * 24)
			kick += e
			side += e * (if i % 2 == 0 then 1 else -1)
		end
	end
	o.G += V(side * 0.03, kick * 0.05, kick * 0.24)
	o.A += V(kick * 6.5, side * 2.6, side * 5)
	o.w += V(kick * 4, side * 2, 0)
	o.p += V(0, -kick * 0.03, kick * 0.07)
	o.h += V(-kick * 3, 0, side * 3)
	o.eL += V(0, kick * 7, -kick * 9)
	o.eR += V(0, -kick * 7, kick * 9)
	o.r += V(0, 0, side * 14)
	o.c += V(kick * 10, 0, 0)
	W.Apply(j, o)
end

-- Takes it in the gut: folds over the gun, one arm thrown off it, then shoves back up.
local HURT = {
	{ 0, STANCE, "s" },
	{ 0.2, make({
		p = V(0.04, -0.28, 0.42), pr = V(-14, -12, -4), w = V(-26, -20, -6), h = V(-6, -14, -14), G = V(0.1, 0.75, 0.05), A = V(-26, 44, 14),
		L = V(-0.85, 0.75, -0.15), Lw = V(40, 30, 0), FR = V(0.2, 0, 0.5), FL = V(-0.16, 0.2, 0), FLr = V(14, 10, 0),
		eL = V(0, -24, 24), eR = V(0, 24, -24), c = V(26, 0, 0), r = V(0, 38, 22), k = 0.85, s = 0 }, STANCE), "o" },
	{ 0.5, make({
		p = V(0.02, -0.42, 0.3), pr = V(-10, 2, 0), w = V(-14, -2, 0), h = V(-10, 0, 8), G = V(0.04, 0.35, 0), A = V(-20, 58, 4),
		L = V(-0.3, 0.2, -0.2), FR = V(0.2, 0, 0.42), FL = V(-0.18, 0, 0.04), eL = V(0, 18, -12), eR = V(0, -18, 12), r = V(0, -20, -16), k = 0.85, s = 0.6 }, STANCE), "s" },
	{ 0.76, make({
		p = V(0, -0.06, 0.08), pr = V(3, 6, 0), w = V(6, 4, 0), h = V(0, -8, -5), G = V(0, 0.1, 0), A = V(0, 62, 0), FR = V(0.18, 0.08, 0.26), r = V(0, 4, 12) }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
function W.Flinch(j, u)
	W.Apply(j, play(HURT, u))
end

--[[ Death. The gun runs away with him, dragging him back on his heels, until his
     legs go. He sits down hard against his own bedroll, the gun clatters beside
     him, and his chin drops onto his chest. The final pose holds. ]]
W.DeathDuration = 2.2
local SLUMP = make({
	p = V(0, -1.43, 1.0), pr = V(40, 6, 0), w = V(22, 0, 3), h = V(-44, -8, 13),
	G = V(0.75, -0.55, 0.95), A = V(-30, -20, 60), L = V(-1.0, -0.5, 0.75), Lw = V(-30, 40, 0),
	FL = V(-0.42, 0, -0.5), FR = V(0.4, 0, -0.42), FLr = V(74, 24, 0), FRr = V(70, -30, 0),
	eL = V(0, 6, 34), eR = V(0, -6, -34), r = V(0, -14, -52), c = V(38, 0, 0), k = 1, s = 0, g = 1, Q = V(1.5, -1.7, -0.5), Qr = V(0, 24, 90),
}, STANCE)
local function slump(t)
	return make(t, SLUMP)
end
local WILD = make({
	p = V(0.02, -0.2, 0.4), pr = V(10, -18, 2), w = V(14, -10, 4), h = V(-14, 18, 10), G = V(-0.3, 0.6, 0.2), A = V(38, 6, 8), L = V(-0.7, 0.9, 0),
	FL = V(-0.2, 0, 0.1), FR = V(0.24, 0.14, 0.75), FRr = V(-20, -20, 0), eL = V(0, -22, -20), eR = V(0, 22, 20), c = V(26, 0, 0), r = V(0, 30, 20),
	k = 0, s = 1, Q = V(0.2, 0.9, 0), Qr = V(70, 10, 0),
}, STANCE)
local DEATH = {
	{ 0, make({ Q = V(0, 0, 0), Qr = ACROSS }, STANCE), "s" },
	{ 0.08, make({ p = V(0.03, -0.26, 0.22), w = V(-18, -12, -6), h = V(-16, 8, 10), G = V(-0.1, 0.1, 0.1), A = V(4, 30, 0), Q = V(0, 0, 0), Qr = ACROSS }, WILD), "o" },
	{ 0.24, WILD, "s" },
	{ 0.36, make({ -- over backwards, and it tears out of his hands
		p = V(0.04, -0.34, 0.8), pr = V(20, -4, 4), w = V(18, -4, 6), h = V(-22, 8, 14), G = V(0.1, 1.0, 0.25), A = V(74, 0, 10), L = V(-0.95, 1.2, 0),
		FL = V(-0.24, 0.3, -0.1), FLr = V(30, 10, 0), FR = V(0.3, 0, 0.72), FRr = V(6, -20, 0), s = 0, g = 0, Q = V(0.5, 1.6, 0.3), Qr = V(80, 0, 20) }, WILD), "l" },
	{ 0.52, slump({ -- sits down hard
		p = V(0, -1.43, 1.0), pr = V(30, 6, 0), w = V(4, 0, 2), h = V(-34, -4, 4), G = V(0.6, 0.55, 0.2), L = V(-1.0, 0.8, 0.1),
		FL = V(-0.4, 0.35, -0.5), FR = V(0.4, 0.2, -0.42), eL = V(0, -10, -34), eR = V(0, 10, 34), r = V(0, 20, 50), c = V(70, 0, 0), Q = V(1.2, 0.2, -0.1), Qr = V(18, -190, 62) }), "i" },
	{ 0.6, slump({ -- bounces back into the bedroll, and the gun lands
		p = V(0, -1.3, 1.04), pr = V(36, 6, 0), w = V(18, 0, 2), h = V(6, 0, -4), G = V(0.7, 0.2, 0.4), L = V(-1.0, 0.4, 0.3),
		FL = V(-0.42, 0.1, -0.5), FR = V(0.4, 0.05, -0.42), eL = V(0, 6, 20), eR = V(0, -6, -20), r = V(0, 0, 10), Q = V(1.5, -1.7, -0.5), Qr = V(0, -330, 90) }), "o" },
	{ 0.68, slump({ h = V(-4, -2, -6), Q = V(1.5, -1.4, -0.5), Qr = V(4, -342, 82), eL = V(0, 0, 26), eR = V(0, 0, -26) }), "s" },
	{ 0.75, slump({ h = V(2, -2, -8), Qr = V(0, -336, 90) }), "s" },
	{ 0.86, slump({ h = V(-48, -8, 14), eL = V(0, 0, 44), eR = V(0, 0, -44), Qr = V(0, -336, 90) }), "i" }, -- his chin drops
	{ 0.92, slump({ h = V(-41, -8, 12), Qr = V(0, -336, 90) }), "s" },
	{ 1, slump({ Qr = V(0, -336, 90) }), "s" },
}
function W.Death(j, u)
	u = math.min(u, 1)
	local o = play(DEATH, u)
	local shudder = math.sin(u * 330) * hold(u, 0.05, 0.09, 0.3, 0.35)
	o.A += V(shudder * 4, shudder * 3, 0)
	o.G += V(0, 0, shudder * 0.05)
	o.w += V(shudder * 2.5, 0, 0)
	W.Apply(j, o)
end

return W
