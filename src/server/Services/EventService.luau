--!strict
--[[
	EventService — trouble in the town: raids on the farm and on people's houses.

	One at a time, every few waves. The raiders are lair guards that anyone can shoot and
	that would sooner hit their prize than you (see Raid in EnemyService). If they win,
	whoever is left goes back to the road. On ReplicatedStorage.RunState for clients:

	  Town         EventConfig id, or ""
	  TownPhase    "" | "On" | "Won" | "Lost"
	  TownAt       a CFrame: the middle of the patch, or a doorstep looking out
	  TownHealth   what is left of the crops or the door, 0 to 1
	  TownLeft     raiders left, including those still to arrive
	  TownBite     where a cabbage was just eaten

	In Studio, setting TownAsk to an id on the server starts one at once.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local RunPhase = require(Modules.RunPhase)
local Config = ReplicatedStorage:WaitForChild("Config")

local EventConfig = require(Config.EventConfig)
local LairConfig = require(Config.LairConfig)
local Logger = require(Modules.Logger)
local WaveConfig = require(Config.WaveConfig)

local EnemyService = require(script.Parent.EnemyService)
local HurtService = require(script.Parent.HurtService)
local LairService = require(script.Parent.LairService)
local LoadoutService = require(script.Parent.LoadoutService)
local QuestService = require(script.Parent.QuestService)

local log = Logger.new("EventService")
local random = Random.new()

local EventService = {}

type Crop = { Parts: { BasePart }, At: Vector3, Blows: number }
type Arrival = { At: number, Stubborn: boolean, Kind: string }
type Raid = {
	Event: EventConfig.Event,
	Place: any, -- the Lair every raider shares
	Frame: CFrame,
	Phase: string,
	Queue: { Arrival },
	Raiders: { any },
	Sent: number,
	Blows: number, -- left, of Total
	Total: number,
	Crops: { Crop },
	EndsAt: number,
}

local current: Raid? = nil
local dueAt: number? = nil
local nextWave = EventConfig.FirstWave
local waveNow = 1
local lastKind, lastHome = "", ""
local relief, reliefUntil = 0, 0
local repair: ((number) -> ())? = nil
local eaten: { Crop } = {} -- to be grown back
local regrowAt = 0

local function set(name: string, value: any)
	local runState = ReplicatedStorage:FindFirstChild("RunState")
	if runState and runState:GetAttribute(name) ~= value then
		runState:SetAttribute(name, value)
	end
end

local function village(): Instance?
	local world = Workspace:FindFirstChild("World")
	return world and world:FindFirstChild("Village")
end

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { Workspace.Terrain }

local function onGround(position: Vector3): Vector3
	local hit = Workspace:Raycast(position + Vector3.new(0, 30, 0), Vector3.new(0, -70, 0), terrainOnly)
	return if hit then hit.Position else position
end

--========================================================================
-- Where they come from
--========================================================================

local solid = RaycastParams.new()
solid.FilterType = Enum.RaycastFilterType.Include
solid.RespectCanCollide = true

local EYES = Vector3.new(0, 2.5, 0)

--[[ Can any player see this spot from where they are? ]]
local function watched(at: Vector3): boolean
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local head = character and character:FindFirstChild("Head") :: BasePart?
		if head and (head.Position - at).Magnitude < 160
			and not Workspace:Raycast(head.Position, at + EYES - head.Position, solid)
		then
			return true
		end
	end
	return false
end

--[[ A spot on a street with a clear run to the prize, out of sight if there is one. ]]
local function doorway(goal: Vector3): Vector3
	local hidden: { Vector3 }, open: { Vector3 } = {}, {}
	for _, route in ipairs(WaveConfig.Routes) do
		for _, point in ipairs(route.Points) do
			-- Never from outside the wall, or off the top of it.
			local flat = Vector3.new(point.X - goal.X, 0, point.Y - goal.Z).Magnitude
			if point.Y > 130 and flat > 34 and flat < 80 then
				local at = onGround(Vector3.new(point.X, goal.Y, point.Y))
				if math.abs(at.Y - goal.Y) < 8 and not Workspace:Raycast(at + EYES, goal - at, solid) then
					table.insert(if watched(at) then open else hidden, at)
				end
			end
		end
	end
	local from = if #hidden > 0 then hidden else open
	if #from == 0 then
		return goal
	end
	return from[random:NextInteger(1, #from)] + Vector3.new(random:NextNumber(-2, 2), 0, random:NextNumber(-2, 2))
end

--========================================================================
-- The two prizes
--========================================================================

local function regrow()
	for _, crop in ipairs(eaten) do
		for _, part in ipairs(crop.Parts) do
			part.Transparency = 0
		end
	end
	table.clear(eaten)
end

local function findCrops(blows: number): { Crop }
	local crops: { Crop } = {}
	local town = village()
	local farm = town and town:FindFirstChild("Farm")
	for _, thing in ipairs(if farm then farm:GetChildren() else {}) do
		if thing.Name == "Cabbage" then
			local parts = {}
			for _, part in ipairs(thing:GetDescendants()) do
				if part:IsA("BasePart") then
					table.insert(parts, part)
				end
			end
			if parts[1] then
				table.insert(crops, { Parts = parts, At = parts[1].Position, Blows = 0 })
			end
		end
	end
	for _, crop in ipairs(crops) do
		crop.Blows = math.max(blows / #crops, 1)
	end
	return crops
end

--[[ Points a raider at the nearest cabbage nobody else is on. ]]
local function sendToCrop(raid: Raid, enemy: any)
	local best: Crop?, bestScore = nil, math.huge
	for _, crop in ipairs(raid.Crops) do
		local score = (crop.At - Vector3.new(enemy.X, crop.At.Y, enemy.Z)).Magnitude
		for _, other in ipairs(raid.Raiders) do
			if other ~= enemy and other.Prize == crop.At and EnemyService.Get(other.Id) == other then
				score += 30
			end
		end
		if score < bestScore then
			best, bestScore = crop, score
		end
	end
	if best then
		local back = Vector3.new(enemy.X - best.At.X, 0, enemy.Z - best.At.Z)
		enemy.Prize = best.At
		enemy.Post = best.At + (if back.Magnitude > 0.5 then back.Unit else Vector3.xAxis) * 4.5
	end
end

local function struck(raid: Raid, enemy: any)
	if current ~= raid or raid.Phase ~= "On" then
		return
	end
	raid.Blows = math.max(raid.Blows - 1, 0)
	if raid.Event.Id ~= "Farm" then
		return
	end
	for i, crop in ipairs(raid.Crops) do
		if crop.At == enemy.Prize then
			crop.Blows -= 1
			if crop.Blows <= 0 then
				table.remove(raid.Crops, i)
				table.insert(eaten, crop)
				for _, part in ipairs(crop.Parts) do
					part.Transparency = 1
				end
				set("TownBite", crop.At)
			end
			break
		end
	end
	raid.Blows = 0
	for _, crop in ipairs(raid.Crops) do
		raid.Blows += math.max(crop.Blows, 0)
	end
	for _, raider in ipairs(raid.Raiders) do
		local there = false
		for _, crop in ipairs(raid.Crops) do
			there = there or crop.At == raider.Prize
		end
		if not there then
			sendToCrop(raid, raider)
		end
	end
end

--========================================================================
-- Running one
--========================================================================

--[[ A doorstep that nobody was besieged on last time. ]]
local function pickHome(): (CFrame?, string)
	local town = village()
	local houses = town and town:FindFirstChild("Town")
	local found: { { Frame: CFrame, Name: string } } = {}
	for _, name in ipairs(EventConfig.Homes) do
		local house = houses and houses:FindFirstChild(name)
		local step = house and house:FindFirstChild("Step", true) :: BasePart?
		if step and name ~= lastHome then
			table.insert(found, { Frame = step.CFrame, Name = name })
		end
	end
	local home = found[random:NextInteger(1, math.max(#found, 1))]
	if home then
		return home.Frame, home.Name
	end
	return nil, ""
end

local function open(event: EventConfig.Event)
	regrow()
	local world = Workspace:FindFirstChild("World")
	solid.FilterDescendantsInstances = { Workspace.Terrain, world :: any }

	local frame: CFrame?, home = CFrame.new(onGround(EventConfig.Patch)), ""
	if event.Id == "House" then
		frame, home = pickHome()
	end
	if not frame then
		log:Warn("nowhere to hold %s", event.Id)
		return
	end
	local count = EventConfig.Count(waveNow, RunPhase.TeamSize())
	local total = count * EventConfig.BlowsPerRaider
	local now = os.clock()
	local raid: Raid
	raid = {
		Event = event, Frame = frame, Phase = "On", Queue = {}, Raiders = {}, Sent = 0,
		Blows = total, Total = total, Crops = {}, EndsAt = now + EventConfig.Limit,
		Place = {
			Id = "Town", Centre = frame.Position, Radius = 48, Leash = 0,
			Raid = function(enemy: any)
				struck(raid, enemy)
			end,
		},
	}
	if event.Id == "Farm" then
		raid.Crops = findCrops(total)
		if #raid.Crops == 0 then
			log:Warn("there are no cabbages")
			return
		end
	end
	for i = 1, count do
		table.insert(raid.Queue, {
			At = now + (i - 1) / count * EventConfig.ArriveSeconds,
			Stubborn = random:NextNumber() >= EventConfig.FightBack,
			Kind = if waveNow >= EventConfig.WarriorsFrom and random:NextNumber() < EventConfig.WarriorShare
				then "GoblinWarrior" else "Goblin",
		})
	end
	current = raid
	lastKind = event.Id
	lastHome = if home ~= "" then home else lastHome
	set("TownAt", frame)
	set("TownHealth", 1)
	set("TownLeft", count)
	set("Town", event.Id)
	set("TownPhase", "On")
	log:Info("%s %s on wave %d: %d raiders", event.Id, home, waveNow, count)
end

local function arrive(raid: Raid, arrival: Arrival)
	raid.Sent += 1
	-- Rows across the doorstep, or wherever their cabbage is.
	local row, place = (raid.Sent - 1) // 5, (raid.Sent - 1) % 5
	local post = (raid.Frame * CFrame.new((place - 2) * 3.4 + (row % 2) * 1.7, 0, -6 - (row % 3) * 3.6)).Position
	local prize = (raid.Frame * CFrame.new(0, 4, 1.5)).Position
	local goal = if raid.Event.Id == "Farm" then raid.Frame.Position + Vector3.new(0, 1, 0) else post
	local enemy = EnemyService.Spawn(arrival.Kind, {
		Health = WaveConfig.HealthMultiplier(waveNow, RunPhase.TeamSize()),
		Damage = WaveConfig.DamageMultiplier(waveNow, RunPhase.TeamSize()), Speed = WaveConfig.SpeedMultiplier * 1.25,
		At = doorway(goal), Lair = raid.Place, Post = post, Prize = prize, Stubborn = arrival.Stubborn,
		Aggro = EventConfig.Aggro,
	})
	if enemy then
		table.insert(raid.Raiders, enemy)
		if raid.Event.Id == "Farm" then
			sendToCrop(raid, enemy)
		end
	end
end

local function reward(event: EventConfig.Event)
	QuestService.CountAll("Town")
	for _, player in ipairs(RunPhase.Playing()) do
		LoadoutService.GrantPicks(player, 1)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if event.Heal > 0 and humanoid and humanoid.Health > 0 and not HurtService.IsDown(player) then
			humanoid.Health = math.min(humanoid.Health + humanoid.MaxHealth * event.Heal, humanoid.MaxHealth)
		end
	end
	if event.Repair > 0 and repair then
		repair(event.Repair)
	end
end

local function finish(raid: Raid, won: boolean)
	raid.Phase = if won then "Won" else "Lost"
	raid.EndsAt = os.clock() + EventConfig.AfterSeconds
	table.clear(raid.Queue)
	-- Whoever is left has a castle to get to.
	for _, enemy in ipairs(raid.Raiders) do
		EnemyService.Release(enemy)
	end
	if won then
		reward(raid.Event)
	end
	regrowAt = os.clock() + 40
	set("TownLeft", 0)
	set("TownPhase", raid.Phase)
	log:Info("%s %s", raid.Event.Id, raid.Phase)
end

local function clear()
	current = nil
	set("TownPhase", "")
	set("Town", "")
end

--[[ How many living players there are, and how many are here to help. ]]
local function helpers(raid: Raid): (number, number)
	local all, near = 0, 0
	for _, player in ipairs(RunPhase.Playing()) do
		all += 1
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and (root.Position - raid.Frame.Position).Magnitude <= EventConfig.Near then
			near += 1
		end
	end
	return all, near
end

local function step(now: number)
	local ask = if RunService:IsStudio() then EventConfig.Get((ReplicatedStorage:FindFirstChild("RunState") :: any):GetAttribute("TownAsk")) else nil
	if ask and not current then
		set("TownAsk", "")
		open(ask)
	end
	if dueAt and now >= dueAt and not current then
		dueAt = nil
		local choices = {}
		for _, event in ipairs(EventConfig.List) do
			-- Twice as likely to be whichever it was not last time.
			for _ = 1, if event.Id == lastKind then 1 else 2 do
				table.insert(choices, event)
			end
		end
		open(choices[random:NextInteger(1, #choices)])
	end
	if #eaten > 0 and now >= regrowAt and not (current and current.Phase == "On") then
		regrow()
	end

	local raid = current
	if raid and raid.Phase == "On" then
		while raid.Queue[1] and raid.Queue[1].At <= now do
			arrive(raid, table.remove(raid.Queue, 1) :: Arrival)
		end
		local alive = 0
		for i = #raid.Raiders, 1, -1 do
			local enemy = raid.Raiders[i]
			if EnemyService.Get(enemy.Id) == enemy then
				alive += 1
			else
				table.remove(raid.Raiders, i)
			end
		end
		set("TownHealth", raid.Blows / raid.Total)
		set("TownLeft", alive + #raid.Queue)
		local all, near = helpers(raid)
		if near > 0 then
			relief = EventConfig.Relief * near / math.max(all, 1)
			reliefUntil = now + EventConfig.ReliefAfter
		end
		if raid.Blows <= 0 then
			finish(raid, false)
		elseif alive + #raid.Queue == 0 or now >= raid.EndsAt then
			finish(raid, true)
		end
	elseif raid and now >= raid.EndsAt then
		clear()
	end
	if now >= reliefUntil then
		relief = 0
	end
end

--[[ A wave has begun. ]]
function EventService.SetWave(wave: number)
	waveNow = wave
	-- A boss, or a lair, is enough for one wave.
	if wave >= nextWave and not current and not WaveConfig.IsHorde(wave) and not LairService.IsBusy() then
		nextWave = wave + random:NextInteger(EventConfig.Gap.Min, EventConfig.Gap.Max)
		dueAt = os.clock() + EventConfig.Delay
	end
end

--[[ The run is over. ]]
function EventService.Reset()
	dueAt = nil
	nextWave = EventConfig.FirstWave
	relief, reliefUntil = 0, 0
	clear()
	regrow()
end

--[[ How much of the horde's strength is gone just now, 0 to 1. ]]
function EventService.Relief(): number
	return relief
end

--[[ Registers how to mend the castle by a share of its full health. ]]
function EventService.SetRepair(handler: (number) -> ())
	repair = handler
end

local started = false

function EventService.Start()
	if started then
		return
	end
	started = true
	set("Town", "")
	set("TownPhase", "")

	-- Clients cannot see ServerStorage.
	local people = ServerStorage:FindFirstChild("Villagers")
	if people and not ReplicatedStorage:FindFirstChild("Villagers") then
		people:Clone().Parent = ReplicatedStorage
	elseif not people then
		log:Warn("ServerStorage.Villagers is missing; there will be nobody to save")
	end

	task.spawn(function()
		while true do
			task.wait(0.2)
			local ok, err = pcall(step, os.clock())
			if not ok then
				log:Warn("step failed: %s", tostring(err))
			end
		end
	end)
	log:Info("started")
end

return EventService
