--!strict
--[[
	SunPath — the way a Zealot's wave of fire runs.

	It keeps to the ground, up slopes and down them, and stops at a wall. Aimed well up, it
	flies straight instead. MeleeService asks for what it hits and AblazeFX for what it
	looks like, so the two agree.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local SunPath = {}

SunPath.Step = 5 -- studs from one place to the next

local RIDE = 3 -- how high it runs
local UP = 0.25 -- looking higher than this throws it into the air
local DROP = 5 -- the most it comes down in a step, if it began in the air

export type Place = { At: Vector3, Ground: Vector3? }

--[[ What fire should go through: people, enemies, leaves. ]]
function SunPath.Solid(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local exclude: { Instance } = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	local horde = Workspace:FindFirstChild("Horde")
	if horde then
		table.insert(exclude, horde)
	end
	params.FilterDescendantsInstances = exclude
	return params
end

--[[ The ground under a place, if it is near. ]]
function SunPath.Ground(at: Vector3, solid: RaycastParams): Vector3?
	local hit = Workspace:Raycast(at + Vector3.new(0, 3, 0), Vector3.new(0, -24, 0), solid)
	return if hit then hit.Position else nil
end

--[[ Every place it passes, one Step apart. `look` need not be level. ]]
function SunPath.Run(from: Vector3, look: Vector3, range: number, solid: RaycastParams): { Place }
	local flies = look.Y > UP
	local level = Vector3.new(look.X, 0, look.Z)
	local way = if flies then look.Unit elseif level.Magnitude > 0.01 then level.Unit else Vector3.zAxis
	local places: { Place } = {}
	local last = from
	for _ = 1, math.floor(range / SunPath.Step) do
		local at, ground = last + way * SunPath.Step, nil :: Vector3?
		if not flies then
			ground = SunPath.Ground(at + Vector3.new(0, 3, 0), solid)
			if ground then
				local low = ground.Y + RIDE
				if low < at.Y - DROP then
					ground = nil -- still on its way down
				end
				at = Vector3.new(at.X, math.max(low, at.Y - DROP), at.Z)
			end
		end
		if Workspace:Raycast(last, at - last, solid) then
			break
		end
		table.insert(places, { At = at, Ground = ground })
		last = at
	end
	return places
end

return SunPath
