--!nonstrict
--[[
	GunGoblinMoves — idle, run, shoot, hit reaction and death for the gun goblin.

	A pose is a set of offsets from how he was modelled: where the pelvis, feet,
	left hand and gun GO, in studs and degrees. Apply solves the elbows and knees
	to reach. The gun is aimed directly and the right hand follows it, so it always
	points where the pose says.

	Everything is rebuilt from RestC0 on every call, so nothing can drift. If a
	joint is missing Apply does nothing.
]]
local V, CF = Vector3.new, CFrame.new
local G = {}

local NEEDED = {
	"Pelvis", "Waist", "Head", "EarL", "EarR", "Cloth", "Grip",
	"ShoulderL", "ElbowL", "WristL", "ShoulderR", "ElbowR", "WristR",
	"HipL", "KneeL", "AnkleL", "HipR", "KneeR", "AnkleR",
}

local function turn(v) -- pitch, yaw, roll in degrees; yaw outermost
	return CFrame.Angles(0, math.rad(v.Y), 0) * CFrame.Angles(math.rad(v.X), 0, 0) * CFrame.Angles(0, 0, math.rad(v.Z))
end

local function between(a, b)
	a, b = a.Unit, b.Unit
	local d = a:Dot(b)
	if d > 0.99999 then
		return CF()
	elseif d < -0.9999 then
		return CFrame.fromAxisAngle(math.abs(a.Y) < 0.9 and a:Cross(V(0, 1, 0)).Unit or V(1, 0, 0), math.pi)
	end
	return CFrame.fromAxisAngle(a:Cross(b).Unit, math.acos(math.clamp(d, -1, 1)))
end

-- Where every joint sits at rest, measured from the middle of the root.
local cache = setmetatable({}, { __mode = "k" })
local function restOf(j, needed)
	needed = needed or NEEDED
	local known = cache[j]
	if known then
		return known
	end
	for _, name in ipairs(needed) do
		if not j[name] then
			return nil
		end
	end
	local at, offset = {}, {}
	local function find(name)
		if at[name] then
			return at[name]
		end
		local m = j[name]
		local parent = V(0, 0, 0)
		for other, o in pairs(j) do
			if o.Part1 == m.Part0 then
				find(other)
				parent = offset[other]
			end
		end
		at[name] = parent + m:GetAttribute("RestC0").Position
		offset[name] = at[name] - m.C1.Position
		return at[name]
	end
	for _, name in ipairs(needed) do
		find(name)
	end
	cache[j] = at
	return at
end

local function set(j, name, rotation)
	j[name].C0 = CF(j[name]:GetAttribute("RestC0").Position) * rotation
end

--[[ Two bones reaching for a point. Returns the lower bone's turn and its tip. ]]
local function reach(j, at, upper, lower, tip, parent, target, pole)
	local v1, v2 = at[lower] - at[upper], at[tip] - at[lower]
	local la, lb = v1.Magnitude, v2.Magnitude
	local from = parent * at[upper]
	local gap = target - from
	local len = math.clamp(gap.Magnitude, math.abs(la - lb) + 0.05, (la + lb) * 0.995)
	local dir = if gap.Magnitude > 1e-4 then gap.Unit else V(0, -1, 0)
	local x = (la * la - lb * lb + len * len) / (2 * len)
	local side = pole - dir * pole:Dot(dir)
	side = if side.Magnitude > 1e-4 then side.Unit else V(0, 0, -1)
	local mid = from + dir * x + side * math.sqrt(math.max(0, la * la - x * x))
	local finish = from + dir * len
	local turnParent = parent.Rotation
	local q1 = between(v1, turnParent:Inverse() * (mid - from))
	local w1 = turnParent * q1
	local q2 = between(v2, w1:Inverse() * (finish - mid))
	set(j, upper, q1)
	set(j, lower, q2)
	return w1 * q2, finish
end

-- MageMoves uses the same limb solver, and none of the poses.
G.Tools = { turn = turn, reach = reach, restOf = restOf, set = set }

--[[
	p, pr    pelvis move and turn        w, h     waist and head turn
	G, A     gun hand move, gun aim      L, Lw    left hand move, wrist turn
	FL, FR   feet moves                  FLr, FRr feet turns
	eL, eR   ears                        c        loincloth
	k        how much the hands ride the chest
	b        how much everything rides the pelvis, for when he leaves the ground
	g, Q, Qr how loose the gun is, and where a loose gun is
]]
-- The sole, seen from the ankle.
local SOLE, TOE, HEEL = 0.52, 0.98, 0.42
local VECTORS = { "p", "pr", "w", "h", "G", "A", "L", "Lw", "FL", "FR", "FLr", "FRr", "eL", "eR", "c", "Q", "Qr" }
local NUMBERS = { "k", "b", "g" }

function G.Apply(j, o)
	local at = restOf(j)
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
	-- The cloth hangs straight down unless a pose lifts it.
	hang(pelvis, "Cloth", turn(o.c))

	local ride = CF():Lerp(pelvis, o.b)
	for _, s in ipairs({ "L", "R" }) do
		local sx = if s == "L" then -1 else 1
		local move, tilt = o["F" .. s], math.rad(o["F" .. s .. "r"].X)
		-- A tilted foot stands on its toes or heel, so the ankle has to rise.
		local rise = SOLE * math.cos(tilt) + (if tilt < 0 then TOE else HEEL) * math.abs(math.sin(tilt)) - SOLE
		move = V(move.X, math.max(move.Y, rise * (1 - o.b)), move.Z)
		local foot = ride * (at["Ankle" .. s] + move)
		local shin = reach(j, at, "Hip" .. s, "Knee" .. s, "Ankle" .. s, pelvis, foot, ride.Rotation * V(sx * 0.3, 0, -1))
		set(j, "Ankle" .. s, shin:Inverse() * ride.Rotation * turn(o["F" .. s .. "r"]))
	end

	local carry = ride:Lerp(chest, o.k)
	local arm = chest.Rotation
	local left = reach(j, at, "ShoulderL", "ElbowL", "WristL", chest, carry * (at.WristL + o.L), arm * V(-0.8, -0.35, 0.7))
	set(j, "WristL", turn(o.Lw))
	local _ = left

	local aim = ride.Rotation * turn(o.A)
	local grip = carry * (at.Grip + o.G)
	local wrist = grip + aim * (at.WristR - at.Grip)
	local right, real = reach(j, at, "ShoulderR", "ElbowR", "WristR", chest, wrist, arm * V(0.8, -0.35, 0.7))
	set(j, "WristR", right:Inverse() * aim)
	if o.g > 0 then
		local held = CF(real) * aim * CF(at.Grip - at.WristR)
		local loose = CF(at.Grip + o.Q) * turn(o.Qr)
		set(j, "Grip", CF())
		j.Grip.C0 = CF(j.Grip:GetAttribute("RestC0").Position) * (held:Inverse() * held:Lerp(loose, o.g))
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

-- Feet wide, knees soft, gun low and swung out to his right.
local STANCE = make({
	p = V(0.03, -0.13, 0.03), pr = V(-4, -8, 0), w = V(-5, -4, 0), h = V(8, 11, 0),
	G = V(0.06, -0.02, -0.12), A = V(-9, -14, 0), L = V(-0.12, 0.05, -0.1), Lw = V(8, 0, 0),
	FL = V(-0.14, 0, -0.2), FR = V(0.14, 0, 0.16), FLr = V(0, 8, 0), FRr = V(0, -14, 0), k = 0.7,
})
G.Stance = STANCE

function G.Idle(j, t)
	local o = make({}, STANCE)
	local breath, sway = math.sin(t * 2.3), math.sin(t * 0.8)
	o.p += V(sway * 0.09, breath * 0.022, 0)
	o.pr += V(0, sway * 3, sway * -1.5)
	o.w += V(breath * 1.8, sway * -2, sway * 1.5)
	o.h += V(-breath * 1.4, 0, sway * 2)
	o.L += V(0, breath * 0.035, 0)
	o.G += V(0, breath * 0.03, 0)
	o.A += V(breath * 1.6, sway * 3, 0)
	o.c += V(breath * 1.5 - 1.5, 0, sway * 2)
	-- quick glances
	local c = t % 8
	local look = hold(c, 0.6, 0.76, 1.5, 1.68) - hold(c, 1.7, 1.88, 2.7, 2.95)
	o.h += V(math.abs(look) * -2, look * 27, look * 6)
	o.w += V(0, look * 6, 0)
	-- hoists the gun, gives it a rattle, grins and drops it back
	local up = hold(c, 3.9, 4.35, 5.7, 6.2)
	local rattle = math.sin(t * 34) * hold(c, 4.5, 4.6, 5.1, 5.25)
	o.G += V(-0.12, 0.42, -0.3) * up + V(0, rattle * 0.045, 0)
	o.A += V(38, 26, 0) * up + V(rattle * 3.5, 0, rattle * 5)
	o.h += V(-2, -26, -9) * up + V(rattle * 2, 0, 0)
	o.w += V(4, -7, 0) * up
	o.p += V(0, 0.05 * up - 0.08 * bump(c, 5.95, 6.5), 0)
	o.L += V(-0.1, 0.1, 0.05) * up
	-- ears twitch on their own
	local flickL = bump(c, 1.0, 1.2) + bump(c, 1.22, 1.42) + bump(c, 7.0, 7.25)
	local flickR = bump(c, 3.1, 3.3) + bump(c, 3.32, 3.52) + bump(c, 7.1, 7.35)
	o.eL += V(0, flickL * 16, flickL * -12 + breath * -1.5 + rattle * 4)
	o.eR += V(0, flickR * -16, flickR * 12 + breath * 1.5 + rattle * 4)
	G.Apply(j, o)
end

-- A stubby, hard-working charge. Each foot is planted for part of the cycle, then thrown forward.
local STEPS, PLANTED, REACH = 2.45, 0.36, 0.66
local function stride(ph)
	ph %= 1
	if ph < PLANTED then
		local u = ph / PLANTED
		return V(0, 0, -REACH + 2 * REACH * u), V(-math.max(0, u - 0.55) * 70, 0, 0)
	end
	local u = (ph - PLANTED) / (1 - PLANTED)
	return V(0, math.sin(u * math.pi) * 0.52, REACH - 2 * REACH * smooth(u)),
		V(-32 * (1 - smooth(math.min(1, u * 1.6))) - 30 * bump(u, 0, 0.7) + 20 * bump(u, 0.6, 1.02), 0, 0)
end
function G.Walk(j, t)
	local ph = t * STEPS
	local a = ph * math.pi * 2
	local fl, flr = stride(ph)
	local fr, frr = stride(ph + 0.5)
	local swing = math.cos(a - 0.35)
	local bob = math.cos((a - PLANTED * math.pi) * 2) -- 1 at mid-plant
	local late = math.cos((a - PLANTED * math.pi) * 2 - 1.1)
	G.Apply(j, make({
		p = V(-0.07 * math.sin(a), -0.17 - 0.09 * bob, 0), pr = V(-11, swing * 12, math.sin(a) * 5),
		w = V(-9 + bob * 3, swing * -19, math.sin(a) * -4), h = V(17 - bob * 5, swing * 8, math.sin(a) * -4),
		G = V(-0.1, 0.12 + 0.07 * late, -0.32 - 0.1 * swing), A = V(4 + late * 7, 15 - swing * 6, math.sin(a) * 4),
		L = V(0.05, 0.26 + 0.14 * swing, -0.32 + swing * 0.62), Lw = V(20, 0, 0),
		FL = fl + V(0.1, 0, 0), FR = fr + V(-0.1, 0, 0), FLr = flr, FRr = frr,
		eL = V(0, 24 + late * 5, 7 - late * 13), eR = V(0, -24 - late * 5, -7 + late * 13),
		c = V(24 + late * 15, 0, swing * 5), k = 0.75,
	}))
end

--[[ Heaves the gun up, leans in while it shudders, and fires. The kick shoves
     him back a step. The shot leaves at AttackImpactPhase. ]]
G.AttackDuration, G.AttackImpactPhase = 1.25, 0.44
local BRACE = {
	FL = V(-0.18, 0, -0.42), FR = V(0.2, 0, 0.36), FLr = V(0, 4, 0), FRr = V(0, -26, 0), k = 0,
}
local function braced(t)
	for f, v in pairs(BRACE) do
		if t[f] == nil then
			t[f] = v
		end
	end
	return make(t, STANCE)
end
local AIM = braced({
	p = V(0, -0.24, -0.16), pr = V(-7, 12, 0), w = V(-8, 12, 0), h = V(12, -22, 7),
	G = V(-0.24, 0.2, -0.78), A = V(1, 0, 0), L = V(-0.3, 0.3, 0.12), Lw = V(-10, 0, -10),
	eL = V(0, 14, 6), eR = V(0, -14, -6), c = V(4, 0, 0),
})
local SHOOT = {
	{ 0, STANCE, "s" },
	{ 0.12, braced({ -- dip to get under the weight
		p = V(0.05, -0.32, 0.1), pr = V(-3, -16, 0), w = V(-10, -12, -4), h = V(12, 24, 0), G = V(0.08, -0.16, 0.05), A = V(-20, -8, 0),
		L = V(0.05, 0.12, -0.35), FL = V(-0.16, 0.14, -0.3), eL = V(0, 0, -10), eR = V(0, 0, 10) }), "s" },
	{ 0.3, AIM, "o" },
	{ 0.44, braced({ -- squeezes down behind it
		p = V(0, -0.3, -0.2), pr = V(-9, 13, 0), w = V(-10, 13, 0), h = V(14, -23, 9), G = V(-0.24, 0.18, -0.7), A = V(0, 0, 0),
		L = V(-0.36, 0.34, 0.2), Lw = V(-14, 0, -12), eL = V(0, 20, 9), eR = V(0, -20, -9), c = V(2, 0, 0) }), "s" },
	{ 0.49, braced({ -- the kick
		p = V(0.05, -0.12, 0.32), pr = V(12, -8, -3), w = V(16, -14, -4), h = V(-10, 18, -5), G = V(-0.05, 0.42, -0.1), A = V(44, -6, 6),
		L = V(-0.5, 0.75, -0.35), Lw = V(-25, 0, -20), FL = V(-0.18, 0.16, -0.36), FLr = V(20, 4, 0),
		eL = V(0, -26, -22), eR = V(0, 26, 22), c = V(38, 0, 0) }), "o" },
	{ 0.62, braced({
		p = V(0.04, -0.34, 0.3), pr = V(3, -8, 0), w = V(2, -8, 0), h = V(3, 14, 0), G = V(0.0, 0.2, -0.2), A = V(22, -8, 3),
		L = V(-0.35, 0.3, -0.35), FL = V(-0.18, 0, -0.16), eL = V(0, 14, 14), eR = V(0, -14, -14), c = V(-2, 0, 0) }), "s" },
	{ 0.8, braced({
		p = V(0.04, -0.2, 0.12), G = V(0.06, -0.12, -0.08), A = V(-16, -14, 0), FL = V(-0.16, 0, -0.18), FR = V(0.16, 0, 0.22), k = 0.5,
		eL = V(0, 0, -5), eR = V(0, 0, 5) }), "s" },
	{ 1, STANCE, "s" },
}
function G.Attack(j, u)
	local o = play(SHOOT, u)
	local shudder = math.sin(u * 190) * hold(u, 0.26, 0.4, 0.44, 0.445)
	o.A += V(shudder * 1.8, 0, shudder * 2.5)
	o.G += V(0, shudder * 0.025, 0)
	o.h += V(shudder * 1.2, 0, 0)
	G.Apply(j, o)
end

-- Smacked back on his heels: head whips round, gun flies up, ears fold, one stagger.
local HURT = {
	{ 0, STANCE, "s" },
	{ 0.2, make({
		p = V(-0.06, -0.06, 0.42), pr = V(17, 16, 6), w = V(20, 18, 8), h = V(-24, 24, 15),
		G = V(0.42, 0.62, 0.05), A = V(48, -34, -16), L = V(-0.5, 0.95, -0.55), Lw = V(-30, 0, -20),
		FL = V(-0.14, 0.34, -0.34), FLr = V(32, 8, 0), eL = V(0, -30, -30), eR = V(0, 30, 30), c = V(42, 0, 6), k = 0.2 }, STANCE), "o" },
	{ 0.52, make({
		p = V(0, -0.4, 0.4), pr = V(-5, 5, 2), w = V(-22, 5, 2), h = V(-8, -8, -8), G = V(0.16, -0.12, -0.08), A = V(-24, -24, 0),
		L = V(0, 0.2, -0.5), FL = V(-0.18, 0, 0.12), FR = V(0.18, 0, 0.42), eL = V(0, 16, 18), eR = V(0, -16, -18), c = V(-6, 0, 0), k = 0.4 }, STANCE), "s" },
	{ 0.76, make({ p = V(0.02, -0.2, 0.16), h = V(14, 4, 4), FL = V(-0.14, 0.12, -0.05), FR = V(0.14, 0, 0.26) }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
function G.Flinch(j, u)
	G.Apply(j, play(HURT, u))
end

--[[ Death. Blown off his feet, the gun goes spinning, he lands flat on his back,
     bounces, his legs flop down after him, and one foot gives a last twitch.
     The final pose holds. ]]
G.DeathDuration = 1.7
local FLAT = {
	p = V(0.05, -1.03, 1.15), pr = V(88, 6, 0), w = V(-2, 0, 0), h = V(4, 9, 8),
	G = V(0.5, 0.1, 0.42), A = V(-70, -30, 0), L = V(-0.45, 0.55, 0.4), Lw = V(0, 0, 0),
	FL = V(-0.3, 0.06, 0.3), FR = V(0.3, 0.05, 0.31), FLr = V(-6, 32, 0), FRr = V(-6, -36, 0),
	eL = V(0, -18, 10), eR = V(0, 14, -10), c = V(2, 0, 0), k = 0.6, b = 1, g = 1, Q = V(1.75, -1.4, 0.25), Qr = V(-2, -48, 90),
}
local function flat(t)
	return make(t, FLAT)
end
local DEATH = {
	{ 0, make({ Q = V(0.1, 0, 0) }, STANCE), "s" },
	{ 0.09, make({ -- the hit
		p = V(-0.04, 0.02, 0.4), pr = V(18, 14, 4), w = V(26, 14, 6), h = V(-26, 14, 12), G = V(0.4, 0.7, 0), A = V(55, -30, -10),
		L = V(-0.5, 0.95, -0.7), FL = V(-0.14, 0.4, -0.5), FLr = V(35, 0, 0), eL = V(0, -34, -28), eR = V(0, 34, 28), c = V(45, 0, 0),
		k = 0.2, b = 0, g = 0, Q = V(0.5, 0.9, -0.2), Qr = V(60, -30, -10) }, STANCE), "o" },
	{ 0.24, make({ -- in the air
		p = V(0, 0.25, 0.9), pr = V(56, 10, 4), w = V(10, 4, 0), h = V(18, 6, 0), G = V(0.45, 0.8, -0.3), A = V(20, -30, 0),
		L = V(-0.5, 0.9, -0.6), FL = V(-0.2, 0.42, -0.45), FR = V(0.2, 0.2, -0.3), FLr = V(20, 0, 0), FRr = V(10, 0, 0),
		eL = V(0, -30, 10), eR = V(0, 30, -10), c = V(30, 0, 0), k = 0.6, b = 1, g = 1, Q = V(1.0, 1.35, -0.3), Qr = V(200, -40, 40) }, STANCE), "l" },
	{ 0.4, flat({ -- flat on his back, legs still up
		p = V(0.05, -1.03, 1.15), pr = V(90, 6, 0), h = V(2, 6, 0), G = V(0.5, 0.35, -0.1), L = V(-0.45, 0.8, -0.2),
		FL = V(-0.2, 0.5, -0.62), FR = V(0.2, 0.3, -0.5), eL = V(0, -26, -14), eR = V(0, 26, 14), c = V(46, 0, 0), Q = V(1.5, 0.1, 0), Qr = V(330, -46, 80) }), "i" },
	{ 0.48, flat({ -- bounce
		p = V(0.05, -0.8, 1.2), pr = V(84, 6, 2), h = V(14, 14, 4), G = V(0.5, 0.4, -0.2), L = V(-0.45, 0.85, -0.3),
		FL = V(-0.2, 0.42, -0.5), FR = V(0.24, 0.34, -0.3), c = V(20, 0, 0), Q = V(1.75, -1.4, 0.25), Qr = V(358, -48, 90) }), "o" },
	{ 0.57, flat({
		p = V(0.05, -1.03, 1.17), h = V(3, 8, 6), FL = V(-0.26, 0.12, 0.22), FR = V(0.26, 0.2, 0.02), c = V(4, 0, 0),
		Q = V(1.7, -1.18, 0.2), Qr = V(364, -50, 84) }), "i" },
	{ 0.66, flat({ FL = V(-0.3, 0.12, 0.3), Qr = V(358, -48, 90) }), "s" },
	{ 1, flat({ Qr = V(358, -48, 90) }), "s" },
}
function G.Death(j, u)
	local o = play(DEATH, math.min(u, 1))
	local twitch = math.sin(u * 110) * bump(u, 0.78, 0.92)
	o.FR += V(0, 0, -0.1 * bump(u, 0.78, 0.92) + twitch * 0.03)
	o.FRr += V(twitch * 14, 0, 0)
	o.eL += V(0, twitch * 5, 0)
	G.Apply(j, o)
end


--[[ Thrown by a catapult. Two somersaults with everything flailing, opening out
     just before he lands on his feet. `u` is how far through the flight he is. ]]
local BALL = make({
	p = V(0, 0.2, 0), w = V(-18, 0, 0), h = V(-8, 0, 0), G = V(0.3, 0.5, 0.1), A = V(30, -20, 0), L = V(-0.5, 0.9, -0.2), Lw = V(40, 0, 0),
	FL = V(-0.1, 0.62, -0.3), FR = V(0.1, 0.5, -0.1), FLr = V(20, 0, 0), FRr = V(-20, 0, 0), k = 1, b = 1,
}, STANCE)
local REACHING = make({
	p = V(0, 0.1, 0), pr = V(10, -8, 0), w = V(6, -4, 0), h = V(-14, 10, 0), G = V(0.5, 0.75, -0.1), A = V(24, -30, 0), L = V(-0.65, 0.95, -0.2), Lw = V(20, 0, -30),
	FL = V(-0.2, 0.1, -0.35), FR = V(0.2, 0.05, 0), FLr = V(16, 8, 0), FRr = V(10, -14, 0), eL = V(0, -10, 34), eR = V(0, 10, -34), c = V(50, 0, 0), k = 1, b = 1,
}, STANCE)
function G.Fly(j, u)
	u = math.clamp(u, 0, 1)
	local o = mix(BALL, REACHING, smooth(math.clamp((u - 0.78) / 0.2, 0, 1)))
	local loose = 1 - math.clamp((u - 0.7) / 0.2, 0, 1)
	local kick = u * 46
	o.pr += V(-720 * smooth(math.clamp(u / 0.9, 0, 1)), 0, math.sin(u * 9) * 10 * loose)
	o.FL += V(0, 0, math.sin(kick) * 0.38 * loose)
	o.FR += V(0, 0, -math.sin(kick) * 0.38 * loose)
	o.L += V(0, math.sin(kick * 1.2) * 0.4, math.cos(kick * 1.2) * 0.35) * loose
	o.G += V(0, math.cos(kick * 0.9) * 0.25, 0) * loose
	o.eL += V(0, math.sin(kick * 1.3) * 20 * loose, 0)
	o.eR += V(0, -math.sin(kick * 1.3) * 20 * loose, 0)
	o.c += V(math.sin(kick) * 30 * loose, 0, 0)
	G.Apply(j, o)
end

-- Down on one hand, shakes the stars out of his head, and up with the gun ready.
G.LandSeconds = 0.95
local LANDED = {
	{ 0, make({ b = 0, k = 0.7, FL = V(-0.2, 0, -0.35), FR = V(0.2, 0, 0.1) }, REACHING), "s" },
	{ 0.13, make({
		p = V(0, -0.82, -0.1), pr = V(-30, -6, 0), w = V(-34, 0, 0), h = V(28, 0, 6), G = V(0.5, 0.3, 0.3), A = V(20, -50, 0), L = V(-0.1, -0.7, -0.95), Lw = V(60, 0, 0),
		FL = V(-0.3, 0, -0.35), FR = V(0.3, 0, 0.45), FLr = V(0, 14, 0), FRr = V(-24, -16, 0), eL = V(0, 0, -36), eR = V(0, 0, 36), c = V(-10, 0, 0) }, STANCE), "o" },
	{ 0.36, make({
		p = V(0, -0.7, -0.08), pr = V(-24, -6, 0), w = V(-26, 0, 0), h = V(16, 0, -4), G = V(0.45, 0.2, 0.25), A = V(10, -44, 0), L = V(-0.1, -0.5, -0.85), Lw = V(60, 0, 0),
		FL = V(-0.3, 0, -0.35), FR = V(0.3, 0, 0.45), FLr = V(0, 14, 0), FRr = V(-24, -16, 0), eL = V(0, 0, 14), eR = V(0, 0, -14) }, STANCE), "s" },
	{ 0.75, make({ p = V(0, -0.02, 0), pr = V(0, -8, 0), w = V(2, -4, 0), h = V(2, 10, 0), G = V(0, 0.2, 0), A = V(8, -16, 0) }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
function G.Land(j, u)
	local o = play(LANDED, math.min(u, 1))
	local dizzy = bump(u, 0.26, 0.72)
	o.h += V(0, math.sin(u * 48) * 22 * dizzy, 0)
	o.eL += V(0, math.sin(u * 48 - 0.8) * 22 * dizzy, 0)
	o.eR += V(0, math.sin(u * 48 - 0.8) * 22 * dizzy, 0)
	G.Apply(j, o)
end

return G
