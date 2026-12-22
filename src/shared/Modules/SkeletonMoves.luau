--!nonstrict
--[[
	SkeletonMoves — idle, march, sword slash and hit reaction for the hooded skeleton.

	Poses use the same language as GoblinMoves (where the pelvis, hands and feet
	GO, not joint angles) and borrow only its limb solver. Every pose is its own:
	the goblin is quick and hunched, this one is stiff, upright and relentless.
]]
local GoblinMoves = require(script.Parent.GoblinMoves)
local V = Vector3.new
local make, mix, apply = GoblinMoves.Make, GoblinMoves.Mix, GoblinMoves.Apply
local S = {}

local function smooth(t) return t * t * (3 - 2 * t) end
local EASE = { s = smooth, i = function(t) return t * t * t end, o = function(t) return 1 - (1 - t) ^ 3 end }
local function bump(t, a, b) if t < a or t > b then return 0 end return math.sin((t - a) / (b - a) * math.pi) end

-- upright, shield up in front of the ribs, sword low and pointing at you
S.Stance = make({
	p = V(0, -0.12, 0), pr = V(-3, -18, 0), w = V(-6, -8, 0), h = V(6, 24, 0),
	L = V(-0.95, 0.1, -1.05), R = V(1.5, -0.35, -0.3), Lw = V(0, 0, 10), Rw = V(0, 30, -20),
	FL = V(-0.1, 0, -0.35), FR = V(0.15, 0, 0.35), FLr = V(0, 6, 0), FRr = V(0, -28, 0), k = 0.8,
})

function S.Idle(j, t, drop)
	local o = make({}, S.Stance)
	local sw = math.sin(t * 0.8)
	o.p += V(sw * 0.06, -0.015 + math.sin(t * 1.6) * 0.015, 0)
	o.pr += V(0, sw * 2, sw * 1.2)
	o.w += V(math.sin(t * 1.6) * 1.5, -sw * 2, 0)
	o.L += V(0, math.sin(t * 1.6 + 0.6) * 0.04, 0)
	o.R += V(0, math.sin(t * 1.6 + 1) * 0.05, 0)
	o.Rw += V(math.sin(t * 0.8 + 1) * 4, 0, 0)
	-- the skull slowly tips over, then clicks upright
	local c = t % 7
	local tip = c < 3.2 and smooth(math.clamp((c - 0.8) / 2.4, 0, 1)) or 1 - EASE.o(math.clamp((c - 3.2) / 0.14, 0, 1))
	o.h += V(tip * -5, tip * -8, tip * 20)
	-- a rattle runs up the bones
	local r = bump(c, 4.6, 5.7)
	local q = math.sin(t * 46) * r
	o.p += V(0, q * 0.018, 0)
	o.w += V(r * 4, q * 1.8, 0)
	o.h += V(r * -10, -q * 4, q * 2)
	o.L += V(q * 0.03, r * 0.1, 0)
	o.R += V(-q * 0.03, r * 0.12, 0)
	apply(j, o, drop)
end

-- a hard, even march: long steps, heavy heels, body barely bending
S.StepsPerSecond, S.Planted, S.Reach = 1.95, 0.46, 0.98
local function step(ph)
	ph %= 1
	local st, re = S.Planted, S.Reach
	if ph < st then
		local u = ph / st
		return V(0, 0, -re + 2 * re * u), V(16 * (1 - math.min(1, u * 5)) - 46 * math.max(0, u - 0.6), 0, 0)
	end
	local u = (ph - st) / (1 - st)
	return V(0, math.sin(u * math.pi) ^ 0.8 * 0.42, re - 2 * re * smooth(u)), V(-34 * math.sin(math.min(1, u * 1.3) * math.pi) * (1 - u) - 18 * (1 - smooth(u)) + 16 * smooth(u), 0, 0)
end
function S.Walk(j, t, drop)
	local ph = t * S.StepsPerSecond
	local a = ph * math.pi * 2
	local fl, flr = step(ph)
	local fr, frr = step(ph + 0.5)
	local sw = math.cos(a)
	-- sharp little drop as each heel lands
	local land = math.exp(-((ph * 2) % 1) * 5)
	local o = make({
		p = V(-0.07 * math.sin(a), -0.2 - 0.06 * land + 0.04 * math.cos(a * 2 + 2.4), 0), pr = V(-7, sw * 9, math.sin(a) * 3.5),
		w = V(-9 - land * 4, -sw * 15, -math.sin(a) * 3), h = V(14 + land * 7, sw * 6, math.sin(a - 0.8) * 7),
		L = V(-0.85, 0.15 - 0.05 * land, -1.1 + sw * 0.12), R = V(1.5, -0.35, -0.15 - sw * 0.45),
		Lw = V(0, -30 + 10 * sw, 15 - 5 * sw), Rw = V(20 - 10 * sw, -5 - 5 * sw, -20), k = 0.85,
	})
	o.FL, o.FLr, o.FR, o.FRr = fl + V(0.06, 0, 0), flr, fr + V(-0.06, 0, 0), frr
	apply(j, o, drop)
end

-- shield leads, sword cocks behind the shoulder, one long step into a flat slash
S.AttackDuration, S.AttackImpactPhase = 1.2, 0.5
local K = S.Stance
local KEYS = {
	{ 0, K, "s" },
	{ 0.24, make({ p = V(0.1, -0.24, 0.22), pr = V(2, -38, 0), w = V(4, -32, 0), h = V(2, 62, 0), L = V(-0.35, 0.35, -1.35), R = V(1.6, 0.75, 0.75), Lw = V(-10, 10, 60), Rw = V(-10, -70, 0), k = 0 }, K), "s" },
	{ 0.38, make({ p = V(0.1, -0.2, 0.18), pr = V(3, -44, 0), w = V(6, -38, 0), h = V(0, 72, 0), L = V(-0.3, 0.42, -1.4), R = V(1.5, 0.9, 0.95), FL = V(-0.1, 0.3, -0.6), FLr = V(16, 4, 0), Lw = V(0, 10, 60), Rw = V(-24, -100, -10), k = 0 }, K), "s" },
	{ 0.5, make({ p = V(-0.05, -0.36, -0.55), pr = V(-8, 24, 0), w = V(-12, 24, 0), h = V(16, -36, 0), L = V(-1.5, 0.2, -0.1), R = V(0.45, 0.2, -1.55), FL = V(-0.1, 0, -1.1), FR = V(0.15, 0.08, 0.35), FRr = V(-28, -24, 0), Lw = V(10, 0, 60), Rw = V(-72, -130, -40), k = 0 }, K), "i" },
	{ 0.6, make({ p = V(-0.1, -0.42, -0.6), pr = V(-9, 46, 0), w = V(-14, 42, 0), h = V(18, -66, 0), L = V(-1.55, 0.1, 0.35), R = V(-1.25, 0.05, -1.25), FL = V(-0.1, 0, -1.1), FR = V(0.15, 0.12, 0.35), FRr = V(-36, -24, 0), Lw = V(10, -10, 50), Rw = V(-32, -130, -20), k = 0 }, K), "o" },
	{ 0.76, make({ p = V(-0.08, -0.38, -0.52), pr = V(-8, 42, 0), w = V(-12, 38, 0), h = V(16, -58, 0), L = V(-1.45, 0.05, 0.2), R = V(-1.15, -0.05, -1.25), FL = V(-0.1, 0, -1.1), FR = V(0.15, 0.08, 0.35), FRr = V(-28, -24, 0), Lw = V(10, 0, 50), Rw = V(-32, -130, -20), k = 0 }, K), "s" },
	{ 1, K, "s" },
}
local function play(keys, u)
	for i = 2, #keys do
		if u <= keys[i][1] or i == #keys then
			local a, b = keys[i - 1], keys[i]
			return mix(a[2], b[2], EASE[b[3]](math.clamp((u - a[1]) / (b[1] - a[1]), 0, 1)))
		end
	end
end
function S.Attack(j, u, drop)
	local o = play(KEYS, u)
	o.FL += V(0, 0.2 * bump(u, 0.8, 0.98), 0)
	apply(j, o, drop)
end

-- skull snaps back, bones shake loose, then he pulls himself together
local HIT = {
	{ 0, K, "s" },
	{ 0.18, make({ p = V(0.03, -0.1, 0.32), pr = V(10, -8, 4), w = V(15, -20, 6), h = V(-30, 30, 22), L = V(-1.5, 0.45, -0.75), R = V(1.75, 0.35, 0), Lw = V(0, 0, 30), Rw = V(0, -50, -50), k = 0 }, K), "o" },
	{ 0.55, make({ p = V(0.02, -0.3, 0.26), pr = V(-4, -18, 1), w = V(-14, -8, 2), h = V(-6, 20, -12), L = V(-1.0, 0.0, -0.95), R = V(1.55, -0.3, -0.2), Lw = V(0, 10, 40), Rw = V(-10, 0, -20), k = 0 }, K), "s" },
	{ 1, K, "s" },
}
function S.Flinch(j, u, drop)
	local o = play(HIT, u)
	local r = math.sin(u * 60) * (1 - u) * math.min(1, u * 8)
	o.h += V(0, r * 5, r * 4)
	o.w += V(0, r * 2.5, 0)
	o.p += V(0, r * 0.025, 0)
	apply(j, o, drop)
end
return S
