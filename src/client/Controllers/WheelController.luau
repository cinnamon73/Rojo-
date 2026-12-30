--!strict
--[[
	WheelController — the wheel of luck on the lobby island, across the court from the eggs.
	Walk up, press E, and it turns there in front of you. ShopService rolls it and keeps the
	time; this turns it to where it landed. What is on it and the odds are in ShopConfig,
	where it stands is LobbyConfig.Wheel. Like the eggs, it is only on your screen.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local RunPhase = require(Modules.RunPhase)
local Config = ReplicatedStorage:WaitForChild("Config")
local UIModules = Modules:WaitForChild("UI")
local Create = require(UIModules.Create)
local LobbyConfig = require(Config.LobbyConfig)
local PetConfig = require(Config.PetConfig)
local ShopConfig = require(Config.ShopConfig)
local Theme = require(UIModules.Theme)
local VFX = require(Modules.VFX)

local CameraController = require(script.Parent.CameraController)
local Kit = require(script.Parent.StoreKit)
local PetController = require(script.Parent.PetController)

local WheelController = {}

local SCALE = 2.3
local HUB = CFrame.new(0, 2.6 * SCALE, 0) -- its middle, over the ground
local RIM = 1.62 * SCALE -- how far out the prizes sit,
local FACE = 0.3 * SCALE -- how far forward,
local PRIZE = 0.92 * SCALE -- and how big they are
local FLAT = 0.4 -- they are pressed on to the wood
local REACH = 17
local SHOWN = 4 -- seconds what you won floats there
local GOLD = Color3.fromRGB(255, 206, 84)
local CARD = Vector2.new(372, 92)
local EACH = 360 / #ShopConfig.Wheel

type Mounted = { Part: BasePart, Rest: CFrame }

local player = Players.LocalPlayer
local client: any
local runState: Instance
local folder: Folder? = nil
local still: { Mounted } = {} -- the stand
local turning: { Mounted } = {} -- the disc and all that is on it
local status: TextLabel
local rainbow: { BasePart } = {} -- Lucky's slice, which never stops changing colour
local card: ScreenGui
local cardScale: UIScale -- only for the dip when it is pressed
local cardHold: Frame
local cardFit: UIScale
local cardBack: GuiButton
local cap: TextLabel
local words: TextLabel
local under: TextLabel

local turn = 0 -- degrees, clockwise
local spin: { From: number, To: number, At: number, Slice: number }? = nil
local asking = false
local ticked = 0
local wonAt = -100
local won: { Model: Model, List: { any }, Color: Color3 }? = nil
local wonName = ""
local title: TextLabel
local bound = false

local function nextAt(): number
	return ShopConfig.NextSpin(Kit.Shop().SpunAt, Kit.Has("VIP") and player:GetAttribute("PaidRandom") == true)
end

local function near(extra: number): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and (root.Position - LobbyConfig.Wheel.Position).Magnitude < REACH + extra
end

local function clearWon()
	if won then
		won.Model:Destroy()
		won = nil
	end
end

--[[ Words in the air, in studs, like the boards over the eggs. ]]
local function board(name: string, at: Vector3, size: Vector2, far: number): (BillboardGui, Frame)
	local pin = Create.new("Part", {
		Name = name, Size = Vector3.one * 0.2, Transparency = 1, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
		CFrame = LobbyConfig.Wheel * CFrame.new(at), Parent = folder,
	})
	local gui = Create.new("BillboardGui", { Name = name, Size = UDim2.fromScale(size.X, size.Y), MaxDistance = far, LightInfluence = 0, Adornee = pin, Parent = pin }) :: BillboardGui
	local back = Create.new("Frame", {
		Name = "Back", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Color.Backdrop, BackgroundTransparency = 0.25, BorderSizePixel = 0, Parent = gui,
	}, { Create.Corner(UDim.new(0.06, 0)) }) :: Frame
	return gui, back
end

local function line(parent: Instance, x: number, y: number, wide: number, tall: number, text: string, color: Color3, side: Enum.TextXAlignment?, font: Enum.Font?): TextLabel
	return Create.new("TextLabel", {
		Name = "Line", Size = UDim2.fromScale(wide, tall), Position = UDim2.fromScale(x, y), BackgroundTransparency = 1, Font = font or Theme.Font.Bold,
		TextScaled = true, TextColor3 = color, TextStrokeTransparency = 0.2, Text = text, TextXAlignment = side or Enum.TextXAlignment.Center, Parent = parent,
	}) :: TextLabel
end

--========================================================================
-- Spinning
--========================================================================

local function complain(text: string)
	Kit.Sound("Reload", 0.7)
	Kit.Toast(text, Theme.Color.Warning)
end

local function go()
	if spin or asking then
		return
	end
	local left = nextAt() - os.time()
	if left > 0 then
		complain("Your next free spin is in " .. Kit.Clock(left))
		return
	end
	asking = true
	local answer = Kit.Ask("Spin", nil)
	asking = false
	if not answer.Success then
		return
	end
	clearWon()
	Kit.Sound("Pick", 1.5)
	-- Not always in the middle of its slice.
	local stop = -(answer.Slice - 1) * EACH + (math.random() - 0.5) * EACH * 0.7
	local from = turn % 360
	spin = { From = from, To = from + 360 * 6 + (stop - from) % 360, At = os.clock(), Slice = answer.Slice }
end

local function finish(slice: number)
	local entry = ShopConfig.Wheel[slice]
	local id, name, color = Kit.Reward(entry.Reward)
	if not folder or not near(40) then
		Kit.Toast("The wheel stopped at " .. name .. "!", color)
		return
	end
	wonAt = os.clock()
	local model, list = PetController.Copy(id, 1)
	if model then
		local _, size = model:GetBoundingBox()
		model:Destroy()
		model, list = PetController.Copy(id, 3.6 / math.max(size.X, size.Y))
		if model then
			model.Name = "Won"
			model.Parent = folder
			won = { Model = model, List = list, Color = color }
		end
	end
	wonName = name
	local middle = (LobbyConfig.Wheel * CFrame.new(0, 6.4, -4.5)).Position
	local rare = entry.Odds <= 4
	VFX.Burst(middle, color, if rare then 2 else 1.2)
	VFX.GroundRing((LobbyConfig.Wheel * CFrame.new(0, 0.2, -4.5)).Position, color, if rare then 9 else 6, 0.6)
	if rare then
		VFX.Blast(middle, 9, color)
	end
	Kit.Sound("LevelUp", if rare then 0.8 else 1.2, 1)
end

--========================================================================
-- Every frame
--========================================================================

local function bind(on: boolean)
	if on == bound then
		return
	end
	bound = on
	if on then
		ContextActionService:BindActionAtPriority("RNGA_Spin", function(_, state)
			if state == Enum.UserInputState.Begin then
				cardScale.Scale = 0.9
				TweenService:Create(cardScale, Theme.Tween.Pop, { Scale = 1 }):Play()
				task.spawn(go)
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value + 5, Enum.KeyCode.E, Enum.KeyCode.ButtonX)
	else
		ContextActionService:UnbindAction("RNGA_Spin")
	end
end

local function step()
	local now = os.clock()
	local parts, frames = {}, {}
	if spin then
		local t = math.min((now - spin.At) / ShopConfig.SpinSeconds, 1)
		turn = spin.From + (spin.To - spin.From) * (1 - (1 - t) ^ 3.4)
		local at = math.floor(turn / EACH + 0.5)
		if at ~= ticked then
			ticked = at
			if near(20) then
				Kit.Sound("Crystal", 1.1 + t * 0.5, 0.4)
			end
		end
		if t >= 1 then
			local slice = spin.Slice
			spin = nil
			finish(slice)
		end
	elseif now - wonAt > SHOWN then
		clearWon()
	end
	for index, part in ipairs(rainbow) do
		part.Color = Color3.fromHSV((now * 0.22 + (index // 2) * 0.07) % 1, 0.75, 1)
	end
	local disc = LobbyConfig.Wheel * HUB * CFrame.Angles(0, 0, math.rad(turn))
	for _, piece in ipairs(turning) do
		table.insert(parts, piece.Part)
		table.insert(frames, disc * piece.Rest)
	end
	if won then
		local gone = now - wonAt
		local out = math.min(gone / 0.4, 1)
		local home = LobbyConfig.Wheel * CFrame.new(0, 4.6 + math.sin(out * math.pi) * 1.4 + math.sin(now * 2) * 0.15, -1.2 - 3.3 * out) * CFrame.Angles(0, (1 - out) * math.pi * 2 + math.sin(now * 1.2) * 0.5, 0)
		for _, piece in ipairs(won.List) do
			table.insert(parts, piece.Part)
			table.insert(frames, home * piece.Rest)
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end

	local left = nextAt() - os.time()
	local ready = client.Profile ~= nil and left <= 0
	title.Text = if won then "YOU WON" else "LUCKY WHEEL"
	status.Text = if won then wonName elseif spin then "GOOD LUCK!" elseif ready then "FREE SPIN READY" else "Next spin in " .. Kit.Clock(if client.Profile then left else 0)
	status.TextColor3 = if won then won.Color elseif spin then GOLD elseif ready then Theme.Color.Positive else Theme.Color.TextMuted
	local camera = Workspace.CurrentCamera :: Camera
	local at, _ = camera:WorldToViewportPoint((LobbyConfig.Wheel * CFrame.new(0, 2, -1.5)).Position)
	local show = near(0) and at.Z > 0 and not spin and not won and not CameraController.IsFree()
	card.Enabled = show
	bind(show)
	if show then
		-- At the foot of the wheel, and wholly on the screen.
		local size = camera.ViewportSize
		local fit = math.clamp(size.Y / 1000, 0.5, 1.2)
		local half = CARD * fit / 2 + Vector2.new(10, 24)
		cardFit.Scale = fit
		cardHold.Position = UDim2.fromOffset(math.clamp(at.X, half.X, math.max(size.X - half.X, half.X)), math.clamp(at.Y, half.Y, math.max(size.Y - half.Y, half.Y)))
		words.Text = if ready then "SPIN FOR FREE" else "NEXT SPIN IN " .. Kit.Clock(left)
		words.TextColor3 = if ready then Theme.Color.Text else Theme.Color.TextMuted
		under.Text = string.format("One every %d hours", ShopConfig.SpinHours)
			.. (if player:GetAttribute("PaidRandom") == true then string.format(", every %d with VIP", ShopConfig.VipSpinHours) else "")
		cardBack.BackgroundTransparency = if ready then 0.08 else 0.3
		local kind = UserInputService:GetLastInputType()
		cap.Text = if string.find(kind.Name, "Gamepad", 1, true) then "X" else "E"
		;(cap.Parent :: Frame).Visible = kind ~= Enum.UserInputType.Touch
	end
end

--========================================================================
-- Putting it up
--========================================================================

local function clear()
	bind(false)
	clearWon()
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(still)
	table.clear(turning)
	table.clear(rainbow)
end

--[[ A prize pressed flat on to its slice. ]]
local function mount(slice: number, id: string, home: Instance)
	local model, list = PetController.Copy(id, 1)
	if not model then
		return
	end
	local box, size = model:GetBoundingBox()
	local root = (model.PrimaryPart :: BasePart).CFrame
	local grow = PRIZE * (if PetConfig.Get(id) then 1.45 else 1) / math.max(size.X, size.Y)
	local middle = root:PointToObjectSpace(box.Position)
	local at = CFrame.Angles(0, 0, math.rad((slice - 1) * EACH)) * CFrame.new(0, RIM, -FACE)
	for _, piece in ipairs(list) do
		local place = (piece.Rest.Position - middle) * grow
		local part = piece.Part :: BasePart
		part.Size = Vector3.new(part.Size.X, part.Size.Y, part.Size.Z * FLAT) * grow
		part.Parent = home
		table.insert(turning, { Part = part, Rest = at * CFrame.new(place.X, place.Y, place.Z * FLAT) })
	end
	model:Destroy()
end

--[[ Covers a slice of the disc in thin wedges, two to a triangle, five triangles wide. ]]
local function paint(slice: number, home: Instance)
	local radius, count = 2.16 * SCALE, 5
	local half = math.rad(EACH / count / 2)
	local long, wide = radius * math.cos(half), radius * math.sin(half)
	for i = 1, count do
		local middle = math.rad((slice - 1.5) * EACH + (i - 0.5) * EACH / count)
		for _, side in ipairs({ 1, -1 }) do
			-- A wedge is tall at its back (+Z) and thick along X, so the thick side goes to the
			-- front and its back edge to the middle line of the triangle.
			local wedge = Instance.new("WedgePart")
			wedge.Size = Vector3.new(0.06, long, wide)
			wedge.Material = Enum.Material.SmoothPlastic
			wedge.Anchored, wedge.CanCollide, wedge.CanQuery, wedge.CanTouch, wedge.CastShadow = true, false, false, false, false
			wedge.Parent = home
			table.insert(rainbow, wedge)
			-- Its point is at the hub, so it hangs upside down.
			local rest = CFrame.fromMatrix(Vector3.new(side * wide / 2, long / 2, -0.125 * SCALE), Vector3.new(0, 0, -side), Vector3.new(0, -1, 0), Vector3.new(-side, 0, 0))
			table.insert(turning, { Part = wedge, Rest = CFrame.Angles(0, 0, middle) * rest })
		end
	end
end

local function place()
	if not game:IsLoaded() or not Workspace:FindFirstChild("LobbyIsland") or not ReplicatedStorage:FindFirstChild("PetModels") then
		return
	end
	local model, list = PetController.Copy("Wheel", SCALE)
	if not model then
		return
	end
	local home = Instance.new("Folder")
	home.Name = "LuckyWheel"
	folder = home
	for _, piece in ipairs(list) do
		local part = piece.Part :: BasePart
		if piece.Name == "Disc" then
			table.insert(turning, { Part = part, Rest = HUB:Inverse() * piece.Rest })
		else
			table.insert(still, { Part = part, Rest = piece.Rest })
			part.CFrame = LobbyConfig.Wheel * piece.Rest
		end
		part.CastShadow = true
		part.Parent = home
	end
	model:Destroy()
	for index, slice in ipairs(ShopConfig.Wheel) do
		mount(index, (Kit.Reward(slice.Reward)), home)
		if slice.Reward.Pet then
			paint(index, home)
		end
	end
	-- So nobody walks through it.
	Create.new("Part", {
		Name = "Solid", Size = Vector3.new(4.6, 5.4, 1.2) * SCALE, CFrame = LobbyConfig.Wheel * CFrame.new(0, 2.7 * SCALE, 0.2 * SCALE), Transparency = 1, Anchored = true, CanQuery = false, CastShadow = false, Parent = home,
	})
	local lamp = Create.new("Part", {
		Name = "Lamp", Size = Vector3.one * 0.2, Transparency = 1, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CFrame = LobbyConfig.Wheel * CFrame.new(0, 7, -7), Parent = home,
	})
	Create.new("PointLight", { Color = Color3.fromRGB(255, 226, 170), Range = 14, Brightness = 0.35, Shadows = false, Parent = lamp })

	local _, sign = board("Sign", Vector3.new(0, 15.4, 0), Vector2.new(11, 3), 140)
	title = line(sign, 0.04, 0.07, 0.92, 0.52, "LUCKY WHEEL", GOLD, nil, Theme.Font.Display)
	status = line(sign, 0.04, 0.62, 0.92, 0.29, "", Theme.Color.Text)

	-- The odds, the likeliest first, standing beside it.
	local order = {}
	for index in ipairs(ShopConfig.Wheel) do
		order[index] = index
	end
	table.sort(order, function(a, b)
		return ShopConfig.Wheel[a].Odds > ShopConfig.Wheel[b].Odds
	end)
	local _, odds = board("Odds", Vector3.new(10.4, 6.4, -1), Vector2.new(7.4, 6.4), 60)
	local tall = 0.92 / #order
	for row, index in ipairs(order) do
		local slice = ShopConfig.Wheel[index]
		local _, name = Kit.Reward(slice.Reward)
		local y = 0.04 + (row - 1) * tall
		Create.new("Frame", { Name = "Dot", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.07, y + tall / 2), Size = UDim2.fromScale(0.05, 0.05), SizeConstraint = Enum.SizeConstraint.RelativeXX, BackgroundColor3 = slice.Color:Lerp(Color3.new(1, 1, 1), 0.15), BorderSizePixel = 0, Parent = odds }, { Create.Corner(UDim.new(1, 0)) })
		line(odds, 0.13, y + tall * 0.12, 0.62, tall * 0.76, name, if slice.Reward.Pet then PetConfig.RarityColor.Mythic else Theme.Color.Text, Enum.TextXAlignment.Left)
		line(odds, 0.77, y + tall * 0.12, 0.18, tall * 0.76, string.format("%g%%", slice.Odds), Theme.Color.TextMuted, Enum.TextXAlignment.Right)
	end
	home.Parent = Workspace
end

local function buildCard()
	card = Create.new("ScreenGui", {
		Name = "SpinCard", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 5, Enabled = false, Parent = player:WaitForChild("PlayerGui"),
	}) :: ScreenGui
	cardFit = Create.new("UIScale", {}) :: UIScale
	cardHold = Create.new("Frame", { Name = "Hold", Size = UDim2.fromOffset(CARD.X, CARD.Y), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Parent = card }, { cardFit }) :: Frame
	cardScale = Create.new("UIScale", {}) :: UIScale
	local button = Create.new("TextButton", {
		Name = "Back", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -8, 1, -8), BackgroundColor3 = Theme.Color.Backdrop, BorderSizePixel = 0, Parent = cardHold,
	}, { Create.Corner(UDim.new(0, 18)), Create.Stroke(GOLD, 2, 0.15), cardScale }) :: TextButton
	cardBack = button
	local side = Create.new("Frame", { Name = "Key", Size = UDim2.fromOffset(46, 46), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 18, 0.5, 0), BackgroundColor3 = Color3.fromRGB(132, 138, 158), BorderSizePixel = 0, Parent = button }, { Create.Corner(UDim.new(0, 10)) })
	cap = Create.new("TextLabel", { Name = "Cap", Size = UDim2.new(1, 0, 1, -5), BackgroundColor3 = Theme.Color.Text, BorderSizePixel = 0, Font = Theme.Font.Display, TextSize = 25, TextColor3 = Theme.Color.Backdrop, Text = "E", Parent = side }, { Create.Corner(UDim.new(0, 10)) }) :: TextLabel
	words = Kit.Text("", button, UDim2.new(1, -92, 0, 30), UDim2.fromOffset(80, 14), 21, { Font = Theme.Font.Display })
	under = Kit.Text("", button, UDim2.new(1, -92, 0, 20), UDim2.fromOffset(80, 46), 14, { TextColor3 = Theme.Color.TextMuted })
	button.Activated:Connect(go)
end

local started = false

--[[ After StoreKit. ]]
function WheelController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState
	runState = ReplicatedStorage:WaitForChild("RunState")
	buildCard()
	RunService.RenderStepped:Connect(function()
		if folder then
			step()
		end
	end)
	-- It is put away while a run is on.
	task.spawn(function()
		while true do
			local lobby = RunPhase.Of(player) == "Lobby"
			if lobby and not folder then
				place()
			elseif not lobby and folder then
				clear()
				card.Enabled = false
				if spin then
					local slice = spin.Slice
					spin = nil
					finish(slice)
				end
			end
			task.wait(0.4)
		end
	end)
end

return WheelController
