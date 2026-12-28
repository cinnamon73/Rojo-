--!nonstrict
--[[
	AlphaMoves — the Alpha, the wolves' boss.

	It has the war wolf's joints, SCALE times the size, so WarWolfMoves' leg solver and
	its pounce do for it too. They only ever see joints of the wolf's own size: `small`
	stands in for the real ones, and the answers are scaled up. The stalk, howl, slash
	and the changes between stages are its own.
]]
local BossPoses = require(script.Parent.BossPoses)
local WarWolfMoves = require(script.Parent.WarWolfMoves)
local bump, hold, smooth = BossPoses.bump, BossPoses.hold, BossPoses.smooth
local V = Vector3.new
local ZERO = V(0, 0, 0)
local G = {}

local SCALE = 2.2

local stand = setmetatable({}, { __mode = "k" })
local function small(j)
	local known = stand[j]
	if known then
		return known
	end
	known = {}
	for name, joint in pairs(j) do
		local rest = joint:GetAttribute("RestC0")
		local restSmall = CFrame.new(rest.Position / SCALE)
		known[name] = {
			C0 = restSmall, C1 = CFrame.new(joint.C1.Position / SCALE), Part0 = joint.Part0, Part1 = joint.Part1,
			GetAttribute = function(_, what)
				return if what == "RestC0" then restSmall else joint:GetAttribute(what)
			end,
		}
	end
	stand[j] = known
	return known
end

--[[ How see-through it is on top of how it was made, 0 to 1. ]]
local faded = setmetatable({}, { __mode = "k" })
local function fade(j, amount)
	if math.abs((faded[j] or 0) - amount) < 0.02 then
		return
	end
	faded[j] = amount
	for _, joint in pairs(j) do
		local part = joint.Part1
		local clear = part:GetAttribute("Clear") or 0
		part.Transparency = clear + (1 - clear) * amount
	end
end

local function big(play, clear)
	return function(j, u)
		local s = small(j)
		play(s, u)
		for name, joint in pairs(s) do
			j[name].C0 = joint.C0.Rotation + joint.C0.Position * SCALE
		end
		fade(j, if clear then clear(u) else 0)
	end
end

--========================================================================
-- Keys, by the names WarWolfMoves.Apply uses
--========================================================================

local usual = { jaw = 4, hk = 0, b = 0, eye = 1, tag = 0 }
for _, name in ipairs({ "p", "pr", "c", "n", "h", "t1", "t2", "t3", "eL", "eR", "FL", "FR", "BL", "BR", "FLr", "FRr", "BLr", "BRr" }) do
	usual[name] = ZERO
end
local K = BossPoses.New(usual)
local make, play = K.make, K.play
local Apply = WarWolfMoves.Apply

-- Heavier than its pack: shoulders over its paws, head slung low between them.
local STANCE = make({
	p = V(0, -0.22, 0.04), pr = V(-3, 0, 0), c = V(-3, 0, 0), n = V(-20, 0, 0), h = V(22, 0, 0), jaw = 8, hk = 8,
	t1 = V(16, 0, 0), t2 = V(6, 0, 0), t3 = V(-10, 0, 0), eL = V(18, 0, 0), eR = V(18, 0, 0),
	FL = V(-0.12, 0, -0.2), FR = V(0.12, 0, 0.1), BL = V(-0.08, 0, 0.16), BR = V(0.08, 0, -0.12),
})

G.Idle = big(function(j, t)
	local o = make({}, STANCE)
	local breath, sway = math.sin(t * 1.7), math.sin(t * 0.7)
	o.p += V(sway * 0.07, breath * 0.04, 0)
	o.c += V(breath * 1.4, 0, sway * 1.6)
	o.n += V(breath * -1.4, sway * 7, 0)
	o.h += V(0, sway * 6, sway * 2)
	o.jaw += 5 + breath * 4
	o.hk += breath * 5
	o.t1 += V(math.sin(t * 1.1) * 3, math.sin(t * 1.2) * 11, 0)
	o.t2 += V(0, math.sin(t * 1.2 - 0.7) * 12, 0)
	o.t3 += V(0, math.sin(t * 1.2 - 1.4) * 14, 0)
	-- A snarl, with the lips and the hackles in it.
	local snarl = hold(t % 6, 3.2, 3.5, 4.4, 4.9)
	o.h += V(-8, 0, math.sin(t * 30) * 1.6) * snarl
	o.jaw += (8 + math.sin(t * 34) * 3) * snarl
	o.hk += 16 * snarl
	o.eye = 1 + 0.3 * snarl - 0.95 * bump(t % 5, 2, 2.14)
	Apply(j, o)
end)

-- A stalk: four slow beats, one paw at a time, the body sinking between them.
local PLANTED, REACH = 0.62, 0.86
local function pad(f, lift)
	f %= 1
	if f < PLANTED then
		local u = f / PLANTED
		return V(0, 0, -REACH + 2 * REACH * u), V(-math.max(0, u - 0.6) * 60, 0, 0)
	end
	local u = (f - PLANTED) / (1 - PLANTED)
	return V(0, math.sin(u * math.pi) * lift, REACH - 2 * REACH * smooth(u)), V(-26 * (1 - u) - 26 * bump(u, 0, 0.8) + 14 * bump(u, 0.7, 1.02), 0, 0)
end
-- How far one turn of the walk carries it, so WalkRate can keep its paws from sliding.
G.StepStuds = 2 * REACH * SCALE / PLANTED
G.Walk = big(function(j, t)
	local w = t * math.pi * 2
	local bl, blr = pad(t, 0.5)
	local fl, flr = pad(t - 0.25, 0.6)
	local br, brr = pad(t - 0.5, 0.5)
	local fr, frr = pad(t - 0.75, 0.6)
	local beat = math.cos(w * 2)
	Apply(j, make({
		p = V(math.sin(w) * 0.09, -0.34 + beat * 0.06, 0), pr = V(-3 + beat * 1.5, math.sin(w) * 2.5, math.sin(w) * 2.5),
		c = V(-3 - beat * 2, math.sin(w) * -5, math.sin(w + 1) * -4), n = V(-22 + beat * 2, math.sin(w) * 2, 0), h = V(27 - beat * 2.5, 0, 0),
		FL = fl + V(-0.06, 0, -0.05), FR = fr + V(0.06, 0, -0.05), BL = bl, BR = br, FLr = flr, FRr = frr, BLr = blr, BRr = brr,
		t1 = V(18, math.sin(w) * 8, 0), t2 = V(4, math.sin(w - 0.8) * 9, 0), t3 = V(-8, math.sin(w - 1.6) * 10, 0),
		jaw = 12 + beat * 3, hk = 12, tag = math.sin(w * 2) * 10,
	}, STANCE))
end)

--========================================================================
-- Slash: rears, and rakes everything in front of it with one paw, then the other
--========================================================================

G.SlashDuration, G.SlashAt, G.SlashAgain = 1.9, 0.72, 1.16
local SLASH = {
	{ 0, STANCE, "s" },
	{ 0.24, make({ -- up on its back legs, right paw cocked
		p = V(0, 0.1, 0.5), pr = V(26, 8, 0), c = V(8, 14, 0), n = V(-20, 0, 0), h = V(-8, -10, 0), jaw = 34, hk = 34, eye = 1.4,
		FR = V(0.7, 2.7, -0.2), FRr = V(40, 0, 0), FL = V(-0.2, 1.4, -0.4), FLr = V(-30, 0, 0), BL = V(-0.16, 0, 0), BR = V(0.16, 0, 0.1), eL = V(50, 0, 0), eR = V(50, 0, 0) }, STANCE), "o" },
	{ 0.32, make({ p = V(0, 0.12, 0.6), pr = V(28, 10, 0), c = V(8, 18, 0), n = V(-20, 0, 0), h = V(-8, -12, 0), jaw = 38, hk = 34, eye = 1.4,
		FR = V(0.8, 2.9, -0.1), FRr = V(44, 0, 0), FL = V(-0.2, 1.4, -0.4), FLr = V(-30, 0, 0), BL = V(-0.16, 0, 0), BR = V(0.16, 0, 0.1), eL = V(50, 0, 0), eR = V(50, 0, 0) }, STANCE), "s" },
	{ 0.4, make({ -- and across
		p = V(0, -0.35, -0.7), pr = V(2, -12, -4), c = V(-8, -20, 0), n = V(-10, -6, 0), h = V(18, 0, 0), jaw = 46, hk = 34, eye = 1.4,
		FR = V(-1.2, 0.5, -1.6), FRr = V(10, 0, 0), FL = V(-0.4, 0.9, 0.1), BL = V(-0.16, 0, 0), BR = V(0.16, 0, 0.1), BLr = V(-30, 0, 0), BRr = V(-30, 0, 0), eL = V(50, 0, 0), eR = V(50, 0, 0) }, STANCE), "i" },
	{ 0.52, make({ p = V(0, 0.05, -0.4), pr = V(18, -14, 0), c = V(6, -14, 0), n = V(-16, 0, 0), h = V(0, 10, 0), jaw = 30, hk = 34, eye = 1.4,
		FL = V(-0.8, 2.7, -0.4), FLr = V(40, 0, 0), FR = V(0, 0.2, -0.6), BL = V(-0.16, 0, -0.2), BR = V(0.16, 0, 0), eL = V(50, 0, 0), eR = V(50, 0, 0) }, STANCE), "o" },
	{ 0.62, make({ p = V(0, -0.45, -1), pr = V(0, 14, 4), c = V(-8, 20, 0), n = V(-10, 6, 0), h = V(18, 0, 0), jaw = 46, hk = 34, eye = 1.4,
		FL = V(1.2, 0.4, -1.8), FLr = V(10, 0, 0), FR = V(0.3, 0, -0.8), BL = V(-0.16, 0, -0.2), BR = V(0.16, 0, 0), BLr = V(-34, 0, 0), BRr = V(-34, 0, 0), eL = V(50, 0, 0), eR = V(50, 0, 0) }, STANCE), "i" },
	{ 0.78, make({ p = V(0, -0.5, -0.5), FL = V(0.2, 0, -0.8), FR = V(0.3, 0, -0.6), jaw = 16, hk = 20 }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
G.Slash = big(function(j, u)
	Apply(j, play(SLASH, u))
end)

--========================================================================
-- Howl: calls the pack
--========================================================================

G.HowlDuration, G.HowlAt = 3, 1.05
local THROWN_BACK = make({
	p = V(0, -0.35, 0.35), pr = V(9, 0, 0), c = V(11, 0, 0), n = V(38, 0, 0), h = V(36, 0, 0), jaw = 30, hk = 30, eye = 0.2,
	FL = V(-0.2, 0, -0.1), FR = V(0.2, 0, 0), eL = V(56, 0, 0), eR = V(56, 0, 0), t1 = V(-6, 0, 0), t2 = V(-8, 0, 0), t3 = V(-12, 0, 0),
}, STANCE)
local HOWL = {
	{ 0, STANCE, "s" }, { 0.2, make({ p = V(0, -0.62, 0.3), n = V(-44, 0, 0), h = V(-6, 0, 0), jaw = 2, hk = 10 }, STANCE), "s" },
	{ 0.36, THROWN_BACK, "o" }, { 0.8, THROWN_BACK, "s" }, { 1, STANCE, "s" },
}
G.Howl = big(function(j, u)
	local o = play(HOWL, u)
	local on = hold(u, 0.32, 0.4, 0.74, 0.84)
	local tremble = math.sin(u * 110) * on
	o.h += V(tremble * 1.4, math.sin(u * 16) * 7 * on, 0)
	o.jaw += tremble * 4
	o.c += V(0, 0, math.sin(u * 14) * 3 * on)
	Apply(j, o)
end)

--========================================================================
-- Between stages
--========================================================================

-- Shot half to death, it buckles, and what heaves itself up is on fire.
G.IgniteDuration, G.IgniteAt = 3, 1.5
local BUCKLED = make({
	p = V(0, -1.15, 0.2), pr = V(-6, 0, 5), c = V(-8, 0, 4), n = V(-34, 0, 0), h = V(-10, 0, 8), jaw = 4, eye = 0.15,
	FL = V(-0.35, 0, -0.5), FR = V(0.35, 0, -0.3), BL = V(-0.3, 0, 0.1), BR = V(0.3, 0, -0.1), eL = V(50, 0, 0), eR = V(50, 0, 0), t1 = V(40, 0, 0),
}, STANCE)
local IGNITE = {
	{ 0, STANCE, "s" }, { 0.12, make({ p = V(0.1, 0, 0.4), pr = V(10, -8, -8), n = V(20, -22, 0), h = V(8, -20, -18), jaw = 40 }, STANCE), "o" },
	{ 0.3, BUCKLED, "s" }, { 0.48, make({ p = V(0, -1.25, 0.2) }, BUCKLED), "s" },
	{ 0.6, make({ p = V(0, 0.2, 0.3), pr = V(20, 0, 0), c = V(10, 0, 0), n = V(20, 0, 0), h = V(22, 0, 0), jaw = 52, hk = 40, eye = 1.5,
		FL = V(-0.4, 1.6, -0.5), FR = V(0.4, 1.4, -0.4), FLr = V(-20, 0, 0), FRr = V(-20, 0, 0), BL = V(-0.2, 0, 0.1), BR = V(0.2, 0, 0), eL = V(56, 0, 0), eR = V(56, 0, 0), t1 = V(-10, 0, 0) }, STANCE), "o" },
	{ 0.72, make({ p = V(0, -0.7, 0), pr = V(-4, 0, 0), n = V(-6, 0, 0), h = V(24, 0, 0), jaw = 50, hk = 40, eye = 1.5, FL = V(-0.4, 0, -0.5), FR = V(0.4, 0, -0.4), eL = V(56, 0, 0), eR = V(56, 0, 0) }, STANCE), "i" },
	{ 0.88, make({ p = V(0, -0.6, 0), n = V(-6, 0, 0), h = V(22, 0, 0), jaw = 44, hk = 36, eye = 1.4, FL = V(-0.4, 0, -0.5), FR = V(0.4, 0, -0.4), eL = V(56, 0, 0), eR = V(56, 0, 0) }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
G.Ignite = big(function(j, u)
	local o = play(IGNITE, u)
	local shake = math.sin(u * 140) * (0.4 * hold(u, 0.3, 0.36, 0.5, 0.56) + hold(u, 0.62, 0.7, 0.84, 0.92))
	o.h += V(0, shake * 4, shake * 3)
	o.c += V(0, 0, shake * 2)
	Apply(j, o)
end)

-- It dies. It really does look like it. Then its ghost stands up out of it.
G.AriseDuration, G.AriseAt = 4.4, 2.3
local DYING = 2.1
local RISEN = make({
	p = V(0, 0.9, 0), pr = V(16, 0, 0), c = V(8, 0, 0), n = V(16, 0, 0), h = V(20, 0, 0), jaw = 40, hk = 30, eye = 1.5, b = 0.6,
	FL = V(-0.1, 0.2, -0.3), FR = V(0.1, 0.1, -0.2), BL = V(-0.1, -0.4, 0.5), BR = V(0.1, -0.5, 0.7), FLr = V(-40, 0, 0), FRr = V(-40, 0, 0), BLr = V(-50, 0, 0), BRr = V(-50, 0, 0),
	t1 = V(-12, 0, 0), eL = V(50, 0, 0), eR = V(50, 0, 0),
}, STANCE)
local ARISE = { { 0, make({ p = V(0, -1.7, 0), n = V(-30, 0, 0), eye = 0 }, STANCE), "s" }, { 0.45, RISEN, "o" }, { 0.72, RISEN, "s" }, { 1, STANCE, "s" } }
G.Arise = big(function(j, u)
	local t = u * G.AriseDuration
	if t < G.AriseAt then
		WarWolfMoves.Death(j, math.min(t / DYING, 1))
	else
		Apply(j, play(ARISE, (t - G.AriseAt) / (G.AriseDuration - G.AriseAt)))
	end
end, function(u)
	local t = u * G.AriseDuration
	return if t < G.AriseAt then 0 else 0.7 * (1 - smooth(math.clamp((t - G.AriseAt) / 0.9, 0, 1)))
end)

-- The ghost goes somewhere else.
G.VanishDuration, G.AppearDuration = 0.7, 0.55
local VANISH = { { 0, STANCE, "s" }, { 1, make({ p = V(0, 0.4, -1.2), pr = V(14, 0, 0), jaw = 40, hk = 30, b = 0.6, FL = V(0, 0.8, -1), FR = V(0, 0.6, -0.8) }, STANCE), "i" } }
G.Vanish = big(function(j, u)
	Apply(j, play(VANISH, u))
end, smooth)
local APPEAR = { { 0, make({ p = V(0, -0.8, 0.4), n = V(-10, 0, 0), jaw = 40, hk = 36, eye = 1.6 }, STANCE), "s" }, { 1, STANCE, "s" } }
G.Appear = big(function(j, u)
	Apply(j, play(APPEAR, u))
end, function(u)
	return 1 - smooth(u)
end)

--========================================================================
-- The wolf's own, at its size
--========================================================================

G.PounceReady, G.PounceFly = big(WarWolfMoves.PounceReady), big(WarWolfMoves.PounceFly)
G.PounceLand, G.Knocked = big(WarWolfMoves.PounceLand), big(WarWolfMoves.Knocked)
G.Flinch, G.Death = big(WarWolfMoves.Flinch), big(WarWolfMoves.Death)
-- Bigger is slower.
G.ReadySeconds, G.LandSeconds, G.KnockedSeconds, G.DeathDuration = 1, 0.65, 2.8, 2.4

return G
