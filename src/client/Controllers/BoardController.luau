--!strict
--[[
	BoardController — the three boards on the lobby island, the emblems on their
	roofs, the best player of each leaderboard standing on a pedestal beside it, and
	the stand with the three who have spent the most Robux.

	StatsController hands over the lists and the profile; this only draws them.
	Everything here exists on this client alone. The island streams in and out, so
	it is all kept here and put back on whenever its board turns up.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local DifficultyConfig = require(Config.DifficultyConfig)
local LobbyConfig = require(Config.LobbyConfig)
local SkinConfig = require(Config.SkinConfig)
local StatsConfig = require(Config.StatsConfig)
local UIModules = ReplicatedStorage:WaitForChild("Modules"):WaitForChild("UI")
local Create = require(UIModules.Create)
local Theme = require(UIModules.Theme)

local PetController = require(script.Parent.PetController)
local StoreKit = require(script.Parent.StoreKit)

local player = Players.LocalPlayer

local BoardController = {}

local CENTRE, RIGHT = Enum.TextXAlignment.Center, Enum.TextXAlignment.Right
local WHITE = Color3.new(1, 1, 1)
local MEDALS = { Color3.fromRGB(255, 200, 66), Color3.fromRGB(196, 208, 230), Color3.fromRGB(226, 142, 84) }
local SIDE = 900 -- pixels across a board
local EDGE = 44
local SHOWN_WITHIN = 400 -- studs from the camera
local WAVES_WITHIN = 45
local IDLE, WAVE_HAND, CHEER = "rbxassetid://507766388", "rbxassetid://507770239", "rbxassetid://507770677"

local DONOR_TITLES = { "TOP DONATOR", "2ND DONATOR", "3RD DONATOR" }
--[[ Until someone has given something, a figure in a flashy outfit keeps the place. Its sign
     has no name and no amount on it, so nobody takes it for a player who paid. ]]
local OPEN_TITLES = { "TOP SPOT", "2ND SPOT", "3RD SPOT" }
local stand = SkinConfig.Pick(#LobbyConfig.Donors) -- a different three for everyone

type Look = { Color: Color3, Deep: Color3, Line: string }
local LOOKS: { [string]: Look } = {
	Kills = { Color = Color3.fromRGB(255, 92, 92), Deep = Color3.fromRGB(96, 22, 38), Line = "Monsters put down, all time" },
	You = { Color = Color3.fromRGB(74, 222, 200), Deep = Color3.fromRGB(12, 78, 82), Line = "Your record so far" },
}
for _, id in ipairs(DifficultyConfig.Order) do
	local color = DifficultyConfig.Get(id).Color
	LOOKS[id] = { Color = color, Deep = color:Lerp(Color3.fromRGB(14, 8, 20), 0.68), Line = "" }
end
local TILES = {
	BestWave = Color3.fromRGB(158, 116, 255), EnemiesKilled = Color3.fromRGB(255, 92, 92), BossesDefeated = Color3.fromRGB(255, 176, 58),
	BestRunKills = Color3.fromRGB(255, 120, 190), Revives = Color3.fromRGB(96, 224, 128), RunsPlayed = Color3.fromRGB(88, 180, 255),
}

type Entry = { Id: number, Name: string, Score: number }
type Screen = { Gui: SurfaceGui, Canvas: Frame, Shine: UIGradient, Back: UIGradient, Drawn: string }
type Champion = { Id: number, Spot: Vector3, Model: Model?, Plate: BillboardGui, Hail: { AnimationTrack }, HailAt: number }

local screens: { [string]: Screen } = {} -- by a board's Group, or its Id
local wave = StatsConfig.MainWave -- the difficulty whose waves are showing
local latest: { [string]: any }, latestProfile: any = {}, nil
local champions: { [string]: Champion } = {}

local emblems: { [string]: Model } = {}
local props: Folder

local text = StoreKit.Text

local function face(id: number, parent: Instance, across: number, position: UDim2, color: Color3): ImageLabel
	return Create.new("ImageLabel", {
		Name = "Face", Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", id),
		AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(across, across), Position = position,
		BackgroundColor3 = color:Lerp(Color3.fromRGB(18, 16, 28), 0.55), BorderSizePixel = 0, Parent = parent,
	}, { Create.Corner(UDim.new(1, 0)), Create.Stroke(color, 6) }) :: ImageLabel
end

local function plate(parent: Instance, x: number, y: number, wide: number, tall: number, color: Color3, clear: number): Frame
	return Create.new("Frame", {
		Name = "Plate", Size = UDim2.fromOffset(wide, tall), Position = UDim2.fromOffset(x, y), BackgroundColor3 = color,
		BackgroundTransparency = clear, BorderSizePixel = 0, Parent = parent,
	}, { Create.Corner(UDim.new(0, 18)) }) :: Frame
end

local function score(board: StatsConfig.Board, value: number): string
	return if board.Difficulty then "WAVE " .. StoreKit.Comma(value) else StoreKit.Comma(value)
end

--[[ One of the best three: the first in the middle and taller than the others. ]]
local function podium(parent: Instance, board: StatsConfig.Board, place: number, entry: Entry?)
	local first = place == 1
	local wide, tall = if first then 284 else 246, if first then 326 else 276
	local x = if first then (SIDE - wide) / 2 elseif place == 2 then EDGE + 4 else SIDE - EDGE - 4 - wide
	local color = MEDALS[place]
	local card = plate(parent, x, 478 - tall, wide, tall, WHITE, 0)
	local base = Color3.fromRGB(26, 22, 40)
	Create.new("UIGradient", {
		Color = ColorSequence.new(color:Lerp(base, if first then 0.42 else 0.6), base), Rotation = 90, Parent = card,
	})
	Create.Stroke(color, if entry and entry.Id == player.UserId then 7 else 4).Parent = card
	local across = if first then 150 else 122
	if entry then
		face(entry.Id, card, across, UDim2.new(0.5, 0, 0, 24), color)
	else
		Create.new("Frame", {
			Name = "Empty", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(across, across), Position = UDim2.new(0.5, 0, 0, 24),
			BackgroundColor3 = base, BorderSizePixel = 0, Parent = card,
		}, { Create.Corner(UDim.new(1, 0)), Create.Stroke(color:Lerp(base, 0.5), 5) })
		text("?", card, UDim2.new(1, 0, 0, across), UDim2.fromOffset(0, 24), 64,
			{ TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = color:Lerp(base, 0.4) })
	end
	local badge = Create.new("Frame", {
		Name = "Badge", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(58, 58), Position = UDim2.new(0.5, 0, 0, 24 + across),
		BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = 3, Parent = card,
	}, { Create.Corner(UDim.new(1, 0)), Create.Stroke(base, 5) })
	text(tostring(place), badge, UDim2.fromScale(1, 1), UDim2.new(), 34,
		{ TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = base, ZIndex = 4 })
	text(if entry then entry.Name else "Open spot", card, UDim2.new(1, -20, 0, 34), UDim2.new(0, 10, 0, across + 58), if first then 32 else 28,
		{ TextXAlignment = CENTRE, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = if entry then WHITE else Theme.Color.TextMuted })
	text(if entry then score(board, entry.Score) else "Take it", card, UDim2.new(1, -20, 0, 42), UDim2.new(0, 10, 0, across + 94), if first then 38 else 32,
		{ TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = color })
end

local function row(parent: Instance, y: number, tall: number, place: number, entry: Entry?, look: Look)
	local mine = entry ~= nil and entry.Id == player.UserId
	local line = plate(parent, EDGE + 4, y, SIDE - 2 * EDGE - 8, tall, if mine then look.Color else Color3.fromRGB(38, 33, 56),
		if mine then 0.35 elseif entry then 0.25 else 0.65)
	local color = if entry then WHITE else Color3.fromRGB(92, 88, 116)
	text(tostring(place), line, UDim2.new(0, 60, 1, 0), UDim2.fromOffset(8, 0), 28,
		{ TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = if entry then look.Color:Lerp(WHITE, 0.35) else color })
	if entry then
		text(entry.Name, line, UDim2.new(1, -330, 1, 0), UDim2.fromOffset(84, 0), 27, { TextTruncate = Enum.TextTruncate.AtEnd })
		text(StoreKit.Comma(entry.Score), line, UDim2.new(0, 230, 1, 0), UDim2.new(1, -250, 0, 0), 29, { TextXAlignment = RIGHT, Font = Theme.Font.Display })
	else
		text("Open spot", line, UDim2.new(1, -100, 1, 0), UDim2.fromOffset(84, 0), 25, { TextColor3 = color })
	end
end

--[[ Which difficulty this is, among the others. ]]
local function tabs(canvas: Instance)
	for i, id in ipairs(DifficultyConfig.Order) do
		local level, on = DifficultyConfig.Get(id), id == wave
		local tab = plate(canvas, EDGE + 4 + (i - 1) * 203, 98, 195, 42, if on then level.Color else Color3.fromRGB(30, 26, 44), if on then 0 else 0.2)
		text(string.upper(level.Name), tab, UDim2.fromScale(1, 1), UDim2.new(), 24,
			{ TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = if on then Color3.fromRGB(22, 18, 34) else level.Color:Lerp(Color3.fromRGB(30, 26, 44), 0.25) })
	end
end

local function drawBoard(canvas: Instance, board: StatsConfig.Board, list: { Entry }, best: number)
	local look = LOOKS[board.Id] or LOOKS.You
	if board.Group then
		tabs(canvas)
	end
	local mine: number? = nil
	for place, entry in ipairs(list) do
		if entry.Id == player.UserId then
			mine = place
		end
	end
	for place = 1, 3 do
		podium(canvas, board, place, list[place])
	end
	for place = 4, StatsConfig.Shown do
		row(canvas, 496 + (place - 4) * 43, 38, place, list[place], look)
	end
	-- Where you are yourself, whatever the rest says.
	local foot = plate(canvas, EDGE + 4, 804, SIDE - 2 * EDGE - 8, 58, look.Color, 0.1)
	text(if mine then string.format("YOU ARE NUMBER %d", mine) else string.format("NOT IN THE TOP %d YET", StatsConfig.Listed),
		foot, UDim2.new(1, -300, 1, 0), UDim2.fromOffset(24, 0), 28, { Font = Theme.Font.Display, TextColor3 = Color3.fromRGB(22, 18, 34) })
	text(score(board, best), foot, UDim2.new(0, 260, 1, 0), UDim2.new(1, -284, 0, 0), 32,
		{ TextXAlignment = RIGHT, Font = Theme.Font.Display, TextColor3 = Color3.fromRGB(22, 18, 34) })
end

local function drawOwn(canvas: Instance, stats: any)
	face(player.UserId, canvas, 172, UDim2.fromOffset(170, 166), LOOKS.You.Color)
	text(player.DisplayName, canvas, UDim2.fromOffset(540, 62), UDim2.fromOffset(296, 186), 52,
		{ Font = Theme.Font.Display, TextTruncate = Enum.TextTruncate.AtEnd })
	text(string.format("%s runs behind you", StoreKit.Comma(stats.RunsPlayed or 0)), canvas, UDim2.fromOffset(540, 36), UDim2.fromOffset(296, 252), 28,
		{ TextColor3 = LOOKS.You.Color:Lerp(WHITE, 0.4) })
	for i, entry in ipairs(StatsConfig.Page) do
		local color = TILES[entry.Stat] or LOOKS.You.Color
		local tile = plate(canvas, EDGE + 4 + (i - 1) % 2 * 408, 370 + (i - 1) // 2 * 164, 396, 150, WHITE, 0)
		Create.new("UIGradient", {
			Color = ColorSequence.new(color:Lerp(Color3.fromRGB(26, 22, 40), 0.62), Color3.fromRGB(26, 22, 40)), Rotation = 35, Parent = tile,
		})
		Create.Stroke(color:Lerp(Color3.fromRGB(26, 22, 40), 0.35), 3).Parent = tile
		text(StoreKit.Comma(stats[entry.Stat] or 0), tile, UDim2.new(1, -44, 0, 66), UDim2.fromOffset(24, 18), 60, { Font = Theme.Font.Display })
		text(entry.Name, tile, UDim2.new(1, -44, 0, 32), UDim2.fromOffset(24, 96), 26, { TextColor3 = color:Lerp(WHITE, 0.35) })
	end
end

--[[ Name, title and score in the air over a spot. ]]
local function sign(name: string, spot: Vector3, up: number, color: Color3, scoreColor: Color3): BillboardGui
	local anchor = Create.new("Part", {
		Name = name .. "Spot", Size = Vector3.one, Position = spot, Transparency = 1, Anchored = true,
		CanCollide = false, CanQuery = false, CanTouch = false, Parent = props,
	})
	local gui = Create.new("BillboardGui", {
		Name = "Plate", Size = UDim2.fromScale(7.6, 2.3), StudsOffsetWorldSpace = Vector3.new(0, up, 0), LightInfluence = 0,
		MaxDistance = 110, Adornee = anchor, Parent = anchor,
	}) :: BillboardGui
	for _, line in ipairs({ { "Title", 0, 0.3, color }, { "Who", 0.29, 0.42, WHITE }, { "Score", 0.7, 0.3, scoreColor } } :: { { any } }) do
		text("", gui, UDim2.fromScale(1, line[3]), UDim2.fromScale(0, line[2]), 20, {
			Name = line[1], TextScaled = true, TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = line[4],
			TextStrokeTransparency = 0.35,
		})
	end
	return gui
end

type Place = { Spot: Vector3, Top: number, Faces: Vector3, Title: string, Color: Color3, ScoreColor: Color3 }

--[[ Someone from a leaderboard, as they really look, standing at a place of their own. With
     nobody to stand there, only the sign. ]]
local function crown(name: string, at: Place, entry: Entry?, scored: string)
	local champion = champions[name]
	if not champion then
		champion = { Id = 0, Spot = at.Spot, Plate = sign(name, at.Spot, at.Top + 4.5, at.Color, at.ScoreColor), Hail = {}, HailAt = 0 }
		champions[name] = champion
	end
	local words = champion.Plate :: any
	words.Title.Text, words.Score.Text = at.Title, scored
	words.Who.Text = if entry then entry.Name else "Open spot"
	if not entry then
		champion.Id, champion.Hail = 0, {}
		if champion.Model then
			champion.Model:Destroy()
			champion.Model = nil
			champion.Plate.StudsOffsetWorldSpace = Vector3.new(0, at.Top + 4.5, 0)
		end
		return
	elseif champion.Id == entry.Id then
		return
	end
	local spot = at.Spot
	champion.Id = entry.Id
	task.spawn(function()
		local ok, made = pcall(function()
			return if entry.Id < 0 then SkinConfig.Make(-entry.Id) else Players:CreateHumanoidModelFromUserIdAsync(entry.Id)
		end)
		if champion.Id ~= entry.Id then
			return -- beaten while their body was on its way
		end
		if champion.Model then
			champion.Model:Destroy()
			champion.Model = nil
		end
		champion.Hail = {}
		if not ok then
			champion.Id = 0 -- tried again with the next list
			return
		end
		local model = made :: Model
		model.Name = "Champion" .. name
		model:ScaleTo(1.25)
		for _, item in ipairs(model:GetDescendants()) do
			if item:IsA("LuaSourceContainer") then
				item:Destroy()
			elseif item:IsA("BasePart") then
				item.CanCollide, item.CanQuery, item.CanTouch = false, false, false
			end
		end
		local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		root.Anchored = true
		local middle = spot + Vector3.new(0, at.Top + humanoid.HipHeight + root.Size.Y / 2, 0)
		model:PivotTo(CFrame.lookAt(middle, Vector3.new(at.Faces.X, middle.Y, at.Faces.Z)))
		champion.Model = model
		model.Parent = props

		local animator = (humanoid:FindFirstChildOfClass("Animator") or Create.new("Animator", { Parent = humanoid })) :: Animator
		local function track(id: string, priority: Enum.AnimationPriority): AnimationTrack
			local animation = Instance.new("Animation")
			animation.AnimationId = id
			local loaded = animator:LoadAnimation(animation)
			loaded.Priority = priority
			return loaded
		end
		local idle = track(IDLE, Enum.AnimationPriority.Idle)
		idle.Looped = true
		idle:Play()
		champion.Hail = { track(WAVE_HAND, Enum.AnimationPriority.Action), track(CHEER, Enum.AnimationPriority.Action) }
		for _, hail in ipairs(champion.Hail) do
			hail.Looped = false
		end

		-- Clear of their hair and hats, however tall they are.
		local head = model:FindFirstChild("Head") :: BasePart?
		-- The parts of the body are only where they belong a moment after it is in the world, and
		-- all of this is out of it until the camera is near.
		repeat
			task.wait(1)
		until champion.Model ~= model or model:IsDescendantOf(Workspace)
		task.wait(1)
		if head and champion.Model == model then
			local top = head.Position.Y + 1.7
			for _, worn in ipairs(model:GetChildren()) do
				local handle = worn:IsA("Accessory") and worn.AccessoryType == Enum.AccessoryType.Hat and worn:FindFirstChild("Handle")
				if handle then
					top = math.max(top, handle.Position.Y + handle.Size.Y / 2)
				end
			end
			champion.Plate.StudsOffsetWorldSpace = Vector3.new(0, top - spot.Y + 1.5, 0)
		end
	end)
end

local function backing(look: Look): ColorSequence
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, look.Deep), ColorSequenceKeypoint.new(0.45, look.Deep:Lerp(Color3.fromRGB(16, 14, 26), 0.72)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(16, 14, 26)),
	})
end

--[[ Everything on the boards. Only what has changed is drawn again. ]]
function BoardController.Draw(lists: { [string]: { Entry } }, profile: any)
	latest, latestProfile = lists, profile
	local stats = profile and profile.Stats or {}
	local function fresh(name: string, facts: string): Frame?
		local screen = screens[name]
		if not screen or screen.Drawn == facts then
			return nil
		end
		screen.Drawn = facts
		screen.Canvas:ClearAllChildren()
		return screen.Canvas
	end
	for _, board in ipairs(StatsConfig.Boards) do
		local list = lists[board.Id] or {}
		if board.Stand then
			for place, step in ipairs(LobbyConfig.Donors) do
				local entry = list[place]
				local along = LobbyConfig.DonorStand * CFrame.new(step.X, 0, step.Z)
				crown(board.Id .. place, {
					Spot = along.Position, Top = step.Y, Faces = (along * CFrame.new(0, 0, -10)).Position,
					Title = if entry then DONOR_TITLES[place] else OPEN_TITLES[place],
					Color = MEDALS[place], ScoreColor = StoreKit.Jade:Lerp(WHITE, 0.25),
				}, entry or { Id = -stand[place], Name = "Donate Now", Score = 0 },
					if entry then StoreKit.Robux .. " " .. StoreKit.Comma(entry.Score) else "to take this spot")
			end
			continue
		end
		-- Each of these has its champion beside it. Of the difficulties, only the one that counts.
		local place = board.Group or board.Id
		if not board.Group or board.Id == StatsConfig.MainWave then
			local look, first = LOOKS[board.Id] or LOOKS.You, list[1]
			crown(place, {
				Spot = LobbyConfig.Champions[place], Top = LobbyConfig.PedestalTop, Faces = LobbyConfig.ChampionsFace,
				Title = if board.Difficulty then string.upper(DifficultyConfig.Get(board.Difficulty).Name) .. " CHAMPION" else "TOP HUNTER",
				Color = MEDALS[1], ScoreColor = look.Color:Lerp(WHITE, 0.35),
			}, first, if first then score(board, first.Score) .. (if board.Id == "Kills" then " KILLS" else "") else "")
		end
		if board.Group and board.Id ~= wave then
			continue
		end
		local best = StatsConfig.Score(board, stats)
		local facts = { board.Id, tostring(best) }
		for _, entry in ipairs(list) do
			table.insert(facts, entry.Id .. entry.Name .. entry.Score)
		end
		local canvas = fresh(place, table.concat(facts, "|"))
		if canvas then
			screens[place].Back.Color = backing(LOOKS[board.Id] or LOOKS.You)
			drawBoard(canvas, board, list, best)
		end
	end
	local own = {}
	for _, entry in ipairs(StatsConfig.Page) do
		table.insert(own, tostring(stats[entry.Stat] or 0))
	end
	local canvas = fresh("You", "own" .. table.concat(own, "|"))
	if canvas then
		drawOwn(canvas, stats)
	end
end

--[[ E on the board: the next difficulty round. ]]
local function buildPicker()
	local holder = Create.new("Part", {
		Name = "Picker", Size = Vector3.one, Transparency = 1, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
		Position = LobbyConfig.WavePicker, Parent = props,
	})
	local prompt = Create.new("ProximityPrompt", {
		ObjectText = "Highest wave", ActionText = "Next difficulty", KeyboardKeyCode = Enum.KeyCode.E, MaxActivationDistance = 15,
		RequiresLineOfSight = false, Parent = holder,
	}) :: ProximityPrompt
	prompt.Triggered:Connect(function()
		local order = DifficultyConfig.Order
		wave = order[(table.find(order, wave) or 1) % #order + 1]
		StoreKit.Sound("Pick", 1.5)
		BoardController.Draw(latest, latestProfile)
	end)
end

local function buildScreen(name: string, title: string, holder: Instance)
	local look = LOOKS[if name == "Wave" then wave else name] or LOOKS.You
	local gui = Create.new("SurfaceGui", {
		Name = name, Face = Enum.NormalId.Front, CanvasSize = Vector2.new(SIDE, SIDE), ResetOnSpawn = false,
		SizingMode = Enum.SurfaceGuiSizingMode.FixedSize, LightInfluence = 0, MaxDistance = 220, Parent = holder,
	}) :: SurfaceGui
	local back = Create.new("Frame", { Name = "Back", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = gui }) :: Frame
	local behind = Create.new("UIGradient", { Rotation = 90, Color = backing(look), Parent = back }) :: UIGradient
	local heading = text(title, back, UDim2.new(1, 0, 0, 66), UDim2.fromOffset(0, 32), 60,
		{ TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = WHITE })
	local shine = Create.new("UIGradient", {
		Rotation = 18, Offset = Vector2.new(-1, 0), Parent = heading,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, MEDALS[1]), ColorSequenceKeypoint.new(0.42, MEDALS[1]), ColorSequenceKeypoint.new(0.5, WHITE),
			ColorSequenceKeypoint.new(0.58, MEDALS[1]), ColorSequenceKeypoint.new(1, MEDALS[1]),
		}),
	}) :: UIGradient
	text(look.Line, back, UDim2.new(1, 0, 0, 32), UDim2.fromOffset(0, 98), 26, { TextXAlignment = CENTRE, TextColor3 = look.Color:Lerp(WHITE, 0.45) })
	local canvas = Create.new("Frame", { Name = "Canvas", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = back }) :: Frame
	screens[name] = { Gui = gui, Canvas = canvas, Shine = shine, Back = behind, Drawn = "" }
end

local function buildPedestal(name: string, spot: Vector3)
	local model = PetController.Copy("Pedestal", 1)
	if not model then
		return
	end
	model:PivotTo(CFrame.lookAt(spot, Vector3.new(LobbyConfig.ChampionsFace.X, spot.Y, LobbyConfig.ChampionsFace.Z)))
	local body = model:FindFirstChild("Body") :: BasePart?
	if body then
		body.CanCollide = true
	end
	local root = model.PrimaryPart :: BasePart
	local color = (LOOKS[if name == "Wave" then StatsConfig.MainWave else name] or LOOKS.You).Color
	Create.new("PointLight", {
		Color = color:Lerp(Color3.fromRGB(255, 226, 170), 0.6), Brightness = 0.2, Range = 13, Shadows = false,
		Parent = Create.new("Attachment", { Position = Vector3.new(0, 7, -5), Parent = root }),
	})
	Create.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(MEDALS[1], color), LightEmission = 0.4,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.32), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(2, 3.4), Rate = 7, Speed = NumberRange.new(0.8, 1.6), SpreadAngle = Vector2.new(25, 25), RotSpeed = NumberRange.new(-60, 60),
		Shape = Enum.ParticleEmitterShape.Disc, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Parent = Create.new("Part", {
			Name = "Dust", Size = Vector3.new(6, 0.2, 6), CFrame = CFrame.new(spot + Vector3.new(0, 3.2, 0)), Transparency = 1, Anchored = true,
			CanCollide = false, CanQuery = false, CanTouch = false, Parent = model,
		}),
	})
	model.Parent = props
end

local function buildDonorStand()
	local model = PetController.Copy("DonorStand", 1)
	if not model then
		return
	end
	model:PivotTo(LobbyConfig.DonorStand)
	-- What you bump into: the steps, and the hanging behind them.
	for _, solid in ipairs({ { 0, 6.2 }, { 6.5, 6.2 }, { -6.5, 6.2 } }) do
		local step = LobbyConfig.Donors[if solid[1] == 0 then 1 elseif solid[1] > 0 then 2 else 3]
		Create.new("Part", {
			Name = "Solid", Size = Vector3.new(solid[2], step.Y, 6), CFrame = LobbyConfig.DonorStand * CFrame.new(solid[1], step.Y / 2, 0),
			Transparency = 1, Anchored = true, CanQuery = false, CanTouch = false, Parent = model,
		})
	end
	Create.new("Part", {
		Name = "Solid", Size = Vector3.new(21.5, 20, 1.2), CFrame = LobbyConfig.DonorStand * CFrame.new(0, 10, 3.5),
		Transparency = 1, Anchored = true, CanQuery = false, CanTouch = false, Parent = model,
	})
	local board = Create.new("Part", {
		Name = "Sign", Size = Vector3.new(14.6, 2.9, 0.1), CFrame = LobbyConfig.DonorStand * CFrame.new(0, 19.2, 2.22),
		Transparency = 1, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Parent = model,
	}) :: BasePart
	local gui = Create.new("SurfaceGui", {
		Name = "Words", Face = Enum.NormalId.Front, CanvasSize = Vector2.new(730, 145), SizingMode = Enum.SurfaceGuiSizingMode.FixedSize,
		LightInfluence = 0, MaxDistance = 220, Parent = board,
	})
	text("TOP DONATORS", gui, UDim2.new(1, 0, 0, 84), UDim2.fromOffset(0, 10), 78, { TextXAlignment = CENTRE, Font = Theme.Font.Display, TextColor3 = MEDALS[1] })
	text("Thank you for keeping the castle standing", gui, UDim2.new(1, 0, 0, 36), UDim2.fromOffset(0, 95), 27,
		{ TextXAlignment = CENTRE, TextColor3 = StoreKit.Jade:Lerp(WHITE, 0.5) })
	model.Parent = props
end

local function crest(name: string, board: Instance, at: BasePart)
	local roof = board:FindFirstChild("Roof") :: BasePart?
	if emblems[name] or not roof then
		return
	end
	local model = PetController.Copy("Board" .. name, 1.2)
	if model then
		local top = roof.Position + Vector3.new(0, roof.Size.Y / 2 - 0.35, 0)
		model:PivotTo(CFrame.new(top) * at.CFrame.Rotation)
		model.Parent = props
		emblems[name] = model
	end
end

local started = false

function BoardController.Start()
	if started then
		return
	end
	started = true
	props = Create.new("Folder", { Name = "LobbyBoardProps" }) :: Folder
	local holder = Create.new("Folder", { Name = "LobbyBoards", Parent = player:WaitForChild("PlayerGui") })
	buildScreen("You", "YOU", holder)
	for _, board in ipairs(StatsConfig.Boards) do
		local name = board.Group or board.Id
		if not board.Stand and not screens[name] then
			buildScreen(name, board.Title, holder)
		end
	end

	task.spawn(function()
		ReplicatedStorage:WaitForChild("PetModels")
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		for name, spot in pairs(LobbyConfig.Champions) do
			buildPedestal(name, spot)
		end
		buildDonorStand()
		buildPicker()
		local shineAt = 0
		while true do
			local camera = Workspace.CurrentCamera
			local eye = if camera then camera.CFrame.Position else Vector3.zero
			local near = (eye - LobbyConfig.Champions.Wave).Magnitude < SHOWN_WITHIN
			props.Parent = if near then Workspace else nil
			local island = if near then Workspace:FindFirstChild("LobbyIsland") else nil
			local boards = island and island:FindFirstChild("Boards")
			for name, screen in pairs(screens) do
				local model = boards and boards:FindFirstChild(name)
				local at = model and model:FindFirstChild("Face")
				if screen.Gui.Adornee ~= at then
					screen.Gui.Adornee = at :: BasePart?
				end
				if model and at then
					crest(name, model, at :: BasePart)
				end
			end
			if near then
				local now = os.clock()
				if now >= shineAt then
					shineAt = now + 6
					for _, screen in pairs(screens) do
						screen.Shine.Offset = Vector2.new(-1, 0)
						TweenService:Create(screen.Shine, TweenInfo.new(1.6, Enum.EasingStyle.Sine), { Offset = Vector2.new(1, 0) }):Play()
					end
				end
				for _, champion in pairs(champions) do
					if #champion.Hail > 0 and now >= champion.HailAt and (eye - champion.Spot).Magnitude < WAVES_WITHIN then
						champion.HailAt = now + math.random(9, 16)
						champion.Hail[math.random(#champion.Hail)]:Play(0.25)
					end
				end
			end
			task.wait(1)
		end
	end)
end

return BoardController
