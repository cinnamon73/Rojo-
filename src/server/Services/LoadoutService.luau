--!strict
--[[
	LoadoutService — what each player is carrying this run.

	A run starts with no class and no gun; picking a class gives both. Guns, powers, upgrades, ammo and the cards waiting to be picked. All of it is run
	state: it lives here in memory, resets when a run ends, and is never saved.

	The client predicts firing and reloading so they feel instant, but the ammo
	count and fire-rate clock that decide whether a shot is real are these ones.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local GameConfig = require(Config.GameConfig)
local ClassConfig = require(Config.ClassConfig)
local ElementConfig = require(Config.ElementConfig)
local GunConfig = require(Config.GunConfig)
local PowerConfig = require(Config.PowerConfig)
local UpgradeConfig = require(Config.UpgradeConfig)
local WaveConfig = require(Config.WaveConfig)
local Logger = require(Modules.Logger)
local Remotes = require(Modules.Remotes)

local CharacterService = require(script.Parent.CharacterService)
local NetGuard = require(script.Parent.NetGuard)

local log = Logger.new("LoadoutService")
local random = Random.new()

local LoadoutService = {}

--[[
	Kind "Gun"      one more gun, Id says which
	Kind "Mark"     raises the gun in Slot, whose Id is included for the picture
	Kind "Power"    a new power, or the next Mark of one you have
	Kind "Upgrade"  one more stack
]]
export type Card = { Kind: string, Id: string, Mark: number?, Slot: number?, Element: string? }

type Gun = {
	Id: string,
	Element: string?,
	Mark: number,
	Ammo: number,
	NextShotAt: number,
	ReloadEndsAt: number?,
}

type State = {
	Run: number,
	Class: string?, -- nil until picked
	BoostUntil: number, -- the ability is running
	AbilityReadyAt: number,
	Guns: { Gun }, -- in the order they were taken; the index is the gun's slot
	Powers: { { Id: string, Mark: number } },
	Upgrades: { [string]: number },
	Stats: UpgradeConfig.Stats,
	Picks: number,
	Offer: { Card }?,
	Kills: number,
}

local states: { [Player]: State } = {}
local runNumber = 1
-- The current wave, which decides which guns can appear.
local waveReached = 0
-- One level for the whole team.
local level = 1
local experience = 0

-- How far ahead of its own fire-rate clock a player may run. Absorbs shots
-- that left on time but arrived bunched together.
local BURST_SLACK = 0.25
-- An ability lasts this much longer here, for shots still on their way when it
-- ends on the player's screen, and is ready this much earlier.
local BOOST_SLACK = 0.25

-- Guns and elements you already carry turn up more, so a build can come together.
local OWNED_GUN = 1.6
local OWNED_ELEMENT = 3

-- Each player's class in their last run, for when they do not pick.
local lastClass: { [Player]: string } = {}

--========================================================================
-- State
--========================================================================

local function numbersOf(state: State, gun: Gun): any
	return GunConfig.Resolve(GunConfig.Get(gun.Id) :: GunConfig.Gun, gun.Mark, state.Stats)
end

local function recompute(state: State)
	state.Stats = ClassConfig.Stats(state :: any, os.clock() < state.BoostUntil)
end

local function addGun(state: State, id: string, element: string?)
	local config = GunConfig.Get(id) :: GunConfig.Gun
	local gun: Gun = { Id = id, Element = config.Element or element, Mark = 1, Ammo = 0, NextShotAt = 0, ReloadEndsAt = nil }
	table.insert(state.Guns, gun)
	recompute(state) -- some classes count guns
	gun.Ammo = numbersOf(state, gun).Magazine
end

local function push(player: Player)
	local state = states[player]
	if not state then
		return
	end

	local guns = {}
	for slot, gun in ipairs(state.Guns) do
		guns[slot] = { Id = gun.Id, Mark = gun.Mark, Element = gun.Element }
	end
	local remote = Remotes.Get("LoadoutUpdated") :: RemoteEvent
	remote:FireClient(player, {
		Run = state.Run,
		Class = state.Class,
		Guns = guns,
		Powers = state.Powers,
		Upgrades = state.Upgrades,
		Picks = state.Picks,
		Offer = state.Offer,
		Kills = state.Kills,
	})
end

local function fresh(): State
	return {
		Run = runNumber,
		Class = nil,
		BoostUntil = 0,
		AbilityReadyAt = 0,
		Guns = {},
		Powers = {},
		Upgrades = {},
		Stats = UpgradeConfig.BaseStats(),
		Picks = 0,
		Offer = nil,
		Kills = 0,
	}
end

--[[ The one gun other players see in your hand: the latest you took. ]]
local function showGun(player: Player, state: State)
	local gun = state.Guns[#state.Guns]
	if gun then
		CharacterService.EquipGun(player, gun.Id, gun.Element)
	end
end

local function applyHealth(player: Player, refill: boolean)
	local state = states[player]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not state or not humanoid or humanoid.Health <= 0 then
		return
	end

	local gained = math.max(state.Stats.MaxHealth - humanoid.MaxHealth, 0)
	humanoid.MaxHealth = state.Stats.MaxHealth
	humanoid.Health = if refill then humanoid.MaxHealth else math.min(humanoid.Health + gained, humanoid.MaxHealth)
end

function LoadoutService.GetStats(player: Player): UpgradeConfig.Stats?
	local state = states[player]
	return if state then state.Stats else nil
end

--[[ Every living power a player has, for PowerService. ]]
function LoadoutService.GetPowers(player: Player): { { Id: string, Mark: number } }
	local state = states[player]
	return if state then state.Powers else {}
end

function LoadoutService.GetKills(player: Player): number
	local state = states[player]
	return if state then state.Kills else 0
end

--========================================================================
-- Cards
--========================================================================

local function powerOf(state: State, id: string): any
	for _, power in ipairs(state.Powers) do
		if power.Id == id then
			return power
		end
	end
	return nil
end

--[[ One of `list`, each as likely as `weigh` says. ]]
local function pickOne(list: { any }, weigh: ((any) -> number)?): any
	local total = 0
	for _, item in ipairs(list) do
		total += if weigh then weigh(item) else 1
	end
	local roll = random:NextNumber() * total
	for _, item in ipairs(list) do
		roll -= if weigh then weigh(item) else 1
		if roll <= 0 then
			return item
		end
	end
	return list[#list]
end

local function carries(state: State, key: string, value: string): boolean
	for _, gun in ipairs(state.Guns) do
		if (gun :: any)[key] == value then
			return true
		end
	end
	return false
end

--[[ Is an upgrade any use to this player yet? See UpgradeConfig's Needs. ]]
local function useful(state: State, needs: string?): boolean
	if not needs then
		return true
	elseif needs == "Power" then
		return #state.Powers > 0
	elseif needs == "Grapple" or needs == "Ability" then
		local class = ClassConfig.Get(state.Class)
		return class ~= nil and (class.Ability.Id == "Grapple") == (needs == "Grapple")
	end
	return carries(state, "Element", needs)
end

--[[
	Three different cards. The first offer of a run always holds a gun, and
	there is always a power on offer until you own one, so bad luck never hides
	half of the game.
]]
local function rollOffer(state: State): { Card }
	local class = ClassConfig.Get(state.Class) :: ClassConfig.Class
	local offer: { Card } = {}
	local used: { [string]: boolean } = {}

	local function newGun(): Card?
		if #state.Guns >= GunConfig.MaxGuns then
			return nil
		end
		local list: { Card } = {}
		for _, id in ipairs(GunConfig.Order) do
			-- Another of one you already have is allowed, and so is a second
			-- starter, but not as the very first card of a run.
			local dull = id == class.Gun and #state.Guns == 1
			if waveReached >= (GunConfig.Get(id) :: GunConfig.Gun).FromWave and not dull and not used["Gun" .. id] then
				table.insert(list, { Kind = "Gun", Id = id, Mark = 1 })
			end
		end
		local card = pickOne(list, function(card)
			local element = (GunConfig.Get(card.Id) :: GunConfig.Gun).Element
			return (class.Favours[card.Id] or 1)
				* (if carries(state, "Id", card.Id) then OWNED_GUN else 1)
				* (if element and carries(state, "Element", element) then OWNED_GUN else 1)
		end)
		if card then
			card.Element = (GunConfig.Get(card.Id) :: GunConfig.Gun).Element
			local ordinary = not (GunConfig.Get(card.Id) :: GunConfig.Gun).Book
			if ordinary and waveReached >= GunConfig.ElementFromWave and random:NextNumber() < GunConfig.ElementChance then
				card.Element = pickOne(ElementConfig.Order, function(element)
					return if carries(state, "Element", element) then OWNED_ELEMENT else 1
				end)
			end
		end
		return card
	end

	local function mark(): Card?
		local list: { Card } = {}
		for slot, gun in ipairs(state.Guns) do
			if gun.Mark < GunConfig.MaxMark and not used["Mark" .. gun.Id] then
				table.insert(list, { Kind = "Mark", Id = gun.Id, Mark = gun.Mark + 1, Slot = slot, Element = gun.Element })
			end
		end
		return pickOne(list, function(card)
			return class.Favours[card.Id] or 1
		end)
	end

	local function gunCard(): Card?
		if random:NextNumber() < UpgradeConfig.NewGunShare then
			return newGun() or mark()
		end
		return mark() or newGun()
	end

	local function powerCard(): Card?
		local list: { Card } = {}
		for _, id in ipairs(PowerConfig.Order) do
			local owned = powerOf(state, id)
			if not used["Power" .. id] and (not owned or owned.Mark < PowerConfig.MaxMark) then
				table.insert(list, { Kind = "Power", Id = id, Mark = if owned then owned.Mark + 1 else 1 })
			end
		end
		return pickOne(list)
	end

	local function upgradeCard(): Card?
		local list: { UpgradeConfig.Upgrade } = {}
		for _, upgrade in ipairs(UpgradeConfig.List) do
			if (state.Upgrades[upgrade.Id] or 0) < upgrade.Max
				and not used["Upgrade" .. upgrade.Id]
				and useful(state, upgrade.Needs)
			then
				table.insert(list, upgrade)
			end
		end
		local upgrade = pickOne(list, function(upgrade)
			return upgrade.Weight * (class.Favours[upgrade.Id] or 1)
		end)
		return if upgrade then { Kind = "Upgrade", Id = upgrade.Id } else nil
	end

	for slot = 1, UpgradeConfig.CardsPerOffer do
		local card: Card?
		if slot == 1 and #state.Guns == 1 then
			card = newGun()
		elseif slot == 2 and #state.Powers == 0 and #state.Guns > 1 then
			card = powerCard()
		else
			local roll = random:NextNumber()
			if roll < UpgradeConfig.GunCardChance then
				card = gunCard()
			elseif roll < UpgradeConfig.GunCardChance + UpgradeConfig.PowerCardChance then
				card = powerCard()
			else
				card = upgradeCard()
			end
		end
		-- Whatever was rolled may have run out; anything is better than a gap.
		card = card or upgradeCard() or gunCard() or powerCard()
		if card then
			used[card.Kind .. card.Id] = true
			table.insert(offer, card)
		end
	end
	return offer
end

local function refreshOffer(state: State)
	if state.Class and state.Picks > 0 and not state.Offer then
		local offer = rollOffer(state)
		if #offer > 0 then
			state.Offer = offer
		else
			state.Picks = 0 -- everything is maxed; there is nothing to offer
		end
	end
end

function LoadoutService.GrantPicks(player: Player, count: number)
	local state = states[player]
	if not state then
		return
	end
	state.Picks += count
	refreshOffer(state)
	push(player)
end

function LoadoutService.Pick(player: Player, index: any)
	local state = states[player]
	if not state or not state.Offer or state.Picks <= 0 or type(index) ~= "number" then
		return
	end
	local card = state.Offer[index]
	if not card then
		return
	end

	state.Offer = nil
	state.Picks -= 1

	if card.Kind == "Gun" then
		if #state.Guns < GunConfig.MaxGuns then
			addGun(state, card.Id, card.Element)
			showGun(player, state)
		end
	elseif card.Kind == "Mark" then
		state.Guns[card.Slot :: number].Mark += 1
	elseif card.Kind == "Power" then
		local owned = powerOf(state, card.Id)
		if owned then
			owned.Mark += 1
		else
			table.insert(state.Powers, { Id = card.Id, Mark = 1 })
			recompute(state) -- the Warlock counts powers
		end
	else
		state.Upgrades[card.Id] = (state.Upgrades[card.Id] or 0) + 1
		recompute(state)
		applyHealth(player, false)
	end

	log:Info("%s took %s %s%s", player.Name, card.Kind, card.Id, if card.Element then " " .. card.Element else "")
	refreshOffer(state)
	push(player)
end

--========================================================================
-- Firing and reloading
--========================================================================

-- Slightly early, so a shot fired the instant the client's bar fills is never
-- refused because its packet travelled faster than the one before.
local function startReload(gun: Gun, shot: any, now: number)
	gun.ReloadEndsAt = now + math.max(shot.ReloadTime * 0.88 - 0.08, 0)
end

--[[
	Spends one round of the gun in `slot`, or returns nil if this shot is not
	allowed. Returns the gun's id, its resolved numbers, the player's stats and
	the gun's element, for CombatService to roll with.
]]
function LoadoutService.TryShoot(player: Player, slot: any): (string?, any, UpgradeConfig.Stats?, string?)
	local state = states[player]
	local gun = state and type(slot) == "number" and state.Guns[slot]
	if not state or not gun then
		return nil, nil, nil
	end

	local shot = numbersOf(state, gun)
	local now = os.clock()

	if gun.ReloadEndsAt then
		if now < gun.ReloadEndsAt then
			return nil, nil, nil
		end
		gun.Ammo = shot.Magazine
		gun.ReloadEndsAt = nil
	end

	if gun.Ammo <= 0 or gun.NextShotAt - now > BURST_SLACK then
		return nil, nil, nil
	end

	gun.NextShotAt = math.max(gun.NextShotAt, now) + shot.Interval * 0.97
	if not state.Stats.FreeAmmo then
		gun.Ammo -= 1
		if gun.Ammo <= 0 then
			startReload(gun, shot, now)
		end
	end
	return gun.Id, shot, state.Stats, gun.Element
end

--[[ Every gun that is not full. Empty ones have already started. ]]
local function reload(player: Player)
	local state = states[player]
	if not state then
		return
	end
	local now = os.clock()
	for _, gun in ipairs(state.Guns) do
		local shot = numbersOf(state, gun)
		if not gun.ReloadEndsAt and gun.Ammo < shot.Magazine then
			startReload(gun, shot, now)
		end
	end
end

--========================================================================
-- Classes
--========================================================================

local function fillMagazines(state: State)
	for _, gun in ipairs(state.Guns) do
		gun.Ammo = numbersOf(state, gun).Magazine
		gun.ReloadEndsAt = nil
	end
end

function LoadoutService.PickClass(player: Player, id: any)
	local state = states[player]
	local class = ClassConfig.Get(id)
	if not state or state.Class or not class then
		return
	end
	state.Class = class.Id
	lastClass[player] = class.Id
	addGun(state, class.Gun)
	applyHealth(player, true)
	showGun(player, state)
	log:Info("%s is a %s", player.Name, class.Id)
	refreshOffer(state)
	push(player)
end

--[[ Picks for someone who does not, so one idle player cannot hold up a run. ]]
local function chooseLater(player: Player, state: State)
	task.delay(ClassConfig.ChooseSeconds, function()
		if states[player] == state then
			LoadoutService.PickClass(player, lastClass[player] or ClassConfig.Default)
		end
	end)
end

--[[ Has everyone here picked a class? ]]
function LoadoutService.EveryoneReady(): boolean
	local any = false
	for _, state in pairs(states) do
		if not state.Class then
			return false
		end
		any = true
	end
	return any
end

--[[
	The F ability: fill every magazine, then different numbers for a while. The
	dash that goes with some of them is the client's, like all movement.
]]
local function useAbility(player: Player)
	local state = states[player]
	local class = state and ClassConfig.Get(state.Class)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not state or not class or not class.Ability.Boost or not humanoid or humanoid.Health <= 0 then
		return
	end
	local now = os.clock()
	if now < state.AbilityReadyAt - BOOST_SLACK then
		return
	end
	state.AbilityReadyAt = math.max(state.AbilityReadyAt, now) + class.Ability.Cooldown / state.Stats.AbilityRecharge
	state.BoostUntil = now + class.Ability.Seconds + BOOST_SLACK
	recompute(state)
	fillMagazines(state)
	task.delay(class.Ability.Seconds + BOOST_SLACK + 0.02, function()
		recompute(state)
	end)
end

--[[ Called on every kill. Healing goes to whoever got the credit. ]]
function LoadoutService.OnKill(player: Player)
	local state = states[player]
	if not state then
		return
	end
	state.Kills += 1

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 and state.Stats.HealOnKill > 0 then
		humanoid.Health = math.min(humanoid.Health + state.Stats.HealOnKill, humanoid.MaxHealth)
	end
end

--========================================================================
-- Runs
--========================================================================

local function needed(): number
	return WaveConfig.ExperienceFor(level, #Players:GetPlayers())
end

local function showLevel()
	local runState = ReplicatedStorage:FindFirstChild("RunState")
	if runState then
		runState:SetAttribute("Level", level)
		runState:SetAttribute("Experience", experience)
		runState:SetAttribute("ExperienceNeeded", needed())
	end
end

--[[ Crystals were picked up. Shared, so everyone levels together. ]]
function LoadoutService.AddExperience(amount: number)
	experience += amount
	local gained = 0
	while experience >= needed() do
		experience -= needed()
		level += 1
		gained += 1
	end
	showLevel()
	if gained > 0 then
		for player in pairs(states) do
			LoadoutService.GrantPicks(player, gained)
		end
	end
end

--[[ Decides which guns can turn up on cards. ]]
function LoadoutService.SetWave(wave: number)
	waveReached = wave
end

--[[ Wipes everyone back to nothing, to pick a class again, and respawns them. ]]
function LoadoutService.ResetRun()
	runNumber += 1
	waveReached = 0
	level = 1
	experience = 0
	showLevel()
	for _, player in ipairs(Players:GetPlayers()) do
		if states[player] then
			local state = fresh()
			states[player] = state
			chooseLater(player, state)
			push(player)
			task.spawn(function()
				player:LoadCharacter()
			end)
		end
	end
end

local started = false

function LoadoutService.Start()
	if started then
		return
	end
	started = true

	-- Everyone drops straight in. There is no menu in front of the first spawn.
	Players.CharacterAutoLoads = true
	Players.RespawnTime = GameConfig.Movement.RespawnSeconds

	local function join(player: Player)
		if states[player] then
			return
		end
		local state = fresh()
		-- Joining late still means a fair share of cards.
		state.Picks = level - 1
		states[player] = state
		chooseLater(player, state)
		push(player)
	end

	Players.PlayerAdded:Connect(join)
	for _, player in ipairs(Players:GetPlayers()) do
		join(player)
		-- Anyone who beat this script into the server was not auto-spawned.
		if not player.Character then
			task.spawn(function()
				player:LoadCharacter()
			end)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		lastClass[player] = nil
	end)

	CharacterService.CharacterReady:Connect(function(player: Player)
		join(player)
		local state = states[player]
		applyHealth(player, true)
		showGun(player, state)
		-- A fresh life starts with every magazine full, on both sides.
		fillMagazines(state)
	end)

	NetGuard.OnEvent("ReloadRequest", reload)
	NetGuard.OnEvent("PickRequest", LoadoutService.Pick)
	NetGuard.OnEvent("ClassRequest", LoadoutService.PickClass)
	NetGuard.OnEvent("AbilityRequest", useAbility)

	log:Info("started (%d guns, %d powers, %d upgrades)", #GunConfig.Order, #PowerConfig.Order, #UpgradeConfig.List)
end

return LoadoutService
