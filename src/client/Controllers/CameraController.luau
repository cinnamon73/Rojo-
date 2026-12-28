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

local free = false -- a window is open and wants the mouse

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

	local target = if aiming then AIM_FOV else BASE_FOV + math.clamp((speed - 34) / 80, 0, 1) * SPEED_FOV
	fov += (target - fov) * (1 - math.exp(-(if aiming then 14 else 6) * dt))
	camera.FieldOfView = fov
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
		sunk += ((if DownController.IsDown(character) then 1 else 0) - sunk) * (1 - math.exp(-9 * dt))
		camera.CFrame += Vector3.new(0, MAX_TRAIL * math.tanh((h - y) / MAX_TRAIL) - DOWN_DROP * sunk, 0)
	end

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
