--!strict
--[[
	Bootstrap — client entry point.

	Waits for the server's remote contract, then starts controllers. The client
	owns presentation and input only; it never decides an outcome.

	Profile state arrives via the ProfileUpdated remote and is cached here for
	the UI to read. That cache is a VIEW, not a source of truth — the server can
	contradict it at any time and the client must accept that silently.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")

local Logger = require(Modules.Logger)
local Remotes = require(Modules.Remotes)
local Signal = require(Modules.Signal)

local Config = ReplicatedStorage:WaitForChild("Config")
local ClassConfig = require(Config.ClassConfig)

local log = Logger.new("Client")
local player = Players.LocalPlayer

local Client = {}

--[[ Last profile view pushed by the server, or nil before the first push. ]]
Client.Profile = nil :: any

--[[ Fires with the new profile whenever the server pushes an update. ]]
Client.ProfileChanged = Signal.new()

--[[
	This run's class, guns, powers, upgrades and card offer, as last told by the
	server. Class is nil and Guns empty until a class is picked.
]]
Client.Loadout = {
	Run = 0,
	Class = nil,
	Guns = {},
	Powers = {},
	Upgrades = {},
	Pacts = {},
	Picks = 0,
	Offer = nil,
	Kills = 0,
	Bounties = 0,
	Relics = {},
} :: any
-- Is the class's F ability running? AbilityController says.
Client.Boosted = false
Client.Stats = ClassConfig.Stats(Client.Loadout, false)
Client.LoadoutChanged = Signal.new()

function Client.SetBoosted(on: boolean)
	Client.Boosted = on
	Client.Stats = ClassConfig.Stats(Client.Loadout, on)
end

local function main()
	log:Info("starting client for %s...", player.Name)

	local profileUpdated = Remotes.Get("ProfileUpdated") :: RemoteEvent
	local notify = Remotes.Get("Notify") :: RemoteEvent
	local globalAnnounce = Remotes.Get("GlobalAnnounce") :: RemoteEvent

	profileUpdated.OnClientEvent:Connect(function(profile)
		if type(profile) ~= "table" then
			return
		end

		Client.Profile = profile
		Client.ProfileChanged:Fire(profile)
	end)

	;(Remotes.Get("LoadoutUpdated") :: RemoteEvent).OnClientEvent:Connect(function(loadout)
		if type(loadout) ~= "table" then
			return
		end
		Client.Loadout = loadout
		Client.Stats = ClassConfig.Stats(loadout, Client.Boosted)
		Client.LoadoutChanged:Fire()
	end)

	-- Toasts and the global banner are wired to real UI in Phase 8. Logging
	-- them now means the server side is testable before the UI exists.
	notify.OnClientEvent:Connect(function(payload)
		log:Info("notify: %s", tostring(type(payload) == "table" and payload.Message or payload))
	end)

	globalAnnounce.OnClientEvent:Connect(function(payload)
		log:Info("announce: %s", tostring(type(payload) == "table" and payload.Message or payload))
	end)

	-- Controllers start after the remote wiring above, so nothing races on a
	-- remote that has not replicated yet.
	local Controllers = script.Parent:WaitForChild("Controllers")

	require(Modules.Quality).Start()
	require(Controllers.UIController).Start(Client)
	require(Controllers.AtmosphereController).Start(Client)
	require(Controllers.CameraController).Start()
	require(Controllers.ViewModelController).Start()
	require(Controllers.MovementController).Start(Client)
	require(Controllers.MeleeController).Start()
	require(Controllers.GunController).Start(Client)
	require(Controllers.HitController).Start()
	require(Controllers.UltController).Start()
	require(Controllers.SunfallController).Start()
	require(Controllers.AbilityController).Start(Client)
	require(Controllers.RigController).Start()
	require(Controllers.FXController).Start()
	require(Controllers.PowerController).Start(Client)
	require(Controllers.LairController).Start(Client)
	require(Controllers.EventController).Start()
	require(Controllers.ClassBodyController).Start()
	require(Controllers.LobbyController).Start(Client)
	require(Controllers.RangeController).Start()
	require(Controllers.StoreKit).Start(Client)
	require(Controllers.DifficultyController).Start(Client)
	require(Controllers.TrainingController).Start(Client)
	require(Controllers.CoinShopController).Start()
	require(Controllers.BagController).Start()
	require(Controllers.GiftsController).Start(Client)
	require(Controllers.LoginController).Start(Client)
	require(Controllers.QuestController).Start(Client)
	require(Controllers.WheelController).Start(Client)
	require(Controllers.TreasuryController).Start(Client)
	require(Controllers.CosmeticController).Start()
	require(Controllers.MerchantController).Start()
	require(Controllers.SunController).Start()
	require(Controllers.PetController).Start(Client)
	require(Controllers.HatcheryController).Start(Client)
	require(Controllers.PetMenuController).Start(Client)
	require(Controllers.BuildController).Start(Client)
	require(Controllers.PerkController).Start(Client)
	require(Controllers.ClassShowController).Start(Client)
	require(Controllers.RunHudController).Start(Client)
	require(Controllers.PotionController).Start()
	require(Controllers.PetHudController).Start()
	require(Controllers.BoonController).Start()
	require(Controllers.StatsController).Start(Client)
	require(Controllers.HurtController).Start()
	require(Controllers.DownController).Start()
	require(Controllers.DeathController).Start()
	require(Controllers.MinimapController).Start()
	require(Controllers.GooController).Start()
	require(Controllers.SkullController).Start()
	require(Controllers.ShardController).Start()
	require(Controllers.CircleController).Start()
	require(Controllers.BossController).Start()
	require(Controllers.HordeController).Start()

	log:Info("client ready")
end

local ok, err = pcall(main)
if not ok then
	log:Error("CLIENT BOOTSTRAP FAILED: %s", tostring(err))
	warn(debug.traceback("client bootstrap failed", 2))
end

return nil
