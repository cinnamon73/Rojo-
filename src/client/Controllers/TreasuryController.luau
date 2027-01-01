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
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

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
local SLIDE = TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local SPRING = TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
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
local sidePet: ViewportFrame
local tab: TextButton
local tabFit: UIScale
local tabPet: ViewportFrame
local tabTime: TextLabel
local shine: UIGradient
local beams: { Frame } = {}
local rims: { UIGradient } = {}
local tucked = false -- put away at the edge of the screen, until they want it back
local sideSpot: UDim2? = nil -- where it is, or is sliding to
local PET, LEAN = UDim2.fromOffset(0, -46), UDim2.fromOffset(-10, -32)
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

--[[ Puts the card and its tab where they belong. They slide there if they were on screen. ]]
local function placeSide()
	local size, here = Kit.IconSize(), Kit.OnIsland()
	local fit = size * (if here then 1 else 0.8)
	sideFit.Scale, tabFit.Scale = fit, fit
	-- Under the last of the pictures, which leaves the pet room to stick out of the top.
	local y, tabY = if here then math.round(284 * size) else 0, if here then math.round(228 * size) else 0
	local spot = UDim2.new(1, if tucked then math.round(250 * fit) else -22, 0.5, y)
	local tabSpot = UDim2.new(1, math.round((if tucked then 20 else 210) * fit), 0.5, tabY)
	if spot == sideSpot then
		return
	end
	if sideSpot and side.Visible then
		TweenService:Create(side, SLIDE, { Position = spot }):Play()
		TweenService:Create(tab, if tucked then SPRING else SLIDE, { Position = tabSpot }):Play()
	else
		side.Position, tab.Position = spot, tabSpot
	end
	sideSpot = spot
end

local function tuck(on: boolean)
	tucked = on
	placeSide()
	Kit.Sound("Pick", if on then 0.9 else 1.3)
end

--[[ The pet bobs, the light turns, and now and then a shine runs over the price. ]]
local function animate()
	if not side.Visible then
		return
	end
	local now = os.clock()
	local bob = math.sin(now * 2.2)
	sidePet.Position = PET + UDim2.fromOffset(0, bob * 3)
	tabPet.Position = LEAN + UDim2.fromOffset(bob * 3, bob * 1.5)
	tabPet.Rotation = -18 + math.sin(now * 1.3) * 4
	for i, beam in ipairs(beams) do
		beam.Rotation = i * 36 + now * 14
	end
	for _, rim in ipairs(rims) do
		rim.Rotation = now * 60 % 360
	end
	shine.Offset = Vector2.new(math.min(now % 3.2 / 0.8, 1) * 2 - 1, 0)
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

	-- The one at the side of the screen, under the pictures on the right, with the pet climbing out
	-- of the top. Put away, it is a small tab with the pet leaning in from the edge.
	local gui = bundle.Panel.Parent :: ScreenGui
	local white = Color3.new(1, 1, 1)
	local function plate(name: string, size: UDim2, round: number): (TextButton, UIScale)
		local fit = Create.new("UIScale", {}) :: UIScale
		local rim = Create.Stroke(white, 3) :: UIStroke
		rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		table.insert(rims, Create.new("UIGradient", { Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, VIOLET), ColorSequenceKeypoint.new(0.35, VIOLET), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 190, 250)),
			ColorSequenceKeypoint.new(0.65, VIOLET), ColorSequenceKeypoint.new(1, Color3.fromRGB(110, 70, 220)),
		}), Parent = rim }) :: UIGradient)
		return Create.new("TextButton", {
			Name = name, Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5), Size = size, BackgroundColor3 = white, BorderSizePixel = 0, Visible = false, Parent = gui,
		}, {
			Create.Corner(UDim.new(0, round)), rim, fit,
			Create.new("UIGradient", { Rotation = 90, Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(112, 62, 190)), ColorSequenceKeypoint.new(0.55, Color3.fromRGB(52, 30, 100)), ColorSequenceKeypoint.new(1, Color3.fromRGB(26, 18, 52)),
			}) }),
		}) :: TextButton, fit
	end
	local function outline(label: TextLabel)
		Create.new("UIStroke", { Color = Color3.fromRGB(34, 16, 74), Thickness = 2.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, Parent = label })
	end
	-- Light behind the pet: a soft glow, and beams that turn slowly.
	local function light(parent: Instance, centre: UDim2, wide: number)
		for i = 1, 5 do
			Create.new("Frame", {
				Name = "Glow", AnchorPoint = Vector2.new(0.5, 0.5), Position = centre, Size = UDim2.fromOffset(wide * i / 5, wide * i / 5), BackgroundColor3 = Color3.fromRGB(226, 160, 255), BackgroundTransparency = 0.88, BorderSizePixel = 0, Parent = parent,
			}, { Create.Corner(UDim.new(1, 0)) })
		end
		for i = 1, 5 do
			table.insert(beams, Create.new("Frame", {
				Name = "Beam", AnchorPoint = Vector2.new(0.5, 0.5), Position = centre, Size = UDim2.fromOffset(wide * 1.12, 11), Rotation = i * 36, BackgroundColor3 = Color3.fromRGB(255, 226, 255), BorderSizePixel = 0, Parent = parent,
			}, { Create.new("UIGradient", { Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.62), NumberSequenceKeypoint.new(1, 1),
			}) }) }) :: Frame)
		end
	end
	local function cap(words: string, place: UDim2, parent: Instance)
		local frame = Create.new("Frame", { Name = "Key", AnchorPoint = Vector2.new(0.5, 0.5), Position = place, Size = UDim2.fromOffset(28, 28), BackgroundColor3 = Theme.Color.Text, BorderSizePixel = 0, ZIndex = 5, Parent = parent }, { Create.Corner(Theme.Radius.Small) }) :: Frame
		Kit.Text(words, frame, UDim2.fromScale(1, 1), UDim2.new(), 18, { TextXAlignment = CENTRE, TextColor3 = Theme.Color.Backdrop, Font = Theme.Font.Display, ZIndex = 5 })
		frame.Visible = UserInputService.KeyboardEnabled
	end

	side, sideFit = plate("StarterBundle", UDim2.fromOffset(184, 184), 22)
	light(side, UDim2.fromOffset(92, 64), 118)
	sidePet = Kit.Picture("Axolotl", side, UDim2.fromOffset(184, 146), PET, 1.75)
	sidePet.ZIndex = 2
	local title = Kit.Text("STARTER BUNDLE", side, UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 96), 18, { TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = white, ZIndex = 3 })
	outline(title)
	local pill = Create.new("Frame", {
		Name = "Price", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 122), Size = UDim2.fromOffset(148, 35), BackgroundColor3 = white, BorderSizePixel = 0, ZIndex = 3, Parent = side,
	}, {
		Create.Corner(UDim.new(0, 11)),
		Create.new("UIGradient", { Rotation = 90, Color = if ready then ColorSequence.new(Color3.fromRGB(136, 255, 174), Color3.fromRGB(44, 186, 104)) else ColorSequence.new(Theme.Color.PanelHover, Theme.Color.Panel) }),
	}) :: Frame
	Kit.Text(price(thing), pill, UDim2.fromScale(1, 1), UDim2.new(), if ready then 25 else 15, { TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = if ready then Color3.fromRGB(10, 50, 28) else Theme.Color.TextMuted, ZIndex = 4 })
	shine = Create.new("UIGradient", { Rotation = 20, Offset = Vector2.new(-1, 0), Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 1), NumberSequenceKeypoint.new(0.5, 0.25), NumberSequenceKeypoint.new(0.6, 1), NumberSequenceKeypoint.new(1, 1),
	}) }) :: UIGradient
	Create.new("Frame", { Name = "Shine", Size = UDim2.fromScale(1, 1), BackgroundColor3 = white, BorderSizePixel = 0, ZIndex = 5, Parent = pill }, { Create.Corner(UDim.new(0, 11)), shine })
	sideTime = Kit.Text("", side, UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 161), 14, { TextXAlignment = CENTRE, TextColor3 = Color3.fromRGB(200, 184, 236), ZIndex = 3 })
	cap("N", UDim2.fromOffset(20, 17), pill)

	-- Bigger than it looks, for thumbs. On a computer the mouse is busy looking around, so it has a key too.
	local hide = Create.new("TextButton", {
		Name = "Hide", Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(72, 72), BackgroundTransparency = 1, ZIndex = 6, Parent = side,
	}) :: TextButton
	local keyed = UserInputService.KeyboardEnabled
	local cross = Create.new("Frame", {
		Name = "Cross", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0.5, 18, 0.5, -4), Size = UDim2.fromOffset(if keyed then 48 else 30, 28), BackgroundColor3 = Color3.fromRGB(26, 18, 52), BorderSizePixel = 0, ZIndex = 6, Parent = hide,
	}, { Create.Corner(UDim.new(1, 0)), Create.Stroke(VIOLET, 2) }) :: Frame
	if keyed then
		Kit.Text("H", cross, UDim2.new(0, 24, 1, 0), UDim2.fromOffset(3, 0), 15, { TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = Color3.fromRGB(200, 184, 236), ZIndex = 7 })
	end
	for _, slant in ipairs({ 45, -45 }) do
		Create.new("Frame", { Name = "Line", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -15, 0.5, 0), Size = UDim2.fromOffset(15, 3), Rotation = slant, BackgroundColor3 = white, BorderSizePixel = 0, ZIndex = 7, Parent = cross }, { Create.Corner(UDim.new(1, 0)) })
	end

	tabFit = Create.new("UIScale", {}) :: UIScale
	tab = Create.new("TextButton", {
		Name = "StarterBundleTab", Text = "", AnchorPoint = Vector2.new(1, 0.5), Size = UDim2.fromOffset(126, 130), BackgroundTransparency = 1, Visible = false, Parent = gui,
	}, { tabFit }) :: TextButton
	tabPet = Kit.Picture("Axolotl", tab, UDim2.fromOffset(168, 148), LEAN, 1.75)
	local sill = plate("Sill", UDim2.fromOffset(126, 40), 14)
	sill.Position, sill.ZIndex, sill.Visible, sill.Parent = UDim2.new(1, 0, 1, -20), 2, true, tab
	local timeLeft = if keyed then 38 else 8
	tabTime = Kit.Text("", sill, UDim2.new(0, 104 - timeLeft, 1, 0), UDim2.fromOffset(timeLeft, 0), 19, { TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = white, ZIndex = 4 })
	outline(tabTime)
	cap("N", UDim2.fromOffset(21, 20), sill)

	hide.Activated:Connect(function()
		tuck(true)
	end)
	for _, button in ipairs({ tab, sill }) do
		button.Activated:Connect(function()
			tuck(false)
		end)
	end
	side.Activated:Connect(function()
		Kit.Show(bundle)
	end)
	RunService.RenderStepped:Connect(animate)
	ContextActionService:BindActionAtPriority("RNGA_Bundle", function(_, state)
		if not side.Visible and Kit.Opened() ~= bundle then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			if tucked and side.Visible then
				tuck(false)
			else
				Kit.Show(if Kit.Opened() == bundle then nil else bundle)
			end
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 10, Enum.KeyCode.N)
	ContextActionService:BindActionAtPriority("RNGA_BundleHide", function(_, state)
		if not side.Visible then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			tuck(not tucked)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 10, Enum.KeyCode.H)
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
			local show = left > 0 and bundleOn() and not CameraController.IsFree()
			if show and not side.Visible then
				sideSpot = nil -- straight to its place
			end
			side.Visible, tab.Visible = show, show
			if side.Visible then
				placeSide()
				sideTime.Text, tabTime.Text = Kit.Clock(left) .. " left", Kit.Clock(left)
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
