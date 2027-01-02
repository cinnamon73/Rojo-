--!strict
--[[
	StatsConfig — what is counted, and the global leaderboards.

	Adding a board: an entry in Boards. It ranks players by one saved number,
	which has to be a whole one that never goes down.
]]

local DifficultyConfig = require(script.Parent.DifficultyConfig)

export type Board = {
	Id: string,
	Title: string,
	Stat: string?, -- field of the profile's Stats
	Difficulty: string?, -- or the highest wave on this difficulty
	Group: string?, -- boards with the same one share a place, and you pick which to see
	Store: string, -- never rename one that is live, or everyone's score is gone
	Stand: boolean?, -- its best three stand on the island instead of it being on a board or on L
}

local StatsConfig = {}

StatsConfig.Boards = {
	{ Id = "Kills", Title = "MOST KILLS", Stat = "EnemiesKilled", Store = "Top_Kills_v1" },
	{ Id = "Donors", Title = "TOP DONATORS", Stat = "RobuxSpent", Store = "Top_Robux_v1", Stand = true },
} :: { Board }

-- One for each difficulty, all in one place. This is the one that counts: it is what shows first,
-- and its champion is the one who stands beside it.
StatsConfig.MainWave = "Nightmare"
StatsConfig.WaveTitle = "HIGHEST WAVE"
for at, id in ipairs(DifficultyConfig.Order) do
	table.insert(StatsConfig.Boards, at, {
		Id = id, Title = StatsConfig.WaveTitle, Difficulty = id, Group = "Wave", Store = "Top_Wave_" .. id .. "_v1",
	})
end

--[[ What someone's Stats are worth on a board. ]]
function StatsConfig.Score(board: Board, stats: any): number
	local value = if board.Difficulty then stats.BestOn and stats.BestOn[board.Difficulty] else stats[board.Stat :: string]
	return math.floor(tonumber(value) or 0)
end

StatsConfig.Listed = 100 -- how many places each board keeps track of
StatsConfig.Shown = 10 -- how many of them fit on screen
StatsConfig.RefreshSeconds = 120
-- Only this soon after a run, so scores just set turn up while people still look.
StatsConfig.RefreshAfterRun = 6

-- Joining a strong team on wave 20 is not reaching wave 20. Waves count for
-- anyone who was there when this one began, or sooner.
StatsConfig.JoinedByWave = 3

-- The rows of the stats page, in order.
StatsConfig.Page = {
	{ Stat = "BestWave", Name = "Highest wave" },
	{ Stat = "EnemiesKilled", Name = "Enemies killed" },
	{ Stat = "BossesDefeated", Name = "Bosses beaten" },
	{ Stat = "BestRunKills", Name = "Most kills in one run" },
	{ Stat = "Revives", Name = "Friends picked up" },
	{ Stat = "RunsPlayed", Name = "Runs played" },
}

return StatsConfig
