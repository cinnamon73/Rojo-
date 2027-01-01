--!strict
--[[
	BoostService — the potions that are running, and what they and the gamepasses are worth.

	How long each has left is in the profile, under Shop.Boosts, in seconds. It only counts
	down where it helps you (ShopConfig.BoostRuns) and never while you are away. Clients read
	it from a "Boost_<Id>" attribute on the Player.

	Every coin from a fight comes through Earn, so nothing else has to know what doubles them.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RunPhase = require(ReplicatedStorage:WaitForChild("Modules").RunPhase)

local ShopConfig = require(ReplicatedStorage:WaitForChild("Config").ShopConfig)
local WaveConfig = require(ReplicatedStorage:WaitForChild("Config").WaveConfig)
local Logger = require(ReplicatedStorage:WaitForChild("Modules").Logger)

local DataService = require(script.Parent.DataService)
local PassService = require(script.Parent.PassService)
local QuestService = require(script.Parent.QuestService)

local log = Logger.new("BoostService")

local BoostService = {}

local change: { [Player]: number } = {} -- parts of a coin still owed

function BoostService.Has(player: Player, id: string): boolean
	local left = player:GetAttribute("Boost_" .. id)
	return type(left) == "number" and left > 0
end

local function show(player: Player, id: string, left: number)
	player:SetAttribute("Boost_" .. id, if left > 0 then math.ceil(left) else nil)
end

--[[ Adds time. False if there is no room for any more of it. ]]
function BoostService.Add(player: Player, id: string, seconds: number): boolean
	local profile = DataService.Get(player)
	if not profile then
		return false
	end
	local boosts = profile.Shop.Boosts
	local left = boosts[id] or 0
	if left + seconds > ShopConfig.MostBoost then
		return false
	end
	boosts[id] = left + seconds
	show(player, id, boosts[id])
	return true
end

--[[ How many times over they are paid. Added up, not multiplied. ]]
function BoostService.CoinTimes(player: Player): number
	return 1
		+ (if BoostService.Has(player, "Coins") then ShopConfig.CoinBoost else 0)
		+ (if PassService.Has(player, "DoubleCoins") then ShopConfig.PassCoins else 0)
		+ (if PassService.Has(player, "VIP") then ShopConfig.VipCoins else 0)
end

--[[ Pays for something done in a fight. ReplicationService is up to whoever calls. ]]
function BoostService.Earn(player: Player, amount: number)
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	local owed = (change[player] or 0) + amount * WaveConfig.Difficulty.Coins * BoostService.CoinTimes(player)
	local whole = math.floor(owed)
	change[player] = owed - whole
	profile.Currency.Coins += whole
	profile.Stats.CoinsEarned += whole
	QuestService.Count(player, "Coins", whole)
end

local started = false

--[[ After WaveService, which makes RunState. ]]
function BoostService.Start()
	if started then
		return
	end
	started = true
	local function load(player: Player, profile: any)
		for id, left in pairs(profile.Shop.Boosts) do
			show(player, id, left)
		end
	end
	DataService.ProfileLoaded:Connect(load)
	for _, player in ipairs(Players:GetPlayers()) do
		local profile = DataService.Get(player)
		if profile then
			load(player, profile)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		change[player] = nil
	end)
	task.spawn(function()
		while true do
			local dt = task.wait(1)
			for _, player in ipairs(Players:GetPlayers()) do
				local phase = RunPhase.Of(player)
				local now = if phase == "Wave" then "Run" elseif phase == "Lobby" then "Lobby" else ""
				local profile = DataService.Get(player)
				for id, left in pairs(if profile then profile.Shop.Boosts else {}) do
					if ShopConfig.BoostRuns[id] == now then
						left -= dt
						profile.Shop.Boosts[id] = if left > 0 then left else nil
						show(player, id, left)
					end
				end
			end
		end
	end)
	log:Info("started")
end

return BoostService
