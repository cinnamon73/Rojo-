--!strict
--[[
	PetConfig — the pets, what each one does, and the eggs they hatch from.

	Pets are kept for good, unlike guns. You buy eggs with coins at the hatchery on the
	lobby island, a second copy of a pet makes the one you have stronger, copies can be
	taken apart for coins, and up to MaxOut pets come along on a run. PetService decides
	what hatches and does the fighting; PetController draws them; HatcheryController is
	the eggs on their stands; PetMenuController is the window with the pets you own.

	Adding a pet: an entry here and in Order, a model in tools/blender_pets.py, and if
	its Act is a new one, an `acts` in PetService and a `draw` in PetController.
]]

export type Pet = {
	Tough: boolean?, -- more health than others like it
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
	Finale: number?, -- the last blow of Nine Souls, as so many times its Damage
	Element: string?,
	Seconds: number?, -- how long its goo or ice lasts
	Slow: number?, -- of whatever is in it, 0 to 1
	Heal: number?, -- health it gives back
	Reborn: boolean?, -- saves its owner from dying, once a run
	Strike: number?, -- what running up and hitting someone does; without it, it never does
	Blow: string?, -- how that looks: Pounce, Smash, Spin or Swoop
	Guard: boolean?, -- keeps close to its owner
	Water: boolean?, -- its beam is a jet of water
	Owner: boolean?, -- only for the owners of the game; nobody else's menu shows it
	Scrap: number?, -- coins for taking it apart, when it is not what its rarity gives
}
export type Egg = { Id: string, Name: string, Model: string, Price: number, Color: Color3, Odds: { [string]: number }, Pets: { string } }

local PetConfig = {}

--[[ Health. By egg and rarity in the same order as what they do in damage, so a better pet is
     better at both. What hurts a player hurts a pet, times HurtShare. Nothing heals
     them: they are well again only once they have fallen and come back, or in the next run. ]]
PetConfig.Health = {
	Forest = { Common = 120, Uncommon = 150, Rare = 190, Epic = 260, Legendary = 360, Mythic = 520 },
	Moon = { Common = 170, Uncommon = 220, Rare = 290, Epic = 400, Legendary = 560, Mythic = 740 },
	Sun = { Common = 300, Uncommon = 360, Rare = 470, Epic = 660, Legendary = 800, Mythic = 1000 },
	Special = { Mythic = 700, Owner = 1500 },
} :: { [string]: { [string]: number } }
PetConfig.HealthPerLevel = 0.03
PetConfig.HealthPerWave = 0.07 -- because blows get harder too
PetConfig.Tough = 1.25 -- for one with Tough on
PetConfig.HurtShare = 1
PetConfig.HomeShare = 0.4 -- of that, while it is only following someone: a blast at you is not its fault
PetConfig.RespawnSeconds = 60
PetConfig.SafeSeconds = 2 -- after it is back
-- Who turns on a pet: only those this close to it, and this many at most.
PetConfig.FoughtFrom = 11
PetConfig.ShotFrom = 26
PetConfig.Hunters = 4
PetConfig.LessWanted = 1.6 -- a player that much further off is still the better target
PetConfig.HuntedSeconds = 5
PetConfig.IgnoreSeconds = 1.5

PetConfig.MaxOut = 3 -- PetController has a place to walk for each
PetConfig.MaxHatch = 3 -- eggs at once, with the TripleHatch gamepass
-- How many copies each level takes, all told.
PetConfig.Copies = { 1, 3, 6, 10, 15, 20, 26, 33, 41, 50 }
PetConfig.MaxLevel = #PetConfig.Copies
-- Little, so that a high level does not do much more than the next rarity of its egg.
PetConfig.PowerPerLevel = 0.02
PetConfig.HealPerLevel = 0.06
PetConfig.FreezePerLevel = 0.06 -- seconds
-- What a pet hits for in a run, as a share of what the menu says. All of them start low, or
-- three good ones would clear the first waves alone, and reach the menu's number on wave 6.
PetConfig.PowerAtStart = 0.4
PetConfig.PowerPerWave = 0.12
-- A copy of a pet that is at its highest level gives back this share of the egg.
PetConfig.Refund = 0.25
-- This many eggs in a row without an Epic or better, and the last of them is one.
PetConfig.Pity = 25
-- Coins for each copy you take apart. Keep a whole egg's worth well under its price.
PetConfig.Scrap = { Common = 3000, Uncommon = 5000, Rare = 7000, Epic = 24000, Legendary = 80000, Mythic = 250000 } :: { [string]: number }

-- From pressing E to the egg breaking open, at the least.
PetConfig.HatchSeconds = 1.15

--[[ They run about by themselves. A fighter picks someone anywhere on the map, near it if it can, runs up and hits
     them until they are dead, and does its own thing whenever that is ready. A healer goes
     to whoever has the least health left. They pick up the crystals of whoever fell. With nothing to do they play round their owner. ]]
PetConfig.Bigger = 1.3 -- than in the menu
PetConfig.Run = 34 -- studs a second; PetController runs a touch quicker, to keep up
PetConfig.Fly = 40
PetConfig.Hunt = 900 -- how far from its owner it picks a fight: anywhere on the map
PetConfig.GuardHunt = 90 -- and one that guards
PetConfig.Leash = 1000 -- and how far before it gives up on it
PetConfig.GiveUp = 8 -- seconds next to someone without getting one blow in
PetConfig.Care = 75 -- how far from its owner a healer goes
PetConfig.FetchClose = 34 -- crystals it goes for right after a kill, before the next fight
PetConfig.FetchSeconds = 2.5 -- and for how long at most
PetConfig.FetchHealer = 45 -- from its owner, while nobody is hurt
PetConfig.StrikeEvery = 0.9
PetConfig.StrikeSeconds = 0.18 -- from the jump to the blow

-- Shared, so what you see and what hurts happen together.
PetConfig.BoltSpeed = 80
PetConfig.BiteSeconds = 0.3
PetConfig.LobSeconds = 0.75
PetConfig.SlamSeconds = 0.65
PetConfig.MeteorSeconds = 0.9
PetConfig.RootSeconds = 0.5
PetConfig.BreathTicks = 5
PetConfig.BreathTick = 0.16
PetConfig.BeamTicks = 6
PetConfig.BeamTick = 0.18
PetConfig.ZapJump = 24
PetConfig.ChargeSeconds = 0.55 -- across the whole run
PetConfig.ChargeFar = 34
PetConfig.WhirlTicks = 3
PetConfig.WhirlTick = 0.22
-- Nine Souls: the star opens, a fox dives every so often, and then it all comes down.
PetConfig.SoulsOpen = 0.55
PetConfig.SoulsEvery = 0.12
PetConfig.SoulsDive = 0.42
PetConfig.SoulsFinale = 2.35
-- The whale: out of the pool, and down again.
PetConfig.BreachRise = 0.6
PetConfig.BreachCrash = 1.5
PetConfig.CoinShare = 0.25 -- extra coins from a level 1 Piglet, and what each level adds
PetConfig.CoinShareLevel = 0.045
PetConfig.RebornHealth = 0.6

PetConfig.Rarities = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }
PetConfig.RarityColor = {
	Common = Color3.fromRGB(190, 204, 222),
	Uncommon = Color3.fromRGB(112, 224, 120),
	Rare = Color3.fromRGB(86, 168, 255),
	Epic = Color3.fromRGB(190, 104, 255),
	Legendary = Color3.fromRGB(255, 190, 60),
	Mythic = Color3.fromRGB(255, 70, 74),
	Owner = Color3.fromRGB(120, 236, 255),
} :: { [string]: Color3 }

--[[
	How strong they are meant to be, each egg above the one before: the DPS that Facts works
	out, on one enemy at the HIGHEST level (at level 1 it is 15% less). In each group the
	ones that hit a crowd are the lower ones. Keep this order when you change a number:

	  Forest  Common 8-13   Uncommon 16-24  Rare 30-40  Epic 48-55  Legendary 63   Mythic 73
	  Moon    Common 25-32  Uncommon 35-43  Rare 48-57  Epic 65-72  Legendary 82   Mythic 95
	  Sun     Common 44-50  Uncommon 55-64  Rare 68-78  Epic 82-90  Legendary 100  Mythic 110
	  Axolotl 75, Whale 90, Jackpot 105. The owners' own: 130 at level 1, 153 at the highest

	So the Forest Mythic beats the Moon Epic but not the Moon Legendary, and the Moon Mythic
	is a touch under the Sun Legendary. A special that hits a whole crowd gets the smaller
	share of its DPS, or it would beat the rarity above on a crowd.
	Healers have no DPS, and the coin pet only a little.
]]
local pets: { [string]: Pet } = {
	Fox = {
		Id = "Fox", Name = "Cinder", Rarity = "Common", Role = "Burns",
		Blurb = "Spits fireballs that set enemies alight.",
		Color = Color3.fromRGB(255, 132, 48), Scale = 0.72,
		Act = "Bolt", Cooldown = 2.4, Range = 90, Damage = 11.6, Strike = 4, Blow = "Pounce", Element = "Fire",
	},
	Penguin = {
		Id = "Penguin", Name = "Waddles", Rarity = "Common", Role = "Slows",
		Blurb = "Throws snowballs that slow down whoever they burst on.",
		Color = Color3.fromRGB(150, 224, 255), Scale = 0.74,
		Act = "Bolt", Cooldown = 2.8, Range = 85, Damage = 11.9, Strike = 3.4, Blow = "Spin", Element = "Frost", Radius = 7,
	},
	Bat = {
		Id = "Bat", Name = "Nibbles", Rarity = "Common", Role = "Fights", Flies = true,
		Blurb = "Darts in and bites one enemy after another.",
		Color = Color3.fromRGB(190, 110, 255), Scale = 0.7,
		Act = "Bite", Cooldown = 1.5, Range = 70, Damage = 9, Strike = 4.5, Blow = "Swoop",
	},
	Toadstool = {
		Id = "Toadstool", Name = "Buttoncap", Rarity = "Common", Role = "Heals",
		Blurb = "Runs to whoever is hurt the most and puffs healing spores over everyone there.",
		Color = Color3.fromRGB(120, 240, 130), Scale = 0.72,
		Act = "Heal", Cooldown = 6, Range = 28, Damage = 0, Heal = 6.5,
	},
	Owl = {
		Id = "Owl", Name = "Hootspark", Rarity = "Rare", Role = "Shocks", Flies = true,
		Blurb = "Lightning that jumps between four enemies.",
		Color = Color3.fromRGB(255, 232, 90), Scale = 0.74,
		Act = "Zap", Cooldown = 3, Range = 95, Damage = 29.1, Strike = 27.9, Blow = "Swoop", Count = 4,
	},
	Gloop = {
		Id = "Gloop", Name = "King Gloop", Rarity = "Rare", Role = "Sticky goo",
		Blurb = "Lobs goo into a crowd. Whoever stands in it can hardly walk, and it stings.",
		Color = Color3.fromRGB(110, 235, 90), Scale = 0.72,
		Act = "Goo", Cooldown = 6.5, Range = 80, Damage = 7.6, Strike = 22.1, Blow = "Smash", Radius = 11, Seconds = 4, Slow = 0.45,
	},
	Piglet = {
		Id = "Piglet", Name = "Sir Oinks", Rarity = "Rare", Role = "More coins",
		Blurb = "A quarter more coins for every kill, and more with each level. Headbutts people meanwhile.",
		Color = Color3.fromRGB(255, 206, 92), Scale = 0.74,
		Act = "Coins", Cooldown = 1, Range = 0, Damage = 0, Strike = 22.9, Blow = "Pounce",
	},
	Yeti = {
		Id = "Yeti", Name = "Brrrutus", Rarity = "Epic", Role = "Freezes solid",
		Blurb = "Roars, and a whole crowd freezes solid. Bosses only slow down.",
		Color = Color3.fromRGB(130, 215, 255), Scale = 0.86,
		Act = "Freeze", Cooldown = 7, Range = 75, Damage = 162, Strike = 28.8, Blow = "Smash", Count = 7, Radius = 15, Seconds = 2,
	},
	Golem = {
		Id = "Golem", Name = "Boulderdash", Tough = true, Rarity = "Epic", Role = "Smashes",
		Blurb = "Jumps into the thickest crowd and flattens it.",
		Color = Color3.fromRGB(110, 225, 255), Scale = 0.88,
		Act = "Slam", Cooldown = 5, Range = 75, Damage = 87, Strike = 21, Blow = "Smash", Radius = 13,
	},
	Dragon = {
		Id = "Dragon", Name = "Scorch", Rarity = "Legendary", Role = "Fire breath", Flies = true,
		Blurb = "Breathes fire over a whole crowd and leaves the ground burning.",
		Color = Color3.fromRGB(255, 110, 40), Scale = 0.86,
		Act = "Breath", Cooldown = 4.5, Range = 65, Damage = 26.6, Strike = 35.9, Blow = "Swoop", Radius = 10, Element = "Fire", Count = 8,
	},
	Phoenix = {
		Id = "Phoenix", Name = "Ashes", Rarity = "Legendary", Role = "Saves your life", Flies = true, Reborn = true,
		Blurb = "Once a run, a blow that would kill you does not. Throws exploding feathers, and heals whoever needs it most.",
		Color = Color3.fromRGB(255, 170, 60), Scale = 0.8,
		Act = "Bolt", Cooldown = 3, Range = 95, Damage = 89, Strike = 21.3, Blow = "Swoop", Radius = 9, Element = "Fire", Heal = 2.5,
	},
	Moon = {
		Id = "Moon", Name = "Lil' Lunatic", Rarity = "Mythic", Role = "Meteors", Flies = true,
		Blurb = "A chip off the moon, with the same temper. Drops meteors on everyone.",
		Color = Color3.fromRGB(255, 74, 54), Scale = 0.9,
		Act = "Meteor", Cooldown = 5, Range = 110, Damage = 42, Strike = 42, Blow = "Swoop", Count = 4, Radius = 13, Element = "Fire",
	},
	Hedgehog = {
		Id = "Hedgehog", Name = "Prickles", Rarity = "Uncommon", Role = "Quills",
		Blurb = "Shoots three quills at once, each at someone else. The apple is not for sharing.",
		Color = Color3.fromRGB(255, 214, 150), Scale = 0.72,
		Act = "Quills", Cooldown = 2.6, Range = 85, Damage = 8.1, Strike = 7.6, Blow = "Spin", Count = 3,
	},
	Stag = {
		Id = "Stag", Name = "Old Mossy", Rarity = "Mythic", Role = "Roots",
		Blurb = "As old as the forest. Roots burst out under three crowds and hold on to their feet.",
		Color = Color3.fromRGB(120, 255, 150), Scale = 0.84,
		Act = "Roots", Cooldown = 5, Range = 95, Damage = 43, Strike = 32.2, Blow = "Pounce", Count = 3, Radius = 12, Slow = 0.5,
	},
	Ghost = {
		Id = "Ghost", Name = "Boo Hoo", Rarity = "Uncommon", Role = "Drains life", Flies = true,
		Blurb = "Flies right through someone, and takes a little of their health to whoever needs it most.",
		Color = Color3.fromRGB(255, 92, 92), Scale = 0.74,
		Act = "Bite", Cooldown = 1.6, Range = 75, Damage = 32.4, Strike = 14.6, Blow = "Swoop", Heal = 1,
	},
	Scarab = {
		Id = "Scarab", Name = "Sir Rollsalot", Rarity = "Rare", Role = "Sun balls",
		Blurb = "Rolls up little suns and throws them. Nobody asks what they are made of.",
		Color = Color3.fromRGB(255, 160, 50), Scale = 0.78,
		Act = "Bolt", Cooldown = 2.6, Range = 95, Damage = 82, Strike = 23.6, Blow = "Spin", Radius = 9, Element = "Fire",
	},
	Rooster = {
		Id = "Rooster", Name = "Cluck Boom", Rarity = "Epic", Role = "Egg bombs",
		Blurb = "Lobs three eggs at a time. They are not for eating.",
		Color = Color3.fromRGB(255, 214, 120), Scale = 0.8,
		Act = "Bomb", Cooldown = 4, Range = 85, Damage = 38.6, Strike = 36.5, Blow = "Pounce", Count = 3, Radius = 10,
	},
	Lion = {
		Id = "Lion", Name = "Goldmane", Tough = true, Rarity = "Legendary", Role = "Protects you", Guard = true,
		Blurb = "Never goes far from you, and roars when enemies come close. It hurts all of them and leaves them hardly able to walk.",
		Color = Color3.fromRGB(255, 170, 50), Scale = 0.84,
		Act = "Roar", Cooldown = 5, Range = 30, Damage = 104, Strike = 57, Blow = "Pounce", Slow = 0.45,
	},
	Sun = {
		Id = "Sun", Name = "Lazy Ray", Rarity = "Mythic", Role = "Sunbeam", Flies = true,
		Blurb = "Barely opens its eyes. When it does, a beam burns through everyone in a line.",
		Color = Color3.fromRGB(255, 196, 70), Scale = 0.82,
		Act = "Beam", Cooldown = 5, Range = 120, Damage = 32.6, Strike = 49, Blow = "Swoop", Radius = 5, Element = "Fire",
	},
	Frog = {
		Id = "Frog", Name = "Ribbert", Rarity = "Common", Role = "Hops on heads",
		Blurb = "Leaps high and lands on people. The lily pad stays on, somehow.",
		Color = Color3.fromRGB(130, 220, 90), Scale = 0.72,
		Act = "Slam", Cooldown = 3, Range = 60, Damage = 11.6, Strike = 2.6, Blow = "Pounce", Radius = 6,
	},
	Boar = {
		Id = "Boar", Name = "Truffles", Rarity = "Uncommon", Role = "Charges",
		Blurb = "Puts its head down and runs straight through a whole line of them.",
		Color = Color3.fromRGB(255, 140, 60), Scale = 0.74,
		Act = "Charge", Cooldown = 4, Range = 60, Damage = 13.1, Strike = 9.2, Blow = "Pounce", Radius = 5,
	},
	Beaver = {
		Id = "Beaver", Name = "Chip", Rarity = "Uncommon", Role = "Swings a log",
		Blurb = "Spins round with a log and hits everyone close by. The hat is for its own safety.",
		Color = Color3.fromRGB(255, 214, 90), Scale = 0.72,
		Act = "Whirl", Cooldown = 3.2, Range = 14, Damage = 4.8, Strike = 9.6, Blow = "Spin", Radius = 9,
	},
	Squirrel = {
		Id = "Squirrel", Name = "Nutmeg", Rarity = "Uncommon", Role = "Acorns",
		Blurb = "Throws acorns, two at a time and very fast. It has plenty.",
		Color = Color3.fromRGB(255, 150, 70), Scale = 0.72,
		Act = "Quills", Cooldown = 1.6, Range = 85, Damage = 8.9, Strike = 8.3, Blow = "Pounce", Count = 2,
	},
	Bear = {
		Id = "Bear", Name = "Honeybun", Tough = true, Rarity = "Rare", Role = "Heals a lot",
		Blurb = "Shares its honey with whoever is hurt the most, and everyone near them.",
		Color = Color3.fromRGB(255, 190, 60), Scale = 0.78,
		Act = "Heal", Cooldown = 5, Range = 30, Damage = 0, Heal = 12,
	},
	Treant = {
		Id = "Treant", Name = "Grandpa Twig", Tough = true, Rarity = "Epic", Role = "One huge root",
		Blurb = "Roots burst out under the thickest crowd and hold it there.",
		Color = Color3.fromRGB(130, 230, 110), Scale = 0.78,
		Act = "Roots", Cooldown = 4, Range = 85, Damage = 78, Strike = 24.5, Blow = "Smash", Count = 1, Radius = 13, Slow = 0.4,
	},
	Spider = {
		Id = "Spider", Name = "Itsy", Rarity = "Common", Role = "Webs",
		Blurb = "Throws a web over a few enemies. They slow right down in it.",
		Color = Color3.fromRGB(214, 200, 255), Scale = 0.7,
		Act = "Goo", Cooldown = 5, Range = 75, Damage = 5.1, Strike = 13.6, Blow = "Pounce", Radius = 8, Seconds = 3, Slow = 0.35,
	},
	Rat = {
		Id = "Rat", Name = "Nibbler", Rarity = "Common", Role = "Bites fast",
		Blurb = "Bites, lets go and bites again. It will not say where the cheese is from.",
		Color = Color3.fromRGB(190, 180, 210), Scale = 0.72,
		Act = "Bite", Cooldown = 1.3, Range = 55, Damage = 18.2, Strike = 10.3, Blow = "Pounce",
	},
	Crow = {
		Id = "Crow", Name = "Mister Caw", Rarity = "Common", Role = "Hexes", Flies = true,
		Blurb = "Flings little curses at one enemy after another.",
		Color = Color3.fromRGB(190, 110, 255), Scale = 0.72,
		Act = "Bolt", Cooldown = 1.8, Range = 90, Damage = 27, Strike = 10.9, Blow = "Swoop",
	},
	Skull = {
		Id = "Skull", Name = "Numbskull", Rarity = "Common", Role = "Headbutts",
		Blurb = "Jumps up and comes down hard. There is nothing in there to hurt.",
		Color = Color3.fromRGB(130, 255, 180), Scale = 0.74,
		Act = "Slam", Cooldown = 3, Range = 60, Damage = 38.6, Strike = 9, Blow = "Smash", Radius = 6,
	},
	Imp = {
		Id = "Imp", Name = "Fibber", Rarity = "Common", Role = "Burns", Flies = true,
		Blurb = "Throws fireballs, then says it was someone else.",
		Color = Color3.fromRGB(255, 96, 90), Scale = 0.74,
		Act = "Bolt", Cooldown = 2.6, Range = 90, Damage = 34.9, Strike = 9.6, Blow = "Swoop", Element = "Fire",
	},
	Cat = {
		Id = "Cat", Name = "Hexley", Rarity = "Uncommon", Role = "Bad luck",
		Blurb = "Crosses their path, and lightning jumps between three of them.",
		Color = Color3.fromRGB(170, 120, 255), Scale = 0.76,
		Act = "Zap", Cooldown = 3, Range = 90, Damage = 26.4, Strike = 18.8, Blow = "Pounce", Count = 3,
	},
	Pumpkin = {
		Id = "Pumpkin", Name = "Jack", Rarity = "Uncommon", Role = "Seed bombs",
		Blurb = "Lobs two seeds that go off like bombs. Very pleased with itself.",
		Color = Color3.fromRGB(255, 160, 50), Scale = 0.76,
		Act = "Bomb", Cooldown = 4, Range = 85, Damage = 36.3, Strike = 13.4, Blow = "Spin", Count = 2, Radius = 8,
	},
	Mummy = {
		Id = "Mummy", Name = "Bandages", Rarity = "Uncommon", Role = "Heals",
		Blurb = "Runs to whoever is hurt the most and wraps them up. It has bandages to spare.",
		Color = Color3.fromRGB(110, 240, 214), Scale = 0.74,
		Act = "Heal", Cooldown = 5.5, Range = 28, Damage = 0, Heal = 10,
	},
	Gargoyle = {
		Id = "Gargoyle", Name = "Grumbles", Rarity = "Rare", Role = "Drops in", Flies = true,
		Blurb = "A ton of stone that lands on the thickest crowd.",
		Color = Color3.fromRGB(255, 130, 80), Scale = 0.76,
		Act = "Slam", Cooldown = 4, Range = 75, Damage = 73, Strike = 23.3, Blow = "Smash", Radius = 11,
	},
	Werewolf = {
		Id = "Werewolf", Name = "Fluffy", Rarity = "Rare", Role = "Whirling claws",
		Blurb = "Spins with its claws out and shreds everyone round it. Do not call it Fluffy.",
		Color = Color3.fromRGB(150, 166, 230), Scale = 0.76,
		Act = "Whirl", Cooldown = 3, Range = 14, Damage = 14.3, Strike = 30.6, Blow = "Pounce", Radius = 9,
	},
	Cerberus = {
		Id = "Cerberus", Name = "Good Boys", Rarity = "Epic", Role = "Three fires",
		Blurb = "Three heads breathe fire at once. All of them want the same stick.",
		Color = Color3.fromRGB(255, 120, 50), Scale = 0.8,
		Act = "Breath", Cooldown = 4, Range = 60, Damage = 20.2, Strike = 32.2, Blow = "Pounce", Radius = 9, Element = "Fire", Count = 6,
	},
	Gecko = {
		Id = "Gecko", Name = "Sizzle", Rarity = "Common", Role = "Burns",
		Blurb = "Spits hot little fireballs. Its feet stick to anything but the ground.",
		Color = Color3.fromRGB(255, 140, 60), Scale = 0.74,
		Act = "Bolt", Cooldown = 2, Range = 90, Damage = 44, Strike = 16.3, Blow = "Pounce", Element = "Fire",
	},
	Cactus = {
		Id = "Cactus", Name = "Prickly Pete", Rarity = "Common", Role = "Needles",
		Blurb = "Shoots four needles at a time. Wants a hug and never gets one.",
		Color = Color3.fromRGB(130, 230, 120), Scale = 0.74,
		Act = "Quills", Cooldown = 2.6, Range = 85, Damage = 14.8, Strike = 16.4, Blow = "Spin", Count = 4,
	},
	Crab = {
		Id = "Crab", Name = "Snips", Tough = true, Rarity = "Common", Role = "Spins",
		Blurb = "Whirls round with both claws open. Sideways, of course.",
		Color = Color3.fromRGB(255, 110, 80), Scale = 0.72,
		Act = "Whirl", Cooldown = 2.5, Range = 14, Damage = 7.2, Strike = 25.8, Blow = "Pounce", Radius = 9,
	},
	Bee = {
		Id = "Bee", Name = "Queen Bea", Rarity = "Common", Role = "Stings", Flies = true,
		Blurb = "Stings, and stings again. She does not lose hers.",
		Color = Color3.fromRGB(255, 214, 70), Scale = 0.74,
		Act = "Bite", Cooldown = 1.2, Range = 75, Damage = 27.7, Strike = 17.4, Blow = "Swoop",
	},
	Meerkat = {
		Id = "Meerkat", Name = "Scout Pip", Rarity = "Common", Role = "Pebble bombs",
		Blurb = "Sees everything first, and throws something at it that goes off.",
		Color = Color3.fromRGB(240, 196, 130), Scale = 0.76,
		Act = "Bolt", Cooldown = 2.6, Range = 110, Damage = 54, Strike = 15.9, Blow = "Pounce", Radius = 6,
	},
	Cobra = {
		Id = "Cobra", Name = "Sir Hiss", Rarity = "Uncommon", Role = "Venom",
		Blurb = "Spits a pool of venom. It burns, and nobody walks fast in it.",
		Color = Color3.fromRGB(110, 220, 170), Scale = 0.76,
		Act = "Goo", Cooldown = 4.2, Range = 85, Damage = 8, Strike = 28.2, Blow = "Pounce", Radius = 9, Seconds = 4, Slow = 0.3,
	},
	Tortoise = {
		Id = "Tortoise", Name = "Sheldon", Tough = true, Rarity = "Uncommon", Role = "Shell slide",
		Blurb = "Slides through a line of them on his shell. The palm tree comes too.",
		Color = Color3.fromRGB(240, 180, 90), Scale = 0.76,
		Act = "Charge", Cooldown = 3.6, Range = 60, Damage = 44, Strike = 34, Blow = "Spin", Radius = 5.5,
	},
	Monkey = {
		Id = "Monkey", Name = "Bongo", Rarity = "Uncommon", Role = "Banana bombs",
		Blurb = "Throws three bananas. Do not slip on them. Do not stand by them.",
		Color = Color3.fromRGB(255, 226, 80), Scale = 0.76,
		Act = "Bomb", Cooldown = 4, Range = 90, Damage = 39.6, Strike = 22.1, Blow = "Spin", Count = 3, Radius = 8,
	},
	Sunflower = {
		Id = "Sunflower", Name = "Sunny", Rarity = "Uncommon", Role = "Heals",
		Blurb = "Smiles at whoever is hurt the most, and it really helps.",
		Color = Color3.fromRGB(255, 220, 80), Scale = 0.76,
		Act = "Heal", Cooldown = 5, Range = 28, Damage = 0, Heal = 13,
	},
	Camel = {
		Id = "Camel", Name = "Humphrey", Rarity = "Rare", Role = "Spits",
		Blurb = "Two big gobs of spit that burst. He was aiming at you.",
		Color = Color3.fromRGB(250, 220, 150), Scale = 0.76,
		Act = "Bomb", Cooldown = 4, Range = 95, Damage = 73, Strike = 26.8, Blow = "Smash", Count = 2, Radius = 10,
	},
	Elephant = {
		Id = "Elephant", Name = "Peanut", Tough = true, Rarity = "Rare", Role = "Stampedes",
		Blurb = "Runs right through them. She did not even notice.",
		Color = Color3.fromRGB(150, 190, 240), Scale = 0.78,
		Act = "Charge", Cooldown = 4, Range = 65, Damage = 69, Strike = 40, Blow = "Smash", Radius = 6.5,
	},
	Griffin = {
		Id = "Griffin", Name = "Gale", Rarity = "Epic", Role = "Feather storm", Flies = true,
		Blurb = "Six razor feathers at once, each at someone else.",
		Color = Color3.fromRGB(130, 206, 250), Scale = 0.8,
		Act = "Quills", Cooldown = 3, Range = 105, Damage = 20.9, Strike = 31, Blow = "Swoop", Count = 6,
	},
}

-- Only the wheel gives this one, one spin in a thousand: see ShopConfig.
pets.Jackpot = {
	Id = "Jackpot", Name = "Lucky", Rarity = "Mythic", Role = "Jackpot", Flies = true,
	Blurb = "The Jackpot Dragon. Flips a coin, always wins, and spits eight of them at eight different people.",
	Color = Color3.fromRGB(255, 208, 70), Scale = 0.8,
	Act = "Quills", Cooldown = 3, Range = 110, Damage = 18.2, Strike = 36.4, Blow = "Swoop", Count = 8,
}

-- Only the starter bundle gives this one. Called a Mythic, but as strong as the Moon
-- Legendary, Scorch: the user asked for that.
pets.Axolotl = {
	Id = "Axolotl", Name = "Nova", Rarity = "Mythic", Role = "Water beam", Flies = true,
	Blurb = "An axolotl full of night sky. Blasts a jet of starry water that soaks and slows everyone in its way.",
	Color = Color3.fromRGB(176, 124, 255), Scale = 0.78,
	Act = "Beam", Water = true, Cooldown = 4.5, Range = 110, Damage = 20.2, Strike = 33, Blow = "Swoop", Radius = 5, Slow = 0.35,
	Scrap = 80000, -- a Mythic's 250,000 would make the bundle the cheapest coins there are
}

-- For playing seven days in a row, and as strong as the Moon Mythic: the user asked for that.
pets.Whale = {
	Id = "Whale", Name = "Sunday", Rarity = "Mythic", Role = "Breaches", Flies = true,
	Blurb = "Takes seven days to arrive. Opens a pool of night sky under a crowd, bursts out of it as big as a house, and lands on them.",
	Color = Color3.fromRGB(86, 176, 255), Scale = 0.8,
	Act = "Breach", Cooldown = 5, Range = 110, Damage = 80, Strike = 39.9, Blow = "Swoop", Count = 2, Radius = 14, Slow = 0.4,
	Scrap = 80000, -- one a week, for nothing
}

-- Only the owners of the game have this one, at its highest level, and it cannot be hatched,
-- won, bought or taken apart. The strongest there is, on purpose.
pets.Kitsune = {
	Id = "Kitsune", Name = "Sovereign", Rarity = "Owner", Role = "Nine Souls", Flies = true, Reborn = true, Owner = true,
	Blurb = "Opens a star in the sky. Nine ghost foxes dive out of it, then the sky itself comes down. Once a run, saves your life.",
	Color = Color3.fromRGB(120, 236, 255), Scale = 0.78,
	Act = "Souls", Cooldown = 6, Range = 130, Damage = 24.4, Strike = 62, Blow = "Swoop", Count = 9, Finale = 6, Radius = 15, Slow = 0.55,
	Scrap = 0,
}

-- A run alone pays about 12,000 coins if you lose on wave 8, 33,000 on wave 15 and 58,000 on
-- wave 20. So a Forest Egg is a run or two, a Blood Moon Egg an evening, and a Sun Egg a good
-- while, which the user asked for. Mind the free ones in ShopConfig when these change.
-- Odds are out of a hundred. Everyone's very first egg is free. No pet is in two eggs, and
-- every rarity an egg has odds for needs a pet in it.
local eggs: { [string]: Egg } = {
	Forest = {
		Id = "Forest", Name = "Forest Egg", Model = "ForestEgg", Price = 25000, Color = Color3.fromRGB(150, 230, 120),
		Odds = { Common = 50, Uncommon = 28, Rare = 16, Epic = 4.8, Legendary = 1, Mythic = 0.2 },
		Pets = {
			"Fox", "Penguin", "Bat", "Toadstool", "Frog", "Hedgehog", "Boar", "Beaver", "Squirrel",
			"Gloop", "Piglet", "Bear", "Golem", "Treant", "Phoenix", "Stag",
		},
	},
	Moon = {
		Id = "Moon", Name = "Blood Moon Egg", Model = "MoonEgg", Price = 125000, Color = Color3.fromRGB(255, 84, 70),
		Odds = { Common = 38.4, Uncommon = 28, Rare = 20, Epic = 10, Legendary = 3, Mythic = 0.6 },
		Pets = {
			"Spider", "Rat", "Crow", "Skull", "Imp", "Ghost", "Cat", "Pumpkin", "Mummy",
			"Owl", "Gargoyle", "Werewolf", "Yeti", "Cerberus", "Dragon", "Moon",
		},
	},
	Sun = {
		Id = "Sun", Name = "Sun Egg", Model = "SunEgg", Price = 400000, Color = Color3.fromRGB(255, 196, 70),
		Odds = { Common = 31, Uncommon = 26, Rare = 22, Epic = 15, Legendary = 5, Mythic = 1 },
		Pets = {
			"Gecko", "Cactus", "Crab", "Bee", "Meerkat", "Cobra", "Tortoise", "Monkey", "Sunflower",
			"Scarab", "Camel", "Elephant", "Rooster", "Griffin", "Lion", "Sun",
		},
	},
}
PetConfig.EggOrder = { "Forest", "Moon", "Sun" }
-- What does not hatch has a page of its own in the pets menu, but is not an egg you can open.
local special: Egg = {
	Id = "Special", Name = "Special", Model = "Wheel", Price = 0, Color = Color3.fromRGB(255, 208, 70), Odds = {}, Pets = { "Whale", "Jackpot", "Axolotl", "Kitsune" },
}
-- And where to get those.
PetConfig.From = { Whale = "Day 7 of the daily login", Jackpot = "Won on the Lucky Wheel", Axolotl = "Comes with the Starter Bundle" } :: { [string]: string }
PetConfig.PageOrder = { "Forest", "Moon", "Sun", "Special" }

-- Every pet, page by page.
PetConfig.Order = {} :: { string }
for _, id in ipairs(PetConfig.PageOrder) do
	for _, pet in ipairs((eggs[id] or special).Pets) do
		table.insert(PetConfig.Order, pet)
	end
end

function PetConfig.Get(id: any): Pet?
	return if type(id) == "string" then pets[id] else nil
end

function PetConfig.GetEgg(id: any): Egg?
	return if type(id) == "string" then eggs[id] else nil
end

--[[ An egg, or the page of the others. ]]
function PetConfig.GetPage(id: any): Egg?
	return if id == special.Id then special else PetConfig.GetEgg(id)
end

--[[ An egg's odds with luck times the Legendary and the Mythic. What they gain the Common
     loses, so it is still a hundred in all. ]]
function PetConfig.OddsOf(egg: Egg, luck: number): { [string]: number }
	local odds = table.clone(egg.Odds)
	for _, rarity in ipairs({ "Legendary", "Mythic" }) do
		local more = (odds[rarity] or 0) * (luck - 1)
		odds[rarity] = (odds[rarity] or 0) + more
		odds.Common -= more
	end
	return odds
end

--[[ Coins for a copy taken apart. ]]
function PetConfig.ScrapOf(pet: Pet): number
	return pet.Scrap or PetConfig.Scrap[pet.Rarity]
end

--[[ The pets of a page that someone may see: an owner's pet only if they have it. ]]
function PetConfig.Shown(egg: Egg, owned: { [string]: number }): { string }
	local list = {}
	for _, id in ipairs(egg.Pets) do
		if not pets[id].Owner or (owned[id] or 0) > 0 then
			table.insert(list, id)
		end
	end
	return list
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

function PetConfig.HealPower(level: number): number
	return 1 + PetConfig.HealPerLevel * (level - 1)
end

local eggOf: { [string]: string } = {}
for _, id in ipairs(PetConfig.PageOrder) do
	for _, pet in ipairs((eggs[id] or special).Pets) do
		eggOf[pet] = id
	end
end

--[[ The most health one has at a level, in the first wave. ]]
function PetConfig.MaxHealth(pet: Pet, level: number): number
	return PetConfig.Health[eggOf[pet.Id]][pet.Rarity] * (if pet.Tough then PetConfig.Tough else 1) * (1 + PetConfig.HealthPerLevel * (level - 1))
end

export type State = { Health: number, Back: number? } -- 0 to 1; when it returns, in server time

--[[ How someone's pets are doing, slot by slot, from the PetHealth attribute: "83,-1735.2" is one
     with 83% left and one that is dead until then. Nothing there means all is well. ]]
function PetConfig.ReadHealth(text: any): { State }
	local list = {}
	if type(text) == "string" then
		for word in string.gmatch(text, "[^,]+") do
			local value = tonumber(word) or 100
			table.insert(list, if value < 0 then { Health = 0, Back = -value } else { Health = value / 100 })
		end
	end
	return list
end

-- How many times one use of what it does hurts, if every bit of it lands on the same enemy.
local function timesOf(pet: Pet): number
	local act = pet.Act
	return if act == "Quills" or act == "Bomb" or act == "Meteor" or act == "Roots" or act == "Breach" then pet.Count or 1
		elseif act == "Breath" then PetConfig.BreathTicks
		elseif act == "Beam" then PetConfig.BeamTicks
		elseif act == "Whirl" then PetConfig.WhirlTicks
		elseif act == "Souls" then (pet.Count or 1) + (pet.Finale or 0)
		elseif act == "Goo" then math.floor((pet.Seconds or 1) / 0.5)
		else 1
end

function PetConfig.Dps(pet: Pet, level: number): number
	return ((pet.Strike or 0) / PetConfig.StrikeEvery + pet.Damage * timesOf(pet) / pet.Cooldown) * PetConfig.Power(level)
end

-- What the menu's two buttons send instead of a pet.
PetConfig.PickBest, PetConfig.PickNone = "*Best", "*None"

--[[ The ones to take along out of those someone has: the most DPS, and those that do not fight
     only when there is nothing better. ]]
function PetConfig.Best(owned: { [string]: number }): { string }
	local list, worth = {}, {}
	for id, copies in pairs(owned) do
		local pet = pets[id]
		local level = PetConfig.LevelOf(copies)
		if pet and level > 0 then
			worth[id] = PetConfig.Dps(pet, level) * 100 + (table.find(PetConfig.Rarities, pet.Rarity) or 0) * 10 + level
			table.insert(list, id)
		end
	end
	table.sort(list, function(a, b)
		return if worth[a] == worth[b] then a < b else worth[a] > worth[b]
	end)
	while #list > PetConfig.MaxOut do
		table.remove(list)
	end
	return list
end

--[[ What the pets menu says about one at a level, most important first and never more than
     nine. Before the wave and its owner's upgrades, which PetService adds on top. ]]
function PetConfig.Facts(pet: Pet, level: number): { { Name: string, Value: string } }
	local facts = {}
	local function add(name: string, value: string)
		table.insert(facts, { Name = name, Value = value })
	end
	local power = PetConfig.Power(level)
	local function number(value: number): string
		return if value < 10 then (string.gsub(string.format("%.1f", value), "%.0$", "")) else tostring(math.round(value))
	end
	local act = pet.Act
	local times = timesOf(pet)
	local strike, damage = (pet.Strike or 0) * power, pet.Damage * power
	if strike + damage > 0 then
		add("DPS", number(PetConfig.Dps(pet, level)))
	end
	add("HEALTH", number(PetConfig.MaxHealth(pet, level)))
	if act == "Coins" then
		add("EXTRA COINS", string.format("+%d%%", math.round((PetConfig.CoinShare + PetConfig.CoinShareLevel * (level - 1)) * 100)))
	end
	if pet.Heal then
		add("HEALS", number(pet.Heal * PetConfig.HealPower(level)) .. " hp")
	end
	if strike > 0 then
		add("NORMAL HIT", number(strike))
	end
	if damage > 0 then
		add("SPECIAL", number(damage) .. (if act == "Souls" then " x" .. (pet.Count or 1) elseif times > 1 then " x" .. times else ""))
	end
	if pet.Finale then
		add("FINALE", number(damage * pet.Finale))
	end
	if act ~= "Coins" then
		add(if damage > 0 then "SPECIAL EVERY" else "EVERY", number(pet.Cooldown) .. "s")
	end
	if pet.Reborn then
		add("SAVES YOU", "Once a run")
	end
	if act == "Freeze" then
		add("FREEZES FOR", number((pet.Seconds or 1) + PetConfig.FreezePerLevel * (level - 1)) .. "s")
	end
	if pet.Slow then
		add("SLOWS", math.round(pet.Slow * 100) .. "%")
	end
	if pet.Element then
		add("ELEMENT", pet.Element)
	end
	if pet.Count and (act == "Zap" or act == "Breath" or act == "Freeze") then
		add("HITS UP TO", tostring(pet.Count))
	end
	if pet.Radius then
		add("AREA", number(pet.Radius) .. " studs")
	end
	local reach = if act == "Charge" then PetConfig.ChargeFar elseif act == "Whirl" then 0 else pet.Range
	if reach > 0 then
		add("REACH", number(reach) .. " studs")
	end
	while #facts > 9 do
		table.remove(facts)
	end
	return facts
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
