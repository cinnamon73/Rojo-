--!strict
--[[
	AxeMoves — how the axe moves in your own hands.

	A gun only kicks, so GunMoves nudges it from where it rests. An axe goes right across
	the view, and turning it a little at a time about three axes would wobble. Here each
	line says outright where the top hand is, which way the handle points and how the blade
	is turned about it, and one curve runs through them all.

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

-- Back over the right shoulder, flat across to the left and on past it, and low on the way
-- home. The head rides above the fists all the way, or from behind them you would not see it.
local CLEAVE: { Key } = {
	REST,
	{ 0.10, 0.45, -0.30, -0.80, -66, -46, -10, 68 },
	{ 0.20, 0.50, -0.28, -0.75, -94, -57, 0, 86 },
	{ 0.33, 0.05, -0.50, -1.02, 2, -63, 3, 91 },
	{ 0.43, -0.37, -0.46, -0.87, 78, -65, 3, 93 },
	{ 0.57, -0.47, -0.58, -0.76, 104, -60, -5, 92 },
	{ 0.78, -0.04, -0.84, -0.92, 50, -40, -20, 60 },
	{ 1, REST[2], REST[3], REST[4], REST[5], REST[6], REST[7], REST[8] },
}
-- The same from the other side, so that two in a row never look alike.
local BACKHAND: { Key } = {
	REST,
	{ 0.10, -0.28, -0.36, -0.84, 66, -48, -12, -36 },
	{ 0.20, -0.40, -0.34, -0.78, 94, -58, 0, -86 },
	{ 0.33, 0.02, -0.50, -1.02, -3, -63, 0, -91 },
	{ 0.43, 0.42, -0.42, -0.87, -76, -63, 0, -92 },
	{ 0.57, 0.50, -0.48, -0.78, -98, -56, -8, -78 },
	{ 0.78, 0.46, -0.52, -0.88, -42, -36, -25, -14 },
	{ 1, REST[2], REST[3], REST[4], REST[5], REST[6], REST[7], REST[8] },
}
-- Up over the head, straight down the middle, and a moment stuck in the ground before it is
-- pulled free.
local SLAM: { Key } = {
	REST,
	{ 0.11, 0.20, -0.14, -0.88, 3, 8, -12, 12 },
	{ 0.21, 0.09, 0.05, -0.82, 0, 36, 0, 0 },
	{ 0.33, 0.03, -0.50, -1.02, 0, -70, 0, 0 },
	{ 0.39, 0.03, -0.60, -1.00, 0, -80, 0, 0 },
	{ 0.56, 0.03, -0.57, -0.98, 0, -76, 0, 0 },
	{ 0.76, 0.17, -0.58, -0.92, 3, -44, -18, 16 },
	{ 1, REST[2], REST[3], REST[4], REST[5], REST[6], REST[7], REST[8] },
}

AxeMoves.Tracks = { Cleave = CLEAVE, Backhand = BACKHAND, Slam = SLAM } :: { [string]: { Key } }

-- How long a swing looks, unless the next one comes sooner. The blow falls a third of the
-- way in: see Strike in GunConfig.
AxeMoves.Seconds = 0.5

--[[ The axe's place from the eye: at rest if `t` is nil, else that far through a swing.
     `scale` is the size it is drawn at, which is about its own grip. ]]
function AxeMoves.At(swing: string, t: number?, scale: number): CFrame
	local track = AxeMoves.Tracks[swing] or CLEAVE
	local now = math.clamp(t or 0, 0, 1)
	local index = 1
	while index < #track - 1 and now > track[index + 1][1] do
		index += 1
	end
	local a, b = track[index], track[index + 1]
	local before, after = track[math.max(index - 1, 1)], track[math.min(index + 2, #track)]
	local span = b[1] - a[1]
	local k = (now - a[1]) / span
	local k2, k3 = k * k, k * k * k
	-- One curve through all the lines. Easing into each on its own would stop at every one.
	local function at(i: number): number
		local out = if index == 1 then 0 else (b[i] - before[i]) / (b[1] - before[1]) * span
		local into = if index == #track - 1 then 0 else (after[i] - a[i]) / (after[1] - a[1]) * span
		return (2 * k3 - 3 * k2 + 1) * a[i] + (k3 - 2 * k2 + k) * out + (3 * k2 - 2 * k3) * b[i] + (k3 - k2) * into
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
