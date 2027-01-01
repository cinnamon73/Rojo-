--!strict
--[[
	HurtService — the one way an enemy hurts a player.

	Two things hang off that. The player is told where it came from, so their
	screen can point at it. And with a friend still standing, a blow that would
	kill puts them down instead: they can only crawl, enemies forget them, and
	anyone who stands close for a moment picks them up. When time runs out, or
	nobody is left standing, they die and respawn as usual.

	A downed character carries these attributes, for every client to draw:
	  Downed       true
	  DownUntil    when time runs out, in server time
	  Revive       how far along being picked up is, 0 to 1
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local RunPhase = require(Modules.RunPhase)
local GameConfig = require(ReplicatedStorage:WaitForChild("Config").GameConfig)
local WaveConfig = require(ReplicatedStorage:WaitForChild("Config").WaveConfig)
local Logger = require(Modules.Logger)
local Remotes = require(Modules.Remotes)

local NetGuard = require(script.Parent.NetGuard)
local StatsService = require(script.Parent.StatsService)

local log = Logger.new("HurtService")
local config = GameConfig.Down

local HurtService = {}

type Prey = { Player: Player, Humanoid: Humanoid }
type Down = { Character: Model, Humanoid: Humanoid, Until: number, Revive: number, At: number }

local downs: { [Player]: Down } = {}
-- Just picked up, so not to be knocked straight down again.
local safeUntil: { [Player]: number } = {}

-- The share of a blow someone shrugs off. PerkService says.
local armour: (Player) -> number = function()
	return 0
end

function HurtService.SetArmour(ask: (Player) -> number)
	armour = ask
end

-- Someone who cannot die just now: a blow stops at their last point of health.
local undying: (Player) -> boolean = function()
	return false
end

function HurtService.SetUndying(ask: (Player) -> boolean)
	undying = ask
end

local savers: { { Ask: (Player) -> boolean, Health: number, Safe: number } } = {}

--[[ Asked when a blow would kill, one after another. True means they live, with this share
     of their health, and nothing hurts them for `safe` seconds. ]]
function HurtService.AddSaver(ask: (Player) -> boolean, health: number, safe: number?)
	table.insert(savers, { Ask = ask, Health = health, Safe = safe or config.SafeSeconds })
end

local function saved(player: Player): (number?, number)
	for _, saver in ipairs(savers) do
		if saver.Ask(player) then
			return saver.Health, saver.Safe
		end
	end
	return nil, 0
end

--[[ Nothing hurts them for this long. ]]
function HurtService.Protect(player: Player, seconds: number)
	safeUntil[player] = math.max(safeUntil[player] or 0, os.clock() + seconds)
end

function HurtService.IsDown(player: Player): boolean
	local down = downs[player]
	return down ~= nil and down.Character == player.Character
end

local function standing(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 or HurtService.IsDown(player) then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function friendStanding(player: Player): boolean
	for _, other in ipairs(RunPhase.Playing()) do
		if other ~= player and standing(other) then
			return true
		end
	end
	return false
end

local function putDown(player: Player, humanoid: Humanoid)
	local character = humanoid.Parent :: Model
	humanoid.Health = 1
	downs[player] = {
		Character = character, Humanoid = humanoid, Until = os.clock() + config.Seconds, Revive = 0, At = os.clock(),
	}
	character:SetAttribute("Revive", 0)
	character:SetAttribute("DownUntil", Workspace:GetServerTimeNow() + config.Seconds)
	character:SetAttribute("Downed", true)
	log:Info("%s is down", player.Name)
end

local function clear(player: Player)
	local down = downs[player]
	downs[player] = nil
	if down and down.Character.Parent then
		down.Character:SetAttribute("Downed", false)
	end
end

local function finish(player: Player)
	local down = downs[player]
	if down then
		clear(player)
		down.Humanoid.Health = 0
	end
end

--[[ The blow that would kill, as far as anything else is concerned: saved, put down or dead. ]]
local function fell(player: Player, humanoid: Humanoid)
	local lives, safe = saved(player)
	if lives then
		humanoid.Health = humanoid.MaxHealth * lives
		safeUntil[player] = os.clock() + safe
	elseif friendStanding(player) then
		putDown(player, humanoid)
	else
		humanoid.Health = 0
	end
end

--[[ Ends someone's luck with no enemy to blame. See Blood Rush. ]]
function HurtService.Fell(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 and not HurtService.IsDown(player) then
		fell(player, humanoid)
	end
end

--[[ `from` is where the blow came from, for the marker on the player's screen. ]]
function HurtService.Hurt(prey: Prey, amount: number, from: Vector3)
	local player, humanoid = prey.Player, prey.Humanoid
	if humanoid.Health <= 0 or HurtService.IsDown(player) or os.clock() < (safeUntil[player] or 0) then
		return
	end
	amount *= WaveConfig.Difficulty.Hurt * (1 - math.clamp(armour(player), 0, 0.8))
	local share = amount / math.max(humanoid.MaxHealth, 1)
	if amount >= humanoid.Health and undying(player) then
		humanoid.Health = math.min(humanoid.Health, 1)
	elseif amount >= humanoid.Health then
		fell(player, humanoid)
	else
		humanoid:TakeDamage(amount)
	end
	local remote = Remotes.Get("CombatEvent") :: RemoteEvent
	remote:FireClient(player, { Kind = "Hurt", From = from, Share = share })
end

local function step(dt: number)
	local now = os.clock()
	for player, down in pairs(table.clone(downs)) do
		if down.Character ~= player.Character or down.Humanoid.Health <= 0 then
			clear(player) -- respawned, or fell out of the world
			continue
		end
		if now >= down.Until or not friendStanding(player) then
			finish(player)
			continue
		end
		-- The stock character heals slowly. Not while down.
		down.Humanoid.Health = 1

		local root = down.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local helpers: { Player } = {}
		for _, friend in ipairs(Players:GetPlayers()) do
			local other = friend ~= player and standing(friend)
			if root and other and (other.Position - root.Position).Magnitude <= config.Radius then
				table.insert(helpers, friend)
			end
		end
		local helped = #helpers > 0
		if helped then
			-- Time stops while someone is helping.
			down.Until += dt
			down.Character:SetAttribute("DownUntil", Workspace:GetServerTimeNow() + down.Until - now)
		end
		local before = down.Revive
		down.Revive = math.clamp(before + (if helped then dt / config.ReviveSeconds else -dt), 0, 1)
		if down.Revive >= 1 then
			clear(player)
			safeUntil[player] = now + config.SafeSeconds
			down.Humanoid.Health = down.Humanoid.MaxHealth * config.Health
			for _, friend in ipairs(helpers) do
				StatsService.Count(friend, "Revives")
			end
			log:Info("%s is back up", player.Name)
		elseif down.Revive ~= before then
			down.Character:SetAttribute("Revive", down.Revive)
		end
	end
end

local started = false

function HurtService.Start()
	if started then
		return
	end
	started = true

	-- For anyone who would rather respawn than wait. The short wait stops a key
	-- already being pressed from ending it at once.
	NetGuard.OnEvent("GiveUpRequest", function(player: Player)
		local down = downs[player]
		if down and os.clock() - down.At >= config.GiveUpAfter then
			finish(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		downs[player] = nil
		safeUntil[player] = nil
	end)
	task.spawn(function()
		while true do
			step(task.wait(0.1))
		end
	end)
	log:Info("started")
end

return HurtService
