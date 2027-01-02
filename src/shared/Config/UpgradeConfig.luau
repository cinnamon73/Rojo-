--!strict
--[[
	UpgradeConfig — the cards offered on every level up.

	Upgrades stack and last until the run ends. `Compute` turns a player's
	stacks into the numbers everything else reads.
]]

export type Stats = {
	Damage: number, FireRate: number, Magazine: number, ReloadSpeed: number,
	Pierce: number, CritChance: number, CritDamage: number, ExplodeChance: number,
	MaxHealth: number, HealOnKill: number, PickupRange: number,
	MoveSpeed: number, AirJumps: number,
	GrappleRange: number, GrapplePull: number, GrappleCooldown: number,
	Recharge: number, Area: number, Echo: number, -- powers; see PowerConfig
	BurnDamage: number, Wildfire: number, -- fire; see ElementConfig
	Slow: number, Shatter: number, -- frost
	ShockChance: number, ShockJumps: number, -- shock
	AbilityRecharge: number, FreeAmmo: boolean, -- see ClassConfig
	Seek: number, -- every gun finds enemies within this many degrees
	GunDamage: number, CritBlast: boolean, -- see PactConfig

	-- What only one class has. PerkService acts on most of them.
	-- Scout
	Overkill: boolean, -- damage a kill did not need goes on to the next enemy
	Skyfall: number, -- more damage from a shot taken in the air
	Headhunter: number, -- damage for every kill this run
	LongShot: number, -- damage for every 50 studs to the target
	Ricochet: number, -- enemies a bullet bounces on to
	-- Sheriff
	DeadMan: boolean, LastRound: number, -- the last round of a magazine always crits, for this much more
	Bounty: number, -- damage for each one collected
	BountyHaste: number, -- how much sooner the next is put up
	-- Gunner
	Barrage: number, -- damage once it is full
	Armour: number, -- share of a blow it stops once it is full
	Meltdown: number, -- added to ExplodeChance once it is full, in percent
	-- Warlock; the number is how hard it hits, and 0 is not at all
	Darts: number, DartPierce: number, Swarm: number, Hex: number,
	IceBurst: number, Blizzard: number, Inferno: number,
	Stun: number, Tempest: number, Prism: number,
	SpellPower: number, -- grows with the Marks of the books
	SpellElements: boolean, -- fireballs burn and lightning shocks
	-- Blood Knight
	BloodCost: number, -- health that a magazine's worth of shots costs, instead of ammo
	Thrift: number, -- what that is multiplied by
	Drink: number, -- health from every kill
	Wrath: number, -- damage with no health left; less the more there is
	-- Jester
	Crooked: number, -- chance that the next gun is an evolved one, in percent
	Encore: number, -- damage for every gun waiting for Last Laugh
	Curtain: number, -- damage during Last Laugh
	-- Zealot
	Reach: number, -- how far a swing carries
	Fervour: number, -- how much faster kills heat you up, and how much slower you cool
	Guard: number, -- share of a blow stopped in the middle of a swing
}

export type Upgrade = {
	Id: string,
	Name: string,
	Blurb: string,
	Max: number,
	Ceiling: number?, -- where it stops even for a class with no limits, being no use past it
	Class: string?, -- only ever offered to this one
	Weight: number, -- relative chance of appearing
	Color: Color3,
	-- Useless, so never offered, without this: "Power", "Fire", "Frost", "Shock",
	-- "Arcane" (a book of no element), "Grapple" (the class with the hook) or "Ability" (a class without).
	Needs: string?,
	Apply: (stats: Stats, stacks: number) -> (),
}

local ElementConfig = require(script.Parent.ElementConfig)

local UpgradeConfig = {}

UpgradeConfig.CardsPerOffer = 3
-- Chance that any one card is a gun, or a power. The rest are upgrades.
UpgradeConfig.GunCardChance = 0.32
UpgradeConfig.PowerCardChance = 0.2
-- While there is room, the share of gun cards that are one more gun rather than
-- a higher Mark for one you have.
UpgradeConfig.NewGunShare = 0.65
-- How often a kill heals someone with Bloodthirst. Every kill made them impossible to
-- put down: a wave is a hundred kills.
UpgradeConfig.HealChance = 0.15

function UpgradeConfig.BaseStats(): Stats
	return {
		Damage = 1, FireRate = 1, Magazine = 1, ReloadSpeed = 1,
		Pierce = 0, CritChance = 5, CritDamage = 1, ExplodeChance = 0,
		MaxHealth = 100, HealOnKill = 0, PickupRange = 1,
		MoveSpeed = 1, AirJumps = 1,
		GrappleRange = 170, GrapplePull = 1, GrappleCooldown = 0.8,
		Recharge = 1, Area = 1, Echo = 0,
		BurnDamage = 1, Wildfire = 0, Slow = 0.4, Shatter = 0, ShockChance = 30, ShockJumps = 2,
		AbilityRecharge = 1, FreeAmmo = false, Seek = 0,
		GunDamage = 1, CritBlast = false,
		Overkill = false, Skyfall = 0, Headhunter = 0, LongShot = 0, Ricochet = 0,
		DeadMan = false, LastRound = 0, Bounty = 0, BountyHaste = 1,
		Barrage = 0, Armour = 0, Meltdown = 0,
		Darts = 0, DartPierce = 0, Swarm = 0, Hex = 0,
		IceBurst = 0, Blizzard = 0, Inferno = 0, Stun = 0, Tempest = 0, Prism = 0,
		SpellPower = 1, SpellElements = false,
		BloodCost = 0, Thrift = 1, Drink = 0, Wrath = 0,
		Crooked = 0, Encore = 0, Curtain = 0,
		Reach = 1, Fervour = 1, Guard = 0,
	}
end

local GUN = Color3.fromRGB(255, 138, 96)
local BODY = Color3.fromRGB(78, 204, 128)
local MOVE = Color3.fromRGB(96, 170, 255)
local POWER = Color3.fromRGB(196, 140, 255)
local FIRE = (ElementConfig.Get("Fire") :: any).Color
local FROST = (ElementConfig.Get("Frost") :: any).Color
local SHOCK = (ElementConfig.Get("Shock") :: any).Color
local ARCANE = ElementConfig.Arcane.Color
local SNIPER = Color3.fromRGB(96, 190, 255)
local LAW = Color3.fromRGB(255, 186, 84)
local HEAVY = Color3.fromRGB(140, 230, 120)
local BLOOD = Color3.fromRGB(226, 44, 58)
local FOOL = Color3.fromRGB(84, 236, 200)
local SUN = Color3.fromRGB(255, 150, 46)

local list: { Upgrade } = {
	{ Id = "Damage", Name = "Heavy Rounds", Blurb = "+20% damage", Max = 10, Weight = 10, Color = GUN,
		Apply = function(s, n) s.Damage += 0.20 * n end },
	{ Id = "FireRate", Name = "Hair Trigger", Blurb = "+15% fire rate", Max = 6, Weight = 9, Color = GUN,
		Apply = function(s, n) s.FireRate += 0.15 * n end },
	{ Id = "Magazine", Name = "Deep Pockets", Blurb = "+30% magazine size", Max = 6, Weight = 7, Color = GUN,
		Apply = function(s, n) s.Magazine += 0.30 * n end },
	{ Id = "Reload", Name = "Fast Hands", Blurb = "+25% reload speed", Max = 5, Weight = 7, Color = GUN,
		Apply = function(s, n) s.ReloadSpeed += 0.25 * n end },
	{ Id = "Pierce", Name = "Tungsten Core", Blurb = "Bullets pass through 1 more enemy", Max = 3, Weight = 4, Color = GUN,
		Apply = function(s, n) s.Pierce += n end },
	{ Id = "CritChance", Name = "Keen Eye", Blurb = "+10% critical chance", Max = 7, Ceiling = 10, Weight = 8, Color = GUN,
		Apply = function(s, n) s.CritChance += 10 * n end },
	{ Id = "CritDamage", Name = "Executioner", Blurb = "+50% critical damage", Max = 5, Weight = 6, Color = GUN,
		Apply = function(s, n) s.CritDamage += 0.5 * n end },
	{ Id = "Explode", Name = "Volatile Rounds", Blurb = "+12% chance for hits to explode", Max = 4, Ceiling = 8, Weight = 4, Color = GUN,
		Apply = function(s, n) s.ExplodeChance += 12 * n end },
	{ Id = "Health", Name = "Plate Armour", Blurb = "+30 max health", Max = 6, Weight = 7, Color = BODY,
		Apply = function(s, n) s.MaxHealth += 30 * n end },
	{ Id = "HealOnKill", Name = "Bloodthirst", Blurb = "15% chance to heal 10 on a kill", Max = 4, Weight = 6, Color = BODY,
		Apply = function(s, n) s.HealOnKill += 10 * n end },
	{ Id = "Magnet", Name = "Lodestone", Blurb = "+50% crystal pickup range", Max = 4, Ceiling = 4, Weight = 6, Color = BODY,
		Apply = function(s, n) s.PickupRange += 0.5 * n end },
	{ Id = "MoveSpeed", Name = "Light Boots", Blurb = "+12% move speed", Max = 5, Ceiling = 5, Weight = 7, Color = MOVE,
		Apply = function(s, n) s.MoveSpeed += 0.12 * n end },
	{ Id = "AirJump", Name = "Featherfall", Blurb = "+1 jump in the air", Max = 2, Ceiling = 2, Weight = 4, Color = MOVE,
		Apply = function(s, n) s.AirJumps += n end },
	{ Id = "Grapple", Name = "Winch Motor", Blurb = "+25% grapple pull, +30 range", Max = 4, Ceiling = 4, Weight = 6, Color = MOVE, Needs = "Grapple",
		Apply = function(s, n) s.GrapplePull += 0.25 * n; s.GrappleRange += 30 * n; s.GrappleCooldown *= 0.8 ^ n end },
	{ Id = "Recharge", Name = "Quickening", Blurb = "Spells and arms recharge 15% faster", Max = 6, Weight = 8, Color = POWER, Needs = "Power",
		Apply = function(s, n) s.Recharge += 0.15 * n end },
	{ Id = "Area", Name = "Wide Blast", Blurb = "+15% explosion size", Max = 4, Weight = 6, Color = POWER, Needs = "Power",
		Apply = function(s, n) s.Area += 0.15 * n end },
	{ Id = "Echo", Name = "Echo", Blurb = "Every spell and arm fires one more", Max = 2, Weight = 3, Color = POWER, Needs = "Power",
		Apply = function(s, n) s.Echo += n end },
	{ Id = "Ability", Name = "Quick Thinking", Blurb = "Your F ability recharges 25% faster", Max = 4, Weight = 6, Color = MOVE, Needs = "Ability",
		Apply = function(s, n) s.AbilityRecharge += 0.25 * n end },
	-- Elements. Heavier than most, because they only turn up in a build that wants them.
	{ Id = "Kindling", Name = "Kindling", Blurb = "Burning hurts 35% more", Max = 5, Weight = 10, Color = FIRE, Needs = "Fire",
		Apply = function(s, n) s.BurnDamage += 0.35 * n end },
	{ Id = "Wildfire", Name = "Wildfire", Blurb = "Enemies that die burning set others alight", Max = 3, Ceiling = 3, Weight = 7, Color = FIRE, Needs = "Fire",
		Apply = function(s, n) s.Wildfire += n end },
	{ Id = "DeepCold", Name = "Deep Cold", Blurb = "Frost slows 10% more", Max = 3, Ceiling = 3, Weight = 7, Color = FROST, Needs = "Frost",
		Apply = function(s, n) s.Slow += 0.1 * n end },
	{ Id = "Shatter", Name = "Shatter", Blurb = "+20% damage to frozen enemies, from anything", Max = 5, Weight = 10, Color = FROST, Needs = "Frost",
		Apply = function(s, n) s.Shatter += 0.2 * n end },
	{ Id = "Conductor", Name = "Conductor", Blurb = "Shocks jump to 1 more enemy", Max = 4, Weight = 8, Color = SHOCK, Needs = "Shock",
		Apply = function(s, n) s.ShockJumps += n end },
	{ Id = "Overcharge", Name = "Overcharge", Blurb = "+15% chance to shock", Max = 4, Ceiling = 5, Weight = 9, Color = SHOCK, Needs = "Shock",
		Apply = function(s, n) s.ShockChance += 15 * n end },
	{ Id = "Hex", Name = "Hex", Blurb = "Enemies struck by a dart take 12% more damage from you", Max = 5, Weight = 10, Color = ARCANE, Needs = "Arcane",
		Apply = function(s, n) s.Hex += 0.12 * n end },
	-- One class each.
	{ Id = "Headhunter", Name = "Headhunter", Blurb = "+1% damage for every 40 kills you make this run", Max = 5, Weight = 9, Color = SNIPER, Class = "Scout",
		Apply = function(s, n) s.Headhunter += 0.00025 * n end },
	{ Id = "LongShot", Name = "Long Shot", Blurb = "+15% damage for every 50 studs to the target", Max = 5, Weight = 9, Color = SNIPER, Class = "Scout",
		Apply = function(s, n) s.LongShot += 0.15 * n end },
	{ Id = "Ricochet", Name = "Ricochet", Blurb = "Bullets bounce on to 1 more enemy", Max = 5, Weight = 9, Color = SNIPER, Class = "Scout",
		Apply = function(s, n) s.Ricochet += n end },
	{ Id = "LastRound", Name = "Dead Man's Hand", Blurb = "The last round of a magazine hits 60% harder", Max = 5, Weight = 9, Color = LAW, Class = "Sheriff",
		Apply = function(s, n) s.LastRound += 0.6 * n end },
	{ Id = "Bounty", Name = "Price on Their Head", Blurb = "Every bounty, old and new, is worth half as much again", Max = 5, Weight = 8, Color = LAW, Class = "Sheriff",
		Apply = function(s, n) s.Bounty += 0.005 * n end },
	{ Id = "MostWanted", Name = "Most Wanted", Blurb = "The next bounty is put up 30% sooner", Max = 3, Weight = 6, Color = LAW, Class = "Sheriff",
		Apply = function(s, n) s.BountyHaste += 0.3 * n end },
	{ Id = "Barrage", Name = "Belt Feed", Blurb = "A full Barrage is 20% more damage", Max = 5, Weight = 9, Color = HEAVY, Class = "Gunner",
		Apply = function(s, n) s.Barrage += 0.2 * n end },
	{ Id = "Meltdown", Name = "Meltdown", Blurb = "With a full Barrage, hits explode 6% more often", Max = 4, Weight = 7, Color = HEAVY, Class = "Gunner",
		Apply = function(s, n) s.Meltdown += 6 * n end },
	{ Id = "Armour", Name = "Iron Hide", Blurb = "A full Barrage stops 8% more of every blow", Max = 4, Weight = 7, Color = HEAVY, Class = "Gunner",
		Apply = function(s, n) s.Armour += 0.08 * n end },
	-- These two are counted in ClassConfig, which knows the books.
	{ Id = "Devotion", Name = "Devotion", Blurb = "+5% damage for each book of the element you have most of", Max = 5, Weight = 8, Color = ARCANE, Class = "Warlock",
		Apply = function() end },
	{ Id = "Confluence", Name = "Confluence", Blurb = "+5% damage for each different element among your books", Max = 5, Weight = 8, Color = ARCANE, Class = "Warlock",
		Apply = function() end },
	{ Id = "Feast", Name = "Feast", Blurb = "Every kill gives you 1.5 more health", Max = 4, Weight = 9, Color = BLOOD, Class = "BloodKnight",
		Apply = function(s, n) s.Drink += 1.5 * n end },
	{ Id = "LastBreath", Name = "Last Breath", Blurb = "Up to 25% more damage, the closer you are to death", Max = 5, Weight = 9, Color = BLOOD, Class = "BloodKnight",
		Apply = function(s, n) s.Wrath += 0.25 * n end },
	{ Id = "ThickBlood", Name = "Thick Blood", Blurb = "Shots cost 12% less health", Max = 4, Weight = 7, Color = BLOOD, Class = "BloodKnight",
		Apply = function(s, n) s.Thrift *= 0.88 ^ n end },
	{ Id = "CrookedSmile", Name = "Crooked Smile", Blurb = "Your gun turns into an evolved one 8% more often", Max = 5, Ceiling = 8, Weight = 9, Color = FOOL, Class = "Jester",
		Apply = function(s, n) s.Crooked += 8 * n end },
	{ Id = "Encore", Name = "Encore", Blurb = "+4% damage for every gun waiting for Last Laugh", Max = 5, Weight = 9, Color = FOOL, Class = "Jester",
		Apply = function(s, n) s.Encore += 0.04 * n end },
	{ Id = "CurtainCall", Name = "Curtain Call", Blurb = "Every gun in Last Laugh hits 30% harder", Max = 5, Weight = 7, Color = FOOL, Class = "Jester",
		Apply = function(s, n) s.Curtain += 0.3 * n end },
	{ Id = "Fervour", Name = "Fervour", Blurb = "Kills heat you up 30% faster, and you burn for longer", Max = 4, Ceiling = 6, Weight = 9, Color = SUN, Class = "Zealot",
		Apply = function(s, n) s.Fervour += 0.3 * n end },
	{ Id = "LongReach", Name = "Long Reach", Blurb = "Your swings reach 12% further, and the slam is wider", Max = 4, Ceiling = 6, Weight = 9, Color = SUN, Class = "Zealot",
		Apply = function(s, n) s.Reach += 0.12 * n end },
	{ Id = "Sunplate", Name = "Sunplate", Blurb = "Swinging stops 8% more of every blow", Max = 4, Ceiling = 5, Weight = 7, Color = SUN, Class = "Zealot",
		Apply = function(s, n) s.Guard += 0.08 * n end },
}

local byId: { [string]: Upgrade } = {}
for _, upgrade in ipairs(list) do
	byId[upgrade.Id] = upgrade
end

UpgradeConfig.List = list

function UpgradeConfig.Get(id: any): Upgrade?
	return if type(id) == "string" then byId[id] else nil
end

function UpgradeConfig.Compute(stacks: { [string]: number }): Stats
	local stats = UpgradeConfig.BaseStats()
	for id, count in pairs(stacks) do
		local upgrade = byId[id]
		if upgrade then
			upgrade.Apply(stats, count)
		end
	end
	return stats
end

return UpgradeConfig
