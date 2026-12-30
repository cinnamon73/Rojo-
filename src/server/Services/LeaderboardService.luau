--!strict
--[[
	LeaderboardService — the best players there have ever been, on every server.

	Scores are sent when a run ends, when someone leaves and when the server
	closes. The lists are read back every couple of minutes and shared as JSON, one
	StringValue per board, in ReplicatedStorage.Leaderboards:
	  { { Id = user id, Name = display name, Score = number }, ... } best first

	Studio has lists of its own, so testing never puts anyone on the real ones.
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserService = game:GetService("UserService")

local StatsConfig = require(ReplicatedStorage:WaitForChild("Config").StatsConfig)
local Logger = require(ReplicatedStorage:WaitForChild("Modules").Logger)

local DataService = require(script.Parent.DataService)

local log = Logger.new("Leaderboards")

local LeaderboardService = {}

local CLOSE_SECONDS = 10

local stores: { [string]: OrderedDataStore } = {}
local lists: { [string]: StringValue } = {}
local names: { [number]: string } = {}
-- What each player's score was when last sent, so nothing is sent twice.
local sent: { [number]: { [string]: number } } = {}
local sending = 0
local refreshAt = 0
local warned = false

--[[ Leaderboards are a nicety. When they fail the game carries on. ]]
local function try<T>(what: string, attempt: () -> T): T?
	local ok, result = pcall(attempt)
	if ok then
		return result
	end
	if not warned then
		warned = true
		log:Warn("could not %s: %s", what, tostring(result))
	end
	return nil
end

local function submit(player: Player, profile: any)
	local userId = player.UserId
	if userId <= 0 then
		return -- the made-up players of a Studio test server
	end
	local before = sent[userId] or {}
	sent[userId] = before
	for _, board in ipairs(StatsConfig.Boards) do
		local store = stores[board.Id]
		local score = math.floor(profile.Stats[board.Stat] or 0)
		if store and score > 0 and before[board.Id] ~= score then
			sending += 1
			task.spawn(function()
				local done = try("send a score", function()
					store:SetAsync(tostring(userId), score)
					return true
				end)
				if done then
					before[board.Id] = score
				end
				sending -= 1
			end)
		end
	end
end

local function submitAll()
	for _, player in ipairs(Players:GetPlayers()) do
		local profile = DataService.Get(player)
		if profile then
			submit(player, profile)
		end
	end
end

local function learnNames(ids: { number })
	local unknown = {}
	for _, id in ipairs(ids) do
		if not names[id] then
			table.insert(unknown, id)
		end
	end
	if #unknown == 0 then
		return
	end
	local infos = try("look up names", function()
		return UserService:GetUserInfosByUserIdsAsync(unknown)
	end)
	for _, info in ipairs(infos or {}) do
		names[info.Id] = info.DisplayName
	end
end

local function refresh()
	for _, board in ipairs(StatsConfig.Boards) do
		local store = stores[board.Id]
		local page = store and try("read a leaderboard", function()
			return store:GetSortedAsync(false, StatsConfig.Listed):GetCurrentPage()
		end)
		if page then
			local ids = {}
			for _, entry in ipairs(page) do
				table.insert(ids, tonumber(entry.key) :: number)
			end
			learnNames(ids)
			local list = {}
			for place, entry in ipairs(page) do
				local id = ids[place]
				table.insert(list, { Id = id, Name = names[id] or "Player", Score = entry.value })
			end
			lists[board.Id].Value = HttpService:JSONEncode(list)
		end
	end
end

--[[ One player's scores, now, for something they should see on the boards soon. ]]
function LeaderboardService.Send(player: Player)
	local profile = DataService.Get(player)
	if profile then
		submit(player, profile)
		refreshAt = math.min(refreshAt, os.clock() + StatsConfig.RefreshAfterRun)
	end
end

--[[ A run is over: send everyone's scores, and read the lists again soon. ]]
function LeaderboardService.EndRun()
	submitAll()
	refreshAt = math.min(refreshAt, os.clock() + StatsConfig.RefreshAfterRun)
end

local started = false

function LeaderboardService.Start()
	if started then
		return
	end
	started = true

	local folder = Instance.new("Folder")
	folder.Name = "Leaderboards"
	for _, board in ipairs(StatsConfig.Boards) do
		local value = Instance.new("StringValue")
		value.Name = board.Id
		value.Value = "[]"
		value.Parent = folder
		lists[board.Id] = value

		local name = board.Store .. (if RunService:IsStudio() then "_Studio" else "")
		stores[board.Id] = try("open a leaderboard", function()
			return DataStoreService:GetOrderedDataStore(name)
		end) :: any
	end
	folder.Parent = ReplicatedStorage

	DataService.ProfileReleasing:Connect(function(player, profile)
		submit(player, profile)
		sent[player.UserId] = nil
	end)
	game:BindToClose(function()
		submitAll()
		local deadline = os.clock() + CLOSE_SECONDS
		while sending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
	task.spawn(function()
		while true do
			if os.clock() >= refreshAt then
				refreshAt = os.clock() + StatsConfig.RefreshSeconds
				refresh()
			end
			task.wait(1)
		end
	end)
	log:Info("started (%d boards)", #StatsConfig.Boards)
end

return LeaderboardService
