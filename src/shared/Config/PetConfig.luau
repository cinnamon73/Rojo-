--!strict
--[[
	PetConfig — the pets, what each one does, and the eggs they hatch from.

	Pets are kept for good, unlike guns. You buy eggs with coins at the hatchery on the
	lobby island, a second copy of a pet makes the one you have stronger, and up to
	MaxOut of them come along on a run. PetService decides what hatches and does the
	fighting; PetController draws them; PetMenuController is the hatchery's window.

	Adding a pet: an entry here and in Order, a model in tools/blender_pets.py, and if
	its Act is a new one, an `acts` in PetService and a `draw` in PetController.
]]

export type Pet = {
	Id: string,
	Name: string,
	Rarity: string,
	Role: string, -- two or three words
	Blurb: string,
	Color: Color3,
	Scale: number,
	Flies: boolean?,
	Act: string, -- what it does; "Coins" does nothing by itself
	Cooldown: number,
	Range: number,
	Damage: number,
	Count: number?, -- how many it hits or throws
	Radius: number?,
	Element: string?,
	Seconds: number?, -- how long its goo or ice lasts
	Slow: number?, -- of whatever is in it, 0 to 1
	Heal: number?, -- health it gives back
	Reborn: boolean?, -- saves its owner from dying, once a run
}
export type Egg = { Id: string, Name: string, Model: string, Price: number, Color: Color3, Odds: { [string]: number } }

local PetConfig = {}

PetConfig.MaxOut = 2
-- How many copies each level takes, all told.
PetConfig.Copies = { 1, 3, 6, 10, 15 }
PetConfig.MaxLevel = #PetConfig.Copies
PetConfig.PowerPerLevel = 0.25
-- Enemies get tougher every wave, and pets keep up a little.
PetConfig.PowerPerWave = 0.12
-- A copy of a pet that is at its highest level gives back this share of the egg.
PetConfig.Refund = 0.25
-- This many eggs in a row without an Epic or better, and the last of them is one.
PetConfig.Pity = 25
PetConfig.Batches = { 1, 5 } -- how many eggs you can open at once

-- Shared, so what you see and what hurts happen together.
PetConfig.BoltSpeed = 80
PetConfig.BiteSeconds = 0.3
PetConfig.LobSeconds = 0.75
PetConfig.SlamSeconds = 0.65
PetConfig.MeteorSeconds = 0.9
PetConfig.BreathTicks = 5
PetConfig.BreathTick = 0.16
PetConfig.ZapJump = 24
PetConfig.CoinShare = 0.25 -- extra coins from a level 1 Piglet, and what each level adds
PetConfig.CoinShareLevel = 0.1
PetConfig.RebornHealth = 0.6

PetConfig.Rarities = { "Common", "Rare", "Epic", "Legendary", "Mythic" }
PetConfig.RarityColor = {
	Common = Color3.fromRGB(190, 204, 222),
	Rare = Color3.fromRGB(86, 168, 255),
	Epic = Color3.fromRGB(190, 104, 255),
	Legendary = Color3.fromRGB(255, 190, 60),
	Mythic = Color3.fromRGB(255, 70, 74),
} :: { [string]: Color3 }

local pets: { [string]: Pet } = {
	Fox = {
		Id = "Fox", Name = "Cinder", Rarity = "Common", Role = "Burns",
		Blurb = "Spits fireballs that set enemies alight.",
		Color = Color3.fromRGB(255, 132, 48), Scale = 0.72,
		Act = "Bolt", Cooldown = 2.4, Range = 90, Damage = 26, Element = "Fire",
	},
	Penguin = {
		Id = "Penguin", Name = "Waddles", Rarity = "Common", Role = "Slows",
		Blurb = "Throws snowballs that slow down whoever they burst on.",
		Color = Color3.fromRGB(150, 224, 255), Scale = 0.74,
		Act = "Bolt", Cooldown = 2.8, Range = 85, Damage = 20, Element = "Frost", Radius = 7,
	},
	Bat = {
		Id = "Bat", Name = "Nibbles", Rarity = "Common", Role = "Fights", Flies = true,
		Blurb = "Darts in and bites one enemy after another.",
		Color = Color3.fromRGB(190, 110, 255), Scale = 0.7,
		Act = "Bite", Cooldown = 1.5, Range = 70, Damage = 26,
	},
	Toadstool = {
		Id = "Toadstool", Name = "Buttoncap", Rarity = "Common", Role = "Heals",
		Blurb = "Puffs healing spores over you and friends close by.",
		Color = Color3.fromRGB(120, 240, 130), Scale = 0.72,
		Act = "Heal", Cooldown = 6, Range = 28, Damage = 0, Heal = 9,
	},
	Owl = {
		Id = "Owl", Name = "Hootspark", Rarity = "Rare", Role = "Shocks", Flies = true,
		Blurb = "Lightning that jumps between four enemies.",
		Color = Color3.fromRGB(255, 232, 90), Scale = 0.74,
		Act = "Zap", Cooldown = 3, Range = 95, Damage = 24, Count = 4,
	},
	Gloop = {
		Id = "Gloop", Name = "King Gloop", Rarity = "Rare", Role = "Sticky goo",
		Blurb = "Lobs goo into a crowd. Whoever stands in it can hardly walk, and it stings.",
		Color = Color3.fromRGB(110, 235, 90), Scale = 0.72,
		Act = "Goo", Cooldown = 6.5, Range = 80, Damage = 9, Radius = 11, Seconds = 4, Slow = 0.6,
	},
	Piglet = {
		Id = "Piglet", Name = "Sir Oinks", Rarity = "Rare", Role = "More coins",
		Blurb = "You get a quarter more coins for every kill, and more with each level.",
		Color = Color3.fromRGB(255, 206, 92), Scale = 0.74,
		Act = "Coins", Cooldown = 1, Range = 0, Damage = 0,
	},
	Yeti = {
		Id = "Yeti", Name = "Brrrutus", Rarity = "Epic", Role = "Freezes solid",
		Blurb = "Roars, and a whole crowd freezes solid. Bosses only slow down.",
		Color = Color3.fromRGB(130, 215, 255), Scale = 0.86,
		Act = "Freeze", Cooldown = 8, Range = 75, Damage = 8, Count = 7, Radius = 15, Seconds = 2.6,
	},
	Golem = {
		Id = "Golem", Name = "Boulderdash", Rarity = "Epic", Role = "Smashes",
		Blurb = "Jumps into the thickest crowd and flattens it.",
		Color = Color3.fromRGB(110, 225, 255), Scale = 0.88,
		Act = "Slam", Cooldown = 5, Range = 75, Damage = 70, Radius = 13,
	},
	Dragon = {
		Id = "Dragon", Name = "Scorch", Rarity = "Legendary", Role = "Fire breath", Flies = true,
		Blurb = "Breathes fire over a whole crowd and leaves the ground burning.",
		Color = Color3.fromRGB(255, 110, 40), Scale = 0.86,
		Act = "Breath", Cooldown = 4.5, Range = 65, Damage = 13, Radius = 10, Element = "Fire", Count = 8,
	},
	Phoenix = {
		Id = "Phoenix", Name = "Ashes", Rarity = "Legendary", Role = "Saves your life", Flies = true, Reborn = true,
		Blurb = "Once a run, a blow that would kill you does not. Throws exploding feathers and heals you as well.",
		Color = Color3.fromRGB(255, 170, 60), Scale = 0.8,
		Act = "Bolt", Cooldown = 3, Range = 95, Damage = 58, Radius = 9, Element = "Fire", Heal = 4,
	},
	Moon = {
		Id = "Moon", Name = "Lil' Lunatic", Rarity = "Mythic", Role = "Meteors", Flies = true,
		Blurb = "A chip off the moon, with the same temper. Drops meteors on everyone.",
		Color = Color3.fromRGB(255, 74, 54), Scale = 0.9,
		Act = "Meteor", Cooldown = 5, Range = 110, Damage = 85, Count = 4, Radius = 13, Element = "Fire",
	},
}

PetConfig.Order = { "Fox", "Penguin", "Bat", "Toadstool", "Owl", "Gloop", "Piglet", "Yeti", "Golem", "Dragon", "Phoenix", "Moon" }

-- Out of a hundred. Everyone's very first egg is free.
local eggs: { [string]: Egg } = {
	Forest = {
		Id = "Forest", Name = "Forest Egg", Model = "ForestEgg", Price = 1000, Color = Color3.fromRGB(150, 230, 120),
		Odds = { Common = 64, Rare = 27, Epic = 7.5, Legendary = 1.3, Mythic = 0.2 },
	},
	Moon = {
		Id = "Moon", Name = "Blood Moon Egg", Model = "MoonEgg", Price = 6000, Color = Color3.fromRGB(255, 84, 70),
		Odds = { Rare = 62, Epic = 28, Legendary = 8.5, Mythic = 1.5 },
	},
}
PetConfig.EggOrder = { "Forest", "Moon" }

function PetConfig.Get(id: any): Pet?
	return if type(id) == "string" then pets[id] else nil
end

function PetConfig.GetEgg(id: any): Egg?
	return if type(id) == "string" then eggs[id] else nil
end

--[[ The level this many copies make. 0 for none. ]]
function PetConfig.LevelOf(copies: number): number
	local level = 0
	for i, needed in ipairs(PetConfig.Copies) do
		if copies >= needed then
			level = i
		end
	end
	return level
end

function PetConfig.Power(level: number): number
	return 1 + PetConfig.PowerPerLevel * (level - 1)
end

--[[ Which pets someone has out, from their Pets attribute: "Fox:3,Bat:1". ]]
function PetConfig.Read(text: any): { { Id: string, Level: number } }
	local list = {}
	if type(text) == "string" then
		for id, level in string.gmatch(text, "(%a+):(%d+)") do
			if pets[id] then
				table.insert(list, { Id = id, Level = tonumber(level) or 1 })
			end
		end
	end
	return list
end

return PetConfig
