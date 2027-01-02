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
	  Difficulty    a DifficultyConfig id, see LobbyService
	  Horde         true on a goblins-only wave, which a boss comes with
	  Boss          name of the boss on the field, or of all that came, or ""
	  BossBars      each that came, one for each player, as "Alpha:0.42:2:1,MegaSlime:1:1:0":
	                its kind, what it has left, its stage and whether it has lost its temper
	  Catapults     how many are on the field
	  CatapultAsk   Studio only, for testing: set it to true to be sent one
	  TeamAsk       Studio only, for testing: scales the run for that many players
	  BossAsk       Studio only, for testing: set it to "Alpha", say, to be sent that boss, "Alpha:3" for three, or "Any:3" for a mix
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
local DifficultyConfig = require(Config.DifficultyConfig)
local WaveConfig = require(Config.WaveConfig)

local BoonService = require(script.Parent.BoonService)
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
local castleMost = WaveConfig.CastleHealth
local castleHealth = castleMost

local WARD_HEALTHY = Color3.fromRGB(90, 190, 255)
local WARD_BROKEN = Color3.fromRGB(255, 60, 50)

local function set(name: string, value: any)
	runState:SetAttribute(name, value)
end

local function setCastle(health: number)
	castleHealth = math.clamp(health, 0, castleMost)
	set("CastleHealth", castleHealth)

	local share = castleHealth / castleMost
	ward.Color = WARD_BROKEN:Lerp(WARD_HEALTHY, share)
	ward.Transparency = if castleHealth <= 0 then 1 else 0.75 - 0.25 * share
end

--[[ More of it for a bigger team. Someone joining adds theirs, whole; nobody leaving takes any away. ]]
local function sizeCastle(fresh: boolean)
	local most = WaveConfig.CastleHealthFor(RunPhase.TeamSize())
	if fresh or most > castleMost then
		local more = most - castleMost
		castleMost = most
		set("CastleMax", most)
		setCastle(if fresh then most else castleHealth + more)
	end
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
local bossDue: { Kind: string, Options: any, Count: number?, Same: boolean? }? = nil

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

--[[ Which bosses come together. The first is the one whose turn it is and the others are drawn
     at random, so there can be two of one kind, but never all the same. ]]
local function company(first: string, count: number): { string }
	local kinds = { first }
	local pool, others = {}, {}
	for _, kind in ipairs(WaveConfig.Bosses) do
		if EnemyService.HasBody(kind) then
			table.insert(pool, kind)
			if kind ~= first then
				table.insert(others, kind)
			end
		end
	end
	for nth = 2, count do
		local from = if nth == 2 and #others > 0 then others else pool
		table.insert(kinds, from[random:NextInteger(1, #from)])
	end
	return kinds
end

--[[ Lets the next boss onto the road, unless there is one alive anywhere: on the road
     already, or being fought in its lair. ]]
local function sendBoss()
	local due = bossDue
	if due and not EnemyService.GetBoss() and LairService.MakeWay() then
		bossDue = nil
		-- One each.
		local places = WaveConfig.BossPlaces[math.clamp(due.Count or RunPhase.TeamSize(), 1, #WaveConfig.BossPlaces)]
		local rows = places[#places][2]
		local kinds = if due.Same then table.create(#places, due.Kind) else company(due.Kind, #places)
		for nth, place in ipairs(places) do
			local own = table.clone(due.Options)
			own.S = 2 + (rows - place[2]) * WaveConfig.BossRowGap
			own.Boss = { Nth = nth, Of = #places, Lane = place[1], Back = place[2] * WaveConfig.BossRowGap, Kinds = kinds }
			EnemyService.Spawn(kinds[nth], own)
		end
	end
end

local function schedule(wave: number)
	local ids, packed = WaveConfig.Compose(wave, RunPhase.TeamSize(), random)
	local options = {
		Health = WaveConfig.HealthMultiplier(wave, RunPhase.TeamSize()),
		Damage = WaveConfig.DamageMultiplier(wave, RunPhase.TeamSize()),
		Speed = WaveConfig.SpeedMultiplier,
		Haste = WaveConfig.HasteMultiplier(wave),
	}
	local crowd = table.clone(options)
	crowd.Health *= packed
	local now = os.clock()
	local gap = WaveConfig.WaveSeconds * WaveConfig.SpawnShare / #ids
	for i, kind in ipairs(ids) do
		local elite = WaveConfig.RollElite(wave, random)
		local own: any = crowd
		if elite then
			own = table.clone(crowd)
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
	local most = catapults.Most[math.clamp(RunPhase.TeamSize(), 1, #catapults.Most)]
	if wave >= catapults.From and not WaveConfig.IsHorde(wave) and EnemyService.CountKind("Catapult") < most
		and (wave == catapults.From or random:NextNumber() < catapults.Chance)
	then
		-- Two together for three players or more.
		for _ = 1, math.min(math.ceil(most / 2), most - EnemyService.CountKind("Catapult")) do
			EnemyService.Spawn("Catapult", options)
		end
	end
	log:Info("wave %d: %d enemies", wave, #ids)
end

local function arrive()
	local now = os.clock()
	while queue[1] and queue[1].At <= now and EnemyService.CountAlive() < WaveConfig.MaxAliveFor(RunPhase.TeamSize()) do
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
	set("BossBars", if boss then table.concat(boss.Bars, ",") else "")
	set("Boss", if boss then boss.Name else "")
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
	sizeCastle(true)
	if not LobbyService.Wait(set) then
		return
	end
	sizeCastle(true)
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
				setCastle(castleHealth + castleMost * WaveConfig.CastleRepair)
			end
			sizeCastle(false)
			if wave > 0 then
				QuestService.CountAll("Waves")
				local difficulty = ReplicatedStorage.RunState:GetAttribute("Difficulty")
				if difficulty == "Hard" or difficulty == "Nightmare" then
					QuestService.CountAll("HardWaves")
				end
				if difficulty == "Nightmare" then
					QuestService.CountAll("NightWaves")
				end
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
				Health = WaveConfig.HealthMultiplier(wave, RunPhase.TeamSize()),
				Damage = WaveConfig.DamageMultiplier(wave, RunPhase.TeamSize()), Speed = WaveConfig.SpeedMultiplier,
			})
		end
		local asked = RunService:IsStudio() and runState:GetAttribute("BossAsk")
		if asked then
			set("BossAsk", nil)
			local name, many = string.match(tostring(asked), "^(%a+):?(%d*)$")
			local any = name == "Any"
			asked = if any then nextBoss() else name
			if table.find(WaveConfig.Bosses, asked) and EnemyService.HasBody(asked) then
				local boss = EnemyService.GetBoss()
				while boss do
					EnemyService.Discard(boss)
					boss = EnemyService.GetBoss()
				end
				bossDue = { Kind = asked, Count = tonumber(many), Same = not any, Options = {
					Health = WaveConfig.HealthMultiplier(wave, RunPhase.TeamSize()),
					Damage = WaveConfig.DamageMultiplier(wave, RunPhase.TeamSize()), Speed = WaveConfig.SpeedMultiplier,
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
	set("Difficulty", DifficultyConfig.Default)
	set("Remaining", 0)
	set("PhaseEndsAt", 0)
	set("CastleMax", castleMost)
	set("Level", 1)
	set("Experience", 0)
	set("ExperienceNeeded", WaveConfig.ExperienceFor(1, 1))
	setCastle(castleMost)
	runState.Parent = ReplicatedStorage

	EnemyService.SetSiegeHandler(function(damage)
		if runState:GetAttribute("Phase") == "Wave" then
			setCastle(castleHealth - damage * WaveConfig.SiegeShare(RunPhase.TeamSize()) * (1 - relief()))
		end
	end)

	EnemyService.EnemyKilled:Connect(function(_, definition)
		if definition.IsBoss and runState:GetAttribute("Phase") == "Wave" and castleHealth > 0 then
			-- For all of them together.
			setCastle(castleHealth + castleMost * WaveConfig.BossRepair / math.max(RunPhase.TeamSize(), 1))
		end
	end)

	local function mend(share: number)
		if runState:GetAttribute("Phase") == "Wave" and castleHealth > 0 then
			setCastle(castleHealth + castleMost * share)
		end
	end
	EventService.SetRepair(mend)
	BoonService.SetRepair(mend)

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
