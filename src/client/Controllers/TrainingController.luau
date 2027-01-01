--!strict
--[[
	TrainingController — the window where coins make a class better for good: U, or its
	picture down the side of the screen on the island. What there is and what it costs is
	TrainingConfig; ShopService takes the coins.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")
local CharmConfig = require(Config.CharmConfig)
local ClassConfig = require(Config.ClassConfig)
local Create = require(Modules:WaitForChild("UI").Create)
local Theme = require(Modules.UI.Theme)
local TrainingConfig = require(Config.TrainingConfig)

local Kit = require(script.Parent.StoreKit)

local TrainingController = {}

local EDGE, GAP, CARD, HIGH, TABS, TOP = 28, 12, 196, 268, 88, 144
local MANY = #TrainingConfig.For(ClassConfig.Default)
local WIDE = EDGE * 2 + CARD * MANY + GAP * (MANY - 1)
local TAB = (WIDE - EDGE * 2 - GAP * (#ClassConfig.Order - 1)) / #ClassConfig.Order
local STEEL = Color3.fromRGB(255, 138, 96)

local client: any
local window: Kit.Window
local tabs: { [string]: TextButton } = {}
local pages: { [string]: { Frame: Frame, Cards: { { Card: Kit.Card, Steps: { Frame }, Skill: TrainingConfig.Skill } } } } = {}
local shown = ""

local function levelsOf(class: string): any
	return client.Profile and client.Profile.Training[class] or {}
end

--[[ The pass this class comes with, if they have not got it. ]]
local function sold(class: string): string?
	local pass = (ClassConfig.Get(class) :: ClassConfig.Class).Pass
	return if pass and not Kit.Has(pass) then pass else nil
end

local function draw()
	local levels, purse = levelsOf(shown), Kit.Purse()
	for id, page in pairs(pages) do
		page.Frame.Visible = id == shown
		local class = ClassConfig.Get(id) :: ClassConfig.Class
		tabs[id].Text = string.format("%s  %d", class.Name:upper(), TrainingConfig.Total(id, levelsOf(id)))
		tabs[id].BackgroundColor3 = if id == shown then class.Color else Theme.Color.PanelRaised
		tabs[id].TextColor3 = if id == shown then Theme.Color.Backdrop else Theme.Color.TextMuted
	end
	for _, one in ipairs(pages[shown].Cards) do
		local skill = one.Skill
		local level, price = TrainingConfig.Level(levels, skill.Id), TrainingConfig.Price(levels, skill.Id)
		for index, step in ipairs(one.Steps) do
			step.BackgroundColor3 = if index <= level then skill.Color else Theme.Color.PanelHover
		end
		one.Card.Set({
			Title = skill.Name, Note = "LEVEL " .. level, NoteColor = if price then Theme.Color.Text else Kit.Gold,
			Blurb = if level == 0 then "Next: " .. skill.Says(1) elseif price then skill.Says(level) .. "\nNext: " .. skill.Says(level + 1) else skill.Says(level),
			Button = if sold(shown) then "GET " .. (ClassConfig.Get(shown) :: ClassConfig.Class).Name:upper() elseif price then Kit.Comma(price) .. " coins" else "FULLY TRAINED", Dull = not sold(shown) and (not price or purse < price),
		})
	end
	window.Title.Text = "TRAINING"
	window.Note.Text = string.format("Kept for good, and only for the %s. Training %d of %d.",
		(ClassConfig.Get(shown) :: ClassConfig.Class).Name, TrainingConfig.Total(shown, levels), MANY * TrainingConfig.Most)
end

local function build()
	window = Kit.Window("Training", "TRAINING", WIDE, TOP + HIGH + EDGE, STEEL, function()
		if shown == "" then
			shown = client.Loadout.Class or ClassConfig.Default
		end
		draw()
	end)
	window.Closed = function()
		shown = "" -- next time it opens on whoever you are by then
	end
	for index, id in ipairs(ClassConfig.Order) do
		local tab = Create.new("TextButton", {
			Name = id, Size = UDim2.fromOffset(TAB, 42), Position = UDim2.fromOffset(EDGE + (index - 1) * (TAB + GAP), TABS), BorderSizePixel = 0,
			Font = Theme.Font.Display, TextScaled = true, Text = "", Parent = window.Body,
		}, { Create.Corner(UDim.new(0, 10)), Create.Padding(0, { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }), Create.new("UITextSizeConstraint", { MaxTextSize = 17 }) }) :: TextButton
		tab.Activated:Connect(function()
			shown = id
			Kit.Sound("Pick", 1.2, 0.6)
			draw()
		end)
		tabs[id] = tab

		local page = Create.new("Frame", { Name = "Page" .. id, Size = UDim2.fromOffset(WIDE, HIGH), Position = UDim2.fromOffset(0, TOP), BackgroundTransparency = 1, Visible = false, Parent = window.Body }) :: Frame
		local list = {}
		for place, skill in ipairs(TrainingConfig.For(id)) do
			local card: Kit.Card
			card = Kit.Card(page, {
				Name = skill.Id, X = EDGE + (place - 1) * (CARD + GAP), Y = 0, Wide = CARD, Tall = HIGH, Picture = 112, Color = skill.Color,
				Swatch = function(frame: Frame, room: UDim2, spot: UDim2)
					Kit.Trinket(CharmConfig.MeshOf(skill.Charm), frame, room, spot)
				end,
			}, function()
				local levels = levelsOf(id)
				local price = TrainingConfig.Price(levels, skill.Id)
				if sold(id) then
					Kit.Offer(sold(id))
				elseif not price then
					Kit.Toast(skill.Name .. " is as good as it gets", Theme.Color.Warning)
				elseif Kit.Purse() < price then
					Kit.Toast("You need " .. Kit.Comma(price - Kit.Purse()) .. " more coins", Theme.Color.Warning)
				elseif Kit.Ask("Train", id .. ":" .. skill.Id).Success then
					Kit.Sound("LevelUp", 1 + 0.05 * TrainingConfig.Level(levels, skill.Id), 0.7)
				end
			end)
			local steps = {}
			local each = (CARD - 24 - 3 * (TrainingConfig.Most - 1)) / TrainingConfig.Most
			for step = 1, TrainingConfig.Most do
				steps[step] = Create.new("Frame", {
					Name = "Step", Size = UDim2.fromOffset(each, 9), Position = UDim2.fromOffset(12 + (step - 1) * (each + 3), HIGH - 62), BorderSizePixel = 0, Parent = card.Frame,
				}, { Create.Corner(UDim.new(0, 3)) }) :: Frame
			end
			list[place] = { Card = card, Steps = steps, Skill = skill }
		end
		pages[id] = { Frame = page, Cards = list }
	end
	Kit.Icon("Training", Enum.KeyCode.U, CharmConfig.MeshOf("Damage"), 1, STEEL, window, function()
		-- Until they have found it.
		if client.Profile and not next(client.Profile.Training) and Kit.Purse() >= TrainingConfig.Prices[1] then
			return "NEW"
		end
		return nil
	end)
end

local started = false

--[[ After StoreKit. ]]
function TrainingController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState
	build()
end

return TrainingController
