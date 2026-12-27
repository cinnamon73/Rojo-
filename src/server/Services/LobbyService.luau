--!strict
--[[
	LobbyService — holds a run back until people want it.

	While RunState's Phase is "Lobby":
	  Here, Ready    how many players there are, and how many are in the circle
	  PhaseEndsAt    when it starts, in server time, or 0 while nobody is in it
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LobbyConfig = require(ReplicatedStorage:WaitForChild("Config").LobbyConfig)

local LoadoutService = require(script.Parent.LoadoutService)

local LobbyService = {}

local function count(): (number, number)
	local here, ready = 0, 0
	for _, player in ipairs(Players:GetPlayers()) do
		here += 1
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and LobbyConfig.InCircle(root.Position) then
			ready += 1
		end
	end
	return here, ready
end

--[[ Returns once it is time to start, or false if everyone has left. ]]
function LobbyService.Wait(set: (string, any) -> ()): boolean
	LoadoutService.OpenClasses()
	set("PhaseEndsAt", 0)
	set("Phase", "Lobby")
	local startsAt: number? = nil
	while true do
		local here, ready = count()
		if here == 0 then
			return false
		end
		local now = os.clock()
		if ready == 0 then
			startsAt = nil
			set("PhaseEndsAt", 0)
		else
			local soonest = now + (if ready == here then LobbyConfig.AllReady else LobbyConfig.LastCall)
			if not startsAt or soonest < startsAt then
				startsAt = soonest
				set("PhaseEndsAt", Workspace:GetServerTimeNow() + soonest - now)
			end
		end
		set("Here", here)
		set("Ready", ready)
		if startsAt and now >= startsAt then
			LoadoutService.CloseClasses()
			return true
		end
		task.wait(0.1)
	end
end

return LobbyService
