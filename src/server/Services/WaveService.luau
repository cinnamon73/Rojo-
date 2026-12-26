--!strict
--[[
	WaveService — the run: wave after wave until the castle falls.

	There is no break between waves. The next one starts when this one is dead,
	or when its time is up and it is not, in which case both are on the field.

	Owns the castle ward and its health. Everything the HUD shows about the run
	is an attribute on ReplicatedStorage.RunState, so a player joining halfway
	sees the right thing with no extra message.

	  Phase         "Waiting" | "Choosing" | "Starting" | "Wave" | "Ended"
	  Wave          current wave
	  Horde         true on a goblins-only wave
	  Boss          name of the boss on the field, or ""
	  BossHealth    what it has left, 0 to 1
	  BossAngry     true once it has lost its temper
	  Remaining     enemies left, including those still to arrive
	  CastleHealth / CastleMax
	  PhaseEndsAt   when the next wave comes regardless, in server time
	  Level / Experience / ExperienceNeeded   written by LoadoutService
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local Logger = require(Modules.Logger)
local WaveConfig = require(Config.WaveConfig)

local CrystalService = require(script.Parent.CrystalService)
local DataService = require(script.Parent.DataService)
local EnemyService = require(script.Parent.EnemyService)
local LoadoutService = require(script.Parent.LoadoutService)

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

local function anyoneHere(): boolean
	return #Players:GetPlayers() > 0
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

local function schedule(wave: number)
	local ids = WaveConfig.Compose(wave, #Players:GetPlayers(), random)
	local options = {
		Health = WaveConfig.HealthMultiplier(wave, #Players:GetPlayers()),
		Damage = WaveConfig.DamageMultiplier(wave),
		Speed = WaveConfig.SpeedMultiplier,
	}
	local now = os.clock()
	local gap = WaveConfig.WaveSeconds * WaveConfig.SpawnShare / #ids
	for i, kind in ipairs(ids) do
		table.insert(queue, { Kind = kind, At = now + (i - 1) * gap, Options = options })
	end
	-- Straight in, ahead of the queue, or a full field could hold him back. If the
	-- last one is still standing, he is trouble enough.
	if WaveConfig.IsHorde(wave) and not EnemyService.GetBoss() then
		EnemyService.Spawn(WaveConfig.Boss, options)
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

local function showBoss()
	local boss = EnemyService.GetBoss()
	set("BossHealth", if boss then math.max(boss.Health / boss.MaxHealth, 0) else 0)
	set("BossAngry", boss ~= nil and boss.Boss ~= nil and boss.Boss.Angry)
	set("Boss", if boss then boss.Definition.Name else "")
end

local function recordBest(wave: number)
	for _, player in ipairs(Players:GetPlayers()) do
		local profile = DataService.Get(player)
		if profile then
			profile.Stats.BestWave = math.max(profile.Stats.BestWave or 0, wave)
		end
	end
end

--[[ One run, start to finish. ]]
local function runOnce()
	table.clear(queue)
	showBoss()
	set("Wave", 1)
	set("Horde", false)
	set("Remaining", 0)
	setCastle(WaveConfig.CastleHealth)
	-- Everyone picks a class. LoadoutService picks for anyone who takes too long.
	set("Phase", "Choosing")
	while not LoadoutService.EveryoneReady() do
		if not anyoneHere() then
			return
		end
		task.wait(0.1)
	end
	set("Phase", "Starting")
	if not wait(WaveConfig.FirstDelay) then
		return
	end

	local wave = 0
	local endsAt = 0
	set("Phase", "Wave")
	while castleHealth > 0 and anyoneHere() do
		local wiped = wave > 0 and #queue == 0 and EnemyService.CountAlive() == 0
		if wave == 0 or wiped or os.clock() >= endsAt then
			if wiped then
				setCastle(castleHealth + WaveConfig.CastleHealth * WaveConfig.CastleRepair)
			end
			if wave > 0 then
				recordBest(wave)
			end
			wave += 1
			endsAt = os.clock() + WaveConfig.WaveSeconds
			LoadoutService.SetWave(wave)
			set("Horde", WaveConfig.IsHorde(wave))
			set("Wave", wave)
			set("PhaseEndsAt", Workspace:GetServerTimeNow() + WaveConfig.WaveSeconds)
			schedule(wave)
		end
		arrive()
		showBoss()
		task.wait(0.1)
	end
	if not anyoneHere() then
		return
	end

	log:Info("castle fell on wave %d", wave)
	set("Phase", "Ended")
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
			setCastle(castleHealth - damage * WaveConfig.SiegeDamage)
		end
	end)

	task.spawn(function()
		local first = true
		while true do
			while not anyoneHere() do
				set("Phase", "Waiting")
				task.wait(0.5)
			end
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
			EnemyService.ClearAll()
			CrystalService.ClearAll()
		end
	end)

	log:Info("started")
end

return WaveService
