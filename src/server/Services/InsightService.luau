--!strict
--[[
	InsightService — how far players get, sent to Roblox's own analytics.

	Read it on the Creator Dashboard, under Analytics:
	  Onboarding funnel   of everyone's first visits, how many joined, began a run,
	                      and reached waves 2, 5 and 10
	  RunEnded            the wave a run ended on, by class
	  LeftOnWave          the wave someone quit on, by class: where people lose interest

	Nothing is sent from Studio, and nothing here can stop a run: a failed call is
	dropped.
]]

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RunPhase = require(ReplicatedStorage:WaitForChild("Modules").RunPhase)
local RunService = game:GetService("RunService")

local LoadoutService = require(script.Parent.LoadoutService)

local InsightService = {}

-- Never renumber these: old visits would be counted under the wrong name.
local JOINED = 1
local WAVES: { [number]: { Step: number, Name: string } } = {
	[1] = { Step = 2, Name = "Began a run" },
	[2] = { Step = 3, Name = "Reached wave 2" },
	[5] = { Step = 4, Name = "Reached wave 5" },
	[10] = { Step = 5, Name = "Reached wave 10" },
}

local current = 0 -- the wave being fought, or 0 between runs
local classes: { [Player]: string } = {} -- as of this wave: LoadoutService may forget first
local reached: { [Player]: number } = {} -- the last step sent for each player

local function send(call: () -> ())
	if not RunService:IsStudio() then
		task.spawn(pcall, call)
	end
end

local function step(player: Player, number: number, name: string)
	if (reached[player] or 0) < number then
		reached[player] = number
		send(function()
			AnalyticsService:LogOnboardingFunnelStepEvent(player, number, name)
		end)
	end
end

local function note(player: Player, event: string, wave: number)
	local class = classes[player] or "None"
	send(function()
		AnalyticsService:LogCustomEvent(player, event, wave, {
			[Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = "Class - " .. class,
		})
	end)
end

--[[ A wave has begun, or 0 for back in the lobby. ]]
function InsightService.SetWave(wave: number)
	current = wave
	for _, player in ipairs(Players:GetPlayers()) do
		classes[player] = LoadoutService.GetClass(player) or "None"
	end
	local milestone = WAVES[wave]
	if milestone then
		for _, player in ipairs(RunPhase.Playing()) do
			step(player, milestone.Step, milestone.Name)
		end
	end
end

--[[ The castle fell. ]]
function InsightService.EndRun()
	for _, player in ipairs(RunPhase.Playing()) do
		note(player, "RunEnded", current)
	end
	current = 0
end

local started = false

--[[ Before anything that forgets a player when they leave. ]]
function InsightService.Start()
	if started then
		return
	end
	started = true

	local function joined(player: Player)
		step(player, JOINED, "Joined")
	end
	Players.PlayerAdded:Connect(joined)
	for _, player in ipairs(Players:GetPlayers()) do
		joined(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		if current > 0 and not player:GetAttribute("Waiting") then
			note(player, "LeftOnWave", current)
		end
		reached[player] = nil
		classes[player] = nil
	end)
end

return InsightService
