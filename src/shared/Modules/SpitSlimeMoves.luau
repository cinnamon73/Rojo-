--!nonstrict
--[[
	SpitSlimeMoves — idle, lurch, spit, hit reaction and death for the slime.

	It has no limbs. The skin hangs on a cage of bones (three rings of six and a
	tip) and a pose is a SHAPE: how tall, how wide, which way it leans, where it
	bulges. Apply bends the cage, then carries the face and everything it has
	swallowed through the same cage, so nothing slides off or falls out.

	Positions are studs from the middle of its base, -Z forward. Everything is
	rebuilt from RestC0 every call, so nothing can drift.
]]
local V, CF = Vector3.new, CFrame.new
local M = {}

M.Height = 3.06
M.Sides = 6
M.Rings = { { y = 0.14, r = 2.1 }, { y = 1.0, r = 1.8 }, { y = 2.05, r = 1.44 } }

local cage = {}
for i, ring in ipairs(M.Rings) do
	for k = 1, M.Sides do
		local a = (k - 1) / M.Sides * math.pi * 2
		cage["B" .. i .. "_" .. k] = V(math.cos(a) * ring.r, ring.y, math.sin(a) * ring.r)
	end
end
cage.Tip = V(0.1, M.Height, 0.26)
M.Cage = cage

-- Which cage bones hold a point, and how strongly. At most four.
function M.Weights(p)
	local out = {}
	local a = (math.atan2(p.Z, p.X) / (math.pi * 2)) % 1 * M.Sides
	local k = math.floor(a)
	local f = a - k
	local function ring(i, w)
		if w > 0.001 then
			table.insert(out, { "B" .. i .. "_" .. (k % M.Sides + 1), w * (1 - f) })
			table.insert(out, { "B" .. i .. "_" .. ((k + 1) % M.Sides + 1), w * f })
		end
	end
	local R = M.Rings
	if p.Y <= R[1].y then
		ring(1, 1)
	elseif p.Y >= R[3].y then
		local u = math.clamp((p.Y - R[3].y) / (M.Height - R[3].y), 0, 1)
		ring(3, 1 - u)
		table.insert(out, { "Tip", u })
	else
		local i = if p.Y < R[2].y then 1 else 2
		local u = (p.Y - R[i].y) / (R[i + 1].y - R[i].y)
		ring(i, 1 - u)
		ring(i + 1, u)
	end
	return out
end

--========================================================================
-- Shape
--========================================================================

local function shape(p, o)
	local h = p.Y / M.Height
	local low = math.max(0, 1 - h)
	local a = math.atan2(p.Z, p.X)
	local w = o.sx * (1 + o.foot * low * low) * (1 + o.wob * math.sin(h * 3.4 - o.ph))
	w *= 1 + o.bul * math.exp(-((h - o.bh) / 0.22) ^ 2)
	w *= 1 + o.rip * math.cos(a * 3 + o.ph) * (0.4 + low)
	local x, z = p.X * w * (1 - o.el), p.Z * w * (1 + o.el)
	local push = o.dent
	if push.Magnitude > 0.01 then
		-- A blow caves in the side it lands on.
		local r = math.sqrt(p.X * p.X + p.Z * p.Z) + 1e-3
		local facing = math.max(0, -(p.X * push.X + p.Z * push.Z) / r / push.Magnitude)
		local mid = math.sin(math.clamp(h, 0, 1) * math.pi)
		x += push.X * facing * mid
		z += push.Z * facing * mid
	end
	local tw = o.tw * h
	local c, s = math.cos(tw), math.sin(tw)
	local bend = h * math.sqrt(math.max(h, 0))
	return V(x * c + z * s + o.lean.X * bend, p.Y * o.sy, -x * s + z * c + o.lean.Z * bend)
end

--========================================================================
-- Rig
--========================================================================

-- Where each swallowed thing ends up once the slime has burst.
local SPILL = {
	Skull = { V(-2.0, 0.46, -0.2), CFrame.Angles(0, -0.75, 0.25) },
	Boot = { V(2.2, 0.3, -0.9), CFrame.Angles(-0.45, -0.5, 1.0) },
	Sword = { V(-0.7, 0.42, 1.7), CFrame.Angles(math.rad(82), 0.5, 0) },
	Arrows = { V(1.5, 0.35, 1.5), CFrame.Angles(0, 0.6, -0.5) },
	Loot = { V(0.2, -0.45, 0.2), CFrame.Angles(0, 0.7, 0) },
}
local FLOATS = { Skull = 2.3, Boot = 4.1, Loot = 6.2, Core = 1 }
local STUCK = { Sword = true, Arrows = true }
local MOUTH = V(0, 1.12, -1.95)

local function carried(moved, weights)
	local d = V(0, 0, 0)
	for _, w in ipairs(weights) do
		d += moved[w[1]] * w[2]
	end
	return d
end

-- Three points on the skin give a frame that tips and turns with it.
local function patch(at)
	local out = V(at.X, 0, at.Z)
	out = if out.Magnitude > 0.05 then out.Unit else V(0, 0, 1)
	local side = V(-out.Z, 0, out.X)
	local g = { at, at + side * 0.3, at + V(0, 0.4, 0) - out * 0.16 }
	for i = 1, 3 do
		g[i] = { g[i], M.Weights(g[i]) }
	end
	return g
end
local function frameOf(g, moved)
	local p = g[1][1] + (if moved then carried(moved, g[1][2]) else V(0, 0, 0))
	local q = g[2][1] + (if moved then carried(moved, g[2][2]) else V(0, 0, 0))
	local r = g[3][1] + (if moved then carried(moved, g[3][2]) else V(0, 0, 0))
	return CFrame.fromMatrix(p, (q - p).Unit, (q - p):Cross(r - p):Cross(q - p).Unit)
end

local cache = setmetatable({}, { __mode = "k" })
local function setup(j)
	local g = cache[j]
	if g then
		return g
	end
	g = { bones = {}, lips = {}, items = {}, faces = {} }
	local centre = j.Body.Part1:GetAttribute("Center")
	for name, m in pairs(j) do
		local rest = m:GetAttribute("RestC0")
		if cage[name] then
			table.insert(g.bones, { m, rest, name })
		elseif m:IsA("Bone") then
			local at = m:GetAttribute("At")
			table.insert(g.lips, { m, rest, M.Weights(at), m:GetAttribute("Lip"), m:GetAttribute("Side") })
		end
	end
	for _, side in ipairs({ "L", "R" }) do
		local eye = j["Eye" .. side]
		local p = patch(eye:GetAttribute("RestC0").Position + centre)
		local f = { patch = p, inverse = frameOf(p):Inverse(), sign = if side == "L" then -1 else 1 }
		for _, name in ipairs({ "Eye", "Pupil", "Brow" }) do
			local m = j[name .. side]
			f[name] = { m, m:GetAttribute("RestC0") + centre, m.Part1, m:GetAttribute("Full") }
		end
		table.insert(g.faces, f)
	end
	for _, name in ipairs({ "Core", "Skull", "Boot", "Loot", "Sword", "Arrows", "Glob" }) do
		local m = j[name]
		if m then
			local rest = m:GetAttribute("RestC0") + centre
			local item = { m = m, name = name, rest = rest, part = m.Part1, full = m:GetAttribute("Full"), weights = M.Weights(rest.Position) }
			if STUCK[name] then
				item.patch = patch(rest.Position)
				item.inverse = frameOf(item.patch):Inverse()
			end
			table.insert(g.items, item)
		end
	end
	g.centre = centre
	cache[j] = g
	return g
end

function M.Apply(j, o, t)
	if not (j.Body and j.Tip and j.EyeL and j.EyeR and j.Mouth) then
		return
	end
	local g = setup(j)
	local moved = {}
	for name, at in pairs(cage) do
		moved[name] = shape(at, o) - at
	end
	for _, b in ipairs(g.bones) do
		b[1].CFrame = b[2] + moved[b[3]]
	end
	-- Tipping over lifts it a little, so the far edge does not dig in.
	local tip = (math.sin(math.rad(math.abs(o.pr.X))) + math.sin(math.rad(math.abs(o.pr.Z)))) * 1.1
	j.Body.C0 = CF(o.p + V(0, tip, 0)) * CFrame.Angles(math.rad(o.pr.X), math.rad(o.pr.Y), math.rad(o.pr.Z)) * j.Body:GetAttribute("RestC0")

	local home = CF(-g.centre)
	local look = o.look
	for _, f in ipairs(g.faces) do
		local on = home * frameOf(f.patch, moved) * f.inverse
		local eye, pupil, brow = f.Eye, f.Pupil, f.Brow
		eye[1].C0 = on * eye[2]
		eye[3].Size = V(eye[4].X, math.max(0.04, eye[4].Y * o.eye), eye[4].Z)
		-- Slides along the slanted eye, and clear of it, or the slit sinks in.
		local s = f.sign
		pupil[1].C0 = on * CF(0.92 * look.X + s * 0.027, look.Y + 0.016, s * 0.39 * look.X - 0.063) * pupil[2]
		pupil[3].Size = V(pupil[4].X, math.max(0.03, pupil[4].Y * o.eye), pupil[4].Z)
		-- The brow comes down with the lid and tips with its mood.
		brow[1].C0 = on * CF(0, o.brow * 0.3 - (1 - math.min(o.eye, 1)) * 0.24, 0) * brow[2] * CFrame.Angles(0, 0, -f.sign * o.brow * 0.45)
	end

	local room = math.min(1, o.sy)
	for _, item in ipairs(g.items) do
		local rest, at = item.rest, nil
		if item.name == "Glob" then
			-- A mouthful on its way up: from the core, up the middle, to the lips.
			local k = o.glob
			local a, b = V(0.1, 0.9, 0.35), MOUTH
			local spot = a:Lerp(b, k * k) + V(0, math.sin(k * math.pi) * 0.45, 0)
			at = CF(spot + carried(moved, item.weights)) * CFrame.Angles(t * 5, t * 4, 0)
			item.part.Size = item.full * math.max(0.02, o.globs)
		elseif item.patch then
			at = frameOf(item.patch, moved) * item.inverse * rest
		else
			local d = carried(moved, item.weights)
			local f = FLOATS[item.name] or 0
			-- Swallowed things drift, and lag behind the skin.
			d = V(d.X * 0.7, d.Y, d.Z * 0.7) + V(math.sin(t * 0.7 + f) * 0.07, math.sin(t * 1.1 + f * 2) * 0.08 * room, math.cos(t * 0.6 + f * 3) * 0.07)
			at = CF(rest.Position + d) * CFrame.Angles(math.sin(t * 0.5 + f) * 0.18, math.sin(t * 0.35 + f) * 0.35, math.cos(t * 0.4 + f) * 0.18) * rest.Rotation
			if item.name == "Core" then
				item.part.Size = item.full * math.max(0.02, o.core)
			end
		end
		local spill = SPILL[item.name]
		if spill and o.spill > 0 then
			local u = o.spill
			at = at:Lerp(CF(spill[1]) * spill[2], u) + V(0, math.sin(u * math.pi) * (if item.name == "Loot" then 0.5 else 2.2), 0)
		end
		item.m.C0 = home * at
	end

	for _, l in ipairs(g.lips) do
		local up, side = l[4] > 0, l[5]
		local gape = math.sqrt(math.max(0, 1 - side * side * 0.92))
		local d = carried(moved, l[3])
		-- Open drops the jaw; pucker draws the corners in to spit.
		d += V(-side * 1.0 * o.puck, o.open * gape * (if up then 0.12 else -0.62), -0.16 * o.open * gape - 0.2 * o.puck * (1 - side * side))
		d += V(0, o.grin * side * side * 0.2, 0)
		l[1].CFrame = l[2] + d
	end
end

--========================================================================
-- Keys
--========================================================================

local Z = V(0, 0, 0)
local NUM = {
	sy = 1, sx = 1, foot = 0, wob = 0, ph = 0, rip = 0, el = 0, tw = 0, bul = 0, bh = 0.4,
	open = 0, puck = 0, grin = 0, eye = 1, brow = 0, core = 1, glob = 0, globs = 0, spill = 0,
}
local VEC = { "p", "pr", "lean", "look", "dent" }
local function make(t)
	local o = {}
	for k, d in pairs(NUM) do
		o[k] = t[k] or d
	end
	for _, k in ipairs(VEC) do
		o[k] = t[k] or Z
	end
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
			local k = EASE[b[3]](math.clamp((u - a[1]) / (b[1] - a[1]), 0, 1))
			local o = {}
			for n in pairs(NUM) do
				o[n] = a[2][n] + (b[2][n] - a[2][n]) * k
			end
			for _, n in ipairs(VEC) do
				o[n] = a[2][n]:Lerp(b[2][n], k)
			end
			return o
		end
	end
end
-- A wobble that starts at `from` and dies away.
local function jelly(u, from, speed, fade)
	return if u < from then 0 else math.sin((u - from) * speed) * math.exp(-(u - from) * fade)
end

--========================================================================
-- Idle: heavy breathing, shifty eyes, and now and then a burp
--========================================================================

function M.Idle(j, t)
	local b = math.sin(t * 2)
	local o = make({
		sy = 1 + b * 0.05, sx = 1 - b * 0.032, foot = 0.05 - b * 0.04,
		wob = 0.02, ph = t * 2.6, rip = 0.02, tw = math.sin(t * 0.8) * 0.07,
		lean = V(math.sin(t * 1.0) * 0.17, 0, math.cos(t * 0.75) * 0.1),
		look = V(math.clamp(math.sin(t * 0.6) * 2.6, -1, 1) * 0.11, 0, 0),
		brow = math.sin(t * 0.6 + 0.8) * 0.12, core = 1 + math.sin(t * 4) * 0.08,
	})
	local blink = t % 3.4
	if blink < 0.2 then
		o.eye = math.max(0.06, math.abs(blink / 0.1 - 1))
	end
	local c = t % 8
	if c > 5.4 and c < 7 then
		local u = (c - 5.4) / 1.6
		if u < 0.55 then
			-- a bubble climbs through it
			local k = math.sin(u / 0.55 * math.pi)
			o.bul, o.bh = k * 0.13, 0.1 + u * 1.1
			o.puck, o.brow = k * 0.18, o.brow + k * 0.5
		else
			local k = math.sin((u - 0.55) / 0.45 * math.pi)
			o.open, o.eye = k * 0.75, math.min(o.eye, 1 - k * 0.45)
			o.sy -= k * 0.08
			o.rip += k * 0.04
		end
	end
	M.Apply(j, o, t)
end

--========================================================================
-- Walk: it throws itself forward, belly-flops and skids, rolling side to side
--========================================================================

M.HopTime, M.Grounded, M.Stride = 0.78, 0.5, 5.46
local HOP = {
	{ 0, make({ sy = 0.6, sx = 1.18, foot = 0.2, el = 0.08, lean = V(0, 0, -0.5), eye = 0.6, brow = -0.15 }), "s" },
	{ 0.12, make({ sy = 0.7, sx = 1.14, foot = 0.22, el = 0.03, lean = V(0, 0, -0.1), eye = 0.8 }), "o" },
	{ 0.34, make({ sy = 0.82, sx = 1.13, foot = 0.06, el = -0.08, lean = V(0, 0, 0.45), pr = V(5, 0, 0), brow = 0.1 }), "s" },
	{ 0.5, make({ sy = 1.16, sx = 0.92, foot = 0.02, el = 0.08, lean = V(0, 0, -0.75), pr = V(-7, 0, 0) }), "i" },
	{ 0.74, make({ sy = 0.94, sx = 0.96, foot = -0.1, el = 0.17, lean = V(0, 0, -0.35), pr = V(-3, 0, 0), open = 0.35, eye = 1.08, brow = 0.2 }), "s" },
	{ 0.92, make({ sy = 0.98, sx = 0.95, foot = -0.06, el = 0.14, lean = V(0, 0, 0.3), pr = V(-8, 0, 0), open = 0.3 }), "s" },
	{ 1, make({ sy = 0.6, sx = 1.18, foot = 0.2, el = 0.08, lean = V(0, 0, -0.5), eye = 0.6, brow = -0.15 }), "i" },
}
function M.Walk(j, t)
	local beat = t / M.HopTime
	local ph = beat % 1
	local o = play(HOP, ph)
	-- The body holds its ground while it gathers, then the leap covers the distance.
	local slip = M.Stride * M.Grounded / 2
	local air = 0
	if ph < M.Grounded then
		o.p = V(0, 0, -slip + 2 * slip * ph / M.Grounded)
	else
		local u = (ph - M.Grounded) / (1 - M.Grounded)
		air = math.sin(u * math.pi)
		o.p = V(0, air * 1.25, slip - 2 * slip * u)
	end
	-- Rolls over two hops, so left and right never quite match.
	local roll = math.sin(beat * math.pi)
	o.lean += V(roll * 0.4, 0, 0)
	o.pr += V(0, roll * 7, -roll * air * 8)
	o.wob = 0.025
	o.rip = jelly(ph, 0, 26, 7) * 0.09
	o.ph = ph * 12
	M.Apply(j, o, t)
end

--========================================================================
-- Attack: brews a mouthful, chokes it up, gobs it at you
--========================================================================

M.AttackDuration, M.AttackImpactPhase = 1.45, 0.56
local REST = make({})
local SPIT = {
	{ 0, REST, "s" },
	{ 0.14, make({ sy = 0.8, sx = 1.12, foot = 0.14, lean = V(0, 0, -0.2), puck = 0.1, brow = -0.2, core = 1.25, eye = 0.8 }), "o" },
	{ 0.3, make({ sy = 1.08, sx = 1.03, bul = 0.2, bh = 0.2, lean = V(0, 0, 0.45), puck = 0.22, brow = 0.35, core = 0.8, glob = 0.3, globs = 0.9 }), "s" },
	{ 0.44, make({ sy = 1.18, sx = 0.97, bul = 0.26, bh = 0.42, lean = V(0, 0, 0.95), p = V(0, 0, 0.25), pr = V(5, 0, 0), puck = 0.34, brow = 0.7, eye = 1.12, core = 0.7, glob = 0.6, globs = 1 }), "s" },
	{ 0.51, make({ sy = 1.14, sx = 0.99, bul = 0.26, bh = 0.46, lean = V(0, 0, 1.05), p = V(0, 0, 0.3), pr = V(6, 0, 0), puck = 0.36, brow = 0.75, eye = 1.12, core = 0.7, glob = 0.72, globs = 1 }), "s" },
	{ 0.56, make({ sy = 0.86, sx = 1.04, foot = 0.12, el = 0.12, lean = V(0, 0, -1.25), p = V(0, 0, -0.5), pr = V(-9, 0, 0), open = 1.25, puck = 0.12, brow = -0.3, eye = 0.55, core = 0.7, glob = 1, globs = 1 }), "i" },
	{ 0.565, make({ sy = 0.86, sx = 1.04, foot = 0.12, el = 0.12, lean = V(0, 0, -1.25), p = V(0, 0, -0.5), pr = V(-9, 0, 0), open = 1.25, puck = 0.12, brow = -0.3, eye = 0.55, core = 0.7, glob = 1 }), "s" },
	{ 0.68, make({ sy = 1.12, sx = 0.95, lean = V(0, 0, 0.5), p = V(0, 0, -0.1), open = 0.7, brow = 0.1, core = 0.85 }), "s" },
	{ 0.84, make({ sy = 0.95, sx = 1.03, lean = V(0, 0, -0.12), open = 0.1, grin = 1, eye = 0.85, brow = -0.1 }), "s" },
	{ 1, REST, "s" },
}
function M.Attack(j, u)
	local o = play(SPIT, u)
	if u > 0.32 and u < 0.53 then
		o.lean += V(math.sin(u * 230) * 0.06, 0, 0) -- straining to hold it in
	end
	local w = jelly(u, 0.56, 46, 8)
	o.rip = w * 0.1
	o.wob = math.abs(w) * 0.05
	o.ph = u * 30
	M.Apply(j, o, u * M.AttackDuration)
end

--========================================================================
-- Hit reaction: the shot punches a dent in it and the rest catches up
--========================================================================

local HIT = {
	{ 0, REST, "s" },
	{ 0.15, make({ sy = 0.9, sx = 1.09, dent = V(0.25, 0, 0.85), lean = V(0.2, 0, 0.8), p = V(0, 0, 0.3), pr = V(7, 0, 3), tw = 0.25, open = 0.7, eye = 0.35, brow = -0.25, core = 1.3 }), "o" },
	{ 0.42, make({ sy = 1.13, sx = 0.94, el = 0.07, dent = V(-0.06, 0, -0.25), lean = V(-0.15, 0, -0.5), p = V(0, 0, 0.12), tw = -0.12, open = 0.3, eye = 1.1, brow = 0.4 }), "s" },
	{ 0.7, make({ sy = 0.95, sx = 1.03, lean = V(0.05, 0, 0.18), brow = -0.15 }), "s" },
	{ 1, REST, "s" },
}
function M.Flinch(j, u)
	local o = play(HIT, u)
	o.rip = jelly(u, 0.05, 34, 4) * 0.12
	o.ph = u * 14
	M.Apply(j, o, u * 0.42)
end

--========================================================================
-- Death: swells up, bursts, and its last meal falls out
--========================================================================

M.DeathDuration = 1.5
-- When it bursts, as a share of the death. HordeController throws the splash then.
M.BurstPhase = 0.36
local FLAT = { foot = 0.16, brow = 0.3, look = V(0, 0.02, 0), core = 0.02 }
local function flat(t)
	for k, v in pairs(FLAT) do
		if t[k] == nil then
			t[k] = v
		end
	end
	return make(t)
end
local DIE = {
	{ 0, REST, "s" },
	{ 0.1, make({ sy = 0.8, sx = 1.1, dent = V(0, 0, 0.8), lean = V(0, 0, 0.7), pr = V(8, 0, 0), open = 0.8, eye = 0.4, brow = 0.2 }), "o" },
	{ 0.3, make({ sy = 1.2, sx = 1.24, bul = 0.16, bh = 0.5, open = 0.2, puck = 0.2, eye = 1.35, brow = 0.95, core = 1.9 }), "s" },
	{ 0.36, make({ sy = 1.3, sx = 1.32, bul = 0.2, bh = 0.5, puck = 0.26, eye = 1.45, brow = 1.1, core = 2.2 }), "i" },
	{ 0.45, flat({ sy = 0.3, sx = 1.62, open = 0.6, eye = 0.9, spill = 0.4 }), "i" },
	{ 0.56, flat({ sy = 0.1, sx = 1.6, open = 0.35, eye = 0.7, spill = 0.75 }), "o" },
	{ 0.66, flat({ sy = 0.17, sx = 1.46, open = 0.4, eye = 0.5, spill = 1 }), "s" },
	{ 0.8, flat({ sy = 0.1, sx = 1.56, open = 0.3, eye = 0.3, spill = 1 }), "s" },
	{ 1, flat({ sy = 0.09, sx = 1.6, open = 0.3, eye = 0.12, spill = 1 }), "s" },
}
function M.Death(j, u)
	local o = play(DIE, u)
	if u > 0.12 and u < 0.36 then
		local k = (u - 0.12) / 0.24
		o.lean += V(math.sin(u * 260) * 0.09 * k, 0, math.cos(u * 210) * 0.06 * k)
		o.rip = math.sin(u * 180) * 0.04 * k
	else
		o.rip = jelly(u, 0.45, 40, 6) * 0.14 + (if u > 0.4 then 0.06 else 0)
	end
	o.ph = 1.2
	M.Apply(j, o, u * M.DeathDuration)
end

return M
