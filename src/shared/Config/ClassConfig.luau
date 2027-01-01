--!strict
--[[
	ClassConfig — who you are for a run, picked before it starts.

	A class is a starting gun, a passive that rewards building one way, and what
	F does. Nothing is locked: any class can carry any gun. The passive and the
	cards that turn up a little more often are what pull a run in a direction.

	ClassConfig.Stats turns a loadout into final numbers. Server and client both
	call it, so what is on screen cannot drift from what the server enforces.
]]

local GunConfig = require(script.Parent.GunConfig)
local PactConfig = require(script.Parent.PactConfig)
local TrainingConfig = require(script.Parent.TrainingConfig)
local UpgradeConfig = require(script.Parent.UpgradeConfig)

type Stats = UpgradeConfig.Stats
type Owned = { { Id: string } }
type Carried = { Guns: Owned, Powers: Owned }

export type Ability = {
	Id: string,
	Name: string,
	Blurb: string,
	Cooldown: number, -- 0 when something else keeps time, as the grapple does
	Seconds: number, -- how long its effect lasts
	Boost: ((stats: Stats) -> ())?, -- changes to the numbers while it lasts
}

export type Class = {
	Id: string,
	Name: string,
	Gun: string,
	Color: Color3,
	Passive: string, -- for the picker
	Apply: (stats: Stats, carried: Carried) -> (),
	Status: (stats: Stats, carried: Carried) -> string, -- the passive right now, for the HUD
	Ability: Ability,
	-- How many times more often these cards turn up.
	Favours: { [string]: number },
}

local ClassConfig = {}

ClassConfig.Default = "Scout"
-- Anyone who joins a run and has not picked by then gets their last class, or the default.
ClassConfig.ChooseSeconds = 40

-- Scout: damage gained for every 1% of extra move speed.
local DAMAGE_PER_SPEED = 0.01
-- Sheriff: fire rate for every pistol carried.
local RATE_PER_PISTOL = 0.15
-- Gunner: rounds, over all magazines together, for each 1% of damage.
local ROUNDS_PER_DAMAGE = 4
-- Warlock: damage for every spell book and every power.
local DAMAGE_PER_SPELL = 0.1

ClassConfig.DashSpeed = 95
ClassConfig.DashLift = 16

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

local function spells(carried: Carried): number
	local count = #carried.Powers
	for _, owned in ipairs(carried.Guns) do
		local gun = GunConfig.Get(owned.Id)
		if gun and gun.Book then
			count += 1
		end
	end
	return count
end

local function rounds(stats: Stats, guns: Owned): number
	local total = 0
	for _, owned in ipairs(guns) do
		local gun = GunConfig.Get(owned.Id)
		if gun then
			total += math.floor(gun.Magazine * stats.Magazine + 0.5)
		end
	end
	return total
end

local classes: { [string]: Class } = {
	Scout = {
		Id = "Scout", Name = "Scout", Gun = "Pistol", Color = Color3.fromRGB(96, 190, 255),
		Passive = "15% faster, with an extra jump in the air. Every 1% of extra speed is 1% more damage.",
		Apply = function(stats)
			stats.MoveSpeed += 0.15
			stats.AirJumps += 1
			stats.Damage += (stats.MoveSpeed - 1) * 100 * DAMAGE_PER_SPEED
		end,
		Status = function(stats)
			local speed = stats.MoveSpeed - 1
			return string.format("%s speed: %s damage", percent(speed), percent(speed * 100 * DAMAGE_PER_SPEED))
		end,
		Ability = {
			Id = "Grapple", Name = "Grapple", Cooldown = 0, Seconds = 0,
			Blurb = "Hold to reel yourself in. Let go to fly on with the speed.",
		},
		Favours = { MoveSpeed = 2.5, AirJump = 1.5, Grapple = 2 },
	},

	Sheriff = {
		Id = "Sheriff", Name = "Sheriff", Gun = "Revolver", Color = Color3.fromRGB(255, 186, 84),
		Passive = "Every pistol you carry makes all your guns fire 15% faster.",
		Apply = function(stats, carried)
			stats.FireRate += pistols(carried.Guns) * RATE_PER_PISTOL
		end,
		Status = function(_, carried)
			local count = pistols(carried.Guns)
			return string.format("%d pistol%s: %s fire rate", count, if count == 1 then "" else "s", percent(count * RATE_PER_PISTOL))
		end,
		Ability = {
			Id = "QuickDraw", Name = "Quick Draw", Cooldown = 6, Seconds = 2,
			Blurb = "Dash, reload everything at once, and every shot is a critical hit for 2 seconds.",
			Boost = function(stats)
				stats.CritChance = 100
			end,
		},
		Favours = { Pistol = 3, Revolver = 3, CritDamage = 2, FireRate = 1.5 },
	},

	Gunner = {
		Id = "Gunner", Name = "Gunner", Gun = "SMG", Color = Color3.fromRGB(140, 230, 120),
		Passive = "30% bigger magazines. Every 4 rounds you can hold, over all your guns, is 1% more damage.",
		Apply = function(stats, carried)
			stats.Magazine += 0.3
			stats.Damage += rounds(stats, carried.Guns) / ROUNDS_PER_DAMAGE / 100
		end,
		Status = function(stats, carried)
			local total = rounds(stats, carried.Guns)
			return string.format("%d rounds: %s damage", total, percent(total / ROUNDS_PER_DAMAGE / 100))
		end,
		Ability = {
			Id = "Overdrive", Name = "Overdrive", Cooldown = 16, Seconds = 5,
			Blurb = "Reload everything, then fire 50% faster without using ammo for 5 seconds.",
			Boost = function(stats)
				stats.FireRate *= 1.5
				stats.FreeAmmo = true
			end,
		},
		Favours = { SMG = 2.5, Rifle = 1.8, Embers = 1.8, Magazine = 2.5 },
	},

	Warlock = {
		Id = "Warlock", Name = "Warlock", Gun = "Seekers", Color = Color3.fromRGB(205, 120, 255),
		Passive = "Every spell book and every power you carry is 10% more damage.",
		Apply = function(stats, carried)
			stats.Damage += spells(carried) * DAMAGE_PER_SPELL
		end,
		Status = function(_, carried)
			local count = spells(carried)
			return string.format("%d spell%s: %s damage", count, if count == 1 then "" else "s", percent(count * DAMAGE_PER_SPELL))
		end,
		Ability = {
			Id = "AllSeeing", Name = "All-Seeing", Cooldown = 14, Seconds = 5,
			Blurb = "Reload everything, then every shot from every gun finds an enemy by itself for 5 seconds.",
			Boost = function(stats)
				stats.Seek = 28
			end,
		},
		Favours = { Embers = 2.5, Winter = 2.5, Storms = 2.5, Seekers = 2, Recharge = 2, Echo = 2 },
	},
}

ClassConfig.Order = { "Scout", "Sheriff", "Gunner", "Warlock" }

function ClassConfig.Get(id: any): Class?
	return if type(id) == "string" then classes[id] else nil
end

--[[
	Everything a loadout adds up to. `boosted` is while the class's ability is
	running.
]]
function ClassConfig.Stats(loadout: { Class: string?, Guns: Owned, Powers: Owned, Upgrades: { [string]: number }, Pacts: { string }?, Training: { [string]: number }? }, boosted: boolean): Stats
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
