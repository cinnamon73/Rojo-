--!strict
--[[
	StatsController — the results when a run ends, your stats and the global
	leaderboards on L, and the board in the plaza.

	Everything here is drawn from what the server says: attributes on each Player
	(see StatsService), the profile, and ReplicatedStorage.Leaderboards.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local UIModules = Modules:WaitForChild("UI")

local Create = require(UIModules.Create)
local Theme = require(UIModules.Theme)
local StatsConfig = require(ReplicatedStorage:WaitForChild("Config").StatsConfig)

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
local runState: Instance
local boards: Instance
local panel: Frame
local page: Frame
local results: Frame
local lists: { [string]: { Entry } } = {}
local canvas: Frame? = nil -- the plaza board's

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

--[[ One leaderboard: its best few, then where you are if that is further down. ]]
local function drawBoard(parent: Instance, board: StatsConfig.Board)
	text(board.Title, parent, UDim2.new(1, 0, 0, 28), UDim2.new(), 18,
		{ TextXAlignment = LEFT, Font = Theme.Font.Display, TextColor3 = GOLD })
	local list = lists[board.Id] or {}
	local mine: number? = nil
	for place, entry in ipairs(list) do
		if entry.Id == player.UserId then
			mine = place
		end
		if place <= StatsConfig.Shown then
			placeRow(parent, 34 + (place - 1) * ROW, place, entry)
		end
	end
	local below = 34 + StatsConfig.Shown * ROW + 8
	if #list == 0 then
		text("Nobody yet. Be the first.", parent, UDim2.new(1, 0, 0, 24), UDim2.fromOffset(0, 38), 15,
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

local function drawPage()
	clear(page)
	local own = column(page, 28, 78, 270)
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
	for i, board in ipairs(StatsConfig.Boards) do
		drawBoard(column(page, 326 + (i - 1) * 328, 78, 304), board)
	end
end

local function drawPlaza()
	if not canvas then
		return
	end
	clear(canvas)
	text("CASTLE DEFENDERS", canvas, UDim2.new(1, 0, 0, 44), UDim2.fromOffset(0, 12), 34,
		{ TextXAlignment = CENTRE, Font = Theme.Font.Display })
	for i, board in ipairs(StatsConfig.Boards) do
		drawBoard(column(canvas, 26 + (i - 1) * 312, 64, 286), board)
	end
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
	text(if best then "NEW HIGHEST WAVE" else "", results, UDim2.new(1, 0, 0, 30), UDim2.new(), 24,
		{ TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = GOLD })
	for i, heading in ipairs({ "KILLS", "KINGS", "PICK UPS" }) do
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
		drawPlaza()
		if panel.Visible then
			drawPage()
		end
	end
	value:GetPropertyChangedSignal("Value"):Connect(update)
	update()
end

local function buildPlaza()
	local size, foot = StatsConfig.BoardSize, StatsConfig.BoardFoot
	local facing = Vector3.new(StatsConfig.BoardLooksAt.X, foot.Y, StatsConfig.BoardLooksAt.Z)
	local base = CFrame.lookAt(foot, facing)
	local model = Instance.new("Model")
	model.Name = "LeaderboardStand"
	local function part(name: string, partSize: Vector3, at: Vector3, color: Color3, material: Enum.Material): Part
		local made = Instance.new("Part")
		made.Name = name
		made.Size = partSize
		made.CFrame = base * CFrame.new(at)
		made.Color = color
		made.Material = material
		made.Anchored = true
		-- Scenery: nobody gets stuck on it and it stops no shots.
		made.CanCollide = false
		made.CanQuery = false
		made.CanTouch = false
		made.Parent = model
		return made
	end
	local wood = Color3.fromRGB(104, 66, 42)
	local middle = 1.6 + size.Y / 2
	local face = part("Face", size, Vector3.new(0, middle, 0), Theme.Color.Backdrop, Enum.Material.SmoothPlastic)
	for _, side in ipairs({ -1, 1 }) do
		part("Post", Vector3.new(0.8, size.Y + 2.4, 0.9), Vector3.new(side * (size.X / 2 + 0.3), (size.Y + 2.4) / 2, 0), wood, Enum.Material.Wood)
	end
	part("Beam", Vector3.new(size.X + 2, 0.7, 1.1), Vector3.new(0, size.Y + 2, 0), wood, Enum.Material.Wood)

	local surface = Create.new("SurfaceGui", {
		Name = "Board", Face = Enum.NormalId.Front, CanvasSize = Vector2.new(650, 400),
		SizingMode = Enum.SurfaceGuiSizingMode.FixedSize, LightInfluence = 0, Parent = face,
	})
	-- As tall as ten places and a line under them, whatever shape the board is.
	canvas = Create.new("Frame", {
		Name = "Canvas", Size = UDim2.fromOffset(650, 450), BackgroundTransparency = 1, Parent = surface,
	}, { Create.new("UIScale", { Scale = 400 / 450 }) }) :: Frame
	;(canvas :: Frame).Position = UDim2.fromOffset((650 - 650 * 400 / 450) / 2, 0)
	model.Parent = Workspace
end

local function build()
	local gui = Create.new("ScreenGui", {
		Name = "Stats", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 5,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}) :: ScreenGui
	local fit = Create.new("UIScale", { Name = "Fit" }) :: UIScale
	panel = Create.new("Frame", {
		Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(986, 488), BackgroundColor3 = Theme.Color.Backdrop, BackgroundTransparency = 0.08,
		BorderSizePixel = 0, Visible = false, Parent = gui,
	}, { Create.Corner(Theme.Radius.Medium), Create.Stroke(Theme.Color.Divider, 2), fit }) :: Frame
	text("STATS AND LEADERBOARDS", panel, UDim2.new(1, -56, 0, 36), UDim2.fromOffset(28, 22), 28,
		{ TextXAlignment = LEFT, Font = Theme.Font.Display })
	text("L to close", panel, UDim2.fromOffset(120, 36), UDim2.new(1, -148, 0, 22), 15,
		{ TextXAlignment = RIGHT, TextColor3 = Theme.Color.TextMuted })
	page = Create.new("Frame", { Name = "Page", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = panel }) :: Frame

	local resultsFit = Create.new("UIScale", { Name = "Fit" }) :: UIScale
	results = Create.new("Frame", {
		Name = "Results", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 40),
		Size = UDim2.fromOffset(620, 320), BackgroundTransparency = 1, Visible = false, Parent = gui,
	}, { resultsFit }) :: Frame

	local camera = Workspace.CurrentCamera :: Camera
	local function resize()
		local view = camera.ViewportSize
		fit.Scale = math.clamp(math.min(view.X / 1030, view.Y / 530), 0.35, 1.3)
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
	results.Visible = not panel.Visible and runState:GetAttribute("Phase") == "Ended"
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
	runState = ReplicatedStorage:WaitForChild("RunState")
	build()
	buildPlaza()
	drawPlaza()

	client.ProfileChanged:Connect(function()
		if panel.Visible then
			drawPage()
		end
	end)
	local function onPhase()
		local over = runState:GetAttribute("Phase") == "Ended"
		results.Visible = over and not panel.Visible
		if over then
			drawResults()
		end
	end
	runState:GetAttributeChangedSignal("Phase"):Connect(onPhase)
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
