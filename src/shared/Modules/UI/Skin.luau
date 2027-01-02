--!strict
--[[
	Skin — a class's own fight screen: its badge, its health and experience, the gauge of what
	only it has, its crosshair, and the trim of the castle bar and the map.

	The pieces are pictures of 3D models (tools/hud), all on one sheet for each class. A bar is
	the same picture twice, empty and full, with the full one uncovered from the left. Until a
	class's sheet is uploaded and has loaded, RunHudController keeps its plain screen (Worn).

	Everything is placed in the units of HudConfig; one UIScale makes them the right size.
]]

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Config")
local AssetConfig = require(Config.AssetConfig)
local HudAtlas = require(Config.HudAtlas)
local HudConfig = require(Config.HudConfig)
local Create = require(script.Parent.Create)
local Theme = require(script.Parent.Theme)
local Worn = require(script.Parent.Worn)

local Skin = {}

local LOOK = Theme.Worn
local CENTRE = Vector2.new(0.5, 0.5)
local WHITE = Color3.new(1, 1, 1)
local BADGE = Vector2.new(85, 95) -- its middle
local RING = Vector2.new(640, 300) -- the middle of the ring round the map
local RIM = 83 -- and how far it is from there to its inner edge
local CASTLE = { 24, 246 } -- where the castle's bar begins and ends
local BOTTOM = 175 -- the lowest unit anything is on
local UNDER = 27 -- pixels below that to the edge of the screen

-- What the fight screen knows, for Step.
export type State = {
	Health: number, -- 0 to 1, like the rest
	Level: number,
	Charge: number, -- of F
	Left: number, -- of F while it runs, otherwise 0
	Key: string,
	Name: string, -- of F, and the wait if there is one
	Big: string, -- the number of this class's own, and the words after it
	Small: string,
	Good: boolean,
	Share: number, -- how full its gauge is
	Count: number, -- how many of whatever it collects
	Lit: { [string]: boolean }, -- the elements a Warlock has books of
}
export type Skin = {
	Step: (self: any, state: State, dt: number) -> (),
	Resize: (self: any, scale: number, seconds: number) -> (),
	Castle: (self: any, share: number, color: Color3) -> (),
	Aim: (self: any, spread: number, marked: boolean, aiming: boolean) -> (),
	Destroy: (self: any) -> (),
}

local resting = 0 -- how big the corner is now, when nothing has tucked it in

--[[ How far up from the bottom the corner with your health reaches. Whatever stands on it asks. ]]
function Skin.Room(): number
	return if resting > 0 then UNDER + BOTTOM * resting + 8 else 104
end

--[[ The sheet of a class, or nil when there is none yet. ]]
function Skin.Image(class: any): string?
	return if HudConfig.Get(class) then AssetConfig.GetImage("Hud" .. class) else nil
end

local loaded: { [string]: boolean } = {}

--[[ Waits for a class's sheet. False if there is none or it will not load. ]]
function Skin.Load(class: any): boolean
	local image = Skin.Image(class)
	if not image then
		return false
	end
	if loaded[image] == nil then
		local good = false
		local label = Instance.new("ImageLabel")
		label.Image = image
		ContentProvider:PreloadAsync({ label }, function(_, status)
			good = status == Enum.AssetFetchStatus.Success
		end)
		label:Destroy()
		if not good then
			warn(`[Skin] the picture for the {class}'s screen did not load, so the plain one stays`)
			return false
		end
		loaded[image] = true
	end
	return true
end

--[[ One piece, `from` being the unit its parent's corner is on. ]]
local function picture(class: string, what: string, parent: Instance, from: Vector2, props: any?): ImageLabel
	local piece = HudAtlas[class][what]
	local merged: any = {
		Name = what, BackgroundTransparency = 1, Image = Skin.Image(class) or "", ScaleType = Enum.ScaleType.Stretch,
		ImageRectOffset = piece.At, ImageRectSize = piece.Size, Parent = parent,
		Position = UDim2.fromOffset(piece.Place.X - from.X, piece.Place.Y - from.Y), Size = UDim2.fromOffset(piece.Room.X, piece.Room.Y),
	}
	for key, value in pairs(props or {}) do
		merged[key] = value
	end
	return Create.new("ImageLabel", merged) :: ImageLabel
end

--[[ A piece uncovered from the left. Call what it returns with the unit to uncover it to. ]]
local function bar(class: string, what: string, parent: Instance, props: any?): (ImageLabel, (to: number) -> ())
	local piece = HudAtlas[class][what]
	local window = Create.new("Frame", {
		Name = (props and props.Name or what) .. "Window", BackgroundTransparency = 1, ClipsDescendants = true, BorderSizePixel = 0, ZIndex = props and props.ZIndex or 2,
		Position = UDim2.fromOffset(piece.Place.X, piece.Place.Y), Size = UDim2.fromOffset(0, piece.Room.Y), Parent = parent,
	})
	local label = picture(class, what, window, piece.Place, props)
	return label, function(to: number)
		window.Size = UDim2.fromOffset(math.clamp(to - piece.Place.X, 0, piece.Room.X), piece.Room.Y)
	end
end

--[[ Puts lettering in the class's style. ]]
local function letter(look: HudConfig.Look, label: TextLabel): UIGradient
	local face = Font.fromEnum(look.Font)
	if look.Bold then
		face.Weight = Enum.FontWeight.Bold
	end
	label.FontFace = face
	label.TextColor3 = WHITE
	label.TextStrokeTransparency = 0.2
	label.RichText = true
	return Create.new("UIGradient", { Name = "Letters", Rotation = 90, Color = ColorSequence.new(look.Top, look.Bottom), Parent = label }) :: UIGradient
end

local function digits(look: HudConfig.Look, message: string): string
	if not look.Digits then
		return message
	end
	return (string.gsub(message, "%d+", `<font face="{look.Digits.Name}">%0</font>`))
end

--[[ A picture uncovered clockwise from the top. Two halves, each with a hard edge that turns. ]]
local function dial(class: string, what: string, parent: Instance): (share: number) -> ()
	local piece = HudAtlas[class][what]
	local half = piece.Room.X / 2
	local edges = {}
	for i = 1, 2 do
		local right = i == 1
		local window = Create.new("Frame", {
			Name = what .. i, BackgroundTransparency = 1, ClipsDescendants = true, BorderSizePixel = 0, ZIndex = 4,
			Position = UDim2.fromOffset(if right then 0 else -half, -half), Size = UDim2.fromOffset(half, half * 2), Parent = parent,
		})
		edges[i] = Create.new("UIGradient", { Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.499, 0), NumberSequenceKeypoint.new(0.5, 1), NumberSequenceKeypoint.new(1, 1),
		}), Parent = picture(class, what, window, piece.Place, { Position = UDim2.fromOffset(if right then -half else 0, 0) }) })
	end
	return function(share: number)
		edges[1].Rotation = math.min(share * 360, 180)
		edges[2].Rotation = math.max(share * 360, 180)
	end
end

--[[
	The screen of a class whose sheet has loaded. `corner` is at the bottom left of the screen,
	`top` holds the wave's line and has the castle bar 42 below its corner, and `cross` is a
	frame of no size in the middle.
]]
function Skin.new(class: string, corner: Instance, corners: UDim2, top: Instance, wave: TextLabel, cross: Instance): Skin
	local look = HudConfig.Get(class) :: HudConfig.Look
	local atlas = HudAtlas[class]
	local made: { Instance } = {}

	local scale = Create.new("UIScale", { Name = "Fit", Scale = HudConfig.Scale }) :: UIScale
	local holder = Create.new("Frame", {
		Name = "Skin", AnchorPoint = Vector2.new(0, 1), Position = corners, Size = UDim2.fromOffset(780, BOTTOM + 10), BackgroundTransparency = 1, Parent = corner,
	}, { scale })
	table.insert(made, holder)
	local units = Create.new("Frame", { Name = "Units", Position = UDim2.fromOffset(20, 10), Size = UDim2.new(), BackgroundTransparency = 1, Parent = holder })

	-- The bars.
	picture(class, "Frame", units, Vector2.zero, { ZIndex = 1 })
	local _, ghostTo = bar(class, "Health", units, { Name = "Ghost", ZIndex = 2, ImageColor3 = Color3.fromRGB(150, 110, 110), ImageTransparency = 0.45 })
	local health, healthTo = bar(class, "Health", units, { ZIndex = 3 })
	local _, levelTo = bar(class, "Level", units, { ZIndex = 3 })
	local edge = Create.new("Frame", {
		Name = "Edge", AnchorPoint = CENTRE, Size = UDim2.fromOffset(4, 34), BackgroundColor3 = WHITE, BorderSizePixel = 0, Visible = false, ZIndex = 5, Parent = units,
	}, { Create.Corner(UDim.new(0, 2)) })
	local shine = picture(class, "Glow", units, Vector2.zero, { Name = "Shine", AnchorPoint = CENTRE, ImageColor3 = look.Glow, ImageTransparency = 0.35, Visible = false, ZIndex = 4 })

	-- The badge, which fills from the bottom as F comes back.
	local pop = Create.new("UIScale", { Name = "Pop" }) :: UIScale
	local badge = Create.new("Frame", { Name = "Badge", Position = UDim2.fromOffset(BADGE.X, BADGE.Y), Size = UDim2.new(), BackgroundTransparency = 1, ZIndex = 6, Parent = units }, { pop })
	local glow = picture(class, "Glow", badge, BADGE, { ImageColor3 = look.Glow, ImageTransparency = 1, ZIndex = 1 })
	picture(class, "Badge", badge, BADGE, { ImageColor3 = HudConfig.Dim, ZIndex = 2 })
	local face = atlas.Badge
	local lid = Create.new("Frame", { Name = "Lid", BackgroundTransparency = 1, ClipsDescendants = true, BorderSizePixel = 0, ZIndex = 3, Parent = badge })
	local bright = picture(class, "Badge", lid, BADGE, { Name = "Bright" })

	local key = Create.new("Frame", {
		Name = "Key", AnchorPoint = CENTRE, Position = UDim2.fromOffset(137, 150), Size = UDim2.fromOffset(28, 28), BackgroundColor3 = Color3.fromRGB(29, 23, 20),
		BorderSizePixel = 0, ZIndex = 7, Parent = units,
	}, { Create.Corner(UDim.new(0, 6)), Create.Stroke(look.Bottom, 2) })
	local keyText = Worn.Line("Text", key, UDim2.fromScale(1, 1), UDim2.new(), 20, { TextXAlignment = Enum.TextXAlignment.Center })
	letter(look, keyText)
	local name = Worn.Line("Name", units, UDim2.fromOffset(330, 26), UDim2.fromOffset(161, 147), 22, { ZIndex = 7 })
	letter(look, name)
	local reading = Worn.Line("Reading", units, UDim2.fromOffset(420, 46), UDim2.fromOffset(if class == "BloodKnight" then 210 else 197, 14), 24, { ZIndex = 7, TextYAlignment = Enum.TextYAlignment.Bottom })
	letter(look, reading)

	-- What only this class has.
	local gauge: (state: State, share: number) -> () = function() end
	if class == "Sheriff" then
		local rounds, spot = {}, HudConfig.Chambers
		local half = atlas.Round.Room / 2
		for i = 1, spot.Count do
			local angle = math.rad(-90 + (i - 1) * 360 / spot.Count)
			rounds[i] = picture(class, "Round", units, Vector2.zero, {
				ZIndex = 4, Position = UDim2.fromOffset(spot.X + math.cos(angle) * spot.Out - half.X, spot.Y + math.sin(angle) * spot.Out - half.Y),
			})
		end
		gauge = function(state)
			for i, round in ipairs(rounds) do
				round.Visible = i <= state.Count
			end
		end
	elseif class == "Gunner" then
		local needle = picture(class, "Needle", badge, BADGE, { ZIndex = 5, AnchorPoint = CENTRE, Position = UDim2.new() })
		gauge = function(_, share)
			needle.Rotation = HudConfig.Needle[1] + (HudConfig.Needle[2] - HudConfig.Needle[1]) * share
		end
	elseif class == "Warlock" then
		local gems = {}
		for _, element in ipairs({ "Fire", "Frost", "Shock", "Arcane" }) do
			gems[element] = picture(class, element, units, Vector2.zero, { ZIndex = 4 })
		end
		gauge = function(state)
			for element, gem in pairs(gems) do
				gem.Visible = state.Lit[element] == true
			end
		end
	elseif class == "Jester" then
		local _, cardsTo = bar(class, "Cards", units, { ZIndex = 4 })
		gauge = function(state)
			cardsTo(HudConfig.Cards.X + HudConfig.Cards.Apart * state.Count)
		end
	elseif class == "Zealot" then
		local raysTo = dial(class, "Rays", badge)
		gauge = function(_, share)
			raysTo(share)
		end
	end

	-- The castle, under the wave's line.
	local waveWas = { FontFace = Font.fromEnum(LOOK.Font), TextSize = wave.TextSize, TextColor3 = wave.TextColor3, TextStrokeTransparency = wave.TextStrokeTransparency }
	local waveLetters = letter(look, wave)
	wave.TextSize = look.Wave
	local wall = Create.new("Frame", { Name = "SkinCastle", Position = UDim2.fromOffset(-CASTLE[1], 42 - 281), Size = UDim2.new(), BackgroundTransparency = 1, Parent = top })
	table.insert(made, wall)
	picture(class, "Castle", wall, Vector2.zero, { ZIndex = 1 })
	local moat, moatTo = bar(class, "CastleFill", wall, { ZIndex = 2 })

	-- The crosshair.
	local arms: { { Label: ImageLabel, Angle: number, Out: number } } = {}
	for i, angle in ipairs(look.Arms) do
		local what = if look.Plain == i then "Plain" else "Arm"
		local label = picture(class, what, cross, Vector2.zero, {
			AnchorPoint = CENTRE, Rotation = angle + (if look.Tilt then look.Tilt[i] else 0), ImageColor3 = if look.Tints then look.Tints[i] else WHITE,
		})
		arms[i] = { Label = label, Angle = math.rad(angle), Out = atlas[what].Place.X + atlas[what].Room.X / 2 }
		table.insert(made, label)
	end
	local middle = picture(class, "Middle", cross, Vector2.zero)
	table.insert(made, middle)

	local self: any = {}
	local shown, ghost, hitAt, share, level = nil :: number?, 1, 0, 0, 0
	local wasReady: boolean? = nil
	local said = ""

	function self.Step(_, state: State, dt: number)
		local now = os.clock()
		-- Health slides to where it is, and what was lost stays for a moment.
		local real = math.clamp(state.Health, 0, 1)
		local steps = look.Steps
		if steps then
			real = math.ceil(real * steps - 1e-4) / steps
		end
		local was = shown or real
		if real < was - 1e-4 and ghost <= was + 1e-3 then
			hitAt = now
		end
		local here = if steps then real else was + (real - was) * (1 - math.exp(-dt * 18))
		if math.abs(here - real) < 0.001 then
			here = real
		end
		shown = here
		if ghost < here then
			ghost = here
		elseif now - hitAt > HudConfig.Ghost then
			ghost += (here - ghost) * (1 - math.exp(-dt * 9))
		end
		local from, to = look.Health[1], look.Health[2]
		local x = from + (to - from) * here
		healthTo(if here > 0 then x else 0)
		ghostTo(if ghost > 0.002 then from + (to - from) * ghost else 0)
		health.ImageTransparency = if real > 0 and real <= HudConfig.Low then 0.22 + 0.22 * math.sin(now * 8) else 0

		edge.Visible = look.Edge and here > 0.02 and here < 0.985
		shine.Visible = edge.Visible
		if edge.Visible then
			local thin = if look.Taper and x > look.Taper then 1 - ((x - look.Taper) / (to - look.Taper)) ^ 1.5 else 1
			local y = BADGE.Y + look.Slope * (0.3 - here)
			edge.Size = UDim2.fromOffset(4, math.max((if look.Slope > 0 then 38 else 32) * thin, 4))
			edge.Position = UDim2.fromOffset(x - 1, y)
			shine.Size = UDim2.fromOffset(46, 96 * thin)
			shine.Position = edge.Position
		end

		level += (math.clamp(state.Level, 0, 1) - level) * (1 - math.exp(-dt * 12))
		levelTo(look.Level[1] + (look.Level[2] - look.Level[1]) * level)
		share += (math.clamp(state.Share, 0, 1) - share) * (1 - math.exp(-dt * 14))
		gauge(state, share)

		-- F.
		local running = state.Left > 0
		local ready = running or state.Charge >= 1
		local full = math.clamp(if running then state.Left else state.Charge, 0, 1)
		local tall = face.Room.Y * full
		lid.Position = UDim2.fromOffset(face.Place.X - BADGE.X, face.Place.Y - BADGE.Y + face.Room.Y - tall)
		lid.Size = UDim2.fromOffset(face.Room.X, tall)
		bright.Position = UDim2.fromOffset(0, tall - face.Room.Y)
		glow.ImageTransparency = if running then 0.1 + 0.1 * math.sin(now * 9) elseif ready then 0.4 + 0.12 * math.sin(now * 3) else 1
		if wasReady == false and ready and not running then
			pop.Scale = 1.28
			TweenService:Create(pop, Theme.Tween.Pop, { Scale = 1 }):Play()
		end
		wasReady = ready
		key.Visible = state.Key ~= ""
		keyText.Text = state.Key
		keyText.TextTransparency = if ready then 0 else 0.45
		name.Text = digits(look, state.Name)
		name.Position = UDim2.fromOffset(if key.Visible then 161 else 130, 147)
		name.TextTransparency = if ready then 0 else 0.3

		local message = (if state.Big ~= "" then `<font size="36">{digits(look, state.Big)}</font>  ` else "") .. state.Small
		if message ~= said then
			said = message
			reading.Text = message
		end
		reading.TextColor3 = if state.Good then LOOK.Gold else WHITE
	end

	function self.Resize(_, size: number, seconds: number)
		if seconds > 0 then
			TweenService:Create(scale, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = size }):Play()
		else
			scale.Scale = size
		end
	end

	function self.Castle(_, left: number, color: Color3)
		moatTo(CASTLE[1] + (CASTLE[2] - CASTLE[1]) * left)
		moat.ImageColor3 = color
	end

	function self.Aim(_, spread: number, marked: boolean, aiming: boolean)
		middle.Visible = not aiming
		for _, arm in ipairs(arms) do
			local out = arm.Out + spread + (if marked then look.Kick else 0)
			arm.Label.Visible = not aiming
			arm.Label.Position = UDim2.fromOffset(math.cos(arm.Angle) * out, math.sin(arm.Angle) * out)
		end
	end

	function self.Destroy(_)
		for _, thing in ipairs(made) do
			thing:Destroy()
		end
		waveLetters:Destroy()
		for property, value in pairs(waveWas) do
			(wave :: any)[property] = value
		end
		resting = 0
	end

	return self
end

--[[ The size it has when nothing is in its way. Room goes by this. ]]
function Skin.Rest(size: number)
	resting = size
end

--[[ "Wave 15" in the class's own numbers. ]]
function Skin.Words(class: string, message: string): string
	local look = HudConfig.Get(class)
	return if look then digits(look, message) else message
end

--[[ The ring round the map: `radius` is the map's. Put it in the middle of it. ]]
function Skin.Ring(class: string, parent: Instance, middle: UDim2, radius: number): ImageLabel
	local piece = HudAtlas[class].Ring
	local size = radius / RIM
	return picture(class, "Ring", parent, Vector2.zero, {
		Size = UDim2.fromOffset(piece.Room.X * size, piece.Room.Y * size), ZIndex = 3,
		Position = middle + UDim2.fromOffset((piece.Place.X - RING.X) * size, (piece.Place.Y - RING.Y) * size),
	})
end

return Skin
