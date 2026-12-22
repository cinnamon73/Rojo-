--!nonstrict
--[[
	SlimeMoves — idle, hop, leaping slam and hit reaction for the sculpted slime.

	The slime has no limbs. Its skin hangs on a cage of bones (three rings of six,
	plus a tip) and a pose is a SHAPE: how tall, how wide, how far it leans, how
	much it ripples. Apply works out where the cage goes, then puts the eyes,
	mouth and everything floating inside through the same cage so nothing slides
	off the body.

	Positions are measured from the middle of the slime's base, in studs.
	Everything is rebuilt from RestC0 every call, so nothing can drift.
]]
local V, CF = Vector3.new, CFrame.new
local M = {}

M.Height = 2.95
M.Sides = 6
M.Rings = { { y = 0.05, r = 1.9 }, { y = 1.0, r = 1.55 }, { y = 2.0, r = 1.18 } }
M.Tip = V(0, 2.95, 0.3)

local cage = {}
for i, ring in ipairs(M.Rings) do
	for k = 1, M.Sides do
		local a = (k - 1) / M.Sides * math.pi * 2
		cage["B" .. i .. "_" .. k] = V(math.cos(a) * ring.r, ring.y, math.sin(a) * ring.r)
	end
end
cage.Tip = M.Tip
M.Cage = cage

-- Which cage bones hold a point, and how strongly. At most four.
function M.Weights(p)
	local out = {}
	local a = (math.atan2(p.Z, p.X) / (math.pi * 2)) % 1 * M.Sides
	local k0 = math.floor(a)
	local f = a - k0
	local function ring(i, w)
		if w > 0.001 then
			table.insert(out, { "B" .. i .. "_" .. (k0 % M.Sides + 1), w * (1 - f) })
			table.insert(out, { "B" .. i .. "_" .. ((k0 + 1) % M.Sides + 1), w * f })
		end
	end
	local R = M.Rings
	if p.Y <= R[1].y then
		ring(1, 1)
	elseif p.Y <= R[2].y then
		local u = (p.Y - R[1].y) / (R[2].y - R[1].y)
		ring(1, 1 - u)
		ring(2, u)
	elseif p.Y <= R[3].y then
		local u = (p.Y - R[2].y) / (R[3].y - R[2].y)
		ring(2, 1 - u)
		ring(3, u)
	else
		local u = math.clamp((p.Y - R[3].y) / (M.Height - R[3].y), 0, 1)
		ring(3, 1 - u)
		table.insert(out, { "Tip", u })
	end
	return out
end

local function shape(p, o)
	local h = p.Y / M.Height
	local low = math.max(0, 1 - h)
	local w = o.sx * (1 + o.foot * low * low) * (1 + o.wob * math.sin(h * 3.4 - o.ph))
	local bendBy = h * math.sqrt(math.max(h, 0))
	local a = math.atan2(p.Z, p.X)
	local lobe = 1 + o.rip * math.cos(a * 3 + o.ph) * (0.4 + low)
	return V(p.X * w * lobe * (1 + o.el) + o.lean.X * bendBy, p.Y * o.sy, p.Z * w * lobe * (1 - o.el) + o.lean.Z * bendBy)
end

local cache = setmetatable({}, { __mode = "k" })
local function setup(j)
	local g = cache[j]
	if g then return g end
	g = { riders = {}, mouth = {}, bones = {} }
	local center = j.Body.Part1:GetAttribute("Center")
	for name, m in pairs(j) do
		local rest = m:GetAttribute("RestC0")
		if cage[name] then
			g.bones[name] = { m, rest }
		elseif m:GetAttribute("Lip") then
			local at = m:GetAttribute("At")
			table.insert(g.mouth, { m, rest, at, M.Weights(at), m:GetAttribute("Lip"), m:GetAttribute("Side") })
		elseif name ~= "Body" and name ~= "Mouth" then
			local at = rest.Position + center
			table.insert(g.riders, { m, rest, at, M.Weights(at), m:GetAttribute("Float") or 0, m:GetAttribute("Eye"), m.Part1, m:GetAttribute("Full") })
		end
	end
	cache[j] = g
	return g
end

local function carried(moved, weights)
	local d = V(0, 0, 0)
	for _, w in ipairs(weights) do
		d += moved[w[1]] * w[2]
	end
	return d
end

function M.Apply(j, o, t)
	if not (j.Body and j.Mouth and j.Tip) then return end
	local g = setup(j)
	local moved = {}
	for name, at in pairs(cage) do
		moved[name] = shape(at, o) - at
	end
	for name, b in pairs(g.bones) do
		b[1].CFrame = b[2] + moved[name]
	end
	j.Body.C0 = CF(o.p) * CFrame.Angles(math.rad(o.pr.X), math.rad(o.pr.Y), math.rad(o.pr.Z)) * j.Body:GetAttribute("RestC0")
	local look = o.look
	for _, r in ipairs(g.riders) do
		local d = carried(moved, r[4])
		local f = r[5]
		if f > 0 then
			-- swallowed things drift, and lag behind the skin
			local room = math.min(1, o.sy)
			d = V(d.X * 0.75, d.Y - (1 - room) * 0.12, d.Z * 0.75) + V(math.sin(t * 0.7 + f) * 0.1, math.sin(t * 1.1 + f * 2) * 0.09 * room, math.cos(t * 0.6 + f * 3) * 0.1)
			r[1].C0 = CF(r[2].Position + d) * CFrame.Angles(math.sin(t * 0.5 + f) * 0.3, t * 0.25 + f, math.cos(t * 0.4 + f) * 0.3) * r[2].Rotation
		else
			if r[6] then
				d += V(look.X, look.Y, 0) * r[6]
				if r[8] then
					r[7].Size = V(r[8].X, math.max(0.03, r[8].Y * o.eye), r[8].Z)
				end
			end
			r[1].C0 = r[2] + d
		end
	end
	for _, r in ipairs(g.mouth) do
		local side = r[6]
		local gape = o.open * math.sqrt(math.max(0, 1 - side * side * 0.9))
		local d = carried(moved, r[4])
		d += V(-side * o.open * 0.1, r[5] * gape * (r[5] > 0 and 0.3 or 0.62), -0.1 * gape)
		r[1].CFrame = r[2] + d
	end
end

local Z = V(0, 0, 0)
local NUM = { sy = 1, sx = 1, foot = 0, wob = 0, ph = 0, rip = 0, el = 0, open = 0, eye = 1 }
local VEC = { "p", "pr", "lean", "look" }
local function make(t)
	local o = {}
	for k, d in pairs(NUM) do o[k] = t[k] or d end
	for _, k in ipairs(VEC) do o[k] = t[k] or Z end
	return o
end
local function mix(a, b, u)
	local o = {}
	for k in pairs(NUM) do o[k] = a[k] + (b[k] - a[k]) * u end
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
-- a wobble that starts at `from` and dies away
local function jelly(u, from, speed, fade)
	if u < from then return 0 end
	return math.sin((u - from) * speed) * math.exp(-(u - from) * fade)
end

function M.Idle(j, t)
	local b = math.sin(t * 2.2)
	local o = make({
		sy = 1 + b * 0.045, sx = 1 - b * 0.03, foot = 0.04 - b * 0.03,
		wob = 0.022, ph = t * 3.1, rip = 0.018,
		lean = V(math.sin(t * 0.9) * 0.14, 0, math.cos(t * 0.7) * 0.1),
		look = V(math.clamp(math.sin(t * 0.55) * 2.2, -1, 1) * 0.07, math.sin(t * 0.8) * 0.02, 0),
	})
	local c = t % 3.7
	if c < 0.18 then o.eye = math.abs(c / 0.09 - 1) end
	-- now and then a bubble rises through it: it swells, gapes and settles
	local g = t % 7.3
	if g > 5 and g < 6.6 then
		local u = (g - 5) / 1.6
		local k = math.sin(u * math.pi)
		o.sx += k * 0.07
		o.sy -= k * 0.05
		o.open = math.max(0, math.sin(u * math.pi * 2 - 1.9)) * 0.55
		o.wob += k * 0.03
	end
	M.Apply(j, o, t)
end

-- One hop. It clings to the ground while it gathers, then the leap covers the distance.
M.HopTime, M.Grounded, M.Stride = 0.66, 0.46, 4.6
local HOP = {
	{ 0, make({ sy = 0.62, sx = 1.2, foot = 0.22, lean = V(0, 0, -0.15), eye = 0.8 }), "s" },
	{ 0.14, make({ sy = 0.86, sx = 1.06, foot = 0.08, lean = V(0, 0, -0.2) }), "o" },
	{ 0.32, make({ sy = 0.66, sx = 1.17, foot = 0.16, lean = V(0, 0, -0.35), eye = 0.75 }), "s" },
	{ 0.46, make({ sy = 1.22, sx = 0.88, foot = -0.02, lean = V(0, 0, -0.75), pr = V(-8, 0, 0) }), "i" },
	{ 0.68, make({ sy = 1.02, sx = 0.97, foot = -0.16, lean = V(0, 0, 0.1), pr = V(-2, 0, 0) }), "s" },
	{ 0.92, make({ sy = 1.14, sx = 0.92, foot = -0.1, lean = V(0, 0, 0.5), pr = V(7, 0, 0) }), "s" },
	{ 1, make({ sy = 0.62, sx = 1.2, foot = 0.22, lean = V(0, 0, -0.15), eye = 0.8 }), "i" },
}
function M.Walk(j, t)
	local ph = (t / M.HopTime) % 1
	local o = play(HOP, ph)
	local slip = M.Stride * M.Grounded / 2
	if ph < M.Grounded then
		o.p = V(0, 0, -slip + 2 * slip * ph / M.Grounded)
	else
		local u = (ph - M.Grounded) / (1 - M.Grounded)
		o.p = V(0, math.sin(u * math.pi) * 1.15, slip - 2 * slip * u)
	end
	o.wob = 0.03
	o.ph = ph * math.pi * 2
	M.Apply(j, o, t)
end

M.AttackDuration, M.AttackImpactPhase = 1.2, 0.5
local REST = make({})
local SLAM = {
	{ 0, REST, "s" },
	{ 0.24, make({ sy = 0.52, sx = 1.27, foot = 0.2, lean = V(0, 0, 0.55), p = V(0, 0, 0.5), eye = 0.55 }), "o" },
	{ 0.3, make({ sy = 0.5, sx = 1.29, foot = 0.2, lean = V(0, 0, 0.6), p = V(0, 0, 0.55), eye = 0.5 }), "s" },
	{ 0.38, make({ sy = 1.42, sx = 0.82, foot = -0.1, lean = V(0, 0, -0.5), p = V(0, 1.9, -0.9), pr = V(8, 0, 0), open = 0.9, eye = 1.15 }), "o" },
	{ 0.45, make({ sy = 1.2, sx = 1.0, foot = -0.1, lean = V(0, 0, -1.0), p = V(0, 1.7, -2.2), pr = V(-16, 0, 0), open = 1, eye = 1.15 }), "s" },
	{ 0.5, make({ sy = 0.4, sx = 1.38, foot = 0.38, lean = V(0, 0, -0.5), p = V(0, 0, -2.8), open = 0.35, eye = 0.35 }), "i" },
	{ 0.56, make({ sy = 0.36, sx = 1.42, foot = 0.42, lean = V(0, 0, -0.4), p = V(0, 0, -2.8), eye = 0.35 }), "o" },
	{ 0.68, make({ sy = 1.14, sx = 0.94, p = V(0, 0.1, -2.5), lean = V(0, 0, 0.3) }), "s" },
	{ 0.84, make({ sy = 0.93, sx = 1.04, p = V(0, 0, -1.1), lean = V(0, 0, 0.35) }), "s" },
	{ 1, REST, "s" },
}
function M.Attack(j, u)
	local o = play(SLAM, u)
	if u > 0.1 and u < 0.32 then
		o.lean += V(math.sin(u * 190) * 0.05, 0, 0) -- trembling before it goes
	end
	local w = jelly(u, 0.5, 42, 7)
	o.rip = w * 0.11
	o.wob = math.abs(w) * 0.07
	o.ph = u * 30
	M.Apply(j, o, u * M.AttackDuration)
end

local HIT = {
	{ 0, REST, "s" },
	{ 0.16, make({ sy = 0.78, sx = 1.12, el = 0.16, lean = V(0.25, 0, 1.0), p = V(0, 0, 0.35), pr = V(8, 0, 0), open = 0.5, eye = 0.25 }), "o" },
	{ 0.42, make({ sy = 1.15, sx = 0.93, el = -0.08, lean = V(-0.12, 0, -0.45), p = V(0, 0, 0.2), eye = 0.7 }), "s" },
	{ 0.7, make({ sy = 0.94, sx = 1.03, lean = V(0.05, 0, 0.18) }), "s" },
	{ 1, REST, "s" },
}
function M.Flinch(j, u)
	local o = play(HIT, u)
	o.rip = jelly(u, 0.05, 30, 4) * 0.12
	o.ph = u * 14
	M.Apply(j, o, u * 0.42)
end

return M
