--!strict
--[[
	Worn — the pieces of the fight screen: a line of lettering, a thin bar with
	pointed ends, and the sheet they are laid out on. Colours are Theme.Worn.

	Everything on a sheet is placed in pixels as if the screen were 1920 by 1080;
	one UIScale fits it to the real one.
]]

local GuiService = game:GetService("GuiService")

local Create = require(script.Parent.Create)
local Theme = require(script.Parent.Theme)

local Worn = {}

local LOOK = Theme.Worn
-- Any smaller and the lettering cannot be read on a phone.
local SMALLEST, LARGEST = 0.6, 1.6

--[[
	A frame that fills the screen whatever its scale. `changed` runs now and on
	every resize with the sheet's width in its own pixels, and how far down it is
	clear of Roblox's own buttons.
]]
function Worn.Sheet(gui: ScreenGui, changed: ((width: number, top: number) -> ())?): Frame
	local fit = Create.new("UIScale", { Name = "Fit" }) :: UIScale
	local sheet = Create.new("Frame", {
		Name = "Sheet", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = gui,
	}, { fit }) :: Frame
	local function resize()
		local size = gui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local scale = math.clamp(math.min(size.X / 1920, size.Y / 1080), SMALLEST, LARGEST)
		fit.Scale = scale
		sheet.Size = UDim2.fromScale(1 / scale, 1 / scale)
		if changed then
			changed(size.X / scale, GuiService:GetGuiInset().Y / scale)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	resize()
	return sheet
end

function Worn.Line(name: string, parent: Instance, size: UDim2, position: UDim2, textSize: number, props: any?): TextLabel
	local merged: any = {
		Name = name, Size = size, Position = position, TextSize = textSize, Font = LOOK.Font,
		TextColor3 = LOOK.Bone, TextStrokeTransparency = 0.35, Parent = parent,
	}
	for key, value in pairs(props or {}) do
		merged[key] = value
	end
	return Create.Label("", merged)
end

--[[ Returns the bar, and the fill, to be resized by scale. The fill's colour can be changed. ]]
function Worn.Bar(name: string, parent: Instance, width: number, height: number, position: UDim2, color: Color3): (Frame, Frame)
	local holder = Create.new("Frame", {
		Name = name, Size = UDim2.fromOffset(width, height), Position = position, BackgroundTransparency = 1, Parent = parent,
	}) :: Frame
	local tip = height * 0.8 + 2
	for side = 0, 1 do
		Create.new("Frame", {
			Name = "Tip", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(side, if side == 0 then -3 else 3, 0.5, 0),
			Size = UDim2.fromOffset(tip, tip), Rotation = 45, BackgroundColor3 = LOOK.Dark, BorderSizePixel = 0, Parent = holder,
		}, { Create.Stroke(LOOK.Metal, 1.5) })
	end
	Create.new("Frame", {
		Name = "Casing", Size = UDim2.new(1, 6, 1, 6), Position = UDim2.fromOffset(-3, -3), ZIndex = 2,
		BackgroundColor3 = LOOK.Dark, BorderSizePixel = 0, Parent = holder,
	}, { Create.Stroke(LOOK.Metal, 1.5) })
	local fill = Create.new("Frame", {
		Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, BorderSizePixel = 0,
	}, {
		-- Two flat tones, light over dark.
		Create.new("UIGradient", { Rotation = 90, Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)), ColorSequenceKeypoint.new(0.45, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.46, Color3.new(0.68, 0.66, 0.66)), ColorSequenceKeypoint.new(1, Color3.new(0.68, 0.66, 0.66)),
		}) }),
	}) :: Frame
	Create.new("Frame", {
		Name = "Pit", Size = UDim2.fromScale(1, 1), ZIndex = 3, BackgroundColor3 = LOOK.Pit, BorderSizePixel = 0, Parent = holder,
	}, { fill })
	return holder, fill
end

--[[
	A glow round the edge of the screen, thickest at the very edge, `deep` of the way in.
	Glow says how strong it is, 0 to 1.
]]
function Worn.Edges(gui: Instance, color: Color3, deep: number): { Frame }
	local edges = {}
	for i, side in ipairs({
		{ UDim2.fromScale(deep, 1), UDim2.fromScale(0, 0), 0 }, { UDim2.fromScale(deep, 1), UDim2.fromScale(1 - deep, 0), 180 },
		{ UDim2.fromScale(1, deep), UDim2.fromScale(0, 0), 90 }, { UDim2.fromScale(1, deep), UDim2.fromScale(0, 1 - deep), 270 },
	}) do
		edges[i] = Create.new("Frame", {
			Name = "Edge", Size = side[1], Position = side[2], BackgroundColor3 = color, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 3, Parent = gui,
		}, { Create.new("UIGradient", { Rotation = side[3], Transparency = NumberSequence.new(0.15, 1) }) }) :: Frame
	end
	return edges
end

function Worn.Glow(edges: { Frame }, strength: number)
	for _, edge in ipairs(edges) do
		edge.BackgroundTransparency = 1 - strength
	end
end

--[[ "THE CAMP IS OPEN" as "The Camp Is Open". This lettering is hard to read in capitals. ]]
function Worn.Calm(message: string): string
	if string.find(message, "%l") then
		return message
	end
	return (string.gsub(string.lower(message), "%a[%a']*", function(word)
		return string.upper(string.sub(word, 1, 1)) .. string.sub(word, 2)
	end))
end

return Worn
