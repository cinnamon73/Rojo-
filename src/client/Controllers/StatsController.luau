--!strict
--[[
	StatsController — the results when a run ends, your stats and the global
	leaderboards on L. The boards on the lobby island are BoardController's.

	Everything here is drawn from what the server says: attributes on each Player
	(see StatsService), the profile, and ReplicatedStorage.Leaderboards.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local RunPhase = require(Modules.RunPhase)
local UIModules = Modules:WaitForChild("UI")

local Create = require(UIModules.Create)
local Theme = require(UIModules.Theme)
local DifficultyConfig = require(ReplicatedStorage:WaitForChild("Config").DifficultyConfig)
local StatsConfig = require(ReplicatedStorage:WaitForChild("Config").StatsConfig)

local BoardController = require(script.Parent.BoardController)
local CameraController = require(script.Parent.CameraController)

local player = Players.LocalPlayer

local StatsController = {}

local KEY = Enum.KeyCode.L
local LEFT, RIGHT, CENTRE = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right, Enum.TextXAlignment.Center
local GOLD = Color3.fromRGB(255, 205, 80)
local MEDALS = { GOLD, Color3.fromRGB(206, 214, 228), Color3.fromRGB(222, 146, 92) }
local ROW = 30
local MOST_RESULTS = 8

type Entry = { Id: number, Name: string, Score: number }

local client: any = nil
local boards: Instance
local panel: Frame
local page: Frame
local results: Frame
local lists: { [string]: { Entry } } = {}
local wave = StatsConfig.MainWave -- the difficulty whose waves are showing
local freed = false -- this let go of the mouse

local function text(message: string, parent: Instance, size: UDim2, position: UDim2, textSize: number, props: any?): TextLabel
	local merged: any = { Size = size, Position = position, TextSize = textSize, Font = Theme.Font.Bold, Parent = parent }
	for key, value in pairs(props or {}) do
		merged[key] = value
	end
	return Create.Label(message, merged)
end

--[[ 1234567 to 1,234,567. ]]
local function number(value: any): string
	local digits = tostring(math.floor(tonumber(value) or 0))
	local grouped = string.reverse((string.gsub(string.reverse(digits), "(%d%d%d)", "%1,")))
	return (string.gsub(grouped, "^,", ""))
end

local function row(parent: Instance, y: number, mine: boolean): Frame
	return Create.new("Frame", {
		Name = "Row", Size = UDim2.new(1, 0, 0, ROW - 4), Position = UDim2.fromOffset(0, y),
		BackgroundColor3 = if mine then Theme.Color.Accent else Theme.Color.PanelRaised,
		BackgroundTransparency = if mine then 0.35 else 0.4, BorderSizePixel = 0, Parent = parent,
	}, { Create.Corner(Theme.Radius.Small) }) :: Frame
end

local function placeRow(parent: Instance, y: number, place: number, entry: Entry)
	local line = row(parent, y, entry.Id == player.UserId)
	text(tostring(place), line, UDim2.new(0, 34, 1, 0), UDim2.fromOffset(6, 0), 16,
		{ TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = MEDALS[place] or Theme.Color.TextMuted })
	text(entry.Name, line, UDim2.new(1, -140, 1, 0), UDim2.fromOffset(48, 0), 16,
		{ TextXAlignment = LEFT, TextTruncate = Enum.TextTruncate.AtEnd })
	text(number(entry.Score), line, UDim2.new(0, 84, 1, 0), UDim2.new(1, -94, 0, 0), 16, { TextXAlignment = RIGHT })
end

local drawPage: () -> ()

--[[ Which difficulty to look at. ]]
local function tabs(parent: Instance)
	for i, id in ipairs(DifficultyConfig.Order) do
		local level, on = DifficultyConfig.Get(id), id == wave
		local button = Create.new("TextButton", {
			Name = id, Text = level.Name, Font = Theme.Font.Bold, TextSize = 13, BorderSizePixel = 0, Parent = parent,
			Size = UDim2.fromOffset(73, 24), Position = UDim2.fromOffset((i - 1) * 77, 32),
			BackgroundColor3 = if on then level.Color else Theme.Color.PanelRaised, TextColor3 = if on then Theme.Color.Backdrop else level.Color,
		}, { Create.Corner(Theme.Radius.Small) }) :: TextButton
		button.Activated:Connect(function()
			wave = id
			drawPage()
		end)
	end
end

--[[ One leaderboard: its best few, then where you are if that is further down. ]]
local function drawBoard(parent: Instance, board: StatsConfig.Board)
	local top = if board.Group then 64 else 34
	if board.Group then
		tabs(parent)
	end
	text(board.Title, parent, UDim2.new(1, 0, 0, 28), UDim2.new(), 18,
		{ TextXAlignment = LEFT, Font = Theme.Font.Display, TextColor3 = GOLD })
	local list = lists[board.Id] or {}
	local mine: number? = nil
	for place, entry in ipairs(list) do
		if entry.Id == player.UserId then
			mine = place
		end
		if place <= StatsConfig.Shown then
			placeRow(parent, top + (place - 1) * ROW, place, entry)
		end
	end
	local below = top + StatsConfig.Shown * ROW + 8
	if #list == 0 then
		text("Nobody yet. Be the first.", parent, UDim2.new(1, 0, 0, 24), UDim2.fromOffset(0, top + 4), 15,
			{ TextXAlignment = LEFT, TextColor3 = Theme.Color.TextMuted })
	elseif mine and mine > StatsConfig.Shown then
		placeRow(parent, below, mine, list[mine])
	elseif not mine then
		text(string.format("You are not in the top %d yet", StatsConfig.Listed), parent, UDim2.new(1, 0, 0, 24),
			UDim2.fromOffset(0, below), 14, { TextXAlignment = LEFT, TextColor3 = Theme.Color.TextMuted })
	end
end

local function clear(frame: Instance)
	for _, child in ipairs(frame:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function column(parent: Instance, x: number, y: number, width: number): Frame
	return Create.new("Frame", {
		Name = "Column", Size = UDim2.new(0, width, 1, -y), Position = UDim2.fromOffset(x, y),
		BackgroundTransparency = 1, Parent = parent,
	}) :: Frame
end

local function drawOwn(own: Instance)
	text("YOU", own, UDim2.new(1, 0, 0, 28), UDim2.new(), 18,
		{ TextXAlignment = LEFT, Font = Theme.Font.Display, TextColor3 = GOLD })
	local stats = client.Profile and client.Profile.Stats or {}
	for i, entry in ipairs(StatsConfig.Page) do
		local y = 34 + (i - 1) * 52
		text(entry.Name, own, UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, y), 14,
			{ TextXAlignment = LEFT, TextColor3 = Theme.Color.TextMuted })
		text(number(stats[entry.Stat]), own, UDim2.new(1, 0, 0, 28), UDim2.fromOffset(0, y + 17), 24,
			{ TextXAlignment = LEFT, Font = Theme.Font.Display })
	end
end

function drawPage()
	clear(page)
	drawOwn(column(page, 28, 78, 270))
	local across = 0
	for _, board in ipairs(StatsConfig.Boards) do
		if not board.Stand and (not board.Group or board.Id == wave) then
			drawBoard(column(page, 326 + across * 328, 78, 304), board)
			across += 1
		end
	end
end

local function drawScreens()
	BoardController.Draw(lists, client.Profile)
end

--[[ Everyone who was here, most kills first. ]]
local function drawResults()
	clear(results)
	local everyone = Players:GetPlayers()
	local function of(who: Player, what: string): number
		return (who:GetAttribute(what) :: number?) or 0
	end
	table.sort(everyone, function(a, b)
		return of(a, "RunKills") > of(b, "RunKills")
	end)
	local best = player:GetAttribute("RunBest") == true
	local level = DifficultyConfig.Get((ReplicatedStorage :: any).RunState:GetAttribute("Difficulty"))
	text(if best then "NEW HIGHEST WAVE ON " .. string.upper(level.Name) else "", results, UDim2.new(1, 0, 0, 30), UDim2.new(), 24,
		{ TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = GOLD })
	for i, heading in ipairs({ "KILLS", "BOSSES", "PICK UPS" }) do
		text(heading, results, UDim2.fromOffset(90, 20), UDim2.new(1, -290 + (i - 1) * 94, 0, 34), 13,
			{ TextXAlignment = CENTRE, TextColor3 = Theme.Color.TextMuted })
	end
	for i, who in ipairs(everyone) do
		if i > MOST_RESULTS then
			break
		end
		local line = row(results, 56 + (i - 1) * ROW, who == player)
		text(who.DisplayName, line, UDim2.new(1, -310, 1, 0), UDim2.fromOffset(12, 0), 16,
			{ TextXAlignment = LEFT, TextTruncate = Enum.TextTruncate.AtEnd })
		for j, what in ipairs({ "RunKills", "RunBosses", "RunRevives" }) do
			text(number(of(who, what)), line, UDim2.new(0, 90, 1, 0), UDim2.new(1, -290 + (j - 1) * 94, 0, 0), 16,
				{ TextXAlignment = CENTRE })
		end
	end
	text("L  stats and leaderboards", results, UDim2.new(1, 0, 0, 20),
		UDim2.fromOffset(0, 64 + math.min(#everyone, MOST_RESULTS) * ROW), 14,
		{ TextXAlignment = CENTRE, TextColor3 = Theme.Color.TextMuted })
end

local function read(board: StatsConfig.Board)
	local value = boards:WaitForChild(board.Id) :: StringValue
	local function update()
		local ok, list = pcall(function()
			return HttpService:JSONDecode(value.Value)
		end)
		lists[board.Id] = if ok and type(list) == "table" then list else {}
		drawScreens()
		if panel.Visible then
			drawPage()
		end
	end
	value:GetPropertyChangedSignal("Value"):Connect(update)
	update()
end

local function build()
	local gui = Create.new("ScreenGui", {
		Name = "Stats", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 5,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}) :: ScreenGui
	local fit = Create.new("UIScale", { Name = "Fit" }) :: UIScale
	panel = Create.new("Frame", {
		Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(986, 500), BackgroundColor3 = Theme.Color.Backdrop, BackgroundTransparency = 0.08,
		BorderSizePixel = 0, Visible = false, Parent = gui,
	}, { Create.Corner(Theme.Radius.Medium), Create.Stroke(Theme.Color.Divider, 2), fit }) :: Frame
	text("STATS AND LEADERBOARDS", panel, UDim2.new(1, -56, 0, 36), UDim2.fromOffset(28, 22), 28,
		{ TextXAlignment = LEFT, Font = Theme.Font.Display })
	text("L to close", panel, UDim2.fromOffset(120, 36), UDim2.new(1, -148, 0, 22), 15,
		{ TextXAlignment = RIGHT, TextColor3 = Theme.Color.TextMuted })
	-- While a button with Modal on is showing, first person lets go of the mouse.
	Create.new("TextButton", { Name = "Free", Modal = true, Text = "", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 0, Parent = panel })
	page = Create.new("Frame", { Name = "Page", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = panel }) :: Frame

	local resultsFit = Create.new("UIScale", { Name = "Fit" }) :: UIScale
	results = Create.new("Frame", {
		Name = "Results", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 40),
		Size = UDim2.fromOffset(620, 320), BackgroundTransparency = 1, Visible = false, Parent = gui,
	}, { resultsFit }) :: Frame

	local camera = Workspace.CurrentCamera :: Camera
	local function resize()
		local view = camera.ViewportSize
		fit.Scale = math.clamp(math.min(view.X / 1030, view.Y / 542), 0.35, 1.3)
		-- The lower half of the screen, less the line it hangs under.
		resultsFit.Scale = math.clamp(math.min(view.X / 660, (view.Y / 2 - 40) / 326), 0.35, 1.2)
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(resize)
	resize()

	local playerGui = player:WaitForChild("PlayerGui")
	local old = playerGui:FindFirstChild("Stats")
	if old then
		old:Destroy()
	end
	gui.Parent = playerGui
end

function StatsController.IsOpen(): boolean
	return panel.Visible
end

local function toggle()
	panel.Visible = not panel.Visible
	if panel.Visible and not CameraController.IsFree() then
		freed = true
		CameraController.SetFree(true)
	elseif freed and not panel.Visible then
		freed = false
		CameraController.SetFree(false)
	end
	results.Visible = not panel.Visible and RunPhase.Of(player) == "Ended"
	if panel.Visible then
		drawPage()
	end
end

local started = false

function StatsController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState
	build()
	BoardController.Start()
	drawScreens()

	client.ProfileChanged:Connect(function()
		drawScreens()
		if panel.Visible then
			drawPage()
		end
	end)
	local function onPhase()
		local over = RunPhase.Of(player) == "Ended"
		results.Visible = over and not panel.Visible
		if over then
			drawResults()
		end
	end
	RunPhase.Changed(player, onPhase)
	onPhase()
	-- Everyone's last numbers may land a moment after the phase does.
	task.spawn(function()
		while true do
			task.wait(0.5)
			if results.Visible then
				drawResults()
			end
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, typing: boolean)
		if input.KeyCode == KEY and not typing and not UserInputService:GetFocusedTextBox() then
			toggle()
		end
	end)

	-- Last, and on its own: the server makes this folder after everything else.
	task.spawn(function()
		boards = ReplicatedStorage:WaitForChild("Leaderboards")
		for _, board in ipairs(StatsConfig.Boards) do
			read(board)
		end
	end)
end

return StatsController
