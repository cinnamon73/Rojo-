--!strict
--[[
	QuestController — today's quests and this week's, and the prize for doing all of a set. J opens them, or
	the scroll at the side of the screen, also in the middle of a run. What they are is
	QuestConfig, QuestService counts and ShopService pays.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local QuestConfig = require(ReplicatedStorage:WaitForChild("Config").QuestConfig)
local ShopConfig = require(ReplicatedStorage:WaitForChild("Config").ShopConfig)
local UIModules = ReplicatedStorage:WaitForChild("Modules"):WaitForChild("UI")
local Create = require(UIModules.Create)
local Theme = require(UIModules.Theme)

local Kit = require(script.Parent.StoreKit)

local QuestController = {}

local WIDE, TALL, EDGE, GAP = 1120, 560, 28, 14
local MANY = #QuestConfig.Sets.Daily.Tiers -- as many in each set
local ACROSS = (WIDE - EDGE * 2 - GAP * (MANY - 1)) / MANY
local TOP, HIGH = 88, 300
local PARCHMENT = Color3.fromRGB(240, 196, 120)
local NONE = { Day = 0, Count = {}, Taken = {} }

local client: any
local window: Kit.Window
local shown = QuestConfig.Sets.Daily -- the set that is showing
-- A card for each quest. They are made again when the set or the day changes.
local cards: { { Card: Kit.Card, Fill: Frame, Count: TextLabel } } = {}
local cardsFor = ""
local bonus: Kit.Card
local bonusFor = ""
local pips: { Frame } = {}
local tabs: { [string]: { Button: TextButton, Dot: TextLabel } } = {}
local known: { [string]: boolean } = {} -- the quests we already saw finished
local knownDay: { [string]: number } = {} -- by set

local function saved(set: QuestConfig.Set): any
	return client.Profile and client.Profile[set.Field] or NONE
end

local function done(set: QuestConfig.Set, quest: QuestConfig.Quest): boolean
	return (saved(set).Count[quest.Id] or 0) >= quest.Goal
end

local function doneCount(set: QuestConfig.Set): number
	local total = 0
	if saved(set).Day > 0 then
		for _, quest in ipairs(QuestConfig.List(set, saved(set).Day)) do
			total += if done(set, quest) then 1 else 0
		end
	end
	return total
end

--[[ How many things there are to pick up. ]]
local function ready(set: QuestConfig.Set): number
	local now, total = saved(set), 0
	if now.Day == 0 then
		return 0
	end
	for _, quest in ipairs(QuestConfig.List(set, now.Day)) do
		total += if done(set, quest) and not now.Taken[quest.Id] then 1 else 0
	end
	return total + (if doneCount(set) == MANY and not now.Taken[set.BonusId] then 1 else 0)
end

local function claim(id: string, reward: ShopConfig.Reward)
	if Kit.Ask("Quest", id).Success then
		local _, name, color = Kit.Reward(reward)
		Kit.Sound("LevelUp", 1.2)
		Kit.Toast("You got " .. name .. "!", color)
	end
end

local function makeCards()
	for _, old in ipairs(cards) do
		old.Card.Frame:Destroy()
	end
	table.clear(cards)
	for tier, quest in ipairs(QuestConfig.List(shown, saved(shown).Day)) do
		local entry = shown.Tiers[tier]
		local card = Kit.Card(window.Body, {
			Name = "Quest" .. tier, X = EDGE + (tier - 1) * (ACROSS + GAP), Y = TOP, Wide = ACROSS, Tall = HIGH, Picture = 128, Model = quest.Model, Color = entry.Color,
		}, function()
			claim(quest.Id, entry.Reward)
		end)
		local bar = Create.new("Frame", {
			Name = "Bar", Size = UDim2.new(1, -32, 0, 22), Position = UDim2.new(0, 16, 1, -76), BackgroundColor3 = Theme.Color.Backdrop, BorderSizePixel = 0, Parent = card.Frame,
		}, { Create.Corner(UDim.new(1, 0)) })
		local fill = Create.new("Frame", { Name = "Fill", BackgroundColor3 = entry.Color, BorderSizePixel = 0, Parent = bar }, { Create.Corner(UDim.new(1, 0)) }) :: Frame
		cards[tier] = {
			Card = card, Fill = fill,
			Count = Kit.Text("", bar, UDim2.fromScale(1, 1), UDim2.new(), 13, { TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.5, ZIndex = 3 }),
		}
	end
end

local function makeBonus()
	if bonus then
		bonus.Frame:Destroy()
	end
	bonusFor = shown.Id
	local set = shown
	local model, _, color = Kit.Reward(set.Bonus)
	bonus = Kit.Card(window.Body, {
		Name = "All", X = EDGE, Y = TOP + HIGH + GAP, Wide = WIDE - EDGE * 2, Tall = TALL - TOP - HIGH - GAP - EDGE, Picture = 108, Flat = true, Model = model, Color = color,
	}, function()
		claim(set.BonusId, set.Bonus)
	end)
	for tier = 1, MANY do
		pips[tier] = Create.new("Frame", {
			Name = "Pip" .. tier, Size = UDim2.fromOffset(54, 10), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -24 - (MANY - tier) * 62, 0, 24), BorderSizePixel = 0, Parent = bonus.Frame,
		}, { Create.Corner(UDim.new(1, 0)) }) :: Frame
	end
end

local function draw()
	local now = saved(shown)
	if now.Day == 0 then
		return
	end
	local want = shown.Id .. now.Day
	if want == cardsFor then
		-- They are the right ones already.
	else
		cardsFor = want
		makeCards()
	end
	if bonusFor == shown.Id then
		-- So is this.
	else
		makeBonus()
	end
	for id, tab in pairs(tabs) do
		local on, many = id == shown.Id, ready(QuestConfig.Sets[id])
		tab.Button.BackgroundColor3 = if on then PARCHMENT else Theme.Color.PanelRaised
		tab.Button.TextColor3 = if on then Theme.Color.Backdrop else Theme.Color.TextMuted
		tab.Dot.Visible, tab.Dot.Text = many > 0, tostring(many)
	end
	for tier, quest in ipairs(QuestConfig.List(shown, now.Day)) do
		local entry, mine = shown.Tiers[tier], cards[tier]
		local count, over, taken = now.Count[quest.Id] or 0, done(shown, quest), now.Taken[quest.Id] == true
		local _, name = Kit.Reward(entry.Reward)
		mine.Card.Set({
			Title = quest.Name, Blurb = "Reward: " .. name, Note = entry.Name, NoteColor = entry.Color, Dark = taken,
			Button = if taken then "DONE" elseif over then "CLAIM" else "IN PROGRESS", Dull = taken or not over, ButtonColor = Theme.Color.Positive,
			Tag = if over and not taken then "READY" else nil,
		})
		mine.Fill.Size = UDim2.fromScale(math.clamp(count / quest.Goal, 0, 1), 1)
		mine.Fill.Visible = count > 0
		mine.Count.Text = Kit.Comma(count) .. " / " .. Kit.Comma(quest.Goal)
	end
	local weekly = shown.Id == "Weekly"
	local total, taken = doneCount(shown), now.Taken[shown.BonusId] == true
	local all = total == MANY
	local _, name = Kit.Reward(shown.Bonus)
	bonus.Set({
		Title = "Finish all four", Blurb = if taken then (if weekly then "All done. Come back on Monday!" else "All done. Come back tomorrow!") else "Reward: " .. name .. ". It opens for free at the hatchery.", Dark = taken,
		Button = if taken then "DONE" elseif all then "CLAIM" else total .. " OF " .. MANY .. " DONE", Dull = taken or not all, ButtonColor = Theme.Color.Positive,
		Tag = if all and not taken then "READY" else nil,
	})
	for tier, pip in ipairs(pips) do
		pip.BackgroundColor3 = if done(shown, QuestConfig.List(shown, now.Day)[tier]) then shown.Tiers[tier].Color else Theme.Color.PanelHover
	end
	local left = QuestConfig.EndsIn(shown, os.time())
	window.Title.Text = shown.Title
	window.Note.Text = if weekly then string.format("Four big ones every Monday. New ones in %s%s.", if left >= 86400 then left // 86400 .. "d " else "", Kit.Clock(left % 86400))
		else "Four new ones every day, in " .. Kit.Clock(left) .. "."
	window.Coins.Text = Kit.Comma(Kit.Purse()) .. " coins"
end

local function build()
	window = Kit.Window("Quests", "DAILY QUESTS", WIDE, TALL, PARCHMENT, draw)
	window.Anywhere = true
	for i, id in ipairs(QuestConfig.Order) do
		local button = Create.new("TextButton", {
			Name = id, Text = string.upper(id), Font = Theme.Font.Display, TextSize = 18, BorderSizePixel = 0, Parent = window.Body,
			Size = UDim2.fromOffset(136, 40), Position = UDim2.fromOffset(WIDE / 2 - 143 + (i - 1) * 146, 18),
		}, { Create.Corner(UDim.new(0, 10)) }) :: TextButton
		local dot = Create.new("TextLabel", {
			Name = "Dot", Size = UDim2.fromOffset(22, 22), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -3, 0, 3), BorderSizePixel = 0, ZIndex = 3,
			BackgroundColor3 = Color3.fromRGB(232, 54, 72), Font = Theme.Font.Display, TextSize = 13, TextColor3 = Color3.new(1, 1, 1), Visible = false, Parent = button,
		}, { Create.Corner(UDim.new(1, 0)) }) :: TextLabel
		tabs[id] = { Button = button, Dot = dot }
		button.Activated:Connect(function()
			shown = QuestConfig.Sets[id]
			Kit.Sound("Pick", 1.5)
			draw()
		end)
	end
	Kit.Icon("Quests", Enum.KeyCode.J, "QuestScroll", 3, PARCHMENT, window, function()
		local many = ready(QuestConfig.Sets.Daily) + ready(QuestConfig.Sets.Weekly)
		return if many > 0 then tostring(many) else nil
	end)
end

--[[ Says so the moment one is finished, wherever you are. ]]
local function notice()
	for _, id in ipairs(QuestConfig.Order) do
		local set = QuestConfig.Sets[id]
		local now = saved(set)
		if now.Day == 0 then
			continue
		end
		local same = knownDay[id] == now.Day
		knownDay[id] = now.Day
		for _, quest in ipairs(QuestConfig.List(set, now.Day)) do
			local over = done(set, quest)
			if over and not known[quest.Id] and same then
				Kit.Sound("LevelUp", 1.35)
				Kit.Toast((if id == "Weekly" then "Weekly quest done: " else "Quest done: ") .. quest.Name .. "!  Press J", set.Tiers[quest.Tier].Color)
			end
			known[quest.Id] = over
		end
	end
end

local started = false

function QuestController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState
	client.ProfileChanged:Connect(function()
		notice()
		if window and Kit.Opened() == window then
			draw()
		end
	end)
	notice()
	task.spawn(function()
		ReplicatedStorage:WaitForChild("PetModels")
		ReplicatedStorage:WaitForChild("EnemyBodies")
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		build()
		while true do
			task.wait(1)
			if Kit.Opened() == window then
				draw()
			end
		end
	end)
end

return QuestController
