--!strict
--[[
	TreasuryController — what can be bought with Robux: gamepasses, coins, potions, and the
	starter bundle, which also shows at the side of the screen for the first half hour after
	you join. What there is and what it costs is MonetizationConfig. Roblox does the paying and
	ShopService hands it over.

	Coins and luck lead to eggs, which are chances, so they only show where paying for those is
	allowed (the PaidRandom attribute), and the odds are always there to be seen.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local MonetizationConfig = require(Config.MonetizationConfig)
local PetConfig = require(Config.PetConfig)
local ShopConfig = require(Config.ShopConfig)
local UIModules = ReplicatedStorage:WaitForChild("Modules"):WaitForChild("UI")
local Create = require(UIModules.Create)
local Theme = require(UIModules.Theme)

local CameraController = require(script.Parent.CameraController)
local Kit = require(script.Parent.StoreKit)

local TreasuryController = {}

local WIDE, TALL, EDGE, GAP = 1200, 812, 28, 10
local BUNDLE = 270 -- how wide its card is
local JADE = Color3.fromRGB(90, 220, 140)
local VIOLET = Color3.fromRGB(190, 120, 255)
local CENTRE = Enum.TextXAlignment.Center

local player = Players.LocalPlayer
local client: any
local joinedAt = os.clock()
local window: Kit.Window
local passes: { [string]: Kit.Card } = {}
local products: { [string]: Kit.Card } = {}
local coinsNote: TextLabel

local bundle: Kit.Window
local bundleTime: TextLabel
local side: TextButton
local sideFit: UIScale
local sideTime: TextLabel

local function chances(): boolean
	return player:GetAttribute("PaidRandom") == true
end

local function price(thing: any): string
	return if MonetizationConfig.OnSale(thing) then Kit.Robux .. " " .. thing.Price else "COMING SOON"
end

local function bundleOn(): boolean
	return client.Profile ~= nil and not Kit.Shop().Bundle and chances()
end

--[[ How long the bundle is still at the side of the screen. ]]
local function bundleLeft(): number
	return ShopConfig.BundleSeconds - (os.clock() - joinedAt)
end

local function draw()
	local showBundle = bundleOn()
	local start = if showBundle then BUNDLE + GAP else 0
	local shown = {}
	for _, key in ipairs(MonetizationConfig.PassOrder) do
		local open = not MonetizationConfig.Gamepasses[key].Random or chances() or Kit.Has(key)
		passes[key].Frame.Visible = open
		if open then
			table.insert(shown, key)
		end
	end
	local wide = (WIDE - EDGE * 2 - start - GAP * (#shown - 1)) / #shown
	products.StarterBundle.Frame.Visible = showBundle
	local thing: any = MonetizationConfig.Products.StarterBundle
	products.StarterBundle.Set({ Title = thing.Name, Blurb = thing.Description, Button = price(thing), Dull = not MonetizationConfig.OnSale(thing), ButtonColor = JADE, Tag = "ONE TIME" })
	for index, key in ipairs(shown) do
		local pass, card = MonetizationConfig.Gamepasses[key], passes[key]
		local mine = Kit.Has(key)
		card.Frame.Position = UDim2.fromOffset(EDGE + start + (index - 1) * (wide + GAP) + wide / 2, 112 + 145)
		local more = if key == "VIP" and chances() then string.format(" %gx egg luck, and spins every %d hours. Adds up with the other passes.", 1 + ShopConfig.VipLuck, ShopConfig.VipSpinHours) else ""
		card.Set({
			Title = pass.Name, Blurb = pass.Description .. more,
			Button = if mine then "YOURS" else price(pass), Dull = mine or not MonetizationConfig.OnSale(pass), ButtonColor = JADE,
		})
	end
	for key, card in pairs(products) do
		if key ~= "StarterBundle" then
			local product: any = MonetizationConfig.Products[key]
			card.Frame.Visible = not product.Random or chances()
			card.Set({ Title = product.Name, Blurb = product.Description, Tag = product.Tag, Button = price(product), Dull = not MonetizationConfig.OnSale(product), ButtonColor = JADE })
		end
	end
	coinsNote.Text = if chances() then "Every egg shows its odds on the board over it." else "Not for sale where you are. Everything here can also be earned by playing."
end

local function build()
	window = Kit.Window("Treasury", "TREASURY", WIDE, TALL, JADE, draw)
	window.Note.Text = "Bought with Robux. Everything you need can also be earned by playing."
	Kit.Heading(window.Body, "FOREVER", 82, JADE)
	products.StarterBundle = Kit.Card(window.Body, { Name = "StarterBundle", X = EDGE, Y = 112, Wide = BUNDLE, Tall = 290, Picture = 150, Model = "Axolotl", Color = VIOLET }, function()
		Kit.Show(bundle)
	end)
	for _, key in ipairs(MonetizationConfig.PassOrder) do
		local pass = MonetizationConfig.Gamepasses[key]
		passes[key] = Kit.Card(window.Body, { Name = key, X = 0, Y = 112, Wide = 164, Tall = 290, Picture = 108, Square = true, Model = pass.Model, Color = pass.Color }, function()
			if not Kit.Has(key) then
				Kit.Offer(key, nil)
			end
		end)
	end
	local wide = (WIDE - EDGE * 2 - GAP * 3) / 4
	for row, list in ipairs({ MonetizationConfig.CoinOrder, MonetizationConfig.BoostOrder }) do
		local y = if row == 1 then 420 else 612
		Kit.Heading(window.Body, if row == 1 then "COINS" else "POTIONS", y, if row == 1 then Kit.Gold else VIOLET)
		for index, key in ipairs(list) do
			local product = MonetizationConfig.Products[key]
			products[key] = Kit.Card(window.Body, {
				Name = key, X = EDGE + (index - 1) * (wide + GAP), Y = y + 32, Wide = wide, Tall = 146, Flat = true, Picture = 116, Model = product.Model, Color = product.Color,
			}, function()
				Kit.Offer(nil, key)
			end)
		end
	end
	coinsNote = Kit.Text("", window.Body, UDim2.fromOffset(700, 20), UDim2.fromOffset(126, 422), 14, { TextColor3 = Theme.Color.TextMuted })
	Kit.Icon("Treasury", Enum.KeyCode.M, "CoinChest", -2, JADE, window, function()
		return nil
	end)
end

--========================================================================
-- The starter bundle
--========================================================================

local function drawBundle()
	local left = bundleLeft()
	bundleTime.Text = if left > 0 then "Shown for another " .. Kit.Clock(left) else "Always here in the Treasury"
end

local function buildBundle()
	local thing = MonetizationConfig.Products.StarterBundle
	bundle = Kit.Window("Bundle", "STARTER BUNDLE", 760, 520, VIOLET, drawBundle)
	bundle.Anywhere = true
	bundle.Coins.Visible = false
	bundleTime = bundle.Note
	Kit.Picture("Axolotl", bundle.Body, UDim2.fromOffset(330, 270), UDim2.fromOffset(16, 82), 2.65)
	for index, reward in ipairs(thing.Grant) do
		local model, name, color = Kit.Reward(reward)
		local row = Create.new("Frame", {
			Name = "Row", Size = UDim2.fromOffset(370, 60), Position = UDim2.fromOffset(362, 88 + (index - 1) * 67), BackgroundColor3 = color:Lerp(Theme.Color.Panel, 0.8), BorderSizePixel = 0, Parent = bundle.Body,
		}, { Create.Corner(UDim.new(0, 12)) })
		Kit.Picture(model, row, UDim2.fromOffset(62, 54), UDim2.fromOffset(6, 3), 2.3)
		Kit.Text(name, row, UDim2.new(1, -86, 1, 0), UDim2.fromOffset(78, 0), 19, { TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.3) })
	end
	local nova = PetConfig.Get("Axolotl") :: PetConfig.Pet
	Kit.Text(string.format('<font color="#%s">MYTHIC PET</font>   %s DPS   Found nowhere else', PetConfig.RarityColor.Mythic:ToHex(), PetConfig.Facts(nova, 1)[1].Value), bundle.Body, UDim2.new(1, -40, 0, 20), UDim2.fromOffset(20, 372), 13, { TextXAlignment = CENTRE, TextColor3 = Theme.Color.TextMuted })
	local ready = MonetizationConfig.OnSale(thing)
	local buy = Create.new("TextButton", {
		Name = "Buy", Size = UDim2.fromOffset(360, 66), Position = UDim2.new(0.5, -180, 0, 410), BackgroundColor3 = if ready then JADE else Theme.Color.PanelHover, BorderSizePixel = 0,
		Font = Theme.Font.Display, TextSize = 26, TextColor3 = if ready then Theme.Color.Backdrop else Theme.Color.TextMuted, Text = price(thing), Parent = bundle.Body,
	}, { Create.Corner(UDim.new(0, 14)), Create.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(176, 176, 190)) }) }) :: TextButton
	buy.Activated:Connect(function()
		Kit.Offer(nil, "StarterBundle")
	end)

	-- The one at the side of the screen.
	local gui = bundle.Panel.Parent :: ScreenGui
	sideFit = Create.new("UIScale", {}) :: UIScale
	side = Create.new("TextButton", {
		Name = "StarterBundle", Text = "", AnchorPoint = Vector2.new(1, 0.5), Size = UDim2.fromOffset(176, 196), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Visible = false, Parent = gui,
	}, {
		Create.Corner(UDim.new(0, 18)), Create.Stroke(VIOLET, 3), sideFit,
		Create.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(VIOLET:Lerp(Theme.Color.Backdrop, 0.55), Theme.Color.Backdrop) }),
	}) :: TextButton
	Kit.Text("STARTER BUNDLE", side, UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 9), 15, { TextXAlignment = CENTRE, Font = Theme.Font.Display })
	Kit.Picture("Axolotl", side, UDim2.fromOffset(164, 98), UDim2.fromOffset(6, 28), 2.15)
	Kit.Text(price(thing), side, UDim2.new(1, 0, 0, 24), UDim2.fromOffset(0, 128), if ready then 24 else 16, { TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = JADE })
	sideTime = Kit.Text("", side, UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 160), 15, { TextXAlignment = CENTRE, TextColor3 = Theme.Color.TextMuted })
	local cap = Create.new("Frame", { Name = "Key", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(30, 30), BackgroundColor3 = Theme.Color.Text, BorderSizePixel = 0, ZIndex = 3, Parent = side }, { Create.Corner(Theme.Radius.Small) }) :: Frame
	Kit.Text("N", cap, UDim2.fromScale(1, 1), UDim2.new(), 18, { TextXAlignment = CENTRE, TextColor3 = Theme.Color.Backdrop, Font = Theme.Font.Display })
	cap.Visible = UserInputService.KeyboardEnabled
	side.Activated:Connect(function()
		Kit.Show(bundle)
	end)
	ContextActionService:BindActionAtPriority("RNGA_Bundle", function(_, state)
		if not side.Visible and Kit.Opened() ~= bundle then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			Kit.Show(if Kit.Opened() == bundle then nil else bundle)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 10, Enum.KeyCode.N)
end

local started = false

function TreasuryController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState
	task.spawn(function()
		ReplicatedStorage:WaitForChild("PetModels")
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		buildBundle()
		build()
		while true do
			local left = bundleLeft()
			-- Not over a window, and small while you are fighting.
			side.Visible = left > 0 and bundleOn() and not CameraController.IsFree()
			if side.Visible then
				local size = math.clamp((Workspace.CurrentCamera :: Camera).ViewportSize.Y / 1000, 0.62, 1.3)
				sideFit.Scale = size * (if Kit.OnIsland() then 1 else 0.55)
				side.Position = UDim2.new(1, -22, 0.5, 0)
				sideTime.Text = Kit.Clock(left) .. " left"
			end
			if Kit.Opened() == bundle then
				drawBundle()
				if not bundleOn() then
					Kit.Show(nil) -- just bought
				end
			end
			task.wait(0.25)
		end
	end)
	local names = { "PaidRandom" }
	for _, key in ipairs(MonetizationConfig.PassOrder) do
		table.insert(names, "Pass_" .. key)
	end
	for _, name in ipairs(names) do
		player:GetAttributeChangedSignal(name):Connect(function()
			if window and Kit.Opened() == window then
				draw()
			end
		end)
	end
end

return TreasuryController
