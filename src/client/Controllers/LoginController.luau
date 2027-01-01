--!strict
--[[
	LoginController — a present for every day that you play, with a Mythic pet at the end of
	the week. A missed day can still be taken when you are back. It opens by itself the first time you are on the island each day, and
	with K after that. What is in it is ShopConfig.Login; ShopService counts the days.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local PetConfig = require(Config.PetConfig)
local ShopConfig = require(Config.ShopConfig)
local Theme = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("UI").Theme)

local CameraController = require(script.Parent.CameraController)
local Kit = require(script.Parent.StoreKit)

local LoginController = {}

local EDGE, GAP, CARD, LAST, HIGH, TOP = 28, 12, 172, 296, 238, 92
local MANY = #ShopConfig.Login
local WIDE = EDGE * 2 + (CARD + GAP) * (MANY - 1) + LAST
local BLUE = Color3.fromRGB(92, 140, 255)
local NONE = { Day = 0, Streak = 0, Owed = 0 }

local client: any
local window: Kit.Window
local cards: { Kit.Card } = {}

local function saved(): any
	return client.Profile and client.Profile.Shop.Login or NONE
end

--[[ The last day taken, and what comes before day 1 of the week to show: the one with the
     oldest present still in it. ]]
local function taken(): (number, number)
	local login = saved()
	local done = login.Streak - login.Owed
	return done, (math.max(if login.Owed > 0 then done + 1 else done, 1) - 1) // MANY * MANY
end

local function draw()
	local login = saved()
	local done, before = taken()
	for index, reward in ipairs(ShopConfig.Login) do
		local _, name = Kit.Reward(reward)
		local day = before + index
		local gone, now = day <= done, day == done + 1 and login.Owed > 0
		local days = day - login.Streak
		local pet = reward.Pet and PetConfig.Get(reward.Pet)
		cards[index].Set({
			Title = string.gsub(name, "Free ", ""), Note = "DAY " .. index, NoteColor = if now then Theme.Color.Positive else Theme.Color.TextMuted, Dark = gone,
			Blurb = if pet then "A " .. pet.Rarity .. " pet you get nowhere else. " .. (string.match(pet.Blurb, "^[^.]+%.") or "") else nil,
			Button = if gone then "GOT IT" elseif now then "TAKE IT" elseif days <= 0 then "AND THEN THIS" elseif days == 1 then "TOMORROW" else "IN " .. days .. " DAYS",
			Dull = not now, ButtonColor = Theme.Color.Positive, Tag = if now and days < 0 then "SAVED FOR YOU" elseif days == 0 and not gone then "TODAY" elseif pet and not gone then "MYTHIC" else nil,
		})
	end
	window.Title.Text = if login.Streak > 1 then "LOGIN STREAK: " .. login.Streak .. " DAYS" else "LOGIN STREAK"
	window.Note.Text = "Miss a day and it is saved for you. Miss more and those are skipped. The next one is ready in " .. Kit.Clock(86400 - os.time() % 86400) .. "."
end

local function build()
	window = Kit.Window("Login", "LOGIN STREAK", WIDE, TOP + HIGH + EDGE, BLUE, draw)
	for index, reward in ipairs(ShopConfig.Login) do
		local model, name, color = Kit.Reward(reward)
		local last = index == MANY
		cards[index] = Kit.Card(window.Body, {
			Name = "Day" .. index, X = EDGE + (index - 1) * (CARD + GAP), Y = TOP, Wide = if last then LAST else CARD, Tall = HIGH, Picture = if last then 124 else 108, Model = model, Color = color,
		}, function()
			local login = saved()
			local done, before = taken()
			local day = before + index
			if day ~= done + 1 or login.Owed < 1 then
				Kit.Toast(if day <= done then "You already have that one" elseif day <= login.Streak then "Take the other one first" else "Not yet. Come back every day", Theme.Color.Warning)
			elseif Kit.Ask("Login", nil).Success then
				Kit.Sound("LevelUp", if last then 0.9 else 1.2)
				Kit.Toast("You got " .. name .. "!", color)
			end
		end)
	end
	Kit.Icon("Login", Enum.KeyCode.K, "LoginCalendar", 4, BLUE, window, function()
		local owed = saved().Owed
		return if owed > 0 then tostring(owed) else nil
	end)
end

local started = false

--[[ After StoreKit. ]]
function LoginController.Start(clientState: any)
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
		build()
		local shownFor, calm = 0, 0
		while true do
			task.wait(0.5)
			local login = saved()
			if Kit.Opened() == window then
				shownFor = login.Day
				draw()
			elseif login.Owed > 0 and shownFor ~= login.Day and Kit.OnIsland() and not Kit.Opened() and not CameraController.IsFree() then
				-- Once they have had a moment to look round.
				calm += 1
				if calm >= 5 then
					shownFor = login.Day
					Kit.Show(window)
				end
			else
				calm = 0
			end
		end
	end)
end

return LoginController
