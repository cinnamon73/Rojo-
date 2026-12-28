--!nonstrict
--[[
	VillagerMoves — how the people of the town move.

	Six pieces and a pitchfork, so a pose is just angles, in degrees, away from standing
	still: b body, h head, aL aR arms, lL lR legs, g whatever is in the right hand, and
	y how far off the ground. Positive X swings an arm forward and up. `t` is seconds,
	and `seed` keeps two people from moving as one.

	Everything is rebuilt from RestC0, so nothing can drift.
]]
local V = Vector3.new
local ZERO = V(0, 0, 0)
local M = {}

local function pose(j, o)
	local function set(name, turn, lift)
		local joint = j[name]
		if joint then
			local r = turn or ZERO
			joint.C0 = CFrame.new(joint:GetAttribute("RestC0").Position + (lift or ZERO))
				* CFrame.Angles(math.rad(r.X), math.rad(r.Y), math.rad(r.Z))
		end
	end
	set("Body", o.b, V(0, o.y or 0, 0))
	set("Head", o.h)
	set("ArmL", o.aL)
	set("ArmR", o.aR)
	set("LegL", o.lL)
	set("LegR", o.lR)
	set("Grip", o.g)
end

local sin, abs = math.sin, math.abs

--[[ Standing about, looking up and down the street. ]]
function M.Idle(j, t, seed)
	t += seed * 7
	local breath = sin(t * 2)
	local look = math.clamp(sin(t * 0.45) * 2.4, -1, 1)
	pose(j, {
		b = V(breath * 0.8, 0, 0), h = V(-breath, look * 32, look * 3),
		aL = V(breath * 3, 0, -5 - breath * 1.5), aR = V(-breath * 3, 0, 5 + breath * 1.5),
	})
end

function M.Run(j, t, seed)
	local a = t * 13 + seed
	local s = sin(a)
	pose(j, {
		y = abs(math.cos(a)) * 0.22, b = V(-10, s * 7, 0), h = V(8, -s * 7, 0),
		lL = V(s * 52, 0, 0), lR = V(-s * 52, 0, 0), aL = V(-s * 58, 0, -10), aR = V(s * 58, 0, 10),
	})
end

--[[ Running, with both arms in the air. ]]
function M.Flee(j, t, seed)
	local a = t * 15 + seed
	local s = sin(a)
	pose(j, {
		y = abs(math.cos(a)) * 0.24, b = V(-6, s * 9, s * 4), h = V(14, s * 16, 0),
		lL = V(s * 56, 0, 0), lR = V(-s * 56, 0, 0), aL = V(160 + s * 22, 0, -16), aR = V(160 - s * 22, 0, 16),
	})
end

--[[ Shut in: hands to the face, shaking, with a jump at every bang. ]]
function M.Cower(j, t, seed)
	local shake = sin(t * 38 + seed * 5)
	local start = math.max(0, sin(t * 1.9 + seed * 2.4)) ^ 14
	pose(j, {
		y = -0.1 + start * 0.35, b = V(-13 + start * 12, shake * 1.6, shake * 1.2), h = V(-6 + start * 20, sin(t * 1.3 + seed) * 22, shake * 2),
		aL = V(128 + shake * 3, 0, 24), aR = V(128 - shake * 3, 0, -24), lL = V(8, 0, 4), lR = V(-6, 0, -4), g = V(-60, 0, 0),
	})
end

--[[ Calling out through the planks: one arm waving, the other cupped to the mouth. ]]
function M.Shout(j, t, seed)
	local w = sin(t * 11 + seed)
	pose(j, {
		y = abs(sin(t * 5.5 + seed)) * 0.18, b = V(-6, w * 5, 0), h = V(14, -w * 4, 0),
		aL = V(118, 0, 26), aR = V(158, 0, 16 + w * 26), g = V(-90, 0, 0),
	})
end

--[[ Jumping for joy. ]]
function M.Cheer(j, t, seed)
	local a = t * 7 + seed * 1.7
	local up = math.max(0, sin(a))
	pose(j, {
		y = up * 1.15 - math.max(0, -sin(a)) * 0.12, b = V(4 * up, 0, sin(a * 0.5) * 6), h = V(12 * up, 0, sin(a * 0.5) * -8),
		aL = V(150 + up * 24, 0, -20 - up * 14), aR = V(150 + up * 24, 0, 20 + up * 14),
		lL = V(-24 * up, 0, -10 * up), lR = V(-24 * up, 0, 10 * up), g = V(-70, 0, 0),
	})
end

--[[ Lost it all: on his knees, head going slowly from side to side. ]]
function M.Mourn(j, t, seed)
	local sob = abs(sin(t * 3.4 + seed))
	pose(j, {
		y = -0.72, b = V(-20 - sob * 5, 0, 0), h = V(-16 - sob * 6, sin(t * 1.4) * 20, 0),
		aL = V(118 + sob * 8, 0, 30), aR = V(30, 0, 10), lL = V(-72, 0, -6), lR = V(-72, 0, 6), g = V(-20, 0, 0),
	})
end

--========================================================================
-- Barnaby
--========================================================================

--[[ Alone with his cabbages: leans on his fork, and argues with nobody. ]]
function M.Mutter(j, t)
	local c = t % 9
	local rant = math.clamp((c - 4.5) * 3, 0, 1) * math.clamp((8 - c) * 3, 0, 1)
	local w = sin(t * 9)
	pose(j, {
		b = V(-4 + rant * 5, sin(t * 0.7) * 8 + w * 5 * rant, 0), h = V(-6 + rant * 12 + w * 5 * rant, sin(t * 1.1) * 26 * (1 - rant), sin(t * 2.3) * 5),
		-- fork upright beside him, then shaken at the wall
		aR = V(42 + rant * (78 + w * 14), 0, 10), g = V(48 - rant * 62 - w * 10 * rant, 0, 0),
		aL = V(8 + rant * (70 + w * 30), 0, -12),
	})
end

--[[ Charging, fork first, screaming. ]]
function M.Charge(j, t)
	local a = t * 16
	local s = sin(a)
	pose(j, {
		y = abs(math.cos(a)) * 0.26, b = V(-17, s * 6, 0), h = V(20, -s * 6, sin(t * 9) * 8),
		lL = V(s * 60, 0, 0), lR = V(-s * 60, 0, 0), aR = V(56 + s * 5, 0, -14), aL = V(66 - s * 5, 0, 40), g = V(-46, 0, 0),
	})
end

M.PokeSeconds = 0.42
--[[ And stabbing at whatever he has caught up with. ]]
function M.Poke(j, t)
	local u = (t % M.PokeSeconds) / M.PokeSeconds
	local out = if u < 0.35 then (u / 0.35) ^ 2 else 1 - (u - 0.35) / 0.65
	pose(j, {
		y = out * 0.1, b = V(-6 - out * 18, 14 - out * 34, 0), h = V(12 + out * 6, -10 + out * 24, 0),
		lL = V(26 * out + 8, 0, -4), lR = V(-22 * out - 8, 0, 4), aR = V(34 + out * 42, 0, -10), aL = V(50 + out * 30, 0, 34), g = V(-30 - out * 24, 0, 0),
	})
end

--========================================================================
-- Fergus Pennywhistle, who keeps the shop on the lobby island
--========================================================================

--[[ Rubs his hands and looks for customers. `talk` (0 to 1) blends in him telling you
     no with his hands up, and `look` is how far round you are, in degrees. ]]
function M.Keep(j, t, talk, look)
	local quiet = 1 - talk
	local breath, rub = sin(t * 2), sin(t * 8) * math.clamp(sin(t * 0.8) * 3 + 1, 0, 1)
	local w, nod = sin(t * 9), sin(t * 6)
	pose(j, {
		y = abs(sin(t * 4.5)) * 0.1 * talk,
		b = V(breath * 1.2 * quiet + talk * (4 + nod * 1.5), look * 0.3 + w * 3 * talk, sin(t * 0.7) * 2.5 * quiet),
		h = V(-breath - talk * 4 + nod * 3 * talk, look * 0.6 + sin(t * 0.5) * 16 * quiet + sin(t * 7) * 11 * talk, sin(t * 0.9) * 5),
		aL = V(66 + rub * 7 * quiet + talk * (24 + w * 8), 0, 30 * quiet - talk * (22 + w * 16)),
		aR = V(66 - rub * 7 * quiet + talk * (24 - w * 8), 0, -30 * quiet + talk * (22 - w * 16)),
	})
end

return M
