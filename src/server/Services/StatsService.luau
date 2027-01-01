--!strict
--[[
	StatsService — counts what players do, for this run and for good.

	This run's numbers are attributes on the Player, so every client can show
	everybody's: RunKills, RunBosses, RunRevives, and RunBest when the run beat
	that player's highest wave. The lasting ones are in the profile's Stats.

	In Studio, NoRecord on RunState keeps test runs out of the best waves.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RunPhase = require(ReplicatedStorage:WaitForChild("Modules").RunPhase)

local StatsConfig = require(ReplicatedStorage:WaitForChild("Config").StatsConfig)
local WaveConfig = require(ReplicatedStorage:WaitForChild("Config").WaveConfig)

local DataService = require(script.Parent.DataService)
local LeaderboardService = require(script.Parent.LeaderboardService)
local ReplicationService = require(script.Parent.ReplicationService)

local StatsService = {}

type Tally = {
	Kills: number, Bosses: number, Revives: number,
	From: number?, -- the first wave they were here for
	OldBest: number,
	NewBest: boolean,
	Changed: boolean,
}

-- What each count adds to in the profile.
local LASTING = { Kills = "EnemiesKilled", Bosses = "BossesDefeated", Revives = "Revives" }

local tallies: { [Player]: Tally } = {}

local function tallyOf(player: Player): Tally
	local tally = tallies[player]
	if not tally then
		tally = { Kills = 0, Bosses = 0, Revives = 0, From = nil, OldBest = 0, NewBest = false, Changed = true }
		tallies[player] = tally
	end
	return tally
end

local function show(player: Player, tally: Tally)
	tally.Changed = false
	player:SetAttribute("RunKills", tally.Kills)
	player:SetAttribute("RunBosses", tally.Bosses)
	player:SetAttribute("RunRevives", tally.Revives)
	player:SetAttribute("RunBest", tally.NewBest)
end

--[[ `what` is "Kills", "Bosses" or "Revives". ]]
function StatsService.Count(player: Player, what: string)
	local tally = tallyOf(player) :: any
	tally[what] += 1
	tally.Changed = true

	local profile = DataService.Get(player)
	if profile then
		local stats = profile.Stats
		stats[LASTING[what]] = (stats[LASTING[what]] or 0) + 1
		stats.BestRunKills = math.max(stats.BestRunKills or 0, tally.Kills)
	end
end

function StatsService.StartRun()
	table.clear(tallies)
	for _, player in ipairs(Players:GetPlayers()) do
		show(player, tallyOf(player))
	end
end

--[[ A wave has begun. ]]
function StatsService.SetWave(wave: number)
	for _, player in ipairs(RunPhase.Playing()) do
		local profile = DataService.Get(player)
		if not profile then
			continue -- still loading; the next wave will find them
		end
		local tally, stats = tallyOf(player), profile.Stats
		if not tally.From then
			tally.From = wave
			tally.OldBest = stats.BestWave or 0
			stats.RunsPlayed = (stats.RunsPlayed or 0) + 1
		end
		if tally.From :: number > StatsConfig.JoinedByWave then
			continue
		end
		local runState = (ReplicatedStorage :: any).RunState
		if RunService:IsStudio() and runState:GetAttribute("NoRecord") then
			stats.BestOn = {}
			continue
		end
		local id = runState:GetAttribute("Difficulty")
		stats.BestOn[id] = math.max(stats.BestOn[id] or 0, wave)
		if WaveConfig.Difficulty.Ranked and wave > (stats.BestWave or 0) then
			stats.BestWave = wave
			tally.NewBest = true
			tally.Changed = true
		end
	end
end

--[[ The castle fell: everyone's numbers go out at once, for the results. ]]
--[[ Real Robux, for the donators' stand. Buying in Studio is free, so it counts for nothing. ]]
function StatsService.Spent(player: Player, robux: number)
	local profile = DataService.Get(player)
	if not profile or RunService:IsStudio() or robux <= 0 then
		return
	end
	profile.Stats.RobuxSpent = (profile.Stats.RobuxSpent or 0) + math.floor(robux)
	LeaderboardService.Send(player)
end

function StatsService.EndRun()
	for _, player in ipairs(Players:GetPlayers()) do
		show(player, tallyOf(player))
		ReplicationService.Push(player)
	end
end

local started = false

function StatsService.Start()
	if started then
		return
	end
	started = true

	Players.PlayerRemoving:Connect(function(player)
		tallies[player] = nil
	end)
	-- Kills come dozens a second, so once a second is plenty.
	task.spawn(function()
		while true do
			task.wait(1)
			for player, tally in pairs(tallies) do
				if tally.Changed then
					show(player, tally)
				end
			end
		end
	end)
end

return StatsService
