--!strict
--[[
	CoinShopController — what Fergus sells: today's three deals, potions and perks, and
	trails and auras, for coins or for Robux, and one trail that is for Robux only. MerchantController opens it when you talk to him. The server does
	the selling (ShopService); what there is and what it costs is ShopConfig, and MonetizationConfig.Shelf in Robux.
]]

local Config = game:GetService("ReplicatedStorage"):WaitForChild("Config")
local MonetizationConfig = require(Config.MonetizationConfig)
local ShopConfig = require(Config.ShopConfig)
local Players = game:GetService("Players")
local UIModules = game:GetService("ReplicatedStorage"):WaitForChild("Modules"):WaitForChild("UI")
local Create = require(UIModules.Create)
local Theme = require(UIModules.Theme)

local Kit = require(script.Parent.StoreKit)

local CoinShopController = {}

local WIDE, TALL, EDGE, GAP = 1340, 960, 28, 10
local HEALTH_AT = 534 -- where the health potions start; what is under them starts this much lower
local HEALTH_TALL = 148
local MINT = Color3.fromRGB(120, 226, 160)

local window: Kit.Window
local note: TextLabel
local deals: { { Id: string, Price: number, Full: number, Card: Kit.Card } } = {}
local dealDay = 0
local best: Kit.Card
local BEST = 344 -- how wide the card of the best trail is
local items: { [string]: Kit.Card } = {}
local looks: { [string]: Kit.Card } = {}

--[[ A ribbon or a ring of sparks, for something that is only colours. ]]
local function swatch(look: ShopConfig.Cosmetic): (Instance, UDim2, UDim2) -> ()
	local points = {}
	for i, color in ipairs(look.Colors) do
		points[i] = ColorSequenceKeypoint.new((i - 1) / (#look.Colors - 1), color)
	end
	return function(parent, size, position)
		local box = Create.new("Frame", { Name = "Swatch", Size = size, Position = position, BackgroundTransparency = 1, Parent = parent })
		if look.Kind == "Trail" then
			for i = 0, 2 do
				Create.new("Frame", {
					Name = "Ribbon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.3 + i * 0.2), Size = UDim2.fromScale(0.86 - i * 0.16, 0.13),
					BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Rotation = -14, Parent = box,
				}, { Create.Corner(UDim.new(1, 0)), Create.new("UIGradient", { Color = ColorSequence.new(points), Transparency = NumberSequence.new(0, 0.75) }) })
			end
		else
			for i = 0, 8 do
				local angle = i / 9 * math.pi * 2
				local big = 0.12 + (i % 3) * 0.05
				Create.new("Frame", {
					Name = "Spark", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5 + math.cos(angle) * 0.24, 0.5 + math.sin(angle) * 0.34),
					Size = UDim2.fromScale(big, big), SizeConstraint = Enum.SizeConstraint.RelativeYY, Rotation = 45, BackgroundColor3 = look.Colors[1]:Lerp(look.Colors[#look.Colors], i % 3 / 2), BorderSizePixel = 0, Parent = box,
				}, { Create.Corner(UDim.new(0.3, 0)) })
			end
		end
	end
end
CoinShopController.Swatch = swatch

local function color(id: string): Color3
	local look = ShopConfig.Cosmetics[id]
	return if look then look.Colors[1]:Lerp(look.Colors[#look.Colors], 0.4) else ShopConfig.Items[id].Color
end

--[[ What it costs in Robux, for its button. Nothing if it cannot be had for that. ]]
local function robux(id: string): string?
	local product: any = MonetizationConfig.Products["Shelf" .. id]
	if not product or not MonetizationConfig.OnSale(product) or product.Random and Players.LocalPlayer:GetAttribute("PaidRandom") ~= true then
		return nil
	end
	return Kit.Robux .. " " .. product.Price
end

local function payRobux(id: string): () -> ()
	return function()
		if (Kit.Shop().Items[id] or 0) >= ShopConfig.MostOfOne then
			Kit.Toast("Your bag is full of those.", Theme.Color.Warning)
			return
		end
		Kit.Offer(nil, "Shelf" .. id)
	end
end

--[[ Today's three. Made again when the day changes. ]]
local function layDeals(day: number)
	for _, deal in ipairs(deals) do
		deal.Card.Frame:Destroy()
	end
	deals, dealDay = {}, day
	local wide = (WIDE - EDGE * 2 - BEST - GAP * 3) / 3
	for index, deal in ipairs(ShopConfig.Deals(day)) do
		local look, item = ShopConfig.Cosmetics[deal.Id], ShopConfig.Items[deal.Id]
		local card = Kit.Card(window.Body, {
			Name = "Deal" .. index, X = EDGE + (index - 1) * (wide + GAP), Y = 112, Wide = wide, Tall = 124, Flat = true, Picture = 88,
			Model = item and item.Model, Swatch = look and swatch(look), Color = color(deal.Id),
		}, function()
			Kit.Ask("Deal", index)
		end)
		deals[index] = { Id = deal.Id, Price = deal.Price, Full = deal.Full, Card = card }
	end
end

local function draw()
	local day = ShopConfig.Day(os.time())
	if day ~= dealDay then
		layDeals(day)
	end
	local shop, wardrobe, coins = Kit.Shop(), Kit.Looks(), Kit.Purse()
	window.Coins.Text = Kit.Comma(coins) .. " coins"
	local taken = if shop.Deals.Day == day then shop.Deals.Taken else {}
	for _, deal in ipairs(deals) do
		local look: any = ShopConfig.Cosmetics[deal.Id]
		local thing: any = look or ShopConfig.Items[deal.Id]
		local gone = taken[deal.Id] or look and wardrobe.Owned[deal.Id]
		deal.Card.Set({
			Title = thing.Name, Blurb = string.format('<font color="#%s"><s>%s</s> coins</font>', Theme.Color.TextDim:ToHex(), Kit.Comma(deal.Full)),
			Tag = if gone then nil else "-30%", Button = if gone then "GOT IT" else Kit.Comma(deal.Price), Dull = gone or coins < deal.Price,
		})
	end
	local exclusive = ShopConfig.Exclusive
	local wearing = wardrobe.Equipped.Trail == exclusive
	best.Set({
		Title = ShopConfig.Cosmetics[exclusive].Name, Blurb = "Curtains of northern lights behind you and your pets.", Tag = "ROBUX ONLY",
		Button = if not wardrobe.Owned[exclusive] then robux(exclusive) or "COMING SOON" elseif wearing then "TAKE OFF" else "WEAR",
		ButtonColor = if wardrobe.Owned[exclusive] and not wearing then Theme.Color.AccentHover else Kit.Jade, Dull = not wardrobe.Owned[exclusive] and not robux(exclusive),
	})
	for id, card in pairs(items) do
		local item = ShopConfig.Items[id]
		local have = (shop.Items[id] or 0) + (if shop.Ready[id] then 1 else 0)
		card.Set({
			-- No room over the picture of a health potion for how many there are.
			Title = item.Name, Blurb = if item.Kind == "Heal" then "Heals " .. math.floor(item.Heal :: number * 100) .. "%" .. (if have > 0 then ", you have " .. have else "") else item.Blurb,
			Note = if have > 0 and item.Kind ~= "Heal" then "You have " .. have else nil,
			Button = Kit.Comma(item.Price :: number), Dull = coins < item.Price :: number, Also = robux(id),
		})
	end
	for id, card in pairs(looks) do
		local look = ShopConfig.Cosmetics[id]
		local mine = if look.Pass then Kit.Has(look.Pass) else wardrobe.Owned[id]
		local on = wardrobe.Equipped[look.Kind] == id
		card.Set({
			Title = look.Name,
			Button = if mine then (if on then "TAKE OFF" else "WEAR") elseif look.Pass then "VIP ONLY" else Kit.Comma(look.Price :: number),
			ButtonColor = if mine then (if on then MINT else Theme.Color.AccentHover) else nil,
			Dull = not mine and (look.Pass ~= nil or coins < look.Price :: number), Also = if mine then nil else robux(id),
		})
	end
end

function CoinShopController.Open()
	Kit.Show(window)
end

function CoinShopController.IsOpen(): boolean
	return window ~= nil and Kit.Opened() == window
end

local function build()
	window = Kit.Window("CoinShop", "FERGUS'S COIN SHOP", WIDE, TALL, Color3.fromRGB(255, 190, 70), draw)
	window.Note.Text = "Pay with coins or Robux, it is the same thing. Potions and perks go in your bag."

	Kit.Heading(window.Body, "TODAY'S DEALS", 82, Color3.fromRGB(232, 54, 72))
	note = Kit.Text("", window.Body, UDim2.fromOffset(300, 20), UDim2.fromOffset(200, 84), 14, { TextColor3 = Theme.Color.TextMuted })

	local exclusive = ShopConfig.Exclusive
	best = Kit.Card(window.Body, {
		Name = exclusive, X = WIDE - EDGE - BEST, Y = 112, Wide = BEST, Tall = 124, Flat = true, Picture = 104, Swatch = swatch(ShopConfig.Cosmetics[exclusive]), Color = color(exclusive),
	}, function()
		if Kit.Looks().Owned[exclusive] then
			Kit.Ask("Wear", exclusive)
		else
			Kit.Offer(nil, "Shelf" .. exclusive)
		end
	end)

	Kit.Heading(window.Body, "POTIONS AND PERKS", 252)
	local wide = (WIDE - EDGE * 2 - GAP * (#ShopConfig.ForCoins - 1)) / #ShopConfig.ForCoins
	for index, id in ipairs(ShopConfig.ForCoins) do
		local item = ShopConfig.Items[id]
		items[id] = Kit.Card(window.Body, { Name = id, X = EDGE + (index - 1) * (wide + GAP), Y = 282, Wide = wide, Tall = 238, Picture = 88, Model = item.Model, Color = item.Color, Also = payRobux(id) }, function()
			Kit.Ask("Buy", id)
		end)
	end

	Kit.Heading(window.Body, "HEALTH POTIONS", HEALTH_AT, Color3.fromRGB(240, 60, 80))
	Kit.Text("Press Q, E, Z or X in a run to drink one.", window.Body, UDim2.fromOffset(500, 20), UDim2.fromOffset(212, HEALTH_AT + 2), 14, { TextColor3 = Theme.Color.TextMuted })
	wide = (WIDE - EDGE * 2 - GAP * (#ShopConfig.Potions - 1)) / #ShopConfig.Potions
	for index, id in ipairs(ShopConfig.Potions) do
		local item = ShopConfig.Items[id]
		items[id] = Kit.Card(window.Body, { Name = id, X = EDGE + (index - 1) * (wide + GAP), Y = HEALTH_AT + 30, Wide = wide, Tall = 108, Flat = true, Picture = 88, Model = item.Model, Color = item.Color, Also = payRobux(id) }, function()
			Kit.Ask("Buy", id)
		end)
	end

	Kit.Heading(window.Body, "TRAILS AND AURAS", 534 + HEALTH_TALL, Color3.fromRGB(190, 120, 255))
	Kit.Text("Yours for good. Trails follow your pets too.", window.Body, UDim2.fromOffset(500, 20), UDim2.fromOffset(238, 536 + HEALTH_TALL), 14, { TextColor3 = Theme.Color.TextMuted })
	local across = #ShopConfig.CosmeticOrder / 2
	wide = (WIDE - EDGE * 2 - GAP * (across - 1)) / across
	for index, id in ipairs(ShopConfig.CosmeticOrder) do
		local look = ShopConfig.Cosmetics[id]
		looks[id] = Kit.Card(window.Body, {
			Name = id, X = EDGE + (index - 1) % across * (wide + GAP), Y = 564 + HEALTH_TALL + (index - 1) // across * 119, Wide = wide, Tall = 110, Flat = true, Small = true, Picture = 58,
			Swatch = swatch(look), Color = color(id), Also = payRobux(id),
		}, function()
			local mine = if look.Pass then Kit.Has(look.Pass) else Kit.Looks().Owned[id]
			Kit.Ask(if mine or look.Pass then "Wear" else "Buy", id)
		end)
	end
end

local started = false

function CoinShopController.Start()
	if started then
		return
	end
	started = true
	-- The pictures need the models, which come a moment after the game does.
	task.spawn(function()
		game:GetService("ReplicatedStorage"):WaitForChild("PetModels")
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		build()
		while true do
			if Kit.Opened() == window then
				local now = os.time()
				if ShopConfig.Day(now) ~= dealDay then
					draw()
				end
				note.Text = "New ones in " .. Kit.Clock(86400 - now % 86400)
			end
			task.wait(0.5)
		end
	end)
end

return CoinShopController
