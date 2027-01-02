--!strict
--[[
	ClassConfig — who you are for a run, picked before it starts.

	Each class fights with its own part of the armoury, and is good at it in its
	own way:
	  Scout    one sniper rifle, with no limit to how far it can be upgraded
	  Sheriff  six pistols, the last round of every magazine, and bounties
	  Gunner   the big guns and machines, better the longer they keep firing
	  Warlock  four spell books, stronger for matching or for all differing
	  BloodKnight  pays for shots with health, and is deadliest when nearly dead
	  Jester   one cursed gun, a different one after every reload
	  Zealot   no guns: an axe, and a fire that kills keep burning. Bought with Robux

	Rules say what a class may carry; ask CanCarry, CanCast, MaxGuns, MaxMark and
	MaxOf instead of reading them. Numbers that only need arithmetic are worked
	out in Apply. Whatever has to be done to an enemy is in PerkService.

	ClassConfig.Stats turns a loadout into final numbers. Server and client both
	call it, so what is on screen cannot drift from what the server enforces.
]]

local ElementConfig = require(script.Parent.ElementConfig)
local GunConfig = require(script.Parent.GunConfig)
local PactConfig = require(script.Parent.PactConfig)
local TrainingConfig = require(script.Parent.TrainingConfig)
local UpgradeConfig = require(script.Parent.UpgradeConfig)

type Stats = UpgradeConfig.Stats
type Owned = { { Id: string, Mark: number?, Element: string? } }
type Carried = { Guns: Owned, Powers: Owned, Upgrades: { [string]: number }, Kills: number?, Bounties: number?, Past: { any }? }

export type Ability = {
	Id: string,
	Name: string,
	Blurb: string, -- for the Tab page
	Short: string, -- the same in as few words as can be, for the podium and the start of a run
	During: string?, -- on screen while it lasts
	Cooldown: number, -- 0 when something else keeps time, as the grapple does
	Seconds: number, -- how long its effect lasts
	Boost: ((stats: Stats) -> ())?, -- changes to the numbers while it lasts
}

export type Rules = {
	Guns: { string }, -- the only ones its cards can be
	Powers: { string },
	MaxGuns: number?, -- GunConfig's otherwise
	NoLimit: boolean?, -- Marks never run out, nor do upgrades short of their Ceiling
	Early: boolean?, -- its guns do not wait for their FromWave
	Fill: boolean?, -- two gun cards every time until it has all it can carry
	Trades: boolean?, -- with no room left, a gun card swaps one for another
	Barred: { string }?, -- pacts with this Clash make no sense for it
	Hidden: { string }?, -- upgrades that would do nothing for it
	Cursed: boolean?, -- its gun turns into another with every reload, so it never evolves by card
	Element: string?, -- it has this without any gun of it, so the upgrades for it turn up
}

export type Class = {
	Id: string,
	Name: string,
	Gun: string,
	Color: Color3,
	Passive: string, -- for the picker and the Tab page
	Plays: { string }, -- how to play it, in two short lines
	Rules: Rules,
	Apply: (stats: Stats, carried: Carried) -> (),
	Status: (stats: Stats, carried: Carried) -> string, -- the passive right now, for the Tab page
	Ability: Ability,
	Pass: string?, -- only for who has this gamepass; see MonetizationConfig
	-- How many times more often these cards turn up.
	Favours: { [string]: number },
}

local ClassConfig = {}

ClassConfig.Default = "Scout"
-- Anyone who joins a run and has not picked by then gets their last class, or the default.
ClassConfig.ChooseSeconds = 40

-- Scout: how much harder a shot from the air hits.
local SKYFALL = 0.5
-- And what makes up for having the one gun while others have several.
local LONE_DAMAGE, LONE_RATE = 0.35, 0.3
-- Sheriff: fire rate for every pistol carried, and damage for every bounty.
local RATE_PER_PISTOL = 0.08
local PER_BOUNTY = 0.01
-- Gunner: a full Barrage.
local BARRAGE = 0.8
local ARMOUR = 0.25
-- Warlock: damage for every spell book and every power, and for each of Devotion and
-- Confluence.
local DAMAGE_PER_SPELL = 0.07
local DAMAGE_PER_KIN = 0.05
-- Blood Knight: health for a magazine's worth of shots, health back for a kill, and damage
-- at death's door.
local BLOOD_COST = 12
local DRINK = 4.5
local WRATH = 0.9
-- Jester: how often, in a hundred, the next gun is an evolved one.
local CROOKED = 25
-- And how much harder they hit for each gun waiting for Last Laugh.
local ENCORE = 0.17
-- And what makes up for having the one gun.
local CURSED_RATE = 0.2
-- Zealot: what a swing stops of a blow.
local GUARD = 0.35

ClassConfig.DashSpeed = 95
ClassConfig.DashLift = 16

--[[ Barrage: seconds of firing to fill it, how long a pause costs nothing, and how much
     faster than that it drains afterwards. ]]
ClassConfig.Barrage = { Full = 8, Grace = 1.7, Drain = 2.5 }

--[[ Blood Rush: how many kills it takes to live through it, by the wave. ]]
ClassConfig.RushKills = function(wave: number): number
	return math.min(3 + wave // 3, 11)
end
-- And the share of their health they are left with.
ClassConfig.RushHealth = 0.5

-- The Jester's old guns that come back for Last Laugh: the newest few.
ClassConfig.Troupe = 7

--[[ The Zealot's heat, 0 to 1: what a kill adds, how long it lasts without one, and how
     fast it goes after that. At 1 they are ablaze for Burn seconds, and a swing carries
     Reach times as far. Combo is how long after a cleave the next swing is still the slam.

     Ablaze, each cleave throws a wave of fire ahead, each slam leaves the ground burning, and
     catching fire is a blast round them. Damage is next to one swing, and the ground's is
     for each bite. Long Reach widens all three. ]]
ClassConfig.Heat = {
	Kill = 0.04, Hold = 4, Drain = 0.08, Burn = 7, Reach = 1.2, Combo = 1.3,
	Wave = { Range = 60, Speed = 105, Wide = 8, Damage = 0.5 },
	Ignite = { Radius = 22, Damage = 1.5 },
	Ground = { Radius = 8, Damage = 0.08 },
}

--[[ How warm the guns are, in seconds, after a shot `gap` seconds on from the last. ]]
function ClassConfig.Warm(heat: number, gap: number): number
	local config = ClassConfig.Barrage
	if gap <= config.Grace then
		return math.min(heat + gap, config.Full)
	end
	return math.max(heat - (gap - config.Grace) * config.Drain, 0)
end

local function percent(share: number): string
	return string.format("+%d%%", math.floor(share * 100 + 0.5))
end

local function pistols(guns: Owned): number
	local count = 0
	for _, owned in ipairs(guns) do
		local gun = GunConfig.Get(owned.Id)
		if gun and gun.Pistol then
			count += 1
		end
	end
	return count
end

--========================================================================
-- The Warlock's elements
--========================================================================

-- What books of one element give, by how many there are. Each includes the ones before.
export type Tier = { Count: number, Says: string, Apply: (stats: Stats) -> () }
local tiers: { [string]: { Tier } } = {
	Frost = {
		{ Count = 2, Says = "Frost slows 15% more", Apply = function(s) s.Slow += 0.15 end },
		{ Count = 3, Says = "The frozen burst when they die", Apply = function(s) s.IceBurst = 1 end },
		{ Count = 4, Says = "Blizzard: all around you freezes, and the frozen take 40% more", Apply = function(s) s.Blizzard = 1; s.Shatter += 0.4 end },
	},
	Fire = {
		{ Count = 2, Says = "Burning hurts twice as much", Apply = function(s) s.BurnDamage += 1 end },
		{ Count = 3, Says = "Fire spreads from the dead", Apply = function(s) s.Wildfire += 1 end },
		{ Count = 4, Says = "Inferno: the burning explode as they die, and burning hurts 3 times as much", Apply = function(s) s.Inferno = 1; s.BurnDamage += 1 end },
	},
	Shock = {
		{ Count = 2, Says = "Shocks jump to 2 more", Apply = function(s) s.ShockJumps += 2 end },
		{ Count = 3, Says = "Shocks stun", Apply = function(s) s.Stun = 0.6 end },
		{ Count = 4, Says = "Tempest: lightning falls around you", Apply = function(s) s.Tempest = 1 end },
	},
	Arcane = {
		{ Count = 2, Says = "One more dart a shot", Apply = function(s) s.Darts += 1 end },
		{ Count = 3, Says = "Darts go through 2 enemies", Apply = function(s) s.DartPierce += 2 end },
		{ Count = 4, Says = "Swarm: darts split when they hit", Apply = function(s) s.Swarm = 0.35 end },
	},
}
local PRISM = 0.4
local PRISM_SAYS = "Prismatic: 40% more damage for each extra element on an enemy"
ClassConfig.Elements = { "Fire", "Frost", "Shock", "Arcane" }

function ClassConfig.ElementOf(owned: any): string
	return owned.Element or (GunConfig.Get(owned.Id) :: GunConfig.Gun).Element or "Arcane"
end

local function kin(guns: Owned): ({ [string]: number }, number, number)
	local count: { [string]: number } = {}
	local most, kinds = 0, 0
	for _, owned in ipairs(guns) do
		local element = ClassConfig.ElementOf(owned)
		if not count[element] then
			count[element] = 0
			kinds += 1
		end
		count[element] += 1
		most = math.max(most, count[element])
	end
	return count, most, kinds
end

--[[ How many books of each element, the most of any one, and how many different ones. ]]
ClassConfig.Kin = kin

export type Bond = { Says: string, Color: Color3, On: boolean }

--[[ What a Warlock's books are doing for each other, and the next thing each could. ]]
function ClassConfig.Bonds(carried: Carried): { Bond }
	local list: { Bond } = {}
	local class = ClassConfig.Get((carried :: any).Class)
	if not class or class.Id ~= "Warlock" then
		return list
	end
	local count, _, kinds = kin(carried.Guns)
	for _, element in ipairs(ClassConfig.Elements) do
		local have = count[element] or 0
		local color = (ElementConfig.Get(element) or ElementConfig.Arcane).Color
		for _, tier in ipairs(tiers[element]) do
			if have >= tier.Count then
				table.insert(list, { Says = tier.Says, Color = color, On = true })
			elseif have > 0 then
				local name = (ElementConfig.Get(element) or ElementConfig.Arcane).Name
				table.insert(list, { Says = string.format("%d %s: %s", tier.Count, string.lower(name), tier.Says), Color = color, On = false })
				break
			end
		end
	end
	if kinds == #ClassConfig.Elements then
		table.insert(list, { Says = PRISM_SAYS, Color = Color3.new(1, 1, 1), On = true })
	elseif kinds >= 2 then
		table.insert(list, { Says = "One of each: " .. PRISM_SAYS, Color = Color3.new(1, 1, 1), On = false })
	end
	return list
end

--========================================================================
-- The classes
--========================================================================

local classes: { [string]: Class } = {
	Scout = {
		Id = "Scout", Name = "Scout", Gun = "Marksman", Color = Color3.fromRGB(96, 190, 255),
		Passive = "One rifle that fires 30% faster and hits 35% harder, with no limit to upgrading it. Damage a kill did not need hits the next enemy. 50% harder from the air.",
		Plays = { "One sniper rifle that you can upgrade forever.", "Damage a kill did not need hits the next enemy." },
		Rules = { Guns = { "Marksman" }, Powers = {}, MaxGuns = 1, NoLimit = true, Early = true, Barred = { "Guns" } },
		Apply = function(stats, carried)
			stats.MoveSpeed += 0.15
			stats.AirJumps += 1
			stats.Overkill = true
			stats.Skyfall = SKYFALL
			stats.Damage += LONE_DAMAGE
			stats.FireRate += LONE_RATE
			stats.Damage += stats.Headhunter * (carried.Kills or 0)
		end,
		Status = function(_, carried)
			local mark = carried.Guns[1] and carried.Guns[1].Mark or 1
			local total = 0
			for _, count in pairs(carried.Upgrades) do
				total += count
			end
			return string.format("Mark %d rifle, %d upgrade%s", mark, total, if total == 1 then "" else "s")
		end,
		Ability = {
			Id = "Grapple", Name = "Grapple", Cooldown = 0, Seconds = 0,
			Blurb = "Hold to reel yourself in. Let go to fly on with the speed.",
			Short = "Hook onto anything and swing. Let go to keep the speed.",
		},
		Favours = { Reload = 1.3, Explode = 1.5, Pierce = 1.3 },
	},

	Sheriff = {
		Id = "Sheriff", Name = "Sheriff", Gun = "Revolver", Color = Color3.fromRGB(255, 186, 84),
		Passive = "Six pistols at most, each making all fire 8% faster. A magazine's last round always crits. Kill the Wanted for more damage.",
		Plays = { "Up to six pistols. Each one makes you fire faster.", "A magazine's last round always crits. Kill the Wanted to grow stronger." },
		Rules = { Guns = { "Pistol", "Revolver" }, Powers = {}, MaxGuns = 6 },
		Apply = function(stats, carried)
			stats.FireRate += pistols(carried.Guns) * RATE_PER_PISTOL
			stats.DeadMan = true
			stats.Bounty += PER_BOUNTY
			stats.Damage += stats.Bounty * (carried.Bounties or 0)
		end,
		Status = function(stats, carried)
			local count = carried.Bounties or 0
			return string.format("%d bount%s: %s damage", count, if count == 1 then "y" else "ies", percent(count * stats.Bounty))
		end,
		Ability = {
			Id = "QuickDraw", Name = "Quick Draw", Cooldown = 8, Seconds = 2,
			Blurb = "Dash, reload everything at once, and every shot is a critical hit for 2 seconds.",
			Short = "Dash and reload. Every shot crits for 2 seconds.",
			During = "Every shot is a critical hit",
			Boost = function(stats)
				stats.CritChance = 100
			end,
		},
		Favours = { CritDamage = 2, FireRate = 1.5, Reload = 1.5 },
	},

	Gunner = {
		Id = "Gunner", Name = "Gunner", Gun = "SMG", Color = Color3.fromRGB(140, 230, 120),
		Passive = "Big guns and machines, with 30% bigger magazines. Keep firing to fill Barrage: 80% more damage, and 25% less hurt.",
		Plays = { "Big guns, machines and big magazines.", "Keep firing: it builds up to 80% more damage." },
		Rules = { Guns = { "SMG", "Shotgun", "Rifle", "Launcher" }, Powers = { "Grenade", "Saw" } },
		Apply = function(stats)
			stats.Magazine += 0.3
			stats.Barrage += BARRAGE
			stats.Armour += ARMOUR
		end,
		Status = function(stats)
			return string.format("Full Barrage: %s damage, %d%% less hurt", percent(stats.Barrage), math.floor(stats.Armour * 100 + 0.5))
		end,
		Ability = {
			Id = "Overdrive", Name = "Overdrive", Cooldown = 16, Seconds = 5,
			Blurb = "Fill Barrage and every magazine, then fire 50% faster without using ammo for 5 seconds.",
			Short = "Endless ammo, and faster fire, for 5 seconds.",
			During = "Endless ammo, and firing faster",
			Boost = function(stats)
				stats.FireRate *= 1.5
				stats.FreeAmmo = true
			end,
		},
		Favours = { Rifle = 1.4, Magazine = 2.5 },
	},

	Warlock = {
		Id = "Warlock", Name = "Warlock", Gun = "Seekers", Color = Color3.fromRGB(205, 120, 255),
		Passive = "No guns, only four spell books. Books of one element make each other stronger, and so does one of each.",
		Plays = { "Four spell books instead of guns.", "Match their elements, or carry one of each, for more power." },
		Rules = { Guns = { "Embers", "Winter", "Storms", "Seekers" }, Powers = { "Fireball", "Lightning" },
			MaxGuns = 4, Early = true, Fill = true, Trades = true, Barred = { "Guns" } },
		Apply = function(stats, carried)
			local count, most, kinds = kin(carried.Guns)
			stats.Damage += (#carried.Guns + #carried.Powers) * DAMAGE_PER_SPELL
				+ DAMAGE_PER_KIN * (most * (carried.Upgrades.Devotion or 0) + kinds * (carried.Upgrades.Confluence or 0))
			for element, have in pairs(count) do
				for _, tier in ipairs(tiers[element]) do
					if have >= tier.Count then
						tier.Apply(stats)
					end
				end
			end
			if kinds == #ClassConfig.Elements then
				stats.Prism = PRISM
			end
			local marks = 0
			for _, owned in ipairs(carried.Guns) do
				marks += (owned.Mark or 1) - 1
			end
			stats.SpellPower = 1 + GunConfig.DamagePerMark * marks / math.max(#carried.Guns, 1)
			stats.SpellElements = true
		end,
		Status = function(stats, carried)
			local count, most, kinds = kin(carried.Guns)
			if kinds == #ClassConfig.Elements then
				return "One book of each element"
			end
			for _, element in ipairs(ClassConfig.Elements) do
				if count[element] == most then
					local name = string.lower((ElementConfig.Get(element) or ElementConfig.Arcane).Name)
					return string.format("%d %s book%s", most, name, if most == 1 then "" else "s")
				end
			end
			return ""
		end,
		Ability = {
			Id = "AllSeeing", Name = "All-Seeing", Cooldown = 14, Seconds = 5,
			Blurb = "Reload everything, then every shot from every book finds an enemy by itself for 5 seconds.",
			Short = "Every spell finds an enemy by itself for 5 seconds.",
			During = "Every spell finds an enemy",
			Boost = function(stats)
				stats.Seek = 28
			end,
		},
		Favours = { Recharge = 1.5, Echo = 1.5 },
	},

	BloodKnight = {
		Id = "BloodKnight", Name = "Blood Knight", Gun = "Shotgun", Color = Color3.fromRGB(226, 44, 58),
		Passive = "Never reloads. Shots cost health, though never your last, and kills give it back. The less you have, the harder you hit.",
		Plays = { "You never reload. Shots cost health, and kills give it back.", "The less health you have, the harder you hit." },
		Rules = { Guns = { "Shotgun", "Revolver", "Rifle", "SMG", "Marksman" }, Powers = {}, MaxGuns = 3,
			Hidden = { "Reload" }, Barred = { "Blood" } },
		Apply = function(stats)
			stats.BloodCost = BLOOD_COST * stats.Thrift
			stats.Drink += DRINK
			stats.Wrath += WRATH
		end,
		Status = function(stats)
			return string.format("Up to %s damage near death, %g health a kill", percent(stats.Wrath), stats.Drink)
		end,
		Ability = {
			Id = "BloodRush", Name = "Blood Rush", Cooldown = 18, Seconds = 4,
			Blurb = "For 4 seconds you can't die, and fire 50% faster for free. Kill enough before it ends, or you go down.",
			Short = "For 4 seconds you can't die, and you fire faster. Get the kills it asks for, or you go down.",
			Boost = function(stats)
				stats.FireRate *= 1.5
				stats.FreeAmmo = true
			end,
		},
		Favours = { Magazine = 1.5, Health = 1.5 },
	},

	Jester = {
		Id = "Jester", Name = "Jester", Gun = "Pistol", Color = Color3.fromRGB(84, 236, 200),
		Passive = "One cursed gun. Every reload turns it into another, but its Mark and upgrades stay, and each old one adds 17% damage. Fires 20% faster.",
		Plays = { "Every reload turns your gun into a different one.", "Your old guns wait for Last Laugh. Each one waiting adds damage." },
		Rules = { Guns = GunConfig.Order, Powers = {}, MaxGuns = 1, NoLimit = true, Early = true, Cursed = true, Barred = { "Guns" } },
		Apply = function(stats, carried)
			stats.Crooked += CROOKED
			stats.Encore += ENCORE
			stats.FireRate += CURSED_RATE
			stats.Damage += stats.Encore * #(carried.Past or {})
		end,
		Status = function(stats, carried)
			local count = #(carried.Past or {})
			return string.format("%d gun%s waiting, %d%% chance of an evolved one", count, if count == 1 then "" else "s", math.floor(stats.Crooked + 0.5))
		end,
		Ability = {
			Id = "LastLaugh", Name = "Last Laugh", Cooldown = 14, Seconds = 4,
			Blurb = "For 4 seconds, every gun you've had since the last time fires along with this one.",
			Short = "Your last 7 guns come back and fire with you for 4 seconds.",
			Boost = function(stats)
				stats.FreeAmmo = true
				stats.Damage *= 1 + stats.Curtain
			end,
		},
		Favours = { Reload = 1.5 },
	},

	Zealot = {
		Id = "Zealot", Name = "Zealot", Gun = "SunAxe", Color = Color3.fromRGB(255, 150, 46), Pass = "Zealot",
		Passive = "No guns. An axe that leaps at what you aim at. Kills heat you up: at full heat you burst into flame, and swings throw waves of fire.",
		Plays = { "An axe, and no guns. Aim at an enemy and swing to leap at it.", "Kills heat you up. At full heat, your swings throw waves of fire." },
		Rules = { Guns = { "SunAxe" }, Powers = {}, MaxGuns = 1, NoLimit = true, Element = "Fire",
			Hidden = { "Reload", "Magazine", "Pierce" }, Barred = { "Guns", "Magazines" } },
		Apply = function(stats)
			stats.Guard += GUARD
			stats.MoveSpeed += 0.1
		end,
		Status = function(stats, carried)
			local mark = carried.Guns[1] and carried.Guns[1].Mark or 1
			return string.format("Mark %d axe, %d%% less hurt while you swing", mark, math.floor(math.min(stats.Guard, 0.8) * 100 + 0.5))
		end,
		Ability = {
			Id = "Sunfall", Name = "Sunfall", Cooldown = 15, Seconds = 0,
			Blurb = "Rise to the sun and fall on whatever you look at, anywhere on the map, in a huge blast of fire. Heats you up.",
			Short = "Shoot up to the sun, then fall wherever you look and crash down.",
		},
		Favours = { Health = 1.3, MoveSpeed = 1.3 },
	},
}

ClassConfig.Order = { "Scout", "Sheriff", "Gunner", "Warlock", "BloodKnight", "Jester", "Zealot" }

function ClassConfig.Get(id: any): Class?
	return if type(id) == "string" then classes[id] else nil
end

--========================================================================
-- What a class may have. `loadout` is anything with Class and Pacts, on either side.
--========================================================================

local function rulesOf(loadout: any): any
	local class = ClassConfig.Get(loadout.Class)
	return if class then class.Rules else {}
end

function ClassConfig.CanCarry(loadout: any, gunId: string): boolean
	local only = rulesOf(loadout).Guns
	return not only or table.find(only, GunConfig.BodyOf(gunId)) ~= nil
end

function ClassConfig.CanCast(loadout: any, powerId: string): boolean
	local only = rulesOf(loadout).Powers
	return not only or table.find(only, powerId) ~= nil
end

function ClassConfig.MaxGuns(loadout: any): number
	return math.min(PactConfig.Rule(loadout, "MaxGuns") or math.huge, rulesOf(loadout).MaxGuns or GunConfig.MaxGuns)
end

function ClassConfig.MaxMark(loadout: any): number
	return if rulesOf(loadout).NoLimit then math.huge else GunConfig.MaxMark
end

--[[ Anything else in its Rules. ]]
function ClassConfig.Rule(loadout: any, name: string): any
	return rulesOf(loadout)[name]
end

--[[ How many of an upgrade this class can have: none, if it is another's. ]]
function ClassConfig.MaxOf(loadout: any, upgrade: UpgradeConfig.Upgrade): number
	if upgrade.Class and upgrade.Class ~= loadout.Class then
		return 0
	end
	local hidden = rulesOf(loadout).Hidden
	if hidden and table.find(hidden, upgrade.Id) then
		return 0
	end
	return if rulesOf(loadout).NoLimit then upgrade.Ceiling or math.huge else upgrade.Max
end

--[[
	Everything a loadout adds up to. `boosted` is while the class's ability is
	running.
]]
function ClassConfig.Stats(loadout: { Class: string?, Guns: Owned, Powers: Owned, Upgrades: { [string]: number }, Pacts: { string }?, Training: { [string]: number }?, Kills: number?, Bounties: number?, Past: { any }? }, boosted: boolean): Stats
	local stats = UpgradeConfig.Compute(loadout.Upgrades)
	local class = ClassConfig.Get(loadout.Class)
	if class then
		TrainingConfig.Apply(stats, class.Id, loadout.Training, false)
		class.Apply(stats, loadout)
	end
	PactConfig.Apply(stats, loadout)
	if class then
		TrainingConfig.Apply(stats, class.Id, loadout.Training, true)
	end
	if class and boosted and class.Ability.Boost then
		class.Ability.Boost(stats)
	end
	return stats
end

return ClassConfig
