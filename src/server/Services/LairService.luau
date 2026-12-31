--!strict
--[[
	LairService — opens a boss's lair in the forest, and hands out its relic.

	One at a time, and never while a boss is on the road: if one is, it opens as soon as
	that one is dead. Everything clients need is on ReplicatedStorage.RunState:

	  Lair         LairConfig id of the one open, or ""
	  LairPhase    "" | "Open" | "Fight" while someone is inside | "Relic" to be taken
	  LairEndsAt   when it closes if nobody is inside, in server time
	  LairAt       its centre, on the ground
	  LairHealth   the boss's, 0 to 1
	  LairAngry    true once he has lost his temper
	  Relief       how much the horde is faltering, 0 to 1. See LairConfig.Relief
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local RunPhase = require(Modules.RunPhase)
local Config = ReplicatedStorage:WaitForChild("Config")

local LairConfig = require(Config.LairConfig)
local Logger = require(Modules.Logger)
local WaveConfig = require(Config.WaveConfig)

local EnemyService = require(script.Parent.EnemyService)
local HurtService = require(script.Parent.HurtService)
local LoadoutService = require(script.Parent.LoadoutService)
local QuestService = require(script.Parent.QuestService)

local log = Logger.new("LairService")

local LairService = {}

type Open = {
	Lair: LairConfig.Lair,
	Bosses: { any },
	Home: Vector3,
	ClosesAt: number,
	SeenAt: number, -- when someone was last inside
	Phase: string,
}

local current: Open? = nil
local dueAt: number? = nil
local waveNow = 0
local relief, reliefUntil = 0, 0

local function set(name: string, value: any)
	local runState = ReplicatedStorage:FindFirstChild("RunState")
	if runState and runState:GetAttribute(name) ~= value then
		runState:SetAttribute(name, value)
	end
end

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { Workspace.Terrain }

--[[ The earth itself, not a tent roof or a tree. ]]
local function onGround(position: Vector3): Vector3
	local hit = Workspace:Raycast(position + Vector3.new(0, 40, 0), Vector3.new(0, -90, 0), terrainOnly)
	return if hit then hit.Position else position
end

--[[ How many living players there are, how many are inside, and one within reach of a point. ]]
local function count(lair: LairConfig.Lair, near: Vector3): (number, number, Player?)
	local all, inside, taker = 0, 0, nil
	for _, player in ipairs(RunPhase.Playing()) do
		all += 1
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if root and humanoid and humanoid.Health > 0 and not HurtService.IsDown(player) then
			if LairConfig.Inside(lair, root.Position) then
				inside += 1
			end
			if (root.Position - near).Magnitude <= LairConfig.TakeReach then
				taker = player
			end
		end
	end
	return all, inside, taker
end

local function nextLair(): LairConfig.Lair?
	for _, lair in ipairs(LairConfig.List) do
		if not LoadoutService.HasRelic(lair.Relic) then
			return lair
		end
	end
	return nil
end

local function open(lair: LairConfig.Lair)
	local team = RunPhase.TeamSize()
	local health = WaveConfig.HealthMultiplier(waveNow, team)
	local place = { Id = lair.Id, Centre = lair.Centre, Radius = lair.Radius, Leash = lair.Leash }
	local function spawn(kind: string, at: Vector3, share: number, one: any?): any
		return EnemyService.Spawn(kind, {
			Health = health * share, Damage = WaveConfig.DamageMultiplier(waveNow, team), Speed = WaveConfig.SpeedMultiplier,
			At = onGround(lair.Centre + at), Lair = place, Boss = one,
		})
	end
	-- One for each player.
	local bosses = {}
	local many = math.clamp(team, 1, #LairConfig.BossSpots)
	for nth = 1, many do
		local boss = spawn(lair.Boss, lair.Home + LairConfig.BossSpots[nth], LairConfig.BossHealth, { Nth = nth, Of = many, Lane = 0, Back = 0 })
		table.insert(bosses, boss)
	end
	if #bosses == 0 then
		log:Warn("%s has no boss called %s", lair.Id, lair.Boss)
		return
	end
	for _, guard in ipairs(lair.Guards) do
		spawn(guard.Kind, guard.At, LairConfig.GuardHealth)
	end
	local now = os.clock()
	current = {
		Lair = lair, Bosses = bosses, Home = onGround(lair.Centre + lair.Home),
		ClosesAt = now + LairConfig.OpenSeconds, SeenAt = -math.huge, Phase = "Open",
	}
	set("LairAt", onGround(lair.Centre))
	set("LairHealth", 1)
	set("LairBars", "")
	set("LairAngry", false)
	set("LairEndsAt", Workspace:GetServerTimeNow() + LairConfig.OpenSeconds)
	set("Lair", lair.Id)
	set("LairPhase", "Open")
	log:Info("%s opened on wave %d", lair.Id, waveNow)
end

local function close(reason: string)
	local was = current
	current = nil
	if was then
		EnemyService.ClearLair(was.Lair.Id)
		log:Info("%s: %s", was.Lair.Id, reason)
	end
	set("LairPhase", "")
	set("Lair", "")
end

local function anyLeft(state: Open): boolean
	for _, boss in ipairs(state.Bosses) do
		if EnemyService.Get(boss.Id) == boss then
			return true
		end
	end
	return false
end

--[[ A wave has begun. ]]
function LairService.SetWave(wave: number)
	waveNow = wave
	if LairConfig.OpensOn(wave) and not current then
		dueAt = os.clock() + LairConfig.Delay
	end
end

--[[ The run is over. Call it before the enemies are cleared, or the boss going
     with them would count as a win. ]]
function LairService.Reset()
	dueAt = nil
	relief, reliefUntil = 0, 0
	set("Relief", 0)
	close("run over")
end

--[[ How much of the horde's strength is gone just now, 0 to 1. ]]
function LairService.Relief(): number
	return relief
end

--[[ A boss is about to walk down the road, and two at once is one too many. A lair
     nobody is fighting in shuts, and comes again another time. False if there is a
     fight going on in there, so the one on the road has to wait. ]]
function LairService.MakeWay(): boolean
	local state = current
	if not state or state.Phase == "Relic" then
		return true
	elseif state.Phase == "Fight" then
		return false
	end
	close("made way for a boss")
	return true
end

--[[ Is there one with its boss still in it, or about to be? ]]
function LairService.IsBusy(): boolean
	return dueAt ~= nil or current ~= nil and current.Phase ~= "Relic"
end

local function step(now: number)
	if dueAt and now >= dueAt and not EnemyService.GetBoss() then
		dueAt = nil
		local lair = nextLair()
		if lair then
			open(lair)
		end
	end

	local state = current
	if state then
		local lair = state.Lair
		local all, inside, taker = count(lair, state.Home + Vector3.new(0, 3, 0))
		if inside > 0 then
			state.SeenAt = now
		end
		if state.Phase == "Relic" then
			if taker then
				LoadoutService.GiveRelic(lair.Relic)
				QuestService.CountAll("Relic")
				close(taker.Name .. " took the " .. lair.Relic)
			end
		elseif not anyLeft(state) then
			state.Phase = "Relic"
			set("LairHealth", 0)
			set("LairPhase", "Relic")
		else
			local fighting = now - state.SeenAt <= LairConfig.LeaveSeconds
			state.Phase = if fighting then "Fight" else "Open"
			set("LairPhase", state.Phase)
			local showing = EnemyService.BossShowing(lair.Id)
			if showing then
				set("LairHealth", showing.Health)
				set("LairBars", table.concat(showing.Bars, ","))
				set("LairAngry", showing.Angry)
			end
			if not fighting and now >= state.ClosesAt then
				close("nobody came")
			end
		end
		if inside > 0 and (state.Phase == "Fight" or state.Phase == "Relic") then
			relief = LairConfig.Relief * inside / math.max(all, 1)
			reliefUntil = now + LairConfig.ReliefAfter
		end
	end
	if now >= reliefUntil then
		relief = 0
	end
	set("Relief", relief)
end

local started = false

function LairService.Start()
	if started then
		return
	end
	started = true
	set("Lair", "")
	set("LairPhase", "")
	set("Relief", 0)
	local runState = ReplicatedStorage:FindFirstChild("RunState")
	if RunService:IsStudio() and runState then
		-- For testing: opens it now, on whatever wave it is.
		runState:GetAttributeChangedSignal("LairAsk"):Connect(function()
			if runState:GetAttribute("LairAsk") and not current then
				dueAt = os.clock()
			end
			runState:SetAttribute("LairAsk", nil)
		end)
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

return LairService
