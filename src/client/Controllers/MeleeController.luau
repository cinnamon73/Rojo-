--!strict
--[[
	MeleeController — the Zealot's axe, on your own screen.

	GunController pulls the trigger and keeps the time; this is what a swing does. They go
	in turn: a cleave through everything in front, then a slam that lands like a blast. If
	an enemy is near where you aim, the swing leaps at it, off the ground if it must. The
	blow falls a moment after the click, where you are by then, and is sent like a shot.
	MeleeService decides what it was worth. At full heat a cleave also throws a wave and a
	slam sets the ground off: AblazeFX draws them, here at once and for everyone else when
	they hear of it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local ClassConfig = require(Config.ClassConfig)
local ElementConfig = require(Config.ElementConfig)
local GunConfig = require(Config.GunConfig)
local Modules = ReplicatedStorage:WaitForChild("Modules")
local AblazeFX = require(Modules.AblazeFX)
local SunPath = require(Modules.SunPath)
local VFX = require(Modules.VFX)

local CameraController = require(script.Parent.CameraController)
local DownController = require(script.Parent.DownController)
local HordeController = require(script.Parent.HordeController)
local MovementController = require(script.Parent.MovementController)
local ViewModelController = require(script.Parent.ViewModelController)

local player = Players.LocalPlayer

local MeleeController = {}

-- How near the crosshair an enemy has to be for a swing to leap at it, in degrees.
local AIM = 16
-- A leap ends this much of the axe's reach short of whoever it is at.
local STOP = 0.45

local slammed = true -- was the last one a slam?
local backhand = true -- and did the last cleave come from the left?
-- How long the axe stays stuck in whoever it hit.
local BITE, SLAM_BITE = 0.05, 0.07
local swungAt = 0

function MeleeController.Ablaze(): boolean
	return player:GetAttribute("Ablaze") == true
end

--[[ How far a swing carries right now. ]]
local function reachOf(shot: any, stats: any): number
	return shot.Range * stats.Reach * (if MeleeController.Ablaze() then ClassConfig.Heat.Reach else 1)
end

local function flat(v: Vector3): Vector3
	local level = Vector3.new(v.X, 0, v.Z)
	return if level.Magnitude > 0.01 then level.Unit else Vector3.zAxis
end

--[[
	One swing. `walls` is what stops a leap and a slam. `land` is called with the blow:
	who it hit, where a slam came down or which way a cleave went, and whether it was a slam.
]]
function MeleeController.Swing(slot: number, gun: GunConfig.Gun, shot: any, stats: any, element: string?, walls: RaycastParams, land: ({ any }, { Vector3 }, boolean) -> ())
	local melee = gun.Melee :: GunConfig.Melee
	local camera = Workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not camera or not root or MovementController.IsCarried() then
		return
	end
	local now = os.clock()
	local slam = not slammed and now - swungAt < ClassConfig.Heat.Combo
	slammed, swungAt = slam, now

	local eye = camera.CFrame.Position
	local reach = reachOf(shot, stats)
	local target = HordeController.Near(eye, camera.CFrame.LookVector, math.max(melee.Lunge, reach), AIM, 1)[1]
	if target and Workspace:Raycast(eye, target - eye, walls) then
		target = nil
	end
	if target then
		MovementController.Lunge(target, reach * STOP, melee.Strike)
	end
	if not slam then
		backhand = not backhand
	end
	local across = backhand
	ViewModelController.Fire(slot, shot.Interval, if slam then "Slam" elseif across then "Backhand" else "Cleave")
	VFX.Sound("Swing", camera, { if slam then 1.6 else 2.1, 0.7 })
	-- Roblox's own animations swing the arm, and everyone else sees that.
	local tool = (character :: Model):FindFirstChildOfClass("Tool")
	if tool then
		local anim = Instance.new("StringValue")
		anim.Name, anim.Value = "toolanim", if slam then "Lunge" else "Slash"
		anim.Parent = tool
	end

	task.delay(melee.Strike, function()
		local body = player.Character
		local humanoid = body and body:FindFirstChildOfClass("Humanoid")
		if body ~= character or not root.Parent or not humanoid or humanoid.Health <= 0 or DownController.IsDown(body) then
			return
		end
		local from, look = camera.CFrame.Position, camera.CFrame.LookVector
		local color = GunConfig.ColorOf(gun.Id, element or (if MeleeController.Ablaze() then "Fire" else nil))
		reach = reachOf(shot, stats)
		if slam then
			-- On whoever it leapt at, or the ground ahead.
			local at = target
			if not at or (at - root.Position).Magnitude > reach then
				local ahead = from + look * reach * 0.6
				local wall = Workspace:Raycast(from, ahead - from, walls)
				ahead = if wall then wall.Position else ahead
				local ground = Workspace:Raycast(ahead + Vector3.new(0, 1, 0), Vector3.new(0, -14, 0), walls)
				at = if ground then ground.Position else ahead
			end
			VFX.Slash(CFrame.lookAt(from - Vector3.new(0, 1, 0), from - Vector3.new(0, 1, 0) + look) * CFrame.Angles(0, 0, math.rad(90)), reach * 0.55, 130, color)
			VFX.GroundRing((at :: Vector3) + Vector3.new(0, 0.2, 0), color, melee.SlamRadius * stats.Reach, 0.3)
			VFX.Sound("Slam", camera, { 1.1, 0.5 })
			CameraController.Kick(-1.6)
			CameraController.Shake(1.4)
			ViewModelController.Bite(slot, SLAM_BITE)
			if MeleeController.Ablaze() then
				AblazeFX.Erupt(at :: Vector3, melee.SlamRadius * stats.Reach)
				CameraController.Shake(0.9)
			end
			land({}, { at :: Vector3 }, true)
		else
			VFX.Slash(CFrame.lookAt(from - Vector3.new(0, 1.2, 0), from - Vector3.new(0, 1.2, 0) + look) * CFrame.Angles(0, 0, math.rad(if across then 192 else -12)), reach * 0.6, melee.Arc, color)
			local cut = HordeController.Within(root.Position, flat(look), reach, melee.Arc / 2)
			CameraController.Lean(if across then -2.6 else 2.6)
			if #cut > 0 then
				ViewModelController.Bite(slot, BITE)
				CameraController.Shake(0.5)
			end
			if MeleeController.Ablaze() then
				local wave = ClassConfig.Heat.Wave
				AblazeFX.Wave(root.Position, SunPath.Run(root.Position, look, wave.Range, SunPath.Solid()), wave.Wide * stats.Reach, wave.Speed)
				CameraController.Shake(0.7)
			end
			land(cut, { look }, false)
		end
	end)
end

--[[ Flames on everyone else who is ablaze, and on their axes. Our own is on our own screen. ]]
local function burn()
	for _, other in ipairs(Players:GetPlayers()) do
		local tool = other ~= player and other.Character and other.Character:FindFirstChildOfClass("Tool")
		local handle = tool and tool:FindFirstChild("Handle")
		local head = handle and handle:FindFirstChild("Muzzle")
		local root = other ~= player and other.Character and other.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local glow = root:FindFirstChild("AblazeGlow")
			if other:GetAttribute("Ablaze") == true then
				if not glow then
					AblazeFX.Aflame(root :: BasePart)
				end
			elseif glow then
				glow:Destroy()
			end
		end
		if head then
			local flames = head:FindFirstChild("Flames") :: ParticleEmitter?
			local ablaze = other:GetAttribute("Ablaze") == true
			if ablaze or flames then
				(flames or VFX.Flames(head, 1.1)).Enabled = ablaze
			end
		end
	end
end

local started = false

function MeleeController.Start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		while true do
			task.wait(0.3)
			burn()
		end
	end)
end

--[[ Someone has caught fire, and it may be you. ]]
function MeleeController.Ignite(payload: any)
	local at, radius = payload.Pos, tonumber(payload.Radius) or ClassConfig.Heat.Ignite.Radius
	if typeof(at) ~= "Vector3" then
		return
	end
	local own = payload.UserId == player.UserId
	if own then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		at = if root then root.Position else at
		CameraController.Kick(-2)
		CameraController.Shake(2.4)
	end
	AblazeFX.Ignite(at, radius, own)
end

--[[ How someone else's swing looks. Ablaze, `ends` is where a slam landed, or where a wave
     began and the way it went. ]]
function MeleeController.Seen(character: Model, slam: boolean, element: string?, ends: any)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		local gun = GunConfig.Get("SunAxe") :: GunConfig.Gun
		local kind = ElementConfig.Get(element)
		VFX.Slash(root.CFrame * CFrame.Angles(0, 0, math.rad(if slam then 90 else -12)), gun.Range * 0.6, if slam then 130 else 150, if kind then kind.Color else gun.Color)
		VFX.Sound("Swing", root, { if slam then 1.6 else 2.1, 0.7 })
		local first, second = ends and ends[1], ends and ends[2]
		if slam and first then
			AblazeFX.Erupt(first, (gun.Melee :: GunConfig.Melee).SlamRadius)
		elseif first and second then
			local wave = ClassConfig.Heat.Wave
			AblazeFX.Wave(first, SunPath.Run(first, second, wave.Range, SunPath.Solid()), wave.Wide, wave.Speed)
		end
	end
end

return MeleeController
