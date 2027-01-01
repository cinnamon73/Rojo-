--!strict
--[[
	LobbyService — keeps everyone on the island until they are ready, then sends them to
	the town. One who is not there in time stays behind, with a Waiting attribute, and can
	join from the dais whenever they like; see RunPhase.

	While RunState's Phase is "Lobby":
	  Here, Ready    how many players there are, and how many are on the dais
	  PhaseEndsAt    when it starts, in server time, or 0 while nobody is on it
	  Difficulty     the one with the most votes among those on the dais, and then the run's own
	A player's Vote is the one they want. It stays with them for the next run.
	A player's JoinsAt is when they join a run that is on, while they stand on the dais.

	One loop puts anyone who is in the wrong place where they should be: the island
	while it is open, the town while it is not. That covers spawning, joining late and
	coming back after a run. A player's Travelling attribute is on while they are being
	moved, and their screen is covered.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local DifficultyConfig = require(ReplicatedStorage:WaitForChild("Config").DifficultyConfig)
local LobbyConfig = require(ReplicatedStorage:WaitForChild("Config").LobbyConfig)
local WaveConfig = require(ReplicatedStorage:WaitForChild("Config").WaveConfig)
local Logger = require(ReplicatedStorage:WaitForChild("Modules").Logger)
local RunPhase = require(ReplicatedStorage:WaitForChild("Modules").RunPhase)

local ClassCourt = require(ServerScriptService:WaitForChild("ClassCourt"))
local LoadoutService = require(script.Parent.LoadoutService)
local NetGuard = require(script.Parent.NetGuard)

local log = Logger.new("LobbyService")

local LobbyService = {}

local STREAM_SECONDS = 6

local open = true
local island: Instance? = nil

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

--[[ Is the island where they should be now? ]]
local function stays(player: Player): boolean
	return open or player:GetAttribute("Waiting") == true
end

--[[ Where this player goes, so that nobody lands inside anybody. ]]
local function placeFor(player: Player, toIsland: boolean): CFrame
	local everyone = Players:GetPlayers()
	local index = (table.find(everyone, player) or 1) - 1
	if toIsland then
		local across = (index % 5 - 2) * 3.2
		return CFrame.new(LobbyConfig.Spawn + Vector3.new(across, 3.5, (index // 5) * 3))
	end
	local angle = 2 * math.pi * index / math.max(#everyone, 1)
	local out = if #everyone > 1 then LobbyConfig.ArrivalRing else 0
	return CFrame.new(LobbyConfig.Town + Vector3.new(math.cos(angle) * out, 3, math.sin(angle) * out))
end

local function travel(player: Player, toIsland: boolean)
	player:SetAttribute("Travelling", true)
	local ok, err = pcall(function()
		local place = placeFor(player, toIsland)
		local began = os.clock()
		player:RequestStreamAroundAsync(place.Position, STREAM_SECONDS)
		-- Not before their screen is covered.
		task.wait(math.max(LobbyConfig.Fade + 0.2 - (os.clock() - began), 0))
		local character, root = player.Character, rootOf(player)
		if character and root and stays(player) == toIsland then
			-- Held still until the ground is there on their side too.
			root.Anchored = true
			root.AssemblyLinearVelocity = Vector3.zero
			character:PivotTo(place)
			task.wait(0.35)
			root.Anchored = false
		end
	end)
	if not ok then
		log:Warn("could not move %s: %s", player.Name, tostring(err))
	end
	if player.Parent then
		player:SetAttribute("Travelling", nil)
	end
end

--[[ Lets someone who sat the start out into the run that is on. ]]
local function welcome(player: Player, root: BasePart)
	local runState = ReplicatedStorage:FindFirstChild("RunState")
	local phase = runState and runState:GetAttribute("Phase")
	if (phase ~= "Wave" and phase ~= "Starting") or not LobbyConfig.InCircle(root.Position) then
		player:SetAttribute("JoinsAt", nil)
		return
	end
	local at = player:GetAttribute("JoinsAt") :: number?
	if not at then
		player:SetAttribute("JoinsAt", Workspace:GetServerTimeNow() + LobbyConfig.JoinSeconds)
	elseif Workspace:GetServerTimeNow() >= at then
		player:SetAttribute("JoinsAt", nil)
		player:SetAttribute("Waiting", nil)
		log:Info("%s joins the run", player.Name)
	end
end

local function settle()
	for _, player in ipairs(Players:GetPlayers()) do
		local root = rootOf(player)
		if root and not player:GetAttribute("Travelling") then
			local there = LobbyConfig.OnIsland(root.Position)
			if there and not open and player:GetAttribute("Waiting") then
				welcome(player, root)
			end
			local here = stays(player)
			if there ~= here then
				task.spawn(travel, player, here)
			elseif there and root.Position.Y < LobbyConfig.FallenBelow then
				root.AssemblyLinearVelocity = Vector3.zero
				;(player.Character :: Model):PivotTo(placeFor(player, true))
			end
		end
	end
end

local function setOpen(now: boolean)
	open = now
	local spawnHere = island and island:FindFirstChild("LobbySpawn")
	if spawnHere then
		(spawnHere :: SpawnLocation).Enabled = now
	end
	local town = Workspace:FindFirstChild("VillageSpawn", true)
	if town then
		(town :: SpawnLocation).Enabled = not now
	end
end

--[[ From now on people belong on the island. Call it before they respawn. ]]
function LobbyService.Open()
	if island then
		setOpen(true)
	end
end

local function count(): (number, number)
	local here, ready = 0, 0
	for _, player in ipairs(Players:GetPlayers()) do
		here += 1
		local root = rootOf(player)
		if root and LobbyConfig.InCircle(root.Position) then
			ready += 1
		end
	end
	-- Studio only, for testing with one player: "1:0" is one more, who is not ready.
	local ask = RunService:IsStudio() and (ReplicatedStorage :: any).RunState:GetAttribute("LobbyAsk")
	if ask then
		local more, set = string.match(tostring(ask), "^(%d+):(%d+)$")
		here += tonumber(more) or 0
		ready += tonumber(set) or 0
	end
	return here, ready
end

local function votedFor(): string
	local votes: { [string]: number } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local root, vote = rootOf(player), player:GetAttribute("Vote") :: string?
		if vote and root and LobbyConfig.InCircle(root.Position) then
			votes[vote] = (votes[vote] or 0) + 1
		end
	end
	return DifficultyConfig.Winner(votes)
end

--[[ Returns once it is time to start, or false if everyone has left. ]]
function LobbyService.Wait(set: (string, any) -> ()): boolean
	LobbyService.Open()
	LoadoutService.OpenClasses()
	set("PhaseEndsAt", 0)
	set("Phase", "Lobby")
	for _, player in ipairs(Players:GetPlayers()) do
		player:SetAttribute("Waiting", nil)
		player:SetAttribute("JoinsAt", nil)
	end
	local allSince: number?, someSince: number? = nil, nil
	local shownEnd: number? = nil
	local difficulty = ""
	while true do
		local here, ready = count()
		if here == 0 then
			return false
		end
		local now = os.clock()
		-- Without the island there is nowhere to stand, so the game just starts.
		local all = ready == here or not island
		allSince = if all then allSince or now else nil
		someSince = if all or ready > 0 then someSince or now else nil
		local wanted = votedFor()
		if wanted ~= difficulty then
			difficulty = wanted
			set("Difficulty", wanted)
			-- Time to see it, and to change it back. Patience still holds.
			allSince = allSince and now
		end
		local startsAt: number? = nil
		if someSince then
			startsAt = someSince + LobbyConfig.Patience
			if allSince then
				startsAt = math.min(startsAt :: number, allSince + LobbyConfig.Countdown)
			end
		end
		if startsAt ~= shownEnd then
			shownEnd = startsAt
			set("PhaseEndsAt", if startsAt then Workspace:GetServerTimeNow() + startsAt - now else 0)
		end
		set("Here", here)
		set("Ready", ready)
		if startsAt and now >= startsAt then
			for _, player in ipairs(if island then Players:GetPlayers() else {}) do
				local root = rootOf(player)
				if not root or not LobbyConfig.InCircle(root.Position) then
					player:SetAttribute("Waiting", true)
					log:Info("%s stays behind", player.Name)
				end
			end
			WaveConfig.SetDifficulty(difficulty)
			log:Info("the run is on %s", difficulty)
			LoadoutService.CloseClasses()
			setOpen(false)
			settle()
			return true
		end
		task.wait(0.1)
	end
end

local started = false

--[[ Before anybody spawns, or they would land in the town first. ]]
function LobbyService.Start()
	if started then
		return
	end
	started = true
	NetGuard.OnEvent("DifficultyRequest", function(player: Player, id: any)
		if type(id) == "string" and DifficultyConfig.List[id] and RunPhase.Of(player) == "Lobby" and not player:GetAttribute("Waiting") then
			player:SetAttribute("Vote", id)
		end
	end)
	island = Workspace:FindFirstChild("LobbyIsland")
	if not island then
		log:Warn("Workspace.LobbyIsland is missing, so runs start by themselves in the town")
		setOpen(false)
		return
	end
	if not ClassCourt.Raise(island) then
		log:Warn("ServerStorage.ClassCourt is missing. Run ClassPublisher to get the podiums")
	end
	setOpen(true)
	task.spawn(function()
		while true do
			settle()
			task.wait(0.25)
		end
	end)
	log:Info("started")
end

return LobbyService
