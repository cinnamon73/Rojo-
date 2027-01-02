--!strict
--[[
	LoadoutService — what each player is carrying this run.

	A run starts with no class and no gun; picking a class gives both. Guns, powers, upgrades, ammo and the cards waiting to be picked. All of it is run
	state: it lives here in memory, resets when a run ends, and is never saved.

	The client predicts firing and reloading so they feel instant, but the ammo
	count and fire-rate clock that decide whether a shot is real are these ones.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local RunPhase = require(Modules.RunPhase)
local Config = ReplicatedStorage:WaitForChild("Config")

local BoonConfig = require(Config.BoonConfig)
local GameConfig = require(Config.GameConfig)
local ClassConfig = require(Config.ClassConfig)
local ElementConfig = require(Config.ElementConfig)
local EvolutionConfig = require(Config.EvolutionConfig)
local GunConfig = require(Config.GunConfig)
local PactConfig = require(Config.PactConfig)
local PowerConfig = require(Config.PowerConfig)
local TrainingConfig = require(Config.TrainingConfig)
local UpgradeConfig = require(Config.UpgradeConfig)
local WaveConfig = require(Config.WaveConfig)
local Logger = require(Modules.Logger)
local Remotes = require(Modules.Remotes)
local Signal = require(Modules.Signal)

local CharacterService = require(script.Parent.CharacterService)
local DataService = require(script.Parent.DataService)
local HurtService = require(script.Parent.HurtService)
local NetGuard = require(script.Parent.NetGuard)
local PassService = require(script.Parent.PassService)
local QuestService = require(script.Parent.QuestService)

local log = Logger.new("LoadoutService")
local random = Random.new()

local LoadoutService = {}

--[[ Fires (player, ability id, stage, where): "Use" when one begins, and "Land" when a leap is
     over. PerkService does what numbers cannot. ]]
LoadoutService.Ability = Signal.new()

--[[
	Kind "Gun"      one more gun, Id says which
	Kind "Mark"     raises the gun in Slot, whose Id is included for the picture
	Kind "Swap"     turns the book in Slot into another, and keeps its Mark
	Kind "Evolve"   turns the gun in Slot into Id; see EvolutionConfig
	Kind "Power"    a new power, or the next Mark of one you have
	Kind "Upgrade"  one more stack
	Kind "Pact"     see PactConfig. These come on cards of their own, before the rest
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
	Pacts: { string },
	PactsDue: number, -- still to be offered
	Training: { [string]: number }, -- the class's own, from the profile
	Stats: UpgradeConfig.Stats,
	Picks: number,
	Offer: { Card }?,
	Kills: number,
	Bounties: number, -- see PerkService
	Rerolls: number, -- offers swapped this run
	-- The Jester's: guns since the last Last Laugh, and those firing in this one. Their
	-- slots come after the gun in Guns.
	Past: { { Id: string, Element: string? } },
	Laugh: { Gun },
}

local states: { [Player]: State } = {}
local runNumber = 1
-- The current wave, which decides which guns can appear.
local waveReached = 0
-- One level for the whole team.
local level = 1
local experience = 0
-- Extra from potions, and the part of a point that is still owed. See ShopService.
local bonus, owed = 0, 0
-- Relics are the team's as well. See LairService.
local relics: { string } = {}

-- How far ahead of its own fire-rate clock a player may run. Absorbs shots
-- that left on time but arrived bunched together.
local BURST_SLACK = 0.25
-- An ability lasts this much longer here, for shots still on their way when it
-- ends on the player's screen, and is ready this much earlier.
local BOOST_SLACK = 0.25

-- Guns and elements you already carry turn up more, so a build can come together.
local OWNED_GUN = 1.6
local OWNED_ELEMENT = 3
-- Once a Warlock has all their books, the share of gun cards that are a trade.
local TRADE_SHARE = 0.35
-- And until those books are all alike or all different, how often there is one on top of that.
local UNFINISHED_TRADE = 0.85
-- Kills between working out a Headhunter's damage again.
local HEADS = 5

-- In the lobby, where a class can be changed as often as you like.
local classesOpen = false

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
	local gun: Gun = { Id = id, Element = config.Element or PactConfig.Rule(state, "Element") or element, Mark = 1, Ammo = 0, NextShotAt = 0, ReloadEndsAt = nil }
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
	local laugh = {}
	for index, gun in ipairs(state.Laugh) do
		laugh[index] = { Id = gun.Id, Mark = gun.Mark, Element = gun.Element }
	end
	local remote = Remotes.Get("LoadoutUpdated") :: RemoteEvent
	remote:FireClient(player, {
		Run = state.Run,
		Class = state.Class,
		Guns = guns,
		Powers = state.Powers,
		Upgrades = state.Upgrades,
		Pacts = state.Pacts,
		Training = state.Training,
		Picks = state.Picks,
		Offer = state.Offer,
		Kills = state.Kills,
		Bounties = state.Bounties,
		Relics = relics,
		Past = state.Past,
		Laugh = laugh,
	})

	-- What other players see on this one. See RigController.
	local powers = {}
	for index, power in ipairs(state.Powers) do
		powers[index] = power.Id
	end
	local seen = table.clone(guns)
	table.move(laugh, 1, #laugh, #seen + 1, seen)
	player:SetAttribute("Rig", HttpService:JSONEncode({
		Run = state.Run, Guns = seen, Powers = powers, Upgrades = state.Upgrades, Relics = relics,
	}))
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
		Pacts = {},
		PactsDue = 0,
		Training = {},
		Stats = UpgradeConfig.BaseStats(),
		Picks = 0,
		Offer = nil,
		Kills = 0,
		Bounties = 0,
		Rerolls = 0,
		Past = {},
		Laugh = {},
	}
end

--[[ The gun other players see in your right hand. RigController draws the rest. ]]
local function showGun(player: Player, state: State)
	local gun = state.Guns[1]
	CharacterService.WearClass(player, state.Class) -- first, because it moves the hand
	if gun then
		CharacterService.EquipGun(player, gun.Id, gun.Element, #state.Guns == 1)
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

function LoadoutService.GetClass(player: Player): string?
	local state = states[player]
	return state and state.Class
end

function LoadoutService.GetWave(): number
	return waveReached
end

--[[ The numbers of the gun in a slot as it is now, and its element. ]]
function LoadoutService.Numbers(player: Player, slot: number): (any, string?)
	local state = states[player]
	local gun = state and state.Guns[slot]
	if not state or not gun then
		return nil, nil
	end
	return numbersOf(state, gun), gun.Element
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
	elseif needs == "Arcane" and not ClassConfig.Rule(state, "Cursed") then
		for _, gun in ipairs(state.Guns) do
			if (GunConfig.Get(gun.Id) :: GunConfig.Gun).Book and not gun.Element then
				return true
			end
		end
		return false
	end
	local only = PactConfig.Rule(state, "Element")
	if ClassConfig.Rule(state, "Cursed") then
		return needs == only -- any other comes and goes with the gun
	elseif ClassConfig.Rule(state, "Element") then
		return needs == (only or ClassConfig.Rule(state, "Element"))
	end
	return carries(state, "Element", needs)
end

--[[
	Three different cards. The first offer of a run always holds a gun, and
	there is always a power on offer until you own one, so bad luck never hides
	half of the game. A class that has only the one gun, or no powers, goes without. `old` are cards not to deal again if it can be helped.
]]
local function rollOffer(state: State, old: { Card }?): { Card }
	local class = ClassConfig.Get(state.Class) :: ClassConfig.Class
	local offer: { Card } = {}
	local used: { [string]: boolean } = {}
	for _, card in ipairs(old or {}) do
		used[card.Kind .. card.Id] = true
	end

	--[[ How much more a card is wanted for being half of an evolution. ]]
	local function partner(id: string): number
		if class.Rules.Cursed then
			return 1
		end
		local gun = EvolutionConfig.WaitingFor(id, state)
		local from = math.min(EvolutionConfig.PartnerFromMark, EvolutionConfig.MarkFor(state) - 1)
		return if gun and gun.Mark >= from then EvolutionConfig.PartnerWeight else 1
	end

	local function evolution(): Card?
		if class.Rules.Cursed then
			return nil
		end
		local list: { Card } = {}
		for slot, gun in ipairs(state.Guns) do
			if EvolutionConfig.IsReady(gun, state) then
				local into = (EvolutionConfig.For(gun.Id) :: EvolutionConfig.Evolution).Id
				table.insert(list, { Kind = "Evolve", Id = into, Slot = slot, Element = gun.Element })
			end
		end
		return pickOne(list)
	end

	local function newGun(): Card?
		if #state.Guns >= ClassConfig.MaxGuns(state) then
			return nil
		end
		local only = PactConfig.Rule(state, "Element")
		local list: { Card } = {}
		for _, id in ipairs(GunConfig.Order) do
			-- Another of one you already have is allowed, and so is a second
			-- starter, but not as the very first card of a run.
			local dull = id == class.Gun and #state.Guns == 1 and not class.Rules.Fill
			local element = (GunConfig.Get(id) :: GunConfig.Gun).Element
			if only and element and element ~= only then
				continue -- a book of something else
			end
			if not ClassConfig.CanCarry(state, id) then
				continue
			end
			if (class.Rules.Early or waveReached >= (GunConfig.Get(id) :: GunConfig.Gun).FromWave) and not dull and not used["Gun" .. id] then
				table.insert(list, { Kind = "Gun", Id = id, Mark = 1 })
			end
		end
		local card = pickOne(list, function(card)
			local element = (GunConfig.Get(card.Id) :: GunConfig.Gun).Element
			if class.Rules.Fill then
				return 1 -- these are the choice that makes the build, so it is an even one
			end
			return (class.Favours[card.Id] or 1)
				* (if carries(state, "Id", card.Id) then OWNED_GUN else 1)
				* (if element and carries(state, "Element", element) then OWNED_GUN else 1)
		end)
		if card then
			card.Element = (GunConfig.Get(card.Id) :: GunConfig.Gun).Element
			local ordinary = not (GunConfig.Get(card.Id) :: GunConfig.Gun).Book
			if only and not card.Element then
				card.Element = only
			elseif ordinary and waveReached >= GunConfig.ElementFromWave and random:NextNumber() < GunConfig.ElementChance then
				card.Element = pickOne(ElementConfig.Order, function(element)
					return if carries(state, "Element", element) then OWNED_ELEMENT else 1
				end)
			end
		end
		return card
	end

	local function mark(): Card?
		if PactConfig.Rule(state, "NoMarks") then
			return nil
		end
		local list: { Card } = {}
		for slot, gun in ipairs(state.Guns) do
			if gun.Mark < ClassConfig.MaxMark(state) and not used["Mark" .. gun.Id] then
				table.insert(list, { Kind = "Mark", Id = gun.Id, Mark = gun.Mark + 1, Slot = slot, Element = gun.Element })
			end
		end
		return pickOne(list, function(card)
			-- A gun you have been building keeps coming, or eight of them would
			-- share the Marks out and none would ever get anywhere.
			return (class.Favours[GunConfig.BodyOf(card.Id)] or 1) * (card.Mark :: number) ^ 1.5
		end)
	end

	-- With four books there is no room for a fifth, only for changing your mind: towards
	-- the element you have most of, or the one missing from a full set.
	local function trade(): Card?
		if not class.Rules.Trades or #state.Guns < ClassConfig.MaxGuns(state) then
			return nil
		end
		local only = PactConfig.Rule(state, "Element")
		local count, _, kinds = ClassConfig.Kin(state.Guns)
		local list: { Card } = {}
		for _, id in ipairs(class.Rules.Guns) do
			local element = (GunConfig.Get(id) :: GunConfig.Gun).Element
			if only and element and element ~= only or used["Swap" .. id] then
				continue
			end
			local into = element or only or "Arcane"
			local have = count[into] or 0
			-- The book it costs is the one doing least, and an evolved one only if it must be.
			local worst, least = nil, math.huge
			for slot, gun in ipairs(state.Guns) do
				local of = count[ClassConfig.ElementOf(gun)]
				local score = of * 10 + gun.Mark + (if (GunConfig.Get(gun.Id) :: GunConfig.Gun).Base then 15 else 0)
				if ClassConfig.ElementOf(gun) ~= into
					and (of <= have or have == 0 and of >= 2 and kinds == #ClassConfig.Elements - 1) and score < least
				then
					worst, least = slot, score
				end
			end
			if worst then
				table.insert(list, { Kind = "Swap", Id = id, Slot = worst, Mark = state.Guns[worst].Mark, Element = element or only })
			end
		end
		return pickOne(list, function(card)
			return 1 + (count[card.Element or "Arcane"] or 0) ^ 2
		end)
	end

	--[[ Has a Warlock all their books, but neither four alike nor one of each? ]]
	local function unfinished(): boolean
		local _, most, kinds = ClassConfig.Kin(state.Guns)
		local all = ClassConfig.MaxGuns(state)
		return class.Rules.Trades == true and #state.Guns >= all and most < all and kinds < all
	end

	local function gunCard(): Card?
		if #state.Guns >= ClassConfig.MaxGuns(state) and random:NextNumber() < TRADE_SHARE then
			return trade() or mark()
		end
		if random:NextNumber() < UpgradeConfig.NewGunShare then
			return newGun() or mark()
		end
		return mark() or newGun()
	end

	local function powerCard(): Card?
		local list: { Card } = {}
		for _, id in ipairs(PowerConfig.Order) do
			local owned = powerOf(state, id)
			if ClassConfig.CanCast(state, id) and not used["Power" .. id] and (not owned or owned.Mark < PowerConfig.MaxMark) then
				table.insert(list, { Kind = "Power", Id = id, Mark = if owned then owned.Mark + 1 else 1 })
			end
		end
		return pickOne(list, function(card)
			return partner(card.Id)
		end)
	end

	local function upgradeCard(): Card?
		local list: { UpgradeConfig.Upgrade } = {}
		for _, upgrade in ipairs(UpgradeConfig.List) do
			if (state.Upgrades[upgrade.Id] or 0) < ClassConfig.MaxOf(state, upgrade)
				and not used["Upgrade" .. upgrade.Id]
				and useful(state, upgrade.Needs)
				and not PactConfig.Hidden(state, upgrade.Id)
			then
				table.insert(list, upgrade)
			end
		end
		local upgrade = pickOne(list, function(upgrade)
			return upgrade.Weight * (class.Favours[upgrade.Id] or 1) * partner(upgrade.Id)
		end)
		return if upgrade then { Kind = "Upgrade", Id = upgrade.Id } else nil
	end

	for slot = 1, UpgradeConfig.CardsPerOffer do
		local card: Card?
		local evolved = slot == 1 and evolution()
		if evolved then
			card = evolved
		elseif class.Rules.Fill and slot <= 2 and #state.Guns < ClassConfig.MaxGuns(state) then
			card = newGun()
		elseif class.Rules.Fill and #state.Guns < ClassConfig.MaxGuns(state) then
			-- Two new guns are enough to choose from.
			card = if random:NextNumber() < UpgradeConfig.GunCardChance then mark() else upgradeCard()
		elseif slot == 2 and unfinished() and random:NextNumber() < UNFINISHED_TRADE then
			card = trade()
		elseif slot == 1 and #state.Guns == 1 and ClassConfig.MaxGuns(state) > 1 then
			card = newGun()
		elseif slot == 2 and #state.Powers == 0 and #state.Guns > 1 and #class.Rules.Powers > 0 then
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
	return if old and #offer < UpgradeConfig.CardsPerOffer then rollOffer(state) else offer
end

local function refreshOffer(state: State)
	if state.Class and state.PactsDue > 0 and not state.Offer then
		local books = {}
		for _, gun in ipairs(state.Guns) do
			local element = (GunConfig.Get(gun.Id) :: GunConfig.Gun).Element
			if element and not ClassConfig.Rule(state, "Cursed") then
				table.insert(books, element)
			end
		end
		local offer = {}
		for _, pact in ipairs(PactConfig.Offer(state.Pacts, books, random, (ClassConfig.Get(state.Class) :: ClassConfig.Class).Rules.Barred)) do
			table.insert(offer, { Kind = "Pact", Id = pact.Id })
		end
		state.Offer = offer
	end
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

--[[ Swaps the cards waiting to be picked. False if there are none, or this was done enough. ]]
function LoadoutService.Reroll(player: Player, most: number): boolean
	local state = states[player]
	if not state or not state.Offer or state.Offer[1].Kind == "Pact" or state.Rerolls >= most then
		return false
	end
	state.Rerolls += 1
	state.Offer = rollOffer(state, state.Offer)
	push(player)
	return true
end

--[[ Holds a player to a pact from now on. ]]
local function agree(player: Player, state: State, id: string)
	table.insert(state.Pacts, id)
	local most = ClassConfig.MaxGuns(state)
	if #state.Guns > most then
		-- The best ones stay, in the order they were taken.
		local ranked = table.clone(state.Guns)
		table.sort(ranked, function(a, b)
			local better = a.Mark + (if (GunConfig.Get(a.Id) :: any).Base then 10 else 0)
			local other = b.Mark + (if (GunConfig.Get(b.Id) :: any).Base then 10 else 0)
			if better ~= other then
				return better > other
			end
			return (table.find(state.Guns, a) :: number) < (table.find(state.Guns, b) :: number)
		end)
		local kept = {}
		for _, gun in ipairs(state.Guns) do
			if (table.find(ranked, gun) :: number) <= most then
				table.insert(kept, gun)
			end
		end
		state.Guns = kept
	end
	local element = PactConfig.Rule(state, "Element")
	for _, gun in ipairs(state.Guns) do
		if element and not (GunConfig.Get(gun.Id) :: GunConfig.Gun).Element then
			gun.Element = element
		end
	end
	for _, gun in ipairs(state.Past) do
		gun.Element = element or gun.Element
	end
	recompute(state)
	for _, gun in ipairs(state.Guns) do
		gun.Ammo = math.min(gun.Ammo, numbersOf(state, gun).Magazine)
	end
	applyHealth(player, false)
	showGun(player, state)
end

function LoadoutService.Pick(player: Player, index: any)
	local state = states[player]
	if not state or not state.Offer or type(index) ~= "number" then
		return
	end
	local card = state.Offer[index]
	if not card then
		return
	end

	state.Offer = nil
	if card.Kind == "Pact" then
		state.PactsDue -= 1
	else
		state.Picks -= 1
	end

	if card.Kind == "Pact" then
		agree(player, state, card.Id)
	elseif card.Kind == "Gun" then
		for _ = 1, math.min(if PactConfig.Rule(state, "DoubleGuns") then 2 else 1, ClassConfig.MaxGuns(state) - #state.Guns) do
			addGun(state, card.Id, card.Element)
			showGun(player, state)
		end
	elseif card.Kind == "Mark" then
		state.Guns[card.Slot :: number].Mark += 1
		recompute(state) -- the Warlock's storms count Marks
	elseif card.Kind == "Evolve" or card.Kind == "Swap" then
		local gun = state.Guns[card.Slot :: number]
		gun.Id = card.Id
		if card.Kind == "Swap" then
			gun.Element = card.Element
		end
		recompute(state) -- the Warlock counts elements
		gun.Ammo = numbersOf(state, gun).Magazine
		gun.ReloadEndsAt = nil
		showGun(player, state)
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

--[[ What the Jester's gun turns into: anything but what it is, and now and then an
     evolved one. ]]
local function conjure(state: State, from: string): (string, string?)
	local only = PactConfig.Rule(state, "Element")
	local list = {}
	for _, id in ipairs(GunConfig.Order) do
		local element = (GunConfig.Get(id) :: GunConfig.Gun).Element
		if id ~= GunConfig.BodyOf(from) and not (only and element and element ~= only) then
			table.insert(list, id)
		end
	end
	local id: string = pickOne(list)
	if random:NextNumber() * 100 < state.Stats.Crooked then
		id = (EvolutionConfig.For(id) :: EvolutionConfig.Evolution).Id
	end
	local gun = GunConfig.Get(id) :: GunConfig.Gun
	local element = gun.Element or only
	if not element and not gun.Book and waveReached >= GunConfig.ElementFromWave and random:NextNumber() < GunConfig.ElementChance then
		element = pickOne(ElementConfig.Order)
	end
	return id, element
end

--[[ At the end of a reload the Jester's gun becomes another. Nothing else ends it: their
     screen waits to be told what it is. ]]
local function curse(player: Player, state: State, gun: Gun)
	local due = gun.ReloadEndsAt
	if not due or not ClassConfig.Rule(state, "Cursed") then
		return
	end
	task.delay(math.max(due - os.clock(), 0), function()
		if states[player] ~= state or state.Guns[1] ~= gun or gun.ReloadEndsAt ~= due then
			return -- filled some other way since
		end
		table.insert(state.Past, { Id = gun.Id, Element = gun.Element })
		if #state.Past > ClassConfig.Troupe then
			table.remove(state.Past, 1)
		end
		gun.Id, gun.Element = conjure(state, gun.Id)
		recompute(state) -- Encore counts them
		gun.Ammo = numbersOf(state, gun).Magazine
		gun.ReloadEndsAt = nil
		CharacterService.EquipGun(player, gun.Id, gun.Element, true)
		push(player)
	end)
end

--[[ A Blood Knight's shot. It never takes their last point of health. ]]
local function bleed(player: Player, cost: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 1 then
		humanoid.Health = math.max(humanoid.Health - cost, 1)
	end
end

--[[
	Spends one round of the gun in `slot`, or returns nil if this shot is not
	allowed. Returns the gun's id, its resolved numbers, the player's stats and
	the gun's element, for CombatService to roll with.
]]
function LoadoutService.TryShoot(player: Player, slot: any): (string?, any, UpgradeConfig.Stats?, string?)
	local state = states[player]
	local gun = state and type(slot) == "number" and (state.Guns[slot] or state.Laugh[slot - #state.Guns])
	if not state or not gun then
		return nil, nil, nil
	end

	local shot = numbersOf(state, gun)
	local now = os.clock()

	if gun.ReloadEndsAt then
		if now < gun.ReloadEndsAt or ClassConfig.Rule(state, "Cursed") then
			return nil, nil, nil
		end
		gun.Ammo = shot.Magazine
		gun.ReloadEndsAt = nil
	end

	if gun.Ammo <= 0 or gun.NextShotAt - now > BURST_SLACK then
		return nil, nil, nil
	end

	gun.NextShotAt = math.max(gun.NextShotAt, now) + shot.Interval * 0.97
	local free = state.Stats.FreeAmmo or BoonConfig.On("EndlessPowder", BoonConfig.Slack)
	if state.Stats.BloodCost > 0 then
		if not free then
			bleed(player, state.Stats.BloodCost / shot.Magazine)
		end
	elseif not free and (ClassConfig.Rule(state, "Cursed") or not (GunConfig.Get(gun.Id) :: GunConfig.Gun).Endless) then
		-- A Jester's always runs out, or it could never turn into another.
		gun.Ammo -= 1
		if gun.Ammo <= 0 then
			shot.Last = true -- see the Sheriff
			startReload(gun, shot, now)
			curse(player, state, gun)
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
			curse(player, state, gun)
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

--[[ Every gun anyone has, full at once. ]]
function LoadoutService.FillAll()
	for _, state in pairs(states) do
		fillMagazines(state)
	end
end

--[[ In Studio, TrainAsk on RunState is how far everything is trained, and touches no save. ]]
local function trainingOf(player: Player, class: string?): { [string]: number }
	local runState = RunService:IsStudio() and ReplicatedStorage:FindFirstChild("RunState")
	local ask = runState and runState:GetAttribute("TrainAsk") :: number?
	if ask and class then
		local levels = {}
		for _, skill in ipairs(TrainingConfig.For(class)) do
			levels[skill.Id] = ask
		end
		return levels
	end
	local profile = DataService.Get(player)
	return table.clone(profile and class and profile.Training[class] or {})
end

--[[ Their training changed, or has only now been loaded. ]]
function LoadoutService.Retrain(player: Player)
	local state = states[player]
	if state and state.Class then
		state.Training = trainingOf(player, state.Class)
		recompute(state)
		applyHealth(player, classesOpen)
		if classesOpen then
			fillMagazines(state)
		end
		push(player)
	end
end

function LoadoutService.PickClass(player: Player, id: any)
	local state = states[player]
	local class = ClassConfig.Get(id)
	if not state or not class or state.Class and (not (classesOpen or player:GetAttribute("Waiting")) or state.Class == class.Id) then
		return
	elseif class.Pass and not PassService.Has(player, class.Pass) then
		return
	end
	state.Guns = {} -- whatever another class had, if this is the lobby
	state.Past, state.Laugh = {}, {}
	state.Offer = nil -- its cards may be for those guns
	state.Class = class.Id
	state.Training = trainingOf(player, class.Id)
	lastClass[player] = class.Id
	addGun(state, class.Gun)
	applyHealth(player, true)
	showGun(player, state)
	log:Info("%s is a %s", player.Name, class.Id)
	refreshOffer(state)
	push(player)
end

--[[ Picks for someone who does not, so nobody who joins one stands there without a gun. ]]
local function chooseLater(player: Player, state: State)
	task.delay(ClassConfig.ChooseSeconds, function()
		if states[player] == state and not state.Class and not classesOpen then
			LoadoutService.PickClass(player, lastClass[player] or ClassConfig.Default)
		end
	end)
end

--[[ Until CloseClasses, anyone can change class as often as they like. They start as
     whatever they were last time. ]]
function LoadoutService.OpenClasses()
	classesOpen = true
	for player, state in pairs(states) do
		if not state.Class and lastClass[player] then
			LoadoutService.PickClass(player, lastClass[player])
		end
	end
end

--[[ Anyone still without one gets their last, or the default. ]]
function LoadoutService.CloseClasses()
	classesOpen = false
	for player, state in pairs(states) do
		if not state.Class then
			LoadoutService.PickClass(player, lastClass[player] or ClassConfig.Default)
		end
	end
end

--[[
	The F ability: fill every magazine, then different numbers for a while. The
	dash that goes with some of them is the client's, like all movement, and so is the
	Zealot's Sunfall, which says where it is coming down, and when it has.
]]
local function useAbility(player: Player, stage: any, at: any)
	local state = states[player]
	local class = state and ClassConfig.Get(state.Class)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not state or not class or class.Ability.Cooldown <= 0 or not humanoid or humanoid.Health <= 0 or HurtService.IsDown(player) then
		return
	end
	if stage == "Dive" or stage == "Steer" or stage == "Land" then
		LoadoutService.Ability:Fire(player, class.Ability.Id, stage, at)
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
	if class.Ability.Id == "LastLaugh" then
		for _, past in ipairs(state.Past) do
			local gun: Gun = { Id = past.Id, Element = past.Element, Mark = state.Guns[1].Mark, Ammo = 1, NextShotAt = 0, ReloadEndsAt = nil }
			table.insert(state.Laugh, gun)
		end
		push(player)
	end
	LoadoutService.Ability:Fire(player, class.Ability.Id, "Use")
	if class.Ability.Seconds > 0 then
		player:SetAttribute("Using", class.Ability.Id) -- so everyone else can see it
	end
	task.delay(class.Ability.Seconds + BOOST_SLACK + 0.02, function()
		if os.clock() >= state.BoostUntil then
			player:SetAttribute("Using", nil)
		end
		if #state.Laugh > 0 and states[player] == state then
			state.Laugh, state.Past = {}, {}
			push(player)
		end
		recompute(state)
	end)
end

--[[ Called on every kill. Healing goes to whoever got the credit. ]]
function LoadoutService.OnKill(player: Player, elite: boolean?)
	local state = states[player]
	if not state then
		return
	end
	state.Kills += 1
	if state.Stats.Headhunter > 0 and state.Kills % HEADS == 0 then
		recompute(state)
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or HurtService.IsDown(player) then
		return
	end
	local heal = state.Stats.Drink
	if state.Stats.HealOnKill > 0 and math.random() < UpgradeConfig.HealChance then
		heal += state.Stats.HealOnKill
	end
	if elite and not PactConfig.Hidden(state, "HealOnKill") then -- a pact can say kills never heal
		heal += humanoid.MaxHealth * WaveConfig.EliteHeal
	end
	if heal > 0 then
		humanoid.Health = math.min(humanoid.Health + heal, humanoid.MaxHealth)
	end
end

--[[ A Sheriff got the one they were after. `heal` is a share of their health. ]]
function LoadoutService.AddBounty(player: Player, heal: number)
	local state = states[player]
	if not state then
		return
	end
	state.Bounties += 1
	recompute(state)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 and not HurtService.IsDown(player) and not PactConfig.Hidden(state, "HealOnKill") then
		humanoid.Health = math.min(humanoid.Health + humanoid.MaxHealth * heal, humanoid.MaxHealth)
	end
	push(player)
end

--========================================================================
-- Runs
--========================================================================

local function needed(): number
	return WaveConfig.ExperienceFor(level, math.max(RunPhase.TeamSize(), 1))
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
	owed += amount * bonus
	local extra = math.floor(owed)
	owed -= extra
	experience += amount + extra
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
			QuestService.Count(player, "Levels", gained)
		end
	end
end

--[[ The team levels this much faster until the run ends. False once there is enough of it. ]]
function LoadoutService.AddExperienceBonus(share: number, most: number): boolean
	if bonus + share > most + 0.001 then
		return false
	end
	bonus += share
	return true
end

function LoadoutService.HasRelic(id: string): boolean
	return table.find(relics, id) ~= nil
end

--[[ The whole team has it from now until the run ends. ]]
function LoadoutService.GiveRelic(id: string)
	if not table.find(relics, id) then
		table.insert(relics, id)
		for player in pairs(states) do
			push(player)
		end
	end
end

--[[ Decides which guns can turn up on cards. ]]
function LoadoutService.SetWave(wave: number)
	local due = PactConfig.DueBy(wave) - PactConfig.DueBy(waveReached)
	waveReached = wave
	if due > 0 then
		for player, state in pairs(states) do
			state.PactsDue += due
			refreshOffer(state)
			push(player)
		end
	end
end

--[[ Wipes everyone back to nothing, to pick a class again, and respawns them. ]]
function LoadoutService.ResetRun()
	runNumber += 1
	waveReached = 0
	level = 1
	experience = 0
	bonus, owed = 0, 0
	relics = {}
	showLevel()
	for _, player in ipairs(Players:GetPlayers()) do
		if states[player] then
			local state = fresh()
			states[player] = state
			chooseLater(player, state)
			push(player)
			-- Someone who never left the island can carry on with what they were doing.
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if not player:GetAttribute("Waiting") or not humanoid or humanoid.Health <= 0 then
				task.spawn(function()
					player:LoadCharacter()
				end)
			end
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
		state.PactsDue = PactConfig.DueBy(waveReached)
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

	DataService.ProfileLoaded:Connect(LoadoutService.Retrain)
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
