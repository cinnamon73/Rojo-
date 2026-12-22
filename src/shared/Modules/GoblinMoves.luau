--!nonstrict
--[[
	GoblinMoves — idle, run, cleaver slash and hit reaction for the sculpted goblin.

	Unlike the block rigs these poses are not joint angles. A pose says where the
	pelvis, hands and feet GO, in studs and degrees, and Apply solves the knees and
	elbows to reach. That is why feet stay planted and never need a ground clamp.

	Each limb is rebuilt from RestC0 every call, so nothing can drift. If any joint
	is missing Apply does nothing, which also makes this set safe for other rigs.
]]
local V, CF = Vector3.new, CFrame.new
local G = {}
local function rad3(v) return CFrame.Angles(0, math.rad(v.Y), 0) * CFrame.Angles(math.rad(v.X), 0, 0) * CFrame.Angles(0, 0, math.rad(v.Z)) end
local function rot(cf) return cf - cf.Position end
local function fromTo(a, b)
	a, b = a.Unit, b.Unit
	local d = a:Dot(b)
	if d > 0.99999 then return CF() end
	if d < -0.9999 then return CFrame.fromAxisAngle(math.abs(a.Y) < 0.9 and a:Cross(V(0, 1, 0)).Unit or V(1, 0, 0), math.pi) end
	return CFrame.fromAxisAngle(a:Cross(b).Unit, math.acos(math.clamp(d, -1, 1)))
end
local cache = setmetatable({}, { __mode = "k" })
local function rest(m) return m:GetAttribute("RestC0") or m.C0 end
local function geometry(j)
	local g = cache[j]
	if g then return g end
	g = { L = {}, R = {} }
	for _, s in ipairs({ "L", "R" }) do
		local q = g[s]
		q.thigh = rest(j["Knee" .. s]).Position - j["Hip" .. s].C1.Position
		q.shin = rest(j["Ankle" .. s]).Position - j["Knee" .. s].C1.Position
		q.upper = rest(j["Elbow" .. s]).Position - j["Shoulder" .. s].C1.Position
		q.fore = rest(j["Wrist" .. s]).Position - j["Elbow" .. s].C1.Position
	end
	g.pelvis = rest(j.Pelvis) * j.Pelvis.C1:Inverse()
	g.chest = g.pelvis * rest(j.Waist) * j.Waist.C1:Inverse()
	for _, s in ipairs({ "L", "R" }) do
		g[s].ankle = (g.pelvis * rest(j["Hip" .. s])).Position + g[s].thigh + g[s].shin
	end
	g.s = g.R.shin.Magnitude / 0.6458
	cache[j] = g
	return g
end
-- two-bone reach: returns the middle joint position
local function bend(a, t, la, lb, pole)
	local d = t - a
	local len = math.clamp(d.Magnitude, math.abs(la - lb) + 0.02, (la + lb) * 0.995)
	local dir = d.Unit
	local x = (la * la - lb * lb + len * len) / (2 * len)
	local h = math.sqrt(math.max(0, la * la - x * x))
	local side = pole - dir * pole:Dot(dir)
	side = side.Magnitude > 1e-4 and side.Unit or V(0, 0, -1)
	return a + dir * x + side * h, a + dir * len
end
local function limb(j, n1, n2, parent, v1, v2, target, pole)
	local m1, m2 = j[n1], j[n2]
	local r1, r2 = rest(m1), rest(m2)
	local base = parent * r1.Position
	local mid, tip = bend(base, target, v1.Magnitude, v2.Magnitude, pole)
	local pr = rot(parent)
	local q1 = fromTo(v1, pr:Inverse() * (mid - base))
	local w1 = pr * q1
	local q2 = fromTo(v2, w1:Inverse() * (tip - mid))
	m1.C0 = CF(r1.Position) * q1
	m2.C0 = CF(r2.Position) * q2
	return w1 * q2, tip
end
--[[ pose: p/pr pelvis move+turn, w waist, h head, L/R hand spots, Lw/Rw wrists,
     FL/FR feet moves, FLr/FRr feet turns, k how much hands ride the chest ]]
function G.Apply(j, o, drop)
	if not (j.Pelvis and j.Waist and j.Head and j.KneeL and j.KneeR and j.ElbowL and j.ElbowR and j.WristL and j.WristR and j.AnkleL and j.AnkleR and j.HipL and j.HipR and j.ShoulderL and j.ShoulderR) then return end
	local g = geometry(j)
	local s = g.s
	j.Pelvis.C0 = CF(rest(j.Pelvis).Position + o.p * s) * rad3(o.pr)
	local pelvis = j.Pelvis.C0 * j.Pelvis.C1:Inverse()
	j.Waist.C0 = CF(rest(j.Waist).Position) * rad3(o.w)
	local chest = pelvis * j.Waist.C0 * j.Waist.C1:Inverse()
	j.Head.C0 = CF(rest(j.Head).Position) * rad3(o.h)
	for _, q in ipairs({ { "L", -1 }, { "R", 1 } }) do
		local n, sx = q[1], q[2]
		local foot = g[n].ankle + o["F" .. n] * s
		local shin = limb(j, "Hip" .. n, "Knee" .. n, pelvis, g[n].thigh, g[n].shin, foot, V(sx * 0.35, 0, -1))
		j["Ankle" .. n].C0 = CF(rest(j["Ankle" .. n]).Position) * (shin:Inverse() * rad3(o["F" .. n .. "r"]))
		local spot = o[n] * s
		spot = spot:Lerp(chest * (g.chest:Inverse() * spot), o.k)
		limb(j, "Shoulder" .. n, "Elbow" .. n, chest, g[n].upper, g[n].fore, spot, rot(chest) * V(sx * 0.9, -0.55, 0.5))
		j["Wrist" .. n].C0 = CF(rest(j["Wrist" .. n]).Position) * rad3(o[n .. "w"])
	end
end
local Z = V(0, 0, 0)
local FIELDS = { "p", "pr", "w", "h", "L", "R", "Lw", "Rw", "FL", "FR", "FLr", "FRr" }
local function make(t, from) local o = {} for _, f in ipairs(FIELDS) do o[f] = t[f] or (from and from[f]) or Z end o.k = t.k or (from and from.k) or 0 return o end
local function mix(a, b, u) local o = {} for _, f in ipairs(FIELDS) do o[f] = a[f]:Lerp(b[f], u) end o.k = a.k + (b.k - a.k) * u return o end
G.Make, G.Mix = make, mix
local function smooth(t) return t * t * (3 - 2 * t) end
local EASE = { s = smooth, i = function(t) return t * t * t end, o = function(t) return 1 - (1 - t) ^ 3 end, l = function(t) return t end }

-- hunched, knees bent, one foot ahead, cleaver low and ready
G.Stance = make({ p = V(0, -0.2, 0.05), pr = V(-7, -10, 0), w = V(-15, -6, 0), h = V(20, 14, 0), L = V(-1.0, -0.3, -0.75), R = V(1.15, -0.45, -0.45), Lw = V(25, 0, 0), Rw = V(20, 20, 40), FL = V(-0.08, 0, -0.38), FR = V(0.12, 0, 0.3), FLr = V(0, 8, 0), FRr = V(0, -22, 0), k = 0.75 })

local function bump(t, a, b) if t < a or t > b then return 0 end return math.sin((t - a) / (b - a) * math.pi) end
function G.Idle(j, t, drop)
	local o = make({}, G.Stance)
	local br, sw = math.sin(t * 2.6), math.sin(t * 0.9)
	o.p += V(sw * 0.09, br * 0.025 - 0.02, 0)
	o.pr += V(0, sw * 3, sw * 1.5)
	o.w += V(br * 2.2, sw * -2, 0)
	o.L += V(0, br * 0.05, sw * 0.06)
	o.R += V(0, br * 0.06, -sw * 0.05)
	-- darting looks: snap, hold, snap
	local c = t % 6.4
	local look = c < 1.6 and 0 or c < 2.9 and 1 or c < 4.1 and -1 or 0
	local prev = c < 1.6 and 0 or c < 2.9 and 0 or c < 4.1 and 1 or -1
	local since = c < 1.6 and c + 2.3 or c < 2.9 and c - 1.6 or c < 4.1 and c - 2.9 or c - 4.1
	local a = prev + (look - prev) * EASE.o(math.clamp(since / 0.16, 0, 1))
	o.h += V(-br * 2 + math.abs(a) * 3, a * 30, a * -9)
	o.w += V(0, a * 7, 0)
	-- a nasty little cackle
	local g = bump(c, 4.7, 6.1)
	local sh = math.sin(t * 26) * g
	o.h += V(g * 14 + sh * 2.5, 0, 0)
	o.w += V(g * 6 + sh * 1.8, 0, 0)
	o.p += V(0, sh * 0.02, 0)
	o.R += V(0, g * 0.18 + sh * 0.04, 0)
	o.L += V(g * 0.15, g * 0.12 + sh * 0.04, 0)
	o.Rw += V(math.sin(t * 5.2) * 5 * (1 - g), 0, 0)
	G.Apply(j, o, drop)
end

-- a low, quick scurry. each foot is planted for part of the cycle and thrown forward for the rest
G.StepsPerSecond, G.Planted, G.Reach = 2.75, 0.4, 0.82
local function step(ph)
	ph %= 1
	local st, re = G.Planted, G.Reach
	if ph < st then
		local u = ph / st
		return V(0, 0, -re + 2 * re * u), V(-math.max(0, u - 0.6) * 60, 0, 0)
	end
	local u = (ph - st) / (1 - st)
	local e = smooth(u)
	return V(0, math.sin(u * math.pi) * 0.62 + 0.1 * math.sin(u * math.pi * 2), re - 2 * re * e), V(-52 * math.sin(math.min(1, u * 1.25) * math.pi) * (1 - u) - 24 * (1 - smooth(u)) + 14 * bump(u, 0.6, 1), 0, 0)
end
function G.Walk(j, t, drop)
	local ph = t * G.StepsPerSecond
	local a = ph * math.pi * 2
	local fl, flr = step(ph)
	local fr, frr = step(ph + 0.5)
	local sw = math.cos(a - 0.35)
	local bob = math.cos((a - G.Planted * math.pi) * 2)
	local o = make({
		p = V(-0.05 * math.sin(a), -0.2 - 0.09 * bob, 0), pr = V(-15, sw * 13, math.sin(a) * 4),
		w = V(-20 + bob * 3, -sw * 24, 0), h = V(33 - bob * 4, sw * 11, 0),
		L = V(-0.95, -0.15 + 0.2 * sw, -0.5 + sw * 0.75), R = V(1.35, 0.02 - 0.08 * sw, -0.1 - sw * 0.35),
		Lw = V(20, 0, 0), Rw = V(50 - 20 * sw, -5 - 15 * sw, 10 - 10 * sw), k = 0.8,
	})
	o.FL, o.FLr, o.FR, o.FRr = fl + V(0.12, 0, 0), flr, fr + V(-0.12, 0, 0), frr
	G.Apply(j, o, drop)
end

G.AttackDuration, G.AttackImpactPhase = 1.05, 0.48
local S = G.Stance
local KEYS = {
	{ 0, S, "s" },
	{ 0.2, make({ p = V(0.08, -0.42, 0.28), pr = V(0, -26, 0), w = V(4, -26, 4), h = V(4, 44, 0), L = V(-0.55, 0.1, -1.25), R = V(1.1, 1.15, 0.25), Lw = V(40, 0, 0), Rw = V(10, -60, -40), k = 0 }, S), "s" },
	{ 0.35, make({ p = V(0.05, -0.1, 0.1), pr = V(4, -30, 0), w = V(12, -30, 5), h = V(2, 50, 0), L = V(-0.5, 0.35, -1.35), R = V(0.95, 1.65, 0.2), Lw = V(50, 0, 0), Rw = V(5, -60, -50), FL = V(-0.08, 0.32, -0.55), FLr = V(18, 6, 0), FR = V(0.12, 0, 0.3), FRr = V(-16, -22, 0), k = 0 }, S), "s" },
	{ 0.48, make({ p = V(-0.05, -0.42, -0.55), pr = V(-18, 22, 0), w = V(-30, 24, 0), h = V(34, -26, 0), L = V(-1.35, 0.0, 0.25), R = V(0.0, -0.75, -1.95), Lw = V(-10, 0, 0), Rw = V(40, -60, -20), FL = V(-0.08, 0, -1.05), FLr = V(0, 4, 0), FR = V(0.12, 0.1, 0.35), FRr = V(-34, -20, 0), k = 0 }, S), "i" },
	{ 0.57, make({ p = V(-0.08, -0.52, -0.6), pr = V(-20, 32, 0), w = V(-32, 34, 0), h = V(36, -40, 0), L = V(-1.4, 0.05, 0.4), R = V(-0.75, -1.2, -1.5), Lw = V(-14, 0, 0), Rw = V(30, -40, 30), FL = V(-0.08, 0, -1.05), FLr = V(0, 4, 0), FR = V(0.12, 0.12, 0.35), FRr = V(-38, -20, 0), k = 0 }, S), "o" },
	{ 0.72, make({ p = V(-0.06, -0.46, -0.52), pr = V(-17, 28, 0), w = V(-26, 28, 0), h = V(32, -34, 0), L = V(-1.3, -0.05, 0.2), R = V(-0.6, -1.1, -1.45), Lw = V(0, 0, 0), Rw = V(28, -30, 32), FL = V(-0.08, 0, -1.05), FLr = V(0, 4, 0), FR = V(0.12, 0.08, 0.35), FRr = V(-28, -20, 0), k = 0 }, S), "s" },
	{ 1, S, "s" },
}
local function play(keys, u)
	for i = 2, #keys do
		if u <= keys[i][1] or i == #keys then
			local a, b = keys[i - 1], keys[i]
			return mix(a[2], b[2], EASE[b[3]](math.clamp((u - a[1]) / (b[1] - a[1]), 0, 1)))
		end
	end
end
function G.Attack(j, u, drop)
	local o = play(KEYS, u)
	o.FL += V(0, 0.22 * bump(u, 0.78, 0.98), 0)
	local shake = bump(u, 0.48, 0.62) * math.sin(u * 160)
	o.p += V(0, shake * 0.03, 0)
	G.Apply(j, o, drop)
end

-- knocked back, arms thrown up, one stumble step
local HIT = {
	{ 0, S, "s" },
	{ 0.2, make({ p = V(0.04, -0.08, 0.38), pr = V(14, 12, 5), w = V(20, 16, 6), h = V(-22, 10, 10), L = V(-1.45, 0.75, -0.55), R = V(1.55, 0.6, -0.35), Lw = V(-20, 0, 0), Rw = V(30, -60, -40), FL = V(-0.08, 0.16, -0.2), FLr = V(22, 8, 0), k = 0 }, S), "o" },
	{ 0.5, make({ p = V(0.02, -0.42, 0.34), pr = V(-4, 4, 2), w = V(-20, 4, 2), h = V(12, 0, 4), L = V(-1.15, 0.05, -0.8), R = V(1.3, -0.1, -0.5), k = 0 }, S), "s" },
	{ 1, S, "s" },
}
function G.Flinch(j, u, drop) G.Apply(j, play(HIT, u), drop) end
return G
