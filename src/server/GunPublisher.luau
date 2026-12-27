--!strict
--[[
	GunPublisher — uploads the gun meshes. NOT part of the running game.

	With the game stopped, paste this into Studio's command bar:

	  require(game.ServerScriptService.GunPublisher:Clone()).Run()

	It turns the data in GunMeshData into meshes, uploads each one to whoever owns
	the experience, and leaves finished parts in ServerStorage.GunBodies. Anything
	already uploaded and unchanged is skipped, so it is safe to run again: after
	an interruption, or after tools/blender_guns.py or blender_charms.py has made
	something new.

	:Clone() matters. Studio remembers a required module for the whole session, and
	a fresh copy is the only way to be sure of running the current one.
]]

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

-- The same goes for everything this uses, so it gets copies too. They sit side by
-- side as the originals do, because they find each other by their parents.
local fresh = Instance.new("Folder")
for _, name in ipairs({ "Config", "Modules" }) do
	ReplicatedStorage[name]:Clone().Parent = fresh
end
local GunMeshes = require((fresh :: any).Modules.GunMeshes)

local GunPublisher = {}

-- Position, normal and a shade. Painted meshes have a red, green and blue instead.
local VERTEX_BYTES, PAINTED_BYTES = 10, 12
local POSITION_SCALE = 1 / 4000
local WORKERS = 2 -- Roblox refuses uploads that come too fast
local TRIES = 7

-- A strip of every material's colour from dark to bright, used only if uploading
-- turns out to throw vertex colours away.
local PALETTE_WIDTH, PALETTE_ROW = 256, 8
local ROWS = { "Steel", "Iron", "Brass", "Wood", "Leather", "Glove", "Cloth", "Glow", "Paper", "Char", "Rime", "Navy", "Violet" }

local decode: { [number]: number } = {}
for i = 1, 64 do
	decode[string.byte("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", i)] = i - 1
end

--[[ Base64 text to bytes. ]]
local function bytesOf(text: string): buffer
	local length = #text
	local padding = if string.sub(text, -2) == "==" then 2 elseif string.sub(text, -1) == "=" then 1 else 0
	local out = buffer.create(length // 4 * 3 - padding)
	local size = buffer.len(out)
	local at = 0
	for i = 1, length, 4 do
		local a, b, c, d = string.byte(text, i, i + 3)
		local bits = decode[a] * 262144 + decode[b] * 4096 + (decode[c] or 0) * 64 + (decode[d] or 0)
		buffer.writeu8(out, at, bits // 65536)
		if at + 1 < size then
			buffer.writeu8(out, at + 1, bits // 256 % 256)
		end
		if at + 2 < size then
			buffer.writeu8(out, at + 2, bits % 256)
		end
		at += 3
	end
	return out
end

--[[ Changes when the data does. ]]
local function fingerprint(source: any): string
	local hash = 5381
	for _, text in ipairs({ source.Vertices, source.Triangles }) do
		for i = 1, #text, 7 do
			hash = (hash * 33 + string.byte(text, i)) % 4294967296
		end
	end
	return string.format("%d-%d-%d", #source.Vertices, #source.Triangles, hash)
end

--[[ The mesh, and where its middle was: a MeshPart sits at its own middle. ]]
local function buildMesh(material: string, source: any): (any, Vector3)
	local vertices, triangles = bytesOf(source.Vertices), bytesOf(source.Triangles)
	local stride = if source.Painted then PAINTED_BYTES else VERTEX_BYTES
	local count = buffer.len(vertices) // stride
	local function position(i: number): Vector3
		local at = i * stride
		return Vector3.new(
			buffer.readi16(vertices, at) * POSITION_SCALE,
			buffer.readi16(vertices, at + 2) * POSITION_SCALE,
			buffer.readi16(vertices, at + 4) * POSITION_SCALE
		)
	end
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for i = 0, count - 1 do
		local p = position(i)
		low, high = low:Min(p), high:Max(p)
	end
	local centre = (low + high) / 2

	local _, base = GunMeshes.Split(material)
	local row = (table.find(ROWS, base) or 1) - 0.5 -- painted ones never use the palette
	local mesh = AssetService:CreateEditableMesh()
	local points, normals, colors, uvs = {}, {}, {}, {}
	for i = 0, count - 1 do
		local at = i * stride
		local shade = buffer.readu8(vertices, at + 9) / 255
		points[i] = mesh:AddVertex(position(i) - centre)
		normals[i] = mesh:AddNormal(Vector3.new(
			buffer.readi8(vertices, at + 6), buffer.readi8(vertices, at + 7), buffer.readi8(vertices, at + 8)
		).Unit)
		local color = Color3.new(shade, shade, shade)
		if source.Painted then
			color = Color3.fromRGB(
				buffer.readu8(vertices, at + 9), buffer.readu8(vertices, at + 10), buffer.readu8(vertices, at + 11)
			)
		end
		colors[i] = mesh:AddColor(color, 1)
		uvs[i] = mesh:AddUV(Vector2.new((shade * (PALETTE_WIDTH - 1) + 0.5) / PALETTE_WIDTH, row / #ROWS))
	end
	for at = 0, buffer.len(triangles) - 6, 6 do
		local a, b, c = buffer.readu16(triangles, at), buffer.readu16(triangles, at + 2), buffer.readu16(triangles, at + 4)
		local face = mesh:AddTriangle(points[a], points[b], points[c])
		mesh:SetFaceNormals(face, { normals[a], normals[b], normals[c] })
		mesh:SetFaceColors(face, { colors[a], colors[b], colors[c] })
		mesh:SetFaceUVs(face, { uvs[a], uvs[b], uvs[c] })
	end
	return mesh, centre
end

--[[ Tries again with longer and longer waits: refusals are usually "too fast". ]]
local function insist(what: string, attempt: () -> any): any
	local problem = "?"
	for try = 1, TRIES do
		local ok, result = pcall(attempt)
		if ok then
			return result
		end
		problem = tostring(result)
		if string.find(problem, "PermissionDenied") then
			break -- waiting will not help
		end
		if try < TRIES then
			task.wait(2 ^ try)
		end
	end
	error(what .. ": " .. problem, 0)
end

local function upload(object: any, kind: Enum.AssetType, name: string): number
	return insist("upload", function()
		local result, id = AssetService:CreateAssetAsync(object, kind, {
			Name = name,
			Description = "RNG Armory guns",
			CreatorId = game.CreatorId,
			CreatorType = (Enum.AssetCreatorType :: any)[game.CreatorType.Name],
		})
		assert(result == Enum.CreateAssetResult.Success, tostring(result))
		return id
	end)
end

--[[ Did the baked shading survive being uploaded? ]]
local function keptColors(id: number): boolean
	local mesh = insist("read back", function()
		return AssetService:CreateEditableMeshAsync(Content.fromUri("rbxassetid://" .. id))
	end)
	for _, color in ipairs(mesh:GetColors()) do
		local value = mesh:GetColor(color)
		if value and value.R < 0.9 then
			return true
		end
	end
	return false
end

local function uploadPalette(): string
	local height = #ROWS * PALETTE_ROW
	local pixels = buffer.create(PALETTE_WIDTH * height * 4)
	for y = 0, height - 1 do
		local color = GunMeshes.Materials[ROWS[y // PALETTE_ROW + 1]].Color
		for x = 0, PALETTE_WIDTH - 1 do
			local at, shade = (y * PALETTE_WIDTH + x) * 4, x / (PALETTE_WIDTH - 1)
			buffer.writeu8(pixels, at, math.floor(color.R * shade * 255 + 0.5))
			buffer.writeu8(pixels, at + 1, math.floor(color.G * shade * 255 + 0.5))
			buffer.writeu8(pixels, at + 2, math.floor(color.B * shade * 255 + 0.5))
			buffer.writeu8(pixels, at + 3, 255)
		end
	end
	local image = AssetService:CreateEditableImage({ Size = Vector2.new(PALETTE_WIDTH, height) })
	image:WritePixelsBuffer(Vector2.zero, Vector2.new(PALETTE_WIDTH, height), pixels)
	return "rbxassetid://" .. upload(image, Enum.AssetType.Image, "Guns_Palette")
end

function GunPublisher.Run()
	assert(not RunService:IsRunning(), "Stop the game first: this only works while editing.")

	local bodies = ServerStorage:FindFirstChild("GunBodies")
	if not bodies then
		bodies = Instance.new("Folder")
		bodies.Name = "GunBodies"
		bodies.Parent = ServerStorage
	end
	-- Two at once would upload everything twice.
	if os.time() - (bodies:GetAttribute("BusyAt") or 0) < 30 then
		warn("[GunPublisher] Already running. Wait for ALL DONE.")
		return
	end
	bodies:SetAttribute("BusyAt", os.time())

	type Job = { Gun: string, Material: string, Source: any, Hash: string }
	local jobs: { Job } = {}
	local total = 0
	for _, folder in ipairs(ServerScriptService.GunMeshData:GetChildren()) do
		for _, module in ipairs(folder:GetChildren()) do
			total += 1
			local source = require(module:Clone()) :: any
			local hash = fingerprint(source)
			local model = bodies:FindFirstChild(folder.Name)
			local old = model and model:FindFirstChild(module.Name)
			if not old or old:GetAttribute("Hash") ~= hash then
				table.insert(jobs, { Gun = folder.Name, Material = module.Name, Source = source, Hash = hash })
			end
		end
	end
	print(string.format("[GunPublisher] uploading %d of %d meshes. Leave Studio open; this takes a few minutes.", #jobs, total))

	local finished, failed, working = 0, 0, 0
	local shaded: boolean? = nil

	local function publish(job: Job)
		local name = job.Gun .. "_" .. job.Material
		local mesh, centre = buildMesh(job.Material, job.Source)
		local id = upload(mesh, Enum.AssetType.Mesh, "Gun_" .. name)
		local part = insist("load", function()
			return AssetService:CreateMeshPartAsync(Content.fromUri("rbxassetid://" .. id), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
			})
		end) :: MeshPart
		-- One is enough to know, but not a glowing one: those are nearly white.
		if shaded == nil and not string.find(job.Material, "Glow") then
			shaded = true -- so the other worker does not ask as well
			shaded = keptColors(id)
			print("[GunPublisher] shading kept: " .. tostring(shaded))
		end

		part.Name = job.Material
		GunMeshes.Style(part, job.Gun)
		part:SetAttribute("Offset", centre)
		part:SetAttribute("Hash", job.Hash)
		local model = bodies:FindFirstChild(job.Gun)
		if not model then
			model = Instance.new("Model")
			model.Name = job.Gun
			model.Parent = bodies
		end
		local old = model:FindFirstChild(job.Material)
		if old then
			old:Destroy()
		end
		part.Parent = model
		finished += 1
		print(string.format("[GunPublisher] %d/%d %s %d", finished, #jobs, name, id))
	end

	local next = 1
	for _ = 1, math.min(WORKERS, #jobs) do
		working += 1
		task.spawn(function()
			while jobs[next] do
				local job = jobs[next]
				next += 1
				local ok, err = pcall(publish, job)
				if not ok then
					failed += 1
					warn(string.format("[GunPublisher] %s %s failed: %s", job.Gun, job.Material, tostring(err)))
					if finished == 0 then
						next = #jobs + 1 -- nothing works at all, so do not try the rest
					end
				end
			end
			working -= 1
		end)
	end
	while working > 0 do
		bodies:SetAttribute("BusyAt", os.time())
		task.wait(0.2)
	end
	bodies:SetAttribute("BusyAt", nil)

	-- Pieces of an older model that the new one does not have would show on top
	-- of it. Only once everything is in, so a failed run never leaves holes.
	if failed == 0 then
		for _, model in ipairs(bodies:GetChildren()) do
			local folder = ServerScriptService.GunMeshData:FindFirstChild(model.Name)
			for _, part in ipairs(model:GetChildren()) do
				if not folder or not folder:FindFirstChild(part.Name) then
					part:Destroy()
				end
			end
			if #model:GetChildren() == 0 then
				model:Destroy()
			end
		end
	end

	if shaded == false then
		local ok, palette = pcall(uploadPalette)
		if ok then
			bodies:SetAttribute("Palette", palette)
		else
			failed += 1
			warn("[GunPublisher] palette failed: " .. tostring(palette))
		end
	end
	local palette = bodies:GetAttribute("Palette")
	if palette then
		for _, part in ipairs(bodies:GetDescendants()) do
			if part:IsA("MeshPart") and not string.find(part.Name, "Glow") and part.Name ~= "Paint" then
				part.TextureID = palette :: string
			end
		end
	end

	if finished == 0 and failed > 0 then
		warn("[GunPublisher] Nothing could be uploaded. The reason is in the lines above.")
	elseif failed == 0 then
		print("[GunPublisher] ALL DONE. Press Play.")
	else
		warn(string.format("[GunPublisher] %d failed. Run the same line again to retry just those.", failed))
	end
end

return GunPublisher
