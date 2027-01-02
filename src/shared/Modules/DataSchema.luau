--!strict
--[[
	DataSchema — the versioned shape of a player profile.

	Two mechanisms keep saved data healthy, and they do different jobs:

	  Reconcile (TableUtil)  Adds newly-introduced fields to an old save using
	                         Default as the template. Handles the common case:
	                         "I added a field." No migration needed.

	  Migrations             Only for changes Reconcile cannot express —
	                         renaming a field, changing a unit, restructuring a
	                         table. Each entry upgrades version N to N+1.

	So: adding a field means editing Default only. Changing the MEANING of an
	existing field means bumping Version and writing a migration.
]]

local TableUtil = require(script.Parent.TableUtil)
local GameConfig = require(script.Parent.Parent.Config.GameConfig)

local DataSchema = {}

DataSchema.Version = 1


DataSchema.Default = {
	SchemaVersion = DataSchema.Version,

	Meta = {
		CreatedAt = 0,
		LastSeenAt = 0,
		PlayTimeSeconds = 0,
		-- Incremented every successful save; useful for spotting rollbacks.
		SaveCount = 0,
	},

	Currency = {
		Coins = GameConfig.Economy.StartingCoins,
		Gems = 0,
		RollTickets = 0,
	},

	Progression = {
		Level = 1,
		XP = 0,
	},


	Stats = {
		TotalRolls = 0,
		ItemsObtained = 0,
		ItemsSold = 0,
		EnemiesKilled = 0,
		BossesDefeated = 0,
		BestWave = 0,
		BestOn = {}, -- the highest wave on each difficulty, by DifficultyConfig id
		BestRunKills = 0,
		Revives = 0,
		RunsPlayed = 0,
		CoinsEarned = 0,
		RobuxSpent = 0, -- only ever by StatsService.Spent
		-- Rank rather than name, so comparisons stay cheap and ordering is
		-- safe if rarity names are ever reworded.
		BestRarityRank = 0,
		BestItemId = "",
		HighestPower = 0,
	},

	-- See QuestService.
	Quests = {
		Day = 0,
		Count = {},
		Taken = {},
	},

	-- The same for the week, whose number Day is.
	Weekly = {
		Day = 0,
		Count = {},
		Taken = {},
	},

	Daily = {
		LastClaimDay = 0,
		Streak = 0,
	},

	Zones = {
		Unlocked = { VerdantFields = true },
		Current = "VerdantFields",
	},

	-- See PetService.
	Pets = {
		Owned = {},
		Equipped = {},
		Eggs = 0,
		Pity = 0,
	},

	Titles = {
		Owned = {},
		Equipped = "",
	},

	-- See ShopService.
	Shop = {
		Items = {},
		Ready = {},
		Boosts = {},
		Deals = { Day = 0, Taken = {} },
		Play = { Day = 0, Seconds = 0, Taken = {} },
		SpunAt = 0,
		Bundle = false,
		Login = { Day = 0, Streak = 0, Owed = 0 }, -- the last day played, how many days in all, and how many of the last presents are unopened
	},

	-- Levels bought, by class and then by TrainingConfig id.
	Training = {},

	-- Trails and auras, by ShopConfig id. Equipped has at most one of each kind.
	Cosmetics = {
		Owned = {},
		Equipped = {},
	},

	Achievements = {},

	Settings = {
		MusicVolume = 0.5,
		SFXVolume = 0.7,
		ReducedEffects = false,
		HideOtherPlayerEffects = false,
		DamageNumbers = true,
		CameraShake = true,
		Notifications = true,
		-- "Normal" | "Fast" | "Skip"
		RollSpeed = "Normal",
	},

	Purchases = {
		-- Gamepass ownership is authoritative from MarketplaceService; this is
		-- a cache so we are not querying on every stat recalculation.
		Gamepasses = {},
		-- Receipt ids already granted, newest last. Capped — see
		-- MaxProcessedReceipts — because this list would otherwise grow forever.
		ProcessedReceipts = {},
		-- Gamepasses, by key, whose price is already in Stats.RobuxSpent.
		Counted = {},
	},

	Tutorial = {
		Completed = false,
		Step = 0,
	},
}

DataSchema.MaxProcessedReceipts = 100

--[[
	version N -> N+1 upgrades. Empty at v1; the machinery is here so the first
	real schema change is a five-line edit rather than a refactor.

	Example for a future v2:
		[1] = function(data)
			data.Currency.Shards = data.Currency.Gems or 0
			data.Currency.Gems = nil
		end,
]]
DataSchema.Migrations = {} :: { [number]: (data: any) -> () }

--[[ A fresh profile. Always a deep copy — never hand out Default itself. ]]
function DataSchema.CreateDefault(): any
	local profile = TableUtil.DeepCopy(DataSchema.Default)
	profile.Meta.CreatedAt = os.time()
	profile.Meta.LastSeenAt = os.time()
	return profile
end

--[[
	Brings saved data up to the current version, then fills in any new fields.

	Returns (profile, migrated) where `migrated` reports whether a version
	upgrade actually ran, so callers can log it.

	Unknown-but-newer data (a player who somehow loaded a future version) is
	left alone rather than downgraded — corrupting forward-versioned data is
	worse than serving it as-is.
]]
function DataSchema.MigrateAndReconcile(data: any): (any, boolean)
	if type(data) ~= "table" then
		return DataSchema.CreateDefault(), false
	end

	local version = tonumber(data.SchemaVersion) or 0
	local migrated = false

	while version < DataSchema.Version do
		local migration = DataSchema.Migrations[version]
		if migration then
			local ok, err = pcall(migration, data)
			if not ok then
				-- A failed migration must not silently corrupt the save. Bail
				-- and let the caller decide (we treat it as a load failure).
				error(string.format("DataSchema: migration v%d failed: %s", version, tostring(err)))
			end
		end

		version += 1
		migrated = true
	end

	data.SchemaVersion = math.max(version, DataSchema.Version)
	TableUtil.Reconcile(data, DataSchema.Default)

	return data, migrated
end

--[[
	Trims the processed-receipt list to its cap, oldest first. Called after each
	successful purchase grant.
]]
function DataSchema.TrimReceipts(profile: any)
	local receipts = profile.Purchases.ProcessedReceipts
	while #receipts > DataSchema.MaxProcessedReceipts do
		table.remove(receipts, 1)
	end
end

return DataSchema
