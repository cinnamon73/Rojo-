--!strict
--[[
	DifficultyController — the four cards that come up while you stand on the dais, to choose
	how hard the run will be: 1 to 4, or a tap. With more than one player it is a vote, which
	LobbyService counts. The numbers are in DifficultyConfig.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")
local UIModules = Modules:WaitForChild("UI")
local Create = require(UIModules.Create)
local DifficultyConfig = require(Config.DifficultyConfig)
local LobbyConfig = require(Config.LobbyConfig)
local Remotes = require(Modules.Remotes)
local RunPhase = require(Modules.RunPhase)
local Theme = require(UIModules.Theme)
local TrainingConfig = require(Config.TrainingConfig)

local StoreKit = require(script.Parent.StoreKit)

local DifficultyController = {}

local WIDE, HIGH, GAP = 236, 180, 14
local CENTRE = Enum.TextXAlignment.Center
local KEYS = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four }

type Card = { Id: string, Frame: TextButton, Ring: UIStroke, Pop: UIScale, Blurb: TextLabel, Best: TextLabel, Votes: TextLabel }

local player = Players.LocalPlayer
local client: any
local runState: Instance
local row: Frame
local heading: TextLabel
local cards: { Card } = {}
local shown = false
local chosen = ""

--[[ Is the local player standing where they can choose? ]]
function DifficultyController.Choosing(): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and RunPhase.Of(player) == "Lobby" and not player:GetAttribute("Waiting") and LobbyConfig.InCircle(root.Position)
end

local function vote(index: number)
	local id = DifficultyConfig.Order[index]
	if id and DifficultyController.Choosing() and player:GetAttribute("Vote") ~= id then
		StoreKit.Sound("Pick", 1.1)
		;(Remotes.Get("DifficultyRequest") :: RemoteEvent):FireServer(id)
	end
end

local function build()
	local gui = Create.new("ScreenGui", {
		Name = "Difficulty", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 18, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	}) :: ScreenGui
	local across = #DifficultyConfig.Order * (WIDE + GAP) - GAP
	row = Create.new("Frame", {
		Name = "Cards", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -34), Size = UDim2.fromOffset(across, HIGH + 40),
		BackgroundTransparency = 1, Visible = false, Parent = gui,
	}) :: Frame
	local fit = Create.new("UIScale", { Parent = row }) :: UIScale
	heading = StoreKit.Text("", row, UDim2.new(1, 0, 0, 28), UDim2.new(), 20, { TextXAlignment = CENTRE, TextStrokeTransparency = 0.4 })

	for index, id in ipairs(DifficultyConfig.Order) do
		local level = DifficultyConfig.Get(id)
		local frame = Create.new("TextButton", {
			Name = id, Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(WIDE, HIGH),
			Position = UDim2.new(0, (index - 1) * (WIDE + GAP) + WIDE / 2, 1, 0),
			BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.08, BorderSizePixel = 0, Parent = row,
		}, {
			Create.Corner(UDim.new(0, 14)),
			Create.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(level.Color:Lerp(Theme.Color.Backdrop, 0.62), Theme.Color.Backdrop) }),
		}) :: TextButton
		local ring = Create.Stroke(level.Color, 2) :: UIStroke
		ring.Parent = frame
		local pop = Create.new("UIScale", { Parent = frame }) :: UIScale
		local function text(words: string, y: number, high: number, size: number, color: Color3, font: Enum.Font?): TextLabel
			return StoreKit.Text(words, frame, UDim2.new(1, -24, 0, high), UDim2.fromOffset(12, y), size, {
				TextXAlignment = CENTRE, TextColor3 = color, Font = font or Theme.Font.Bold, TextWrapped = true,
			})
		end
		text(level.Name:upper(), 16, 30, 25, level.Color:Lerp(Color3.new(1, 1, 1), 0.25), Theme.Font.Display)
		local blurb = text(level.Blurb, 47, 20, 14, Theme.Color.TextMuted, Theme.Font.Medium)
		text(if level.Health == 1 then "Usual enemy health" else string.format("%gx enemy health", level.Health), 70, 22, 16, Theme.Color.Text)
		text(if level.Coins == 1 then "Usual coins" else string.format("%gx coins", level.Coins), 93, 22, 16, StoreKit.Gold)
		local best = text("", 120, 20, 14, Theme.Color.TextMuted, Theme.Font.Medium)
		local votes = text("", 145, 24, 15, Theme.Color.Text)
		if UserInputService.KeyboardEnabled then
			Create.new("TextLabel", {
				Name = "Key", Size = UDim2.fromOffset(26, 26), Position = UDim2.fromOffset(9, 9), BackgroundColor3 = Theme.Color.Text, BorderSizePixel = 0,
				Font = Theme.Font.Display, TextSize = 15, TextColor3 = Theme.Color.Backdrop, Text = tostring(index), Parent = frame,
			}, { Create.Corner(UDim.new(0, 7)) })
		end
		frame.Activated:Connect(function()
			vote(index)
		end)
		cards[index] = { Id = id, Frame = frame, Ring = ring, Pop = pop, Blurb = blurb, Best = best, Votes = votes }
	end

	local function rescale()
		fit.Scale = math.clamp(math.min(gui.AbsoluteSize.X / (across + 80), gui.AbsoluteSize.Y / 760), 0.35, 1.2)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)
	rescale()
end

local function draw()
	local many = #Players:GetPlayers() > 1
	local count: { [string]: number } = {}
	for _, other in ipairs(Players:GetPlayers()) do
		local root = other.Character and other.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local theirs = other:GetAttribute("Vote") :: string?
		if theirs and root and LobbyConfig.InCircle(root.Position) then
			count[theirs] = (count[theirs] or 0) + 1
		end
	end
	local now = runState:GetAttribute("Difficulty") or DifficultyConfig.Default
	heading.Text = if many then "Vote for how hard it will be" else "How hard will it be?"
	local class = client.Loadout.Class
	local trained = if class and client.Profile then TrainingConfig.Total(class, client.Profile.Training[class]) else 0
	local best = client.Profile and client.Profile.Stats.BestOn or {}
	for _, card in ipairs(cards) do
		local level, on, votes = DifficultyConfig.Get(card.Id), card.Id == now, count[card.Id] or 0
		card.Ring.Thickness = if on then 5 else 2
		card.Ring.Transparency = if on then 0 else 0.55
		card.Frame.BackgroundTransparency = if on then 0 else 0.1
		if level.Training > 0 then
			card.Blurb.Text = string.format("Training: %d of %d", math.min(trained, level.Training), level.Training)
			card.Blurb.TextColor3 = if trained >= level.Training then Theme.Color.Positive else Theme.Color.Warning
		end
		card.Best.Text = if best[card.Id] then "Your best: wave " .. best[card.Id]
			elseif level.Ranked then "Not played yet" else "Not on the leaderboard"
		card.Votes.Text = if many and votes > 0 then votes .. (if votes == 1 then " vote" else " votes") .. (if on then ", chosen" else "")
			elseif on then "CHOSEN" else ""
		card.Votes.TextColor3 = if on then level.Color:Lerp(Color3.new(1, 1, 1), 0.3) else Theme.Color.TextMuted
		if now ~= chosen then
			TweenService:Create(card.Pop, Theme.Tween.Pop, { Scale = if on then 1.07 else 0.97 }):Play()
		end
	end
	chosen = now
end

local started = false

function DifficultyController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState
	runState = ReplicatedStorage:WaitForChild("RunState")
	build()

	UserInputService.InputBegan:Connect(function(input, processed)
		local index = table.find(KEYS, input.KeyCode)
		if index and not processed then
			vote(index)
		end
	end)
	RunService.Heartbeat:Connect(function()
		-- A shop window goes in front of everything.
		local show = DifficultyController.Choosing() and StoreKit.Opened() == nil
		if show ~= shown then
			shown = show
			row.Visible = show
		end
		if show then
			draw()
		end
	end)
end

return DifficultyController
