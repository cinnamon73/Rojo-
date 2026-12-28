--!strict
--[[
	SunPublisher — uploads the sun that hangs in the sky. NOT part of the running game.

	With the game stopped, paste this into Studio's command bar:

	  require(game.ServerScriptService.SunPublisher:Clone()).Run()

	It turns the data in SunMeshData (made by tools/sun/pack_sun.py) into meshes, uploads
	them to whoever owns the experience, and leaves the finished model in ServerStorage.Sun.
	What is already uploaded and unchanged is kept, so it is safe to run again.
	While there is no ServerStorage.Sun, the moon is up instead.
]]

local AssetService = game:GetService("AssetService")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local SunPublisher = {}

local RADIUS = 10 -- of the face, in the stored model; AtmosphereConfig.Sun.ModelRadius
local GLOW = "rbxassetid://133580980652902" -- tools/meshes/sun/halo.png

local function plain(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

--[[ The same mesh, always drawn in full. Left to itself Roblox swaps anything over 500 studs
     off for its roughest version, and the sun is always further than that. ]]
local function inFull(part: MeshPart): MeshPart
	if part.RenderFidelity == Enum.RenderFidelity.Precise then
		return part:Clone()
	end
	return AssetService:CreateMeshPartAsync(Content.fromUri(part.MeshId), {
		CollisionFidelity = Enum.CollisionFidelity.Box,
		RenderFidelity = Enum.RenderFidelity.Precise,
	})
end

--[[ The model, looking along -Z. `shape` gives a fresh part for a mesh. ]]
function SunPublisher.Assemble(index: any, shape: (hash: string) -> BasePart): Model
	local model = Instance.new("Model")
	model.Name = "Sun"
	model:SetAttribute("MadeBy", "SunPublisher")
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.Transparency = 1
	root.CFrame = CFrame.identity
	plain(root)
	root.Parent = model
	model.PrimaryPart = root

	for _, mesh in ipairs(index.Meshes) do
		local part = shape(mesh.Hash)
		part.Name = mesh.Name
		part.Size = mesh.Size * RADIUS
		part.CFrame = CFrame.new(mesh.Middle * RADIUS)
		part.Color = Color3.new(1, 1, 1)
		part.Material = Enum.Material.Neon -- shows its own colours, however dark the night
		part:SetAttribute("Hash", mesh.Hash)
		plain(part)
		part.Parent = model
	end

	-- A plain disc inside the head. It is not a mesh, so it is always there: if a piece of
	-- the face is ever missing, what shows is dark red and not the sky.
	local back = Instance.new("Part")
	back.Name = "Back"
	back.Shape = Enum.PartType.Cylinder
	back.Size = Vector3.new(0.02, 1.84, 1.84) * RADIUS
	back.CFrame = CFrame.new(0, 0, 0.015 * RADIUS) * CFrame.Angles(0, math.rad(90), 0)
	back.Color = Color3.fromRGB(120, 16, 8)
	back.Material = Enum.Material.Neon
	plain(back)
	back.Parent = model

	-- The red glow, on a clear sheet behind the rays. Twice, or it is too faint.
	local halo = Instance.new("Part")
	halo.Name = "Halo"
	halo.Size = Vector3.new(4 * RADIUS, 4 * RADIUS, 0.05)
	halo.CFrame = CFrame.new(0, 0, 0.05 * RADIUS)
	halo.Transparency = 1
	plain(halo)
	for _ = 1, 2 do
		local glow = Instance.new("Decal")
		glow.Name = "Glow"
		glow.Face = Enum.NormalId.Front
		glow.Texture = GLOW
		glow.Parent = halo
	end
	halo.Parent = model
	return model
end

function SunPublisher.Run()
	assert(not RunService:IsRunning(), "Stop the game first: this only works while editing.")
	local folder = ServerScriptService.SunMeshData
	local index = require((folder :: any).Index:Clone()) :: any
	local publisher = require((ServerScriptService :: any).BossPublisher:Clone()) :: any

	local old = ServerStorage:FindFirstChild("Sun")
	if old and old:GetAttribute("MadeBy") ~= "SunPublisher" then
		warn("[SunPublisher] ServerStorage.Sun is someone else's, so nothing was done.")
		return
	end
	local store = ServerStorage:FindFirstChild("SunMeshes")
	if store and os.time() - (store:GetAttribute("BusyAt") or 0) < 60 then
		warn("[SunPublisher] Already running. Wait for ALL DONE.")
		return
	end
	if not store then
		store = Instance.new("Folder")
		store.Name = "SunMeshes"
		store.Parent = ServerStorage
	end
	store:SetAttribute("BusyAt", os.time())

	local ready: { [string]: BasePart } = {}
	for _, place in { store, old } :: { any } do
		for _, part in place:GetChildren() do
			local hash = part:GetAttribute("Hash")
			if hash then
				ready[hash] = part
			end
		end
	end

	local full: { [string]: MeshPart } = {}
	local ok, problem = pcall(function()
		local data = publisher.Read(folder, index)
		for i, mesh in ipairs(index.Meshes) do
			if not ready[mesh.Hash] then
				local part = publisher.Publish(data, mesh, "Sun_", "RNG Armory sun")
				part:SetAttribute("Hash", mesh.Hash)
				part.Parent = store
				ready[mesh.Hash] = part
			end
			full[mesh.Hash] = full[mesh.Hash] or inFull(ready[mesh.Hash] :: any)
			store:SetAttribute("BusyAt", os.time())
			print(string.format("[SunPublisher] %d/%d %s", i, #index.Meshes, mesh.Name))
		end
	end)
	if not ok then
		store:SetAttribute("BusyAt", nil)
		warn("[SunPublisher] Stopped: " .. tostring(problem) .. " Run the same line again to carry on.")
		return
	end

	local model = SunPublisher.Assemble(index, function(hash)
		local part = full[hash]:Clone()
		part:SetAttribute("Shape", nil)
		return part
	end)
	if old then
		old:Destroy()
	end
	store:Destroy()
	model.Parent = ServerStorage
	print("[SunPublisher] ALL DONE. The sun is in ServerStorage.Sun. Save the place, then press Play.")
end

return SunPublisher
