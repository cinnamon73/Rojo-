--!nonstrict
--[[
	WarlockMoves — every move of the bone warlock: idle, walk, the skull volley,
	raising the dead, sinking away and coming back up, hit reaction and death.

	He floats, but he walks with his staff: the tip is planted and he hauls himself
	past it. A pose is in degrees and in the units he was modelled in, which are
	SCALE times smaller than studs. Hood, cape, spine and robe follow a beat late.

	Everything is rebuilt from RestC0 on every call, so nothing can drift.
]]
local PoseKit = require(script.Parent.PoseKit)
local Tools = require(script.Parent.GunGoblinMoves).Tools
local turn, reach, restOf, set = Tools.turn, Tools.reach, Tools.restOf, Tools.set
local bump, hold, wobble = PoseKit.bump, PoseKit.hold, PoseKit.wobble
local V, CF = Vector3.new, CFrame.new
local W = {}

local SCALE = 1.35
local NEEDED = {
	"Hips", "Waist", "Head", "Jaw", "Hood", "Ribs", "EyeGlow", "Soul", "ShoulderR", "ElbowR", "WristR", "Grip", "Orb",
	"ShoulderL", "ElbowL", "WristL", "PalmFire", "SkirtF", "SkirtB", "SkirtR", "SkirtL", "Tail1", "Tail2",
	"Cape1", "Cape2", "Book", "Rune", "SkullA", "SkullB", "SkullC",
}
-- The ground, and the middle of the ring the three skulls hang on, from the root.
local GROUND = -2.222
local RING = V(0, 2.5, 0.8)
W.GroundOffset = GROUND * SCALE
local TIP = 2.42 -- from his grip to the staff's point

--[[
	p, pr    hips move and turn          w, h     waist and head turn
	G, A     staff hand move, staff aim  L, Lw    left hand move, wrist turn
	hd, rb   hood and back ribs          hem      robe: lean right, flare, lean forward
	t1, t2   end of the spine            c1, c2   upper and lower cape
	B, Br    book move and turn          aA aB aC the three skulls, from their seats
	fA fB fC which way each skull looks  sA sB sC how big each is
	Q, Qr    where a loose staff is      S, Sr    where his loose head is
	ring     how far the skulls have swung round, in degrees
	y        how far all of him has sunk; the circle stays where it is
	k, ks    how much the left hand and the staff ride the chest
	g, s     how loose the staff and head are
	jaw      degrees open. orb, eye, soul, palm, rune: sizes. spin: the circle, in turns
]]
local VECTORS = {
	"p", "pr", "w", "h", "G", "A", "L", "Lw", "hd", "rb", "hem", "t1", "t2", "c1", "c2", "B", "Br",
	"aA", "aB", "aC", "fA", "fB", "fC", "Q", "Qr", "S", "Sr",
}
local NUMBERS = {
	ring = 0, y = 0, k = 0.7, ks = 0.7, g = 0, s = 0, jaw = 0, orb = 1, eye = 1, soul = 1, palm = 1, rune = 0, spin = 0,
	sA = 1, sB = 1, sC = 1,
}
local kit = PoseKit.new(VECTORS, NUMBERS)
local make, play = kit.make, kit.play

local SIZED = {
	Orb = "orb", EyeGlow = "eye", Soul = "soul", PalmFire = "palm", Rune = "rune",
	SkullA = "sA", SkullB = "sB", SkullC = "sC",
}
local shownOf = setmetatable({}, { __mode = "k" })

function W.Apply(j, o)
	local at = restOf(j, NEEDED)
	if not at then
		return
	end
	local function hang(parent, name, rotation)
		set(j, name, rotation)
		return parent * CF(at[name]) * rotation * CF(-at[name])
	end
	local function loosen(parent, name, rotation, where, facing, by)
		local placed = (parent * CF(at[name]) * rotation):Lerp(CF(where * SCALE) * turn(facing), by)
		set(j, name, (parent * CF(at[name])):Inverse() * placed)
		return placed * CF(-at[name])
	end
	local sink = V(0, o.y * SCALE, 0)

	local hips = CF(sink + at.Hips + o.p * SCALE) * turn(o.pr)
	j.Hips.C0 = CF(j.Hips:GetAttribute("RestC0").Position + sink + o.p * SCALE) * turn(o.pr)
	hips *= CF(-at.Hips)
	local chest = hang(hips, "Waist", turn(o.w))
	local skull = loosen(chest, "Head", turn(o.h), o.S, o.Sr, o.s)
	hang(skull, "Jaw", CFrame.Angles(math.rad(-o.jaw), 0, 0))
	hang(skull, "Hood", turn(o.hd))
	hang(skull, "EyeGlow", CF())
	hang(chest, "Ribs", turn(o.rb))
	hang(chest, "Soul", CF())
	hang(hang(chest, "Cape1", turn(o.c1)), "Cape2", turn(o.c2))
	hang(hang(hips, "Tail1", turn(o.t1)), "Tail2", turn(o.t2))

	local x, flare, z = o.hem.X, o.hem.Y, o.hem.Z
	set(j, "SkirtF", turn(V(math.max(flare + z, -14), 0, x * 0.5)))
	set(j, "SkirtB", turn(V(math.min(-flare + z, 14), 0, x * 0.5)))
	set(j, "SkirtR", turn(V(z * 0.7, 0, math.max(flare + x, -12))))
	set(j, "SkirtL", turn(V(z * 0.7, 0, math.min(-flare + x, 12))))

	local base, arm = CF(sink), chest.Rotation
	-- Nothing he holds goes into the ground, unless all of him does.
	local floor = if o.y < -0.5 then -math.huge else GROUND * SCALE
	local function above(point, room)
		return V(point.X, math.max(point.Y, floor + room), point.Z)
	end
	local palm = above(base:Lerp(chest, o.k) * (at.WristL + o.L * SCALE), 0.9)
	local left = reach(j, at, "ShoulderL", "ElbowL", "WristL", chest, palm, arm * V(-0.9, -0.5, 0.5))
	set(j, "WristL", turn(o.Lw))
	-- Fire burns upwards, whatever is holding it.
	set(j, "PalmFire", (left * turn(o.Lw)):Inverse())
	local aim = turn(o.A)
	local grip = base:Lerp(chest, o.ks) * (at.Grip + o.G * SCALE)
	local wrist = above(grip, if o.g > 0 then 0.4 else math.max(0, aim.UpVector.Y) * TIP * SCALE) + aim * (at.WristR - at.Grip)
	local fore, real = reach(j, at, "ShoulderR", "ElbowR", "WristR", chest, wrist, arm * V(0.9, -0.5, 0.5))
	set(j, "WristR", fore:Inverse() * aim)
	local staff = loosen(CF(real) * aim * CF(-at.WristR), "Grip", CF(), o.Q, o.Qr, o.g)
	set(j, "Orb", CF():Lerp(staff.Rotation:Inverse(), 0.8))

	j.Book.C0 = CF(sink + o.B * SCALE) * j.Book:GetAttribute("RestC0") * turn(o.Br)
	j.Rune.C0 = j.Rune:GetAttribute("RestC0") * CFrame.Angles(0, o.spin * math.pi * 2, 0)
	local swing = CFrame.Angles(0, 0, math.rad(o.ring))
	for _, s in ipairs({ "A", "B", "C" }) do
		local seat = at["Skull" .. s] - RING * SCALE
		local place = RING * SCALE + swing * seat + o["a" .. s] * SCALE + sink
		j["Skull" .. s].C0 = CF(place - at["Skull" .. s] + j["Skull" .. s]:GetAttribute("RestC0").Position) * turn(o["f" .. s])
	end

	local shown = shownOf[j]
	if not shown then
		shown = {}
		shownOf[j] = shown
	end
	for name, field in pairs(SIZED) do
		-- Resizing a mesh is not free, so skip changes nobody could see.
		local by = math.max(0, o[field])
		if math.abs((shown[name] or -1) - by) >= 0.02 then
			shown[name] = by
			local full = j[name]:GetAttribute("Full")
			j[name].Part1.Size = if name == "Rune" then V(full.X * math.max(by, 0.02), full.Y, full.Z * math.max(by, 0.02)) else full * math.max(0.02, by)
			j[name].Part1.Transparency = if by < 0.05 then 1 else 0
		end
	end
end

local STANCE = make({
	pr = V(0, -7, 0), w = V(-3, 4, 0), h = V(2, 5, 0), A = V(-4, 0, -4), hem = V(0, 5, -2),
	t1 = V(-8, 0, 0), t2 = V(-12, 0, 0), c1 = V(-4, 0, 0), c2 = V(-5, 0, 0),
})
W.Stance = STANCE

-- The weight of something heavy hanging in the air, on top of any pose.
local function float(o, t, much)
	local rise, side = math.sin(t * 1.5), math.sin(t * 0.85)
	o.p += V(side * 0.07, rise * 0.11, 0) * much
	o.pr += V(math.sin(t * 1.1) * 1.2, side * 2.5, side * -2) * much
	o.h += V(math.sin(t * 1.5 - 0.7) * -2, 0, side * 1.5) * much
	o.hd += V(math.sin(t * 1.5 - 1.2) * 1.5, 0, 0) * much
	o.rb += V(math.sin(t * 1.5 - 0.6) * 2.5, 0, 0) * much
	o.hem += V(math.sin(t * 0.85 - 0.8) * -5, math.sin(t * 1.5 - 1.5) * -4, math.sin(t * 1.9) * 2) * much
	o.t1 += V(math.sin(t * 1.3 - 0.5) * 9, 0, math.sin(t * 0.9) * 7) * much
	o.t2 += V(math.sin(t * 1.3 - 1.5) * 16, 0, math.sin(t * 0.9 - 1) * 12) * much
	o.c1 += V(math.sin(t * 1.2) * 2.5 - 1, 0, side * 2) * much
	o.c2 += V(math.sin(t * 1.2 - 1.1) * 5 - 2, 0, side * 2) * much
	o.B += V(0, math.sin(t * 1.5 - 1) * 0.12, math.cos(t) * 0.05) * much
	o.Br += V(math.sin(t * 1.3) * 4, math.sin(t * 0.8) * 5, math.sin(t) * 4) * much
	o.G += V(0, rise * -0.08, 0) * much
	o.ring += math.sin(t * 0.7) * 7 * much
	for i, s in ipairs({ "A", "B", "C" }) do
		o["a" .. s] += V(math.sin(t * 1.3 + i * 2) * 0.07, math.sin(t * 2 + i * 2.1) * 0.14, 0) * much
		o["f" .. s] += V(math.sin(t * 1.7 + i) * 7, math.sin(t * 0.9 + i * 1.7) * 16, math.sin(t * 1.2 + i) * 7) * much
	end
	-- fire never sits still
	o.orb += math.sin(t * 9) * 0.05 + math.sin(t * 5.3) * 0.05
	o.palm += math.sin(t * 8.1 + 1) * 0.07 + math.sin(t * 4.7) * 0.05
	o.soul += math.sin(t * 2.6) * 0.14
end

--========================================================================
-- Idle, twelve seconds: reads a page, plays with the fire in his hand, and
-- tells off a skull that keeps nipping at his ear
--========================================================================

function W.Idle(j, t)
	local o = make({}, STANCE)
	float(o, t, 1)
	local c = t % 12
	local read = hold(c, 0.6, 1.2, 3.6, 4.1)
	o.h += V(-14, 27 + math.sin(t * 2.8) * 6, 3) * read
	o.w += V(-3, 9, 0) * read
	o.B += V(0.3, 0.16, 0.1) * read
	o.jaw += read * (3 + math.abs(math.sin(t * 9)) * 5)
	local page = bump(c, 2.4, 3.1)
	o.L += V(-0.1, -0.1, -0.55) * page
	o.Lw += V(-34, 0, 30) * page
	o.Br += V(0, 0, -14) * page

	local toy = hold(c, 4.7, 5.2, 6.8, 7.3)
	local toss = bump(c, 5.3, 6.0) + bump(c, 6.05, 6.75)
	o.L += V(0.3, 0.5 + toss * 0.22, -0.25) * toy
	o.Lw += V(14, 0, -8) * toy
	o.palm += (toss * 0.7 - 0.1) * toy
	o.h += V(-4 + toss * 9, 17, 4) * toy
	o.eye += 0.12 * toss * toy

	-- the skull on his right drifts in and bites, twice; he turns and glares
	local near = hold(c, 7.9, 8.6, 9.5, 9.75)
	local nip = bump(c, 8.7, 8.9) + bump(c, 9.0, 9.2)
	o.aA += V(-0.75 - nip * 0.22, -0.2, -0.35) * near
	o.fA += V(0, 72, nip * 20) * near
	o.h += V(0, 0, 9) * (bump(c, 8.72, 9.0) + bump(c, 9.02, 9.35))
	local glare = hold(c, 9.42, 9.58, 10.7, 11.2)
	o.h += V(9, -46, -5) * glare
	o.w += V(4, -11, 0) * glare
	o.pr += V(0, -8, 0) * glare
	o.jaw += glare * (12 + math.sin(t * 24) * 9)
	o.eye += glare * 0.25
	o.hd += V(0, wobble(c, 9.45, 16, 4) * 7, 0)
	local shy = hold(c, 9.6, 9.85, 10.9, 11.6)
	o.aA += V(0.55 + math.sin(t * 40) * 0.03, -0.3, 0.3) * shy
	o.fA += V(-16, 45, 0) * shy
	o.sA -= 0.22 * shy

	o.eye *= 1 - (bump(c, 4.35, 4.52) + bump(c, 11.5, 11.67)) * 0.95
	W.Apply(j, o)
end

--========================================================================
-- Walk: plants the staff, hauls himself past it, swings it on
--========================================================================

W.StrideSeconds = 1.15
local HELD = 0.56 -- the share of a stride the staff is on the ground
function W.Walk(j, t)
	local u = t / W.StrideSeconds % 1
	local pitch, lift, along
	if u < HELD then
		local q = u / HELD
		pitch, lift, along = 30 - 62 * q, 0, -0.62 + 1.12 * q
	else
		local q = PoseKit.smooth((u - HELD) / (1 - HELD))
		pitch, lift, along = -32 + 62 * q, math.sin(q * math.pi) * 0.55, 0.5 - 1.12 * q
	end
	local a = u * math.pi * 2
	local haul = math.max(0, math.sin((u - 0.05) / HELD * math.pi)) * (if u < HELD then 1 else 0)
	local surge, late, later = math.sin(a - 0.9), math.sin(a - 1.8), math.sin(a - 2.7)
	local flap = math.sin(t * 13)
	local o = make({
		p = V(0.06 * surge, 0.05 + haul * 0.16, -0.08 * surge), pr = V(-13 - haul * 5, 7 * math.cos(a), 3 * surge),
		w = V(-6 - haul * 3, -9 * math.cos(a), -2 * surge), h = V(15 + haul * 5, 3 * math.cos(a), -2 * surge),
		-- the hand is as high as the leaning staff needs, so the point stays on the ground
		G = V(-0.04, TIP * math.cos(math.rad(pitch)) + lift - 2.5, along), A = V(pitch, 0, -3), ks = 0,
		L = V(-0.1, 0.06 + 0.12 * late, -0.05 + 0.2 * math.cos(a)), Lw = V(-6, 0, -6),
		hd = V(-3 + late * 3, 0, 0), rb = V(-4 + later * 5, 0, 0),
		hem = V(surge * -5, 9 + later * 4, -24 + late * 7 + flap * 2), t1 = V(-26 + late * 9, 0, surge * 6), t2 = V(-22 + later * 14 + flap * 2, 0, late * 9),
		c1 = V(-25 + late * 6, 0, surge * 3), c2 = V(-15 + later * 9 + flap * 2.5, 0, surge * 3),
		B = V(-0.15, 0.1 * late, 0.35 + 0.08 * later), Br = V(6 + later * 6, -8, 6 * late),
		aA = V(-0.05, 0.12 * late, 0.5), aB = V(0.05, -0.12 * late, 0.5), aC = V(0, 0.1 * later, 0.6),
		fA = V(-10, 0, 8 * late), fB = V(-10, 0, -8 * late), fC = V(-12, 0, 8 * surge), ring = 6 * surge,
		jaw = 4 + haul * 6, k = 0.8,
	})
	o.orb += math.sin(t * 9) * 0.06 + haul * 0.12
	o.palm += math.sin(t * 8) * 0.08
	o.soul += haul * 0.2
	W.Apply(j, o)
end

--========================================================================
-- Volley: beckons the three skulls round in front of him and flings them
--========================================================================

W.VolleyDuration, W.VolleyImpactPhase = 2.3, 0.56
-- Where each skull leaves from, from the root, in studs.
W.VolleyFrom = { A = V(1.75, 1.75, -2.3) * SCALE, B = V(-1.75, 1.75, -2.3) * SCALE, C = V(0, 2.95, -2.5) * SCALE }
local seats = { A = V(2.55, 2.778, 0.7), B = V(-2.55, 2.778, 0.7), C = V(0, 4.778, 1.0) }
local function fan(by, push)
	local t = {}
	for s, seat in pairs(seats) do
		t[s] = (W.VolleyFrom[s] / SCALE - seat) * by + V(0, 0, -(push or 0))
	end
	return t.A, t.B, t.C
end
local halfA, halfB, halfC = fan(0.5)
local fullA, fullB, fullC = fan(1)
local backA, backB, backC = fan(0.95, -0.35)
local goneA, goneB, goneC = fan(1, 0.6)
local FLUNG = make({
	p = V(0.03, 0.02, -0.4), pr = V(-16, -16, 0), w = V(-14, -20, 0), h = V(20, 24, 0), G = V(0.14, -0.05, 0.35), A = V(14, 0, -10),
	L = V(0.7, 0.62, -1.15), Lw = V(-52, 0, 0), hd = V(6, 0, 0), rb = V(12, 0, 0), hem = V(0, 14, -22), t1 = V(-34, 0, 0), t2 = V(-34, 0, 0), c1 = V(-30, 0, 0), c2 = V(-22, 0, 0),
	B = V(-0.1, -0.1, 0.2), aA = goneA, aB = goneB, aC = goneC, sA = 1.15, sB = 1.15, sC = 1.15, jaw = 32, orb = 1.35, eye = 1.35, soul = 1.7, palm = 1.9, k = 0.4,
}, STANCE)
local EMPTY = make({ sA = 0, sB = 0, sC = 0, palm = 0.2 }, FLUNG)
local VOLLEY = {
	{ 0, STANCE, "s" },
	{ 0.14, make({ -- crooks a finger at them
		p = V(0.05, -0.12, 0.15), pr = V(3, 12, -2), w = V(2, 14, 0), h = V(-4, -14, 4), L = V(-0.25, 0.7, 0.1), Lw = V(24, 0, -14), hem = V(5, 7, 6),
		fA = V(0, -10, 0), fB = V(0, 10, 0), jaw = 7, palm = 0.6, rb = V(-4, 0, 0) }, STANCE), "s" },
	{ 0.32, make({ -- they swing round
		p = V(0, 0.18, 0.2), pr = V(6, 16, 0), w = V(6, 16, 0), h = V(-6, -24, 0), G = V(0.1, 0.2, 0.05), A = V(6, 0, -10), L = V(0, 1.05, -0.35), Lw = V(30, 0, -10),
		hem = V(0, 14, 2), aA = halfA, aB = halfB, aC = halfC, fA = V(0, 24, 0), fB = V(0, -24, 0), fC = V(-14, 0, 0), jaw = 14, orb = 1.15, eye = 1.1, soul = 1.2, palm = 1.2 }, STANCE), "s" },
	{ 0.47, make({ -- hang there, champing
		p = V(0, 0.3, 0.32), pr = V(10, 20, 0), w = V(10, 20, 0), h = V(-8, -32, 0), G = V(0.14, 0.32, 0.1), A = V(12, 0, -12), L = V(-0.05, 1.25, 0.05), Lw = V(40, 0, -12), hd = V(-5, 0, 0), rb = V(-9, 0, 0),
		hem = V(0, 20, 4), t1 = V(6, 0, 0), t2 = V(4, 0, 0), aA = fullA, aB = fullB, aC = fullC, sA = 1.15, sB = 1.15, sC = 1.15, jaw = 22, orb = 1.3, eye = 1.25, soul = 1.5, palm = 1.6 }, STANCE), "s" },
	{ 0.52, make({
		p = V(0, 0.32, 0.42), pr = V(12, 24, 0), w = V(12, 24, 0), h = V(-8, -36, 0), G = V(0.16, 0.34, 0.12), A = V(14, 0, -12), L = V(-0.1, 1.3, 0.25), Lw = V(48, 0, -12), hd = V(-7, 0, 0), rb = V(-12, 0, 0),
		hem = V(0, 22, 6), t1 = V(12, 0, 0), t2 = V(10, 0, 0), aA = backA, aB = backB, aC = backC, sA = 1.2, sB = 1.2, sC = 1.2, jaw = 26, orb = 1.35, eye = 1.3, soul = 1.6, palm = 1.8 }, STANCE), "s" },
	{ 0.56, FLUNG, "i" },
	{ 0.565, EMPTY, "l" },
	{ 0.68, make({ p = V(0.02, -0.04, -0.3), L = V(0.6, 0.35, -1.0), Lw = V(-30, 0, 0), c1 = V(-14, 0, 0), c2 = V(-20, 0, 0), hem = V(0, 8, -14), t1 = V(-16, 0, 0), t2 = V(-30, 0, 0), aA = V(), aB = V(), aC = V(), jaw = 16, orb = 0.9, soul = 0.8 }, EMPTY), "s" },
	{ 0.8, make({ -- draws himself up while new ones kindle
		p = V(0, 0.12, 0.06), h = V(6, 8, 0), L = V(-0.05, 0.35, -0.1), hem = V(0, 9, 3), sA = 0.55, sB = 0.4, sC = 0.2, palm = 0.7, soul = 1.2, jaw = 6 }, STANCE), "s" },
	{ 0.9, make({ sA = 1.12, sB = 1.1, sC = 1.0, soul = 1.1 }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
function W.Volley(j, u)
	local o = play(VOLLEY, u)
	local t = u * W.VolleyDuration
	float(o, t, 0.35 * (1 - hold(u, 0.3, 0.45, 0.6, 0.75)))
	local rage = hold(u, 0.34, 0.46, 0.53, 0.555)
	for i, s in ipairs({ "A", "B", "C" }) do
		o["f" .. s] += V(math.sin(t * 34 + i * 2) * 6, 0, math.sin(t * 27 + i) * 7) * rage
		o["a" .. s] += V(math.sin(t * 41 + i) * 0.03, math.sin(t * 37 + i * 2) * 0.03, 0) * rage
	end
	o.L += V(math.sin(t * 50) * 0.02, math.sin(t * 43) * 0.02, 0) * rage
	W.Apply(j, o)
end

--========================================================================
-- Raise: both hands up, the staff comes down, and he drags the dead out
--========================================================================

W.RaiseDuration, W.RaiseImpactPhase = 2.8, 0.36
local STRUCK = make({
	p = V(0.05, -0.28, -0.2), pr = V(-13, -4, 0), w = V(-20, -6, 0), h = V(10, 8, 0), G = V(-0.42, -0.1, -0.85), A = V(0, 0, 0), ks = 0, k = 0.3,
	L = V(0.35, -0.85, -0.75), Lw = V(-50, 0, 0), hd = V(7, 0, 0), rb = V(14, 0, 0), hem = V(0, 32, -6), t1 = V(-30, 0, 0), t2 = V(-40, 0, 0), c1 = V(-34, 0, 0), c2 = V(-24, 0, 0),
	B = V(-0.1, -0.35, 0.1), Br = V(16, 0, -10), aA = V(0.1, -0.35, 0), aB = V(-0.1, -0.35, 0), aC = V(0, -0.4, 0), jaw = 30, orb = 1.9, eye = 1.4, soul = 1.7, palm = 1.3, rune = 0.35, spin = 0.05,
}, STANCE)
local RAISE = {
	{ 0, STANCE, "s" },
	{ 0.1, make({ p = V(0, -0.22, 0.05), pr = V(-5, -4, 0), w = V(-10, 0, 0), h = V(-8, 4, 0), G = V(0, -0.2, 0.1), ks = 0.7, L = V(0.1, -0.35, -0.1), hem = V(0, 1, -5), jaw = 4, orb = 0.7, palm = 0.6, soul = 0.7 }, STANCE), "s" },
	{ 0.27, make({ -- staff high, everything lifts with it
		p = V(0, 0.62, 0.18), pr = V(9, 0, 0), w = V(12, 0, 0), h = V(12, 0, 0), G = V(-0.45, 1.5, 0.1), A = V(10, 0, 6), L = V(0.2, 1.75, 0.15), Lw = V(30, 0, -12), hd = V(-8, 0, 0), rb = V(-12, 0, 0),
		hem = V(0, 24, 2), t1 = V(4, 0, 0), t2 = V(-6, 0, 0), c1 = V(-14, 0, 0), c2 = V(-8, 0, 0), B = V(-0.2, 0.5, 0), Br = V(-14, 0, 10), aA = V(0.25, 0.3, 0), aB = V(-0.25, 0.3, 0), aC = V(0, 0.35, 0),
		jaw = 24, orb = 1.45, eye = 1.25, soul = 1.4, palm = 1.7, ks = 0.5, k = 0.5 }, STANCE), "o" },
	{ 0.31, make({
		p = V(0, 0.68, 0.24), pr = V(11, 0, 0), w = V(14, 0, 0), h = V(12, 0, 0), G = V(-0.45, 1.6, 0.16), A = V(14, 0, 6), L = V(0.2, 1.82, 0.2), Lw = V(34, 0, -12), hd = V(-9, 0, 0), rb = V(-14, 0, 0),
		hem = V(0, 27, 3), t1 = V(8, 0, 0), t2 = V(0, 0, 0), c1 = V(-12, 0, 0), c2 = V(-6, 0, 0), B = V(-0.2, 0.55, 0), Br = V(-16, 0, 10), aA = V(0.3, 0.35, 0), aB = V(-0.3, 0.35, 0), aC = V(0, 0.4, 0),
		jaw = 26, orb = 1.5, eye = 1.3, soul = 1.5, palm = 1.8, ks = 0.5, k = 0.5 }, STANCE), "s" },
	{ 0.36, STRUCK, "i" },
	{ 0.44, make({ p = V(0.05, -0.18, -0.14), hem = V(0, 20, -4), c1 = V(-16, 0, 0), c2 = V(-20, 0, 0), jaw = 20, orb = 1.6, rune = 1.15, spin = 0.18 }, STRUCK), "o" },
	{ 0.76, make({ -- claws the air upwards, hand shaking with it
		p = V(0.03, 0.2, 0.02), pr = V(5, -2, 0), w = V(6, -4, 0), h = V(4, 4, 0), G = V(-0.42, -0.1, -0.85), L = V(0.3, 1.35, -0.75), Lw = V(26, 0, -6), hd = V(-4, 0, 0), rb = V(-10, 0, 0), hem = V(0, 24, 2),
		t1 = V(-4, 0, 0), t2 = V(-10, 0, 0), c1 = V(-12, 0, 0), c2 = V(-10, 0, 0), B = V(-0.1, 0.35, 0), Br = V(-8, 0, 8), aA = V(0.15, 0.2, 0), aB = V(-0.15, 0.2, 0), aC = V(0, 0.25, 0),
		jaw = 28, orb = 1.5, eye = 1.35, soul = 1.9, palm = 2, rune = 1.05, spin = 0.7 }, STRUCK), "s" },
	{ 0.82, make({ p = V(0, 0.16, 0.06), L = V(0.1, 1.0, -0.2), Lw = V(10, 0, 0), G = V(-0.3, 0, -0.5), ks = 0.3, h = V(5, 4, 0), hem = V(0, 14, 2), jaw = 18, orb = 1.2, soul = 1.3, palm = 1.4, rune = 0.9, spin = 0.85 }, STANCE), "s" },
	{ 1, make({ spin = 1.05 }, STANCE), "s" },
}
function W.Raise(j, u)
	local o = play(RAISE, u)
	local t = u * W.RaiseDuration
	local drag = hold(u, 0.42, 0.52, 0.74, 0.8)
	local shake = math.sin(t * 47) * drag
	o.L += V(shake * 0.03, math.sin(t * 39) * 0.03 * drag, 0)
	o.Lw += V(0, 0, shake * 3)
	o.h += V(0, 0, shake * 1.2)
	o.jaw += math.sin(t * 26) * 5 * drag
	o.ring += math.sin(t * 6) * 10 * drag
	o.hem += V(math.sin(t * 17) * 3, 0, math.sin(t * 21) * 3) * drag
	-- the ground kicks back up the staff
	o.w += V(wobble(t, W.RaiseDuration * W.RaiseImpactPhase, 30, 9) * 5, 0, 0)
	W.Apply(j, o)
end

--========================================================================
-- Blink: a circle opens under him and he drops through it; and the way back
--========================================================================

W.VanishDuration, W.AppearDuration = 0.65, 0.75
W.Sunk = -9.5
local VANISH = {
	{ 0, STANCE, "s" },
	{ 0.34, make({ -- a hop, all pulled in tight
		p = V(0, 0.1, 0), y = 0.55, pr = V(4, 60, 0), w = V(-10, 20, 0), h = V(-10, 0, 0), G = V(-0.75, 0.15, -0.2), A = V(0, 0, 0), L = V(0.9, 0.5, -0.45), Lw = V(10, 0, -30), hem = V(0, 26, 0), c1 = V(-24, 0, 0), c2 = V(-10, 0, 0),
		t1 = V(0, 0, 0), t2 = V(0, 0, 0), B = V(1.1, 0, 0.3), aA = V(-0.9, 0.2, 0), aB = V(0.9, 0.2, 0), aC = V(0, -0.2, 0), jaw = 14, orb = 1.5, eye = 1.3, soul = 1.6, palm = 1.5, rune = 1.1, spin = 0.4 }, STANCE), "o" },
	{ 0.86, make({
		y = -9.5, pr = V(0, 420, 0), w = V(4, 10, 0), h = V(16, 0, 0), G = V(-0.9, 1.3, 0), A = V(0, 0, 0), L = V(1.0, 1.8, -0.1), Lw = V(20, 0, -10), hem = V(0, -8, 0), c1 = V(0, 0, 0), c2 = V(0, 0, 0),
		B = V(1.7, 0.6, 0.6), aA = V(-1.7, 0, 0), aB = V(1.7, 0, 0), aC = V(0, -0.6, 0), jaw = 24, orb = 1.5, eye = 1.3, soul = 1.6, palm = 1.5, rune = 1.05, spin = 1.1 }, STANCE), "i" },
	{ 1, make({ y = -9.5, pr = V(0, 420, 0), rune = 0, spin = 1.5 }, STANCE), "s" },
}
local APPEAR = {
	{ 0, make({ y = -9.5, pr = V(0, -360, 0), rune = 0, spin = 0 }, STANCE), "s" },
	{ 0.16, make({ y = -9.5, pr = V(0, -360, 0), G = V(-0.7, 1.4, 0), L = V(0.8, 1.7, -0.1), hem = V(0, -8, 0), rune = 1.1, spin = 0.4, B = V(1.7, 0.4, 0.6), aA = V(-1.7, 0, 0), aB = V(1.7, 0, 0), aC = V(0, -0.6, 0) }, STANCE), "s" },
	{ 0.6, make({ -- bursts up past where he floats
		y = 0.95, pr = V(6, -20, 0), w = V(12, 0, 0), h = V(10, 0, 0), G = V(0.2, 1.2, 0.1), A = V(8, 0, -14), L = V(-0.45, 1.5, 0), Lw = V(26, 0, -16), hd = V(-8, 0, 0), rb = V(-12, 0, 0), hem = V(0, -10, 0), t1 = V(0, 0, 0), t2 = V(0, 0, 0),
		c1 = V(-6, 0, 0), c2 = V(0, 0, 0), B = V(0, 0.4, 0.2), aA = V(0.3, 0.3, 0), aB = V(-0.3, 0.3, 0), aC = V(0, 0.4, 0), jaw = 28, orb = 1.6, eye = 1.4, soul = 1.7, palm = 1.7, rune = 1.1, spin = 1.0 }, STANCE), "o" },
	{ 0.8, make({ y = -0.12, p = V(0, -0.1, 0), w = V(-8, 0, 0), h = V(4, 4, 0), hem = V(0, 26, 0), c1 = V(-24, 0, 0), c2 = V(-14, 0, 0), aA = V(0, -0.2, 0), aB = V(0, -0.2, 0), aC = V(0, -0.25, 0), B = V(0, -0.2, 0), jaw = 8, rune = 0.8, spin = 1.2 }, STANCE), "s" },
	{ 1, make({ spin = 1.35 }, STANCE), "s" },
}
function W.Vanish(j, u)
	W.Apply(j, play(VANISH, u))
end
function W.Appear(j, u)
	W.Apply(j, play(APPEAR, u))
end

--========================================================================
-- Hit reaction: the fire blows sideways and the skulls scatter
--========================================================================

W.FlinchSeconds = 0.6
local HURT = {
	{ 0, STANCE, "s" },
	{ 0.17, make({
		p = V(-0.08, 0.06, 0.42), pr = V(15, 16, 6), w = V(14, 16, 5), h = V(-20, 22, 11), G = V(0.3, 0.35, 0.1), A = V(18, 0, -22), L = V(0.75, 0.25, -0.35), Lw = V(-20, 0, -30), hd = V(-12, 0, 5), rb = V(-16, 0, 0),
		hem = V(6, 12, 26), t1 = V(34, 0, 6), t2 = V(30, 0, 8), c1 = V(8, 0, 4), c2 = V(10, 0, 4), B = V(-0.3, 0.4, 0.15), Br = V(-30, 10, 26),
		aA = V(0.6, 0.35, 0.3), aB = V(-0.6, 0.1, 0.4), aC = V(0.2, 0.55, 0.4), fA = V(20, -60, 20), fB = V(-14, 70, -16), fC = V(30, 40, 20), jaw = 32, orb = 0.55, eye = 0.45, soul = 0.45, palm = 0.3, k = 0.5 }, STANCE), "o" },
	{ 0.48, make({ -- folds over the hole in his chest
		p = V(0, -0.2, 0.25), pr = V(-6, 4, 0), w = V(-16, 2, 0), h = V(3, -4, -5), G = V(0.05, -0.12, 0), A = V(-8, 0, 2), L = V(0.95, -0.1, -0.3), Lw = V(-10, 0, -40), hd = V(6, 0, -4), rb = V(9, 0, 0),
		hem = V(-4, 2, -12), t1 = V(-20, 0, 0), t2 = V(-30, 0, 0), c1 = V(-16, 0, 0), c2 = V(-14, 0, 0), B = V(0, -0.35, 0), Br = V(12, 0, -12),
		aA = V(0.1, -0.2, 0), aB = V(-0.1, 0.2, 0), aC = V(0, -0.25, 0), jaw = 8, orb = 1.15, eye = 1.25, soul = 1.5, palm = 0.8 }, STANCE), "s" },
	{ 0.76, make({ p = V(0, 0.07, 0.06), h = V(7, 6, 2), hem = V(0, 8, 3), L = V(0.2, 0.1, -0.1), jaw = 5, orb = 1.05, soul = 0.9 }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
function W.Flinch(j, u)
	W.Apply(j, play(HURT, u))
end

--========================================================================
-- Death: the soul tears loose, the skulls drop, and the robe comes down empty
--========================================================================

W.DeathDuration = 3
local HEAP = make({
	p = V(0.05, -1.45, 0.3), pr = V(8, 12, 4), w = V(-52, 10, 10), G = V(0.15, -1.55, -0.5), A = V(-60, -30, -40), L = V(0.3, -2.3, -0.2), Lw = V(0, 20, 170), hd = V(4, 0, 0), rb = V(10, 0, 0),
	hem = V(0, 66, 0), t1 = V(80, 0, 0), t2 = V(18, 0, 0), c1 = V(-36, 0, 0), c2 = V(12, 0, 0), B = V(-0.45, -1.86, 0.3), Br = V(6, 24, 2),
	aA = V(0.35, -4.55, 0.5), aB = V(-0.5, -4.55, 0.2), aC = V(0.9, -6.55, 1.6), sA = 0, sB = 0, sC = 0,
	Q = V(2.6, GROUND + 0.3, -0.9), Qr = V(-90, 28, 0), S = V(-0.45, GROUND + 0.85, -2.25), Sr = V(-6, 20, 15),
	g = 1, s = 1, jaw = 14, orb = 0, eye = 0, soul = 0, palm = 0, k = 0.5, ks = 0.5,
}, STANCE)
local function heap(t)
	return make(t, HEAP)
end
local DEATH = {
	{ 0, STANCE, "s" },
	{ 0.06, make({ p = V(0, 0.1, 0.42), pr = V(14, 10, 4), w = V(16, 8, 3), h = V(-18, 10, 8), G = V(0.3, 0.3, 0.1), A = V(16, 0, -20), L = V(0.9, 0.2, -0.35), Lw = V(-20, 0, -40), hd = V(-10, 0, 0), rb = V(-14, 0, 0), hem = V(4, 14, 24),
		t1 = V(30, 0, 0), t2 = V(24, 0, 0), aA = V(0.5, 0.3, 0), aB = V(-0.5, 0.3, 0), aC = V(0, 0.5, 0), jaw = 30, soul = 1.8, eye = 1.4, orb = 0.6, palm = 0.4 }, STANCE), "o" },
	{ 0.2, make({ -- clutches at it, curling up
		p = V(0, 0.05, 0.2), pr = V(-4, 6, 0), w = V(-24, 4, 0), h = V(-10, -4, -6), G = V(0.1, 0.0, 0), A = V(-6, 0, -8), L = V(1.35, 0.05, -0.4), Lw = V(-10, 0, -50), hem = V(0, 4, -8), t1 = V(20, 0, 0), t2 = V(40, 0, 0),
		aA = V(0.2, -0.3, 0), aB = V(-0.2, 0.3, 0), jaw = 10, soul = 1.2, eye = 0.8, orb = 0.6, palm = 0, k = 1 }, STANCE), "s" },
	{ 0.34, make({ -- it bursts out of him: arms wide, head back
		p = V(0, 0.75, 0.2), pr = V(12, 0, 0), w = V(26, 0, 0), h = V(28, 0, 0), G = V(0.45, 0.9, 0.5), A = V(20, 0, -44), L = V(-0.6, 1.0, 0.4), Lw = V(40, 0, -40), hd = V(-16, 0, 0), rb = V(-24, 0, 0), hem = V(0, 36, 0), t1 = V(0, 0, 0), t2 = V(-10, 0, 0),
		c1 = V(-34, 0, 0), c2 = V(-20, 0, 0), B = V(-0.5, 0.6, 0.2), Br = V(-40, 10, 30), aA = V(1.0, 0.8, 0), aB = V(-1.0, 0.8, 0), aC = V(0, 1.1, 0), fA = V(0, 180, 0), fB = V(0, -180, 0), fC = V(0, 360, 0),
		jaw = 40, soul = 2.7, eye = 1.7, orb = 1.8, palm = 0, S = V(0, 3.0, 0.9), Sr = V(40, 0, 0), Q = V(2.6, 1.4, 0), Qr = V(10, 0, -40) }, STANCE), "o" },
	{ 0.42, make({ -- and goes out. For a moment nothing falls
		p = V(0, 0.8, 0.2), pr = V(8, 0, 0), w = V(18, 0, 0), h = V(18, 0, 0), G = V(0.4, 0.75, 0.4), A = V(14, 0, -36), L = V(-0.5, 0.8, 0.3), Lw = V(20, 0, -20), hem = V(0, 30, 0), c1 = V(-28, 0, 0), aA = V(1.0, 0.75, 0), aB = V(-1.0, 0.75, 0), aC = V(0, 1.05, 0),
		fA = V(0, 180, 0), fB = V(0, -180, 0), fC = V(0, 360, 0), B = V(-0.5, 0.6, 0.2), Br = V(-40, 10, 30), jaw = 30, soul = 0, eye = 0.25, orb = 0.4, palm = 0, sA = 0.9, sB = 0.9, sC = 0.9,
		S = V(0, 2.4, 0.5), Sr = V(24, 0, 0), Q = V(2.5, 1.0, -0.4), Qr = V(4, 0, -30) }, STANCE), "s" },
	{ 0.54, heap({ -- the robe drops, the head follows it down
		p = V(0, -1.3, 0.3), pr = V(4, 8, 0), w = V(-16, 6, 0), G = V(0.35, -0.6, -0.3), L = V(-0.2, -0.9, 0), Lw = V(0, 10, 40), hem = V(0, 70, 0), t1 = V(60, 0, 0), c1 = V(-60, 0, 0), c2 = V(-10, 0, 0), S = V(0, 0.75, -0.2), Sr = V(10, 8, -6), hd = V(-18, 0, 0),
		aA = V(0.6, -2.4, 0.3), aB = V(-0.7, -2.4, 0.1), aC = V(0.6, -2.6, 1.0), fA = V(60, 200, 40), fB = V(-50, -200, -40), fC = V(80, 380, 0), sA = 0.9, sB = 0.9, sC = 0.9, B = V(-0.45, -1.0, 0.2), Br = V(34, 18, -26), Q = V(2.5, -0.6, -0.6), Qr = V(-20, 10, -14), jaw = 26, eye = 0.2, orb = 0.2 }), "i" },
	{ 0.62, heap({ -- the head lands and bounces off the heap; the skulls burst
		S = V(-0.15, -1.0, -1.2), Sr = V(-24, 12, 8), hd = V(10, 0, 0), aA = V(0.35, -4.5, 0.5), aB = V(-0.5, -4.5, 0.2), aC = V(0.9, -5.6, 1.6), fA = V(100, 210, 60), fB = V(-80, -210, -60), fC = V(120, 390, 0), sA = 0.8, sB = 0.8, sC = 0.85,
		Q = V(2.6, GROUND + 0.34, -0.85), Qr = V(-88, 26, 0), jaw = 4, eye = 0.15, w = V(-48, 10, 6) }), "i" },
	{ 0.7, heap({ S = V(-0.32, -0.75, -1.75), Sr = V(-50, 16, 26), jaw = 28, eye = 0.15, Q = V(2.62, GROUND + 0.5, -0.86), Qr = V(-82, 27, 4), hem = V(0, 60, 0) }), "o" },
	{ 0.78, heap({ S = V(-0.45, GROUND + 0.85, -2.2), Sr = V(-14, 20, 28), jaw = 3, eye = 0.3 }), "i" },
	{ 0.86, heap({ Sr = V(-6, 20, 11), jaw = 18, eye = 0.55 }), "s" }, -- one last look
	{ 0.93, heap({ jaw = 12, eye = 0.5 }), "s" },
	{ 1, HEAP, "s" },
}
function W.Death(j, u)
	u = math.min(u, 1)
	local o = play(DEATH, u)
	local t = u * W.DeathDuration
	local strain = hold(u, 0.1, 0.18, 0.3, 0.36)
	o.soul += math.sin(t * 38) * 0.35 * strain
	o.w += V(math.sin(t * 44), 0, math.sin(t * 37)) * 2 * strain
	o.ring += math.sin(t * 13) * 24 * hold(u, 0.04, 0.12, 0.3, 0.4)
	o.jaw += math.sin(t * 40) * 5 * bump(u, 0.78, 0.94)
	-- the light in his eyes gutters before it goes
	o.eye = math.max(0, o.eye + math.sin(t * 60) * 0.25 * hold(u, 0.8, 0.84, 0.9, 0.96))
	W.Apply(j, o)
end

return W
