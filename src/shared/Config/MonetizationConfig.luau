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
	 Name: string, Description: string, Price: number, Model: string, Color: Color3,
}
export type Product = {
	Id: number, Name: string, Description: string, Price: number, Model: string, Color: Color3,
	Grant: { ShopConfig.Reward }, Random: boolean?, Tag: string?, -- a word on its corner
}

local MonetizationConfig = {}

-- These people have every gamepass without buying it: hawkwonder and loloponds.
MonetizationConfig.Gifted = { 81858210, 1412124691 }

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
		Id = 2135495081, OffSale = true, Name = "2x Coins", Price = 249, Model = "CoinPile", Color = GOLD,
		Description = "Double coins from every fight, forever.",
	},
	VIP = {
		Id = 2135207725, OffSale = true, Name = "VIP", Price = 199, Model = "Crown", Color = Color3.fromRGB(255, 110, 120),
		Description = "+25% coins, a VIP tag and a golden aura.",
	},
} :: { [string]: Gamepass }
MonetizationConfig.PassOrder = { "VIP", "DoubleCoins", "AutoHatch", "TripleHatch" }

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
		Id = 3756340715, Name = "Coin Booster", Price = 39, Model = "CoinPotion", Color = GOLD,
		Description = "1 hour of double coins (4 potions)", Grant = { { Item = "CoinBoost", Count = 4 } },
	},
	PetBoost1H = {
		Id = 3756340722, Name = "Pet Treats", Price = 39, Model = "PetPotion", Color = Color3.fromRGB(255, 110, 140),
		Description = "1 hour of +25% pet damage (4 potions)", Grant = { { Item = "PetBoost", Count = 4 } },
	},
	LuckBoost1H = {
		Id = 3756340728, Name = "Lucky Clover", Price = 39, Model = "LuckPotion", Color = Color3.fromRGB(110, 230, 110), Random = true,
		Description = "1 hour of better egg odds (4 potions)", Grant = { { Item = "LuckBoost", Count = 4 } },
	},
	AllBoosts1H = {
		Id = 3756340733, Name = "All Three", Price = 99, Model = "Gift", Color = Color3.fromRGB(190, 120, 255), Random = true, Tag = "SAVE 18",
		Description = "1 hour of every booster (12 potions)",
		Grant = { { Item = "CoinBoost", Count = 4 }, { Item = "PetBoost", Count = 4 }, { Item = "LuckBoost", Count = 4 } },
	},
} :: { [string]: Product }
MonetizationConfig.CoinOrder = { "Coins50k", "Coins150k", "Coins500k", "Coins1500k" }
MonetizationConfig.BoostOrder = { "CoinBoost1H", "PetBoost1H", "LuckBoost1H", "AllBoosts1H" }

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
