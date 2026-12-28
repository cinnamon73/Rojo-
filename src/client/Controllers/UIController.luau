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

local Modules = ReplicatedStorage:WaitForChild("Modules")
local UIModules = Modules:WaitForChild("UI")

local Create = require(UIModules.Create)
local Theme = require(UIModules.Theme)
local Worn = require(UIModules.Worn)
local Logger = require(Modules.Logger)
local Progression = require(Modules.Progression)

local log = Logger.new("UIController")
local player = Players.LocalPlayer

local UIController = {}

local screenGui: ScreenGui? = nil
local scale: UIScale? = nil
local coins: TextLabel? = nil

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

	-- Kills pay coins and they are saved between runs. There is nothing to spend
	-- them on in a fight, so they only show on the island.
	coins = Worn.Line("Coins", root, UDim2.fromOffset(300, 34), UDim2.fromOffset(24, 10), 28, {
		TextColor3 = Theme.Worn.Gold, Visible = false,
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

	if coins and profile.Currency then
		coins.Text = Progression.FormatNumber(profile.Currency.Coins or 0) .. " coins"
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

	-- On its own, so nothing after this waits for the server.
	task.spawn(function()
		local runState = ReplicatedStorage:WaitForChild("RunState")
		local function onPhase()
			if coins then
				coins.Visible = runState:GetAttribute("Phase") == "Lobby"
			end
		end
		runState:GetAttributeChangedSignal("Phase"):Connect(onPhase)
		onPhase()
	end)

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
