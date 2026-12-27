--!strict
--[[
	DownController — being down, and seeing that a friend is.

	HurtService decides all of it and says so with attributes on the character;
	see there. This draws them: a countdown and a way out for you, and for a
	friend a marker that shows through walls, with them lying where they fell.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(ReplicatedStorage:WaitForChild("Config").GameConfig)
local Create = require(Modules.UI.Create)
local Remotes = require(Modules.Remotes)
local Theme = require(Modules.UI.Theme)

local player = Players.LocalPlayer
local config = GameConfig.Down

local DownController = {}

local RED = Color3.fromRGB(255, 84, 70)
local GREEN = Color3.fromRGB(110, 235, 140)
local CENTRE = Enum.TextXAlignment.Center
-- On its back, a little above the ground.
local LYING = CFrame.new(0, -2, 0) * CFrame.Angles(math.rad(84), 0, 0)

local panel: Frame
local title: TextLabel
local hint: TextLabel
local fill: Frame

type Marker = { Character: Model, Gui: BillboardGui, Text: TextLabel, Fill: Frame, Joint: Motor6D?, Rest: CFrame? }
local markers: { [Player]: Marker } = {}

--[[ Is this character down? Anything that must stop while you are asks here. ]]
function DownController.IsDown(character: Model?): boolean
	return character ~= nil and character:GetAttribute("Downed") == true
end

local function label(parent: Instance, name: string, y: number, height: number, size: number, color: Color3): TextLabel
	return Create.Label("", {
		Name = name, Size = UDim2.new(1, 0, 0, height), Position = UDim2.fromOffset(0, y), TextSize = size,
		Font = Theme.Font.Display, TextXAlignment = CENTRE, TextColor3 = color, TextStrokeTransparency = 0.4, Parent = parent,
	})
end

local function bar(parent: Instance, y: number, height: number): Frame
	local inside = Create.new("Frame", {
		Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = RED, BorderSizePixel = 0,
	}, { Create.Corner(Theme.Radius.Small) }) :: Frame
	Create.new("Frame", {
		Name = "Bar", Size = UDim2.new(1, 0, 0, height), Position = UDim2.fromOffset(0, y), BorderSizePixel = 0,
		BackgroundColor3 = Theme.Color.Backdrop, BackgroundTransparency = 0.25, Parent = parent,
	}, { Create.Corner(Theme.Radius.Small), inside })
	return inside
end

local function read(character: Model): (number, number)
	local left = ((character:GetAttribute("DownUntil") :: number?) or 0) - Workspace:GetServerTimeNow()
	return math.max(left, 0), (character:GetAttribute("Revive") :: number?) or 0
end

--[[ Being picked up fills green; otherwise red runs out. ]]
local function draw(target: Frame, left: number, revive: number)
	target.BackgroundColor3 = if revive > 0 then GREEN else RED
	target.Size = UDim2.fromScale(math.clamp(if revive > 0 then revive else left / config.Seconds, 0, 1), 1)
end

local function dropMarker(friend: Player)
	local marker = markers[friend]
	if marker then
		markers[friend] = nil
		marker.Gui:Destroy()
		if marker.Joint and marker.Joint.Parent and marker.Rest then
			marker.Joint.C0 = marker.Rest
		end
	end
end

local function addMarker(friend: Player, character: Model, root: BasePart)
	local gui = Create.new("BillboardGui", {
		Name = "DownMarker", Adornee = root, AlwaysOnTop = true, LightInfluence = 0, MaxDistance = 1000,
		Size = UDim2.fromOffset(170, 44), StudsOffsetWorldSpace = Vector3.new(0, 3, 0),
	}) :: BillboardGui
	local text = label(gui, "Text", 0, 24, 18, RED)
	local inside = bar(gui, 28, 8)
	-- Beside the character, not in it, so it never counts as part of them.
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Drawn here only. Animations use the joint's Transform, so C0 is free.
	local torso = character:FindFirstChild("LowerTorso")
	local joint = torso and torso:FindFirstChild("Root")
	local motor = if joint and joint:IsA("Motor6D") then joint else nil
	local rest = motor and motor.C0
	if motor and rest then
		motor.C0 = LYING * rest
	end
	markers[friend] = { Character = character, Gui = gui, Text = text, Fill = inside, Joint = motor, Rest = rest }
end

local function step()
	local own = player.Character
	local down = DownController.IsDown(own)
	panel.Visible = down
	if own and down then
		local left, revive = read(own)
		title.Text = if revive > 0 then "GETTING YOU UP" else string.format("YOU ARE DOWN  %d", math.ceil(left))
		title.TextColor3 = if revive > 0 then GREEN else RED
		draw(fill, left, revive)
	end

	local eye = Workspace.CurrentCamera
	for _, friend in ipairs(Players:GetPlayers()) do
		if friend ~= player then
			local character = friend.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local marker = markers[friend]
			if marker and (marker.Character ~= character or not DownController.IsDown(character)) then
				dropMarker(friend)
				marker = nil
			end
			if character and root and eye and DownController.IsDown(character) then
				if not marker then
					addMarker(friend, character, root)
					marker = markers[friend]
				end
				local left, revive = read(character)
				local away = (root.Position - eye.CFrame.Position).Magnitude
				marker.Text.Text = if revive > 0 then "PICKING UP"
					elseif away <= config.Radius then "STAY CLOSE"
					else string.format("%s DOWN  %dm", string.upper(friend.Name), math.floor(away / 3.5))
				marker.Text.TextColor3 = if revive > 0 then GREEN else RED
				draw(marker.Fill, left, revive)
			end
		end
	end
end

local function giveUp()
	if DownController.IsDown(player.Character) then
		(Remotes.Get("GiveUpRequest") :: RemoteEvent):FireServer()
	end
end

local started = false

function DownController.Start()
	if started then
		return
	end
	started = true

	local gui = Create.new("ScreenGui", { Name = "DownHud", ResetOnSpawn = false, IgnoreGuiInset = true }) :: ScreenGui
	panel = Create.new("Frame", {
		Name = "Down", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(360, 104),
		Position = UDim2.new(0.5, 0, 0.6, 0), BackgroundTransparency = 1, Visible = false, Parent = gui,
	}) :: Frame
	title = label(panel, "Title", 0, 36, 30, RED)
	fill = bar(panel, 42, 12)
	hint = label(panel, "Hint", 62, 20, 15, Theme.Color.TextMuted)
	hint.Font = Theme.Font.Bold
	hint.Text = "A friend standing by you gets you up.  G  respawn instead"
	-- The hint is the button, for anyone with no G key.
	local press = Create.new("TextButton", {
		Name = "GiveUp", Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.fromOffset(0, 56), Parent = panel,
	}) :: TextButton
	press.Activated:Connect(giveUp)
	gui.Parent = player:WaitForChild("PlayerGui")

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and (input.KeyCode == Enum.KeyCode.G or input.KeyCode == Enum.KeyCode.ButtonB) then
			giveUp()
		end
	end)
	Players.PlayerRemoving:Connect(dropMarker)
	RunService.RenderStepped:Connect(step)
end

return DownController
