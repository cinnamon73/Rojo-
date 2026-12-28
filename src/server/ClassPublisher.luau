--!strict
--[[
	ClassPublisher — uploads the classes' bodies. NOT part of the running game.

	With the game stopped, paste this into Studio's command bar:

	  require(game.ServerScriptService.ClassPublisher:Clone()).Run()

	It turns the data in ClassMeshData into meshes and textures, uploads them to whoever
	owns the experience, and leaves a model of each class in ServerStorage.ClassBodies.
	Safe to run again: only what is missing or has changed goes up.

	Each body goes up as one mesh with bones. If Roblox does not keep the bones, it goes
	up again as a stiff piece for every limb. Run(true) asks for the pieces straight
	away, in case the bones are kept but do not bend.
]]

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

-- Fresh copies, or Studio may hand back ones it remembers from before the last sync.
local BossPublisher = require((ServerScriptService :: any).BossPublisher:Clone()) :: any
local ClassBody = require((ReplicatedStorage :: any).Modules.ClassBody:Clone()) :: any
local ClassBodyConfig = require((ReplicatedStorage :: any).Config.ClassBodyConfig:Clone()) :: any

local ClassPublisher = {}

local VERTEX_BYTES = 21 -- place, normal, place on the texture, four bones and their weights
local PALETTE_BYTES = 768
local ENLARGE = 2 -- Roblox smooths textures, which would blur pixels this big
local SHARE = 77 -- of 255: a stiff piece keeps faces a limb moves this much, so none gape

type Mesh = { At: number, Vertices: number, Triangles: number, Unit: number, Middle: Vector3 }

--[[ How much of a corner a limb moves, from 0 to 255. ]]
local function share(data: buffer, at: number, limb: number): number
	local total = 0
	for k = 0, 3 do
		if buffer.readu8(data, at + 13 + k) == limb - 1 then
			total += buffer.readu8(data, at + 17 + k)
		end
	end
	return total
end

--[[ `limb` keeps only that limb's faces. `jointed` gives it bones. Returns the mesh and
     its middle, in studs from the floor under the body; nil if nothing is left. ]]
function ClassPublisher.Build(data: buffer, source: Mesh, limb: number?, jointed: boolean): (any, Vector3)
	local first = source.At + source.Vertices * VERTEX_BYTES
	local faces: { { number } } = {}
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	local function place(corner: number): Vector3
		local at = source.At + corner * VERTEX_BYTES
		return Vector3.new(buffer.readi16(data, at), buffer.readi16(data, at + 2), buffer.readi16(data, at + 4)) * source.Unit + source.Middle
	end
	for i = 0, source.Triangles - 1 do
		local at = first + i * 6
		local face = { buffer.readu16(data, at), buffer.readu16(data, at + 2), buffer.readu16(data, at + 4) }
		local keep = limb == nil
		if limb then
			for _, corner in ipairs(face) do
				keep = keep or share(data, source.At + corner * VERTEX_BYTES, limb) >= SHARE
			end
		end
		if keep then
			table.insert(faces, face)
			for _, corner in ipairs(face) do
				local spot = place(corner)
				low, high = low:Min(spot), high:Max(spot)
			end
		end
	end
	if #faces == 0 then
		return nil, Vector3.zero
	end
	local middle = (low + high) / 2

	local mesh = AssetService:CreateEditableMesh() :: any
	local bones: { number } = {}
	if jointed then
		for index, entry in ipairs(ClassBodyConfig.Limbs) do
			bones[index] = mesh:AddBone({ Name = entry[1], CFrame = CFrame.new((entry[3] :: Vector3) - middle) })
		end
	end
	local points: { [number]: number }, normals: { [number]: number }, spots: { [number]: number } = {}, {}, {}
	for _, face in ipairs(faces) do
		for _, corner in ipairs(face) do
			if points[corner] then
				continue
			end
			local at = source.At + corner * VERTEX_BYTES
			local point = mesh:AddVertex(place(corner) - middle)
			points[corner] = point
			normals[corner] = mesh:AddNormal(Vector3.new(
				buffer.readi8(data, at + 6), buffer.readi8(data, at + 7), buffer.readi8(data, at + 8)
			).Unit)
			spots[corner] = mesh:AddUV(Vector2.new(buffer.readu16(data, at + 9), buffer.readu16(data, at + 11)) / 65535)
			if jointed then
				local ids, weights = {}, {}
				for k = 0, 3 do
					local weight = buffer.readu8(data, at + 17 + k)
					if weight > 0 then
						table.insert(ids, bones[buffer.readu8(data, at + 13 + k) + 1])
						table.insert(weights, weight / 255)
					end
				end
				mesh:SetVertexBones(point, ids)
				mesh:SetVertexBoneWeights(point, weights)
			end
		end
		local a, b, c = face[1], face[2], face[3]
		local id = mesh:AddTriangle(points[a], points[b], points[c])
		mesh:SetFaceNormals(id, { normals[a], normals[b], normals[c] })
		mesh:SetFaceUVs(id, { spots[a], spots[b], spots[c] })
	end
	return mesh, middle
end

--[[ The painted texture: a list of colours, then which one each pixel is. ]]
function ClassPublisher.Picture(data: buffer, at: number, side: number): (buffer, number)
	local size = side * ENLARGE
	local pixels = buffer.create(size * size * 4)
	for y = 0, size - 1 do
		local row = at + PALETTE_BYTES + (y // ENLARGE) * side
		for x = 0, size - 1 do
			local color = at + buffer.readu8(data, row + x // ENLARGE) * 3
			local to = (y * size + x) * 4
			buffer.writeu8(pixels, to, buffer.readu8(data, color))
			buffer.writeu8(pixels, to + 1, buffer.readu8(data, color + 1))
			buffer.writeu8(pixels, to + 2, buffer.readu8(data, color + 2))
			buffer.writeu8(pixels, to + 3, 255)
		end
	end
	return pixels, size
end

local function upload(object: any, kind: Enum.AssetType, name: string): string
	local id = BossPublisher.Insist("upload", function()
		local result, assetId = AssetService:CreateAssetAsync(object, kind, {
			Name = "Class_" .. name,
			Description = "RNG Armory classes",
			CreatorId = game.CreatorId,
			CreatorType = (Enum.AssetCreatorType :: any)[game.CreatorType.Name],
		})
		assert(result == Enum.CreateAssetResult.Success, tostring(result))
		return assetId
	end)
	pcall(function()
		object:Destroy()
	end)
	return "rbxassetid://" .. id
end

local function load(uri: string): MeshPart
	return BossPublisher.Insist("load", function()
		return AssetService:CreateMeshPartAsync(Content.fromUri(uri), {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Precise,
		})
	end)
end

--[[ Did the bones survive being uploaded? ]]
local function keptBones(uri: string): boolean
	local ok, count = pcall(function()
		local mesh = AssetService:CreateEditableMeshAsync(Content.fromUri(uri)) :: any
		local bones = #mesh:GetBones()
		mesh:Destroy()
		return bones
	end)
	return ok and count >= #ClassBodyConfig.Limbs
end

local function finish(part: MeshPart, name: string, offset: Vector3, model: Model)
	part.Name = name
	part.Color = Color3.new(1, 1, 1)
	part.Material = Enum.Material.SmoothPlastic
	part.DoubleSided = true
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part:SetAttribute("Offset", offset)
	part.CFrame = CFrame.new(offset)
	part.Parent = model
end

--[[ One mesh that bends, or nil if Roblox would not have it. ]]
local function skin(data: buffer, body: any, picture: string, model: Model): boolean
	local built, mesh, middle = pcall(ClassPublisher.Build, data, body.Skin, nil, true)
	if not built then
		warn("[ClassPublisher] no bones: " .. tostring(mesh))
		return false
	end
	local uri = upload(mesh, Enum.AssetType.Mesh, body.Name)
	if not keptBones(uri) then
		return false
	end
	local part = load(uri)
	part.TextureID = picture
	local have = ClassBody.Bones(part)
	for _, entry in ipairs(ClassBodyConfig.Limbs) do
		local bone = have[entry[1]]
		if not bone then
			bone = Instance.new("Bone")
			bone.Name = entry[1]
			bone.Parent = part
		end
		bone.CFrame = CFrame.new((entry[3] :: Vector3) - middle)
	end
	finish(part, "Skin", middle, model)
	return true
end

local function pieces(data: buffer, body: any, picture: string, model: Model)
	for index, entry in ipairs(ClassBodyConfig.Limbs) do
		local name = entry[1] :: string
		local mesh, middle = ClassPublisher.Build(data, body.Skin, index, false)
		if mesh then
			local part = load(upload(mesh, Enum.AssetType.Mesh, body.Name .. "_" .. name))
			part.TextureID = picture
			part:SetAttribute("Limb", name)
			finish(part, name .. "Piece", middle - (entry[3] :: Vector3), model)
			print(string.format("[ClassPublisher] %s, piece %d of %d", body.Name, index, #ClassBodyConfig.Limbs))
		end
	end
end

local function publish(data: buffer, side: number, body: any, stiff: boolean): Model
	local model = Instance.new("Model")
	model.Name = body.Name
	local pixels, size = ClassPublisher.Picture(data, body.Texture, side)
	local image = AssetService:CreateEditableImage({ Size = Vector2.new(size, size) })
	image:WritePixelsBuffer(Vector2.zero, Vector2.new(size, size), pixels)
	local picture = upload(image, Enum.AssetType.Image, body.Name .. "_Paint")
	local bends = not stiff and skin(data, body, picture, model)
	if not bends then
		pieces(data, body, picture, model)
	end
	for _, glow in ipairs(body.Glows) do
		local at = Vector3.zero
		for _, entry in ipairs(ClassBodyConfig.Limbs) do
			at = if entry[1] == glow.Limb then entry[3] else at
		end
		local mesh, middle = ClassPublisher.Build(data, glow.Mesh, nil, false)
		local part = load(upload(mesh, Enum.AssetType.Mesh, body.Name .. "_Glow" .. glow.Limb))
		part:SetAttribute("Limb", glow.Limb)
		finish(part, glow.Limb .. "Glow", middle - at, model)
		part.Material = Enum.Material.Neon
		part.Color = glow.Color
		part.CastShadow = false
	end
	model:SetAttribute("Hash", body.Hash)
	model:SetAttribute("Bends", bends)
	model:SetAttribute("Whole", #model:GetDescendants())
	return model
end

function ClassPublisher.Run(stiff: boolean?)
	assert(not RunService:IsRunning(), "Stop the game first: this only works while editing.")
	local folder = ServerScriptService.ClassMeshData
	local index = require((folder :: any).Index:Clone()) :: any
	local store = ServerStorage:FindFirstChild(ClassBody.FOLDER)
	if not store then
		store = Instance.new("Folder")
		store.Name = ClassBody.FOLDER
		store.Parent = ServerStorage
	end
	-- Two at once would upload everything twice.
	if os.time() - (store:GetAttribute("BusyAt") or 0) < 90 then
		warn("[ClassPublisher] Already running. Wait for ALL DONE.")
		return
	end
	store:SetAttribute("BusyAt", os.time())

	local ok, problem = pcall(function()
		local data = BossPublisher.Unpack(folder, index.Chunks, index.Bytes)
		for number, body in ipairs(index.Bodies) do
			local old = store:FindFirstChild(body.Name)
			if old and old:GetAttribute("Hash") == body.Hash and not (stiff and old:GetAttribute("Bends")) then
				continue
			end
			print(string.format("[ClassPublisher] %d/%d %s...", number, #index.Bodies, body.Name))
			store:SetAttribute("BusyAt", os.time())
			local model = publish(data, index.Side, body, stiff == true)
			if old then
				old:Destroy()
			end
			model.Parent = store
			print(string.format("[ClassPublisher] %s is in. Bends: %s", body.Name, tostring(model:GetAttribute("Bends"))))
		end
	end)
	store:SetAttribute("BusyAt", nil)
	if not ok then
		warn("[ClassPublisher] Stopped: " .. tostring(problem))
		warn("[ClassPublisher] Run the same line again to carry on from here.")
		return
	end
	print("[ClassPublisher] ALL DONE. Save the place, then press Play and look at the class shrines.")
end

return ClassPublisher
