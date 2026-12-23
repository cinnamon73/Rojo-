--!nonstrict
--[[
	MageMoves — idle, glide, cast, hit reaction and death for the skeleton mage.

	He hovers, so there are no feet to plant: the body floats, and the robe, legs,
	hat tip and spell book trail behind it. A pose says where the hips, the staff
	and the left hand GO, and Apply solves the elbows. Things that come loose when
	he dies (skull, staff) are placed directly, wherever the arm or neck is.

	Everything is rebuilt from RestC0 on every call, so nothing can drift. If a
	joint is missing Apply does nothing.
]]
local Tools = require(script.Parent.GunGoblinMoves).Tools
local turn, reach, set = Tools.turn, Tools.reach, Tools.set
local V, CF = Vector3.new, CFrame.new
local G = {}

local NEEDED = {
	"Hips", "Waist", "Head", "Jaw", "Hat", "HatTip", "EyeGlow", "ShoulderR", "ElbowR", "WristR", "Grip", "Orb",
	"ShoulderL", "ElbowL", "WristL", "SkirtF", "SkirtB", "SkirtR", "SkirtL", "LegR", "LegL", "Book", "Rune", "Bolt",
}

--[[
	p, pr    hips move and turn          w, h     waist and head turn
	G, A     staff hand move, staff aim  L, Lw    left hand move, wrist turn
	hm, hr   hat lift and tilt           ht       hat tip
	hem      robe: lean right, flare, lean forward, in degrees
	lL, lR   legs                        B, Br    book move and turn
	bp       the haunted skull, from where it forms
	Q, Qr    where a loose staff is      S, Sr    where a loose skull is
	jaw      degrees open                k        how much the hands ride the chest
	orb, eye, rune, bolt                 sizes, 1 is full
	spin     the rune, in turns          g, s     how loose the staff and skull are
]]
local VECTORS = { "p", "pr", "w", "h", "G", "A", "L", "Lw", "hm", "hr", "ht", "hem", "lL", "lR", "B", "Br", "bp", "Q", "Qr", "S", "Sr" }
local NUMBERS = { jaw = 0, k = 0.7, orb = 1, eye = 1, rune = 0, bolt = 0, spin = 0, g = 0, s = 0 }

local extras = setmetatable({}, { __mode = "k" })
local function extrasOf(j)
	local e = extras[j]
	if not e then
		e = { Shown = {}, light = j.Orb.Part1:FindFirstChildOfClass("PointLight") }
		for _, name in ipairs({ "Orb", "EyeGlow", "Rune", "Bolt" }) do
			e[name] = j[name]:GetAttribute("Full")
		end
		extras[j] = e
	end
	return e
end

local function sized(j, name, full, by, onlyTall)
	local part = j[name].Part1
	-- Resizing a mesh is not free, so skip changes nobody could see.
	local shown = extrasOf(j).Shown
	if math.abs((shown[name] or -1) - by) < 0.02 then
		return
	end
	shown[name] = by
	part.Size = if onlyTall then V(full.X, math.max(0.02, full.Y * by), full.Z) else full * math.max(0.01, by)
	part.Transparency = if by < 0.06 then 1 else 0
end

function G.Apply(j, o)
	local at = Tools.restOf(j, NEEDED)
	if not at then
		return
	end
	local function hang(parent, name, rotation)
		set(j, name, rotation)
		return parent * CF(at[name]) * rotation * CF(-at[name])
	end
	-- Puts a joint somewhere of its own, `by` of the way from where it hangs.
	local function loosen(parent, name, rotation, where, facing, by)
		local held = parent * CF(at[name]) * rotation
		local placed = held:Lerp(CF(where) * turn(facing), by)
		local own = (parent * CF(at[name])):Inverse() * placed
		set(j, name, own)
		return placed * CF(-at[name])
	end

	local hips = hang(CF(o.p), "Hips", turn(o.pr))
	j.Hips.C0 = CF(o.p) * j.Hips.C0
	local chest = hang(hips, "Waist", turn(o.w))
	local skull = loosen(chest, "Head", turn(o.h), o.S, o.Sr, o.s)
	hang(skull, "Jaw", CFrame.Angles(math.rad(-o.jaw), 0, 0))
	hang(skull, "EyeGlow", CF())
	local hat = hang(skull, "Hat", CF(o.hm) * turn(o.hr))
	hang(hat, "HatTip", turn(o.ht))

	-- Each panel swings out with the flare and leans with the hem, but not
	-- through the legs behind it.
	local x, flare, z = o.hem.X, o.hem.Y, o.hem.Z
	set(j, "SkirtF", turn(V(math.max(flare + z, -16), 0, x * 0.5)))
	set(j, "SkirtB", turn(V(math.min(-flare + z, 16), 0, x * 0.5)))
	set(j, "SkirtR", turn(V(z * 0.7, 0, math.max(flare + x, -14))))
	set(j, "SkirtL", turn(V(z * 0.7, 0, math.min(-flare + x, 14))))
	set(j, "LegL", turn(o.lL))
	set(j, "LegR", turn(o.lR))

	local carry = hips:Lerp(chest, o.k)
	local arm = chest.Rotation
	reach(j, at, "ShoulderL", "ElbowL", "WristL", chest, carry * (at.WristL + o.L), arm * V(-0.8, -0.5, 0.5))
	set(j, "WristL", turn(o.Lw))
	local aim = turn(o.A)
	local wrist = carry * (at.Grip + o.G) + aim * (at.WristR - at.Grip)
	local fore, real = reach(j, at, "ShoulderR", "ElbowR", "WristR", chest, wrist, arm * V(0.8, -0.5, 0.5))
	set(j, "WristR", fore:Inverse() * aim)
	loosen(CF(real) * aim * CF(-at.WristR), "Grip", CF(), o.Q, o.Qr, o.g)
	set(j, "Orb", CF())

	j.Book.C0 = CF(o.B) * j.Book:GetAttribute("RestC0") * turn(o.Br)
	j.Rune.C0 = j.Rune:GetAttribute("RestC0") * CFrame.Angles(0, 0, o.spin * math.pi * 2)
	j.Bolt.C0 = CF(at.Rune + o.bp)

	local e = extrasOf(j)
	sized(j, "Orb", e.Orb, o.orb)
	sized(j, "EyeGlow", e.EyeGlow, o.eye, true)
	sized(j, "Rune", e.Rune, o.rune)
	sized(j, "Bolt", e.Bolt, o.bolt)
	if e.light then
		-- Only while he casts. A crowd all glowing at once turns white.
		e.light.Enabled = o.rune > 0.05
		e.light.Brightness = 0.9 * o.rune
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

local STANCE = make({
	pr = V(-2, -8, 0), w = V(-5, 4, 0), h = V(5, 5, 0), A = V(-5, 0, -4), hem = V(0, 5, -2),
	lL = V(-10, 0, 0), lR = V(-4, 0, 0),
})

-- The slow drift of something held up by magic, on top of any pose.
local function float(o, t, much)
	local rise, side = math.sin(t * 1.9), math.sin(t * 1.1)
	o.p += V(side * 0.08, rise * 0.13, 0) * much
	o.pr += V(math.sin(t * 1.4) * 1.5, side * 3, side * -2.5) * much
	o.hem += V(math.sin(t * 1.1 - 0.8) * -5, math.sin(t * 1.9 - 1.6) * -4, math.sin(t * 2.3) * 2.5) * much
	o.lL += V(math.sin(t * 1.5) * 8, 0, 0) * much
	o.lR += V(math.sin(t * 1.5 - 1.3) * 8, 0, 0) * much
	o.ht += V(math.sin(t * 1.9 - 1.2) * 7, 0, math.sin(t * 1.1 - 1) * 8) * much
	o.B += V(math.sin(t * 1.3) * 0.05, math.sin(t * 1.9 - 0.9) * 0.12, math.cos(t * 1.3) * 0.05) * much
	o.Br += V(math.sin(t * 1.6) * 5, math.sin(t * 0.9) * 6, math.sin(t * 1.2) * 4) * much
	o.G += V(0, rise * -0.05, 0) * much
	o.L += V(0, math.sin(t * 1.9 - 0.6) * 0.05, 0) * much
end

--========================================================================
-- Idle: drifting, reading, and a private joke
--========================================================================

function G.Idle(j, t)
	local o = make({}, STANCE)
	float(o, t, 1)
	o.orb = 1 + math.sin(t * 3) * 0.08
	local c = t % 9
	-- reads: the head follows the lines, the hand turns the page
	local read = hold(c, 0.5, 0.95, 3.4, 3.8)
	o.h += V(-13, 27 + math.sin(t * 3.2) * 6, 3) * read
	o.w += V(-3, 9, 0) * read
	o.B += V(0.22, 0.05, 0.05) * read
	o.jaw += read * (3 + math.abs(math.sin(t * 11)) * 5)
	local page = bump(c, 2.3, 2.95)
	o.L += V(0.34, 0.42, -0.05) * page
	o.Lw += V(-20, 0, 35) * page
	o.Br += V(0, 0, -14) * page
	-- cackles: thrown back, teeth clacking
	local laugh = hold(c, 5, 5.3, 6.5, 6.9)
	local shake = math.sin(t * 30) * laugh
	o.h += V(15 + shake * 3, -4, -6) * laugh
	o.w += V(7 + shake * 2.5, 0, 0) * laugh
	o.jaw += laugh * (11 + math.sin(t * 30) * 10)
	o.G += V(0.05, 0.16 + shake * 0.04, 0) * laugh
	o.ht += V(shake * 9, 0, 0)
	o.eye -= laugh * 0.35
	local blink = bump(c, 4.3, 4.46) + bump(c, 7.6, 7.76)
	o.eye *= 1 - blink * 0.95
	G.Apply(j, o)
end

--========================================================================
-- Walk: a swooping glide, everything streaming out behind
--========================================================================

function G.Walk(j, t)
	local a = t * 5.2
	local weave, surge = math.sin(a * 0.5), math.sin(a)
	local late, later = math.sin(a * 0.5 - 0.7), math.sin(a - 1.1)
	local flap = math.sin(t * 15)
	local o = make({
		p = V(weave * 0.17, 0.1 + surge * 0.13, 0), pr = V(-19 - surge * 4, weave * -5, weave * -9),
		w = V(-7 + later * 3, weave * 7, weave * 3), h = V(23 + surge * 3, weave * -3, weave * 6),
		G = V(-0.02, 0.12 + later * 0.07, -0.16), A = V(-24 + later * 5, 4, -7 + late * 5),
		L = V(-0.2, 0.1 - later * 0.1, 0.5), Lw = V(-25, 0, -12),
		hem = V(late * -11, 12 + later * 5, -34 + later * 7 + flap * 2.5),
		lL = V(-42 + later * 10 + flap * 1.5, 0, -3), lR = V(-34 - later * 10, 0, 3),
		hr = V(-3, 0, 0), ht = V(-17 + later * 11 + flap * 3, 0, late * -13),
		B = V(-0.22 + late * -0.1, -0.12 + later * 0.14, 0.62), Br = V(12 + later * 9, -12, late * 13),
		jaw = 5 + math.max(0, later) * 6, orb = 1.06 + surge * 0.08, k = 0.8,
	})
	G.Apply(j, o)
end

--========================================================================
-- Attack: reads the words, lifts the staff, a circle opens and a skull is born
--========================================================================

G.AttackDuration, G.AttackImpactPhase = 1.6, 0.6
local CAST = {
	{ 0, STANCE, "s" },
	{ 0.16, make({ -- winds back over the book
		p = V(0.08, -0.16, 0.12), pr = V(3, -22, 3), w = V(-9, -10, 2), h = V(-5, 34, 4), G = V(0.12, -0.08, 0.32), A = V(16, 0, -14),
		L = V(0.14, 0.12, -0.12), Lw = V(-12, 0, 20), hem = V(8, 9, 8), lL = V(-18, 0, 0), lR = V(6, 0, 0), ht = V(10, 0, 8),
		B = V(0.32, -0.05, -0.1), Br = V(4, 12, 0), jaw = 9, orb = 0.75, eye = 0.7, k = 0.8 }, STANCE), "s" },
	{ 0.4, make({ -- rises, staff high, the circle opens
		p = V(0, 0.42, 0.18), pr = V(9, 6, 0), w = V(9, 6, 0), h = V(-3, -9, 0), G = V(0.02, 0.86, 0.02), A = V(9, 0, -9),
		L = V(-0.32, 0.62, -0.05), Lw = V(28, 0, -22), hem = V(0, 26, -4), lL = V(-24, 0, -5), lR = V(-14, 0, 6), hr = V(4, 0, 0), ht = V(-16, 0, 0),
		B = V(-0.36, 0.34, 0.06), Br = V(-12, -6, -10), jaw = 24, orb = 1.35, eye = 1.25, rune = 0.92, spin = 0.35, bolt = 0.45, k = 0.8 }, STANCE), "o" },
	{ 0.54, make({
		p = V(0, 0.5, 0.26), pr = V(12, 8, 0), w = V(12, 8, 0), h = V(-6, -12, 0), G = V(0.04, 0.92, 0.12), A = V(18, 0, -10),
		L = V(-0.36, 0.68, 0.02), Lw = V(32, 0, -26), hem = V(0, 32, -2), lL = V(-28, 0, -6), lR = V(-18, 0, 7), hr = V(6, 0, 0), ht = V(-20, 0, 0),
		B = V(-0.4, 0.42, 0.1), Br = V(-16, -8, -12), jaw = 29, orb = 1.5, eye = 1.35, rune = 1, spin = 0.62, bolt = 1, k = 0.8 }, STANCE), "s" },
	{ 0.6, make({ -- drives it through
		p = V(0.02, 0.06, -0.36), pr = V(-17, 14, -3), w = V(-15, 17, 0), h = V(22, -25, 0), G = V(-0.34, 0.5, -0.52), A = V(-58, 3, 0),
		L = V(-0.36, 0.1, 0.46), Lw = V(-20, 0, -20), hem = V(0, 18, -24), lL = V(-34, 0, 0), lR = V(-26, 0, 0), ht = V(18, 0, 0),
		B = V(-0.3, 0.05, 0.2), Br = V(10, 0, -10), jaw = 34, orb = 1.6, eye = 1.4, rune = 1.12, spin = 0.8, bolt = 1.05, bp = V(0, 0, -0.5), k = 0.6 }, STANCE), "i" },
	{ 0.605, make({
		p = V(0.02, 0.06, -0.36), pr = V(-17, 14, -3), w = V(-15, 17, 0), h = V(22, -25, 0), G = V(-0.34, 0.5, -0.52), A = V(-58, 3, 0),
		L = V(-0.36, 0.1, 0.46), Lw = V(-20, 0, -20), hem = V(0, 18, -24), lL = V(-34, 0, 0), lR = V(-26, 0, 0), ht = V(18, 0, 0),
		B = V(-0.3, 0.05, 0.2), Br = V(10, 0, -10), jaw = 34, orb = 1.6, eye = 1.4, rune = 1.12, spin = 0.8, bp = V(0, 0, -0.5), k = 0.6 }, STANCE), "s" },
	{ 0.7, make({ -- thrown back by it
		p = V(0.02, 0.1, 0.34), pr = V(8, 4, 2), w = V(6, 6, 0), h = V(2, -6, -3), G = V(-0.14, 0.42, -0.08), A = V(-26, 0, -4),
		L = V(-0.28, 0.12, 0.2), hem = V(0, 14, 20), lL = V(16, 0, 0), lR = V(22, 0, 0), ht = V(-22, 0, 0), B = V(-0.2, -0.16, 0.12), Br = V(14, 0, 6),
		jaw = 12, orb = 0.7, rune = 0, spin = 1.1, bp = V(0, 0, -0.5) }, STANCE), "o" },
	{ 0.85, make({ p = V(0, -0.08, 0.1), h = V(9, 4, 5), hem = V(0, 2, -8), ht = V(8, 0, 4), jaw = 7, orb = 0.85, spin = 1.2 }, STANCE), "s" },
	{ 1, make({ spin = 1.2 }, STANCE), "s" },
}
function G.Attack(j, u)
	local o = play(CAST, u)
	local strain = math.sin(u * 210) * hold(u, 0.32, 0.5, 0.56, 0.575)
	o.G += V(strain * 0.02, strain * 0.03, 0)
	o.A += V(strain * 1.5, 0, strain * 1.5)
	o.h += V(0, 0, strain * 1.5)
	o.jaw += math.sin(u * 95) * 4 * hold(u, 0.12, 0.2, 0.5, 0.56)
	o.hem += V(math.sin(u * 60) * 3, 0, math.sin(u * 72) * 3) * hold(u, 0.25, 0.4, 0.55, 0.6)
	G.Apply(j, o)
end

--========================================================================
-- Hit reaction: jaw drops, hat jumps, book fumbled
--========================================================================

local HURT = {
	{ 0, STANCE, "s" },
	{ 0.18, make({
		p = V(-0.05, 0.12, 0.5), pr = V(21, 14, 7), w = V(17, 15, 6), h = V(-27, 20, 13), G = V(0.26, 0.42, 0.05), A = V(24, 0, -26),
		L = V(-0.42, 0.62, -0.3), Lw = V(24, 0, -30), hem = V(6, 14, 34), lL = V(42, 0, -8), lR = V(30, 0, 8),
		hm = V(0, 0.5, 0.1), hr = V(-16, 0, 10), ht = V(-30, 0, 14), B = V(-0.3, 0.5, 0.1), Br = V(-40, 10, 30), jaw = 36, eye = 0.4, orb = 0.5, k = 0.3 }, STANCE), "o" },
	{ 0.5, make({
		p = V(0, -0.24, 0.34), pr = V(-7, 4, 0), w = V(-13, 4, 0), h = V(4, -5, -6), G = V(0.05, -0.1, 0.05), A = V(-10, 0, 3),
		L = V(0.02, -0.14, -0.1), hem = V(-5, 2, -16), lL = V(-22, 0, 0), lR = V(-18, 0, 0), hr = V(6, 0, -7), ht = V(16, 0, -10),
		B = V(-0.05, -0.5, 0.05), Br = V(14, 0, -16), jaw = 4, eye = 1.2, orb = 1.2 }, STANCE), "s" },
	{ 0.76, make({ p = V(0, 0.08, 0.1), h = V(9, 6, 3), hem = V(0, 8, 4), hr = V(-2, 0, 2), ht = V(-6, 0, 4), B = V(0, 0.12, 0), jaw = 6 }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
function G.Flinch(j, u)
	G.Apply(j, play(HURT, u))
end

--========================================================================
-- Death: the magic goes out and the bones remember they are only bones
--========================================================================

G.DeathDuration = 1.9
local GROUND = -2.554
local HEAP = {
	p = V(0, -1.34, 0.35), pr = V(14, 8, 3), w = V(-44, 6, 8), G = V(0.22, -1.05, -0.42), A = V(-60, -30, -50), L = V(-0.3, -1.15, -0.25), Lw = V(0, 20, 180),
	hem = V(0, 62, 0), lL = V(74, 14, 0), lR = V(66, -18, 0), g = 1, s = 1, jaw = 16, orb = 0.55, eye = 0, k = 0.5,
	Q = V(2.3, GROUND + 0.22, -0.55), Qr = V(-90, 24, 0), S = V(-0.35, GROUND + 0.2, -1.75), Sr = V(-7, 16, 13),
	hr = V(7, 12, -9), ht = V(12, 0, -12), B = V(-0.35, -3.12, 0.1), Br = V(38, 18, 180),
}
local function heap(t)
	return make(t, HEAP)
end
local DEATH = {
	{ 0, make({}, STANCE), "s" },
	{ 0.09, make({ -- the hit
		p = V(-0.03, 0.2, 0.42), pr = V(16, 10, 4), w = V(18, 10, 4), h = V(-20, 12, 8), G = V(0.3, 0.5, 0), A = V(16, 0, -24), L = V(-0.45, 0.7, -0.3), Lw = V(24, 0, -30),
		hem = V(4, 18, 30), lL = V(34, 0, 0), lR = V(26, 0, 0), hm = V(0, 0.3, 0), hr = V(-10, 0, 6), ht = V(-22, 0, 8), B = V(-0.2, 0.4, 0), Br = V(-24, 0, 20),
		jaw = 32, orb = 1.5, eye = 1.4, k = 0.3 }, STANCE), "o" },
	{ 0.24, make({ -- hangs there while the light dies
		p = V(0, 0.34, 0.45), pr = V(10, 12, 2), w = V(8, 8, 2), h = V(8, 8, -4), G = V(0.2, 0.3, 0.05), A = V(8, 0, -18), L = V(-0.3, 0.2, -0.1),
		hem = V(0, 12, 6), lL = V(4, 0, 0), lR = V(-6, 0, 0), hm = V(0, 0.05, 0), ht = V(8, 0, 0), B = V(-0.2, 0.2, 0), Br = V(-8, 0, 8),
		jaw = 20, orb = 0.5, eye = 0.25, k = 0.5, Q = V(2.0, -0.2, -0.75), Qr = V(4, 0, -20), S = V(0, 1.5, 0.3) }, STANCE), "s" },
	{ 0.38, heap({ -- drops like a sack; the head gets left behind
		pr = V(6, 10, 0), w = V(-26, 8, 4), L = V(-0.5, -0.5, -0.2), Lw = V(0, 10, 60), G = V(0.4, -0.45, -0.2), hem = V(0, 74, 0), lL = V(56, 10, 0), lR = V(48, -12, 0),
		S = V(-0.05, 0.75, -0.25), Sr = V(18, 10, -8), hm = V(0.05, 0.75, 0.1), hr = V(-12, 20, 12), ht = V(-34, 0, 0), jaw = 30, orb = 0.55,
		Q = V(1.95, -1.1, -0.7), Qr = V(-22, 10, -14), B = V(-0.25, -1.9, 0.05), Br = V(-10, 10, 100) }), "i" },
	{ 0.5, heap({ -- skull hits the floor, hat still on its way down
		p = V(0, -1.3, 0.35), S = V(-0.2, GROUND + 0.12, -1.15), Sr = V(-24, 12, 6), hm = V(0.15, 1.75, 0.15), hr = V(10, 60, -16), ht = V(-26, 0, 10), jaw = 4, hem = V(0, 58, 0),
		Q = V(2.2, GROUND + 0.3, -0.62), Qr = V(-86, 22, 0) }), "i" },
	{ 0.6, heap({ -- one bounce
		S = V(-0.3, GROUND + 0.85, -1.5), Sr = V(-14, 15, 26), hm = V(0.22, 0.85, 0.1), hr = V(-10, 120, 14), ht = V(-20, 0, -10), jaw = 26,
		Q = V(2.28, GROUND + 0.42, -0.57), Qr = V(-83, 24, 4) }), "o" },
	{ 0.7, heap({ S = V(-0.35, GROUND + 0.2, -1.75), Sr = V(-10, 16, 20), hm = V(0.1, 0.62, 0.05), hr = V(8, 200, -10), jaw = 3 }), "i" },
	{ 0.82, heap({ hr = V(4, 356, -13), ht = V(20, 0, -16), jaw = 20 }), "i" },
	{ 0.9, heap({ hr = V(8, 370, -7), ht = V(6, 0, -8), jaw = 13 }), "s" },
	{ 1, heap({ hr = V(7, 372, -9) }), "s" },
}
function G.Death(j, u)
	local o = play(DEATH, math.min(u, 1))
	-- The light gutters before it goes.
	local gutter = hold(u, 0.09, 0.12, 0.26, 0.32)
	o.eye = math.max(0, o.eye + math.sin(u * 230) * 0.35 * gutter)
	o.orb += math.sin(u * 190) * 0.25 * gutter
	o.jaw += math.sin(u * 150) * 6 * bump(u, 0.62, 0.95)
	G.Apply(j, o)
end

return G
