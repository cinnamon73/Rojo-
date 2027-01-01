--!strict
--[[
	TrainingConfig — what you can make a class better at for good, with coins.

	Each class is trained on its own: four things they all have, and one of its own. Levels
	are in the profile under Training, by class and then by Id below. LoadoutService puts the
	ones for your class in the loadout, and ClassConfig.Stats adds them, so both sides agree.

	DifficultyConfig leans on these: see its Training.
]]

local UpgradeConfig = require(script.Parent.UpgradeConfig)

type Stats = UpgradeConfig.Stats

export type Skill = {
	Id: string,
	Name: string,
	Charm: string, -- the upgrade whose trinket is its picture
	Color: Color3,
	Says: (level: number) -> string,
	-- Before the class's own passive and the pacts, so those count it too.
	Apply: ((stats: Stats, level: number) -> ())?,
	-- Times whatever everything else came to.
	Finish: ((stats: Stats, level: number) -> ())?,
}

local TrainingConfig = {}

TrainingConfig.Most = 10
-- What each level costs.
TrainingConfig.Prices = { 1000, 2000, 3500, 5500, 8000, 12000, 17000, 23000, 30000, 40000 }

local function percent(each: number, what: string): (number) -> string
	return function(level)
		return string.format("+%g%% %s", each * level, what)
	end
end

local common: { Skill } = {
	{ Id = "Health", Name = "Toughness", Charm = "Health", Color = Color3.fromRGB(78, 204, 128),
		Says = function(level) return string.format("+%d max health", 20 * level) end,
		Apply = function(s, n) s.MaxHealth += 20 * n end },
	{ Id = "Damage", Name = "Firepower", Charm = "Damage", Color = Color3.fromRGB(255, 122, 86),
		Says = percent(10, "damage"),
		Finish = function(s, n) s.Damage *= 1 + 0.1 * n end },
	{ Id = "Crit", Name = "Precision", Charm = "CritChance", Color = Color3.fromRGB(255, 206, 92),
		Says = percent(2, "critical chance"),
		Apply = function(s, n) s.CritChance += 2 * n end },
	{ Id = "Speed", Name = "Footwork", Charm = "MoveSpeed", Color = Color3.fromRGB(96, 170, 255),
		Says = percent(1.5, "move speed"),
		Apply = function(s, n) s.MoveSpeed += 0.015 * n end },
}

-- The last one, which only that class has.
local own: { [string]: Skill } = {
	Scout = { Id = "Own", Name = "Strong Rope", Charm = "Grapple", Color = Color3.fromRGB(96, 190, 255),
		Says = percent(5, "grapple pull and range"),
		Apply = function(s, n) s.GrapplePull += 0.05 * n; s.GrappleRange *= 1 + 0.05 * n end },
	Sheriff = { Id = "Own", Name = "Steady Hand", Charm = "FireRate", Color = Color3.fromRGB(255, 186, 84),
		Says = percent(4, "fire rate"),
		Apply = function(s, n) s.FireRate += 0.04 * n end },
	Gunner = { Id = "Own", Name = "Ammo Belts", Charm = "Magazine", Color = Color3.fromRGB(140, 230, 120),
		Says = percent(6, "magazine size"),
		Apply = function(s, n) s.Magazine += 0.06 * n end },
	Warlock = { Id = "Own", Name = "Dark Studies", Charm = "Recharge", Color = Color3.fromRGB(205, 120, 255),
		Says = percent(5, "spell recharge speed"),
		Apply = function(s, n) s.Recharge += 0.05 * n end },
	BloodKnight = { Id = "Own", Name = "Old Blood", Charm = "HealOnKill", Color = Color3.fromRGB(226, 44, 58),
		Says = function(level) return string.format("Shots cost %d%% less health", 4 * level) end,
		Apply = function(s, n) s.Thrift *= 1 - 0.04 * n end },
	Jester = { Id = "Own", Name = "Better Tricks", Charm = "Echo", Color = Color3.fromRGB(84, 236, 200),
		Says = percent(1.5, "chance of an evolved gun"),
		Apply = function(s, n) s.Crooked += 1.5 * n end },
	Zealot = { Id = "Own", Name = "Devout", Charm = "Kindling", Color = Color3.fromRGB(255, 150, 46),
		Says = percent(6, "heat from kills"),
		Apply = function(s, n) s.Fervour += 0.06 * n end },
}

--[[ What a class can be trained in, in order. ]]
function TrainingConfig.For(class: string): { Skill }
	local list = table.clone(common)
	table.insert(list, own[class])
	return list
end

local function levelOf(levels: any, id: string): number
	return math.clamp(math.floor(type(levels) == "table" and tonumber(levels[id]) or 0), 0, TrainingConfig.Most)
end

--[[ What the next level costs, or nil at the top. ]]
function TrainingConfig.Price(levels: any, id: string): number?
	return TrainingConfig.Prices[levelOf(levels, id) + 1]
end

--[[ All of a class's levels together. `levels` is its part of the profile's Training. ]]
function TrainingConfig.Total(class: string, levels: any): number
	local total = 0
	for _, skill in ipairs(TrainingConfig.For(class)) do
		total += levelOf(levels, skill.Id)
	end
	return total
end

TrainingConfig.Level = levelOf

function TrainingConfig.Apply(stats: Stats, class: string, levels: any, finish: boolean)
	for _, skill in ipairs(TrainingConfig.For(class)) do
		local change = if finish then skill.Finish else skill.Apply
		local level = levelOf(levels, skill.Id)
		if change and level > 0 then
			change(stats, level)
		end
	end
end

return TrainingConfig
