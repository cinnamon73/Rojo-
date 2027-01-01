--!strict
--[[
	GiftsController — presents for minutes played today. ShopService keeps the time and this
	counts along. What is in them is ShopConfig. The free wheel is WheelController.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopConfig = require(ReplicatedStorage:WaitForChild("Config").ShopConfig)
local UIModules = ReplicatedStorage:WaitForChild("Modules"):WaitForChild("UI")
local Create = require(UIModules.Create)
local Theme = require(UIModules.Theme)

local Kit = require(script.Parent.StoreKit)

local GiftsController = {}

local ACROSS, EDGE, GAP = 5, 28, 14
local CARD, HIGH, TOP = 282, 128, 92 -- a card, and where the first row starts
local WIDE = EDGE * 2 + ACROSS * CARD + (ACROSS - 1) * GAP
local ROW = HIGH + 9 + GAP + 6 -- with its bar
local TALL = TOP + math.ceil(#ShopConfig.Playtime / ACROSS) * ROW + 10
local VIOLET = Color3.fromRGB(186, 112, 255)


local client: any

--========================================================================
-- Playing
--========================================================================

local gifts: Kit.Window
local cards: { { Card: Kit.Card, Fill: Frame } } = {}
local heardAt = os.clock() -- when the server last said how long you have played

local function played(): number
	return Kit.Shop().Play.Seconds + os.clock() - heardAt
end

--[[ "45 minutes", "2 hours" or "1 h 15 min". ]]
local function long(minutes: number): string
	local hours, rest = minutes // 60, minutes % 60
	if hours == 0 then
		return rest .. " minutes"
	elseif rest > 0 then
		return hours .. " h " .. rest .. " min"
	end
	return hours .. (if hours == 1 then " hour" else " hours")
end

local function waiting(): number
	local taken, seconds, ready = Kit.Shop().Play.Taken, played(), 0
	for index, step in ipairs(ShopConfig.Playtime) do
		if seconds >= step.Minutes * 60 and not taken[tostring(index)] then
			ready += 1
		end
	end
	return if client.Profile then ready else 0
end

local function drawGifts()
	local taken, seconds = Kit.Shop().Play.Taken, played()
	for index, step in ipairs(ShopConfig.Playtime) do
		local _, name, color = Kit.Reward(step.Reward)
		local left = step.Minutes * 60 - seconds
		local gone = taken[tostring(index)] == true
		cards[index].Card.Set({
			Title = string.gsub(name, "Free ", ""), Blurb = if gone then "Back again tomorrow." else long(step.Minutes) .. " played", Dark = gone,
			Button = if gone then "OPENED" elseif left > 0 then Kit.Clock(left) else "OPEN", Dull = gone or left > 0, ButtonColor = Theme.Color.Positive,
			Tag = if not gone and left <= 0 then "READY" else nil,
		})
		local fill = cards[index].Fill
		fill.Size = UDim2.fromScale(math.clamp(seconds / (step.Minutes * 60), 0.02, 1), 1)
		fill.BackgroundColor3 = if left <= 0 then Theme.Color.Positive else color
	end
	gifts.Note.Text = "Presents for playing. They start again every day, in " .. Kit.Clock(86400 - os.time() % 86400) .. "."
end

local function buildGifts()
	gifts = Kit.Window("Gifts", "FREE GIFTS", WIDE, TALL, VIOLET, drawGifts)
	for index, step in ipairs(ShopConfig.Playtime) do
		local model, name, color = Kit.Reward(step.Reward)
		local x, y = EDGE + (index - 1) % ACROSS * (CARD + GAP), TOP + (index - 1) // ACROSS * ROW
		local card = Kit.Card(gifts.Body, { Name = "Gift" .. index, X = x, Y = y, Wide = CARD, Tall = HIGH, Flat = true, Picture = 84, Model = model, Color = color }, function()
			local answer = Kit.Ask("Claim", index)
			if answer.Success then
				Kit.Sound("LevelUp", 1.2)
				Kit.Toast("You got " .. name .. "!", color)
			end
		end)
		local bar = Create.new("Frame", { Name = "Bar", Size = UDim2.fromOffset(CARD, 8), Position = UDim2.fromOffset(x, y + HIGH + 6), BackgroundColor3 = Theme.Color.PanelRaised, BorderSizePixel = 0, Parent = gifts.Body }, { Create.Corner(UDim.new(1, 0)) })
		cards[index] = { Card = card, Fill = Create.new("Frame", { Name = "Fill", BackgroundColor3 = color, BorderSizePixel = 0, Parent = bar }, { Create.Corner(UDim.new(1, 0)) }) :: Frame }
	end
	Kit.Icon("Gifts", Enum.KeyCode.G, "Gift", 2, VIOLET, gifts, function()
		local ready = waiting()
		return if ready > 0 then tostring(ready) else nil
	end)
end

local started = false

function GiftsController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState
	client.ProfileChanged:Connect(function()
		heardAt = os.clock()
	end)
	task.spawn(function()
		ReplicatedStorage:WaitForChild("PetModels")
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		buildGifts()
		while true do
			if Kit.Opened() == gifts then
				drawGifts()
			end
			task.wait(0.5)
		end
	end)
end

return GiftsController
