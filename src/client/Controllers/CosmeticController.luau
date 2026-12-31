--!strict
--[[
	CosmeticController — the trails and auras people wear, the OWNER and VIP tags, and the
	flash when an Undying Heart saves someone. What anyone wears is the Trail and Aura attributes
	on their Player, set by ShopService. PetController gives the trail to their pets.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Remotes = require(Modules.Remotes)
local ShopConfig = require(ReplicatedStorage:WaitForChild("Config").ShopConfig)
local VFX = require(Modules.VFX)

local CosmeticController = {}

local me = Players.LocalPlayer
local worn: { [Player]: { Instance } } = {}

type Sparks = { Texture: string, Rate: number, Life: NumberRange, Speed: NumberRange, Size: NumberSequence, Pull: Vector3, Glow: number, Spin: NumberRange }
local SPARKLE, SMOKE = "rbxasset://textures/particles/sparkles_main.dds", "rbxasset://textures/particles/smoke_main.dds"
local LOOKS: { [string]: Sparks } = {
	Fireflies = { Texture = SPARKLE, Rate = 15, Life = NumberRange.new(1.6, 2.8), Speed = NumberRange.new(0.3, 1.2), Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.6), NumberSequenceKeypoint.new(1, 0) }), Pull = Vector3.new(0, 0.4, 0), Glow = 1, Spin = NumberRange.new(-40, 40) },
	Embers = { Texture = SPARKLE, Rate = 34, Life = NumberRange.new(0.8, 1.5), Speed = NumberRange.new(0.5, 1.5), Size = NumberSequence.new(0.62, 0), Pull = Vector3.new(0, 4, 0), Glow = 1, Spin = NumberRange.new(-120, 120) },
	Snow = { Texture = SPARKLE, Rate = 28, Life = NumberRange.new(1.4, 2.4), Speed = NumberRange.new(0.2, 0.8), Size = NumberSequence.new(0.38), Pull = Vector3.new(0, -1.6, 0), Glow = 0.6, Spin = NumberRange.new(-60, 60) },
	Void = { Texture = SMOKE, Rate = 16, Life = NumberRange.new(0.9, 1.6), Speed = NumberRange.new(0.2, 0.8), Size = NumberSequence.new(1.1, 0.2), Pull = Vector3.new(0, 1.4, 0), Glow = 0.4, Spin = NumberRange.new(-90, 90) },
	Dust = { Texture = SPARKLE, Rate = 22, Life = NumberRange.new(1, 2), Speed = NumberRange.new(0.2, 0.7), Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.25, 0.5), NumberSequenceKeypoint.new(1, 0) }), Pull = Vector3.new(0, 0.9, 0), Glow = 1, Spin = NumberRange.new(-60, 60) },
}

function CosmeticController.Colors(look: ShopConfig.Cosmetic): ColorSequence
	local points = {}
	for i, color in ipairs(look.Colors) do
		points[i] = ColorSequenceKeypoint.new((i - 1) / (#look.Colors - 1), color)
	end
	return ColorSequence.new(points)
end

--[[ Something unseen that goes where they go. It is not inside the character, because first
     person hides everything in there, and nobody would ever see their own. ]]
local function carrier(root: BasePart, size: Vector3, offset: Vector3): Part
	local box = Instance.new("Part")
	box.Name = "Worn"
	box.Size = size
	box.Transparency = 1
	box.CanCollide, box.CanQuery, box.CanTouch, box.CastShadow, box.Massless = false, false, false, false, true
	box.CFrame = root.CFrame * CFrame.new(offset)
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1, weld.Parent = root, box, box
	box.Parent = Workspace
	return box
end

local majestic: (look: ShopConfig.Cosmetic, part: BasePart, wide: number, middle: Vector3) -> { any }

--[[
	A bought trail coming off a part: a glowing ribbon as wide as `wide` with a pale core, and
	sparks left hanging in the air behind it. For people and for their pets. Everything in the
	list has an Enabled of its own.
]]
function CosmeticController.Streak(look: ShopConfig.Cosmetic, part: BasePart, wide: number, middle: Vector3): { any }
	if look.Grand then
		return majestic(look, part, wide, middle)
	end
	local colors = CosmeticController.Colors(look)
	local made: { any } = {}
	for _, layer in ipairs({ { Wide = wide, Clear = 0.1, Bright = 1.1, Pale = 0 }, { Wide = wide * 0.24, Clear = 0.2, Bright = 1.3, Pale = 0.4 } }) do
		local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
		top.Position, bottom.Position = middle + Vector3.new(0, layer.Wide / 2, 0), middle - Vector3.new(0, layer.Wide / 2, 0)
		top.Parent, bottom.Parent = part, part
		local points = {}
		for i, point in ipairs(colors.Keypoints) do
			points[i] = ColorSequenceKeypoint.new(point.Time, point.Value:Lerp(Color3.new(1, 1, 1), layer.Pale))
		end
		local ribbon = Instance.new("Trail")
		ribbon.Attachment0, ribbon.Attachment1 = top, bottom
		ribbon.Color = ColorSequence.new(points)
		ribbon.Brightness, ribbon.LightEmission, ribbon.LightInfluence = layer.Bright, 0.15, 0
		ribbon.Lifetime = 0.95
		ribbon.MinLength = 0.08
		ribbon.FaceCamera = true
		ribbon.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, layer.Clear), NumberSequenceKeypoint.new(0.6, layer.Clear + 0.25), NumberSequenceKeypoint.new(1, 1) })
		ribbon.WidthScale = NumberSequence.new(1, 0)
		ribbon.Parent = part
		table.insert(made, ribbon)
	end
	-- One kind of spark for each colour, so a rainbow leaves every one of them.
	for _, color in ipairs(look.Colors) do
		local at = Instance.new("Attachment")
		at.Position = middle
		at.Parent = part
		local sparks = Instance.new("ParticleEmitter")
		sparks.Texture = SPARKLE
		sparks.Color = ColorSequence.new(color)
		sparks.Rate = 26 / #look.Colors
		sparks.Lifetime = NumberRange.new(0.6, 1.3)
		sparks.Speed = NumberRange.new(0.5, 2.2)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1 * wide), NumberSequenceKeypoint.new(0.2, 0.42 * wide), NumberSequenceKeypoint.new(1, 0) })
		sparks.RotSpeed, sparks.Rotation = NumberRange.new(-120, 120), NumberRange.new(0, 360)
		sparks.Brightness, sparks.LightEmission, sparks.LightInfluence = 1.6, 0.6, 0
		sparks.Parent = at
		table.insert(made, sparks)
	end
	return made
end

--========================================================================
-- The grand trails: the owners', and the Aurora
--========================================================================

type Grand = {
	Part: BasePart, Ribbons: { { Trail: Trail, Pale: number, Shift: number } }, Wide: number, Middle: Vector3,
	Veil: boolean, Strands: { { Top: Attachment, Bottom: Attachment, Turn: number } }, Palette: { Color3 }, ColorAt: number,
}
local grands: { Grand } = {}

--[[ The colours in a ring, begun a little further round each time, so that they run along it. ]]
local function flowing(palette: { Color3 }, shift: number, pale: number): ColorSequence
	local points = {}
	for i = 0, 8 do
		local at = (i / 8 * 1.5 - shift) % 1 * #palette
		local first = math.floor(at)
		local color = palette[first % #palette + 1]:Lerp(palette[(first + 1) % #palette + 1], at - first)
		points[i + 1] = ColorSequenceKeypoint.new(i / 8, color:Lerp(Color3.new(1, 1, 1), pale))
	end
	return ColorSequence.new(points)
end

local function stepGrands()
	local now = os.clock()
	for i = #grands, 1, -1 do
		local grand = grands[i]
		if not grand.Part.Parent then
			table.remove(grands, i)
			continue
		end
		for _, strand in ipairs(grand.Strands) do
			-- Round and round, so that they leave a braid behind.
			local angle = now * 9 + strand.Turn
			local at = grand.Middle + Vector3.new(math.cos(angle), math.sin(angle), 0) * grand.Wide * 0.62
			local half = Vector3.new(0, grand.Wide * 0.08, 0)
			if grand.Veil then
				-- Up and down out of step, like curtains in the wind.
				local slow = now * 3.4 + strand.Turn
				at = grand.Middle + Vector3.new(math.sin(slow * 0.7) * 0.4, math.sin(slow) * 0.5 + 0.3, 0) * grand.Wide
				half = Vector3.new(0, grand.Wide * (0.62 + 0.24 * math.sin(slow * 1.7)), 0)
			end
			strand.Top.Position, strand.Bottom.Position = at + half, at - half
		end
		if now >= grand.ColorAt then
			grand.ColorAt = now + 0.05
			for _, ribbon in ipairs(grand.Ribbons) do
				ribbon.Trail.Color = flowing(grand.Palette, now * 0.55 + ribbon.Shift, ribbon.Pale)
			end
		end
	end
end

--[[ A ribbon whose colours run and stars left behind. The owners' has a glow round it and strands of
     light winding about it; a Veil has two thin curtains of light swaying over it instead. ]]
function majestic(look: ShopConfig.Cosmetic, part: BasePart, wide: number, middle: Vector3): { any }
	local made: { any } = {}
	local grand: Grand = { Part = part, Ribbons = {}, Wide = wide, Middle = middle, Veil = look.Grand == "Veil", Strands = {}, Palette = look.Colors, ColorAt = 0 }
	local function ribbon(tall: number, clear: number, bright: number, glow: number, life: number): (Trail, Attachment, Attachment)
		local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
		top.Position, bottom.Position = middle + Vector3.new(0, tall / 2, 0), middle - Vector3.new(0, tall / 2, 0)
		top.Parent, bottom.Parent = part, part
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = top, bottom
		trail.Brightness, trail.LightEmission, trail.LightInfluence = bright, glow, 0
		trail.Lifetime, trail.MinLength, trail.FaceCamera = life, 0.05, true
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, clear), NumberSequenceKeypoint.new(0.55, clear + (1 - clear) * 0.3), NumberSequenceKeypoint.new(1, 1) })
		trail.Parent = part
		table.insert(made, trail)
		return trail, top, bottom
	end
	-- The glow, the ribbon, and the light in the middle of it.
	local layers = if grand.Veil then { { 0.8, 0, 1.1, 0, 1.4, 0, 0 }, { 0.12, 0.05, 1.2, 0.1, 1.2, 0.6, 0 } }
		else { { 2.2, 0.8, 0.8, 0.35, 1.5, 0, 0.25 }, { 1.05, 0.05, 0.95, 0, 1.5, 0, 0 }, { 0.16, 0.1, 1.1, 0.1, 1.3, 0.6, 0 } }
	for _, layer in ipairs(layers) do
		local trail = ribbon(wide * layer[1], layer[2], layer[3], layer[4], layer[5])
		trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(0.18, 1), NumberSequenceKeypoint.new(1, 0) })
		table.insert(grand.Ribbons, { Trail = trail, Pale = layer[6], Shift = layer[7] })
	end
	for i = 1, if grand.Veil then 2 else 0 do
		local trail, top, bottom = ribbon(wide, 0.28, 1.15, 0.2, 1.35)
		trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.15, 1), NumberSequenceKeypoint.new(1, 0.5) })
		table.insert(grand.Ribbons, { Trail = trail, Pale = 0, Shift = i * 0.33 })
		table.insert(grand.Strands, { Top = top, Bottom = bottom, Turn = i * math.pi })
	end
	for i, color in ipairs(if grand.Veil then {} else { look.Colors[1], look.Colors[4], look.Colors[2] }) do
		local trail, top, bottom = ribbon(wide * 0.16, 0, 1.15, 0.1, 1.25)
		trail.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.2), color)
		trail.WidthScale = NumberSequence.new(1, 0.2)
		table.insert(grand.Strands, { Top = top, Bottom = bottom, Turn = i * math.pi * 2 / 3 })
	end
	local at = Instance.new("Attachment")
	at.Position = middle
	at.Parent = part
	for _, color in ipairs(look.Colors) do
		local stars = Instance.new("ParticleEmitter")
		stars.Texture = SPARKLE
		stars.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
		stars.Rate, stars.Lifetime, stars.Speed = if grand.Veil then 9 else 13, NumberRange.new(0.9, 2.1), NumberRange.new(0.6, 3)
		stars.SpreadAngle, stars.Drag, stars.Acceleration = Vector2.new(180, 180), 1.5, Vector3.new(0, 0.7, 0)
		stars.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.15, 0.62 * wide), NumberSequenceKeypoint.new(0.4, 0.25 * wide), NumberSequenceKeypoint.new(0.6, 0.46 * wide), NumberSequenceKeypoint.new(1, 0) })
		stars.RotSpeed, stars.Rotation = NumberRange.new(-160, 160), NumberRange.new(0, 360)
		stars.Brightness, stars.LightEmission, stars.LightInfluence = 2.4, 0.8, 0
		stars.Parent = at
		table.insert(made, stars)
	end
	table.insert(grands, grand)
	return made
end

--[[ People stand still a good deal, and nothing trails off someone who does. ]]
function CosmeticController.Run(streak: { any }, moving: boolean)
	for _, item in ipairs(streak) do
		if item.Enabled ~= moving then
			item.Enabled = moving
		end
	end
end

--[[ OWNER over an owner's head, for everyone else: gold, with light running through it. ]]
local function tag(owner: Player, root: BasePart): Instance
	local gui = Instance.new("BillboardGui")
	gui.Name = "OwnerTag"
	gui.Size, gui.StudsOffsetWorldSpace = UDim2.fromScale(5.4, 1.35), Vector3.new(0, 5, 0)
	gui.MaxDistance, gui.LightInfluence, gui.ResetOnSpawn = 160, 0, false
	gui.Adornee = root
	gui.PlayerToHideFrom = owner
	local words = Instance.new("TextLabel")
	words.Size, words.BackgroundTransparency = UDim2.fromScale(1, 1), 1
	words.Font, words.TextScaled, words.Text = Enum.Font.FredokaOne, true, "👑 OWNER"
	words.TextColor3 = Color3.new(1, 1, 1)
	local edge = Instance.new("UIStroke")
	edge.Thickness, edge.Color = 2.5, Color3.fromRGB(58, 20, 92)
	edge.Parent = words
	local shine = Instance.new("UIGradient")
	shine.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 190, 50)), ColorSequenceKeypoint.new(0.42, Color3.fromRGB(255, 214, 92)),
		ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)), ColorSequenceKeypoint.new(0.58, Color3.fromRGB(255, 214, 92)), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 160, 40)),
	})
	shine.Rotation, shine.Offset = 15, Vector2.new(-1, 0)
	shine.Parent = words
	words.Parent = gui
	gui.Parent = Workspace
	TweenService:Create(shine, TweenInfo.new(1.3, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1, false, 1.4), { Offset = Vector2.new(1, 0) }):Play()
	return gui
end

local function undress(owner: Player)
	for _, item in ipairs(worn[owner] or {}) do
		item:Destroy()
	end
	worn[owner] = nil
end

local function dress(owner: Player)
	undress(owner)
	local character = owner.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local list: { Instance } = {}
	worn[owner] = list
	if owner:GetAttribute("Owner") then
		table.insert(list, tag(owner, root))
	end
	local trail = ShopConfig.Cosmetics[owner:GetAttribute("Trail") or ""]
	if trail then
		local holder = carrier(root, Vector3.one * 0.2, Vector3.new(0, -1.5, 0.5))
		local streak = CosmeticController.Streak(trail, holder, 1.5, Vector3.zero)
		table.insert(list, holder)
		task.spawn(function()
			local last = root.Position
			while holder.Parent do
				local dt = task.wait(0.1)
				local now = root.Position
				CosmeticController.Run(streak, (now - last).Magnitude / dt > 3)
				last = now
			end
		end)
	end
	local aura = ShopConfig.Cosmetics[owner:GetAttribute("Aura") or ""]
	local kind = aura and LOOKS[aura.Look or ""]
	if aura and kind then
		-- All round other people. Your own stays low, out of your eyes.
		local mine = owner == me
		local box = carrier(root, if mine then Vector3.new(6, 1, 6) else Vector3.new(4.6, 5.4, 4.6), Vector3.new(0, if mine then -2.6 else -0.4, 0))
		local sparks = Instance.new("ParticleEmitter")
		sparks.Texture = kind.Texture
		sparks.Color = CosmeticController.Colors(aura)
		sparks.Rate, sparks.Lifetime, sparks.Speed, sparks.Size = kind.Rate, kind.Life, kind.Speed, kind.Size
		sparks.Acceleration, sparks.LightEmission, sparks.LightInfluence = kind.Pull, kind.Glow, 0
		sparks.Brightness = 2
		sparks.RotSpeed, sparks.Rotation, sparks.SpreadAngle = kind.Spin, NumberRange.new(0, 360), Vector2.new(180, 180)
		sparks.Transparency = NumberSequence.new(0.1, 1)
		sparks.Parent = box
		table.insert(list, box)
	end
end

local function watch(owner: Player)
	owner:GetAttributeChangedSignal("Trail"):Connect(function()
		dress(owner)
	end)
	owner:GetAttributeChangedSignal("Aura"):Connect(function()
		dress(owner)
	end)
	owner:GetAttributeChangedSignal("Owner"):Connect(function()
		dress(owner)
	end)
	owner.CharacterRemoving:Connect(function()
		undress(owner)
	end)
	owner.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 10)
		dress(owner)
	end)
	dress(owner)
end

local started = false

function CosmeticController.Start()
	if started then
		return
	end
	started = true
	for _, owner in ipairs(Players:GetPlayers()) do
		task.spawn(watch, owner)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(undress)
	RunService.RenderStepped:Connect(stepGrands)

	TextChatService.OnIncomingMessage = function(message: TextChatMessage)
		local from = message.TextSource and Players:GetPlayerByUserId(message.TextSource.UserId)
		if from and (from:GetAttribute("Owner") or from:GetAttribute("Pass_VIP")) then
			local props = Instance.new("TextChatMessageProperties")
			props.PrefixText = (if from:GetAttribute("Owner") then '<font color="#FFD65C"><b>👑 [OWNER]</b></font> ' else '<font color="#FFC84A"><b>[VIP]</b></font> ') .. message.PrefixText
			return props
		end
		return nil
	end :: any

	;(Remotes.Get("FXEvent") :: RemoteEvent).OnClientEvent:Connect(function(payload)
		if type(payload) ~= "table" or payload.Kind ~= "SecondWind" then
			return
		end
		local who = Players:GetPlayerByUserId(payload.UserId)
		local root = who and who.Character and who.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local color = Color3.fromRGB(255, 110, 120)
			VFX.Blast(root.Position, 14, color)
			VFX.GroundRing(root.Position - Vector3.new(0, 2.6, 0), color, 22, 1)
			VFX.Sound("LevelUp", root, { 0.8, 1 })
		end
	end)
end

return CosmeticController
