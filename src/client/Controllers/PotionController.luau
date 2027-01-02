--!strict
--[[
	PotionController — the health potions in a run: the little shelf of them above your health,
	and drinking one, with the keys in ShopConfig.PotionKeys.

	Drinking is all here: the guns go down, a hand comes up with the bottle, the cork flies, it
	goes to your mouth and empties, and the hand throws it away. The server heals at
	ShopConfig.DrinkHealsAt, which is when the liquid is going down.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local UIModules = Modules:WaitForChild("UI")
local Create = require(UIModules.Create)
local GunMeshes = require(Modules.GunMeshes)
local Remotes = require(Modules.Remotes)
local RunPhase = require(Modules.RunPhase)
local ShopConfig = require(ReplicatedStorage:WaitForChild("Config").ShopConfig)
local Theme = require(UIModules.Theme)
local VFX = require(Modules.VFX)
local Skin = require(UIModules.Skin)
local Worn = require(UIModules.Worn)

local DownController = require(script.Parent.DownController)
local PetController = require(script.Parent.PetController)
local StoreKit = require(script.Parent.StoreKit)
local ViewModelController = require(script.Parent.ViewModelController)

local PotionController = {}

local player = Players.LocalPlayer
local HAND = "PalmRight"
local HAND_SCALE = 0.34
local BOTTLE = 0.41 -- next to the hand
local ON_PALM = Vector3.new(-0.05, 0.02, -0.42) -- where its foot stands, in the hand's own studs
local SIZE, GAP = 58, 10 -- of the shelf
local SHELF = 74 -- how much room it takes above the health bar

--[[ Where the hand is: { second, right, up, back, pitch, yaw, roll }. Pitch tips the bottle at you. ]]
local KEYS = {
	{ 0.10, 0.42, -1.10, -0.80, -30, 0, 0 },
	{ 0.42, 0.25, -0.36, -0.92, 6, -8, 6 },
	{ 0.58, 0.24, -0.37, -0.90, 3, -10, 5 },
	{ 0.64, 0.25, -0.34, -0.91, 10, -8, 8 }, -- the cork
	{ 0.96, 0.05, -0.20, -0.74, 62, 0, 0 },
	{ 1.16, 0.03, -0.12, -0.70, 88, 0, 0 },
	{ 1.52, 0.03, -0.09, -0.69, 104, 0, 0 },
	{ 1.72, 0.26, -0.30, -0.84, 14, -6, -8 },
	{ 1.86, 0.44, -0.16, -0.62, 48, -14, -14 }, -- drawn back
	{ 1.97, 0.20, -0.14, -1.05, -52, 10, 6 }, -- thrown
	{ 2.20, 0.34, -1.10, -0.85, -40, 0, 0 },
}
local CORK_AT, SIP_FROM, SIP_TO, THROW_AT = 0.62, 1.02, 1.56, 1.95
local DOWN, UP_FROM = 0.24, 1.96 -- when the guns are away, and start to come back

type Piece = { Part: BasePart, Rest: CFrame, Name: string, Turn: Vector3 }
type Drink = {
	Id: string, Color: Color3, At: number, Hand: { { Part: BasePart, Offset: CFrame } }, Model: Model?, Pieces: { Piece }, Full: Vector3,
	Popped: boolean, Gulps: number, Thrown: boolean, Holder: Model,
}
local drink: Drink? = nil
local readyAt = 0

type Slot = { Button: TextButton, Count: TextLabel, Wait: Frame, Glow: UIStroke, Pop: UIScale }
local slots: { Slot } = {}
local shelf: Frame
local shown = false
local tint: ColorCorrectionEffect

local function have(id: string): number
	return StoreKit.Shop().Items[id] or 0
end

local function fit(): Humanoid?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 and not DownController.IsDown(character) then humanoid else nil
end

local function loose(part: BasePart, parent: Instance)
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Parent = parent
end

--========================================================================
-- The thrown bottle, and the cork
--========================================================================

--[[ Flies off from where it is, turning, until it hits something or `seconds` are up. ]]
local function fling(parts: { BasePart }, velocity: Vector3, spin: Vector3, seconds: number, landed: ((Vector3) -> ())?)
	local middle = parts[1].CFrame
	local offsets = {}
	for i, part in ipairs(parts) do
		offsets[i] = middle:ToObjectSpace(part.CFrame)
	end
	local rules = RaycastParams.new()
	rules.FilterType = Enum.RaycastFilterType.Exclude
	rules.RespectCanCollide = true
	if player.Character then
		rules.FilterDescendantsInstances = { player.Character }
	end
	local at, turn, t = middle.Position, middle.Rotation, 0
	local moving: RBXScriptConnection
	moving = RunService.RenderStepped:Connect(function(dt)
		t += dt
		velocity -= Vector3.new(0, 48 * dt, 0)
		local hit = Workspace:Raycast(at, velocity * dt, rules)
		at = if hit then hit.Position else at + velocity * dt
		turn *= CFrame.Angles(spin.X * dt, spin.Y * dt, spin.Z * dt)
		for i, part in ipairs(parts) do
			part.CFrame = CFrame.new(at) * turn * offsets[i]
		end
		if hit or t > seconds then
			moving:Disconnect()
			if hit and landed then
				landed(hit.Position)
			end
			for _, part in ipairs(parts) do
				part:Destroy()
			end
		end
	end)
end

--========================================================================
-- Drinking
--========================================================================

local function putAway()
	local was = drink
	drink = nil
	if was then
		was.Holder:Destroy()
	end
end

local function begin(id: string)
	putAway()
	local item = ShopConfig.Items[id]
	local holder = Instance.new("Model")
	holder.Name = "Drink"
	local hand = {}
	for _, part in ipairs(GunMeshes.Copy(HAND, HAND_SCALE, CFrame.identity)) do
		table.insert(hand, { Part = part, Offset = part.CFrame })
		loose(part, holder)
	end
	local model, pieces = PetController.Copy(id, HAND_SCALE * BOTTLE)
	local full = Vector3.zero
	if model then
		for _, piece in ipairs(pieces) do
			loose(piece.Part, holder)
			if piece.Name == "Liquid" then
				full = piece.Part.Size
			else
				-- This close to the eye, the town's lanterns would wash it out.
				piece.Part.Color = piece.Part.Color:Lerp(Color3.new(), if piece.Name == "Glass" then 0.2 else 0.42)
			end
		end
		model:Destroy()
	end
	holder.Parent = Workspace
	drink = {
		Id = id, Color = item.Color, At = os.clock(), Hand = hand, Model = nil, Pieces = pieces, Full = full, Popped = false, Gulps = 0, Thrown = false, Holder = holder,
	}
	VFX.Sound("Reload", Workspace.CurrentCamera, { 1.3, 0.35 })
end

--[[ One of ShopConfig.Potions, by its key. ]]
function PotionController.Drink(index: number)
	local id = ShopConfig.Potions[index]
	if not id or drink or RunPhase.Of(player) ~= "Wave" then
		return
	end
	local item = ShopConfig.Items[id]
	local humanoid = fit()
	if have(id) < 1 then
		-- Said only if they carry potions at all, or the keys would nag everyone else.
		if shown then
			StoreKit.Toast("No " .. item.Name .. " left", Theme.Color.Warning)
		end
		return
	elseif not humanoid then
		return
	elseif humanoid.Health >= humanoid.MaxHealth then
		StoreKit.Toast("You are not hurt", Theme.Color.Warning)
		return
	elseif os.clock() < readyAt then
		StoreKit.Toast("Not so soon after the last one", Theme.Color.Warning)
		return
	end
	readyAt = os.clock() + ShopConfig.DrinkCooldown
	slots[index].Pop.Scale = 0.85
	TweenService:Create(slots[index].Pop, Theme.Tween.Pop, { Scale = 1 }):Play()
	-- At once, and undone if the server says no.
	begin(id)
	local mine = drink
	task.spawn(function()
		if not StoreKit.Ask("Drink", id).Success and drink == mine then
			putAway()
			readyAt = 0
		end
	end)
end

--[[ How far up the shelf pushes whatever is above the health bar. ]]
function PotionController.Room(): number
	return if shown then SHELF else 0
end

local function smooth(t: number): number
	return t * t * (3 - 2 * t)
end

local function frameOf(key: { number }): CFrame
	return CFrame.new(key[2], key[3], key[4]) * CFrame.Angles(0, math.rad(key[6]), 0) * CFrame.Angles(math.rad(key[5]), 0, 0) * CFrame.Angles(0, 0, math.rad(key[7]))
end

local function handAt(t: number): CFrame
	if t <= KEYS[1][1] then
		return frameOf(KEYS[1])
	end
	for i = 1, #KEYS - 1 do
		local a, b = KEYS[i], KEYS[i + 1]
		if t <= b[1] then
			return frameOf(a):Lerp(frameOf(b), smooth((t - a[1]) / (b[1] - a[1])))
		end
	end
	return frameOf(KEYS[#KEYS])
end

local function stepDrink()
	local now = drink
	local camera = Workspace.CurrentCamera
	if not now or not camera then
		return 0
	end
	local t = os.clock() - now.At
	if t >= ShopConfig.DrinkSeconds or not fit() or RunPhase.Of(player) ~= "Wave" then
		putAway()
		return 0
	end
	local eye = camera.CFrame
	local sipping = t > SIP_FROM and t < SIP_TO
	-- A small nod with each gulp.
	local gulp = if sipping then math.sin((t - SIP_FROM) / (SIP_TO - SIP_FROM) * math.pi * 6) else 0
	local hand = eye * handAt(t) * CFrame.new(0, 0.008 * gulp, 0)
	for _, piece in ipairs(now.Hand) do
		piece.Part.CFrame = hand * piece.Offset
	end

	if not now.Thrown then
		local foot = hand * CFrame.new(ON_PALM * HAND_SCALE)
		local left = 1 - math.clamp((t - SIP_FROM) / (SIP_TO - SIP_FROM), 0, 1)
		for _, piece in ipairs(now.Pieces) do
			if piece.Name == "Cork" and now.Popped then
				continue
			elseif piece.Name == "Liquid" then
				-- Sinks towards the foot.
				local tall = now.Full.Y
				piece.Part.Size = Vector3.new(now.Full.X, math.max(tall * left, 0.002), now.Full.Z)
				piece.Part.Transparency = if left < 0.03 then 1 else 0
				piece.Part.CFrame = foot * piece.Rest * CFrame.new(0, -tall * (1 - left) / 2, 0)
			else
				piece.Part.CFrame = foot * piece.Rest
			end
		end
		if t >= CORK_AT and not now.Popped then
			now.Popped = true
			for _, piece in ipairs(now.Pieces) do
				if piece.Name == "Cork" then
					fling({ piece.Part }, eye:VectorToWorldSpace(Vector3.new(3.5, 8, -5)), Vector3.new(16, 3, 9), 1)
				end
			end
			VFX.Sound("Crystal", camera, { 0.8, 0.9 })
			VFX.Sound("Reload", camera, { 2.6, 0.5 })
		end
		if sipping and t >= SIP_FROM + now.Gulps * 0.18 then
			now.Gulps += 1
			VFX.Sound("SkullCast", camera, { 1.7 + 0.1 * now.Gulps, 0.5 })
		end
		if t >= THROW_AT then
			now.Thrown = true
			local parts = {}
			for _, piece in ipairs(now.Pieces) do
				if piece.Name == "Liquid" then
					piece.Part:Destroy()
				elseif piece.Name ~= "Cork" then
					table.insert(parts, piece.Part)
				end
			end
			if #parts > 0 then
				for _, part in ipairs(parts) do
					part.Parent = Workspace
				end
				fling(parts, eye:VectorToWorldSpace(Vector3.new(9, 9, -38)), Vector3.new(-14, 2, 5), 2.5, function(at)
					VFX.Burst(at, Color3.fromRGB(210, 236, 245), 0.5)
					local ear = Instance.new("Attachment")
					ear.WorldPosition = at
					ear.Parent = Workspace.Terrain
					VFX.Sound("SkullBreak", ear, { 3, 0.5 })
					task.delay(2, function()
						ear:Destroy()
					end)
				end)
			end
			VFX.Sound("Cast", camera, { 1.5, 0.35 })
		end
	end
	return math.min(smooth(math.clamp(t / DOWN, 0, 1)), 1 - smooth(math.clamp((t - UP_FROM) / (ShopConfig.DrinkSeconds - UP_FROM), 0, 1)))
end

--========================================================================
-- The shelf
--========================================================================

local function stepShelf()
	local fighting = RunPhase.Of(player) == "Wave"
	local any = false
	local x = 0
	local waits = math.clamp((readyAt - os.clock()) / ShopConfig.DrinkCooldown, 0, 1)
	for index, id in ipairs(ShopConfig.Potions) do
		local slot = slots[index]
		local many = have(id)
		slot.Button.Visible = many > 0
		if many > 0 then
			any = true
			slot.Button.Position = UDim2.fromOffset(x + SIZE / 2, SIZE / 2)
			slot.Count.Text = tostring(many)
			slot.Wait.Size = UDim2.fromScale(1, waits)
			x += SIZE + GAP
		end
	end
	shown = fighting and any
	shelf.Visible = shown
	shelf.Position = UDim2.new(0, 52, 1, -Skin.Room() - SIZE)
end

local function buildShelf()
	local gui = Create.new("ScreenGui", { Name = "Potions", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") }) :: ScreenGui
	local sheet = Worn.Sheet(gui)
	shelf = Create.new("Frame", { Name = "Shelf", Size = UDim2.fromOffset(4 * (SIZE + GAP), SIZE), Position = UDim2.new(0, 52, 1, -Skin.Room() - SIZE), BackgroundTransparency = 1, Visible = false, Parent = sheet }) :: Frame
	for index, id in ipairs(ShopConfig.Potions) do
		local item = ShopConfig.Items[id]
		local glow = Create.Stroke(item.Color:Lerp(Theme.Worn.Metal, 0.35), 2) :: UIStroke
		local pop = Create.new("UIScale", {}) :: UIScale
		local button = Create.new("TextButton", {
			Name = id, Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(SIZE, SIZE), BackgroundColor3 = Theme.Worn.Dark, BackgroundTransparency = 0.25,
			BorderSizePixel = 0, Visible = false, Parent = shelf,
		}, { Create.Corner(UDim.new(0, 8)), glow, pop }) :: TextButton
		StoreKit.Picture(item.Model, button, UDim2.new(1, -4, 1, -4), UDim2.fromOffset(2, 2), 2.5)
		local wait = Create.new("Frame", {
			Name = "Wait", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0), BackgroundColor3 = Color3.new(), BackgroundTransparency = 0.35, BorderSizePixel = 0, ZIndex = 3, Parent = button,
		}, { Create.Corner(UDim.new(0, 8)) }) :: Frame
		local key = Worn.Line("Key", button, UDim2.fromOffset(20, 22), UDim2.fromOffset(5, 0), 20, { ZIndex = 4 })
		key.Text = ShopConfig.PotionKeys[index].Name
		key.Visible = UserInputService.KeyboardEnabled
		local count = Worn.Line("Count", button, UDim2.fromOffset(30, 22), UDim2.new(1, -35, 1, -23), 20, { ZIndex = 4, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = item.Color:Lerp(Color3.new(1, 1, 1), 0.5) })
		button.Activated:Connect(function()
			PotionController.Drink(index)
		end)
		slots[index] = { Button = button, Count = count, Wait = wait, Glow = glow, Pop = pop }
	end
end

--[[ Someone has just been healed by one. ]]
local function healed(payload: any)
	local who = Players:GetPlayerByUserId(payload.UserId)
	local item = ShopConfig.Items[payload.Id]
	local root = who and who.Character and who.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not item or not root then
		return
	end
	VFX.GroundRing(root.Position - Vector3.new(0, 2.6, 0), item.Color, 9 + 8 * (item.Heal :: number), 0.7)
	VFX.Sound("LevelUp", root, { 1.35, 0.7 })
	if who == player then
		tint.TintColor = Color3.new(1, 1, 1):Lerp(item.Color, 0.35)
		tint.Brightness = 0.06
		TweenService:Create(tint, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TintColor = Color3.new(1, 1, 1), Brightness = 0 }):Play()
	else
		VFX.Burst(root.Position, item.Color, 1)
	end
end

local started = false

function PotionController.Start()
	if started then
		return
	end
	started = true
	tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "PotionTint"
	tint.Parent = Lighting
	;(Remotes.Get("FXEvent") :: RemoteEvent).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and payload.Kind == "Drink" then
			healed(payload)
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		local index = table.find(ShopConfig.PotionKeys, input.KeyCode)
		if index and not processed then
			PotionController.Drink(index)
		end
	end)
	-- The next life, or the next run, starts with nothing to wait for but the server's own clock.
	player.CharacterAdded:Connect(putAway)
	task.spawn(function()
		ReplicatedStorage:WaitForChild("PetModels")
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		buildShelf()
		-- Once the camera has moved, like the guns, or the hand would trail behind it.
		RunService:BindToRenderStep("RNGA_Potion", Enum.RenderPriority.Camera.Value + 2, function()
			ViewModelController.SetStowed(stepDrink())
			stepShelf()
		end)
	end)
end

return PotionController
