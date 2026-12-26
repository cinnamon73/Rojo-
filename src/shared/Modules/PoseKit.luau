--!nonstrict
--[[
	PoseKit — the keyframe arithmetic behind an enemy's poses.

	A pose is a table of named Vector3s and numbers. new() is told the names and
	what each number usually is, and gives back make, to fill in a pose, and play,
	to read a list of { when, pose, easing }. The poses themselves live with each
	enemy and are never shared.
]]
local PoseKit = {}

local ZERO = Vector3.new(0, 0, 0)

local function smooth(t)
	return t * t * (3 - 2 * t)
end
PoseKit.smooth = smooth

local EASE = {
	s = smooth,
	i = function(t) return t * t end,
	o = function(t) return 1 - (1 - t) ^ 3 end,
	l = function(t) return t end,
}

--[[ 0 up to 1 and back, between a and b. ]]
function PoseKit.bump(t, a, b)
	return if t <= a or t >= b then 0 else math.sin((t - a) / (b - a) * math.pi)
end

--[[ 0 to 1 between a and b, back to 0 between c and d. ]]
function PoseKit.hold(t, a, b, c, d)
	return smooth(math.clamp((t - a) / (b - a), 0, 1)) * (1 - smooth(math.clamp((t - c) / (d - c), 0, 1)))
end

--[[ A knock at `start` that shakes itself out. ]]
function PoseKit.wobble(t, start, speed, fade)
	return if t <= start then 0 else math.sin((t - start) * speed) * math.exp(-(t - start) * fade)
end

function PoseKit.new(vectors, numbers)
	local kit = {}
	function kit.make(t, from)
		local o = {}
		for _, f in ipairs(vectors) do
			o[f] = t[f] or (from and from[f]) or ZERO
		end
		for f, usual in pairs(numbers) do
			o[f] = t[f] or (from and from[f]) or usual
		end
		return o
	end
	function kit.mix(a, b, u)
		local o = {}
		for _, f in ipairs(vectors) do
			o[f] = a[f]:Lerp(b[f], u)
		end
		for f in pairs(numbers) do
			o[f] = a[f] + (b[f] - a[f]) * u
		end
		return o
	end
	function kit.play(keys, u)
		for i = 2, #keys do
			if u <= keys[i][1] or i == #keys then
				local a, b = keys[i - 1], keys[i]
				return kit.mix(a[2], b[2], EASE[b[3]](math.clamp((u - a[1]) / (b[1] - a[1]), 0, 1)))
			end
		end
		return keys[1][2]
	end
	return kit
end

return PoseKit
