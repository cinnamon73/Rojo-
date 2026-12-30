--!strict
--[[
	PassService — who owns which gamepass. The passes are in MonetizationConfig.

	Anything a pass unlocks asks PassService.Has on the server. Clients read the same answer
	from a "Pass_<Key>" attribute on the Player, which only decides what they are shown.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MonetizationConfig = require(ReplicatedStorage:WaitForChild("Config").MonetizationConfig)
local Logger = require(ReplicatedStorage:WaitForChild("Modules").Logger)

local DataService = require(script.Parent.DataService)
local StatsService = require(script.Parent.StatsService)

local log = Logger.new("PassService")

local PassService = {}

local TRIES = 4

function PassService.Has(player: Player, key: string): boolean
	return player:GetAttribute("Pass_" .. key) == true
end

--[[ One of the owners of the game. Clients read the Owner attribute. ]]
function PassService.IsOwner(player: Player): boolean
	if player:GetAttribute("Owner") == nil and table.find(MonetizationConfig.Owners, player.UserId) then
		player:SetAttribute("Owner", true)
	end
	return player:GetAttribute("Owner") == true
end

--[[ Puts what a pass cost with the Robux they have spent, once. This is also how one bought
     on the game's page gets counted. ]]
local function count(player: Player, key: string)
	if RunService:IsStudio() then
		return -- it would be marked as counted without having been
	end
	local profile = DataService.WaitFor(player, 60)
	if profile and not profile.Purchases.Counted[key] then
		profile.Purchases.Counted[key] = true
		StatsService.Spent(player, MonetizationConfig.Gamepasses[key].Price)
	end
end

local function check(player: Player, key: string, pass: MonetizationConfig.Gamepass)
	if table.find(MonetizationConfig.Gifted, player.UserId) then
		player:SetAttribute("Pass_" .. key, true)
		return
	elseif table.find(MonetizationConfig.Withheld, player.UserId) or not MonetizationConfig.IsConfigured(pass) then
		return
	end
	for try = 1, TRIES do
		local ok, owns = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.Id)
		end)
		if ok then
			-- Never false: they may have bought it while this was being asked.
			if owns then
				player:SetAttribute("Pass_" .. key, true)
				count(player, key)
			end
			return
		end
		task.wait(2 ^ try)
		if not player.Parent then
			return
		end
	end
	log:Warn("could not find out whether %s owns %s", player.Name, key)
end

local function checkAll(player: Player)
	PassService.IsOwner(player)
	for key, pass in pairs(MonetizationConfig.Gamepasses) do
		task.spawn(check, player, key, pass)
	end
end

local started = false

function PassService.Start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(checkAll)
	for _, player in ipairs(Players:GetPlayers()) do
		checkAll(player)
	end
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, id, bought)
		local key = MonetizationConfig.GetGamepassById(id)
		if bought and key then
			player:SetAttribute("Pass_" .. key, true)
			log:Info("%s bought %s", player.Name, key)
			count(player, key)
		end
	end)
	if RunService:IsStudio() then
		-- For testing: "none" takes every pass off everyone, and makes nobody an owner. "all" gives them all. Not kept.
		local runState = ReplicatedStorage:WaitForChild("RunState")
		runState:GetAttributeChangedSignal("PassAsk"):Connect(function()
			for _, player in ipairs(Players:GetPlayers()) do
				player:SetAttribute("Owner", runState:GetAttribute("PassAsk") == "all")
				for key in pairs(MonetizationConfig.Gamepasses) do
					player:SetAttribute("Pass_" .. key, if runState:GetAttribute("PassAsk") == "all" then true else nil)
				end
			end
		end)
	end
	log:Info("started")
end

return PassService
