--!nonstrict
--[[
	KingMoves — every move of the goblin king: idle, walk, rifle, grenades, slam,
	roar, hit reaction and death.

	A pose says where things GO, in degrees and in the units he was modelled in,
	which are SCALE times smaller than studs. Each arm carries its own gun and is
	aimed on its own. The belly, cape and crown are loose and follow a beat late.

	Everything is rebuilt from RestC0 on every call, so nothing can drift. The limb
	solver is the goblin's. None of the poses are.
]]
local Tools = require(script.Parent.GunGoblinMoves).Tools
local turn, reach, restOf, set = Tools.turn, Tools.reach, Tools.restOf, Tools.set
local V, CF = Vector3.new, CFrame.new
local K = {}

local SCALE = 2.05
local NEEDED = {
	"Pelvis", "Waist", "Belly", "Head", "EarL", "EarR", "Crown", "Cloth", "Cape1", "Cape2", "Drum",
	"ShoulderL", "ElbowL", "WristL", "GripL", "ShoulderR", "ElbowR", "WristR", "GripR",
	"HipL", "KneeL", "AnkleL", "HipR", "KneeR", "AnkleR",
}
-- The sole, seen from the ankle.
local SOLE, TOE, HEEL = 0.5, 1.28, 0.54
-- The ground, seen from the root. Guns and cape are kept above it.
local FLOOR = -4.9
-- The end of each gun and its lowest corners, seen from the hand.
local TIPS = { R = V(0, 0.08, -3.36) * SCALE, L = V(0, -0.06, -2.7) * SCALE }
local CORNERS = {
	R = { V(0, -1.02, -0.68) * SCALE, V(0, -0.98, -1.32) * SCALE, V(0, -0.05, 1.24) * SCALE },
	L = { V(0, -0.7, 0.4) * SCALE, V(0, 0.04, 1.14) * SCALE, V(0, -0.12, -1.3) * SCALE },
}
local CAPE = V(0, -1.6, 0.2) * SCALE

--[[
	p, pr      pelvis move and turn       w, h      waist and head turn
	GR, AR     rifle hand move, its aim   GL, AL    launcher hand move, its aim
	FL, FR     feet moves                 FLr, FRr  feet turns
	bp, br     belly move and turn        eL, eR    ears
	c, c1, c2  loincloth, upper and lower cape
	cp, cr     crown move and turn
	k          how much the guns ride the chest
	b          how much everything rides the pelvis, for when he leaves the ground
	d          how far the grenade drum has spun
	g          how loose the guns are. QR, QRr, QL, QLr: where loose guns are
	gc         how loose the crown is. QC, QCr: where it is
]]
local VECTORS = {
	"p", "pr", "w", "h", "GR", "AR", "GL", "AL", "FL", "FR", "FLr", "FRr", "bp", "br", "eL", "eR",
	"c", "c1", "c2", "cp", "cr", "QR", "QRr", "QL", "QLr", "QC", "QCr",
}
local NUMBERS = { "k", "b", "d", "g", "gc" }

function K.Apply(j, o)
	local at = restOf(j, NEEDED)
	if not at then
		return
	end
	local function hang(parent, name, rotation)
		set(j, name, rotation)
		return parent * CF(at[name]) * rotation * CF(-at[name])
	end
	-- Moves a joint as well as turning it. Returns the frame it ends up in.
	local function float(parent, name, move, rotation)
		j[name].C0 = CF(j[name]:GetAttribute("RestC0").Position + move * SCALE) * rotation
		return parent * CF(at[name] + move * SCALE) * rotation
	end
	-- Lets go of something: from the frame it is held in, towards a place on the ground.
	local function release(name, held, where, facing, amount)
		if amount > 0 then
			local loose = CF(at[name] + where * SCALE) * turn(facing)
			j[name].C0 *= held:Inverse() * held:Lerp(loose, amount)
		end
	end

	local pelvis = float(CF(), "Pelvis", o.p, turn(o.pr)) * CF(-at.Pelvis)
	local chest = hang(pelvis, "Waist", turn(o.w))
	float(chest, "Belly", o.bp, turn(o.br))
	local head = hang(chest, "Head", turn(o.h))
	hang(head, "EarL", turn(o.eL))
	hang(head, "EarR", turn(o.eR))
	release("Crown", float(head, "Crown", o.cp, turn(o.cr)), o.QC, o.QCr, o.gc)
	hang(pelvis, "Cloth", turn(o.c))
	-- The end of the cape drags along the ground rather than going into it.
	local upper = hang(chest, "Cape1", turn(o.c1))
	local fold = upper.Rotation * turn(o.c2)
	local hem, room = fold * CAPE, (upper * at.Cape2).Y - FLOOR
	local drag = math.acos(math.clamp(room / CAPE.Magnitude, -1, 1)) - math.atan2(hem.Z, -hem.Y)
	hang(upper, "Cape2", turn(o.c2) * CFrame.Angles(-math.max(drag, 0), 0, 0))

	local ride = CF():Lerp(pelvis, o.b)
	for _, s in ipairs({ "L", "R" }) do
		local sx = if s == "L" then -1 else 1
		local move, tilt = o["F" .. s], math.rad(o["F" .. s .. "r"].X)
		-- A tilted foot stands on its toes or heel, so the ankle has to rise.
		local rise = SOLE * math.cos(tilt) + (if tilt < 0 then TOE else HEEL) * math.abs(math.sin(tilt)) - SOLE
		move = V(move.X, math.max(move.Y, rise * (1 - o.b)), move.Z)
		local foot = ride * (at["Ankle" .. s] + move * SCALE)
		local shin = reach(j, at, "Hip" .. s, "Knee" .. s, "Ankle" .. s, pelvis, foot, ride.Rotation * V(sx * 0.4, 0, -1))
		set(j, "Ankle" .. s, shin:Inverse() * ride.Rotation * turn(o["F" .. s .. "r"]))
	end

	local carry = ride:Lerp(chest, o.k)
	for _, s in ipairs({ "L", "R" }) do
		local sx = if s == "L" then -1 else 1
		local grip, wrist = at["Grip" .. s], at["Wrist" .. s]
		local aim = ride.Rotation * turn(o["A" .. s])
		local hand = carry * (grip + o["G" .. s] * SCALE)
		-- Tip the gun up, then lift it, by just enough to clear the ground.
		local tip = TIPS[s]
		local low = math.asin(math.clamp((FLOOR - hand.Y) / tip.Magnitude, -1, 1)) - math.asin(math.clamp((aim * tip).Y / tip.Magnitude, -1, 1))
		aim *= CFrame.Angles(math.max(low, 0), 0, 0)
		local lift = 0
		for _, corner in ipairs(CORNERS[s]) do
			lift = math.max(lift, FLOOR - hand.Y - (aim * corner).Y)
		end
		local target = hand + V(0, lift, 0) + aim * (wrist - grip)
		local arm, real = reach(j, at, "Shoulder" .. s, "Elbow" .. s, "Wrist" .. s, chest, target, chest.Rotation * V(sx * 0.9, -0.3, 1))
		set(j, "Wrist" .. s, arm:Inverse() * aim)
		set(j, "Grip" .. s, CF())
		release("Grip" .. s, CF(real) * aim * CF(grip - wrist), o["Q" .. s], o["Q" .. s .. "r"], o.g)
	end
	set(j, "Drum", CFrame.Angles(0, 0, math.rad(o.d)))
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
-- A knock at `start` that wobbles away to nothing.
local function wobble(t, start, speed, fade)
	return if t <= start then 0 else math.sin((t - start) * speed) * math.exp(-(t - start) * fade)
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

-- Gut out, leaning back to carry it, guns low and wide.
local STANCE = make({
	p = V(0, -0.07, 0), pr = V(5, 0, 0), w = V(3, 0, 0), h = V(-7, 0, 0),
	GR = V(0.06, -0.08, 0.05), AR = V(-16, -8, 0), GL = V(-0.06, -0.08, 0.05), AL = V(-14, 8, 0),
	FL = V(-0.06, 0, -0.06), FR = V(0.06, 0, 0.08), FLr = V(0, 8, 0), FRr = V(0, -10, 0), k = 0.8,
})
K.Stance = STANCE

--[[ A twelve second loop: heavy breathing, a slow look round for someone to shoot,
     the launcher heaved on to his shoulder, and a belly laugh. ]]
function K.Idle(j, t)
	local o = make({}, STANCE)
	local breath, late, sway = math.sin(t * 1.6), math.sin(t * 1.6 - 0.7), math.sin(t * 0.52)
	o.p += V(sway * 0.09, breath * 0.018, 0)
	o.pr += V(0, sway * 2, sway * -1.6)
	o.w += V(breath * 1.8, 0, sway * 1.4)
	o.h += V(-breath * 1.5, 0, sway * 1.2)
	o.bp += V(0, late * 0.035, -0.03 - breath * 0.03)
	o.GR += V(0, breath * 0.035, 0)
	o.GL += V(0, late * 0.035, 0)
	o.c1 += V(-2 + late * 1.5, 0, sway * 2)
	o.c2 += V(-3 + math.sin(t * 1.6 - 1.4) * 3, 0, sway * 3)
	o.c += V(late * 2, 0, sway * 2)
	local c = t % 12

	local look = hold(c, 0.8, 1.3, 2.3, 2.8) - hold(c, 2.8, 3.4, 4.3, 4.8)
	o.h += V(-math.abs(look) * 4, look * 30, look * 3)
	o.w += V(0, look * 9, 0)
	o.AR += V(0, look * 10, 0)
	o.cr += V(0, 0, look * -2)

	local up = hold(c, 5.0, 5.6, 7.0, 7.5)
	o.GL += V(0.12, 0.72, 0.2) * up
	o.AL = o.AL:Lerp(V(74, 22, -6), up)
	o.w += V(2, 5, 3) * up
	o.h += V(0, 14, 5) * up
	o.d = 60 * smooth(math.clamp((c - 6.1) / 0.18, 0, 1)) + 60 * smooth(math.clamp((c - 6.45) / 0.18, 0, 1))
	o.AL += V(wobble(c, 6.1, 40, 14) * 4 + wobble(c, 6.45, 40, 14) * 4 + wobble(c, 7.5, 22, 7) * 5, 0, 0)

	local laugh = hold(c, 8.0, 8.5, 10.6, 11.2)
	local ha = math.sin(c * 21) * laugh
	o.pr += V(5, 0, 0) * laugh
	o.w += V(9, 0, 0) * laugh + V(ha * 2.2, 0, 0)
	o.h += V(15, 0, 0) * laugh + V(ha * 4, 0, 0)
	o.p += V(0, ha * 0.025, 0)
	o.bp += V(0, math.sin(c * 21 - 1.3) * 0.075 * laugh, -0.04 * laugh)
	o.br += V(math.sin(c * 21 - 1.3) * 5 * laugh, 0, 0)
	o.GR += V(0.14, 0.05 + ha * 0.03, 0.05) * laugh
	o.GL += V(-0.14, 0.05 + ha * 0.03, 0.05) * laugh
	o.cp += V(0, math.max(0, -ha) * 0.035, 0)
	local flick = bump(c, 1.6, 1.85) + bump(c, 4.9, 5.15) + bump(c, 7.7, 7.95)
	o.eL += V(0, flick * 12, flick * -12 + ha * 4)
	o.eR += V(0, flick * -12, flick * 12 - ha * 4)
	K.Apply(j, o)
end

--[[ A thundering waddle. All his weight goes over one foot, then the other, and the
     belly arrives after the rest of him. ]]
local STEPS, PLANTED, REACH = 1.12, 0.52, 0.52
local function stride(ph)
	ph %= 1
	if ph < PLANTED then
		local u = ph / PLANTED
		return V(0, 0, -REACH + 2 * REACH * u), V(14 * (1 - math.min(1, u * 6)) - math.max(0, u - 0.72) * 80, 0, 0)
	end
	local u = (ph - PLANTED) / (1 - PLANTED)
	return V(0, math.sin(u * math.pi) * 0.3, REACH - 2 * REACH * smooth(u)),
		V(-22 * (1 - math.min(1, u * 2)) + 14 * smooth(math.clamp((u - 0.45) / 0.55, 0, 1)), 0, 0)
end
function K.Walk(j, t)
	local ph = t * STEPS
	local a = ph * math.pi * 2
	local fl, flr = stride(ph)
	local fr, frr = stride(ph + 0.5)
	-- Over the left foot at 1, the right at -1.
	local over = math.cos(a - PLANTED * math.pi)
	local after = math.cos(a - PLANTED * math.pi - 0.9)
	local dip = math.cos(a * 2 - 0.5) -- 1 just after each foot lands
	local dipLate = math.cos(a * 2 - 1.7)
	local swing = math.cos(a)
	K.Apply(j, make({
		p = V(-0.17 * over, -0.13 - 0.05 * dip, 0), pr = V(-1, swing * 11, over * 8),
		w = V(1 - dip * 2.5, swing * -17, over * -9), h = V(-1 + dipLate * 3, swing * 7, over * -2),
		bp = V(-0.05 * after, -0.075 * dipLate, -0.02), br = V(dipLate * 4, after * 4, after * 5),
		GR = V(0.1, -0.02 - dipLate * 0.05, 0.05 + swing * 0.24), AR = V(-10 - dipLate * 6, -8 - swing * 6, 0),
		GL = V(-0.1, -0.02 - dipLate * 0.05, 0.05 - swing * 0.24), AL = V(-8 - dipLate * 6, 8 - swing * 6, 0),
		FL = fl + V(0.1, 0, 0), FR = fr + V(-0.1, 0, 0), FLr = flr + V(0, 7, 0), FRr = frr + V(0, -7, 0),
		eL = V(0, 8, 5 - dipLate * 9), eR = V(0, -8, -5 + dipLate * 9),
		c = V(9 + dipLate * 8, 0, after * -5), c1 = V(-13 - dipLate * 4, 0, after * 5), c2 = V(-15 - dipLate * 8, 0, after * 7),
		cp = V(0, math.max(0, -dipLate) * 0.025, 0), cr = V(0, 0, after * 2), k = 0.75,
	}))
end

-- Shots kick, and a kick dies away quickly. `u` is seconds since it.
local function kick(u, fade)
	return if u < 0 then 0 else math.min(1, u / 0.016) * math.exp(-u * fade)
end

--[[ The rifle, one handed. Punches it out from the shoulder and holds the trigger
     while it tries to climb away from him. ]]
K.RifleDuration, K.RifleFirst, K.RifleShots, K.RifleGap = 2.7, 0.75, 12, 0.095
local FIRING = make({
	p = V(0.03, -0.14, -0.06), pr = V(1, 24, 0), w = V(-4, 17, 0), h = V(-2, -38, 4),
	GR = V(-0.42, 0.62, -0.5), AR = V(0, 0, 0), GL = V(-0.2, -0.12, 0.3), AL = V(-26, 26, 0),
	FL = V(-0.12, 0, 0.18), FR = V(0.1, 0, -0.3), FLr = V(0, 24, 0), FRr = V(0, 4, 0),
	eL = V(0, 12, 4), eR = V(0, -12, -4), c1 = V(-7, 0, 0), c2 = V(-6, 0, 0), k = 0,
}, STANCE)
local RIFLE = {
	{ 0, STANCE, "s" },
	{ 0.36, make({ -- hauls it back past his hip
		p = V(-0.08, -0.12, 0.05), pr = V(4, -14, -3), w = V(4, -16, -3), h = V(-6, 28, 0), GR = V(0.2, 0.14, 0.55), AR = V(-22, 4, 0),
		GL = V(-0.05, 0.05, -0.2), AL = V(-10, 0, 0), FR = V(0.08, 0.12, -0.1), k = 0.5, bp = V(0.05, 0.02, 0), c1 = V(-4, 0, 0) }, STANCE), "s" },
	{ 0.56, make({ p = V(0.04, -0.2, -0.12), GR = V(-0.42, 0.66, -0.62), AR = V(4, -2, 0), bp = V(-0.05, -0.06, -0.05), c1 = V(-16, 0, 0), c2 = V(-20, 0, 0) }, FIRING), "o" },
	{ 0.75, FIRING, "s" },
	{ 1.8, make({ p = V(0.02, -0.12, 0.07), pr = V(5, 20, 0), w = V(2, 14, 0), h = V(-9, -31, 6), GR = V(-0.36, 0.74, -0.4), AR = V(4, 0, 0) }, FIRING), "l" },
	{ 2.05, make({ -- lets it swing up, smoking
		p = V(0.02, -0.08, 0.06), pr = V(6, 8, 0), w = V(5, 6, 0), h = V(-8, -10, 0), GR = V(0.0, 0.62, 0.0), AR = V(48, -14, 0), k = 0.5, c1 = V(-3, 0, 0) }, STANCE), "o" },
	{ 2.35, make({ GR = V(0.06, 0.42, 0.05), AR = V(40, -14, 0) }, STANCE), "s" },
	{ 2.7, STANCE, "s" },
}
function K.Rifle(j, u)
	local t = u * K.RifleDuration
	local o = play(RIFLE, t)
	local e, side = 0, 0
	for i = 0, K.RifleShots - 1 do
		local one = kick(t - K.RifleFirst - i * K.RifleGap, 22)
		e += one
		side += one * (if i % 2 == 0 then 1 else -1)
	end
	o.GR += V(side * 0.02, e * 0.03, e * 0.13)
	o.AR += V(e * 4.5, side * 2.2, side * 4)
	o.w += V(e * 1.6, e * -1.6, 0)
	o.h += V(-e * 1.4, 0, side * 1.6)
	o.bp += V(side * 0.022, e * -0.035, 0)
	o.br += V(e * 2, side * 2.5, 0)
	o.eL += V(0, e * 5, -e * 6)
	o.eR += V(0, -e * 5, e * 6)
	o.cp += V(0, e * 0.012, 0)
	o.c2 += V(-e * 4, 0, 0)
	K.Apply(j, o)
end

--[[ The launcher. Leans right back, points it at the sky and thumps out three, each
     one rocking him on his heels while the drum turns for the next. ]]
K.LobDuration, K.LobFirst, K.LobShots, K.LobGap = 2.9, 0.85, 3, 0.38
local LOFT = make({
	p = V(-0.04, -0.16, 0.08), pr = V(9, -20, 0), w = V(7, -13, 0), h = V(-6, 32, -3),
	GL = V(0.36, 0.62, -0.42), AL = V(38, 0, 0), GR = V(0.22, -0.1, 0.3), AR = V(-26, -26, 0),
	FL = V(-0.1, 0, -0.3), FR = V(0.14, 0, 0.3), FLr = V(0, -2, 0), FRr = V(0, -28, 0), c1 = V(2, 0, 0), c2 = V(-3, 0, 0), k = 0,
}, STANCE)
local LOB = {
	{ 0, STANCE, "s" },
	{ 0.4, make({ -- swings it down low first
		p = V(0.05, -0.2, 0), pr = V(-4, 12, 2), w = V(-9, 12, 3), h = V(4, -20, 0), GL = V(-0.02, -0.22, 0.3), AL = V(-34, -6, 0), GR = V(0.1, 0.04, -0.1),
		FL = V(-0.08, 0.14, -0.16), bp = V(-0.05, -0.05, 0), c1 = V(-10, 0, 0), k = 0.5 }, STANCE), "s" },
	{ 0.68, make({ AL = V(45, 0, 0), GL = V(0.36, 0.7, -0.42), bp = V(0.04, 0.08, -0.03), cp = V(0, 0.03, 0) }, LOFT), "o" },
	{ 0.85, LOFT, "s" },
	{ 1.72, make({ p = V(-0.03, -0.14, 0.13) }, LOFT), "l" },
	{ 2.1, make({ p = V(-0.02, -0.12, 0.08), pr = V(6, -8, 0), h = V(-10, 14, 0), GL = V(0.1, 0.5, -0.1), AL = V(58, 12, 0), k = 0.5 }, STANCE), "s" },
	{ 2.35, make({ p = V(0, -0.14, 0), GL = V(-0.04, -0.16, 0.05), AL = V(-24, 8, 0), bp = V(0, -0.06, 0), k = 0.7 }, STANCE), "s" },
	{ 2.9, STANCE, "s" },
}
function K.Lob(j, u)
	local t = u * K.LobDuration
	local o = play(LOB, t)
	for i = 0, K.LobShots - 1 do
		local since = t - K.LobFirst - i * K.LobGap
		local e = kick(since, 9)
		o.GL += V(0, -e * 0.08, e * 0.4)
		o.AL += V(e * 20, 0, e * -4)
		o.p += V(0, -e * 0.06, e * 0.12)
		o.pr += V(e * 5, 0, 0)
		o.w += V(e * 5, e * 4, 0)
		o.h += V(-e * 8, 0, 0)
		o.FL += V(0, e * 0.1, 0)
		o.FLr += V(e * 9, 0, 0)
		o.bp += V(0, -0.11 * wobble(since, 0, 17, 5), 0)
		o.br += V(7 * wobble(since, 0, 17, 5), 0, 0)
		o.eL += V(0, 0, e * -18)
		o.eR += V(0, 0, e * 18)
		o.cp += V(0, 0.09 * bump(since, 0.02, 0.26), 0)
		o.c1 += V(e * 9, 0, 0)
		o.c2 += V(-14 * wobble(since, 0, 11, 5), 0, 0)
		o.d += 60 * EASE.o(math.clamp((since - 0.1) / 0.16, 0, 1))
	end
	K.Apply(j, o)
end

--[[ The slam, for anyone who gets too close. Squats, jumps, and comes down with
     everything he has. It lands at SlamImpactPhase. ]]
K.SlamDuration, K.SlamImpactPhase = 2.4, 0.42
local SLAM = {
	{ 0, STANCE, "s" },
	{ 0.15, make({ p = V(0, -0.34, 0.06), pr = V(-9, 0, 0), w = V(-12, 0, 0), h = V(14, 0, 0), GR = V(0.16, -0.2, 0.35), AR = V(-34, -18, 0),
		GL = V(-0.16, -0.2, 0.35), AL = V(-34, 18, 0), bp = V(0, -0.07, 0), c1 = V(-10, 0, 0), eL = V(0, 8, -12), eR = V(0, -8, 12), k = 0.6 }, STANCE), "s" },
	{ 0.21, make({ p = V(0, -0.36, 0.06), pr = V(-9, 0, 0), w = V(-13, 0, 0), h = V(15, 0, 0), GR = V(0.18, -0.22, 0.4), AR = V(-36, -18, 0),
		GL = V(-0.18, -0.22, 0.4), AL = V(-36, 18, 0), bp = V(0, -0.09, 0), c1 = V(-10, 0, 0), k = 0.6 }, STANCE), "s" },
	{ 0.33, make({ -- the top of the jump, arms flung up
		p = V(0, 1.15, -0.1), pr = V(9, 0, 0), w = V(12, 0, 0), h = V(-16, 0, 0), GR = V(0.35, 1.5, 0.1), AR = V(62, -24, 0), GL = V(-0.35, 1.5, 0.1), AL = V(62, 24, 0),
		FL = V(-0.12, 0.1, -0.25), FR = V(0.12, 0.1, -0.2), FLr = V(18, 10, 0), FRr = V(14, -10, 0), bp = V(0, 0.13, 0), br = V(6, 0, 0),
		c = V(34, 0, 0), c1 = V(-24, 0, 0), c2 = V(-34, 0, 0), cp = V(0, 0.1, 0), eL = V(0, 0, -26), eR = V(0, 0, 26), k = 0.8, b = 1 }, STANCE), "o" },
	{ 0.42, make({ -- lands
		p = V(0, -0.42, -0.05), pr = V(-7, 0, 0), w = V(-15, 0, 0), h = V(10, 0, 0), GR = V(0.34, -0.42, -0.1), AR = V(-20, -30, 0), GL = V(-0.34, -0.42, -0.1), AL = V(-20, 30, 0),
		FL = V(-0.22, 0, -0.1), FR = V(0.22, 0, -0.06), FLr = V(0, 22, 0), FRr = V(0, -22, 0), bp = V(0, -0.2, -0.05), br = V(-7, 0, 0),
		c = V(40, 0, 0), c1 = V(-40, 0, 0), c2 = V(-46, 0, 0), cp = V(0, 0.16, 0), cr = V(4, 0, 7), eL = V(0, 0, 30), eR = V(0, 0, -30), k = 0.4, b = 0 }, STANCE), "i" },
	{ 0.5, make({ p = V(0, -0.36, -0.03), pr = V(-5, 0, 0), w = V(-10, 0, 0), h = V(4, 0, 0), GR = V(0.3, -0.3, -0.05), AR = V(-18, -28, 0), GL = V(-0.3, -0.3, -0.05), AL = V(-18, 28, 0),
		FL = V(-0.22, 0, -0.1), FR = V(0.22, 0, -0.06), FLr = V(0, 22, 0), FRr = V(0, -22, 0), c1 = V(-14, 0, 0), c2 = V(-22, 0, 0), k = 0.5 }, STANCE), "o" },
	{ 0.68, make({ p = V(0, -0.3, 0), pr = V(-3, 0, 0), w = V(-7, 0, 0), h = V(-3, 0, 0), GR = V(0.22, -0.22, 0), GL = V(-0.22, -0.22, 0),
		FL = V(-0.2, 0, -0.1), FR = V(0.2, 0, -0.04), FLr = V(0, 20, 0), FRr = V(0, -20, 0), k = 0.7 }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
function K.Slam(j, u)
	local t = u * K.SlamDuration
	local o = play(SLAM, u)
	local hit = K.SlamDuration * K.SlamImpactPhase
	o.bp += V(0, -0.16 * wobble(t, hit, 19, 4.2), 0)
	o.br += V(8 * wobble(t, hit, 19, 4.2), 0, 0)
	o.eL += V(0, 0, 16 * wobble(t, hit, 24, 6))
	o.eR += V(0, 0, -16 * wobble(t, hit, 24, 6))
	K.Apply(j, o)
end

--[[ The roar. Sucks in a breath, then lets go with both guns thrown wide. For when
     he arrives, and when he loses his temper. ]]
K.RoarDuration = 2.8
local ROAR = {
	{ 0, STANCE, "s" },
	{ 0.2, make({ p = V(0, -0.02, 0.1), pr = V(10, 0, 0), w = V(13, 0, 0), h = V(10, 0, 0), GR = V(-0.12, 0.1, 0.35), AR = V(-30, 14, 0), GL = V(0.12, 0.1, 0.35), AL = V(-30, -14, 0),
		bp = V(0, 0.1, 0.05), br = V(6, 0, 0), eL = V(0, 0, 14), eR = V(0, 0, -14), c1 = V(4, 0, 0) }, STANCE), "s" },
	{ 0.33, make({ p = V(0, -0.24, -0.16), pr = V(-9, 0, 0), w = V(-9, 0, 0), h = V(20, 0, 0), GR = V(0.4, 0.62, 0.1), AR = V(38, -52, 0), GL = V(-0.4, 0.62, 0.1), AL = V(38, 52, 0),
		FL = V(-0.2, 0, -0.1), FR = V(0.2, 0, -0.06), FLr = V(0, 20, 0), FRr = V(0, -20, 0), bp = V(0, -0.08, -0.06), eL = V(0, 20, -20), eR = V(0, -20, 20),
		c1 = V(-22, 0, 0), c2 = V(-26, 0, 0), cp = V(0, 0.05, 0), k = 0.7 }, STANCE), "o" },
	{ 0.72, make({ p = V(0, -0.22, -0.14), pr = V(-7, 0, 0), w = V(-6, 0, 0), h = V(22, 0, 0), GR = V(0.42, 0.7, 0.12), AR = V(44, -54, 0), GL = V(-0.42, 0.7, 0.12), AL = V(44, 54, 0),
		FL = V(-0.2, 0, -0.1), FR = V(0.2, 0, -0.06), FLr = V(0, 20, 0), FRr = V(0, -20, 0), eL = V(0, 20, -16), eR = V(0, -20, 16), c1 = V(-16, 0, 0), c2 = V(-20, 0, 0), k = 0.7 }, STANCE), "l" },
	{ 1, STANCE, "s" },
}
function K.Roar(j, u)
	local o = play(ROAR, u)
	local t = u * K.RoarDuration
	local loud = hold(u, 0.28, 0.34, 0.66, 0.76)
	local shake, slow = math.sin(t * 46) * loud, math.sin(t * 9) * loud
	o.h += V(shake * 1.8, slow * 13, shake * 2.2)
	o.w += V(shake * 0.8, slow * 4, 0)
	o.bp += V(0, math.sin(t * 46 - 1) * 0.045 * loud, 0)
	o.br += V(math.sin(t * 46 - 1) * 2.5 * loud, 0, 0)
	o.eL += V(0, 0, shake * 9)
	o.eR += V(0, 0, shake * -9)
	o.AR += V(shake * 1.6, 0, 0)
	o.AL += V(shake * 1.6, 0, 0)
	o.c2 += V(math.sin(t * 27) * 5 * loud, 0, 0)
	o.cp += V(0, math.abs(shake) * 0.02, 0)
	K.Apply(j, o)
end

-- Being shot barely moves him: the belly ripples, his head snaps aside, the crown hops.
local HURT = {
	{ 0, STANCE, "s" },
	{ 0.2, make({ p = V(0.05, -0.12, 0.12), pr = V(9, -7, 3), w = V(7, -10, 4), h = V(-14, -20, 10), bp = V(0.03, 0.05, 0.12), br = V(-5, -8, 0), GR = V(0.16, 0.14, 0.1), AR = V(8, -20, 0),
		GL = V(-0.2, 0.2, 0.05), AL = V(8, 22, 0), FL = V(-0.08, 0.1, 0), FLr = V(9, 8, 0), eL = V(0, -14, -20), eR = V(0, 14, 20), c1 = V(5, 0, 0), cp = V(0, 0.17, 0.02), cr = V(6, 0, -9) }, STANCE), "o" },
	{ 0.5, make({ p = V(0.02, -0.17, 0.05), pr = V(1, 2, 0), w = V(-3, 2, -1), h = V(4, 6, -4), bp = V(-0.02, -0.08, -0.05), br = V(5, 4, 0), eL = V(0, 6, 12), eR = V(0, -6, -12), c1 = V(-9, 0, 0), c2 = V(-9, 0, 0), cr = V(-2, 0, 3) }, STANCE), "s" },
	{ 0.75, make({ bp = V(0, 0.03, 0), br = V(-2, 0, 0) }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
function K.Flinch(j, u)
	K.Apply(j, play(HURT, u))
end

--[[ Death. Reels from it, drops to his knees, sways there while he thinks about it,
     then goes over like a tree on to his own belly, rocks to a stop on it, and his
     crown rolls away in front of him. The final pose holds. ]]
K.DeathDuration = 4
local ON_KNEES = make({
	p = V(0, -0.62, 0.1), pr = V(4, 0, 0), w = V(-4, 0, 0), h = V(-12, 0, 5), GR = V(0.16, -0.42, 0.1), AR = V(-34, -20, 0), GL = V(-0.16, -0.42, 0.1), AL = V(-34, 20, 0),
	FL = V(-0.05, 0, 0.62), FR = V(0.05, 0, 0.66), FLr = V(-58, 6, 0), FRr = V(-58, -6, 0), bp = V(0, -0.06, 0), eL = V(0, 0, 18), eR = V(0, 0, -18), c = V(20, 0, 0), c1 = V(-4, 0, 0), c2 = V(-24, 0, 0), k = 0.9,
	QR = V(0.5, -1.2, -0.6), QRr = V(-20, -20, 60), QL = V(-0.5, -1, -0.5), QLr = V(-20, 24, -60), QC = V(0, -0.6, 0),
}, STANCE)
local LYING = make({
	p = V(0, 0.09, 1.3), pr = V(-86, 0, 0), w = V(-3, 0, 0), h = V(3, 0, 7), GR = V(0.6, 0.5, -0.86), AR = V(0, -50, 90), GL = V(-0.6, 0.6, -0.86), AL = V(0, 40, -90),
	FL = V(-0.1, 0.06, -0.52), FR = V(0.12, 0.04, -0.4), FLr = V(-24, 10, 0), FRr = V(-34, -14, 0), eL = V(0, -26, 8), eR = V(0, 22, -10), c = V(4, 0, 0), c1 = V(4, 0, 0), c2 = V(12, 0, 0),
	k = 1, b = 1, g = 1, gc = 1, QR = V(1.25, -1.5, -1.3), QRr = V(0, -34, 90), QL = V(-1.35, -1.24, -1.1), QLr = V(0, 30, -90), QC = V(0.85, -5.0, -4.3), QCr = V(0, 420, 0),
}, STANCE)
local function lying(t)
	return make(t, LYING)
end
local DEATH = {
	{ 0, STANCE, "s" },
	{ 0.05, make({ p = V(0.06, -0.08, 0.26), pr = V(15, -8, 4), w = V(16, -10, 5), h = V(-20, -16, 12), GR = V(0.35, 0.7, 0.1), AR = V(40, -40, 0), GL = V(-0.35, 0.8, 0.1), AL = V(46, 40, 0),
		FL = V(-0.08, 0.2, 0.05), FLr = V(18, 8, 0), FR = V(0.1, 0, 0.3), bp = V(0, 0.1, 0.1), br = V(-6, 0, 0), eL = V(0, -20, -26), eR = V(0, 20, 26), cp = V(0, 0.2, 0), cr = V(8, 0, -9), c1 = V(6, 0, 0) }, STANCE), "o" },
	{ 0.15, make({ -- one staggered step
		p = V(-0.12, -0.2, 0.34), pr = V(2, 6, -7), w = V(-6, 6, -6), h = V(-6, 12, -8), FL = V(-0.1, 0, 0.36), FR = V(0.14, 0, 0.3), GR = V(0.3, 0.1, 0), AR = V(-10, -30, 0), GL = V(-0.3, 0.1, 0), AL = V(-10, 30, 0), bp = V(-0.05, -0.08, 0), cr = V(0, 0, 5) }, STANCE), "s" },
	{ 0.25, make({ h = V(8, 0, 5), bp = V(0, -0.2, -0.04), cp = V(0, 0.12, 0), cr = V(3, 0, 6), c = V(50, 0, 0) }, ON_KNEES), "i" }, -- his knees go
	{ 0.31, make({ p = V(0, -0.56, 0.1), bp = V(0, 0.05, 0), cr = V(0, 0, 4) }, ON_KNEES), "o" },
	{ 0.42, make({ p = V(-0.05, -0.62, 0.12), pr = V(9, 0, -4), w = V(6, 0, -4), h = V(6, 6, -8), cr = V(0, 0, -3), g = 0 }, ON_KNEES), "s" }, -- sways back
	{ 0.5, make({ p = V(0, -0.6, 0.12), pr = V(-14, 0, 1), w = V(-8, 0, 0), h = V(-8, 0, 0), g = 0.25, cr = V(-6, 0, 0) }, ON_KNEES), "s" },
	{ 0.59, lying({ -- and down
		p = V(0, 0.06, 1.25), h = V(-2, 0, 0), bp = V(0, 0, 0.14), FL = V(-0.1, 0.1, 0.3), FR = V(0.12, 0.1, 0.36), c1 = V(-24, 0, 0), c2 = V(-34, 0, 0), eL = V(0, 30, -20), eR = V(0, -30, 20),
		QC = V(0.12, -3.9, -3.1), QCr = V(-60, 60, 10) }), "i" },
	{ 0.65, lying({ p = V(0, 0.26, 1.28), pr = V(-80, 0, 2), h = V(10, 0, 3), bp = V(0, 0, -0.05), FL = V(-0.1, 0.1, 0.1), FR = V(0.12, 0.1, 0.2), c1 = V(10, 0, 0), QC = V(0.4, -4.2, -3.8), QCr = V(-30, 180, 26) }), "o" },
	{ 0.71, lying({ p = V(0, 0.07, 1.3), pr = V(-89, 0, -1), bp = V(0, 0, 0.07), QC = V(0.65, -4.96, -4.15), QCr = V(-9, 290, 12) }), "i" },
	{ 0.77, lying({ p = V(0, 0.12, 1.3), pr = V(-83, 0, 1), QC = V(0.75, -4.9, -4.25), QCr = V(10, 350, 8) }), "s" },
	{ 0.83, lying({ pr = V(-88, 0, 0), QC = V(0.82, -4.98, -4.3), QCr = V(-6, 392, -5) }), "s" },
	{ 0.89, lying({ pr = V(-85, 0, 0), QCr = V(3, 412, 3) }), "s" },
	{ 1, LYING, "s" },
}
function K.Death(j, u)
	u = math.min(u, 1)
	local o = play(DEATH, u)
	o.bp += V(0, 0, 0.09 * wobble(u, 0.59, 70, 14))
	-- One last twitch of a foot.
	local twitch = math.sin(u * 150) * bump(u, 0.9, 0.97)
	o.FRr += V(twitch * 12, 0, 0)
	K.Apply(j, o)
end

return K
