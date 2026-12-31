--!strict
--[[
	BagController — the bag: every potion, perk, token and free egg you have, to use whenever
	you like, also in the middle of a run. B opens it, or the backpack at the side of the
	screen. What each does is ShopConfig, and ShopService has the last word.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local ShopConfig = require(ReplicatedStorage:WaitForChild("Config").ShopConfig)
local RunPhase = require(ReplicatedStorage:WaitForChild("Modules").RunPhase)
local UIModules = ReplicatedStorage:WaitForChild("Modules"):WaitForChild("UI")
local Create = require(UIModules.Create)
local Theme = require(UIModules.Theme)

local Kit = require(script.Parent.StoreKit)
local PotionController = require(script.Parent.PotionController)

local BagController = {}

local WIDE, TALL, EDGE, GAP = 1480, 764, 28, 10
local ACROSS = 8
local CARD = (WIDE - EDGE * 2 - GAP * (ACROSS - 1)) / ACROSS
local TEAL = Color3.fromRGB(98, 200, 190)

local player = Players.LocalPlayer
local window: Kit.Window
local cards: { [string]: Kit.Card } = {}
local pills: { [string]: { Back: Frame, Time: TextLabel } } = {}
local chips: { [string]: TextButton } = {}
local empty: TextLabel
local noLooks: TextLabel

local function inRun(): boolean
	local phase = RunPhase.Of(player)
	return phase == "Wave" or phase == "Starting"
end

local function count(): number
	local total = 0
	for _, many in pairs(Kit.Shop().Items) do
		total += many
	end
	return total
end

--[[ How long each potion still has. Also between profiles, so the clock runs. ]]
local function drawPills()
	for id, pill in pairs(pills) do
		local left = player:GetAttribute("Boost_" .. id) :: number?
		local running = left and (ShopConfig.BoostRuns[id] == "Run") == inRun()
		pill.Time.Text = if not left then "Off" elseif running then Kit.Clock(left) else Kit.Clock(left) .. (if ShopConfig.BoostRuns[id] == "Run" then "  waits for a run" else "  waits for the island")
		pill.Time.TextColor3 = if running then Theme.Color.Positive elseif left then Theme.Color.Warning else Theme.Color.TextDim
		pill.Back.BackgroundTransparency = if left then 0 else 0.5
	end
end

local function draw()
	local shop, looks = Kit.Shop(), Kit.Looks()
	window.Coins.Text = Kit.Comma(Kit.Purse()) .. " coins"
	local place = 0
	for _, id in ipairs(ShopConfig.ItemOrder) do
		local item, card = ShopConfig.Items[id], cards[id]
		local have, ready = shop.Items[id] or 0, shop.Ready[id] == true
		card.Frame.Visible = have > 0 or ready
		if card.Frame.Visible then
			card.Frame.Position = UDim2.fromOffset(EDGE + place % ACROSS * (CARD + GAP) + CARD / 2, 166 + place // ACROSS * (220 + GAP) + 110)
			place += 1
			local egg, drink = item.Kind == "Egg", table.find(ShopConfig.Potions, id)
			local key = if drink then ShopConfig.PotionKeys[drink] elseif item.Kind == "Revive" then ShopConfig.ReviveKey else nil
			card.Set({
				Title = item.Name, Blurb = item.Blurb, Note = "x" .. have + (if ready then 1 else 0), NoteColor = Theme.Color.Text,
				Button = if ready then (if inRun() and id == "SecondWind" then "WATCHING OVER YOU" else "READY - PUT BACK")
					elseif egg then "AT THE HATCHERY" elseif key and not inRun() then "KEY " .. key.Name .. " IN A RUN" elseif item.Kind == "Perk" and not inRun() then "USE NEXT RUN" else "USE",
				ButtonColor = if ready then Theme.Color.Positive else nil, Dull = egg or key ~= nil and not inRun(),
			})
		end
	end
	empty.Visible = place == 0
	local owner = Players.LocalPlayer:GetAttribute("Owner") == true
	local own = {}
	for _, id in ipairs(ShopConfig.BagOrder) do
		local look = ShopConfig.Cosmetics[id]
		local mine = if look.Owner then owner else if look.Pass then Kit.Has(look.Pass) else looks.Owned[id]
		chips[id].Visible = mine == true
		if mine then
			table.insert(own, id)
		end
	end
	-- Two lines of six, or of seven for an owner who has everything.
	local columns = if #own > 12 then 7 else 6
	local step = (WIDE - EDGE * 2 + 8) / columns
	local across, line = 0, 0
	for _, id in ipairs(own) do
		local look, chip = ShopConfig.Cosmetics[id], chips[id]
		local on = looks.Equipped[look.Kind] == id
		chip.Size = UDim2.fromOffset(step - 8, 34)
		chip.Position = UDim2.fromOffset(EDGE + across * step, 672 + line * 42)
		across += 1
		if across >= columns then
			across, line = 0, line + 1
		end
		chip.Text = (if on then "✓ " else "") .. look.Name
		chip.BackgroundTransparency = if on then 0 else 0.62
		chip.TextColor3 = if on then Theme.Color.Backdrop else Theme.Color.Text
	end
	noLooks.Visible = across == 0 and line == 0
	drawPills()
end

local function build()
	window = Kit.Window("Bag", "YOUR BAG", WIDE, TALL, TEAL, draw)
	window.Anywhere = true
	window.Note.Text = "Potions only run down where they help you, and never while you are away."
	for index, id in ipairs(ShopConfig.BoostOrder) do
		local item = ShopConfig.Items[id == "Coins" and "CoinBoost" or id == "Pets" and "PetBoost" or "LuckBoost"]
		local wide = (WIDE - EDGE * 2 - GAP * 2) / 3
		local back = Create.new("Frame", {
			Name = id, Size = UDim2.fromOffset(wide, 40), Position = UDim2.fromOffset(EDGE + (index - 1) * (wide + GAP), 84), BackgroundColor3 = item.Color:Lerp(Theme.Color.Panel, 0.72), BorderSizePixel = 0, Parent = window.Body,
		}, { Create.Corner(UDim.new(0, 10)) }) :: Frame
		Kit.Text(item.Name, back, UDim2.new(0, 130, 1, 0), UDim2.fromOffset(14, 0), 15, { TextColor3 = item.Color })
		pills[id] = { Back = back, Time = Kit.Text("", back, UDim2.new(1, -150, 1, 0), UDim2.fromOffset(136, 0), 14, { TextXAlignment = Enum.TextXAlignment.Right }) }
	end
	Kit.Heading(window.Body, "POTIONS, PERKS AND EGGS", 136, TEAL)
	for _, id in ipairs(ShopConfig.ItemOrder) do
		local item = ShopConfig.Items[id]
		cards[id] = Kit.Card(window.Body, { Name = id, X = 0, Y = 0, Wide = CARD, Tall = 220, Picture = 78, Model = item.Model, Color = item.Color }, function()
			if item.Kind == "Egg" then
				Kit.Toast("Walk up to that egg on the island and open it", item.Color)
			elseif item.Kind == "Heal" then
				if inRun() then
					Kit.Show(nil)
					PotionController.Drink(table.find(ShopConfig.Potions, id) :: number)
				else
					Kit.Toast("Press " .. ShopConfig.PotionKeys[table.find(ShopConfig.Potions, id) :: number].Name .. " in a run to drink it", item.Color)
				end
			elseif item.Kind == "Revive" and not inRun() then
				Kit.Toast("Press " .. ShopConfig.ReviveKey.Name .. " in a run when a pet has died", item.Color)
			elseif Kit.Ask("Use", id).Success and item.Kind == "Boost" then
				Kit.Sound("LevelUp", 1.4, 0.6)
			end
		end)
	end
	empty = Kit.Text("Nothing in here yet.\nFergus sells potions for coins, and there are free gifts and a wheel to spin.", window.Body, UDim2.new(1, 0, 0, 80), UDim2.fromOffset(0, 340), 18, {
		TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Theme.Color.TextMuted, TextWrapped = true,
	})
	Kit.Heading(window.Body, "TRAILS AND AURAS", 640, Color3.fromRGB(190, 120, 255))
	noLooks = Kit.Text("Fergus sells these too.", window.Body, UDim2.fromOffset(400, 30), UDim2.fromOffset(EDGE, 674), 15, { TextColor3 = Theme.Color.TextMuted })
	for _, id in ipairs(ShopConfig.BagOrder) do
		local look = ShopConfig.Cosmetics[id]
		local chip = Create.new("TextButton", {
			Name = id, Size = UDim2.fromOffset(152, 34), BackgroundColor3 = look.Colors[1]:Lerp(look.Colors[#look.Colors], 0.25), BorderSizePixel = 0, Font = Theme.Font.Bold, TextSize = 13, Text = "", Parent = window.Body,
		}, { Create.Corner(UDim.new(1, 0)) }) :: TextButton
		chip.Activated:Connect(function()
			Kit.Sound("Pick", 1.5, 0.7)
			Kit.Ask("Wear", id)
		end)
		chips[id] = chip
	end
	Kit.Icon("Bag", Enum.KeyCode.B, "Backpack", -1, TEAL, window, function()
		local many = count()
		return if many > 0 then tostring(many) else nil
	end, function()
		return inRun() and count() > 0
	end)
end

local started = false

function BagController.Start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		ReplicatedStorage:WaitForChild("PetModels")
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		build()
		while true do
			if Kit.Opened() == window then
				drawPills()
			end
			task.wait(0.5)
		end
	end)
end

return BagController
