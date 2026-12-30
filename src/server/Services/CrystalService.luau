--!strict
--[[
	CrystalService — what enemies leave behind, and who has reached it.

	Every kill drops a crystal. A player within pickup range takes it, or one of their pets
	does, and the whole team gains the experience. One left lying for two minutes flickers and goes. The server decides who reached what; clients
	only draw them.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local EnemyNet = require(Modules.EnemyNet)
local RelicConfig = require(Config.RelicConfig)
local Logger = require(Modules.Logger)
local Remotes = require(Modules.Remotes)
local WaveConfig = require(Config.WaveConfig)

local EnemyService = require(script.Parent.EnemyService)
local HurtService = require(script.Parent.HurtService)
local LoadoutService = require(script.Parent.LoadoutService)
local QuestService = require(script.Parent.QuestService)
local NetGuard = require(script.Parent.NetGuard)

local log = Logger.new("CrystalService")

local CrystalService = {}

type Crystal = { Id: number, Position: Vector3, Value: number, GoesAt: number, Fading: boolean }

local crystals: { [number]: Crystal } = {}
local count = 0
local nextId = 0

-- Blue, green, red: worth more, looks richer.
local function tierOf(value: number): number
	return if value >= 10 then 3 elseif value >= 3 then 2 else 1
end

local function announce(crystal: Crystal)
	local p = crystal.Position
	EnemyService.PushEvent(EnemyNet.Op.Drop, crystal.Id, tierOf(crystal.Value), p.X, p.Y, p.Z)
end

local function drop(position: Vector3, value: number)
	if count >= WaveConfig.MaxCrystals then
		-- Nothing is lost: the nearest one that is staying a while grows instead.
		local best: Crystal? = nil
		local bestDistance = math.huge
		for _, crystal in pairs(crystals) do
			local distance = (crystal.Position - position).Magnitude
			if distance < bestDistance and not crystal.Fading then
				best, bestDistance = crystal, distance
			end
		end
		if best then
			local before = tierOf(best.Value)
			best.Value += value
			if tierOf(best.Value) ~= before then
				announce(best)
			end
		end
		return
	end

	repeat
		nextId = nextId % 65535 + 1
	until not crystals[nextId]
	local crystal: Crystal = { Id = nextId, Position = position, Value = value, GoesAt = os.clock() + WaveConfig.CrystalSeconds, Fading = false }
	crystals[nextId] = crystal
	count += 1
	announce(crystal)
end

local function take(crystal: Crystal, player: Player?)
	crystals[crystal.Id] = nil
	count -= 1
	EnemyService.PushEvent(EnemyNet.Op.Take, crystal.Id, if player then player.UserId else 0)
	if player then
		QuestService.Count(player, "Crystals", 1)
	end
end

--[[ The nearest crystal on the ground. ]]
function CrystalService.Nearest(from: Vector3, reach: number): Crystal?
	local best, nearest = nil, reach
	for _, crystal in pairs(crystals) do
		local distance = (crystal.Position - from).Magnitude
		if distance < nearest then
			best, nearest = crystal, distance
		end
	end
	return best
end

-- PetService says where the pets are; it needs this service, so not the other way round.
local gatherers: (() -> { { Player: Player, Position: Vector3 } })? = nil
function CrystalService.SetGatherers(list: () -> { { Player: Player, Position: Vector3 } })
	gatherers = list
end

--[[ With the King's Crown, what falls near any of the team is worth more. ]]
local function crowned(position: Vector3): number
	if LoadoutService.HasRelic("Crown") then
		for _, player in ipairs(Players:GetPlayers()) do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and not HurtService.IsDown(player) and (root.Position - position).Magnitude <= RelicConfig.CrownRadius then
				return RelicConfig.CrownCrystals
			end
		end
	end
	return 1
end

--[[ Clears the ground between runs. ]]
function CrystalService.ClearAll()
	for _, crystal in pairs(table.clone(crystals)) do
		take(crystal, nil)
	end
end

--[[ Warns of the ones about to go, and removes the ones whose time is up. ]]
local function expire(now: number)
	for id, crystal in pairs(crystals) do
		if now >= crystal.GoesAt then
			take(crystal, nil)
		elseif not crystal.Fading and now >= crystal.GoesAt - WaveConfig.CrystalFlicker then
			crystal.Fading = true
			EnemyService.PushEvent(EnemyNet.Op.Fade, id, crystal.GoesAt - now)
		end
	end
end

local function step()
	local gained = 0
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local stats = LoadoutService.GetStats(player)
		if root and humanoid and humanoid.Health > 0 and not HurtService.IsDown(player) and stats then
			local reach = WaveConfig.PickupRadius * stats.PickupRange
			local here = root.Position
			for _, crystal in pairs(table.clone(crystals)) do
				if (crystal.Position - here).Magnitude <= reach then
					gained += crystal.Value
					take(crystal, player)
				end
			end
		end
	end
	for _, pet in ipairs(if gatherers then gatherers() else {}) do
		for _, crystal in pairs(table.clone(crystals)) do
			if (crystal.Position - pet.Position).Magnitude <= WaveConfig.PetPickupRadius then
				gained += crystal.Value
				take(crystal, pet.Player)
			end
		end
	end
	if gained > 0 then
		LoadoutService.AddExperience(gained)
	end
	expire(os.clock())
end

local started = false

function CrystalService.Start()
	if started then
		return
	end
	started = true

	EnemyService.EnemyKilled:Connect(function(_, _, position: Vector3, kind: string, elite: boolean)
		local worth = WaveConfig.Enemies[kind].Crystal * (if elite then WaveConfig.EliteCrystal else 1)
		if worth > 0 then
			drop(position, worth * crowned(position))
		end
	end)

	-- A client that has just joined asks once for everything already out there.
	NetGuard.OnEvent("EnemySync", function(player)
		local batch = EnemyService.List()
		for _, crystal in pairs(crystals) do
			local p = crystal.Position
			EnemyNet.Push(batch, EnemyNet.Op.Drop, crystal.Id, tierOf(crystal.Value), p.X, p.Y, p.Z)
			if crystal.Fading then
				EnemyNet.Push(batch, EnemyNet.Op.Fade, crystal.Id, math.max(crystal.GoesAt - os.clock(), 0))
			end
		end
		(Remotes.Get("EnemyEvents") :: RemoteEvent):FireClient(player, batch)
	end)

	task.spawn(function()
		while true do
			task.wait(0.1)
			step()
		end
	end)
	log:Info("started")
end

return CrystalService
