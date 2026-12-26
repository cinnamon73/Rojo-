--!nonstrict
--[[
	BonelingMoves — idle, sprint, club smash, climbing out of the ground, hit
	reaction and falling to bits, for the little skeletons the warlock raises.

	Badly put together and far too keen: the head sits loose on the neck and always
	arrives a moment after the rest. A pose says where the hips, feet, hands and
	club GO, in studs, and Apply bends the limbs to reach.

	Everything is rebuilt from RestC0 on every call, so nothing can drift.
]]
local PoseKit = require(script.Parent.PoseKit)
local Tools = require(script.Parent.GunGoblinMoves).Tools
local turn, reach, restOf, set = Tools.turn, Tools.reach, Tools.restOf, Tools.set
local bump, hold, wobble = PoseKit.bump, PoseKit.hold, PoseKit.wobble
local V, CF = Vector3.new, CFrame.new
local B = {}

local NEEDED = {
	"Pelvis", "Waist", "Head", "Jaw", "EyeGlow", "Wisp", "Rag", "ShoulderR", "ElbowR", "WristR", "Grip", "ShoulderL", "ElbowL", "WristL",
	"HipR", "KneeR", "AnkleR", "HipL", "KneeL", "AnkleL",
}
-- The sole, seen from the ankle, and the ground from the root.
local SOLE, TOE, HEEL = 0.2, 0.42, 0.13
local GROUND = -2

--[[
	p, pr    hips move and turn          w, h     waist and head turn
	hm       head lifted off the neck    jaw      degrees open
	G, A     club hand move, club aim    L, Lw    left hand move, wrist turn
	FL, FR   feet moves                  FLr, FRr feet turns
	c, f     rag, and the flame's lean   eye, fire sizes
	y        how far all of him is under the ground
	k        how much the hands ride the chest
	b        how much the feet ride the hips, for when he is off the ground
	g, Q, Qr how loose the club is, and where    s, S, Sr the same for the head
]]
local VECTORS = { "p", "pr", "w", "h", "hm", "G", "A", "L", "Lw", "FL", "FR", "FLr", "FRr", "c", "f", "Q", "Qr", "S", "Sr" }
local kit = PoseKit.new(VECTORS, { jaw = 0, eye = 1, fire = 1, y = 0, k = 0.85, b = 0, g = 0, s = 0 })
local make, play = kit.make, kit.play
local SIZED = { EyeGlow = "eye", Wisp = "fire" }
local shownOf = setmetatable({}, { __mode = "k" })

function B.Apply(j, o)
	local at = restOf(j, NEEDED)
	if not at then
		return
	end
	local function hang(parent, name, rotation)
		set(j, name, rotation)
		return parent * CF(at[name]) * rotation * CF(-at[name])
	end
	local function loosen(parent, name, rotation, where, facing, by)
		local placed = (parent * CF(at[name]) * rotation):Lerp(CF(where) * turn(facing), by)
		set(j, name, (parent * CF(at[name])):Inverse() * placed)
		return placed * CF(-at[name])
	end
	local sink = V(0, o.y, 0)
	j.Pelvis.C0 = CF(j.Pelvis:GetAttribute("RestC0").Position + sink + o.p) * turn(o.pr)
	local pelvis = CF(at.Pelvis + sink + o.p) * turn(o.pr) * CF(-at.Pelvis)
	local chest = hang(pelvis, "Waist", turn(o.w))
	local head = loosen(chest, "Head", CF(o.hm) * turn(o.h), o.S, o.Sr, o.s)
	hang(head, "Jaw", CFrame.Angles(math.rad(-o.jaw), 0, 0))
	hang(head, "EyeGlow", CF())
	hang(head, "Wisp", turn(o.f))
	hang(pelvis, "Rag", turn(o.c))

	local base = CF(sink)
	local ride = base:Lerp(pelvis, o.b)
	for _, s in ipairs({ "L", "R" }) do
		local sx = if s == "L" then -1 else 1
		local move, tilt = o["F" .. s], math.rad(o["F" .. s .. "r"].X)
		-- A tilted foot stands on its toes or heel, so the ankle has to rise.
		local rise = SOLE * math.cos(tilt) + (if tilt < 0 then TOE else HEEL) * math.abs(math.sin(tilt)) - SOLE
		move = V(move.X, math.max(move.Y, rise * (1 - o.b)), move.Z)
		local shin = reach(j, at, "Hip" .. s, "Knee" .. s, "Ankle" .. s, pelvis, ride * (at["Ankle" .. s] + move), ride.Rotation * V(sx * 0.35, 0, -1))
		set(j, "Ankle" .. s, shin:Inverse() * ride.Rotation * turn(o["F" .. s .. "r"]))
	end

	local carry, arm = base:Lerp(chest, o.k), chest.Rotation
	reach(j, at, "ShoulderL", "ElbowL", "WristL", chest, carry * (at.WristL + o.L), arm * V(-0.9, -0.4, 0.7))
	set(j, "WristL", turn(o.Lw))
	local aim = turn(o.A)
	local wrist = carry * (at.Grip + o.G) + aim * (at.WristR - at.Grip)
	local fore, real = reach(j, at, "ShoulderR", "ElbowR", "WristR", chest, wrist, arm * V(0.9, -0.4, 0.7))
	set(j, "WristR", fore:Inverse() * aim)
	loosen(CF(real) * aim * CF(-at.WristR), "Grip", CF(), o.Q, o.Qr, o.g)

	local shown = shownOf[j]
	if not shown then
		shown = {}
		shownOf[j] = shown
	end
	for name, field in pairs(SIZED) do
		local by = math.max(0, o[field])
		if math.abs((shown[name] or -1) - by) >= 0.03 then
			shown[name] = by
			local full = j[name]:GetAttribute("Full")
			j[name].Part1.Size = if name == "EyeGlow" then V(full.X, full.Y * math.max(0.03, by), full.Z) else full * math.max(0.03, by)
			j[name].Part1.Transparency = if by < 0.06 then 1 else 0
		end
	end
end

-- Hunched, knees bent, club on its way up already.
local STANCE = make({
	p = V(0, -0.13, 0.03), pr = V(-8, -10, 0), w = V(-9, -6, 0), h = V(15, 14, 0), G = V(0.04, 0.02, -0.04), A = V(-4, 0, -8), L = V(-0.06, 0.12, -0.12), Lw = V(10, 0, 0),
	FL = V(-0.1, 0, -0.14), FR = V(0.08, 0, 0.14), FLr = V(0, 14, 0), FRr = V(0, -18, 0), jaw = 4,
})

--========================================================================
-- Idle, eight seconds: jiggles, tests the club on his palm, and turns his head
-- further than a head should go
--========================================================================

function B.Idle(j, t)
	local o = make({}, STANCE)
	local jig = math.abs(math.sin(t * 5))
	o.p += V(math.sin(t * 2.5) * 0.03, -0.07 * jig, 0)
	o.h += V(math.sin(t * 5 * 2 - 0.9) * 3, math.sin(t * 1.3) * 8, math.sin(t * 2.5 - 0.5) * 5)
	o.hm += V(0, 0.035 * math.abs(math.sin(t * 5 - 0.6)), 0)
	o.G += V(0, math.sin(t * 10 - 0.8) * 0.03, 0)
	o.L += V(0, math.sin(t * 10 - 1.2) * 0.03, 0)
	o.c += V(math.sin(t * 5) * 5, 0, math.sin(t * 2.5) * 6)
	o.f += V(math.sin(t * 6) * 7, 0, math.sin(t * 4.3) * 9)
	o.fire += math.sin(t * 11) * 0.08 + math.sin(t * 6.7) * 0.06

	local c = t % 8
	local test = hold(c, 1, 1.35, 3, 3.35)
	local slap = bump(c, 1.4, 1.85) + bump(c, 1.9, 2.35) + bump(c, 2.4, 2.9)
	o.L += V(0.42, 0.16, -0.24) * test
	o.Lw += V(70, 0, -20) * test
	o.G += V(-0.42, 0.1 + slap * 0.3, -0.12) * test
	o.A += V(-34 + slap * 44, 26, 34) * test
	o.h += V(-20, 6, 0) * test
	o.jaw += slap * 12 * test

	local spin = PoseKit.smooth(math.clamp((c - 4.6) / 0.75, 0, 1))
	o.h += V(0, spin * 360, 0)
	o.hm += V(0, 0.16 * bump(c, 4.6, 5.35), 0)
	o.jaw += 22 * hold(c, 5.3, 5.4, 6.3, 6.5) * math.abs(math.sin(t * 13))
	o.p += V(0, -0.05, 0) * hold(c, 5.3, 5.4, 6.3, 6.5) * math.abs(math.sin(t * 13))
	o.eye *= 1 - 0.95 * (bump(c, 3.8, 3.95) + bump(c, 7.2, 7.35))
	B.Apply(j, o)
end

--========================================================================
-- Walk: a flat-out, bow-legged sprint with the club going round overhead
--========================================================================

B.StrideSeconds = 0.4
function B.Walk(j, t)
	local a = t / B.StrideSeconds * math.pi * 2
	local function foot(phase)
		local s, c = math.sin(a + phase), math.cos(a + phase)
		-- forward through the air, back along the ground
		return V(0, math.max(0, -s) * 0.44, c * 0.74), V(if s < 0 then -34 * -s + 8 * math.max(0, -c) else -24 * math.max(0, c), 0, 0)
	end
	local lp, lr = foot(0)
	local rp, rr = foot(math.pi)
	local bounce, sway, late = math.abs(math.sin(a)), math.sin(a), math.sin(a - 0.8)
	local o = make({
		p = V(sway * 0.05, -0.17 + bounce * 0.17, 0), pr = V(-20, sway * 13, sway * 6), w = V(-13 - bounce * 5, sway * -22, sway * -5),
		h = V(33 + math.sin(a * 2 - 1) * 8, sway * 8, late * 13), hm = V(0, 0.09 * math.max(0, math.sin(a * 2 - 1.2)), 0.02),
		G = V(-0.16 + sway * 0.1, 1.0 + bounce * 0.07, 0.12 + late * 0.12), A = V(34 + late * 24, 0, -20 + sway * 26),
		L = V(-0.16, 0.42 + late * 0.26, -0.42 + sway * 0.3), Lw = V(60 + late * 25, 0, 0),
		FL = lp + V(-0.06, 0, 0), FR = rp + V(0.06, 0, 0), FLr = lr + V(0, 10, 0), FRr = rr + V(0, -10, 0),
		c = V(24 + math.sin(a * 2) * 15, 0, sway * 10), f = V(42 + math.sin(a * 2 - 1) * 10, 0, late * -12),
		jaw = 12 + math.abs(math.sin(a - 0.5)) * 19, eye = 1.12, fire = 1.12 + math.sin(t * 17) * 0.1, k = 1,
	})
	B.Apply(j, o)
end

--========================================================================
-- Attack: leaps and brings the club down with both feet off the ground
--========================================================================

B.AttackDuration, B.AttackImpactPhase = 0.95, 0.5
local SMASH = {
	{ 0, STANCE, "s" },
	{ 0.2, make({ -- coils
		p = V(0, -0.36, 0.14), pr = V(-14, 18, 0), w = V(-12, 26, 0), h = V(24, -34, 0), G = V(0.1, 0.34, 0.5), A = V(58, 0, -26), L = V(0.1, 0.36, -0.44), Lw = V(50, 0, 0),
		FL = V(-0.14, 0, -0.3), FR = V(0.1, 0, 0.28), FRr = V(-24, -16, 0), c = V(8, 0, 0), f = V(-14, 0, 0), jaw = 9, k = 1 }, STANCE), "s" },
	{ 0.4, make({ -- right up, bent back like a bow
		p = V(0, 0.62, -0.18), pr = V(16, 4, 0), w = V(24, 4, 0), h = V(-10, -6, 0), hm = V(0, -0.02, 0), G = V(-0.34, 1.3, 0.3), A = V(82, 0, 6), L = V(0.32, 1.2, 0.1), Lw = V(90, 0, 0), b = 1,
		FL = V(-0.08, 0.3, 0.3), FR = V(0.08, 0.4, 0.44), FLr = V(-50, 8, 0), FRr = V(-60, -8, 0), c = V(-16, 0, 0), f = V(-20, 0, 0), jaw = 34, eye = 1.25, fire = 1.35, k = 1 }, STANCE), "o" },
	{ 0.5, make({ -- down
		p = V(0, -0.3, -0.42), pr = V(-32, -6, 0), w = V(-44, -8, 0), h = V(52, 10, 0), hm = V(0, 0.02, -0.04), G = V(-0.42, -0.02, -0.72), A = V(-80, 6, 0), L = V(0.44, -0.2, -0.5), Lw = V(20, 0, 0),
		FL = V(-0.2, 0, -0.5), FR = V(0.16, 0, 0.0), FLr = V(0, 12, 0), FRr = V(-20, -14, 0), c = V(40, 0, 0), f = V(46, 0, 0), jaw = 6, fire = 1.2, k = 0.4 }, STANCE), "i" },
	{ 0.6, make({ -- the club bounces and so does he
		p = V(0, -0.22, -0.38), pr = V(-26, -6, 0), w = V(-34, -8, 0), h = V(28, 10, 8), hm = V(0, 0.14, 0), G = V(-0.4, -0.02, -0.66), A = V(-48, 6, 4), L = V(0.4, 0, -0.46),
		FL = V(-0.2, 0, -0.5), FR = V(0.16, 0, 0.0), FLr = V(0, 12, 0), FRr = V(-20, -14, 0), c = V(-10, 0, 0), f = V(-20, 0, 0), jaw = 22, k = 0.4 }, STANCE), "o" },
	{ 0.72, make({ p = V(0, -0.27, -0.3), pr = V(-22, -4, 0), w = V(-26, -4, 0), h = V(38, 6, -5), G = V(-0.3, -0.18, -0.5), A = V(-52, 4, 0), L = V(0.2, 0, -0.3),
		FL = V(-0.18, 0, -0.42), FR = V(0.12, 0, 0.04), jaw = 5, k = 0.6 }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
function B.Attack(j, u)
	B.Apply(j, play(SMASH, u))
end

--========================================================================
-- Rise: the club comes up out of the circle, then the rest of him
--========================================================================

B.RiseDuration = 1.5
local UNDER = make({
	y = -4.6, p = V(0, -0.1, 0), G = V(-0.4, 1.35, 0.1), A = V(24, 0, 4), L = V(0.25, 1.35, 0.05), Lw = V(180, 0, 0), h = V(-4, 0, 0), w = V(0, 0, 0), pr = V(0, 0, 0), jaw = 10, k = 1, b = 1,
	FL = V(0, 0, 0), FR = V(0, 0, 0), FLr = V(-40, 0, 0), FRr = V(-40, 0, 0), fire = 0.4,
}, STANCE)
local RISE = {
	{ 0, UNDER, "s" },
	{ 0.2, make({ y = -3.2, A = V(18, 0, -12) }, UNDER), "o" }, -- just the club, having a look round
	{ 0.36, make({ y = -3.25, A = V(30, 40, 16) }, UNDER), "s" },
	{ 0.5, make({ -- drags his shoulders out
		y = -1.75, p = V(0, -0.1, 0), pr = V(-14, 8, 6), w = V(-16, 0, 8), h = V(30, -10, -8), G = V(0.1, 0.2, -0.3), A = V(-62, -20, 0), L = V(-0.24, 0.3, -0.3), Lw = V(60, 0, 0), jaw = 28, fire = 0.9 }, UNDER), "o" },
	{ 0.6, make({ y = -1.6, p = V(0, -0.1, 0), pr = V(-10, -10, -6), w = V(-10, 0, -8), h = V(26, 26, 8), G = V(0.12, 0.12, -0.3), A = V(-66, -20, 0), L = V(-0.24, 0.26, -0.3), Lw = V(60, 0, 0), jaw = 12, fire = 1 }, UNDER), "s" },
	{ 0.76, make({ -- pops free like a cork
		y = 0, p = V(0, 0.85, 0), pr = V(4, 0, 0), w = V(14, 0, 0), h = V(6, 0, 0), hm = V(0, 0.05, 0), G = V(-0.1, 1.0, 0), A = V(20, 0, -20), L = V(-0.2, 1.0, 0), Lw = V(120, 0, 0), FL = V(-0.12, 0.25, 0.1), FR = V(0.12, 0.3, 0.2), FLr = V(-40, 0, 0), FRr = V(-50, 0, 0),
		c = V(-24, 0, 0), jaw = 34, fire = 1.4, eye = 1.2 }, UNDER), "o" },
	{ 0.87, make({ p = V(0, -0.42, 0), pr = V(-12, 0, 0), w = V(-26, 0, 0), h = V(12, 0, 0), hm = V(0, 0.34, 0), G = V(0, -0.1, -0.1), L = V(-0.1, -0.05, -0.1), FL = V(-0.24, 0, -0.06), FR = V(0.24, 0, 0.04), c = V(30, 0, 0), jaw = 8, fire = 1.1 }, STANCE), "i" },
	{ 0.93, make({ p = V(0, -0.2, 0), h = V(8, 8, 0), hm = V(0, -0.03, 0), FL = V(-0.18, 0, -0.1), FR = V(0.18, 0, 0.1), jaw = 0 }, STANCE), "s" }, -- and the head lands on after
	{ 1, STANCE, "s" },
}
function B.Rise(j, u)
	local o = play(RISE, u)
	local shake = hold(u, 0.4, 0.48, 0.62, 0.7)
	o.w += V(0, math.sin(u * 95) * 7 * shake, 0)
	o.h += V(0, math.sin(u * 95 - 1) * -9 * shake, 0)
	B.Apply(j, o)
end

--========================================================================
-- Hit reaction: the head is knocked clean off its peg and drops back on
--========================================================================

B.FlinchSeconds = 0.42
local HURT = {
	{ 0, STANCE, "s" },
	{ 0.24, make({
		p = V(-0.04, 0, 0.22), pr = V(20, 18, 6), w = V(24, 20, 6), h = V(-26, 40, 22), hm = V(0.03, 0.3, 0.12), G = V(0.2, 0.42, 0.12), A = V(30, 0, -44), L = V(-0.2, 0.55, -0.1), Lw = V(60, 0, -30),
		FL = V(-0.12, 0.22, -0.34), FR = V(0.1, 0, 0.26), FLr = V(26, 10, 0), c = V(40, 0, 0), f = V(-36, 0, 0), jaw = 36, eye = 0.45, fire = 0.5, k = 1 }, STANCE), "o" },
	{ 0.55, make({ p = V(0, -0.28, 0.14), pr = V(-14, -4, 0), w = V(-18, -4, 0), h = V(6, 0, -10), hm = V(0, -0.03, 0), G = V(0, -0.1, 0), L = V(0, -0.04, 0), c = V(-8, 0, 0), f = V(20, 0, 0), jaw = 2, eye = 1.15 }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
function B.Flinch(j, u)
	B.Apply(j, play(HURT, u))
end

--========================================================================
-- Death: whatever was holding him together stops
--========================================================================

B.DeathDuration = 1.4
local BITS = make({
	p = V(0, -0.94, 0.12), pr = V(12, 14, 6), w = V(-80, 14, 0), G = V(0.3, -1.0, 0.5), A = V(-60, -30, -40), L = V(-0.45, -0.9, 0.5), Lw = V(0, 0, 60), k = 0,
	FL = V(-0.46, 0, -0.5), FR = V(0.52, 0, -0.34), FLr = V(0, 50, 0), FRr = V(0, -64, 0), c = V(70, 0, 0),
	Q = V(1.45, GROUND + 0.34, -0.5), Qr = V(-88, 34, 0), S = V(-0.3, GROUND + 0.18, -1.45), Sr = V(-4, 24, 11), g = 1, s = 1, jaw = 13, eye = 0, fire = 0,
}, STANCE)
local function bits(t)
	return make(t, BITS)
end
local DEATH = {
	{ 0, STANCE, "s" },
	{ 0.12, make({ -- knocked straight, all the joints apart
		p = V(0, 0.08, 0.3), pr = V(18, 12, 4), w = V(26, 10, 4), h = V(-20, 20, 14), hm = V(0, 0.36, 0.1), G = V(0.36, 0.7, 0.1), A = V(30, 0, -50), L = V(-0.4, 0.8, 0), Lw = V(90, 0, 0), FL = V(-0.2, 0.2, -0.3), FR = V(0.2, 0.1, 0),
		c = V(30, 0, 0), jaw = 38, eye = 1.4, fire = 1.7, k = 1, S = V(0, 0.9, 0.4), Sr = V(-20, 20, 14), Q = V(1.4, 0.4, -0.2), Qr = V(30, 0, -50) }, STANCE), "o" },
	{ 0.36, bits({ -- the body has gone; the head has not noticed
		p = V(0, -0.8, 0.12), w = V(-40, 14, 0), S = V(-0.04, 0.35, 0), Sr = V(0, 8, 0), Q = V(1.5, -0.9, -0.4), Qr = V(-20, 20, -20), jaw = 20, eye = 1, fire = 0.8, f = V(0, 0, 0) }), "i" },
	{ 0.5, bits({ S = V(-0.12, GROUND + 0.4, -0.5), Sr = V(-20, 14, 6), Q = V(1.46, GROUND + 0.36, -0.5), Qr = V(-86, 32, 0), jaw = 2, eye = 0.7, fire = 0.3 }), "i" },
	{ 0.64, bits({ S = V(-0.22, GROUND + 0.78, -1.05), Sr = V(-70, 18, 20), Q = V(1.45, GROUND + 0.6, -0.5), Qr = V(-80, 34, 6), jaw = 30, eye = 0.7 }), "o" },
	{ 0.76, bits({ S = V(-0.3, GROUND + 0.18, -1.4), Sr = V(-8, 24, 26), jaw = 2, eye = 0.7 }), "i" },
	{ 0.86, bits({ Sr = V(-4, 24, 6), jaw = 18, eye = 0.6 }), "s" },
	{ 1, BITS, "s" },
}
function B.Death(j, u)
	u = math.min(u, 1)
	local o = play(DEATH, u)
	o.jaw += math.sin(u * 110) * 5 * bump(u, 0.76, 0.96)
	o.eye = math.max(0, o.eye + math.sin(u * 160) * 0.3 * hold(u, 0.76, 0.8, 0.88, 0.95))
	B.Apply(j, o)
end

return B
