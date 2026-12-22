--!strict
--[[
	SprintController — hold Shift to run.

	Multiplies whatever WalkSpeed the server gave this class, so a fast class
	stays faster than a slow one. If the server changes the speed mid-sprint,
	the new value becomes the base and the sprint is applied on top.

	Sets a local `Sprinting` attribute on the Humanoid, which StanceController
	reads to swap the weapon walk for the avatar's own run.

	Shift is also Roblox's camera-lock key. Scripts may not turn that off, so
	StarterPlayer.EnableMouseLockOption is set to false in the place itself.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage:WaitForChild("Config").GameConfig)

local localPlayer = Players.LocalPlayer
local SprintController = {}

local function wantsSprint(): boolean
	-- Polled rather than event-driven, so a key released while the window or a
	-- chat box had focus can never leave the sprint stuck on.
	if UserInputService:GetFocusedTextBox() then
		return false
	end
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
end

local started = false

function SprintController.Start()
	if started then
		return
	end
	started = true

	local current: Humanoid? = nil
	local base = GameConfig.Combat.BaseWalkSpeed
	local applied: number? = nil -- the sprint speed we wrote, or nil when walking

	RunService.Heartbeat:Connect(function()
		local character = localPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			current = nil
			return
		end
		if humanoid ~= current then
			current = humanoid
			applied = nil
		end

		-- Anything other than our own value came from the server: new base.
		if applied == nil or math.abs(humanoid.WalkSpeed - applied) > 0.01 then
			base = humanoid.WalkSpeed
			applied = nil
		end

		local sprinting = base > 0 and humanoid.Health > 0 and wantsSprint()
		if sprinting and applied == nil then
			local speed = math.max(base, math.min(base * GameConfig.Movement.SprintMultiplier, GameConfig.Combat.MaxWalkSpeed))
			humanoid.WalkSpeed = speed
			applied = humanoid.WalkSpeed
			humanoid:SetAttribute("Sprinting", true)
		elseif not sprinting and humanoid:GetAttribute("Sprinting") then
			if applied ~= nil then
				humanoid.WalkSpeed = base
				applied = nil
			end
			humanoid:SetAttribute("Sprinting", false)
		end
	end)
end

return SprintController
