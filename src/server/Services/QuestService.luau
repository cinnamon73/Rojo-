--!strict
--[[
	QuestService — counts towards today's quests. QuestConfig says what they are; ShopService
	hands over the rewards.

	In the profile, under Quests: Day, Count (by quest id) and Taken (by quest id, and
	QuestConfig.BonusId for the prize for all three).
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

function QuestService.IsDone(profile: any, quest: QuestConfig.Quest): boolean
	return (profile.Quests.Count[quest.Id] or 0) >= quest.Goal
end

function QuestService.AllDone(profile: any): boolean
	for _, quest in ipairs(QuestConfig.List(profile.Quests.Day)) do
		if not QuestService.IsDone(profile, quest) then
			return false
		end
	end
	return true
end

--[[ `what` is any of those listed in QuestConfig. ]]
function QuestService.Count(player: Player, what: string, amount: number)
	local profile = DataService.Get(player)
	local day = ShopConfig.Day(os.time())
	if not profile or profile.Quests.Day ~= day or amount <= 0 then
		return
	end
	for _, quest in ipairs(QuestConfig.List(day)) do
		if quest.What == what and not QuestService.IsDone(profile, quest) then
			profile.Quests.Count[quest.Id] = math.min((profile.Quests.Count[quest.Id] or 0) + amount, quest.Goal)
			changed[player] = true
		end
	end
end

--[[ For what a team does together, so nobody has to race for the last hit. ]]
function QuestService.CountAll(what: string)
	for _, player in ipairs(RunPhase.Playing()) do
		QuestService.Count(player, what, 1)
	end
end

--[[ Starts a new day if it is one. Returns what was earned the day before but never taken,
     for the caller to hand over. ]]
function QuestService.Roll(profile: any): { ShopConfig.Reward }
	local owed = {}
	local saved = profile.Quests
	local day = ShopConfig.Day(os.time())
	if saved.Day == day then
		return owed
	end
	if saved.Day > 0 then
		for tier, quest in ipairs(QuestConfig.List(saved.Day)) do
			if QuestService.IsDone(profile, quest) and not saved.Taken[quest.Id] then
				table.insert(owed, QuestConfig.Tiers[tier].Reward)
			end
		end
		if QuestService.AllDone(profile) and not saved.Taken[QuestConfig.BonusId] then
			table.insert(owed, QuestConfig.Bonus)
		end
	end
	profile.Quests = { Day = day, Count = {}, Taken = {} }
	return owed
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
