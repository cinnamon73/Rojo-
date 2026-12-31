--!strict
--[[
	ShopConfig — everything there is to buy, claim or win outside a run.

	  Items       potions, perks and free eggs. You keep them in your bag until you use them
	  Cosmetics   trails and auras, kept for good. Only looks
	  Deals       three things a day for less
	  Playtime    presents for time played today
	  Wheel       a free spin every few hours
	  Bundle      the starter bundle
	What costs Robux, and for how much, is MonetizationConfig. ShopService decides all of it on
	the server, BoostService works out what a running potion does, and StoreKit and the
	controllers that use it draw the windows. The pictures are tools/blender_shop.py, kept
	with the pets in ServerStorage.PetModels.
]]

export type Item = {
	Id: string,
	Name: string,
	Blurb: string,
	Kind: string, -- "Boost" runs for Seconds, "Perk" is for one run, "Token" is spent on the spot, "Egg" opens at the hatchery, "Heal" is drunk in a run, "Revive" is for a pet that has died in one
	Model: string,
	Color: Color3,
	Price: number?, -- in coins; without one it is not sold for coins
	Boost: string?,
	Egg: string?,
	Heal: number?, -- share of your health
	Safe: number?, -- seconds nothing can hurt you afterwards
}
export type Cosmetic = {
	Id: string, Name: string, Kind: string, -- "Trail" or "Aura"
	Price: number?, Pass: string?, -- comes with this gamepass instead
	Owner: boolean?, -- only for the owners of the game; nobody else's menu shows it
	Grand: string?, -- of a trail that is more than a ribbon: "Braid" is the owners', "Veil" the best that is sold
	Colors: { Color3 }, Look: string?, -- of an aura: Fireflies, Embers, Snow, Void or Dust
}
export type Reward = { Coins: number?, Item: string?, Count: number?, Pet: string?, Look: string? }

local ShopConfig = {}

--========================================================================
-- Potions and perks
--========================================================================

ShopConfig.BoostSeconds = 900 -- of one potion; more of them add up
ShopConfig.MostBoost = 6 * 3600
-- When a potion's time runs. It never does while you are away.
ShopConfig.BoostRuns = { Coins = "Run", Pets = "Run", Luck = "Lobby" } :: { [string]: string }
ShopConfig.BoostOrder = { "Coins", "Pets", "Luck" }

ShopConfig.CoinBoost = 1 -- added to 1, so this is double
ShopConfig.PassCoins = 1
ShopConfig.VipCoins = 0.25
ShopConfig.PetBoost = 1.05
ShopConfig.LuckBoost = 0.5 -- added to 1, so 1.5 times the odds of a Legendary and a Mythic. The boards on the eggs show it
ShopConfig.PassLuck = 0.5
ShopConfig.VipLuck = 0.25 -- they all add up: 2.25 times with the three of them
ShopConfig.ExperienceBoost = 0.25 -- for the whole team,
ShopConfig.MostExperience = 0.5 -- and no more than this however many of them bring one
-- The Undying Heart, which began as the Second Wind and keeps that id in saves and products.
ShopConfig.SecondWindHealth = 1
ShopConfig.SecondWindSafe = 3 -- seconds nothing can hurt you afterwards
ShopConfig.RerollsPerRun = 3
ShopConfig.MostOfOne = 99

local GOLD, GREEN, PINK = Color3.fromRGB(255, 190, 60), Color3.fromRGB(110, 230, 110), Color3.fromRGB(255, 110, 140)

ShopConfig.Items = {
	CoinBoost = {
		Id = "CoinBoost", Name = "Coin Booster", Kind = "Boost", Boost = "Coins", Model = "CoinPotion", Color = GOLD, Price = 15000,
		Blurb = "Double coins for 15 minutes of fighting.",
	},
	LuckBoost = {
		Id = "LuckBoost", Name = "Lucky Clover", Kind = "Boost", Boost = "Luck", Model = "LuckPotion", Color = GREEN, Price = 40000,
		Blurb = "1.5x Legendary and Mythic egg odds, 15 minutes on the island.",
	},
	PetBoost = {
		Id = "PetBoost", Name = "Pet Treats", Kind = "Boost", Boost = "Pets", Model = "PetPotion", Color = PINK, Price = 20000,
		Blurb = "Your pets hit 5% harder for 15 minutes of fighting.",
	},
	Experience = {
		Id = "Experience", Name = "XP Booster", Kind = "Perk", Model = "StarPotion", Color = Color3.fromRGB(100, 180, 255), Price = 15000,
		Blurb = "Your whole team levels up 25% faster for one run.",
	},
	SecondWind = {
		Id = "SecondWind", Name = "Undying Heart", Kind = "Perk", Model = "WingHeart", Color = Color3.fromRGB(255, 90, 100), Price = 25000,
		Blurb = "At 0 health it heals you to full instead of dying. Once a run, only used up if it saves you.",
	},
	PetRevive = {
		Id = "PetRevive", Name = "Revive Biscuit", Kind = "Revive", Model = "PetRevive", Color = Color3.fromRGB(255, 170, 90), Price = 50000,
		Blurb = "Press V in a run. A pet that has died is back at once, at full health.",
	},
	HeadStart = {
		Id = "HeadStart", Name = "Head Start", Kind = "Perk", Model = "WingBoot", Color = Color3.fromRGB(230, 160, 90), Price = 20000,
		Blurb = "Begin the run with one extra upgrade.",
	},
	Reroll = {
		Id = "Reroll", Name = "Reroll Token", Kind = "Token", Model = "Dice", Color = Color3.fromRGB(190, 120, 255), Price = 8000,
		Blurb = "Press 4 at your level-up cards to swap them. Up to 3 a run.",
	},
	Mossbrew = {
		Id = "Mossbrew", Name = "Mossbrew", Kind = "Heal", Heal = 0.25, Model = "Mossbrew", Color = Color3.fromRGB(120, 220, 90), Price = 3000,
		Blurb = "Press Q in a run. Heals a quarter of your health.",
	},
	Hearthbrew = {
		Id = "Hearthbrew", Name = "Hearthbrew", Kind = "Heal", Heal = 0.5, Model = "Hearthbrew", Color = Color3.fromRGB(255, 160, 50), Price = 6500,
		Blurb = "Press E in a run. Heals half of your health.",
	},
	Kingsblood = {
		Id = "Kingsblood", Name = "Kingsblood", Kind = "Heal", Heal = 0.75, Model = "Kingsblood", Color = Color3.fromRGB(240, 50, 80), Price = 11000,
		Blurb = "Press Z in a run. Heals three quarters of your health.",
	},
	PhoenixDraught = {
		Id = "PhoenixDraught", Name = "Phoenix Draught", Kind = "Heal", Heal = 1, Safe = 2, Model = "PhoenixDraught", Color = Color3.fromRGB(255, 120, 40), Price = 18000,
		Blurb = "Press X in a run. Heals you to full, and nothing can hurt you for 2 seconds.",
	},
	EggForest = {
		Id = "EggForest", Name = "Free Forest Egg", Kind = "Egg", Egg = "Forest", Model = "ForestEgg", Color = Color3.fromRGB(150, 230, 120),
		Blurb = "The next Forest Egg you open costs nothing.",
	},
	EggMoon = {
		Id = "EggMoon", Name = "Free Blood Moon Egg", Kind = "Egg", Egg = "Moon", Model = "MoonEgg", Color = Color3.fromRGB(255, 84, 70),
		Blurb = "The next Blood Moon Egg you open costs nothing.",
	},
	EggSun = {
		Id = "EggSun", Name = "Free Sun Egg", Kind = "Egg", Egg = "Sun", Model = "SunEgg", Color = Color3.fromRGB(255, 196, 70),
		Blurb = "The next Sun Egg you open costs nothing.",
	},
} :: { [string]: Item }
-- For coins, in the order they stand on the shelf.
ShopConfig.ForCoins = { "CoinBoost", "LuckBoost", "PetBoost", "PetRevive", "Experience", "SecondWind", "HeadStart", "Reroll" }
-- The health potions, by the key that drinks them.
ShopConfig.Potions = { "Mossbrew", "Hearthbrew", "Kingsblood", "PhoenixDraught" }
ShopConfig.PotionKeys = { Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.Z, Enum.KeyCode.X }
ShopConfig.ReviveKey = Enum.KeyCode.V
ShopConfig.DrinkSeconds = 2.3 -- with no guns in your hands
ShopConfig.DrinkHealsAt = 1.25
ShopConfig.DrinkCooldown = 12 -- between one and the next, whichever they are
ShopConfig.ItemOrder = { "Mossbrew", "Hearthbrew", "Kingsblood", "PhoenixDraught", "CoinBoost", "LuckBoost", "PetBoost", "PetRevive", "Experience", "SecondWind", "HeadStart", "Reroll", "EggForest", "EggMoon", "EggSun" }

--[[ How many times the odds of the best pets someone has, with a clover running, with the pass and as a VIP. "vip" counts only where paying for chances is allowed. ]]
function ShopConfig.LuckTimes(clover: boolean, pass: boolean, vip: boolean): number
	return 1 + (if clover then ShopConfig.LuckBoost else 0) + (if pass then ShopConfig.PassLuck else 0) + (if vip then ShopConfig.VipLuck else 0)
end

--[[ How many eggs of a kind they can open for nothing. The first one ever is always free. ]]
function ShopConfig.FreeEggs(profile: any, eggId: string): number
	local free = profile and profile.Shop and profile.Shop.Items["Egg" .. eggId] or 0
	if profile and profile.Pets and profile.Pets.Eggs == 0 and eggId == "Forest" then
		free += 1
	end
	return free
end

--========================================================================
-- Looks
--========================================================================

local function rgb(...: number): Color3
	return Color3.fromRGB(...)
end

ShopConfig.Cosmetics = {
	Ember = { Id = "Ember", Name = "Ember Trail", Kind = "Trail", Price = 50000, Colors = { rgb(255, 210, 90), rgb(255, 90, 30) } },
	Frost = { Id = "Frost", Name = "Frost Trail", Kind = "Trail", Price = 75000, Colors = { rgb(235, 252, 255), rgb(90, 190, 255) } },
	Toxic = { Id = "Toxic", Name = "Slime Trail", Kind = "Trail", Price = 100000, Colors = { rgb(200, 255, 120), rgb(40, 190, 70) } },
	Royal = { Id = "Royal", Name = "Royal Trail", Kind = "Trail", Price = 200000, Colors = { rgb(255, 226, 120), rgb(150, 70, 240) } },
	Blood = { Id = "Blood", Name = "Blood Trail", Kind = "Trail", Price = 300000, Colors = { rgb(255, 80, 60), rgb(90, 0, 20) } },
	Rainbow = {
		Id = "Rainbow", Name = "Rainbow Trail", Kind = "Trail", Price = 500000,
		Colors = { rgb(255, 80, 80), rgb(255, 190, 60), rgb(110, 240, 100), rgb(70, 190, 255), rgb(200, 90, 255) },
	},
	Fireflies = { Id = "Fireflies", Name = "Fireflies", Kind = "Aura", Look = "Fireflies", Price = 80000, Colors = { rgb(230, 255, 130), rgb(130, 220, 90) } },
	Cinders = { Id = "Cinders", Name = "Cinder Aura", Kind = "Aura", Look = "Embers", Price = 120000, Colors = { rgb(255, 200, 80), rgb(255, 70, 20) } },
	Snowfall = { Id = "Snowfall", Name = "Snowfall", Kind = "Aura", Look = "Snow", Price = 160000, Colors = { rgb(255, 255, 255), rgb(160, 220, 255) } },
	Void = { Id = "Void", Name = "Void Aura", Kind = "Aura", Look = "Void", Price = 300000, Colors = { rgb(190, 90, 255), rgb(40, 0, 90) } },
	Sunfire = { Id = "Sunfire", Name = "Sunfire Aura", Kind = "Aura", Look = "Embers", Price = 500000, Colors = { rgb(255, 250, 200), rgb(255, 170, 30) } },
	Vip = { Id = "Vip", Name = "VIP Aura", Kind = "Aura", Look = "Dust", Pass = "VIP", Colors = { rgb(255, 240, 170), rgb(255, 196, 60) } },
	Sovereign = { Id = "Sovereign", Name = "Owner Trail", Kind = "Trail", Owner = true, Grand = "Braid", Colors = { rgb(255, 178, 30), rgb(255, 44, 170), rgb(112, 32, 255), rgb(16, 176, 255) } },
	-- For Robux only, and next to the owners' the best there is.
	Aurora = { Id = "Aurora", Name = "Aurora Trail", Kind = "Trail", Grand = "Veil", Colors = { rgb(30, 255, 150), rgb(20, 190, 255), rgb(110, 50, 255), rgb(196, 60, 255) } },
} :: { [string]: Cosmetic }
ShopConfig.Exclusive = "Aurora" -- has a place of its own in the shop
ShopConfig.CosmeticOrder = { "Ember", "Frost", "Toxic", "Royal", "Blood", "Rainbow", "Fireflies", "Cinders", "Snowfall", "Void", "Sunfire", "Vip" }
-- What the bag goes through. The shop and its deals never have an owner's things.
ShopConfig.BagOrder = table.clone(ShopConfig.CosmeticOrder)
table.insert(ShopConfig.BagOrder, 1, "Sovereign")
table.insert(ShopConfig.BagOrder, 2, ShopConfig.Exclusive)

--========================================================================
-- Every day
--========================================================================

ShopConfig.DealShare = 0.7 -- what is left of the price

--[[ Days since 1970. Everything daily changes at midnight, UTC. ]]
function ShopConfig.Day(now: number): number
	return now // 86400
end

--[[ Today's three: two for the bag and one to wear. The same for everyone, once each. ]]
function ShopConfig.Deals(day: number): { { Id: string, Price: number, Full: number } }
	local random = Random.new(day * 7919 + 17)
	local items = table.clone(ShopConfig.ForCoins)
	table.remove(items, table.find(items, "PetRevive")) -- strong, so never cheaper
	local looks = {}
	for _, id in ipairs(ShopConfig.CosmeticOrder) do
		if ShopConfig.Cosmetics[id].Price then
			table.insert(looks, id)
		end
	end
	local picked = {
		table.remove(items, random:NextInteger(1, #items)) :: string,
		table.remove(items, random:NextInteger(1, #items)) :: string,
		looks[random:NextInteger(1, #looks)],
	}
	local deals = {}
	for i, id in ipairs(picked) do
		local full = ((ShopConfig.Items[id] or ShopConfig.Cosmetics[id]) :: any).Price
		deals[i] = { Id = id, Full = full, Price = math.floor(full * ShopConfig.DealShare / 100) * 100 }
	end
	return deals
end

-- One for each day that someone plays, and after the last it starts over. This many missed days in
-- a row are forgiven, presents and all. Any more are skipped, but the streak never goes back.
ShopConfig.LoginSaves = 1
ShopConfig.Login = {
	{ Coins = 5000 },
	{ Item = "Reroll", Count = 2 },
	{ Coins = 20000 },
	{ Item = "LuckBoost" },
	{ Item = "PetRevive" },
	{ Item = "EggSun" },
	{ Pet = "Whale" },
} :: { Reward }

--[[ Which of those a streak has come to. ]]
function ShopConfig.LoginPlace(streak: number): number
	return (math.max(streak, 1) - 1) % #ShopConfig.Login + 1
end

-- Presents for minutes played today, whatever you were doing.
-- Saves remember which were opened by their place, so add new ones at the end.
ShopConfig.Playtime = {
	{ Minutes = 5, Reward = { Coins = 2500 } },
	{ Minutes = 10, Reward = { Item = "Reroll" } },
	{ Minutes = 20, Reward = { Coins = 7500 } },
	{ Minutes = 30, Reward = { Item = "CoinBoost" } },
	{ Minutes = 45, Reward = { Item = "LuckBoost" } },
	{ Minutes = 60, Reward = { Item = "EggForest" } },
	{ Minutes = 75, Reward = { Item = "Hearthbrew", Count = 2 } },
	{ Minutes = 90, Reward = { Coins = 15000 } },
	{ Minutes = 105, Reward = { Item = "PetBoost" } },
	{ Minutes = 120, Reward = { Item = "EggMoon" } },
	{ Minutes = 150, Reward = { Item = "SecondWind" } },
	{ Minutes = 180, Reward = { Coins = 30000 } },
	{ Minutes = 210, Reward = { Item = "Reroll", Count = 3 } },
	{ Minutes = 240, Reward = { Item = "Kingsblood", Count = 2 } },
	{ Minutes = 270, Reward = { Item = "Experience", Count = 2 } },
	{ Minutes = 300, Reward = { Coins = 60000 } },
	{ Minutes = 330, Reward = { Item = "LuckBoost", Count = 2 } },
	{ Minutes = 360, Reward = { Item = "EggMoon" } },
	{ Minutes = 420, Reward = { Item = "PhoenixDraught", Count = 3 } },
	{ Minutes = 480, Reward = { Item = "EggSun" } },
} :: { { Minutes: number, Reward: Reward } }

--========================================================================
-- The wheel
--========================================================================

ShopConfig.SpinHours = 5
ShopConfig.VipSpinHours = 3
-- Odds are out of a hundred, and clockwise from the top like the slices of the model.
ShopConfig.Wheel = {
	{ Odds = 30, Reward = { Coins = 5000 }, Color = rgb(214, 44, 64) },
	{ Odds = 8, Reward = { Item = "EggForest" }, Color = rgb(255, 196, 60) },
	{ Odds = 16, Reward = { Item = "Reroll" }, Color = rgb(108, 50, 176) },
	{ Odds = 4, Reward = { Coins = 50000 }, Color = rgb(40, 170, 110) },
	{ Odds = 10.9, Reward = { Item = "PetBoost" }, Color = rgb(40, 110, 220) },
	{ Odds = 20, Reward = { Coins = 12500 }, Color = rgb(255, 130, 40) },
	{ Odds = 1, Reward = { Item = "EggMoon" }, Color = rgb(210, 60, 150) },
	{ Odds = 10, Reward = { Item = "CoinBoost" }, Color = rgb(30, 160, 180) },
	{ Odds = 0.1, Reward = { Pet = "Jackpot" }, Color = rgb(64, 40, 96) },
} :: { { Odds: number, Reward: Reward, Color: Color3 } }
ShopConfig.SpinSeconds = 5.5 -- how long it turns on your screen

--[[ When someone's next free spin is, in os.time. `vip` counts only where paying for more
     spins is allowed. ]]
function ShopConfig.NextSpin(last: number, vip: boolean): number
	return last + (if vip then ShopConfig.VipSpinHours else ShopConfig.SpinHours) * 3600
end

--========================================================================
-- The starter bundle
--========================================================================

ShopConfig.BundleSeconds = 30 * 60 -- how long it is offered each time you join
ShopConfig.Bundle = {
	{ Pet = "Axolotl" }, { Coins = 75000 }, { Item = "CoinBoost" }, { Item = "LuckBoost" },
} :: { Reward }

return ShopConfig
