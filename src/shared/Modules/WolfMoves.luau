--!nonstrict
--[[
	WolfMoves — idle, gallop, lunging bite and hit reaction for the sculpted wolf.

	The wolf is one skin on a set of Bones. A pose says where the trunk is, where
	each PAW is, and what the head is doing; Apply bends the legs to reach the
	paws. A paw that is planted therefore stays planted however the body moves.

	He has two tails. They hang from the rump and swing freely of the legs.

	Everything is in studs from the middle of the body, facing -Z, and is rebuilt
	from the rest layout every call, so nothing can drift.
]]
local V, CF, ANG = Vector3.new, CFrame.new, CFrame.Angles
local rad, sin, cos, pi = math.rad, math.sin, math.cos, math.pi
local M = {}

-- Bone name -> { parent, rest position }. The rig is built from this same table.
local BONES = {
	Core = { nil, V(0, 0.15, 0.2) },
	Hips = { "Core", V(0, 0.2, 0.75) },
	Chest = { "Core", V(0, 0.2, -0.45) },
	Neck = { "Chest", V(0, 0.45, -1.05) },
	Head = { "Neck", V(0, 0.8, -1.65) },
	Jaw = { "Head", V(0, 0.55, -2.02) },
}
for _, s in ipairs({ { "L", -1 }, { "R", 1 } }) do
	local n, x = s[1], s[2]
	BONES["Ear" .. n] = { "Head", V(x * 0.4, 1.42, -1.9) }
	BONES["FUp" .. n] = { "Chest", V(x * 0.65, 0, -1.05) }
	BONES["FLo" .. n] = { "FUp" .. n, V(x * 0.7, -0.75, -0.98) }
	BONES["FPaw" .. n] = { "FLo" .. n, V(x * 0.7, -1.62, -1.3) }
	BONES["BUp" .. n] = { "Hips", V(x * 0.62, 0, 1) }
	BONES["BLo" .. n] = { "BUp" .. n, V(x * 0.72, -0.62, 0.75) }
	BONES["BHock" .. n] = { "BLo" .. n, V(x * 0.72, -1.12, 1.48) }
	BONES["BPaw" .. n] = { "BHock" .. n, V(x * 0.84, -1.78, 1.42) }
	BONES["TailA" .. n] = { "Hips", V(x * 0.38, 0.45, 1.65) }
	BONES["TailB" .. n] = { "TailA" .. n, V(x * 0.72, -0.5, 1.95) }
	BONES["TailC" .. n] = { "TailB" .. n, V(x * 0.92, -1.1, 2.25) }
end
M.Bones = BONES
local function at(n) return BONES[n][2] end

local function rot(r) return ANG(rad(r.X), rad(r.Y), rad(r.Z)) end
-- turn that carries one limb direction onto another without twisting it
local function basis(v, side)
	local y = -v.Unit
	local x = (side - y * side:Dot(y)).Unit
	return CFrame.fromMatrix(Vector3.zero, x, y)
end
local function swing(from, to, side)
	return basis(to, side) * basis(from, V(1, 0, 0)):Inverse()
end
-- where the middle joint goes: `bend` is the way it points
local function middle(a, b, la, lb, bend)
	local d = b - a
	local len = math.clamp(d.Magnitude, math.abs(la - lb) + 0.02, la + lb - 0.004)
	local u = d.Unit
	local along = (la * la - lb * lb + len * len) / (2 * len)
	local out = math.sqrt(math.max(0, la * la - along * along))
	return a + u * along + (bend - u * bend:Dot(u)).Unit * out
end

function M.Solve(o)
	local W = {}
	local function hang(n, r)
		local b = BONES[n]
		local p = b[1] and W[b[1]] or CF()
		local off = b[1] and b[2] - at(b[1]) or b[2]
		W[n] = p * CF(off) * r
	end
	hang("Core", rot(o.r))
	W.Core = CF(o.p) * W.Core
	hang("Hips", rot(o.hips))
	hang("Chest", rot(o.chest))
	hang("Neck", rot(o.neck))
	hang("Head", rot(o.head))
	hang("Jaw", ANG(rad(-o.jaw), 0, 0))
	hang("EarL", ANG(rad(o.ear), 0, rad(-o.ear * 0.2)))
	hang("EarR", ANG(rad(o.ear * (1 - o.twitch)), 0, rad(o.ear * 0.2 + o.twitch * 14)))

	for _, s in ipairs({ { "L", -1 }, { "R", 1 } }) do
		local n, x = s[1], s[2]
		-- front leg
		local up, lo, paw = at("FUp" .. n), at("FLo" .. n), at("FPaw" .. n)
		local la, lb = (lo - up).Magnitude, (paw - lo).Magnitude
		local side = W.Chest.RightVector
		local goal = paw + o["F" .. n]
		local top = W.Chest * (up - at("Chest"))
		-- the shoulder blade slides, which is where a wolf gets its reach
		local far = (goal - top).Magnitude - (la + lb) * 0.985
		if far > 0 then top += (goal - top).Unit * math.min(far, 0.45) end
		goal = top + (goal - top).Unit * math.min((goal - top).Magnitude, la + lb - 0.004)
		local mid = middle(top, goal, la, lb, W.Chest:VectorToWorldSpace(V(x * 0.12, 0, 1)))
		W["FUp" .. n] = CF(top) * swing(lo - up, mid - top, side)
		W["FLo" .. n] = CF(mid) * swing(paw - lo, goal - mid, side)
		W["FPaw" .. n] = CF(goal) * ANG(rad(o["f" .. n]), 0, 0)
		-- back leg: the long foot tips up onto its toes as the paw trails behind
		local hu, hl, hh, hp = at("BUp" .. n), at("BLo" .. n), at("BHock" .. n), at("BPaw" .. n)
		local hs = W.Hips.RightVector
		local toe = hp + o["B" .. n]
		local ha, hb = (hl - hu).Magnitude, (hh - hl).Magnitude
		local ht = W.Hips * (hu - at("Hips"))
		local foot = ANG(rad(-o["b" .. n]), 0, 0)
		local hock = toe + foot * (hh - hp)
		local over = (hock - ht).Magnitude - (ha + hb) * 0.985
		if over > 0 then ht += (hock - ht).Unit * math.min(over, 0.3) end
		hock = ht + (hock - ht).Unit * math.min((hock - ht).Magnitude, ha + hb - 0.004)
		local knee = middle(ht, hock, ha, hb, W.Hips:VectorToWorldSpace(V(x * 0.1, 0, -1)))
		W["BUp" .. n] = CF(ht) * swing(hl - hu, knee - ht, hs)
		W["BLo" .. n] = CF(knee) * swing(hh - hl, hock - knee, hs)
		W["BHock" .. n] = CF(hock) * foot
		W["BPaw" .. n] = W["BHock" .. n] * CF(hp - hh) * ANG(rad(o["b" .. n] + o["t" .. n]), 0, 0)
		-- tail: free of the leg, each joint trailing the one before it
		local ph = o.wavePh + (x > 0 and 0.55 or 0)
		local k = o.wave
		hang("TailA" .. n, ANG(rad(-o.lift * 42 + k * 9 * sin(ph)), rad(o.sway * 14 + x * o.lift * 5), 0))
		hang("TailB" .. n, ANG(rad(-o.lift * 14 + k * 15 * sin(ph - 1)), rad(o.sway * 14), 0))
		hang("TailC" .. n, ANG(rad(-o.lift * 6 + k * 20 * sin(ph - 2)), rad(o.sway * 20), 0))
	end
	return W
end

function M.Apply(j, o)
	if not j.Core then return end
	local W = M.Solve(o)
	for n, b in pairs(BONES) do
		local bone = j[n]
		if bone then
			bone.CFrame = b[1] and W[b[1]]:ToObjectSpace(W[n]) or W[n]
		end
	end
end

local Z = Vector3.zero
local NUM = { "jaw", "ear", "twitch", "sway", "lift", "wave", "wavePh", "fL", "fR", "bL", "bR", "tL", "tR" }
local VEC = { "p", "r", "hips", "chest", "neck", "head", "FL", "FR", "BL", "BR" }
local function make(t)
	local o = {}
	for _, k in ipairs(NUM) do o[k] = t[k] or 0 end
	for _, k in ipairs(VEC) do o[k] = t[k] or Z end
	return o
end
M.Make = make
local function mix(a, b, u)
	local o = {}
	for _, k in ipairs(NUM) do o[k] = a[k] + (b[k] - a[k]) * u end
	for _, k in ipairs(VEC) do o[k] = a[k]:Lerp(b[k], u) end
	return o
end
local EASE = {
	s = function(u) return u * u * (3 - 2 * u) end,
	i = function(u) return u * u end,
	o = function(u) return 1 - (1 - u) * (1 - u) end,
}
local function play(keys, u)
	for i = 2, #keys do
		if u <= keys[i][1] or i == #keys then
			local a, b = keys[i - 1], keys[i]
			return mix(a[2], b[2], EASE[b[3]](math.clamp((u - a[1]) / (b[1] - a[1]), 0, 1)))
		end
	end
end

-- Low, wary, always watching. The mouth hangs a little open and the paws never slide.
local STAND = {
	p = V(0, -0.14, 0.05), neck = V(-10, 0, 0), head = V(6, 0, 0), jaw = -7,
}
function M.Idle(j, t)
	local o = make(STAND)
	local b = sin(t * 2.4)
	o.p += V(sin(t * 0.8) * 0.05, b * 0.03, 0)
	o.r = V(b * 0.5, 0, sin(t * 0.8) * 0.8)
	o.chest = V(b * 1.3, 0, 0)
	local look = math.clamp(sin(t * 0.55) * 1.7, -1, 1)
	o.neck += V(b * 1.2, look * 11, 0)
	o.head += V(0, look * 14, look * -5)
	o.jaw += b * 3
	o.sway = sin(t * 1.3) * 0.3
	o.lift = 0.08 + sin(t * 1.3 + 1) * 0.05
	o.wave = 0.25
	o.wavePh = t * 1.9
	local c = t % 4.3
	if c < 0.3 then o.twitch = sin(c / 0.3 * pi) end
	-- every so often the head drops and he growls
	local g = t % 9
	if g > 6 and g < 8.2 then
		local k = sin((g - 6) / 2.2 * pi)
		o.p += V(0, -0.14 * k, 0.1 * k)
		o.neck += V(-13 * k, 0, 0)
		o.head += V(12 * k, sin(t * 34) * 0.7 * k, 0)
		o.jaw += 7 * k
		o.ear = 28 * k
	end
	M.Apply(j, o)
end

-- Gallop. Back paws drive, he stretches out, front paws catch, he gathers up.
M.Stride, M.Planted, M.Reach = 0.44, 0.2, 0.8
local function paw(ph, land, lift, ahead, behind)
	local u = (ph - land) % 1
	if u < M.Planted then
		return V(0, 0, -ahead + (ahead + behind) * u / M.Planted), 0
	end
	local k = (u - M.Planted) / (1 - M.Planted)
	local e = k * k * (3 - 2 * k)
	return V(0, sin(k ^ 0.85 * pi) * lift, behind - (ahead + behind) * e), sin(k * pi)
end
function M.Walk(j, t)
	local ph = (t / M.Stride) % 1
	local a = ph * 2 * pi
	local gather = cos(a - 0.86 * 2 * pi)
	local o = make({
		p = V(0, -0.2 + 0.13 * cos(2 * (a - 0.36 * 2 * pi)), 0),
		r = V(5.5 * cos(a - 0.2 * 2 * pi), 0, 1.5 * sin(a)),
		hips = V(-13 * gather, 0, 0),
		chest = V(9 * gather, 0, 0),
		neck = V(-12 - 6 * gather - 4 * cos(a - 0.2 * 2 * pi), 0, 0),
		head = V(8 - 3 * gather, 0, 0),
		jaw = 1 + 3 * gather,
		ear = 26 + 6 * gather,
		sway = sin(a) * 0.15,
		lift = 0.95 - 0.15 * gather,
		wave = 1,
		wavePh = a,
	})
	local h
	for _, f in ipairs({ { "L", 0.02, 0.44 }, { "R", 0.1, 0.55 } }) do
		local n = f[1]
		o["B" .. n], h = paw(ph, f[2], 0.6, M.Reach - 0.05, M.Reach + 0.1)
		o["b" .. n] = math.max(0, o["B" .. n].Z) * 26 + h * 14
		o["t" .. n] = -h * 45
		o["F" .. n], h = paw(ph, f[3], 0.62, M.Reach, M.Reach)
		o["f" .. n] = -h * 58
	end
	M.Apply(j, o)
end

M.AttackDuration, M.AttackImpactPhase = 1.1, 0.5
local REST = make(STAND)
local BITE = {
	{ 0, REST, "s" },
	-- sink back onto the haunches, eyes on the target
	{ 0.24, make({ p = V(0, -0.5, 0.62), r = V(-6, 0, 0), hips = V(-8, 0, 0), chest = V(-5, 0, 0), neck = V(-4, 0, 0), head = V(16, 0, 0), jaw = 2, ear = 38, lift = 0.3 }), "o" },
	{ 0.31, make({ p = V(0, -0.56, 0.7), r = V(-7, 0, 0), hips = V(-9, 0, 0), chest = V(-6, 0, 0), neck = V(-3, 0, 0), head = V(18, 0, 0), jaw = 4, ear = 40, lift = 0.4 }), "s" },
	-- off the back legs, jaws wide
	{ 0.42, make({ p = V(0, 0.42, -1.2), r = V(17, 0, 0), hips = V(6, 0, 0), chest = V(6, 0, 0), neck = V(-6, 0, 0), head = V(-3, 0, 0), jaw = 24, ear = 34, lift = 0.7,
		FL = V(0, 1.15, -1.7), FR = V(0, 0.95, -1.45), fL = -30, fR = -40, BL = V(0, 0, 0), BR = V(0, 0, 0.05), bL = 34, bR = 34 }), "s" },
	-- the snap
	{ 0.5, make({ p = V(0, 0.02, -2.5), r = V(-6, 0, 0), hips = V(5, 0, 0), chest = V(-6, 0, 0), neck = V(-14, 0, 0), head = V(2, 0, 0), jaw = -13, ear = 45, lift = 0.6,
		FL = V(0, 0.22, -3.1), FR = V(0, 0.12, -2.8), BL = V(0, 0.45, -1.4), BR = V(0, 0.6, -1.2), bL = 40, bR = 44, tL = -20, tR = -20 }), "i" },
	{ 0.56, make({ p = V(0, -0.36, -2.75), r = V(-7, 0, 0), hips = V(-4, 0, 0), chest = V(-6, 0, 0), neck = V(-16, 0, 0), head = V(6, 0, 0), jaw = -13, ear = 45, lift = 0.2,
		FL = V(0, 0, -3), FR = V(0, 0, -2.75), BL = V(0, 0, -2.35), BR = V(0, 0, -2.1) }), "o" },
	-- rip, then hop back
	{ 0.74, make({ p = V(0, -0.32, -2.4), r = V(-3, 0, 0), neck = V(-12, 0, 0), head = V(8, 0, 0), jaw = -11, ear = 40,
		FL = V(0, 0, -3), FR = V(0, 0, -2.75), BL = V(0, 0, -2.35), BR = V(0, 0, -2.1) }), "s" },
	{ 0.87, make({ p = V(0, 0.08, -1.1), r = V(3, 0, 0), neck = V(-8, 0, 0), head = V(6, 0, 0), jaw = 2, ear = 20, lift = 0.3,
		FL = V(0, 0.45, -1.35), FR = V(0, 0.4, -1.2), BL = V(0, 0.3, -1), BR = V(0, 0.35, -0.9), fL = -25, fR = -25, bL = 12, bR = 12 }), "s" },
	{ 1, REST, "s" },
}
function M.Attack(j, u)
	local o = play(BITE, u)
	if u > 0.14 and u < 0.33 then
		o.head += V(0, sin(u * 210) * 0.9, 0)
	end
	if u > 0.53 and u < 0.78 then
		local k = sin((u - 0.53) / 0.25 * pi)
		local w = sin((u - 0.53) * 62)
		o.neck += V(0, w * 13 * k, 0)
		o.head += V(0, w * 13 * k, w * -17 * k)
		o.chest += V(0, w * 4 * k, 0)
		o.sway = -w * 0.5 * k
	end
	M.Apply(j, o)
end

-- Knocked back and twisted off one front paw, then he catches himself snarling.
local HIT = {
	{ 0, REST, "s" },
	{ 0.17, make({ p = V(0.22, -0.32, 0.72), r = V(8, 8, -9), hips = V(-7, 0, 0), chest = V(6, 9, 0), neck = V(8, 22, -6), head = V(8, 20, -20), jaw = 20, ear = 52, lift = 0.75, sway = 0.9,
		FL = V(0.15, 0.8, 0.3), fL = -55, FR = V(0, 0, 0) }), "o" },
	{ 0.38, make({ p = V(0.1, -0.44, 0.6), r = V(-5, -3, 3), chest = V(-4, -4, 0), neck = V(-15, -10, 0), head = V(8, -12, 9), jaw = -9, ear = 48, lift = 0.1, sway = -0.7,
		FL = V(0.05, 0, 0.3) }), "s" },
	{ 0.66, make({ p = V(0.03, -0.3, 0.32), r = V(-3, 0, 0), neck = V(-13, 0, 0), head = V(11, 0, 0), jaw = 5, ear = 38, lift = 0.35, sway = 0.25,
		FL = V(0.05, 0, 0.3) }), "s" },
	{ 0.83, make({ p = V(0.01, -0.2, 0.15), neck = V(-11, 0, 0), head = V(8, 0, 0), jaw = 0, ear = 18, lift = 0.15,
		FL = V(0.02, 0.2, 0.12), fL = -14 }), "s" },
	{ 1, REST, "s" },
}
function M.Flinch(j, u)
	local o = play(HIT, u)
	if u > 0.25 and u < 0.8 then
		-- shakes it off
		local k = sin((u - 0.25) / 0.55 * pi)
		o.head += V(0, sin(u * 34) * 7 * k, sin(u * 34 + 0.6) * 9 * k)
	end
	M.Apply(j, o)
end

return M
