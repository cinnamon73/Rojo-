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
}

export type Upgrade = {
	Id: string,
	Name: string,
	Blurb: string,
	Max: number,
	Weight: number, -- relative chance of appearing
	Color: Color3,
	-- Useless, so never offered, without this: "Power", "Fire", "Frost", "Shock",
	-- "Grapple" (the class with the hook) or "Ability" (a class without).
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
UpgradeConfig.HealChance = 0.1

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
	}
end

local GUN = Color3.fromRGB(255, 138, 96)
local BODY = Color3.fromRGB(78, 204, 128)
local MOVE = Color3.fromRGB(96, 170, 255)
local POWER = Color3.fromRGB(196, 140, 255)
local FIRE = (ElementConfig.Get("Fire") :: any).Color
local FROST = (ElementConfig.Get("Frost") :: any).Color
local SHOCK = (ElementConfig.Get("Shock") :: any).Color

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
	{ Id = "CritChance", Name = "Keen Eye", Blurb = "+10% critical chance", Max = 7, Weight = 8, Color = GUN,
		Apply = function(s, n) s.CritChance += 10 * n end },
	{ Id = "CritDamage", Name = "Executioner", Blurb = "+50% critical damage", Max = 5, Weight = 6, Color = GUN,
		Apply = function(s, n) s.CritDamage += 0.5 * n end },
	{ Id = "Explode", Name = "Volatile Rounds", Blurb = "+12% chance for hits to explode", Max = 4, Weight = 4, Color = GUN,
		Apply = function(s, n) s.ExplodeChance += 12 * n end },
	{ Id = "Health", Name = "Plate Armour", Blurb = "+30 max health", Max = 6, Weight = 7, Color = BODY,
		Apply = function(s, n) s.MaxHealth += 30 * n end },
	{ Id = "HealOnKill", Name = "Bloodthirst", Blurb = "10% chance to heal 10 on a kill", Max = 4, Weight = 6, Color = BODY,
		Apply = function(s, n) s.HealOnKill += 10 * n end },
	{ Id = "Magnet", Name = "Lodestone", Blurb = "+50% crystal pickup range", Max = 4, Weight = 6, Color = BODY,
		Apply = function(s, n) s.PickupRange += 0.5 * n end },
	{ Id = "MoveSpeed", Name = "Light Boots", Blurb = "+12% move speed", Max = 5, Weight = 7, Color = MOVE,
		Apply = function(s, n) s.MoveSpeed += 0.12 * n end },
	{ Id = "AirJump", Name = "Featherfall", Blurb = "+1 jump in the air", Max = 2, Weight = 4, Color = MOVE,
		Apply = function(s, n) s.AirJumps += n end },
	{ Id = "Grapple", Name = "Winch Motor", Blurb = "+25% grapple pull, +30 range", Max = 4, Weight = 6, Color = MOVE, Needs = "Grapple",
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
	{ Id = "Wildfire", Name = "Wildfire", Blurb = "Enemies that die burning set others alight", Max = 3, Weight = 7, Color = FIRE, Needs = "Fire",
		Apply = function(s, n) s.Wildfire += n end },
	{ Id = "DeepCold", Name = "Deep Cold", Blurb = "Frost slows 10% more", Max = 3, Weight = 7, Color = FROST, Needs = "Frost",
		Apply = function(s, n) s.Slow += 0.1 * n end },
	{ Id = "Shatter", Name = "Shatter", Blurb = "+20% damage to frozen enemies, from anything", Max = 5, Weight = 10, Color = FROST, Needs = "Frost",
		Apply = function(s, n) s.Shatter += 0.2 * n end },
	{ Id = "Conductor", Name = "Conductor", Blurb = "Shocks jump to 1 more enemy", Max = 4, Weight = 8, Color = SHOCK, Needs = "Shock",
		Apply = function(s, n) s.ShockJumps += n end },
	{ Id = "Overcharge", Name = "Overcharge", Blurb = "+15% chance to shock", Max = 4, Weight = 9, Color = SHOCK, Needs = "Shock",
		Apply = function(s, n) s.ShockChance += 15 * n end },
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
