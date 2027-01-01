--!strict
--[[
	AxeMoves — how the axe moves in your own hands.

	A gun only kicks, so GunMoves nudges it from where it rests. An axe goes right across
	the view, and turning it a little at a time about three axes would wobble. Here each
	line says outright where the top hand is, which way the handle points and how the blade
	is turned about it, and between lines those ease.

	  { time, x, y, z, yaw, pitch, lean, roll }

	The hand is in studs from the eye. At pitch 0 the handle is upright, at -90 it points
	straight ahead; yaw is then to the left, lean tips it left; roll 0 has the blade
	leading downward and 90 to the left. Times are 0 to 1 of the swing.
]]

local GunModels = require(script.Parent.GunModels)

local AxeMoves = {}

type Key = { number }

local WRIST = math.rad(48) -- as far as a wrist bends up or down the handle

local REST: Key = { 0, 0.34, -0.36, -0.94, 6, -22, -34, 30 }

-- Back over the right shoulder, flat across to the left, and low on the way home. The
-- head rides above the fists all the way, or from behind them you would not see it.
local CLEAVE: { Key } = {
	REST,
	{ 0.14, 0.42, -0.34, -0.80, -78, -62, 0, 84 },
	{ 0.36, 0.04, -0.52, -0.98, 4, -58, 0, 90 },
	{ 0.50, -0.36, -0.46, -0.84, 76, -64, 0, 92 },
	{ 0.60, -0.42, -0.52, -0.80, 86, -62, 0, 90 },
	{ 0.80, 0.02, -0.84, -0.94, 42, -44, -14, 58 },
	{ 1, REST[2], REST[3], REST[4], REST[5], REST[6], REST[7], REST[8] },
}
-- Up over the head, straight down the middle, and a moment in the ground.
local SLAM: { Key } = {
	REST,
	{ 0.20, 0.10, 0.00, -0.84, 0, 30, 0, 0 },
	{ 0.36, 0.03, -0.50, -1.00, 0, -68, 0, 0 },
	{ 0.56, 0.03, -0.54, -0.98, 0, -72, 0, 0 },
	{ 1, REST[2], REST[3], REST[4], REST[5], REST[6], REST[7], REST[8] },
}

-- How long a swing looks, unless the next one comes sooner.
AxeMoves.Seconds = 0.46

--[[ The axe's place from the eye: at rest if `t` is nil, else that far through a swing.
     `scale` is the size it is drawn at, which is about its own grip. ]]
function AxeMoves.At(slam: boolean, t: number?, scale: number): CFrame
	local track = if slam then SLAM else CLEAVE
	local before, after = track[1], track[1]
	local now = t or 0
	for _, key in ipairs(track) do
		after = key
		if key[1] >= now then
			break
		end
		before = key
	end
	local k = if after[1] > before[1] then math.clamp((now - before[1]) / (after[1] - before[1]), 0, 1) else 1
	-- The blow itself speeds up into the strike. The rest eases in and out.
	k = if after[1] == 0.36 then k * k else k * k * (3 - 2 * k)
	local function at(i: number): number
		return before[i] + (after[i] - before[i]) * k
	end
	return CFrame.new(at(2), at(3), at(4)) * CFrame.Angles(0, math.rad(at(5)), 0) * CFrame.Angles(0, 0, math.rad(at(7)))
		* CFrame.Angles(math.rad(at(6)), 0, 0) * CFrame.Angles(0, math.rad(at(8)), 0) * CFrame.new(-GunModels.HOLD * scale)
end

--[[
	Turns a hand about the handle, and bends its wrist, so its forearm comes from `elbow`, wherever the axe has
	got to, and puts it `down` the handle from the grip. `axe` and `elbow` are from the eye.
]]
function AxeMoves.Hand(axe: CFrame, elbow: Vector3, down: number, scale: number): CFrame
	local hold = (GunModels.HOLD + Vector3.new(0, down, 0)) * scale
	local toward = axe:PointToObjectSpace(elbow) - hold
	local across = math.atan2(toward.X, toward.Z)
	local up = math.clamp(math.atan2(toward.Y, math.sqrt(toward.X ^ 2 + toward.Z ^ 2)), -WRIST, WRIST)
	return CFrame.new(hold) * CFrame.Angles(0, across, 0) * CFrame.Angles(-up, 0, 0) * CFrame.new(-GunModels.HOLD * scale)
end

return AxeMoves
