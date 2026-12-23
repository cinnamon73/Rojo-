--!strict
--[[
	UIController — the persistent HUD.

	Everything reads from the replicated profile view and updates when the
	server pushes a change. Only coins live here now; everything about the run
	in progress is drawn by RunHudController.

	Responsiveness is handled with a single UIScale driven by viewport width
	rather than per-element scale rules. One knob, predictable everywhere, and
	touch targets stay above the minimum because the base sizes already clear it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local UIModules = Modules:WaitForChild("UI")

local Create = require(UIModules.Create)
local Theme = require(UIModules.Theme)
local Logger = require(Modules.Logger)
local Progression = require(Modules.Progression)

local log = Logger.new("UIController")
local player = Players.LocalPlayer

local UIController = {}

local screenGui: ScreenGui? = nil
local scale: UIScale? = nil

-- Live references to the bits that change every profile push.
local bindings: { [string]: TextLabel } = {}

--========================================================================
-- Components
--========================================================================

--[[
	A stat pill: coloured dot, name, value. The value label is registered in
	`bindings` under `key` so updates are a table lookup rather than a search.
]]
local function StatPill(key: string, label: string, accent: Color3, order: number): Frame
	local value = Create.Label("0", {
		Name = "Value",
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Body,
		TextColor3 = Theme.Color.Text,
		Size = UDim2.new(1, -58, 1, 0),
		Position = UDim2.fromOffset(50, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	bindings[key] = value

	return Create.Panel({
		Name = key,
		Size = UDim2.fromOffset(178, 34),
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.08,
		LayoutOrder = order,
	}, {
		Create.new("Frame", {
			Name = "Dot",
			Size = UDim2.fromOffset(8, 8),
			Position = UDim2.new(0, 12, 0.5, -4),
			BackgroundColor3 = accent,
			BorderSizePixel = 0,
		}, {
			Create.Corner(Theme.Radius.Pill),
		}),

		Create.Label(label, {
			Name = "Label",
			Font = Theme.Font.Medium,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Color.TextMuted,
			Size = UDim2.new(0, 80, 1, 0),
			Position = UDim2.fromOffset(28, 0),
		}),

		value,
	})
end

--========================================================================
-- Layout
--========================================================================

local function build(): ScreenGui
	local gui = Create.new("ScreenGui", {
		Name = "HUD",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		IgnoreGuiInset = false,
	}) :: ScreenGui

	local root = Create.new("Frame", {
		Name = "Root",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = gui,
	}) :: Frame

	scale = Create.new("UIScale", { Scale = 1, Parent = root }) :: UIScale

	local margin = Theme.Layout.HUDMargin

	--[[
		One readout: coins. Kills pay them and they are saved between runs.
	]]
	Create.new("Frame", {
		Name = "TopLeft",
		Size = UDim2.fromOffset(178, 40),
		-- Under the minimap.
		Position = UDim2.fromOffset(margin, 200),
		BackgroundTransparency = 1,
		Parent = root,
	}, {
		Create.ListLayout(Enum.FillDirection.Vertical, Theme.Spacing.S),
		StatPill("Coins", "Coins", Theme.Color.Coins, 1),
	})

	return gui
end

--========================================================================
-- Binding
--========================================================================

--[[
	Pushes profile values into the HUD. Tolerant of a partial profile: this can
	fire before later phases have populated their sections.
]]
function UIController.Render(profile: any)
	if not profile or not screenGui then
		return
	end

	-- Coins is the only live binding left. Level and XP went with levelling.
	local coins = bindings.Coins
	if coins and profile.Currency then
		coins.Text = Progression.FormatNumber(profile.Currency.Coins or 0)
	end
end

--[[ Single responsive knob: shrink the whole HUD on narrow viewports. ]]
local function updateScale()
	local gui = screenGui
	if not gui or not scale then
		return
	end

	local width = gui.AbsoluteSize.X
	if width <= 0 then
		return
	end

	scale.Scale = if width >= Theme.Layout.CompactBreakpointPx
		then 1
		else math.clamp(width / Theme.Layout.CompactBreakpointPx, 0.72, 1)
end

local started = false

function UIController.Start(client: any)
	if started then
		return
	end
	started = true

	local playerGui = player:WaitForChild("PlayerGui")

	-- Replace rather than duplicate: a Rojo sync during a live session can run
	-- this twice, and two HUDs stacked is a confusing bug to chase.
	local existing = playerGui:FindFirstChild("HUD")
	if existing then
		existing:Destroy()
	end

	local gui = build()
	gui.Parent = playerGui
	screenGui = gui

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
	updateScale()

	if client then
		client.ProfileChanged:Connect(UIController.Render)
		if client.Profile then
			UIController.Render(client.Profile)
		end
	end

	log:Info("HUD ready")
end



--[[ The HUD's root frame, for controllers that need to parent into it. ]]
function UIController.GetRoot(): Frame?
	if not screenGui then
		return nil
	end
	return screenGui:FindFirstChild("Root") :: Frame?
end

return UIController
