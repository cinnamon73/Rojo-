--!strict
--[[
	StoreKit — what the shop, bag, gifts, wheel and Treasury windows are made of: the window
	itself, the cards in it, the pictures, the icons down the side of the screen, and the line
	of text that tells you something happened.

	One window is open at a time. It frees the mouse, and closes when you leave the island
	unless it was made with Anywhere.
]]

local ContextActionService = game:GetService("ContextActionService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local RunPhase = require(Modules.RunPhase)
local Config = ReplicatedStorage:WaitForChild("Config")
local UIModules = Modules:WaitForChild("UI")
local ClassBody = require(Modules.ClassBody)
local Create = require(UIModules.Create)
local LobbyConfig = require(Config.LobbyConfig)
local MonetizationConfig = require(Config.MonetizationConfig)
local PetConfig = require(Config.PetConfig)
local Remotes = require(Modules.Remotes)
local ShopConfig = require(Config.ShopConfig)
local Theme = require(UIModules.Theme)
local VFX = require(Modules.VFX)
local GunMeshes = require(Modules.GunMeshes)

local CameraController = require(script.Parent.CameraController)
local PetController = require(script.Parent.PetController)

local StoreKit = {}

local CENTRE, LEFT = Enum.TextXAlignment.Center, Enum.TextXAlignment.Left
local WHITE = Color3.new(1, 1, 1)
StoreKit.Robux = utf8.char(0xE002)
StoreKit.Gold = Color3.fromRGB(255, 206, 92)
StoreKit.Jade = Color3.fromRGB(90, 220, 140) -- what is for Robux

export type Window = {
	Panel: Frame, Body: Frame, Title: TextLabel, Note: TextLabel, Coins: TextLabel, Fit: UIScale,
	Wide: number, Tall: number, Anywhere: boolean, Draw: () -> (), Closed: (() -> ())?,
}
export type Look = {
	Title: string?, Blurb: string?, Note: string?, NoteColor: Color3?, Tag: string?, Button: string?, ButtonColor: Color3?, Dull: boolean?, Dark: boolean?,
	Also: string?, -- on the second button, which is for Robux
}
export type Card = { Frame: Frame, View: ViewportFrame?, Set: (Look) -> (), Press: () -> () }

local player = Players.LocalPlayer
local client: any = nil
local runState: Instance
local gui: ScreenGui
local windows: { Window } = {}
local open: Window? = nil
local icons: { any } = {}
local swaying: { { Model: Model, At: CFrame, Seed: number, View: ViewportFrame } } = {}
local toast: TextLabel
local toastAt = -10
local modal: TextButton

--========================================================================
-- Small things
--========================================================================

function StoreKit.Text(words: string, parent: Instance, size: UDim2, position: UDim2, textSize: number, props: any?): TextLabel
	local merged: any = { Size = size, Position = position, TextSize = textSize, Font = Theme.Font.Bold, Parent = parent, TextXAlignment = LEFT }
	for key, value in pairs(props or {}) do
		merged[key] = value
	end
	return Create.Label(words, merged)
end

function StoreKit.Comma(value: number): string
	local grouped = string.reverse((string.gsub(string.reverse(tostring(math.floor(value))), "(%d%d%d)", "%1,")))
	return (string.gsub(grouped, "^,", ""))
end

--[[ "2h 05m", "14:03" or "0:42". ]]
function StoreKit.Clock(seconds: number): string
	seconds = math.max(math.ceil(seconds), 0)
	if seconds >= 3600 then
		return string.format("%dh %02dm", seconds // 3600, seconds % 3600 // 60)
	end
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

function StoreKit.Sound(name: string, pitch: number, loud: number?)
	VFX.Sound(name, SoundService, { pitch, loud or 0.8 })
end

function StoreKit.OnIsland(): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return RunPhase.Of(player) == "Lobby" and root ~= nil and LobbyConfig.OnIsland(root.Position)
end

--[[ The profile's shop part, or an empty one before it has arrived. ]]
function StoreKit.Shop(): any
	return client.Profile and client.Profile.Shop
		or { Items = {}, Ready = {}, Boosts = {}, Deals = { Day = 0, Taken = {} }, Play = { Day = 0, Seconds = 0, Taken = {} }, SpunAt = math.huge, Bundle = true }
end

function StoreKit.Looks(): any
	return client.Profile and client.Profile.Cosmetics or { Owned = {}, Equipped = {} }
end

function StoreKit.Purse(): number
	return client.Profile and client.Profile.Currency.Coins or 0
end

function StoreKit.Has(pass: string): boolean
	return player:GetAttribute("Pass_" .. pass) == true
end

function StoreKit.Toast(words: string, color: Color3?)
	toast.Text, toast.TextColor3 = words, color or Theme.Color.Text
	toast.Visible = true
	toastAt = os.clock()
	local scale = toast:FindFirstChildOfClass("UIScale") :: UIScale
	scale.Scale = 0.6
	TweenService:Create(scale, Theme.Tween.Pop, { Scale = 1 }):Play()
end

--[[ Asks the server for something and says how it went. Yields. ]]
function StoreKit.Ask(what: string, which: any): any
	local ok, answer = pcall(function()
		return (Remotes.Get("ShopRequest") :: RemoteFunction):InvokeServer(what, which)
	end)
	if not ok or type(answer) ~= "table" then
		answer = { Success = false, Error = "Try again" }
	elseif answer.Error == "RateLimited" then
		answer.Error = "Slow down a little"
	end
	if not answer.Success then
		StoreKit.Sound("Reload", 0.7)
		StoreKit.Toast(answer.Error or "Try again", Theme.Color.Warning)
	elseif answer.Said then
		StoreKit.Toast(answer.Said, Theme.Color.Positive)
	end
	return answer
end

--[[ Roblox's own window asks, and only the player can say yes in it. ]]
function StoreKit.Offer(pass: string?, product: string?)
	local thing: any = if pass then MonetizationConfig.Gamepasses[pass] else MonetizationConfig.Products[product :: string]
	if not MonetizationConfig.OnSale(thing) then
		StoreKit.Sound("Reload", 0.7)
		StoreKit.Toast(thing.Name .. " is not on sale yet", Theme.Color.Warning)
		return
	end
	modal.Visible = true
	CameraController.SetFree(true)
	local ok = pcall(function()
		if pass then
			MarketplaceService:PromptGamePassPurchase(player, thing.Id)
		else
			MarketplaceService:PromptProductPurchase(player, thing.Id)
		end
	end)
	if not ok then
		modal.Visible = false
		CameraController.SetFree(open ~= nil)
		StoreKit.Toast("Try again", Theme.Color.Warning)
	end
end

--[[ A little stage with a model from PetModels, or an enemy, on it, seen from in front and a bit to one
     side. It sways while it can be seen. ]]
function StoreKit.Picture(id: string, parent: Instance, size: UDim2, position: UDim2, near: number?): ViewportFrame
	local view = Create.new("ViewportFrame", {
		Name = "View", Size = size, Position = position, BackgroundTransparency = 1, Ambient = Color3.fromRGB(165, 160, 180),
		LightColor = Color3.fromRGB(255, 248, 236), LightDirection = Vector3.new(0.5, -0.8, 0.9), Parent = parent,
	}) :: ViewportFrame
	local model = PetController.Copy(id, 1)
	if not model then
		-- Not a pet or a thing from the shop, so it may be an enemy, or a class.
		local bodies = ReplicatedStorage:FindFirstChild("EnemyBodies")
		local body = bodies and bodies:FindFirstChild(id) or ClassBody.Find(ReplicatedStorage, id)
		model = if body then body:Clone() :: Model else nil
	end
	if model then
		-- What is inside clear glass does not show in a picture, so there it is coloured instead.
		local glass, item = model:FindFirstChild("Glass") :: BasePart?, ShopConfig.Items[id]
		if glass and item then
			glass.Transparency, glass.Color, glass.Reflectance = 0, item.Color, 0
		end
		model.Parent = view
		local box, extents = model:GetBoundingBox()
		local camera = Instance.new("Camera")
		camera.FieldOfView = 26
		local away = math.max(extents.Y, extents.X * 0.92, extents.Z * 0.8) * (near or 2.75)
		camera.CFrame = CFrame.lookAt(box.Position + Vector3.new(-0.38, 0.3, -1).Unit * away, box.Position)
		camera.Parent = view
		view.CurrentCamera = camera
		table.insert(swaying, { Model = model, At = model:GetPivot(), Seed = #swaying * 0.7, View = view })
	end
	return view
end

--[[ The same for one of the charms that hang on guns, by its mesh. They load a little later. ]]
function StoreKit.Trinket(mesh: string, parent: Instance, size: UDim2, position: UDim2)
	local view = Create.new("ViewportFrame", {
		Name = "View", Size = size, Position = position, BackgroundTransparency = 1, Ambient = Color3.fromRGB(170, 164, 172),
		LightColor = Color3.fromRGB(255, 246, 230), LightDirection = Vector3.new(-1, -1, -0.6), Parent = parent,
	}) :: ViewportFrame
	task.spawn(function()
		while not GunMeshes.Has(mesh) do
			task.wait(0.5)
		end
		local model = Instance.new("Model")
		for _, part in ipairs(GunMeshes.Copy(mesh, 1, CFrame.identity)) do
			part.Anchored = true
			part.Parent = model
		end
		model.Parent = view
		local box, extents = model:GetBoundingBox()
		model.WorldPivot = CFrame.new(box.Position)
		local camera = Instance.new("Camera")
		camera.FieldOfView = 20
		camera.CFrame = CFrame.lookAt(box.Position + Vector3.new(0.3, 0.2, 1).Unit * extents.Magnitude * 2.75, box.Position)
		camera.Parent = view
		view.CurrentCamera = camera
		table.insert(swaying, { Model = model, At = model:GetPivot(), Seed = #swaying * 0.7, View = view })
	end)
end

--[[ The picture of anything a reward can be, with how much of it there is. ]]
function StoreKit.Reward(reward: ShopConfig.Reward): (string, string, Color3)
	if reward.Coins then
		return if reward.Coins >= 50000 then "CoinPile" else "CoinBag", StoreKit.Comma(reward.Coins) .. " coins", StoreKit.Gold
	elseif reward.Pet then
		local pet = PetConfig.Get(reward.Pet) :: PetConfig.Pet
		return pet.Id, if pet.Id == "Jackpot" then "Lucky, the Jackpot Dragon" else pet.Name .. " the " .. pet.Id, PetConfig.RarityColor[pet.Rarity]
	end
	local item = ShopConfig.Items[reward.Item :: string]
	return item.Model, (if (reward.Count or 1) > 1 then reward.Count .. "x " else "") .. item.Name, item.Color
end

--========================================================================
-- Cards
--========================================================================

--[[
	A thing to buy, use or open: its picture, name, a line about it, and a button. `props`
	are X, Y, Wide, Tall, Model, Color, Picture (how tall it is) and Swatch instead of a model.
]]
function StoreKit.Card(parent: Instance, props: any, press: () -> ()): Card
	local color: Color3 = props.Color
	local wide, tall = props.Wide, props.Tall
	local stroke = Create.Stroke(color:Lerp(Theme.Color.Panel, 0.45), 2)
	local frame = Create.new("Frame", {
		Name = props.Name or "Card", Size = UDim2.fromOffset(wide, tall), Position = UDim2.fromOffset(props.X + wide / 2, props.Y + tall / 2),
		AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = parent,
	}, {
		Create.Corner(UDim.new(0, 14)), stroke,
		Create.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(color:Lerp(Theme.Color.Panel, 0.68), Theme.Color.Panel) }),
	}) :: Frame
	local pop = Create.new("UIScale", { Parent = frame }) :: UIScale
	local flat = props.Flat == true -- the picture on the left and the words beside it
	local pictured = props.Picture or 90
	local view: ViewportFrame? = nil
	local square = props.Square == true -- no wider than it is tall: less to draw
	local spot = if flat then UDim2.fromOffset(8, (tall - pictured) / 2) elseif square then UDim2.new(0.5, -pictured * 0.5, 0, 8) else UDim2.new(0.5, -pictured * 0.75, 0, 8)
	local room = if flat or square then UDim2.fromOffset(pictured, pictured) else UDim2.fromOffset(pictured * 1.5, pictured)
	Create.new("Frame", {
		Name = "Glow", Size = room, Position = spot, BackgroundColor3 = color, BackgroundTransparency = 0.86, BorderSizePixel = 0, Parent = frame,
	}, { Create.Corner(UDim.new(1, 0)) })
	if props.Swatch then
		props.Swatch(frame, room, spot)
	else
		view = StoreKit.Picture(props.Model, frame, room, spot)
	end
	local left = if flat then pictured + 18 else 8
	local across = wide - left - (if flat then 12 else 8)
	local side = if flat then LEFT else CENTRE
	local down = if flat then 12 else pictured + 10
	local small = props.Small == true
	local title = StoreKit.Text("", frame, UDim2.fromOffset(across, 20), UDim2.fromOffset(left, down), if small then 14 else 16, { TextXAlignment = side, TextTruncate = Enum.TextTruncate.AtEnd })
	local blurb = StoreKit.Text("", frame, UDim2.fromOffset(across, tall - down - 20 - 46), UDim2.fromOffset(left, down + 21), 13, {
		TextXAlignment = side, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, Font = Theme.Font.Medium, TextColor3 = Theme.Color.TextMuted, Visible = not small,
	})
	local note = StoreKit.Text("", frame, UDim2.fromOffset(110, 16), UDim2.fromOffset(10, 8), 12, { ZIndex = 3 })
	local tag = Create.new("TextLabel", {
		Name = "Tag", AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 22), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 6, 0, -7),
		BackgroundColor3 = Color3.fromRGB(232, 54, 72), BorderSizePixel = 0, Font = Theme.Font.Display, TextSize = 13, TextColor3 = WHITE, Text = "",
		Rotation = 4, ZIndex = 4, Visible = false, Parent = frame,
	}, { Create.Corner(UDim.new(0, 7)), Create.Padding(0, { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9) }) }) :: TextLabel
	local shade = Create.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(WHITE, Color3.fromRGB(176, 176, 190)) })
	local button = Create.new("TextButton", {
		Name = "Buy", Text = "", AutoButtonColor = true, Font = Theme.Font.Display, TextSize = if small then 14 else 16, TextColor3 = Theme.Color.Backdrop,
		Size = UDim2.fromOffset(across, 32), Position = UDim2.fromOffset(left, tall - 40), BackgroundColor3 = StoreKit.Gold, BorderSizePixel = 0, Parent = frame,
	}, { Create.Corner(UDim.new(0, 9)), shade }) :: TextButton

	local function pushed()
		pop.Scale = 0.93
		TweenService:Create(pop, Theme.Tween.Pop, { Scale = 1 }):Play()
		StoreKit.Sound("Pick", 1.5, 0.7)
		press()
	end
	button.Activated:Connect(pushed)
	-- Robux instead: beside the first button, or over it where there is no room for that.
	local also = button:Clone()
	also.Name, also.BackgroundColor3, also.Visible = "Robux", StoreKit.Jade, false
	also.Parent = frame
	also.Activated:Connect(function()
		if props.Also then
			StoreKit.Sound("Pick", 1.5, 0.7)
			props.Also()
		end
	end)

	local card: Card
	card = {
		Frame = frame, View = view, Press = pushed,
		Set = function(look: Look)
			title.Text = look.Title or ""
			blurb.Text = look.Blurb or ""
			note.Text, note.TextColor3 = look.Note or "", look.NoteColor or Theme.Color.Positive
			tag.Text, tag.Visible = look.Tag or "", look.Tag ~= nil
			button.Visible = look.Button ~= nil
			button.Text = look.Button or ""
			also.Visible, also.Text = look.Also ~= nil, look.Also or ""
			local stacked = flat and small
			if stacked then
				button.Size, button.Position = UDim2.fromOffset(across, 30), UDim2.fromOffset(left, tall - 37)
				also.Size, also.Position = button.Size, UDim2.fromOffset(left, tall - 71)
			else
				local half = if look.Also and look.Button then (across - 6) / 2 else across
				button.Size = UDim2.fromOffset(half, 32)
				also.Size, also.Position = button.Size, UDim2.fromOffset(left + across - half, tall - 40)
				button.TextSize = if half < 90 then 14 else 16
				also.TextSize = button.TextSize
			end
			button.BackgroundColor3 = if look.Dull then Theme.Color.PanelHover else look.ButtonColor or StoreKit.Gold
			button.TextColor3 = if look.Dull then Theme.Color.TextMuted else Theme.Color.Backdrop
			if view then
				view.ImageColor3 = if look.Dark then Color3.fromRGB(110, 110, 125) else WHITE
			end
		end,
	}
	return card
end

function StoreKit.Heading(parent: Instance, words: string, y: number, color: Color3?): TextLabel
	Create.new("Frame", { Name = "Mark", Size = UDim2.fromOffset(5, 18), Position = UDim2.fromOffset(28, y + 2), BackgroundColor3 = color or StoreKit.Gold, BorderSizePixel = 0, Parent = parent }, { Create.Corner(UDim.new(1, 0)) })
	return StoreKit.Text(words, parent, UDim2.fromOffset(700, 22), UDim2.fromOffset(42, y), 17, { Font = Theme.Font.Display })
end

--========================================================================
-- Windows
--========================================================================

function StoreKit.Opened(): Window?
	return open
end

function StoreKit.Show(window: Window?)
	if window == open or (window and not open and CameraController.IsFree()) then
		return
	end
	local before = open
	open = window
	if before then
		before.Panel.Visible = false
		if before.Closed then
			before.Closed()
		end
	end
	if window then
		window.Draw()
		window.Panel.Visible = true
		window.Fit.Scale *= 0.92
		TweenService:Create(window.Fit, Theme.Tween.Pop, { Scale = window.Fit.Scale / 0.92 }):Play()
		StoreKit.Sound("Pick", 1.3)
	end
	CameraController.SetFree(window ~= nil)
end

local function fitOf(window: Window): number
	local view = (Workspace.CurrentCamera :: Camera).ViewportSize
	return math.clamp(math.min(view.X / (window.Wide + 40), view.Y / (window.Tall + 40)), 0.32, 1.4)
end

function StoreKit.Window(name: string, title: string, wide: number, tall: number, color: Color3, draw: () -> ()): Window
	local fit = Create.new("UIScale", { Name = "Fit" }) :: UIScale
	local panel = Create.new("Frame", {
		Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(wide, tall),
		BackgroundColor3 = WHITE, BackgroundTransparency = 0.03, BorderSizePixel = 0, Visible = false, Parent = gui,
	}, {
		Create.Corner(Theme.Radius.Large), Create.Stroke(color:Lerp(Theme.Color.Backdrop, 0.35), 3), fit,
		Create.new("UIGradient", { Rotation = 90, Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, color:Lerp(Theme.Color.Backdrop, 0.78)), ColorSequenceKeypoint.new(0.3, Theme.Color.Backdrop), ColorSequenceKeypoint.new(1, Theme.Color.Backdrop),
		}) }),
	}) :: Frame
	-- While a button with Modal on is showing, first person lets go of the mouse.
	Create.new("TextButton", { Name = "Free", Modal = true, Text = "", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 0, Parent = panel })
	local window: Window = {
		Panel = panel, Body = panel, Fit = fit, Wide = wide, Tall = tall, Anywhere = false, Draw = draw, Closed = nil,
		Title = StoreKit.Text(title, panel, UDim2.fromOffset(600, 34), UDim2.fromOffset(28, 18), 28, { Font = Theme.Font.Display, TextColor3 = color:Lerp(WHITE, 0.55) }),
		Note = StoreKit.Text("", panel, UDim2.fromOffset(800, 20), UDim2.fromOffset(29, 51), 14, { TextColor3 = Theme.Color.TextMuted }),
		Coins = StoreKit.Text("", panel, UDim2.fromOffset(300, 34), UDim2.new(1, -396, 0, 20), 20, { TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Theme.Color.Coins }),
	}
	Create.Button("X", {
		Name = "Close", Size = UDim2.fromOffset(44, 44), Position = UDim2.new(1, -66, 0, 14), Parent = panel,
		BackgroundColor3 = Theme.Color.PanelRaised, HoverColor = Theme.Color.Negative,
	}, function()
		StoreKit.Show(nil)
	end)
	fit.Scale = fitOf(window)
	table.insert(windows, window)
	return window
end

--========================================================================
-- The side of the screen
--========================================================================

--[[
	A picture at the side that opens a window, and its key. `order` is its place, which
	IconSpot explains. The pets have 0. `badge` says what the red dot on it reads, if anything. `run` says whether
	it also shows, small, during a run.
]]
function StoreKit.Icon(name: string, key: Enum.KeyCode, model: string, order: number, color: Color3, window: Window, badge: () -> string?, run: (() -> boolean)?)
	local fit = Create.new("UIScale", { Name = "Fit" }) :: UIScale
	local button = Create.new("TextButton", {
		Name = name, Text = "", AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(84, 84),
		BackgroundColor3 = Theme.Color.Panel, BackgroundTransparency = 0.2, BorderSizePixel = 0, Visible = false, Parent = gui,
	}, { Create.Corner(Theme.Radius.Large), Create.Stroke(color, 2), fit }) :: TextButton
	local cap = Create.new("Frame", {
		Name = "Key", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -4, 0, 4), Size = UDim2.fromOffset(28, 28), BackgroundColor3 = Theme.Color.Text, BorderSizePixel = 0, ZIndex = 3, Parent = button,
	}, { Create.Corner(Theme.Radius.Small) }) :: Frame
	StoreKit.Text(key.Name, cap, UDim2.fromScale(1, 1), UDim2.new(), 18, { TextXAlignment = CENTRE, TextColor3 = Theme.Color.Backdrop, Font = Theme.Font.Display })
	cap.Visible = UserInputService.KeyboardEnabled
	StoreKit.Text(name, button, UDim2.new(1, 40, 0, 22), UDim2.new(0, -20, 1, 5), 19, { TextXAlignment = CENTRE, TextStrokeTransparency = 0.4 })
	local dot = Create.new("TextLabel", {
		Name = "Dot", AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(24, 24), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(-8, 4),
		BackgroundColor3 = Color3.fromRGB(232, 54, 72), BorderSizePixel = 0, Font = Theme.Font.Display, TextSize = 14, TextColor3 = WHITE, Text = "", Visible = false, ZIndex = 3, Parent = button,
	}, { Create.Corner(UDim.new(1, 0)), Create.Padding(0, { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) }) }) :: TextLabel
	local function toggle()
		if open == window then
			StoreKit.Show(nil)
		elseif window.Anywhere or StoreKit.OnIsland() then
			StoreKit.Show(window)
		end
	end
	button.Activated:Connect(toggle)
	ContextActionService:BindActionAtPriority("RNGA_" .. name, function(_, state)
		if not window.Anywhere and not StoreKit.OnIsland() then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			toggle()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 10, key)
	table.insert(icons, { Button = button, Fit = fit, Order = order, Model = model, Dot = dot, Badge = badge, Run = run, Pictured = false })
end

--[[ How big the pictures down the side are on this screen. ]]
function StoreKit.IconSize(): number
	return math.clamp((Workspace.CurrentCamera :: Camera).ViewportSize.Y / 1000, 0.62, 1.3) * 0.68
end

--[[ The middle of the left edge of a picture. Orders -2 to 1 go down the left side, and 2 to 4
     down the right, level with the first three. The starter bundle goes under those. ]]
function StoreKit.IconSpot(order: number, size: number): UDim2
	if order >= 2 then
		return UDim2.new(1, -22 - math.round(84 * size), 0.5, math.round((order - 3.5) * 132 * size))
	end
	return UDim2.new(0, 22, 0.5, math.round((order + 0.5) * 132 * size))
end

local function stepIcons()
	local size = StoreKit.IconSize()
	local here, busy = StoreKit.OnIsland(), CameraController.IsFree()
	local models = ReplicatedStorage:FindFirstChild("PetModels") and game:IsLoaded()
	for _, icon in ipairs(icons) do
		local small = not here and icon.Run ~= nil and icon.Run()
		icon.Button.Visible = not busy and (here or small)
		if icon.Button.Visible then
			icon.Fit.Scale = if here then size else size * 0.9
			icon.Button.Position = if here then StoreKit.IconSpot(icon.Order, size) else UDim2.new(0, 22, 0.5, 0)
			if not icon.Pictured and models then
				icon.Pictured = true
				if string.find(icon.Model, "^Charm") then
					StoreKit.Trinket(icon.Model, icon.Button, UDim2.new(1, -8, 1, -8), UDim2.fromOffset(4, 4))
				else
					StoreKit.Picture(icon.Model, icon.Button, UDim2.new(1, -8, 1, -8), UDim2.fromOffset(4, 4), 2.3)
				end
			end
			local words = icon.Badge()
			icon.Dot.Visible, icon.Dot.Text = words ~= nil, words or ""
		end
	end
end

--========================================================================

local FRAME_PIXELS = 220000 -- of pictures redrawn in one frame
local turn = 0
local started = false

function StoreKit.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState
	runState = ReplicatedStorage:WaitForChild("RunState")
	gui = Create.new("ScreenGui", {
		Name = "Store", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 9, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	}) :: ScreenGui
	local top = Create.new("ScreenGui", {
		Name = "StoreTop", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 20, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui"),
	})
	toast = Create.new("TextLabel", {
		Name = "Toast", AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 46), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.1),
		BackgroundColor3 = Theme.Color.Backdrop, BackgroundTransparency = 0.08, BorderSizePixel = 0, Font = Theme.Font.Bold, TextSize = 19, Text = "", Visible = false, Parent = top,
	}, {
		Create.Corner(UDim.new(1, 0)), Create.Stroke(Theme.Color.Divider, 2), Create.new("UIScale"),
		Create.Padding(0, { PaddingLeft = UDim.new(0, 24), PaddingRight = UDim.new(0, 24) }),
	}) :: TextLabel
	modal = Create.new("TextButton", { Name = "Modal", Modal = true, Visible = false, Text = "", BackgroundTransparency = 1, Size = UDim2.fromOffset(1, 1), Parent = top }) :: TextButton

	local function finished(bought: boolean)
		if modal.Visible then
			modal.Visible = false
			CameraController.SetFree(open ~= nil)
			if bought then
				StoreKit.Sound("LevelUp", 1)
			end
		end
	end
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(who, _, bought)
		if who == player then
			finished(bought)
		end
	end)
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, bought)
		if userId == player.UserId then
			finished(bought)
			if bought and RunService:IsStudio() then
				task.spawn(StoreKit.Ask, "TestPaid", productId) -- see ShopService: a Team Test loses the receipt
			end
		end
	end)
	;(Remotes.Get("Notify") :: RemoteEvent).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and payload.Kind == "Shop" then
			StoreKit.Toast(payload.Message, StoreKit.Gold)
			StoreKit.Sound("LevelUp", 1.2, 0.6)
		end
	end)
	client.ProfileChanged:Connect(function()
		if open then
			open.Draw()
		end
	end)
	;(Workspace.CurrentCamera :: Camera):GetPropertyChangedSignal("ViewportSize"):Connect(function()
		for _, window in ipairs(windows) do
			window.Fit.Scale = fitOf(window)
		end
	end)
	-- Nobody wants to start a run behind a window.
	RunPhase.Changed(player, function()
		StoreKit.Show(nil)
	end)
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		if toast.Visible and now - toastAt > 2.8 then
			toast.Visible = false
		end
		-- Roblox only redraws so much of these in a frame, and what is over that waits its turn, which
		-- shows as a stutter. So a window with more than that takes turns by itself, evenly.
		turn += 1
		local seen, across = {}, 0
		for i = #swaying, 1, -1 do
			local one = swaying[i]
			if not one.Model.Parent then
				table.remove(swaying, i)
			elseif (open and one.View:IsDescendantOf(open.Panel)) or not open then
				local size = one.View.AbsoluteSize
				across += size.X * size.Y
				table.insert(seen, one)
			end
		end
		local turns = if open then math.clamp(math.ceil(across / FRAME_PIXELS), 1, 3) else 1
		for i, one in ipairs(seen) do
			if (i + turn) % turns == 0 then
				one.Model:PivotTo(one.At * CFrame.Angles(0, math.sin(now * 1.1 + one.Seed) * 0.4, 0))
			end
		end
	end)
	task.spawn(function()
		while true do
			if open and not open.Anywhere and not StoreKit.OnIsland() then
				StoreKit.Show(nil)
			end
			if open then
				open.Coins.Text = StoreKit.Comma(StoreKit.Purse()) .. " coins"
			end
			stepIcons()
			task.wait(0.2)
		end
	end)
end

return StoreKit
