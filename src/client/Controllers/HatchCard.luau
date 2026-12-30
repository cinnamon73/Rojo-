--!strict
--[[
	HatchCard — the card on the egg you are standing at: open one, open three, and
	automatic. HatcheryController says which egg and what to write on it, and gets the
	presses back. The last two are gamepasses, and are padlocked until you own them.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UIModules = game:GetService("ReplicatedStorage"):WaitForChild("Modules"):WaitForChild("UI")
local Create = require(UIModules.Create)
local Theme = require(UIModules.Theme)

local PetController = require(script.Parent.PetController)

local HatchCard = {}

export type Tile = { Title: string, Below: string, Color: Color3, Locked: boolean, On: boolean, Dull: boolean }

local TILE = Vector2.new(148, 142)
local VIEW = 72 -- the picture on each: the egg you are at, three of it, or it with arrows round it
local GAP = 10
local EDGE = 12
local HEAD = 16 -- the keys stick out over the tiles
local WIDE, TALL = TILE.X * 3 + GAP * 2 + EDGE * 2, TILE.Y + EDGE * 2 + HEAD
local LINE = 30 -- for the message under it
local GOLD = Color3.fromRGB(255, 206, 84)

HatchCard.Kinds = { "One", "Three", "Auto" }
local KEYS = {
	{ Key = Enum.KeyCode.E, Pad = Enum.KeyCode.ButtonX, Name = "E", PadName = "X" },
	{ Key = Enum.KeyCode.R, Pad = Enum.KeyCode.ButtonY, Name = "R", PadName = "Y" },
	{ Key = Enum.KeyCode.T, Pad = Enum.KeyCode.ButtonB, Name = "T", PadName = "B" },
}

local gui: ScreenGui
local all: Frame
local scale: UIScale
local card: Frame
local edge: UIStroke
local message: TextLabel
local tiles: { any } = {}
local shownAt: BasePart? = nil
local pictured: string? = nil -- the egg in the pictures
local drawnAt = 0
local press: (string) -> ()

local function label(parent: Instance, y: number, tall: number, size: number, font: Enum.Font): TextLabel
	return Create.new("TextLabel", {
		Size = UDim2.new(1, -8, 0, tall), Position = UDim2.fromOffset(4, y), BackgroundTransparency = 1, Font = font,
		TextSize = size, TextColor3 = Theme.Color.Text, Text = "", Parent = parent,
	}) :: TextLabel
end

--[[ Dips like a real key, whichever way it was pressed. ]]
local function pushed(index: number)
	local tile = tiles[index]
	tile.Scale.Scale = 0.9
	TweenService:Create(tile.Scale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	press(HatchCard.Kinds[index])
end

--[[ An arrow that goes a third of the way round, as blocks. Two make a pair. ]]
local function arrow(view: ViewportFrame, turn: number, list: { any })
	local function piece(class: string, size: Vector3, rest: CFrame)
		local part = Instance.new(class) :: BasePart
		part.Size, part.Color, part.Material, part.Anchored = size, GOLD, Enum.Material.SmoothPlastic, true
		part.Parent = view
		table.insert(list, { Part = part, Rest = CFrame.Angles(0, 0, turn) * rest })
	end
	local radius, wide = 2.7, 0.62
	local step = math.rad(14)
	for i = 0, 7 do
		local angle = i * step
		piece("Part", Vector3.new(wide, radius * step * 1.12, 0.4), CFrame.Angles(0, 0, angle) * CFrame.new(radius, 0, 0))
	end
	-- Two wedges back to back make the point.
	local tip = CFrame.Angles(0, 0, 8 * step) * CFrame.new(radius, 0.4, 0) * CFrame.fromMatrix(Vector3.zero, -Vector3.zAxis, Vector3.xAxis, -Vector3.yAxis)
	for _, side in ipairs({ 0, math.pi }) do
		piece("WedgePart", Vector3.new(0.4, 0.85, 1.3), tip * CFrame.Angles(0, 0, side) * CFrame.new(0, 0.425, 0))
	end
end

--[[ Puts the egg you are at in all three pictures. ]]
local function picture(eggModel: string)
	for index, tile in ipairs(tiles) do
		local view: ViewportFrame = tile.View
		view:ClearAllChildren()
		tile.Eggs, tile.Arrows = {}, {}
		local camera = Instance.new("Camera")
		camera.FieldOfView = 20
		-- Eggs look along -Z.
		camera.CFrame = CFrame.lookAt(Vector3.new(0, 2.6, if index == 3 then -19.5 else -14.5), Vector3.new(0, 1.85, 0))
		camera.Parent = view
		view.CurrentCamera = camera
		local places = if index == 2
			then { CFrame.new(0, 0, -0.8), CFrame.new(-2.3, 0, 1.2) * CFrame.Angles(0, 0.25, 0.14), CFrame.new(2.3, 0, 1.2) * CFrame.Angles(0, -0.25, -0.14) }
			else { CFrame.identity }
		for _, at in ipairs(places) do
			local model, list = PetController.Copy(eggModel, 1)
			if model then
				model.Parent = view
				table.insert(tile.Eggs, { At = at, Pieces = list })
			end
		end
		if index == 3 then
			arrow(view, 0, tile.Arrows)
			arrow(view, math.pi, tile.Arrows)
		end
	end
end

--[[ The eggs rock a little, one after another, and the arrows go round while it is on. ]]
local function animate(tile: any, index: number, on: boolean, now: number, dt: number)
	for i, egg in ipairs(tile.Eggs) do
		local beat = (now + index * 0.5 + i * 0.35) % 2.6
		local rock = if on then math.sin(now * 16) * 0.1 elseif beat < 0.7 then math.sin(beat * 20) * 0.12 * (1 - beat / 0.7) else 0
		for _, piece in ipairs(egg.Pieces) do
			piece.Part.CFrame = egg.At * CFrame.Angles(0, 0, rock) * piece.Rest
		end
	end
	if #tile.Arrows > 0 then
		tile.Turn += dt * (if on then 3.4 else 0.35)
		for _, piece in ipairs(tile.Arrows) do
			piece.Part.Color = if on then Color3.new(1, 1, 1) else GOLD
			piece.Part.CFrame = CFrame.new(0, 1.75, 1) * CFrame.Angles(0, 0, tile.Turn) * piece.Rest
		end
	end
end

local function build()
	gui = Create.new("ScreenGui", {
		Name = "HatchCard", ResetOnSpawn = false, Enabled = false, IgnoreGuiInset = true, DisplayOrder = 5,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	}) :: ScreenGui
	all = Create.new("Frame", {
		Name = "All", Size = UDim2.fromOffset(WIDE, TALL + LINE), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 1, Parent = gui,
	}) :: Frame
	scale = Create.new("UIScale", { Parent = all }) :: UIScale
	edge = Create.Stroke(Theme.Color.Text, 2, 0.15)
	card = Create.new("Frame", {
		Name = "Card", Size = UDim2.fromOffset(WIDE, TALL), BackgroundColor3 = Theme.Color.Backdrop, BackgroundTransparency = 0.12,
		BorderSizePixel = 0, Parent = all,
	}, { Create.Corner(UDim.new(0, 18)), edge }) :: Frame
	for index, key in ipairs(KEYS) do
		local stroke = Create.Stroke(Theme.Color.Divider, 2)
		local shade = Create.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 160)) })
		local button = Create.new("TextButton", {
			Name = HatchCard.Kinds[index], Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0,
			Size = UDim2.fromOffset(TILE.X, TILE.Y), BackgroundColor3 = Theme.Color.PanelRaised, Parent = card,
			Position = UDim2.fromOffset(EDGE + TILE.X / 2 + (index - 1) * (TILE.X + GAP), EDGE + HEAD + TILE.Y / 2),
		}, { Create.Corner(UDim.new(0, 12)), stroke, shade }) :: TextButton
		local pop = Create.new("UIScale", { Parent = button }) :: UIScale
		-- A key cap: a dark side with a bright top sitting a little higher.
		local side = Create.new("Frame", {
			Name = "Key", Size = UDim2.fromOffset(38, 38), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -20),
			BackgroundColor3 = Color3.fromRGB(132, 138, 158), BorderSizePixel = 0, ZIndex = 3, Parent = button,
		}, { Create.Corner(UDim.new(0, 9)) })
		local cap = Create.new("TextLabel", {
			Name = "Cap", Size = UDim2.new(1, 0, 1, -5), BackgroundColor3 = Theme.Color.Text, BorderSizePixel = 0, ZIndex = 4,
			Font = Theme.Font.Display, TextSize = 21, TextColor3 = Theme.Color.Backdrop, Text = key.Name, Parent = side,
		}, { Create.Corner(UDim.new(0, 9)) }) :: TextLabel
		local view = Create.new("ViewportFrame", {
			Name = "View", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, VIEW), Position = UDim2.fromOffset(0, 19),
			Ambient = Color3.fromRGB(190, 190, 205), LightColor = Color3.new(1, 1, 1), LightDirection = Vector3.new(0.5, -0.8, 1), Parent = button,
		}) :: ViewportFrame
		tiles[index] = {
			View = view, Eggs = {}, Arrows = {}, Turn = 0,
			Button = button, Scale = pop, Stroke = stroke, Side = side, Cap = cap,
			Title = label(button, 90, 26, 21, Theme.Font.Display), Below = label(button, 115, 20, 16, Theme.Font.Bold),
		}
		button.Activated:Connect(function()
			pushed(index)
		end)
	end
	message = Create.new("TextLabel", {
		Name = "Message", Size = UDim2.fromOffset(0, LINE - 6), AutomaticSize = Enum.AutomaticSize.X, AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(WIDE / 2, TALL + 6), BackgroundColor3 = Theme.Color.Backdrop, BackgroundTransparency = 0.12, BorderSizePixel = 0,
		Font = Theme.Font.Bold, TextSize = 16, TextColor3 = Theme.Color.Text, Text = "", Visible = false, Parent = all,
	}, { Create.Corner(UDim.new(1, 0)), Create.Padding(0, { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }) }) :: TextLabel
end

local function bind(on: boolean)
	for index, key in ipairs(KEYS) do
		local name = "RNGA_Hatch" .. index
		if on then
			-- Over the guns, so R and T do not also reload and fire while you are here.
			ContextActionService:BindActionAtPriority(name, function(_, state)
				if state == Enum.UserInputState.Begin then
					pushed(index)
				end
				return Enum.ContextActionResult.Sink
			end, false, Enum.ContextActionPriority.High.Value + 5, key.Key, key.Pad)
		else
			ContextActionService:UnbindAction(name)
		end
	end
end

--[[ Shows it at an egg, or puts it away with nil. Call every frame; it is cheap. ]]
function HatchCard.Show(root: BasePart?, color: Color3?, eggModel: string?)
	local camera = Workspace.CurrentCamera
	local size = if camera then camera.ViewportSize else Vector2.new(1600, 900)
	local fit = math.clamp(size.Y / 1000, 0.5, 1.2)
	if root and camera then
		-- Stays with the egg, and wholly on the screen.
		local at = camera:WorldToViewportPoint(root.Position - Vector3.new(0, 2.5, 0))
		local halfX, halfY = WIDE * fit / 2 + 10, (TALL + LINE) * fit / 2 + 10
		all.Position = UDim2.fromOffset(math.clamp(at.X, halfX, math.max(size.X - halfX, halfX)), math.clamp(at.Y, halfY, math.max(size.Y - halfY, halfY)))
	end
	if root == shownAt then
		return
	end
	if (root ~= nil) ~= (shownAt ~= nil) then
		bind(root ~= nil)
	end
	shownAt = root
	gui.Enabled = root ~= nil
	if root and color then
		edge.Color = color
		if eggModel and eggModel ~= pictured then
			pictured = eggModel
			picture(eggModel)
		end
		scale.Scale = fit * 0.6
		TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = fit }):Play()
	end
end

function HatchCard.Draw(list: { Tile }, words: string?, wordColor: Color3?, now: number)
	local kind = UserInputService:GetLastInputType()
	local pad = string.find(kind.Name, "Gamepad", 1, true) ~= nil
	local touch = kind == Enum.UserInputType.Touch
	local dt = math.min(now - drawnAt, 0.1)
	drawnAt = now
	for index, tile in ipairs(tiles) do
		local new = list[index]
		animate(tile, index, new.On, now, dt)
		tile.View.ImageColor3 = if new.Dull or new.Locked then Color3.fromRGB(150, 150, 165) else Color3.new(1, 1, 1)
		tile.Title.Text = new.Title
		tile.Below.Text = if new.Locked then "🔒 " .. new.Below else new.Below
		tile.Below.TextColor3 = if new.Locked then GOLD else new.Color
		tile.Title.TextTransparency = if new.Dull then 0.45 else 0
		tile.Below.TextTransparency = if new.Dull then 0.45 else 0
		tile.Button.BackgroundColor3 = if new.On then Theme.Color.Positive:Lerp(Theme.Color.PanelRaised, 0.45)
			elseif new.Locked then Theme.Color.Panel
			else edge.Color:Lerp(Theme.Color.PanelRaised, 0.68)
		tile.Stroke.Color = if new.On then Theme.Color.Positive:Lerp(Color3.new(1, 1, 1), 0.3 + 0.3 * math.sin(now * 6))
			elseif new.Locked then GOLD:Lerp(Theme.Color.Panel, 0.55)
			else edge.Color:Lerp(Theme.Color.PanelRaised, 0.3)
		tile.Side.Visible = not touch
		tile.Cap.Text = if pad then KEYS[index].PadName else KEYS[index].Name
	end
	message.Visible = words ~= nil
	if words then
		message.Text = words
		message.TextColor3 = wordColor or Theme.Color.Text
	end
end

function HatchCard.Start(onPress: (string) -> ())
	press = onPress
	build()
end

return HatchCard
