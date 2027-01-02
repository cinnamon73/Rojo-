--!strict
--[[
	QuestService — counts towards today's quests and this week's. QuestConfig says what they
	are; ShopService hands over the rewards.

	In the profile, under each set's Field (Quests, Weekly): Day (the day, or the week), Count
	(by quest id) and Taken (by quest id, and the set's BonusId for the prize for all of them).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local QuestConfig = require(Config.QuestConfig)
local ShopConfig = require(Config.ShopConfig)
local RunPhase = require(ReplicatedStorage:WaitForChild("Modules").RunPhase)

local DataService = require(script.Parent.DataService)
local ReplicationService = require(script.Parent.ReplicationService)

local QuestService = {}

local changed: { [Player]: boolean } = {}

local function isDone(saved: any, quest: QuestConfig.Quest): boolean
	return (saved.Count[quest.Id] or 0) >= quest.Goal
end

local function allDone(saved: any, set: QuestConfig.Set): boolean
	for _, quest in ipairs(QuestConfig.List(set, saved.Day)) do
		if not isDone(saved, quest) then
			return false
		end
	end
	return true
end

local function each(player: Player, what: string, work: (number, QuestConfig.Quest) -> number)
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	for _, id in ipairs(QuestConfig.Order) do
		local set = QuestConfig.Sets[id]
		local saved = profile[set.Field]
		if saved.Day ~= QuestConfig.Turn(set, os.time()) then
			continue
		end
		for _, quest in ipairs(QuestConfig.List(set, saved.Day)) do
			if quest.What == what and not isDone(saved, quest) then
				local before = saved.Count[quest.Id] or 0
				local after = math.min(work(before, quest), quest.Goal)
				if after ~= before then
					saved.Count[quest.Id] = after
					changed[player] = true
				end
			end
		end
	end
end

--[[ `what` is any of those listed in QuestConfig. ]]
function QuestService.Count(player: Player, what: string, amount: number)
	if amount > 0 then
		each(player, what, function(before)
			return before + amount
		end)
	end
end

--[[ For those that want the most at one time, not the sum. ]]
function QuestService.Reach(player: Player, what: string, value: number)
	each(player, what, function(before)
		return math.max(before, value)
	end)
end

--[[ For what a team does together, so nobody has to race for the last hit. ]]
function QuestService.CountAll(what: string)
	for _, player in ipairs(RunPhase.Playing()) do
		QuestService.Count(player, what, 1)
	end
end

--[[ Starts a new day, or week, if it is one. Returns what was earned before but never taken,
     for the caller to hand over, and whether anything is new. ]]
function QuestService.Roll(profile: any): ({ ShopConfig.Reward }, boolean)
	local owed, new = {}, false
	for _, id in ipairs(QuestConfig.Order) do
		local set = QuestConfig.Sets[id]
		local saved = profile[set.Field]
		local turn = QuestConfig.Turn(set, os.time())
		if saved.Day == turn then
			continue
		end
		if saved.Day > 0 then
			for tier, quest in ipairs(QuestConfig.List(set, saved.Day)) do
				if isDone(saved, quest) and not saved.Taken[quest.Id] then
					table.insert(owed, set.Tiers[tier].Reward)
				end
			end
			if allDone(saved, set) and not saved.Taken[set.BonusId] then
				table.insert(owed, set.Bonus)
			end
		end
		profile[set.Field] = { Day = turn, Count = {}, Taken = {} }
		new = true
	end
	return owed, new
end

--[[ Marks a finished quest, or the prize for a whole set, as taken and says what it is worth.
     Nothing if it cannot be taken. ]]
function QuestService.Take(profile: any, questId: string): ShopConfig.Reward?
	for _, id in ipairs(QuestConfig.Order) do
		local set = QuestConfig.Sets[id]
		local saved = profile[set.Field]
		local reward: ShopConfig.Reward? = nil
		if questId == set.BonusId and allDone(saved, set) then
			reward = set.Bonus
		end
		for tier, quest in ipairs(QuestConfig.List(set, saved.Day)) do
			if quest.Id == questId and isDone(saved, quest) then
				reward = set.Tiers[tier].Reward
			end
		end
		if reward and not saved.Taken[questId] then
			saved.Taken[questId] = true
			return reward
		end
	end
	return nil
end

local started = false

function QuestService.Start()
	if started then
		return
	end
	started = true
	Players.PlayerRemoving:Connect(function(player)
		changed[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(2)
			local list = changed
			changed = {}
			for player in pairs(list) do
				ReplicationService.Push(player)
			end
		end
	end)
end

return QuestService
