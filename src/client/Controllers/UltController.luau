--!strict
--[[
	UltController — the moment when you use F.

	The colour goes out of everything but yours, your class's eyes cut across the screen in
	a band with the ability's name, something bursts out of you (UltFX), and a hit
	of your class's own shakes the view. The Jester is dealt the guns that are
	coming back, as cards. The Zealot gets a second hit on the ground: see Drop.

	It never stops you playing: the crosshair stays clear and nothing waits for it. Words
	about what F is doing are ClassShowController's.
]]

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local AssetConfig = require(Config.AssetConfig)
local ClassConfig = require(Config.ClassConfig)
local GunConfig = require(Config.GunConfig)
local UltConfig = require(Config.UltConfig)
local Modules = ReplicatedStorage:WaitForChild("Modules")
local ClassBody = require(Modules.ClassBody)
local GunMeshes = require(Modules.GunMeshes)
local Create = require(Modules:WaitForChild("UI").Create)
local Theme = require(Modules.UI.Theme)
local UltFX = require(Modules.UltFX)
local VFX = require(Modules.VFX)
local Worn = require(Modules.UI.Worn)

local CameraController = require(script.Parent.CameraController)

local UltController = {}

local player = Players.LocalPlayer
local LOOK = Theme.Worn
local WHITE = Color3.new(1, 1, 1)
local PINK = Color3.fromRGB(244, 72, 150)

local BAND = 236 -- how tall the band is
local SLIDE = 0.1 -- seconds it takes to come and to go
local CARD = Vector2.new(168, 240)
local DEAL, HOLD, FLING = 0.24, 1, 0.3 -- of a card: coming, staying until, and going

local gui: ScreenGui? = nil
local sheet: Frame
local band: Frame
local face: ViewportFrame
local eye: Camera
local streaks: { Frame } = {}
local names: { TextLabel } = {} -- the name, and its two ghosts behind it
local tint: ColorCorrectionEffect

local color = WHITE
local stark, starkUntil = 0, 0 -- how far the colour is gone, and until when it is held there
local pulse = 0
local bandAt, bandSeconds = 0, 0
local shown = "" -- whose face is in the band
local dealt: { { Card: Frame, Back: Frame, Front: Frame, At: number, Place: number } } = {}

local function build()
	local made = Create.new("ScreenGui", {
		Name = "Ult", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 41, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}) :: ScreenGui
	sheet = Worn.Sheet(made)
	band = Create.new("Frame", {
		Name = "Band", Size = UDim2.new(1, 0, 0, BAND), Position = UDim2.fromScale(-1, 0.14), BackgroundColor3 = LOOK.Pit, BorderSizePixel = 0,
		ClipsDescendants = true, Visible = false, Parent = sheet,
	}) :: Frame
	for i = 1, 12 do
		streaks[i] = Create.new("Frame", {
			Name = "Streak", Size = UDim2.new(0.12 + i % 4 * 0.09, 0, 0, 2 + i % 3 * 2), Position = UDim2.fromScale(0, (i - 0.5) / 12), BackgroundTransparency = 0.45 + i % 3 * 0.15,
			BorderSizePixel = 0, Parent = band,
		}) :: Frame
	end
	eye = Instance.new("Camera")
	eye.FieldOfView = 24
	face = Create.new("ViewportFrame", {
		Name = "Face", Size = UDim2.fromScale(0.62, 1), BackgroundTransparency = 1, Ambient = Color3.fromRGB(70, 66, 84), LightColor = WHITE,
		LightDirection = Vector3.new(-0.9, -0.5, 0.55), CurrentCamera = eye, ZIndex = 2, Parent = band,
	}) :: ViewportFrame
	eye.Parent = face
	for i = 3, 1, -1 do -- the last made is in front
		names[i] = Worn.Line("Name" .. i, band, UDim2.new(0.5, 0, 1, 0), UDim2.fromScale(0.47, 0), 132, {
			TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = WHITE, TextStrokeTransparency = if i == 1 then 0 else 1, ZIndex = 5 - i,
		})
	end
	for side = 0, 1 do
		Create.new("Frame", {
			Name = "Rule", AnchorPoint = Vector2.new(0, side), Position = UDim2.fromScale(0, side), Size = UDim2.new(1, 0, 0, 7), BorderSizePixel = 0, ZIndex = 6, Parent = band,
		})
	end
	tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "UltTint"
	tint.Enabled = false
	tint.Parent = Lighting
	made.Parent = player:WaitForChild("PlayerGui")
	gui = made
end

local track: Sound? = nil -- every class's sound, in one; nil until it can be played

--[[ What it sounds like: a class's own, or the crash. See UltConfig.Sounds. ]]
local function hit(name: string)
	local entry = UltConfig.Sounds[name]
	-- Not there yet, or Roblox will not play it: the stock sounds, rather than nothing.
	if track then
		local sound = track:Clone()
		local from = entry.Slot * UltConfig.Slot
		sound.PlaybackRegionsEnabled = true
		sound.PlaybackRegion = NumberRange.new(from, from + UltConfig.SoundLong)
		sound.Parent = gui
		sound:Play()
		task.delay(UltConfig.Slot + 1, sound.Destroy, sound)
		return
	end
	for _, one in ipairs(entry.Stand) do
		task.delay(one[1], function()
			VFX.Sound(one[2], Workspace.CurrentCamera, { one[3], one[4] })
		end)
	end
end

--[[ How hard the last hit still is, 0 to 1. ]]
function UltController.Pulse(): number
	return pulse
end

--========================================================================
-- The band
--========================================================================

local function putFace(class: ClassConfig.Class)
	if shown == class.Id then
		return
	end
	local old = face:FindFirstChildOfClass("Model")
	if old then
		old:Destroy()
	end
	shown = ""
	local body = ClassBody.Find(ReplicatedStorage, class.Id)
	if body then
		ClassBody.Rest(body).Parent = face
		shown = class.Id
	end
end

local function drawBand(now: number, class: string)
	local t = now - bandAt
	band.Visible = t < bandSeconds
	if not band.Visible then
		return
	end
	local come, go = math.clamp(t / SLIDE, 0, 1), math.clamp((t - bandSeconds + SLIDE) / SLIDE, 0, 1)
	band.Position = UDim2.fromScale(-(1 - come) ^ 2 + go ^ 2, 0.14)
	for i, streak in ipairs(streaks) do
		local pace = 2.2 + i % 5 * 0.7
		streak.Position = UDim2.fromScale(1.3 - (i * 0.37 + t * pace) % 1.7, (i - 0.5) / #streaks)
	end
	-- Closer and closer on the eyes, a little askew.
	local look = UltConfig.Faces[class]
	local eyes = ClassBody.Joint(class, "Head") + Vector3.new(0, look.Eyes, 0)
	local away = look.Away * (1.12 - 0.2 * t / bandSeconds)
	eye.CFrame = CFrame.lookAt(eyes + Vector3.new(0.5, -0.12, -away * 2), eyes) * CFrame.Angles(0, 0, math.rad(-7))
	-- The ghosts jump apart on a kick and settle behind the name.
	local apart = 5 + 16 * math.max(pulse, 1 - come)
	for i, name in ipairs(names) do
		name.Position = UDim2.new(0.47 - 0.03 * t, if i == 2 then -apart elseif i == 3 then apart else 0, 0, if i == 1 then 0 else apart * 0.25)
	end
end

--========================================================================
-- Cards
--========================================================================

--[[ The jester's grin, this big a part of what it is on, so that it turns over with it. Never suits or numbers: these are not for playing with. ]]
local function grin(parent: Instance, place: UDim2, size: UDim2, shade: Color3)
	local holder = Create.new("Frame", {
		Name = "Grin", AnchorPoint = Vector2.new(0.5, 0.5), Position = place, Size = size, BackgroundTransparency = 1, Parent = parent,
	})
	local function mark(x: number, y: number, wide: number, tall: number, turn: number)
		Create.new("Frame", {
			Name = "Mark", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, y), Size = UDim2.fromScale(wide, tall), Rotation = turn,
			BackgroundColor3 = shade, BorderSizePixel = 0, Parent = holder,
		}, { Create.Corner(UDim.new(0.5, 0)) })
	end
	mark(0.24, 0.26, 0.38, 0.17, 26)
	mark(0.76, 0.26, 0.38, 0.17, -26)
	mark(0.5, 0.9, 0.48, 0.14, 0)
	mark(0.15, 0.7, 0.54, 0.14, 55)
	mark(0.85, 0.7, 0.54, 0.14, -55)
end

--[[ The guns that are coming back, each on a card. `guns` is empty the first time. ]]
local function deal(guns: { any }, now: number)
	for _, old in ipairs(dealt) do
		old.Card:Destroy()
	end
	table.clear(dealt)
	for i, owned in ipairs(guns) do
		local shade = if i % 2 == 0 then PINK else color
		local card = Create.new("Frame", {
			Name = "Card", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(CARD.X, CARD.Y), BackgroundColor3 = LOOK.Pit, BorderSizePixel = 0,
			Visible = false, ZIndex = 10 + i, Parent = sheet,
		}, { Create.Corner(UDim.new(0, 12)), Create.Stroke(shade, 4) }) :: Frame
		local function side(name: string): Frame
			return Create.new("Frame", { Name = name, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = card }) :: Frame
		end
		local back, front = side("Back"), side("Front")
		grin(back, UDim2.fromScale(0.5, 0.48), UDim2.fromScale(0.66, 0.46), shade)
		local gun = GunConfig.Get(owned.Id)
		if gun and GunMeshes.Has(owned.Id) then
			GunMeshes.Picture(owned.Id, front, GunConfig.ColorOf(owned.Id, owned.Element), UDim2.fromScale(1.1, 0.6), UDim2.fromScale(-0.05, 0.12))
		end
		Create.Label(if gun then gun.Name else "", {
			Name = "Gun", Size = UDim2.fromScale(0.84, 0.18), Position = UDim2.fromScale(0.08, 0.74), Font = LOOK.Font, TextScaled = true, TextWrapped = true,
			TextColor3 = LOOK.Bright, TextXAlignment = Enum.TextXAlignment.Center, Parent = front,
		})
		grin(front, UDim2.fromScale(0.15, 0.11), UDim2.fromScale(0.16, 0.11), shade)
		front.Visible = false
		table.insert(dealt, { Card = card, Back = back, Front = front, At = now + 0.12 + (i - 1) * 0.05, Place = i - (#guns + 1) / 2 })
	end
end

local function drawCards(now: number)
	if #dealt == 0 then
		return
	end
	local last = true
	for _, one in ipairs(dealt) do
		local t = now - one.At
		local gone = t - HOLD
		if t < 0 or gone > FLING then
			one.Card.Visible = false
			last = last and gone > FLING
			continue
		end
		last = false
		-- Up out of the middle, past its place and back to it, turning over on the way.
		local u = math.clamp(t / DEAL, 0, 1)
		local come = 1 + 2.2 * (u - 1) ^ 3 + 1.2 * (u - 1) ^ 2
		local lean = one.Place * 8 * come
		local x, y = one.Place * 138 * come, 420 - 470 * come + one.Place ^ 2 * 9 * come - 10 * pulse
		local flip = math.cos(math.pi * u)
		one.Back.Visible, one.Front.Visible = flip > 0, flip <= 0
		if gone > 0 then
			-- Flung at them, the way it leans.
			local k = (gone / FLING) ^ 2
			x += (one.Place + (if one.Place >= 0 then 0.5 else -0.5)) * 420 * k
			y -= 760 * k
			lean += one.Place * 200 * k
		end
		one.Card.Size = UDim2.fromOffset(math.max(CARD.X * math.abs(flip), 2), CARD.Y)
		one.Card.Position = UDim2.new(0.5, x, 1, y - 120)
		one.Card.Rotation = lean
		one.Card.Visible = true
	end
	if last then
		for _, one in ipairs(dealt) do
			one.Card:Destroy()
		end
		table.clear(dealt)
	end
end

--========================================================================

--[[ The colour goes, all at once, and stays gone for `hold` seconds before it comes back. ]]
local function drain(hold: number)
	stark, starkUntil = 1, os.clock() + hold
end

local class = ""

--[[ You have used F. `past` is the guns a Jester gets back. ]]
function UltController.Cast(who: ClassConfig.Class, root: BasePart, past: { any }?)
	local look = UltConfig.Faces[who.Id]
	if not look then
		return
	end
	if not gui then
		build()
	end
	local now = os.clock()
	class, color = who.Id, who.Color
	putFace(who)
	bandAt, bandSeconds = now, look.Seconds
	for i, name in ipairs(names) do
		name.Text = who.Ability.Name
		name.TextColor3 = if i == 1 then WHITE elseif i == 2 then color else PINK
	end
	for _, item in ipairs(band:GetChildren()) do
		if item.Name == "Streak" or item.Name == "Rule" then
			(item :: Frame).BackgroundColor3 = color
		end
	end
	drain(0.07)
	CameraController.Punch(-12)
	CameraController.Shake(1.6)
	pulse = 1
	hit(who.Id)
	UltFX.Burst(who.Id, root.CFrame, color)
	if who.Id == "Jester" then
		deal(past or {}, now)
	end
end

--[[ The Zealot has hit the ground: everything stops in black and white for a moment, and
     then it hits. ]]
function UltController.Drop(hold: number)
	if not gui then
		return
	end
	drain(hold)
	task.delay(hold, function()
		pulse = 1
		hit("Crash")
	end)
end

--[[ F is over, or you are not that class any more. ]]
function UltController.Stop()
	if gui then
		bandSeconds = 0
	end
end

local started = false

function UltController.Start()
	if started then
		return
	end
	started = true
	local id = AssetConfig.GetSound("Ult")
	if id then
		local sound = Instance.new("Sound")
		sound.Name, sound.SoundId, sound.Volume = "Ults", id, 1
		sound.Parent = SoundService
		task.spawn(function()
			ContentProvider:PreloadAsync({ sound }, function(_, status)
				if status == Enum.AssetFetchStatus.Success then
					track = sound
				else
					warn(`[UltController] the ult sounds did not load ({status.Name}), so stock ones are played`)
				end
			end)
		end)
	end
	RunService.RenderStepped:Connect(function(dt)
		if not gui then
			return
		end
		local now = os.clock()
		pulse *= math.exp(-7 * dt)
		if now > starkUntil then
			stark *= math.exp(-6 * dt)
		end
		if class ~= "" then
			drawBand(now, class)
		end
		drawCards(now)
		local on = stark > 0.02 or pulse > 0.02
		tint.Enabled = on
		if on then
			tint.Saturation = -stark + 0.15 * pulse
			tint.Contrast = 1.1 * stark + 0.12 * pulse
			tint.TintColor = WHITE:Lerp(color, math.min(0.6 * stark + 0.14 * pulse, 1))
		end
	end)
end

return UltController
