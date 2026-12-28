--!nonstrict
--[[
	BossPoses — what BoneLordMoves, AlphaMoves and MegaSlimeMoves share: keys, easing,
	and joints that only have to be turned about where they rest.

	A pose is a table of vectors and numbers. `New` takes their names and usual values,
	and gives back `make`, `mix` and `play` for poses of that shape.
]]
local V, CF = Vector3.new, CFrame.new
local P = {}

function P.smooth(t)
	return t * t * (3 - 2 * t)
end
P.Ease = {
	s = P.smooth,
	i = function(t) return t * t end,
	o = function(t) return 1 - (1 - t) ^ 3 end,
	l = function(t) return t end,
}

-- 0 to 1 and back, once
function P.bump(t, a, b)
	return if t <= a or t >= b then 0 else math.sin((t - a) / (b - a) * math.pi)
end
-- 0 to 1 and back, holding in between
function P.hold(t, a, b, c, d)
	return P.smooth(math.clamp((t - a) / (b - a), 0, 1)) * (1 - P.smooth(math.clamp((t - c) / (d - c), 0, 1)))
end

--[[ Pitch, yaw and roll in degrees, yaw outermost. ]]
function P.turn(v)
	return CFrame.Angles(0, math.rad(v.Y), 0) * CFrame.Angles(math.rad(v.X), 0, 0) * CFrame.Angles(0, 0, math.rad(v.Z))
end

--[[ Sets a joint from where it rests: moved, then turned. Never adds to what it was. ]]
function P.put(joint, move, rotation)
	joint.C0 = CF(joint:GetAttribute("RestC0").Position + move) * rotation
end

--[[ `usual` maps each name to its usual value, a vector or a number. ]]
function P.New(usual)
	local K = {}
	function K.make(t, from)
		local o = {}
		for name, value in pairs(usual) do
			local given = t[name]
			o[name] = if given ~= nil then given elseif from then from[name] else value
		end
		return o
	end
	function K.mix(a, b, u)
		local o = {}
		for name, value in pairs(usual) do
			o[name] = if type(value) == "number" then a[name] + (b[name] - a[name]) * u else a[name]:Lerp(b[name], u)
		end
		return o
	end
	--[[ keys: { when, pose, how it gets there } ]]
	function K.play(keys, u)
		for i = 2, #keys do
			if u <= keys[i][1] or i == #keys then
				local a, b = keys[i - 1], keys[i]
				return K.mix(a[2], b[2], P.Ease[b[3]](math.clamp((u - a[1]) / (b[1] - a[1]), 0, 1)))
			end
		end
		return keys[1][2]
	end
	return K
end

P.Zero = V(0, 0, 0)

return P
