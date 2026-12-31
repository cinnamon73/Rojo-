--!strict
--[[
	Bootstrap — server entry point.

	Starts services in dependency order and reports configuration gaps once at
	startup. Every service exposes an idempotent Start(), so running this twice
	(or racing another bootstrap during a Rojo sync) is harmless.

	Ordering rules:
	  - Remotes are built FIRST. Services register handlers against instances
	    that must already exist, and clients may be waiting on them.
	  - DataService comes before anything that reads a profile.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local Logger = require(Modules.Logger)
local Remotes = require(Modules.Remotes)
local AssetConfig = require(Config.AssetConfig)
local MonetizationConfig = require(Config.MonetizationConfig)

local Services = script.Parent.Services
local DataService = require(Services.DataService)
local NetGuard = require(Services.NetGuard)
local ReplicationService = require(Services.ReplicationService)
local CharacterService = require(Services.CharacterService)
local LoadoutService = require(Services.LoadoutService)
local LobbyService = require(Services.LobbyService)
local EnemyService = require(Services.EnemyService)
local HurtService = require(Services.HurtService)
local CombatService = require(Services.CombatService)
local CrystalService = require(Services.CrystalService)
local MapService = require(Services.MapService)
local PassService = require(Services.PassService)
local PetService = require(Services.PetService)
local BoostService = require(Services.BoostService)
local QuestService = require(Services.QuestService)
local ShopService = require(Services.ShopService)
local PowerService = require(Services.PowerService)
local WaveService = require(Services.WaveService)
local LairService = require(Services.LairService)
local BoonService = require(Services.BoonService)
local EventService = require(Services.EventService)
local StatsService = require(Services.StatsService)
local LeaderboardService = require(Services.LeaderboardService)
local InsightService = require(Services.InsightService)

local log = Logger.new("Bootstrap")

local startedAt = os.clock()

--[[
	Surfaces unconfigured ids once, as a single line each, rather than letting
	them fail silently later. These are expected during development — the point
	is that they are visible, not that they are errors.
]]
local function reportConfigurationGaps()
	local missingMonetization = MonetizationConfig.GetUnconfigured()
	if #missingMonetization > 0 then
		log:Warn(
			"%d monetization id(s) not configured — those products are inactive: %s",
			#missingMonetization,
			table.concat(missingMonetization, ", ")
		)
	end

	local missingAssets = AssetConfig.GetUnconfigured()
	if #missingAssets > 0 then
		log:Warn("%d asset id(s) not configured — those sounds/images will not play", #missingAssets)
	end
end

local function main()
	log:Info("starting server...")

	-- 1. Wire contract. Must exist before any handler registers or any client
	--    finishes waiting.
	Remotes.Build()
	log:Info("remotes built (%d declared)", (function()
		local count = 0
		for _ in pairs(Remotes.Definitions) do
			count += 1
		end
		return count
	end)())

	-- 2. Player data. Everything downstream reads profiles.
	DataService.Start()

	-- 3. Replication, before any service that pushes state changes.
	ReplicationService.Start()

	-- 4. Bodies and collision groups. Everything that spawns a character or an
	--    enemy needs both to exist already.
	CharacterService.Start()

	-- 5. Gameplay. Loadouts before combat (combat asks them whether a shot was
	--    legal), and waves last because they start the game.
	StatsService.Start()
	LeaderboardService.Start()
	LobbyService.Start() -- before anyone can spawn
	LoadoutService.Start()
	HurtService.Start()
	EnemyService.Start()
	CombatService.Start()
	CrystalService.Start()
	PowerService.Start()
	InsightService.Start()
	WaveService.Start()
	LairService.Start() -- after WaveService, which makes RunState
	EventService.Start() -- and this
	BoonService.Start() -- and this
	PassService.Start() -- and this
	BoostService.Start() -- and this
	PetService.Start() -- and this
	QuestService.Start()
	ShopService.Start() -- after PetService, so a Phoenix saves you before an Undying Heart is spent
	MapService.Start() -- after WaveService, which makes RunState

	-- 6. Answer any declared-but-unimplemented RemoteFunction so clients get a
	--    clean refusal instead of an invoke that never returns. Must run last.
	NetGuard.SealUnhandled()

	reportConfigurationGaps()

	log:Info("server ready in %.2fs", os.clock() - startedAt)
end

local ok, err = pcall(main)
if not ok then
	-- A bootstrap failure is fatal for gameplay but must not take down the
	-- server process, or players get a blank experience with no explanation.
	log:Error("BOOTSTRAP FAILED: %s", tostring(err))
	warn(debug.traceback("server bootstrap failed", 2))
end
