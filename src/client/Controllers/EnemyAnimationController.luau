--!strict
--[[
	EnemyAnimationController — poses the sculpted enemy bodies.

	HordeController owns the bodies and says how fast each one is moving and when
	it swings or flinches. This turns that into joint positions, using each
	enemy's own pose set from EnemyAnimation.

	Posing one body costs real time, and there can be 150. Near ones are posed
	every frame, far ones every few frames, and distant ones not at all.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyAnimation = require(ReplicatedStorage:WaitForChild("Modules").EnemyAnimation)
local Quality = require(ReplicatedStorage:WaitForChild("Modules").Quality)

local EnemyAnimationController = {}

-- { distance, frames between poses }
local DETAIL = { { 55, 1 }, { 100, 2 }, { 160, 4 }, { 220, 8 } }
-- On a device that cannot keep up they count as further off, but none of them stop sooner.
local SLOWEST = 12
-- Above this speed the walk cycle plays; below it, idle.
local WALK_THRESHOLD = 0.6
local FLINCH_SECONDS = 0.42
-- How long a move holds its last pose, waiting for the server to say what is next.
local HOLD_SECONDS = 0.25

export type Rigged = {
	Joints: { [string]: any },
	Set: EnemyAnimation.Set,
	Phase: number,
	Slot: number, -- which frame of the cycle it is posed on, to spread the cost
	Owed: number, -- time since it was last posed
	Speed: number,
	OneShot: string?,
	OneShotT: number,
	OneShotLength: number,
	Move: ((any, number) -> ())?, -- which pose function, when OneShot is "Move"
}

local slots = 0
local frame = 0

function EnemyAnimationController.Rig(model: Model): Rigged
	local joints: { [string]: any } = {}
	for _, d in ipairs(model:GetDescendants()) do
		-- Soft bodies are posed through Bones as well as motors.
		if (d:IsA("Motor6D") or d:IsA("Bone")) and d:GetAttribute("RestC0") ~= nil then
			joints[d.Name] = d
		end
	end
	slots += 1
	return {
		Joints = joints,
		Set = EnemyAnimation.Get(model:GetAttribute("Rig") :: string?),
		Phase = math.random() * 10, -- so identical enemies do not march in step
		Slot = slots,
		Owed = 0,
		Speed = 0,
		OneShot = nil,
		OneShotT = 0,
		OneShotLength = 0,
		Move = nil,
	}
end

function EnemyAnimationController.Swing(rigged: Rigged)
	rigged.OneShot = "Attack"
	rigged.OneShotT = 0
	rigged.OneShotLength = rigged.Set.AttackDuration
end

function EnemyAnimationController.Flinch(rigged: Rigged)
	-- Never cancels a swing that is already in the air.
	if rigged.OneShot == nil then
		rigged.OneShot = "Flinch"
		rigged.OneShotT = 0
		rigged.OneShotLength = rigged.Set.FlinchSeconds or FLINCH_SECONDS
	end
end

--[[ Plays one part of a longer move, and holds its last pose for a moment so the
     next part can take over from it. ]]
function EnemyAnimationController.Play(rigged: Rigged, move: (any, number) -> (), seconds: number)
	rigged.OneShot = "Move"
	rigged.OneShotT = 0
	rigged.OneShotLength = seconds
	rigged.Move = move
end

--[[ Plays its death and then holds the last pose. False if it has none. ]]
function EnemyAnimationController.Die(rigged: Rigged): boolean
	if not rigged.Set.Death then
		return false
	end
	rigged.OneShot = "Death"
	rigged.OneShotT = 0
	rigged.OneShotLength = rigged.Set.DeathDuration or 1
	return true
end

--[[ Stands a used body back up, because a far one may walk on unposed. ]]
function EnemyAnimationController.Reset(rigged: Rigged)
	rigged.OneShot = nil
	rigged.Speed = 0
	rigged.Set.Idle(rigged.Joints, rigged.Phase, 0)
end

function EnemyAnimationController.NextFrame()
	frame += 1
end

function EnemyAnimationController.Pose(rigged: Rigged, distance: number, dt: number)
	rigged.Owed += dt
	local every: number? = nil
	local seen = distance * Quality.Now.Far
	for _, level in ipairs(DETAIL) do
		if seen <= level[1] then
			every = level[2]
			break
		end
	end
	if not every and distance <= DETAIL[#DETAIL][1] then
		every = SLOWEST
	end
	if not every or (frame + rigged.Slot) % every ~= 0 then
		return
	end
	local passed = rigged.Owed
	rigged.Owed = 0
	-- Marching is faster than the walks were authored for, so step quicker.
	rigged.Phase += passed * (if rigged.Speed > WALK_THRESHOLD then rigged.Set.WalkRate or 1.3 else 1)

	if rigged.OneShot then
		rigged.OneShotT += passed
		local u = rigged.OneShotT / rigged.OneShotLength
		if rigged.OneShot == "Death" then
			local die = rigged.Set.Death
			-- Once it is lying still there is nothing left to work out.
			if die and rigged.OneShotT - passed < rigged.OneShotLength then
				die(rigged.Joints, math.min(u, 1))
			end
			return
		elseif rigged.OneShot == "Move" and rigged.Move and rigged.OneShotT < rigged.OneShotLength + HOLD_SECONDS then
			rigged.Move(rigged.Joints, math.min(u, 1))
			return
		elseif u >= 1 then
			rigged.OneShot = nil
		elseif rigged.OneShot == "Attack" then
			rigged.Set.Attack(rigged.Joints, u, 0)
			return
		else
			rigged.Set.Flinch(rigged.Joints, u, 0)
			return
		end
	end
	if rigged.Speed > WALK_THRESHOLD then
		rigged.Set.Walk(rigged.Joints, rigged.Phase, 0)
	else
		rigged.Set.Idle(rigged.Joints, rigged.Phase, 0)
	end
end

return EnemyAnimationController
