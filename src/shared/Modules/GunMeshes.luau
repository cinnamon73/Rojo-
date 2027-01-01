--!strict
--[[
	GunMeshes — copies of the sculpted guns, hands, arms and crystal. Client only.

	The meshes are uploaded assets, kept as ready-made parts in the place under
	ServerStorage.GunBodies. CharacterService shares them when the game starts,
	in the same way as the enemy bodies.

	They are modelled by tools/blender_guns.py and uploaded by GunPublisher. If
	GunBodies is missing, guns show as plain bars and the output says so.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = script.Parent.Parent.Config
local GunConfig = require(Config.GunConfig)
local CharmConfig = require(Config.CharmConfig)
local PowerConfig = require(Config.PowerConfig)
local UpgradeConfig = require(Config.UpgradeConfig)
local Signal = require(script.Parent.Signal)
local Create = require(script.Parent.UI.Create)

local GunMeshes = {}

--[[ Fires (name) when a mesh becomes available. ]]
GunMeshes.Ready = Signal.new()

-- Set when the game runs, so changing a colour needs no new upload.
local MATERIALS: { [string]: { Color: Color3, Material: Enum.Material, Reflectance: number } } = {
	Steel = { Color = Color3.fromRGB(196, 203, 218), Material = Enum.Material.Metal, Reflectance = 0.06 },
	Iron = { Color = Color3.fromRGB(92, 97, 114), Material = Enum.Material.Metal, Reflectance = 0.03 },
	Brass = { Color = Color3.fromRGB(255, 190, 92), Material = Enum.Material.Metal, Reflectance = 0.08 },
	Wood = { Color = Color3.fromRGB(176, 98, 54), Material = Enum.Material.Wood, Reflectance = 0 },
	Leather = { Color = Color3.fromRGB(110, 72, 52), Material = Enum.Material.Leather, Reflectance = 0 },
	Glove = { Color = Color3.fromRGB(66, 58, 56), Material = Enum.Material.Leather, Reflectance = 0 },
	Cloth = { Color = Color3.fromRGB(58, 74, 112), Material = Enum.Material.Fabric, Reflectance = 0 },
	Paper = { Color = Color3.fromRGB(206, 176, 128), Material = Enum.Material.SmoothPlastic, Reflectance = 0 },
	Char = { Color = Color3.fromRGB(74, 62, 58), Material = Enum.Material.Leather, Reflectance = 0 },
	Rime = { Color = Color3.fromRGB(146, 182, 206), Material = Enum.Material.Leather, Reflectance = 0 },
	Navy = { Color = Color3.fromRGB(58, 80, 146), Material = Enum.Material.Leather, Reflectance = 0 },
	Violet = { Color = Color3.fromRGB(128, 66, 158), Material = Enum.Material.Leather, Reflectance = 0 },
	-- Relics: every colour is baked into the mesh.
	Paint = { Color = Color3.new(1, 1, 1), Material = Enum.Material.SmoothPlastic, Reflectance = 0 },
	Glow = { Color = Color3.new(1, 1, 1), Material = Enum.Material.Neon, Reflectance = 0 },
}
GunMeshes.Materials = MATERIALS

-- The colour of the glowing pieces of each mesh.
local glow: { [string]: Color3 } = {}
for id, gun in pairs(GunConfig.Guns) do
	glow[id] = gun.Color
end
for _, id in ipairs(PowerConfig.Order) do
	local power = PowerConfig.Get(id) :: PowerConfig.Power
	glow[power.Holder] = power.Color
	glow[power.Thrown] = power.Color
end
for _, upgrade in ipairs(UpgradeConfig.List) do
	if not CharmConfig.Shared[upgrade.Id] then
		glow[CharmConfig.MeshOf(upgrade.Id)] = upgrade.Color
	end
end

--[[ "Slide_Steel" is the steel of the slide; plain "Steel" is the body's. ]]
function GunMeshes.Split(name: string): (string?, string)
	local group, material = string.match(name, "^(%a+)_(%a+)$")
	return group, material or name
end

--[[ Makes a part look like its material. `owner` is the mesh, for its glow. ]]
function GunMeshes.Style(part: BasePart, owner: string)
	local _, material = GunMeshes.Split(part.Name)
	local look = MATERIALS[material]
	part.Color = if material == "Glow" then glow[owner] or look.Color else look.Color
	part.Material = look.Material
	part.Reflectance = look.Reflectance
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.Anchored = false
end

-- Each template is a Model whose parts carry an Offset attribute from the hand.
local templates: { [string]: Model } = {}
local started = false

--[[ Finds the shared meshes, once they have arrived. ]]
function GunMeshes.Preload()
	if started then
		return
	end
	started = true
	task.spawn(function()
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		local bodies = ReplicatedStorage:FindFirstChild("GunBodies")
		if not bodies then
			warn("[GunMeshes] ServerStorage.GunBodies is missing, so guns are plain bars. See GunPublisher.")
			return
		end
		for _, model in ipairs(bodies:GetChildren()) do
			for _, part in ipairs(model:GetChildren()) do
				GunMeshes.Style(part :: BasePart, model.Name)
			end
			templates[model.Name] = model :: Model
			GunMeshes.Ready:Fire(model.Name)
		end
	end)
end

function GunMeshes.Has(name: string): boolean
	return templates[GunConfig.BodyOf(name)] ~= nil
end

--[[
	Loose copies of a mesh's parts at `size`, placed around `origin`. `tint`
	recolours the glowing pieces, for an element. An evolved gun is its old mesh in
	new colours.
]]
function GunMeshes.Copy(name: string, size: number, origin: CFrame, tint: Color3?): { MeshPart }
	local copies = {}
	local gun = GunConfig.Get(name)
	local skin: { [string]: Color3 } = gun and gun.Skin or {}
	local shine = tint or (gun and gun.Base and gun.Color)
	local template = templates[GunConfig.BodyOf(name)]
	if template then
		for _, part in ipairs(template:GetChildren()) do
			local copy = part:Clone() :: MeshPart
			copy.Size = (part :: MeshPart).Size * size
			copy.CFrame = origin * CFrame.new((part:GetAttribute("Offset") :: Vector3) * size)
			copy:SetAttribute("Mesh", name)
			local _, material = GunMeshes.Split(part.Name)
			if shine and material == "Glow" then
				copy.Color = shine
			elseif skin[material] then
				copy.Color = skin[material]
			end
			table.insert(copies, copy)
		end
	end
	return copies
end

-- The gloves made of metal, for the hands of a robot arm. What is not here is left off.
local ROBOT: { [string]: string } = { Glove = "Steel", Steel = "Iron", Brass = "Brass" }

--[[ Like Copy, for a hand: a robot's, without the sleeve. ]]
function GunMeshes.Robot(name: string, size: number): { MeshPart }
	local list = {}
	for _, part in ipairs(GunMeshes.Copy(name, size, CFrame.identity)) do
		local _, material = GunMeshes.Split(part.Name)
		local look = MATERIALS[ROBOT[material] or ""]
		if look then
			part.Color, part.Material, part.Reflectance = look.Color:Lerp(Color3.new(), 0.2), look.Material, look.Reflectance
			table.insert(list, part)
		else
			part:Destroy()
		end
	end
	return list
end

--[[ Swaps a held gun's stand-in for the real thing. Safe to call twice. ]]
function GunMeshes.Dress(tool: Tool)
	local gunId = tool:GetAttribute("GunId") :: string?
	local gun = GunConfig.Get(gunId)
	local handle = tool:FindFirstChild("Handle") :: BasePart?
	if not gun or not handle or not GunMeshes.Has(gun.Id) or tool:GetAttribute("Dressed") then
		return
	end
	tool:SetAttribute("Dressed", true)
	for _, child in ipairs(tool:GetChildren()) do
		if child.Name == "StandIn" then
			(child :: BasePart).Transparency = 1
		end
	end
	local tint = GunConfig.ColorOf(gun.Id, tool:GetAttribute("Element") :: string?)
	for _, part in ipairs(GunMeshes.Copy(gun.Id, gun.Size, handle.CFrame, tint)) do
		local weld = Instance.new("Weld")
		weld.C0 = handle.CFrame:ToObjectSpace(part.CFrame)
		weld.Part0 = handle
		weld.Part1 = part
		weld.Parent = part
		part.Parent = tool
	end
end

--[[ A little picture of a mesh, side on, for a card. ]]
function GunMeshes.Picture(mesh: string, parent: Instance, tint: Color3?, size: UDim2?, position: UDim2?)
	local viewport = Create.new("ViewportFrame", {
		Size = size or UDim2.fromOffset(104, 76), Position = position or UDim2.fromOffset(6, 10), BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(170, 170, 180), LightColor = Color3.new(1, 1, 1),
		LightDirection = Vector3.new(-1, -1, -0.5), Parent = parent,
	}) :: ViewportFrame
	local model = Instance.new("Model")
	for _, part in ipairs(GunMeshes.Copy(mesh, 1, CFrame.identity, tint)) do
		part.Anchored = true
		part.Parent = model
	end
	model.Parent = viewport

	local centre, extents = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	-- Side on, from slightly above, far enough back to fit the longest gun.
	local away = math.max(extents.Z, extents.Y * 1.4) * 1.5 + 0.6
	local from = Vector3.new(away, away * 0.18, -away * 0.25)
	camera.CFrame = CFrame.lookAt(centre.Position + from, centre.Position)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

return GunMeshes
