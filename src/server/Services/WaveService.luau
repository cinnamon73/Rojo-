--!strict
--[[
	WaveService — the run: wave after wave until the castle falls.

	There is no break between waves. The next one starts when this one is dead,
	or when its time is up and it is not, in which case both are on the field.
	While someone fights in a lair the clock runs slow; see LairConfig.Relief.

	Owns the castle ward and its health. Everything the HUD shows about the run
	is an attribute on ReplicatedStorage.RunState, so a player joining halfway
	sees the right thing with no extra message.

	  Phase         "Waiting" | "Lobby" (see LobbyService) | "Starting" | "Wave" | "Ended"
	  Wave          current wave
	  Horde         true on a goblins-only wave, which a boss comes with
	  Boss          name of the boss on the field, or ""
	  BossKind      which it is, from EnemyConfig
	  BossStage     1, 2 or 3
	  BossHealth    what it has left, 0 to 1
	  BossAngry     true once it has lost its temper
	  Catapults     how many are on the field
	  CatapultAsk   Studio only, for testing: set it to true to be sent one
	  BossAsk       Studio only, for testing: set it to "Alpha", say, to be sent that boss
	  Remaining     enemies left, including those still to arrive
	  CastleHealth / CastleMax
	  PhaseEndsAt   when the next wave comes regardless, in server time
	  Level / Experience / ExperienceNeeded   written by LoadoutService
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local Logger = require(Modules.Logger)
local RunPhase = require(Modules.RunPhase)
local WaveConfig = require(Config.WaveConfig)

local CrystalService = require(script.Parent.CrystalService)
local EnemyService = require(script.Parent.EnemyService)
local EventService = require(script.Parent.EventService)
local InsightService = require(script.Parent.InsightService)
local LairService = require(script.Parent.LairService)
local LeaderboardService = require(script.Parent.LeaderboardService)
local LoadoutService = require(script.Parent.LoadoutService)
local LobbyService = require(script.Parent.LobbyService)
local QuestService = require(script.Parent.QuestService)
local StatsService = require(script.Parent.StatsService)

local log = Logger.new("WaveService")
local random = Random.new()

local WaveService = {}

local runState: Folder
local ward: BasePart
local castleHealth = WaveConfig.CastleHealth

local WARD_HEALTHY = Color3.fromRGB(90, 190, 255)
local WARD_BROKEN = Color3.fromRGB(255, 60, 50)

local function set(name: string, value: any)
	runState:SetAttribute(name, value)
end

local function setCastle(health: number)
	castleHealth = math.clamp(health, 0, WaveConfig.CastleHealth)
	set("CastleHealth", castleHealth)

	local share = castleHealth / WaveConfig.CastleHealth
	ward.Color = WARD_BROKEN:Lerp(WARD_HEALTHY, share)
	ward.Transparency = if castleHealth <= 0 then 1 else 0.75 - 0.25 * share
end

local function buildWard(): BasePart
	local old = Workspace:FindFirstChild("CastleWard")
	if old then
		old:Destroy()
	end

	local part = Instance.new("Part")
	part.Name = "CastleWard"
	part.Anchored = true
	part.Size = WaveConfig.WardSize
	part.CFrame = CFrame.lookAt(WaveConfig.WardPosition, WaveConfig.WardPosition + WaveConfig.WardFacing)
	part.Material = Enum.Material.ForceField
	-- Players and bullets pass through it; only its health matters.
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false

	local light = Instance.new("PointLight")
	light.Range = 26
	light.Brightness = 1.5
	light.Color = WARD_HEALTHY
	light.Parent = part

	part.Parent = Workspace
	return part
end

--[[ Is there anyone left in the run? ]]
local function anyoneHere(): boolean
	-- With LobbyAsk, the player who is not real is still in there; see LobbyService.
	return #RunPhase.Playing() > 0 or RunService:IsStudio() and runState:GetAttribute("LobbyAsk") ~= nil and #Players:GetPlayers() > 0
end

--[[ Waits, ending early if everyone leaves. Returns false in that case. ]]
local function wait(seconds: number): boolean
	set("PhaseEndsAt", Workspace:GetServerTimeNow() + seconds)
	local deadline = os.clock() + seconds
	while os.clock() < deadline do
		if not anyoneHere() then
			return false
		end
		task.wait(0.1)
	end
	set("PhaseEndsAt", 0)
	return true
end

-- Enemies that have not arrived yet, oldest first. Carries over between waves.
type Arrival = { Kind: string, At: number, Options: any }
local queue: { Arrival } = {}

-- Whose turn it is. Filled again, in a new order, once everyone has had one.
local turns: { string } = {}
local lastBoss: string? = nil
-- One that is on its way but has not been let onto the road yet.
local bossDue: { Kind: string, Options: any }? = nil

local function nextBoss(): string?
	if #turns == 0 then
		for _, kind in ipairs(WaveConfig.Bosses) do
			if EnemyService.HasBody(kind) then
				table.insert(turns, random:NextInteger(1, #turns + 1), kind)
			end
		end
		-- Not the same one twice running.
		if #turns > 1 and turns[1] == lastBoss then
			table.insert(turns, table.remove(turns, 1) :: string)
		end
	end
	lastBoss = table.remove(turns, 1)
	return lastBoss
end

--[[ Lets the next boss onto the road, unless there is one alive anywhere: on the road
     already, or being fought in its lair. ]]
local function sendBoss()
	local due = bossDue
	if due and not EnemyService.GetBoss() and LairService.MakeWay() then
		bossDue = nil
		EnemyService.Spawn(due.Kind, due.Options)
	end
end

local function schedule(wave: number)
	local ids = WaveConfig.Compose(wave, #RunPhase.Playing(), random)
	local options = {
		Health = WaveConfig.HealthMultiplier(wave, #RunPhase.Playing()),
		Damage = WaveConfig.DamageMultiplier(wave),
		Speed = WaveConfig.SpeedMultiplier,
		Haste = WaveConfig.HasteMultiplier(wave),
	}
	local now = os.clock()
	local gap = WaveConfig.WaveSeconds * WaveConfig.SpawnShare / #ids
	for i, kind in ipairs(ids) do
		local elite = WaveConfig.RollElite(wave, random)
		local own: any = options
		if elite then
			own = table.clone(options)
			own.Elite = elite
		end
		table.insert(queue, { Kind = kind, At = now + (i - 1) * gap, Options = own })
	end
	-- Straight in, ahead of the queue, or a full field could hold it back. If the
	-- last one is still standing, that is trouble enough.
	if WaveConfig.IsHorde(wave) and not EnemyService.GetBoss() then
		local kind = nextBoss()
		bossDue = if kind then { Kind = kind, Options = options } else nil
		sendBoss()
	end
	local catapults = WaveConfig.Catapults
	local most = if #RunPhase.Playing() >= 3 then catapults.MostWithThree else catapults.Most
	if wave >= catapults.From and not WaveConfig.IsHorde(wave) and EnemyService.CountKind("Catapult") < most
		and (wave == catapults.From or random:NextNumber() < catapults.Chance)
	then
		EnemyService.Spawn("Catapult", options)
	end
	log:Info("wave %d: %d enemies", wave, #ids)
end

local function arrive()
	local now = os.clock()
	while queue[1] and queue[1].At <= now and EnemyService.CountAlive() < WaveConfig.MaxAlive do
		local arrival = table.remove(queue, 1) :: Arrival
		EnemyService.Spawn(arrival.Kind, arrival.Options)
	end
	set("Remaining", #queue + EnemyService.CountAlive())
end

--[[ How much the horde is faltering, while people are away at a lair or in the town. ]]
local function relief(): number
	return math.max(LairService.Relief(), EventService.Relief())
end

--[[ Holds back what is still to come by the share of `passed` that Relief takes.
     Returns by how much. ]]
local function falter(passed: number): number
	local held = passed * relief()
	if held > 0 then
		for _, arrival in ipairs(queue) do
			arrival.At += held
		end
	end
	return held
end

local function showBoss()
	local boss = EnemyService.BossShowing()
	set("BossHealth", if boss then boss.Health else 0)
	set("BossAngry", boss ~= nil and boss.Angry)
	set("BossKind", if boss then boss.Kind else "")
	set("Boss", if boss then boss.Name else "")
	set("BossStage", if boss then boss.Stage else 1)
	set("Catapults", EnemyService.CountKind("Catapult"))
end

--[[ One run, start to finish. ]]
local function runOnce()
	table.clear(queue)
	table.clear(turns)
	bossDue = nil
	InsightService.SetWave(0)
	showBoss()
	set("Wave", 1)
	set("Horde", false)
	set("Remaining", 0)
	setCastle(WaveConfig.CastleHealth)
	if not LobbyService.Wait(set) then
		return
	end
	StatsService.StartRun()
	set("Phase", "Starting")
	if not wait(WaveConfig.FirstDelay) then
		return
	end

	local wave = 0
	local endsAt = 0
	local last, toldAt = os.clock(), 0
	set("Phase", "Wave")
	while castleHealth > 0 and anyoneHere() do
		local now = os.clock()
		local held = falter(now - last)
		last = now
		endsAt += held
		if held > 0 and now >= toldAt then
			toldAt = now + 1
			set("PhaseEndsAt", Workspace:GetServerTimeNow() + endsAt - now)
		end
		local wiped = wave > 0 and #queue == 0 and EnemyService.CountAlive() == 0
		if wave == 0 or wiped or os.clock() >= endsAt then
			if wiped then
				setCastle(castleHealth + WaveConfig.CastleHealth * WaveConfig.CastleRepair)
			end
			if wave > 0 then
				QuestService.CountAll("Waves")
			end
			wave += 1
			endsAt = os.clock() + WaveConfig.WaveSeconds
			LoadoutService.SetWave(wave)
			StatsService.SetWave(wave)
			InsightService.SetWave(wave)
			LairService.SetWave(wave)
			EventService.SetWave(wave)
			set("Horde", WaveConfig.IsHorde(wave))
			set("Wave", wave)
			set("PhaseEndsAt", Workspace:GetServerTimeNow() + WaveConfig.WaveSeconds)
			schedule(wave)
		end
		sendBoss()
		arrive()
		showBoss()
		-- Studio only, for testing the end of a run without waiting for one.
		if RunService:IsStudio() and runState:GetAttribute("EndAsk") then
			set("EndAsk", nil)
			setCastle(0)
		end
		if RunService:IsStudio() and runState:GetAttribute("CatapultAsk") then
			set("CatapultAsk", nil)
			EnemyService.Spawn("Catapult", {
				Health = WaveConfig.HealthMultiplier(wave, #RunPhase.Playing()),
				Damage = WaveConfig.DamageMultiplier(wave), Speed = WaveConfig.SpeedMultiplier,
			})
		end
		local asked = RunService:IsStudio() and runState:GetAttribute("BossAsk")
		if asked then
			set("BossAsk", nil)
			if table.find(WaveConfig.Bosses, asked) and EnemyService.HasBody(asked) then
				local boss = EnemyService.GetBoss()
				if boss then
					EnemyService.Discard(boss)
				end
				bossDue = { Kind = asked, Options = {
					Health = WaveConfig.HealthMultiplier(wave, #RunPhase.Playing()),
					Damage = WaveConfig.DamageMultiplier(wave), Speed = WaveConfig.SpeedMultiplier,
				} }
			else
				log:Warn("no boss called %s, or its body is not in ServerStorage.EnemyModels", tostring(asked))
			end
		end
		task.wait(0.1)
	end
	if not anyoneHere() then
		return
	end

	log:Info("castle fell on wave %d", wave)
	StatsService.EndRun()
	InsightService.EndRun()
	LeaderboardService.EndRun()
	set("Phase", "Ended")
	LairService.Reset()
	EventService.Reset()
	EnemyService.ClearAll()
	showBoss()
	CrystalService.ClearAll()
	wait(WaveConfig.EndScreen)
end

local started = false

function WaveService.Start()
	if started then
		return
	end
	started = true

	local old = ReplicatedStorage:FindFirstChild("RunState")
	if old then
		old:Destroy()
	end
	runState = Instance.new("Folder")
	runState.Name = "RunState"
	ward = buildWard()
	set("Phase", "Waiting")
	set("Wave", 1)
	set("Remaining", 0)
	set("PhaseEndsAt", 0)
	set("CastleMax", WaveConfig.CastleHealth)
	set("Level", 1)
	set("Experience", 0)
	set("ExperienceNeeded", WaveConfig.ExperienceFor(1, 1))
	setCastle(WaveConfig.CastleHealth)
	runState.Parent = ReplicatedStorage

	EnemyService.SetSiegeHandler(function(damage)
		if runState:GetAttribute("Phase") == "Wave" then
			setCastle(castleHealth - damage * WaveConfig.SiegeDamage * (1 - relief()))
		end
	end)

	EnemyService.EnemyKilled:Connect(function(_, definition)
		if definition.IsBoss and runState:GetAttribute("Phase") == "Wave" and castleHealth > 0 then
			setCastle(castleHealth + WaveConfig.CastleHealth * WaveConfig.BossRepair)
		end
	end)

	EventService.SetRepair(function(share)
		if runState:GetAttribute("Phase") == "Wave" then
			setCastle(castleHealth + WaveConfig.CastleHealth * share)
		end
	end)

	task.spawn(function()
		local first = true
		while true do
			while #Players:GetPlayers() == 0 do
				set("Phase", "Waiting")
				task.wait(0.5)
			end
			LobbyService.Open()
			if not first then
				LoadoutService.ResetRun()
			end
			first = false

			-- One bad wave must not leave the server with no game running.
			local ok, err = pcall(runOnce)
			if not ok then
				log:Error("run stopped: %s", tostring(err))
				task.wait(2)
			end
			LairService.Reset()
			EventService.Reset()
			EnemyService.ClearAll()
			CrystalService.ClearAll()
		end
	end)

	log:Info("started")
end

return WaveService
