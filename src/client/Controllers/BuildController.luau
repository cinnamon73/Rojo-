--!strict
--[[
	BuildController — everything you carry, on one page, while you hold Tab.

	The fight screen shows only what you need that second, so this is where the rest
	lives: your class, guns and what they evolve into, spells, upgrades, pacts and
	relics. The fight goes on behind it, and the mouse stays with your guns.

	Hold Tab, or down on the D-pad. On a touch screen a tap opens and shuts it.
	Tab is Roblox's own player list otherwise, which GunController turns off, so the
	page names who is with you too.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")
local Create = require(Modules:WaitForChild("UI").Create)
local Theme = require(Modules.UI.Theme)
local Worn = require(Modules.UI.Worn)
local ClassConfig = require(Config.ClassConfig)
local EvolutionConfig = require(Config.EvolutionConfig)
local GunConfig = require(Config.GunConfig)
local PactConfig = require(Config.PactConfig)
local PowerConfig = require(Config.PowerConfig)
local RelicConfig = require(Config.RelicConfig)
local UpgradeConfig = require(Config.UpgradeConfig)

local player = Players.LocalPlayer

local BuildController = {}

local LOOK = Theme.Worn
local RIGHT = Enum.TextXAlignment.Right
local WIDE, TALL = 1500, 820
-- A short list is drawn larger, down to this height, so a phone can read it.
local SHORTEST = 560
-- Past this many upgrades they go side by side.
local ONE_COLUMN = 14

local client: any = nil
local runState: Instance
local page: Frame -- the dark over the fight
local sheet: Frame -- what is written on it
local holder: Frame
local fit: UIScale

function BuildController.IsOpen(): boolean
	return page ~= nil and page.Visible
end

--[[ What a gun you own is on its way to. ]]
local function pathOf(gun: any, loadout: any): string
	local evolution = EvolutionConfig.For(gun.Id)
	if not evolution or ClassConfig.Rule(loadout, "Cursed") or not EvolutionConfig.CanReach(gun.Mark, loadout) then
		return ""
	end
	local needed = EvolutionConfig.MarkFor(loadout)
	local has, marked = EvolutionConfig.HasNeed(evolution, loadout), gun.Mark >= needed
	if has and marked then
		return "Ready to become " .. evolution.Name
	elseif has then
		return string.format("Mark %d becomes %s", needed, evolution.Name)
	elseif marked then
		return string.format("%s makes it %s", EvolutionConfig.NeedName(evolution), evolution.Name)
	end
	return string.format("Mark %d and %s make it %s", needed, EvolutionConfig.NeedName(evolution), evolution.Name)
end

local function draw()
	sheet:ClearAllChildren()
	local lowest = SHORTEST
	local loadout = client.Loadout

	-- Writes down a column. Returns a function that adds one line under the last.
	local function column(x: number, width: number)
		local y = 0
		return function(message: string, size: number, color: Color3, lines: number?, aside: string?)
			local tall = math.ceil(size * 1.2) * (lines or 1)
			Worn.Line("Line", sheet, UDim2.fromOffset(width, tall), UDim2.fromOffset(x, y), size, {
				Text = message, TextColor3 = color, TextWrapped = lines ~= nil, TextYAlignment = Enum.TextYAlignment.Top,
			})
			if aside then
				Worn.Line("Aside", sheet, UDim2.fromOffset(width, tall), UDim2.fromOffset(x, y), size, {
					Text = aside, TextColor3 = LOOK.Dim, TextXAlignment = RIGHT, TextYAlignment = Enum.TextYAlignment.Top,
				})
			end
			y += tall + 4
			lowest = math.max(lowest, y)
		end, function(gap: number)
			y += gap
		end
	end

	-- Left: who you are, and what you have promised.
	local add, skip = column(0, 420)
	local class = ClassConfig.Get(loadout.Class)
	add(if class then class.Name else "No class yet", 54, LOOK.Bright)
	add(string.format("Level %d", runState:GetAttribute("Level") or 1), 26, LOOK.Dim)
	if class then
		skip(8)
		add(class.Status(client.Stats, loadout), 26, LOOK.Bone)
		add(class.Passive, 21, LOOK.Dim, 4)
		for _, bond in ipairs(ClassConfig.Bonds(loadout)) do
			add(bond.Says, 21, if bond.On then bond.Color else LOOK.Metal, if #bond.Says > 44 then 2 else 1)
		end
		skip(8)
		add(class.Ability.Name, 26, LOOK.Bone)
		add(class.Ability.Blurb, 21, LOOK.Dim, 3)
	end
	for _, id in ipairs(loadout.Pacts or {}) do
		local pact = PactConfig.Get(id)
		if pact then
			skip(8)
			add(pact.Name, 26, LOOK.Ember, nil, "Pact")
			add(pact.Blurb, 21, LOOK.Dim, 3)
		end
	end
	for _, id in ipairs(loadout.Relics or {}) do
		local relic = RelicConfig.Get(id)
		if relic then
			skip(8)
			add(relic.Name, 26, LOOK.Gold, nil, "Relic")
			add(relic.Short, 21, LOOK.Dim, 2)
		end
	end

	-- Middle: what you fight with.
	add, skip = column(490, 500)
	local first = GunConfig.Get(class and class.Gun)
	add(if first and first.Book then "Books" elseif first and first.Melee then "Weapon" else "Guns", 34, LOOK.Bright)
	for _, owned in ipairs(loadout.Guns) do
		add(GunConfig.NameOf(owned.Id, owned.Element), 27, LOOK.Bone, nil, "Mark " .. owned.Mark)
		local path = pathOf(owned, loadout)
		if path ~= "" then
			add(path, 20, if string.sub(path, 1, 5) == "Ready" then LOOK.Gold else LOOK.Dim)
		end
	end
	if #loadout.Powers > 0 then
		skip(14)
		add("Spells and arms", 34, LOOK.Bright)
		for _, owned in ipairs(loadout.Powers) do
			local power = PowerConfig.Get(owned.Id)
			if power then
				add(power.Name, 27, LOOK.Bone, nil, "Mark " .. owned.Mark)
			end
		end
	end

	-- Right: upgrades, in the order they are always listed.
	local held = {}
	for _, upgrade in ipairs(UpgradeConfig.List) do
		local count = loadout.Upgrades[upgrade.Id] or 0
		if count > 0 then
			local most = ClassConfig.MaxOf(loadout, upgrade)
			table.insert(held, { Name = upgrade.Name, Count = if most < math.huge then string.format("%d of %d", count, most) else tostring(count) })
		end
	end
	add, skip = column(1060, 440)
	add("Upgrades", 34, LOOK.Bright)
	if #held <= ONE_COLUMN then
		for _, upgrade in ipairs(held) do
			add(upgrade.Name, 27, LOOK.Bone, nil, upgrade.Count)
		end
	else
		local second = column(1290, 210)
		second("", 34, LOOK.Bright)
		local first = column(1060, 210)
		first("", 34, LOOK.Bright)
		for index, upgrade in ipairs(held) do
			local side = if index % 2 == 1 then first else second
			side(upgrade.Name, 21, LOOK.Bone, nil, (string.gsub(upgrade.Count, " of ", "/")))
		end
	end

	lowest = math.min(lowest, TALL)
	holder.Size = UDim2.fromOffset(WIDE, lowest)
	local screen = (page.Parent :: ScreenGui).AbsoluteSize
	fit.Scale = math.clamp(math.min(screen.X / (WIDE + 100), screen.Y / (lowest + 110)), 0.3, 1.25)

	local friends = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player then
			table.insert(friends, other.DisplayName)
		end
	end
	if #friends > 0 then
		Worn.Line("Friends", sheet, UDim2.fromOffset(440, 60), UDim2.new(0, 1060, 1, 10), 24, {
			Text = "With you: " .. table.concat(friends, ", "), TextColor3 = LOOK.Dim, TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Bottom,
		})
	end
end

local function show(open: boolean)
	if page.Visible == open then
		return
	end
	page.Visible = open
	if open then
		draw()
	else
		sheet:ClearAllChildren()
	end
end

local started = false

function BuildController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState
	runState = ReplicatedStorage:WaitForChild("RunState")

	local gui = Create.new("ScreenGui", {
		Name = "Build", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 6,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}) :: ScreenGui
	page = Create.new("Frame", {
		Name = "Page", Size = UDim2.fromScale(1, 1), BackgroundColor3 = LOOK.Pit, BackgroundTransparency = 0.18,
		BorderSizePixel = 0, Visible = false, Parent = gui,
	}) :: Frame
	fit = Create.new("UIScale", { Name = "Fit" }) :: UIScale
	-- The scale sits outside the page's own box, which is wiped on every draw.
	holder = Create.new("Frame", {
		Name = "Holder", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(WIDE, TALL), BackgroundTransparency = 1, Parent = page,
	}, { fit }) :: Frame
	sheet = Create.new("Frame", { Name = "Written", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = holder }) :: Frame

	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		local press = Create.new("TextButton", {
			Name = "Open", Text = "Build", Font = LOOK.Font, TextSize = 22, TextColor3 = LOOK.Bone, TextStrokeTransparency = 0.35,
			BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -30, 0, 124),
			Size = UDim2.fromOffset(84, Theme.Layout.MinTouchPx), ZIndex = 2, Parent = gui,
		}) :: TextButton
		press.Activated:Connect(function()
			show(not page.Visible)
		end)
	end

	local playerGui = player:WaitForChild("PlayerGui")
	local old = playerGui:FindFirstChild("Build")
	if old then
		old:Destroy()
	end
	gui.Parent = playerGui

	local function isKey(input: InputObject): boolean
		return input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.DPadDown
	end
	UserInputService.InputBegan:Connect(function(input: InputObject, typing: boolean)
		if isKey(input) and not typing and not UserInputService:GetFocusedTextBox() then
			show(true)
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if isKey(input) then
			show(false)
		end
	end)
	-- Alt and Tab leaves the game with Tab still down, as far as we are told.
	UserInputService.WindowFocusReleased:Connect(function()
		show(false)
	end)
	local function redraw()
		if page.Visible then
			draw()
		end
	end
	client.LoadoutChanged:Connect(redraw)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(redraw)
	runState:GetAttributeChangedSignal("Level"):Connect(redraw)
end

return BuildController
