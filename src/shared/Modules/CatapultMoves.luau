--!nonstrict
--[[
	CatapultMoves — the goblin catapult: a machine, the engineer who works it and
	the goblin in its bucket, all posed together.

	Everything the poses say is in studs and degrees away from how it was modelled,
	except the engineer's hands: HL and HR are where each hand GOES, measured from
	the ground under the middle of the machine, so they can take hold of its handles.

	Everything is rebuilt from RestC0 on every call, so nothing can drift. The limb
	solver is the goblin's. None of the poses are.
]]
local PoseKit = require(script.Parent.PoseKit)
local Tools = require(script.Parent.GunGoblinMoves).Tools
local turn, reach, restOf, set = Tools.turn, Tools.reach, Tools.restOf, Tools.set
local bump, hold, wobble, smooth = PoseKit.bump, PoseKit.hold, PoseKit.wobble, PoseKit.smooth
local V, CF = Vector3.new, CFrame.new
local C = {}

local CREW = {
	"Pelvis", "Waist", "Head", "EarL", "EarR", "Cloth",
	"ShoulderL", "ElbowL", "WristL", "ShoulderR", "ElbowR", "WristR",
	"HipL", "KneeL", "AnkleL", "HipR", "KneeR", "AnkleR",
}
local WHEELS = { "WheelFL", "WheelFR", "WheelBL", "WheelBR" }
local NEEDED = { "Base", "Arm", "Drum", "Flag", "Lantern", "Rider", "RiderArmL", "RiderArmR", "WheelFL", "WheelFR", "WheelBL", "WheelBR" }
for _, name in ipairs(CREW) do
	table.insert(NEEDED, "C" .. name)
end

-- The middle of the root is this far off the ground.
local GROUND = 3
local SOLE, TOE, HEEL = 0.45, 0.84, 0.36
local WHEEL_RADIUS = 1.2
-- The winch: its axle, and its handle's place when the handle is straight up.
local AXLE, HANDLE = V(-2.42, 2.25, 2.55), 0.67

--[[
	b, br    machine move and turn       a        throwing arm, degrees forward
	d        winch turns, degrees        fl, lt   flag and lantern turns
	R, Rr    bucket goblin move and turn aL, aR   his arms
	ra       how much his move is measured from the ground, not the bucket
	wheel    how far the wheels have rolled, degrees
	p, pr, w, h, eL, eR, c, FL, FR, FLr, FRr    the engineer, as for the goblin
	HL, HR, HLr, HRr    his hands            k    how much they ride his chest
	f        how much his feet ride his pelvis, for when he leaves the ground
]]
local kit = PoseKit.new({
	"b", "br", "fl", "lt", "R", "Rr", "aL", "aR",
	"p", "pr", "w", "h", "eL", "eR", "c", "FL", "FR", "FLr", "FRr", "HL", "HR", "HLr", "HRr",
}, { a = 0, d = 0, ra = 0, wheel = 0, k = 0, f = 0 })
local make, play = kit.make, kit.play

-- The solver knows limbs by the goblin's names, so the engineer's lose their C.
local crews = setmetatable({}, { __mode = "k" })
local function crewOf(j, at)
	local known = crews[j]
	if not known then
		known = { Joints = {}, At = {} }
		for _, name in ipairs(CREW) do
			known.Joints[name], known.At[name] = j["C" .. name], at["C" .. name]
		end
		crews[j] = known
	end
	return known.Joints, known.At
end

--[[ `wheels` is only for the death: where each wheel has gone, by itself. ]]
function C.Apply(j, o, wheels)
	local at = restOf(j, NEEDED)
	if not at then
		return
	end
	-- Turns a joint by `move`, and returns where that takes everything beyond it.
	local function hang(parent, name, move)
		j[name].C0 = CF(j[name]:GetAttribute("RestC0").Position) * move
		return parent * CF(at[name]) * move * CF(-at[name])
	end
	local base = hang(CF(), "Base", CF(o.b) * turn(o.br))
	local arm = hang(base, "Arm", turn(V(-o.a, 0, 0)))
	hang(base, "Drum", turn(V(o.d, 0, 0)))
	hang(base, "Flag", turn(o.fl))
	hang(base, "Lantern", turn(o.lt))
	for _, name in ipairs(WHEELS) do
		if wheels then
			local place = CF(at[name]) * wheels[name]
			j[name].C0 = CF(j[name]:GetAttribute("RestC0").Position) * (base * CF(at[name])):Inverse() * place
		else
			-- They stay on the ground while the machine rocks on them.
			local lifted = base:PointToWorldSpace(at[name]) - at[name]
			hang(base, name, CF(0, math.clamp(-lifted.Y, -0.16, 0.16), 0) * turn(V(-o.wheel, 0, 0)))
		end
	end
	local seat = CF(o.R) * turn(o.Rr)
	if o.ra > 0 then
		local free = (arm * CF(at.Rider)):Inverse() * CF(at.Rider) * seat
		seat = seat:Lerp(free, o.ra)
	end
	local rider = hang(arm, "Rider", seat)
	hang(rider, "RiderArmL", turn(o.aL))
	hang(rider, "RiderArmR", turn(o.aR))

	local crew, rest = crewOf(j, at)
	local function bend(parent, name, rotation)
		set(crew, name, rotation)
		return parent * CF(rest[name]) * rotation * CF(-rest[name])
	end
	crew.Pelvis.C0 = CF(crew.Pelvis:GetAttribute("RestC0").Position + o.p) * turn(o.pr)
	local pelvis = CF(rest.Pelvis + o.p) * turn(o.pr) * CF(-rest.Pelvis)
	local chest = bend(pelvis, "Waist", turn(o.w))
	local head = bend(chest, "Head", turn(o.h))
	bend(head, "EarL", turn(o.eL))
	bend(head, "EarR", turn(o.eR))
	bend(pelvis, "Cloth", turn(o.c))
	local ride = CF():Lerp(pelvis, o.f)
	for _, s in ipairs({ "L", "R" }) do
		local sx = if s == "L" then -1 else 1
		local move, tilt = o["F" .. s], math.rad(o["F" .. s .. "r"].X)
		local rise = SOLE * math.cos(tilt) + (if tilt < 0 then TOE else HEEL) * math.abs(math.sin(tilt)) - SOLE
		local foot = ride * (rest["Ankle" .. s] + V(move.X, math.max(move.Y, rise * (1 - o.f)), move.Z))
		local shin = reach(crew, rest, "Hip" .. s, "Knee" .. s, "Ankle" .. s, pelvis, foot, ride.Rotation * V(sx * 0.35, 0, -1))
		set(crew, "Ankle" .. s, shin:Inverse() * ride.Rotation * turn(o["F" .. s .. "r"]))
		local target = o["H" .. s] - V(0, GROUND, 0)
		target = target:Lerp(chest * target, o.k)
		local lower = reach(crew, rest, "Shoulder" .. s, "Elbow" .. s, "Wrist" .. s, chest, target, chest.Rotation * V(sx, -0.7, 0.5))
		set(crew, "Wrist" .. s, lower:Inverse() * CF():Lerp(chest.Rotation, o.k) * turn(o["H" .. s .. "r"]))
	end
end

-- Wrists, just behind whatever is being held.
local BAR_L, BAR_R = V(-3.3, 2.5, 3.5), V(-2.3, 2.5, 3.5)
local GRIP_L, GRIP_R = V(78, 0, 0), V(0, 0, 80)

--[[ Where the winch's handle is. ]]
local function handle(degrees)
	local a = math.rad(degrees)
	return AXLE + V(0, math.cos(a) * HANDLE, math.sin(a) * HANDLE)
end

local STANCE = make({
	p = V(0, -0.1, -0.1), pr = V(-4, 0, 0), w = V(-9, 0, 0), h = V(9, 0, 0),
	FL = V(-0.1, 0, 0.12), FR = V(0.08, 0, -0.22), FLr = V(0, 14, 0), FRr = V(0, -10, 0),
	HL = BAR_L, HR = BAR_R, HLr = GRIP_L, HRr = GRIP_R,
	aL = V(0, 0, 0), aR = V(0, 0, 0),
})

local function breeze(o, t, gust)
	o.fl += V(0, math.sin(t * 1.9) * 7 * gust, 0) + V(0, math.sin(t * 5.3) * 4 * gust, 0)
	o.lt += V(math.sin(t * 1.7) * 3, 0, math.sin(t * 2.2) * 4)
end

--[[ A ten second loop. The engineer pats his machine, wipes his goggles and tells the
     goblin in the bucket to sit down, who is far too excited to. ]]
function C.Idle(j, t)
	local o = make({}, STANCE)
	local breath = math.sin(t * 2.2)
	breeze(o, t, 1)
	o.p += V(0, breath * 0.025, 0)
	o.w += V(breath * 2, 0, 0)
	o.h += V(-breath * 1.5, 0, 0)
	o.c += V(breath * 2, 0, 0)
	local c = t % 10

	-- The bucket goblin: bobs, and now and then throws both arms about.
	local thrill = hold(c, 0.4, 0.8, 2.6, 3.0) + hold(c, 6.4, 6.7, 8.8, 9.2)
	local wave = math.sin(t * 15)
	o.R += V(0, math.abs(math.sin(t * 7.5)) * 0.16 * thrill, 0)
	o.Rr += V(breath * 2, math.sin(t * 0.9) * 14, wave * 3 * thrill)
	o.aL += V(0, 0, (-26 + wave * 24) * thrill - 6 * breath)
	o.aR += V(0, 0, (26 + wave * 24) * thrill + 6 * breath)
	o.a += math.sin(t * 7.5) * 0.7 * thrill

	-- "Sit down!"
	local shout = hold(c, 1.3, 1.6, 2.7, 3.0)
	local jab = math.sin(t * 13) * shout
	o.h += V(14, -24, 0) * shout + V(jab * 5, 0, 0)
	o.w += V(6, -10, 0) * shout
	o.HR = o.HR:Lerp(V(-1.55, 3.9, 3.45) + V(0, jab * 0.16, -jab * 0.12), shout)
	o.HRr = o.HRr:Lerp(V(20, -14, 0), shout)
	o.Rr += V(0, 30, 0) * shout

	-- Two slaps on the bar, and a proud nod.
	local pat = hold(c, 4.0, 4.25, 5.3, 5.6)
	local slap = math.abs(math.sin((c - 4.25) * 6)) * pat
	o.HL += V(0, 0.5 * slap, 0.05 * slap)
	o.h += V(-8, 18, 6) * pat
	o.eL += V(0, 0, -14 * bump(c, 4.6, 4.8) - 12 * bump(c, 9.0, 9.2))
	o.eR += V(0, 0, 14 * bump(c, 4.6, 4.8) + 12 * bump(c, 9.05, 9.25))

	-- Rubs a goggle with the back of his glove.
	local rub = hold(c, 7.2, 7.55, 8.5, 8.85)
	o.HL = o.HL:Lerp(V(-3.35, 4.25, 3.3) + V(math.sin(t * 16) * 0.12, 0, 0), rub)
	o.HLr = o.HLr:Lerp(V(150, 0, -20), rub)
	o.h += V(-12, 8, -6) * rub
	C.Apply(j, o)
end

--[[ Rolling: he leans his whole weight into the bar and the machine rattles. ]]
local STEPS, PLANTED, REACH = 2.3, 0.52, 0.62
C.WalkSpeed = STEPS * 2 * REACH / PLANTED -- studs a second at which his feet do not slide
local function stride(ph)
	ph %= 1
	if ph < PLANTED then
		local u = ph / PLANTED
		return V(0, 0, -REACH + 2 * REACH * u), V(12 * (1 - math.min(1, u * 4)) - math.max(0, u - 0.5) * 80, 0, 0)
	end
	local u = (ph - PLANTED) / (1 - PLANTED)
	return V(0, math.sin(u * math.pi) * 0.42, REACH - 2 * REACH * smooth(u)),
		V(-40 * (1 - u) + 12 * u, 0, 0)
end
function C.Walk(j, t)
	local ph = t * STEPS
	local a = ph * math.pi * 2
	local fl, flr = stride(ph)
	local fr, frr = stride(ph + 0.5)
	local shove = math.cos(a * 2 - 0.6)
	local rattle = math.sin(t * 23) * 0.5 + math.sin(t * 37) * 0.5
	local rut = math.max(0, math.sin(t * 2.7)) ^ 6 -- a stone under one wheel
	local o = make({
		b = V(0, rattle * 0.02 + rut * 0.07, 0), br = V(rattle * 0.5 + rut * 1.6, 0, rattle * 0.4 + rut * 2.2),
		a = -rattle * 0.6 - rut * 1.5, wheel = math.deg(t * C.WalkSpeed / WHEEL_RADIUS),
		R = V(0, math.max(0, rattle) * 0.05 + rut * 0.14, 0), Rr = V(-6 + rattle * 2, math.sin(t * 1.3) * 10, -rut * 9 + math.sin(t * 4) * 4),
		-- holding on to the rim
		aL = V(0, 0, 38 + rattle * 4 - rut * 40), aR = V(0, 0, -38 - rattle * 4 + rut * 40),
		p = V(math.sin(a) * 0.05, -0.34 - shove * 0.05, 0.3), pr = V(-24, math.cos(a) * 7, 0), w = V(-13 - shove * 3, math.cos(a) * -8, 0),
		h = V(27 + shove * 3, math.cos(a) * 2, math.sin(a) * 3),
		FL = fl + V(0, 0, 0.62), FR = fr + V(0, 0, 0.62), FLr = flr, FRr = frr,
		eL = V(0, 14 + shove * 6, -shove * 6), eR = V(0, -14 - shove * 6, shove * 6), c = V(18 + shove * 10, 0, 0),
	}, STANCE)
	breeze(o, t * 1.6, 1.5)
	o.fl += V(0, 0, 0)
	o.lt += V(rattle * 6 + 5, 0, rut * 18)
	C.Apply(j, o)
end

--[[
	The throw. He points where it is going, boots the catch out, and the arm slams
	into the bar. Then he winds it back down while the next goblin scrambles in.
	The goblin leaves at AttackImpactPhase.
]]
C.AttackDuration, C.ThrowAt = 6.2, 1.05
C.AttackImpactPhase = C.ThrowAt / C.AttackDuration
-- Where the thrown goblin's middle is as he leaves, from the machine's feet: across, up, back.
C.ThrowFrom = V(0, 7.2, 0.9)
local TOP = 56
local WIND, WOUND, TURNS = 2.35, 4.35, 4
local CREWED = {
	{ 0, STANCE, "s" },
	{ 0.38, make({ -- points the way
		p = V(-0.1, 0.02, 0.05), pr = V(3, -14, 0), w = V(4, -10, 0), h = V(4, 14, 0), HR = V(-1.6, 3.5, 2.95), HRr = V(0, 0, 0), HL = V(-3.75, 2.2, 3.75), HLr = V(20, 0, -30),
		FR = V(0.12, 0, -0.3), eL = V(0, -10, 14), eR = V(0, 10, -14) }, STANCE), "o" },
	{ 0.62, make({
		p = V(-0.1, -0.06, 0.02), pr = V(0, -12, 0), w = V(-6, -8, 0), h = V(8, 12, 0), HR = V(-1.6, 3.25, 2.9), HL = V(-3.75, 2.2, 3.75), HLr = V(20, 0, -30), HRr = V(-14, 0, 0) }, STANCE), "s" },
	{ 0.86, make({ -- knee right up
		p = V(-0.16, 0.06, 0.3), pr = V(14, -6, 5), w = V(8, 6, -4), h = V(-10, 4, 0), HR = V(-1.75, 3.2, 4.0), HRr = V(30, 0, 30), HL = V(-4.1, 3.1, 3.9), HLr = V(40, 0, -70),
		FR = V(0.25, 1.25, -0.25), FRr = V(16, 0, 0), FL = V(-0.05, 0, 0.12), eL = V(0, -18, -10), eR = V(0, 18, 10), c = V(30, 0, 0) }, STANCE), "s" },
	{ 1.05, make({ -- and boots it
		p = V(-0.06, -0.08, -0.08), pr = V(8, -10, 0), w = V(-14, 0, 0), h = V(6, 6, 0), HR = V(-1.6, 2.5, 4.3), HRr = V(-30, 0, 20), HL = V(-3.95, 2.6, 3.6), HLr = V(20, 0, -50),
		FR = V(0.35, 0.95, -1.0), FRr = V(38, 0, 0), eL = V(0, 20, 12), eR = V(0, -20, -12), c = V(44, 0, 0) }, STANCE), "i" },
	{ 1.3, make({ -- ducks from the bang
		p = V(-0.2, -0.42, 0.3), pr = V(-8, -8, 0), w = V(-20, 0, 0), h = V(-4, 0, 6), HR = V(-2.1, 4.35, 3.95), HRr = V(120, 0, 20), HL = V(-3.4, 4.35, 3.95), HLr = V(140, 0, -20),
		FR = V(0.12, 0, 0.1), eL = V(0, 30, 24), eR = V(0, -30, -24) }, STANCE), "o" },
	{ 1.62, make({ -- a look over the top, hand to his brow
		p = V(-0.1, 0.02, 0), pr = V(2, 0, 0), w = V(4, 0, 0), h = V(14, -4, 0), HR = V(-2.2, 4.2, 3.35), HRr = V(70, 0, 80), HL = V(-3.75, 2.2, 3.9), HLr = V(10, 0, -20) }, STANCE), "s" },
	{ 1.88, make({
		p = V(-0.1, 0.04, 0), pr = V(3, 0, 0), w = V(5, 0, 0), h = V(16, 0, 0), HR = V(-2.2, 4.25, 3.35), HRr = V(70, 0, 80), HL = V(-3.75, 2.2, 3.9), HLr = V(10, 0, -20), eL = V(0, 0, -14), eR = V(0, 0, 14) }, STANCE), "s" },
	{ 2.08, make({ -- yes!
		p = V(-0.1, -0.16, 0), w = V(-10, -10, 0), h = V(6, 6, 0), HR = V(-1.8, 2.5, 3.8), HRr = V(60, 0, 20), HL = V(-3.75, 2.3, 3.8), HLr = V(10, 0, -20) }, STANCE), "s" },
}
local CRANKING = make({
	p = V(0.12, -0.2, -0.62), pr = V(-10, -6, 0), w = V(-16, -4, 0), h = V(16, 4, 0),
	FL = V(-0.2, 0, -0.1), FR = V(0.2, 0, -0.62), FLr = V(0, 18, 0), FRr = V(0, -14, 0),
}, STANCE)

function C.Attack(j, u)
	local t = u * C.AttackDuration
	local o
	if t < 2.08 then
		o = play(CREWED, t)
	else
		-- Winding, with a hand each side of the handle and his back in it.
		local spun = math.clamp((t - WIND) / (WOUND - WIND), 0, 1)
		local degrees = -360 * TURNS * (spun * 0.75 + smooth(spun) * 0.25)
		local at = handle(degrees)
		o = make({}, CRANKING)
		o.HL, o.HR = at + V(-0.35, 0.04, 0.24), at + V(0.12, 0.04, 0.24)
		local up, back = (at.Y - AXLE.Y) / HANDLE, (at.Z - AXLE.Z) / HANDLE
		o.p += V(0, up * 0.13, back * 0.16)
		o.w += V(up * 9 + back * 3, 0, 0)
		o.h += V(-up * 6, 0, back * 5)
		o.eL += V(0, back * 8, -up * 8)
		o.eR += V(0, -back * 8, up * 8)
		o.c += V(10 + back * 10, 0, 0)
		o = kit.mix(play(CREWED, 2.08), o, smooth(math.clamp((t - 2.08) / (WIND - 2.08), 0, 1)))
		o = kit.mix(o, STANCE, smooth(math.clamp((t - WOUND - 0.05) / 0.5, 0, 1)))
		-- Wipes his brow and waves the next one off.
		local salute = hold(t, 5.1, 5.35, 5.75, 6.1)
		o.HL = o.HL:Lerp(V(-3.3, 4.3, 3.45), salute)
		o.HLr = o.HLr:Lerp(V(90, 0, -70), salute)
		o.h += V(8, -14, 0) * salute
	end

	-- The arm: a last creak back, the slam, then wound down in time with the handle.
	local since = t - C.ThrowAt
	if since < 0 then
		o.a = -2.5 * hold(t, 0.4, 0.8, 1.04, 1.05) + math.sin(t * 60) * 0.5 * hold(t, 0.75, 0.9, 1.04, 1.05)
	else
		local rise = math.min(since / 0.1, 1)
		local rebound = if since > 0.1 then math.abs(math.sin((since - 0.1) * 11)) * 15 * math.exp(-(since - 0.1) * 4.2) else 0
		local spun = math.clamp((t - WIND) / (WOUND - WIND), 0, 1)
		o.a = (TOP * rise * rise - rebound) * (1 - (spun * 0.75 + smooth(spun) * 0.25))
		-- The winch runs out in a blur, then comes back with him turning it.
		o.d = if t < WIND then 360 * TURNS * smooth(math.min(since / 0.35, 1)) else 360 * TURNS * (1 - (spun * 0.75 + smooth(spun) * 0.25))
		-- The whole machine bucks onto its front wheels.
		local buck = if since > 0.07 then math.exp(-(since - 0.07) * 4.5) * math.sin((since - 0.07) * 13) else 0
		o.br += V(-math.max(buck, -0.4) * 11, 0, wobble(t, C.ThrowAt + 0.07, 27, 6) * 1.5)
		o.b += V(0, math.abs(buck) * 0.35, -math.max(0, buck) * 0.4)
		o.fl += V(0, buck * 50, 0)
		o.lt += V(buck * 60, 0, buck * 20)
	end
	-- Each turn of the winch drops with a clunk.
	if t > WIND and t < WOUND then
		o.br += V(math.sin((t - WIND) / (WOUND - WIND) * TURNS * math.pi * 2) * 0.5, 0, 0)
	end

	-- The passenger: grips, crouches, and is gone. The next one jumps up from behind.
	if t < C.ThrowAt then
		local brace = hold(t, 0.35, 0.65, 2, 3)
		o.R += V(0, -0.16 * brace, 0)
		o.Rr += V(-10 * brace, 0, math.sin(t * 50) * 2 * brace)
		o.aL += V(0, 0, 44 * brace)
		o.aR += V(0, 0, -44 * brace)
	elseif t < 4.4 then
		o.R = V(0, -40, 0) -- out of sight, under the ground
	else
		local jump = math.clamp((t - 4.4) / 0.55, 0, 1)
		local settle = t - 4.95
		if jump < 1 then
			o.ra = 1
			o.R = V(0, -6.6 * (1 - jump) ^ 2 + math.sin(jump * math.pi) * 2.3, 1.9 * (1 - jump))
			o.Rr = V(-30 * (1 - jump) + 20 * bump(jump, 0.5, 1), 180 * (1 - smooth(jump)), 0)
			o.aL, o.aR = V(0, 0, -40 * (1 - jump)), V(0, 0, 40 * (1 - jump))
		else
			local squash = math.exp(-settle * 6) * math.cos(settle * 17)
			o.R += V(0, -0.2 * squash, 0)
			o.a += -3.5 * math.exp(-settle * 5) * math.cos(settle * 15)
			o.Rr += V(0, 0, squash * 8)
			local cheer = hold(settle, 0.15, 0.35, 0.8, 1.15)
			o.aL += V(0, 0, (-30 + math.sin(t * 16) * 22) * cheer)
			o.aR += V(0, 0, (30 + math.sin(t * 16) * 22) * cheer)
		end
	end
	breeze(o, t, 1)
	C.Apply(j, o)
end

--[[ Hit: splinters, a lurch, the engineer hides behind the bar and his passenger
     nearly falls out. ]]
C.FlinchSeconds = 0.6
local HURT = {
	{ 0, STANCE, "s" },
	{ 0.18, make({
		p = V(-0.1, -0.5, 0.42), pr = V(-12, 10, 4), w = V(-24, 6, 0), h = V(-8, 12, 14), HR = V(-2.2, 4.3, 4.0), HRr = V(130, 0, 20), HL = V(-3.4, 4.3, 4.0), HLr = V(150, 0, -20),
		FR = V(0.15, 0, 0.25), eL = V(0, 32, 26), eR = V(0, -32, -26), c = V(20, 0, 0) }, STANCE), "o" },
	{ 0.55, make({
		p = V(-0.05, -0.42, 0.3), pr = V(-10, 4, 0), w = V(-18, 2, 0), h = V(4, -6, -6), HR = V(-2.25, 4.0, 3.8), HRr = V(100, 0, 30), HL = V(-3.35, 4.1, 3.9), HLr = V(130, 0, -20), eL = V(0, 16, 14), eR = V(0, -16, -14) }, STANCE), "s" },
	{ 1, STANCE, "s" },
}
function C.Flinch(j, u)
	local o = play(HURT, u)
	local jolt = if u < 0.06 then u / 0.06 else math.exp(-(u - 0.06) * 5)
	local shake = jolt * math.sin(u * 34)
	o.b += V(shake * 0.1, math.abs(shake) * 0.12, jolt * 0.28)
	o.br += V(jolt * 3.5, shake * 1.6, shake * 3.4)
	o.a += shake * -3
	o.R += V(shake * 0.1, math.abs(shake) * 0.25, 0)
	o.Rr += V(jolt * 12, 0, shake * -20)
	o.aL += V(0, 0, 40 * jolt)
	o.aR += V(0, 0, -40 * jolt)
	o.fl += V(0, shake * 24, 0)
	o.lt += V(jolt * -30, 0, shake * 26)
	C.Apply(j, o)
end

--[[ Death. It goes off half wound: the arm snaps over the bar, the wheels leave
     in four directions and the frame drops on its belly. The passenger goes straight
     up and comes down on his head. The engineer lands on his back, and one wheel
     rolls round him before it falls over. The last pose holds. ]]
C.DeathDuration = 3
local BLOWN = make({
	p = V(-0.5, -1.05, 2.9), pr = V(88, 24, 0), w = V(4, 0, 0), h = V(4, 10, 6), HL = V(-4.75, 3.0, 4.1), HR = V(-0.75, 3.0, 4.1), HLr = V(0, 0, -70), HRr = V(0, 0, 70),
	FL = V(-0.3, 0.05, 0.1), FR = V(0.3, 0.05, 0), eL = V(0, 0, 14), eR = V(0, 0, -14), c = V(4, 0, 0), k = 1, f = 1,
}, STANCE)
local THROWN = {
	{ 0, STANCE, "s" },
	{ 0.05, make({ p = V(0, 0.1, 0.35), pr = V(14, 6, 0), w = V(20, 0, 0), h = V(-24, 0, 0), HL = V(-4.6, 3.7, 3.4), HR = V(-1.2, 3.7, 3.4), HLr = V(30, 0, -80), HRr = V(30, 0, 80), k = 0.4 }, STANCE), "o" },
	{ 0.14, make({ -- off his feet
		p = V(-0.2, 1.0, 1.4), pr = V(44, 14, 0), w = V(14, 0, 0), h = V(20, 0, 0), HL = V(-4.7, 3.8, 3.2), HR = V(-0.9, 3.9, 3.2), FL = V(-0.2, 0.4, -0.75), FR = V(0.2, 0.55, -0.6), eL = V(0, -30, 20), eR = V(0, 30, -20) }, BLOWN), "o" },
	{ 0.25, make({ h = V(-6, 0, 0), HL = V(-4.6, 3.3, 3.5), HR = V(-0.9, 3.3, 3.5), FL = V(-0.2, 0.3, -0.65), FR = V(0.2, 0.45, -0.5), c = V(50, 0, 0) }, BLOWN), "i" },
	{ 0.31, make({ p = V(-0.5, -0.78, 3.1), pr = V(82, 24, 0), h = V(14, 0, 0), FL = V(-0.25, 0.2, -0.2), FR = V(0.25, 0.3, -0.1) }, BLOWN), "o" },
	{ 0.37, make({ p = V(-0.5, -1.05, 3.1) }, BLOWN), "i" },
	{ 0.6, make({ p = V(-0.5, -1.05, 3.1) }, BLOWN), "s" },
	-- lifts his head to look at what is left, and gives up
	{ 0.7, make({ p = V(-0.5, -1.05, 3.1), w = V(-12, 0, 0), h = V(-34, 6, 0), eL = V(0, 0, -16), eR = V(0, 0, 16) }, BLOWN), "s" },
	{ 0.82, make({ p = V(-0.5, -1.05, 3.1), w = V(-12, 0, 0), h = V(-32, -6, 0) }, BLOWN), "s" },
	{ 0.88, make({ p = V(-0.5, -1.05, 3.1), h = V(12, 0, 0), eL = V(0, 0, 26), eR = V(0, 0, -26) }, BLOWN), "i" },
	{ 1, make({ p = V(-0.5, -1.05, 3.1) }, BLOWN), "s" },
}
-- Where each wheel ends up from where it was, how long it rolls, and which way it falls.
local LOST = {
	WheelFL = { Go = V(-3.4, 0, -2.2), Time = 0.4, Hop = 1.6, Fall = -1 },
	WheelFR = { Go = V(3.8, 0, -1.4), Time = 0.46, Hop = 2.0, Fall = 1 },
	WheelBR = { Go = V(4.4, 0, 1.2), Time = 0.38, Hop = 1.3, Fall = 1 },
	WheelBL = { Go = V(-5.4, 0, 3.6), Time = 0.62, Hop = 1.0, Fall = -1 }, -- the one that wanders
}
local wheelsAt = {}
function C.Death(j, u)
	u = math.min(u, 1)
	local t = u * C.DeathDuration
	local o = play(THROWN, u)

	local fall = math.clamp(t / 0.26, 0, 1) ^ 2
	local thud = if t > 0.26 then math.exp(-(t - 0.26) * 7) * math.abs(math.sin((t - 0.26) * 13)) else 0
	o.b = V(0, 0.35 * bump(t, 0, 0.2) - 1.02 * fall + thud * 0.3, 0)
	o.br = V(-5 * fall - thud * 4, 3 * fall, 7 * fall + thud * 5)
	-- Over the top, and hangs there.
	local over = math.clamp(t / 0.16, 0, 1)
	o.a = 58 * over + (if t > 0.16 then wobble(t, 0.16, 16, 3.5) * 14 else 0)
	o.d = 900 * smooth(math.clamp(t / 0.9, 0, 1))
	local droop = smooth(math.clamp((t - 0.3) / 0.7, 0, 1))
	o.fl = V(0, wobble(t, 0, 14, 3) * 30, -9 * droop)
	o.lt = V(wobble(t, 0, 12, 1.6) * 50, 0, -7 * fall)

	-- Straight up out of the bucket, two somersaults, and down on the pot.
	local flight = math.clamp(t / 1.35, 0, 1)
	o.ra = 1
	o.R = V(1.6 * flight, -1.08 * flight + math.sin(flight * math.pi) * 6.5, 2.6 * flight)
	o.Rr = V(-540 * flight, 40 * flight, 0)
	local dizzy = 1 - math.clamp((t - 1.35) / 0.9, 0, 1)
	if flight < 1 then
		o.aL, o.aR = V(0, 0, math.sin(t * 34) * 50), V(0, 0, math.sin(t * 34 + 1) * 50)
	else
		-- Stuck on his helmet, he tips slowly over sideways.
		local tip = math.clamp((t - 1.75) / 0.5, 0, 1) ^ 2
		o.R += V(1.2 * tip, -1.78 * tip, 0)
		o.Rr += V(0, 0, 78 * tip)
		o.Rr += V(0, 0, math.sin(t * 12) * 7 * dizzy * (1 - tip))
		o.aL, o.aR = V(0, 0, 30 + 20 * dizzy * math.sin(t * 20)), V(0, 0, -30 + 20 * dizzy * math.sin(t * 23))
	end

	for name, lost in pairs(LOST) do
		local rolled = math.clamp(u / lost.Time, 0, 1)
		local gone = 1 - (1 - rolled) ^ 1.8
		local tipped = math.clamp((u - lost.Time * 0.72) / 0.13, 0, 1) ^ 2
		local after = u - lost.Time * 0.72 - 0.13
		local rock = if after > 0 then math.exp(-after * 22) * math.abs(math.cos(after * 60)) * 14 else 0
		local height = math.sin(math.min(rolled * 2.6, 1) * math.pi) * lost.Hop - (WHEEL_RADIUS - 0.3) * tipped + rock * 0.018
		local way = math.atan2(-lost.Go.X, -lost.Go.Z)
		if name == "WheelBL" then
			way += gone * 1.5 -- it curves
		end
		wheelsAt[name] = CF(lost.Go * gone + V(0, height, 0))
			* CFrame.Angles(0, way * math.min(rolled * 3, 1), 0)
			* CFrame.Angles(0, 0, math.rad((90 * tipped - rock) * lost.Fall))
			* CFrame.Angles(-lost.Go.Magnitude * gone / WHEEL_RADIUS, 0, 0)
	end
	C.Apply(j, o, wheelsAt)
end

return C
