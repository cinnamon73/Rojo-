--!strict
--[[
	CosmeticController — the trails and auras people wear, the VIP tag in the chat, and the
	flash when a Second Wind saves someone. What anyone wears is the Trail and Aura attributes
	on their Player, set by ShopService. PetController gives the trail to their pets.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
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

--[[
	A bought trail coming off a part: a glowing ribbon as wide as `wide` with a pale core, and
	sparks left hanging in the air behind it. For people and for their pets. Everything in the
	list has an Enabled of its own.
]]
function CosmeticController.Streak(look: ShopConfig.Cosmetic, part: BasePart, wide: number, middle: Vector3): { any }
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

--[[ People stand still a good deal, and nothing trails off someone who does. ]]
function CosmeticController.Run(streak: { any }, moving: boolean)
	for _, item in ipairs(streak) do
		if item.Enabled ~= moving then
			item.Enabled = moving
		end
	end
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

	TextChatService.OnIncomingMessage = function(message: TextChatMessage)
		local from = message.TextSource and Players:GetPlayerByUserId(message.TextSource.UserId)
		if from and from:GetAttribute("Pass_VIP") then
			local props = Instance.new("TextChatMessageProperties")
			props.PrefixText = '<font color="#FFC84A"><b>[VIP]</b></font> ' .. message.PrefixText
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
