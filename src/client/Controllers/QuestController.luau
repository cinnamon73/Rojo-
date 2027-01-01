--!strict
--[[
	QuestController — today's three quests and the prize for doing them all. J opens them, or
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

local WIDE, TALL, EDGE, GAP = 960, 560, 28, 14
local ACROSS = (WIDE - EDGE * 2 - GAP * 2) / 3
local TOP, HIGH = 88, 300
local PARCHMENT = Color3.fromRGB(240, 196, 120)
local NONE = { Day = 0, Count = {}, Taken = {} }

local client: any
local window: Kit.Window
-- Three cards for the quests. They are made again when the day changes.
local cards: { { Card: Kit.Card, Fill: Frame, Count: TextLabel } } = {}
local cardsFor = -1
local bonus: Kit.Card
local pips: { Frame } = {}
local known: { [string]: boolean } = {} -- the quests we already saw finished
local knownDay = -1

local function saved(): any
	return client.Profile and client.Profile.Quests or NONE
end

local function done(quest: QuestConfig.Quest): boolean
	return (saved().Count[quest.Id] or 0) >= quest.Goal
end

local function doneCount(): number
	local total = 0
	if saved().Day > 0 then
		for _, quest in ipairs(QuestConfig.List(saved().Day)) do
			total += if done(quest) then 1 else 0
		end
	end
	return total
end

--[[ How many things there are to pick up. ]]
local function ready(): number
	local now, total = saved(), 0
	if now.Day == 0 then
		return 0
	end
	for _, quest in ipairs(QuestConfig.List(now.Day)) do
		total += if done(quest) and not now.Taken[quest.Id] then 1 else 0
	end
	return total + (if doneCount() == #QuestConfig.Tiers and not now.Taken[QuestConfig.BonusId] then 1 else 0)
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
	cardsFor = saved().Day
	for tier, quest in ipairs(QuestConfig.List(cardsFor)) do
		local entry = QuestConfig.Tiers[tier]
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

local function draw()
	local now = saved()
	if now.Day == 0 then
		return
	elseif now.Day ~= cardsFor then
		makeCards()
	end
	for tier, quest in ipairs(QuestConfig.List(now.Day)) do
		local entry, mine = QuestConfig.Tiers[tier], cards[tier]
		local count, over, taken = now.Count[quest.Id] or 0, done(quest), now.Taken[quest.Id] == true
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
	local total, taken = doneCount(), now.Taken[QuestConfig.BonusId] == true
	local all = total == #QuestConfig.Tiers
	local _, name = Kit.Reward(QuestConfig.Bonus)
	bonus.Set({
		Title = "Finish all three", Blurb = if taken then "All done. Come back tomorrow!" else "Reward: " .. name .. ". It opens for free at the hatchery.", Dark = taken,
		Button = if taken then "DONE" elseif all then "CLAIM" else total .. " OF " .. #QuestConfig.Tiers .. " DONE", Dull = taken or not all, ButtonColor = Theme.Color.Positive,
		Tag = if all and not taken then "READY" else nil,
	})
	for tier, pip in ipairs(pips) do
		pip.BackgroundColor3 = if done(QuestConfig.List(now.Day)[tier]) then QuestConfig.Tiers[tier].Color else Theme.Color.PanelHover
	end
	window.Note.Text = "Three new ones every day, in " .. Kit.Clock(86400 - os.time() % 86400) .. "."
	window.Coins.Text = Kit.Comma(Kit.Purse()) .. " coins"
end

local function build()
	window = Kit.Window("Quests", "DAILY QUESTS", WIDE, TALL, PARCHMENT, draw)
	window.Anywhere = true
	local model, _, color = Kit.Reward(QuestConfig.Bonus)
	bonus = Kit.Card(window.Body, {
		Name = "All", X = EDGE, Y = TOP + HIGH + GAP, Wide = WIDE - EDGE * 2, Tall = TALL - TOP - HIGH - GAP - EDGE, Picture = 108, Flat = true, Model = model, Color = color,
	}, function()
		claim(QuestConfig.BonusId, QuestConfig.Bonus)
	end)
	for tier in ipairs(QuestConfig.Tiers) do
		pips[tier] = Create.new("Frame", {
			Name = "Pip" .. tier, Size = UDim2.fromOffset(54, 10), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -24 - (#QuestConfig.Tiers - tier) * 62, 0, 24), BorderSizePixel = 0, Parent = bonus.Frame,
		}, { Create.Corner(UDim.new(1, 0)) }) :: Frame
	end
	Kit.Icon("Quests", Enum.KeyCode.J, "QuestScroll", 3, PARCHMENT, window, function()
		local many = ready()
		return if many > 0 then tostring(many) else nil
	end)
end

--[[ Says so the moment one is finished, wherever you are. ]]
local function notice()
	local now = saved()
	if now.Day == 0 then
		return
	end
	local first = knownDay ~= now.Day
	if first then
		knownDay = now.Day
		table.clear(known)
	end
	for _, quest in ipairs(QuestConfig.List(now.Day)) do
		if done(quest) and not known[quest.Id] then
			known[quest.Id] = true
			if not first then
				Kit.Sound("LevelUp", 1.35)
				Kit.Toast("Quest done: " .. quest.Name .. "!  Press J", QuestConfig.Tiers[quest.Tier].Color)
			end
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
