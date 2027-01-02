--!strict
--[[
	Fallen — how the body of a class goes down when its player dies: the knees give, and it
	falls on its back with its arms out.

	Given in studs and turns from the floor it stood on, facing -Z. ClassBody.Lay turns that
	into joints, and DeathController draws it. To look at it, see CLAUDE.md.
]]

local Fallen = {}

Fallen.Seconds = 0.95

local function turn(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

-- How each limb lies, from the one it hangs from.
local LIE: { [string]: CFrame } = {
	UpperTorso = turn(-4, 0, 5),
	Head = turn(-10, 20, 7),
	RightUpperArm = turn(0, -24, 62),
	RightLowerArm = turn(8, 0, 20),
	LeftUpperArm = turn(0, 24, -96),
	LeftLowerArm = turn(8, 0, -24),
	RightUpperLeg = turn(3, 0, 17),
	RightLowerLeg = turn(-5, 0, 0),
	LeftUpperLeg = turn(30, 0, -18),
	LeftLowerLeg = turn(-58, 0, 0),
	RightFoot = turn(-20, -30, 0),
	LeftFoot = turn(-12, 14, 0),
}
-- How far above the floor the hips come to rest. It is what is on their back that decides:
-- a little of it sinks in, which nobody sees from above.
local HIPS: { [string]: number } = {
	Scout = 0.85, Sheriff = 0.75, Gunner = 0.85, Warlock = 0.88, Jester = 0.95, BloodKnight = 0.85, Zealot = 0.5,
}
local BACK = 0.9 -- how far behind where they stood the hips land

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

--[[ `seconds` into it: where the hips are, from the floor they stood on, and how every limb
     is turned. `hips` is how high they are on a body that stands. ]]
function Fallen.At(class: string, hips: number, seconds: number): (CFrame, { [string]: CFrame })
	local u = math.clamp(seconds / Fallen.Seconds, 0, 1)
	local over = smooth((u - 0.06) / 0.72) -- standing to flat on the back
	local down = if u < 0.78 then (u / 0.78) ^ 1.6 else 1 - 0.07 * math.sin((u - 0.78) / 0.22 * math.pi)
	local knees = math.sin(math.pi * math.clamp(u / 0.75, 0, 1))
	local limp = smooth((u - 0.05) / 0.85)

	local high = hips + ((HIPS[class] or 0.8) - hips) * down
	local middle = CFrame.new(0, high, BACK * over) * CFrame.Angles(math.rad(90 * over), 0, 0)
	local turns: { [string]: CFrame } = {}
	for limb, lies in pairs(LIE) do
		turns[limb] = CFrame.identity:Lerp(lies, limp)
	end
	for _, side in ipairs({ "Left", "Right" }) do
		turns[side .. "UpperLeg"] *= CFrame.Angles(math.rad(38 * knees), 0, 0)
		turns[side .. "LowerLeg"] *= CFrame.Angles(math.rad(-78 * knees), 0, 0)
	end
	return middle, turns
end

return Fallen
