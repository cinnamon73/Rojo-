--!strict
--[[
	MonetizationConfig — everything that costs Robux: gamepasses and developer products.

	Each has to exist on the Creator Dashboard, and its id goes here. While an id is 0 the
	Treasury shows it as COMING SOON and nothing can be bought. Price is what the button says;
	what is really paid is set on the dashboard, so change both.

	Anything with Random set leads to a chance at something (coins and luck both go into
	eggs). Those are only shown to players whose country allows it: see PaidRandom in
	ShopService.
]]

local ShopConfig = require(script.Parent.ShopConfig)

export type Gamepass = {
	Id: number, OffSale: boolean?, -- made, but not for sale on Roblox yet: take this out once it is
	 Name: string, Description: string, Price: number, Model: string, Color: Color3, Random: boolean?,
}
export type Product = {
	Id: number, Name: string, Description: string, Price: number, Model: string, Color: Color3,
	Grant: { ShopConfig.Reward }, Random: boolean?, Tag: string?, -- a word on its corner
}

local MonetizationConfig = {}

-- These people have every gamepass without buying it: hawkwonder and loloponds.
MonetizationConfig.Gifted = { 81858210, 1412124691 }

-- The owners: hawkwonder and loloponds. They get the OWNER tag, and the pet and trail marked
-- Owner in PetConfig and ShopConfig, which no menu ever mentions to anyone else.
MonetizationConfig.Owners = { 81858210, 1412124691 }

-- And these start without any, whatever Roblox says, to see the game as someone who has
-- bought nothing. It is needed because Roblox gives a pass to whoever made it. Out of Gifted
-- first, and never leave anyone here who has paid.
MonetizationConfig.Withheld = {} :: { number }

local GOLD = Color3.fromRGB(255, 190, 60)

MonetizationConfig.Gamepasses = {
	AutoHatch = {
		Id = 2135475039, Name = "Auto Open", Price = 100, Model = "ForestEgg", Color = Color3.fromRGB(150, 230, 120),
		Description = "Eggs keep opening by themselves until you stop them.",
	},
	TripleHatch = {
		Id = 2135600893, Name = "Open 3x", Price = 100, Model = "SunEgg", Color = Color3.fromRGB(255, 196, 70),
		Description = "Open three eggs at once.",
	},
	DoubleCoins = {
		Id = 2135495081, Name = "2x Coins", Price = 249, Model = "CoinPile", Color = GOLD,
		Description = "Double coins from every fight, forever.",
	},
	LuckyEggs = {
		Id = 2135211741, Name = "1.5x Egg Luck", Price = 199, Model = "LuckyEgg", Color = Color3.fromRGB(110, 230, 110), Random = true,
		Description = "1.5x Legendary and Mythic odds on every egg, forever.",
	},
	VIP = {
		Id = 2135207725, Name = "VIP", Price = 299, Model = "Crown", Color = Color3.fromRGB(255, 110, 120),
		Description = "+25% coins, a VIP tag and a golden aura.",
	},
	-- A class: see Pass in ClassConfig. Not made on the dashboard yet, and the price is a guess.
	Zealot = {
		Id = 0, Name = "The Zealot", Price = 399, Model = "Zealot", Color = Color3.fromRGB(255, 150, 46),
		Description = "A new class: no guns, a burning sun for a head, and an axe to match.",
	},
} :: { [string]: Gamepass }
MonetizationConfig.PassOrder = { "VIP", "Zealot", "DoubleCoins", "LuckyEggs", "AutoHatch", "TripleHatch" }

MonetizationConfig.Products = {
	StarterBundle = {
		Id = 3756340465, Name = "Starter Bundle", Price = 40, Model = "Starter", Color = Color3.fromRGB(190, 120, 255), Random = true,
		Description = "Nova, a Mythic pet you get nowhere else, with 75,000 coins, a Coin Booster and a Lucky Clover. One each.",
		Grant = ShopConfig.Bundle,
	},
	Coins50k = {
		Id = 3756340691, Name = "Bag of Coins", Price = 49, Model = "CoinBag", Color = GOLD, Random = true,
		Description = "50,000 coins", Grant = { { Coins = 50000 } },
	},
	Coins150k = {
		Id = 3756340696, Name = "Heap of Coins", Price = 119, Model = "CoinPile", Color = GOLD, Random = true,
		Description = "150,000 coins", Grant = { { Coins = 150000 } }, Tag = "+23%",
	},
	Coins500k = {
		Id = 3756340704, Name = "Chest of Coins", Price = 299, Model = "CoinChest", Color = GOLD, Random = true,
		Description = "500,000 coins", Grant = { { Coins = 500000 } }, Tag = "+63%",
	},
	Coins1500k = {
		Id = 3756340712, Name = "Dragon's Hoard", Price = 699, Model = "Treasure", Color = GOLD, Random = true,
		Description = "1,500,000 coins", Grant = { { Coins = 1500000 } }, Tag = "BEST VALUE",
	},
	-- An hour is four of the potions from the coin shop, to drink whenever you like.
	CoinBoost1H = {
		Id = 3756340715, Name = "Coin Booster", Price = 25, Model = "CoinPotion", Color = GOLD,
		Description = "1 hour of double coins (4 potions)", Grant = { { Item = "CoinBoost", Count = 4 } },
	},
	PetBoost1H = {
		Id = 3756340722, Name = "Pet Treats", Price = 25, Model = "PetPotion", Color = Color3.fromRGB(255, 110, 140),
		Description = "1 hour of +5% pet damage (4 potions)", Grant = { { Item = "PetBoost", Count = 4 } },
	},
	LuckBoost1H = {
		Id = 3756340728, Name = "Lucky Clover", Price = 25, Model = "LuckPotion", Color = Color3.fromRGB(110, 230, 110), Random = true,
		Description = "1 hour of better egg odds (4 potions)", Grant = { { Item = "LuckBoost", Count = 4 } },
	},
	AllBoosts1H = {
		Id = 3756340733, Name = "All Three", Price = 65, Model = "Gift", Color = Color3.fromRGB(190, 120, 255), Random = true, Tag = "SAVE 10",
		Description = "1 hour of every booster (12 potions)",
		Grant = { { Item = "CoinBoost", Count = 4 }, { Item = "PetBoost", Count = 4 }, { Item = "LuckBoost", Count = 4 } },
	},
} :: { [string]: Product }
MonetizationConfig.CoinOrder = { "Coins50k", "Coins150k", "Coins500k", "Coins1500k" }
MonetizationConfig.BoostOrder = { "CoinBoost1H", "PetBoost1H", "LuckBoost1H", "AllBoosts1H" }

--[[
	Everything on Fergus's shelves can be had for Robux as well: { id, price }. One potion costs
	a little more than one out of the four in the Treasury. Trails and auras go up with what they
	cost in coins, and the last one is not sold for coins at all. They are products, not
	gamepasses, and are kept in the profile like the ones bought with coins.
]]
MonetizationConfig.Shelf = {
	CoinBoost = { 3756446219, 7 }, LuckBoost = { 3756446260, 7 }, PetBoost = { 3756446303, 7 }, Experience = { 3756446331, 7 }, SecondWind = { 3756446376, 12 }, HeadStart = { 3756446405, 9 }, Reroll = { 3756446429, 5 },
	Ember = { 3756446451, 29 }, Frost = { 3756446493, 39 }, Toxic = { 3756446529, 49 }, Royal = { 3756446557, 79 }, Blood = { 3756446604, 99 }, Rainbow = { 3756446624, 149 },
	Fireflies = { 3756446642, 39 }, Cinders = { 3756446677, 49 }, Snowfall = { 3756446710, 69 }, Void = { 3756446739, 99 }, Sunfire = { 3756446775, 149 },
	Aurora = { 3756445543, 249 },
} :: { [string]: { number } }
for id, sale in pairs(MonetizationConfig.Shelf) do
	local item, look = ShopConfig.Items[id], ShopConfig.Cosmetics[id]
	MonetizationConfig.Products["Shelf" .. id] = {
		Id = sale[1], Price = sale[2], Name = if look then look.Name else item.Name,
		Description = if look then "Yours for good." else item.Blurb,
		Model = if look then "" else item.Model, Color = if look then look.Colors[1] else item.Color,
		Random = id == "LuckBoost",
		Grant = { if look then { Look = id } else { Item = id } },
	}
end

--[[ True when an id has actually been filled in. ]]
function MonetizationConfig.IsConfigured(entry: { Id: number }): boolean
	return type(entry.Id) == "number" and entry.Id > 0
end

--[[ True when it can be bought just now. ]]
function MonetizationConfig.OnSale(entry: any): boolean
	return MonetizationConfig.IsConfigured(entry) and not entry.OffSale
end

--[[ Reverse lookup for ProcessReceipt, which only gets a numeric product id. ]]
function MonetizationConfig.GetProductById(productId: number): (string?, Product?)
	for key, product in pairs(MonetizationConfig.Products) do
		if product.Id == productId and product.Id > 0 then
			return key, product
		end
	end
	return nil, nil
end

function MonetizationConfig.GetGamepassById(passId: number): (string?, Gamepass?)
	for key, pass in pairs(MonetizationConfig.Gamepasses) do
		if pass.Id == passId and pass.Id > 0 then
			return key, pass
		end
	end
	return nil, nil
end

--[[ Human-readable list of everything still needing a dashboard id. ]]
function MonetizationConfig.GetUnconfigured(): { string }
	local missing = {}
	for key, pass in pairs(MonetizationConfig.Gamepasses) do
		if not MonetizationConfig.IsConfigured(pass) then
			table.insert(missing, string.format("Gamepass.%s (%s)", key, pass.Name))
		end
	end
	for key, product in pairs(MonetizationConfig.Products) do
		if not MonetizationConfig.IsConfigured(product) then
			table.insert(missing, string.format("Product.%s (%s)", key, product.Name))
		end
	end
	table.sort(missing)
	return missing
end

return MonetizationConfig
