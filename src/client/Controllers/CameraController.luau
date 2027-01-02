--!strict
--[[
	CameraController — first person.

	Locks the mouse to the crosshair, smooths out stairs and landings, turns the
	character to face where you are looking, and owns field of view and recoil. Everything that wants to move
	the camera goes through here, so two systems never fight over it.

	The camera stays on Roblox's own Classic/Custom type throughout: it is only
	nudged after the stock camera has run, so it keeps doing the rest.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

local DownController = require(script.Parent.DownController)

local CameraController = {}

local BASE_FOV = 80
local AIM_FOV = 50
local RUSH_FOV = 24
local SPEED_FOV = 16 -- extra at full grapple speed
-- The camera may trail the body up or down by this much, and no more.
local MAX_TRAIL = 0.9
-- How far the view sinks while down.
local DOWN_DROP = 2.6

local aiming = false
local kickLeft = 0 -- degrees of recoil still to apply
local kickReturn = 0 -- degrees to give back afterwards
local fov = BASE_FOV
local height: number? = nil -- smoothed height of the body
local sunk = 0 -- 0 standing, 1 down

local rush = 0 -- 0 to 1: wider still, for a dive
local shaking = 0 -- degrees, dying away
local shaken = CFrame.identity -- what the last frame added, to take off again

local leaning, leanTo = 0, 0 -- degrees the head is over to the left, and is going to be

local punch = 0 -- degrees the view is widened, or narrowed, by a blow
local dip, dipTo = 0, 0 -- studs the view has sunk under one, and still has to

local free = false -- a window is open and wants the mouse

-- While something else says where the view is: see Watch.
local view: ((number) -> (CFrame, number))? = nil
local before: Vector3? = nil -- the way you were looking when it began

local align: AlignOrientation? = nil

function CameraController.SetAiming(on: boolean)
	aiming = on
end

--[[ Lets go of the mouse for a window with things to click, and takes it back. Guns do
     not fire meanwhile. The window needs a button with Modal on as well. ]]
function CameraController.SetFree(on: boolean)
	free = on
end

function CameraController.IsFree(): boolean
	return free
end

function CameraController.IsAiming(): boolean
	return aiming
end

--[[ Recoil, in degrees. Most of it settles back by itself. ]]
function CameraController.Kick(degrees: number)
	kickLeft += degrees
	kickReturn += degrees * 0.7
end

--[[ Opens the view as if you were going very fast: 0 is not at all, 1 the most. ]]
function CameraController.Rush(strength: number)
	rush = math.clamp(strength, 0, 1)
end

--[[ Shakes the view by up to this many degrees, for about a second. ]]
function CameraController.Shake(degrees: number)
	shaking = math.max(shaking, degrees)
end

--[[ A blow to the view: narrower when it is less than nought, and back within a moment. ]]
function CameraController.Punch(degrees: number)
	punch = if degrees < 0 then math.min(punch, degrees) else math.max(punch, degrees)
end

--[[ Your knees give under you by this many studs, and you get up again. ]]
function CameraController.Dip(studs: number)
	dipTo = math.max(dipTo, studs)
end

--[[ Your head goes over with a heavy swing: degrees, to the left if more than 0. ]]
function CameraController.Lean(degrees: number)
	leanTo = math.clamp(leanTo + degrees, -6, 6)
end

--[[ Turns you to look this way at once. The stock camera carries on from there. ]]
function CameraController.Face(way: Vector3)
	local camera = Workspace.CurrentCamera
	if camera and way.Magnitude > 0.01 then
		local at = camera.CFrame.Position
		kickLeft, kickReturn, shaken = 0, 0, CFrame.identity
		camera.CFrame = CFrame.lookAt(at, at + way)
	end
end

--[[ Takes the view out of your eyes: `where` is asked every frame, with the seconds since
     the last, for a place and a field of view. Nil gives it back, looking the way you were.
     The camera is still Roblox's own, and is put there after it has run. ]]
function CameraController.Watch(where: ((number) -> (CFrame, number))?)
	local camera = Workspace.CurrentCamera
	if where and not view and camera then
		before = camera.CFrame.LookVector
	elseif not where and view then
		height, sunk, dip, dipTo, leaning, leanTo, shaking, rush = nil, 0, 0, 0, 0, 0, 0, 0
		if before then
			CameraController.Face(before)
		end
		before = nil
	end
	view = where
end

local function setupCharacter(character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not root or not humanoid then
		return
	end

	humanoid.AutoRotate = false

	local attachment = Instance.new("Attachment")
	attachment.Name = "FaceAttachment"
	attachment.Parent = root

	local constraint = Instance.new("AlignOrientation")
	constraint.Name = "FaceCamera"
	constraint.Mode = Enum.OrientationAlignmentMode.OneAttachment
	constraint.Attachment0 = attachment
	constraint.RigidityEnabled = true
	constraint.CFrame = root.CFrame.Rotation
	constraint.Parent = root
	align = constraint
end

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end

	if UserInputService.MouseEnabled then
		UserInputService.MouseBehavior = if free then Enum.MouseBehavior.Default else Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = free
	end

	if view then
		local at, wide = view(dt)
		fov += (wide - fov) * (1 - math.exp(-5 * dt))
		camera.FieldOfView = fov
		camera.CFrame = at
		camera.Focus = at * CFrame.new(0, 0, -8)
		shaken = CFrame.identity
		return
	end

	-- The shake comes off before the next one goes on, so it never turns you.
	camera.CFrame *= shaken:Inverse()
	shaken = CFrame.identity
	if shaking > 0.02 then
		shaking *= math.exp(-4.5 * dt)
		local now = os.clock() * 31
		shaken = CFrame.Angles(math.rad(shaking * math.noise(now, 1)), math.rad(shaking * math.noise(now, 7)), math.rad(shaking * 0.7 * math.noise(now, 13)))
	end

	leaning += (leanTo - leaning) * (1 - math.exp(-20 * dt))
	leanTo *= math.exp(-8 * dt)
	shaken *= CFrame.Angles(0, 0, math.rad(leaning))

	-- Recoil climbs fast and settles slowly. The stock camera reads its angle
	-- back from the camera each frame, so a nudge here carries forward.
	local up = math.min(kickLeft, kickLeft * 28 * dt + 0.02)
	kickLeft -= up
	local down = if kickLeft < 0.05 then math.min(kickReturn, kickReturn * 7 * dt) else 0
	kickReturn -= down
	if up ~= down then
		camera.CFrame *= CFrame.Angles(math.rad(up - down), 0, 0)
	end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local speed = if root then root.AssemblyLinearVelocity.Magnitude else 0

	local target = if aiming then AIM_FOV else BASE_FOV + math.clamp((speed - 34) / 80, 0, 1) * SPEED_FOV + rush * RUSH_FOV
	fov += (target - fov) * (1 - math.exp(-(if aiming then 14 else 6) * dt))
	punch *= math.exp(-8 * dt)
	camera.FieldOfView = math.clamp(fov + punch, 30, 118)
	-- The same hand movement covers the same distance on screen when zoomed in.
	UserInputService.MouseDeltaSensitivity = math.clamp(fov / BASE_FOV, 0.2, 1)

	-- Kerbs, stairs and landings jolt the body; the view glides over them. Moved
	-- here rather than by CameraOffset, which would lag a frame and shimmer.
	if root then
		local y = root.Position.Y
		local h = height or y
		if math.abs(y - h) > 12 then
			h = y -- respawned
		end
		h += (y - h) * (1 - math.exp(-16 * dt))
		height = h
		dip += (dipTo - dip) * (1 - math.exp(-(if dipTo > dip then 30 else 7) * dt)) -- down at once, and up slowly
		dipTo = math.max(dipTo - 5 * dt, 0)
		sunk += ((if DownController.IsDown(character) then 1 else 0) - sunk) * (1 - math.exp(-9 * dt))
		camera.CFrame += Vector3.new(0, MAX_TRAIL * math.tanh((h - y) / MAX_TRAIL) - DOWN_DROP * sunk - dip, 0)
	end

	camera.CFrame *= shaken

	if align and align.Parent then
		local look = camera.CFrame.LookVector
		local level = Vector3.new(look.X, 0, look.Z)
		if level.Magnitude > 0.01 then
			align.CFrame = CFrame.lookAt(Vector3.zero, level)
		end
	end
end

function CameraController.Start()
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	if player.Character then
		task.spawn(setupCharacter, player.Character)
	end
	player.CharacterAdded:Connect(setupCharacter)
	RunService:BindToRenderStep("RNGA_Camera", Enum.RenderPriority.Camera.Value + 1, step)
end

return CameraController
