--!strict
--[[
	StatsConfig — what is counted, and the global leaderboards.

	Adding a board: an entry in Boards. It ranks players by one saved number,
	which has to be a whole one that never goes down.
]]

export type Board = {
	Id: string,
	Title: string,
	Stat: string, -- field of the profile's Stats
	Store: string, -- never rename one that is live, or everyone's score is gone
}

local StatsConfig = {}

StatsConfig.Boards = {
	{ Id = "Wave", Title = "HIGHEST WAVE", Stat = "BestWave", Store = "Top_BestWave_v1" },
	{ Id = "Kills", Title = "MOST KILLS", Stat = "EnemiesKilled", Store = "Top_Kills_v1" },
} :: { Board }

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
	{ Stat = "BossesDefeated", Name = "Goblin Kings beaten" },
	{ Stat = "BestRunKills", Name = "Most kills in one run" },
	{ Stat = "Revives", Name = "Friends picked up" },
	{ Stat = "RunsPlayed", Name = "Runs played" },
}

--[[
	The board in the plaza: where the middle of its foot is, and what it faces.
	Found by searching for a clear view from the spawn, 40 studs off the road.
]]
StatsConfig.BoardFoot = Vector3.new(24.6, 0.5, 342.8)
StatsConfig.BoardLooksAt = Vector3.new(0, 0.5, 360)
StatsConfig.BoardSize = Vector3.new(13, 8, 0.5)

return StatsConfig
