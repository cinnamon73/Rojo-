--!strict
--[[
	BossPublisher — uploads the bosses' bodies. NOT part of the running game.

	With the game stopped, paste this into Studio's command bar:

	  require(game.ServerScriptService.BossPublisher:Clone()).Run()

	It turns the data in BossMeshData into meshes, uploads each one to whoever owns the
	experience, and puts them together into jointed models in ServerStorage.EnemyModels,
	next to the others, one for each stage of each boss. It only ever replaces models it
	made itself. Uploaded meshes are kept in ServerStorage.BossMeshes, so it is safe to
	run again: after an interruption, or after tools/pack_bosses.py has made something
	new, only what is missing goes up.

	:Clone() matters. Studio remembers a required module for the whole session, and a
	fresh copy is the only way to be sure of running the current one.
]]

local AssetService = game:GetService("AssetService")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local BossPublisher = {}

local VERTEX_BYTES = 12 -- position, normal, colour
local WORKERS = 2 -- Roblox refuses uploads that come too fast
local TRIES = 7

type Mesh = { Name: string, Hash: string, At: number, Vertices: number, Triangles: number, Unit: number }

local decode: { [number]: number } = {}
for i = 1, 64 do
	decode[string.byte("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", i)] = i - 1
end

--[[ Base64 text into `out` from `at` on. Returns where it stopped. ]]
local function write(out: buffer, at: number, text: string): number
	for i = 1, #text, 4 do
		local a, b, c, d = string.byte(text, i, i + 3)
		local bits = decode[a] * 262144 + decode[b] * 4096 + (decode[c] or 0) * 64 + (decode[d] or 0)
		buffer.writeu8(out, at, bits // 65536)
		at += 1
		if decode[c] then
			buffer.writeu8(out, at, bits // 256 % 256)
			at += 1
		end
		if decode[d] then
			buffer.writeu8(out, at, bits % 256)
			at += 1
		end
	end
	return at
end

--[[ Every mesh, end to end. ]]
function BossPublisher.Read(folder: Instance, index: any): buffer
	local size = 0
	for _, mesh in ipairs(index.Meshes) do
		size = math.max(size, mesh.At + mesh.Vertices * VERTEX_BYTES + mesh.Triangles * 6)
	end
	return BossPublisher.Unpack(folder, index.Chunks, size)
end

--[[ `size` bytes out of a folder of Blob modules. ClassPublisher uses this too. ]]
function BossPublisher.Unpack(folder: Instance, chunks: number, size: number): buffer
	local out = buffer.create(size)
	local at = 0
	for i = 1, chunks do
		at = write(out, at, require((folder:FindFirstChild(string.format("Blob%02d", i)) :: any):Clone()) :: any)
		task.wait() -- or Studio stops answering for a few seconds
	end
	assert(at == size, string.format("%s is not whole: %d bytes, not %d. Is Rojo still syncing?", folder.Name, at, size))
	return out
end

local function buildMesh(data: buffer, source: Mesh): any
	local mesh = AssetService:CreateEditableMesh()
	local points, normals, colors = {}, {}, {}
	for i = 0, source.Vertices - 1 do
		local at = source.At + i * VERTEX_BYTES
		points[i] = mesh:AddVertex(Vector3.new(
			buffer.readi16(data, at), buffer.readi16(data, at + 2), buffer.readi16(data, at + 4)
		) * source.Unit)
		normals[i] = mesh:AddNormal(Vector3.new(
			buffer.readi8(data, at + 6), buffer.readi8(data, at + 7), buffer.readi8(data, at + 8)
		).Unit)
		colors[i] = mesh:AddColor(Color3.fromRGB(
			buffer.readu8(data, at + 9), buffer.readu8(data, at + 10), buffer.readu8(data, at + 11)
		), 1)
	end
	local first = source.At + source.Vertices * VERTEX_BYTES
	for i = 0, source.Triangles - 1 do
		local at = first + i * 6
		local a, b, c = buffer.readu16(data, at), buffer.readu16(data, at + 2), buffer.readu16(data, at + 4)
		local face = mesh:AddTriangle(points[a], points[b], points[c])
		mesh:SetFaceNormals(face, { normals[a], normals[b], normals[c] })
		mesh:SetFaceColors(face, { colors[a], colors[b], colors[c] })
	end
	return mesh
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
BossPublisher.Insist = insist

--[[ Uploads one mesh and gives back a part with it. SunPublisher uses this too. ]]
function BossPublisher.Publish(data: buffer, source: Mesh, prefix: string, about: string): MeshPart
	local mesh = buildMesh(data, source)
	local id = insist("upload", function()
		local result, assetId = AssetService:CreateAssetAsync(mesh, Enum.AssetType.Mesh, {
			Name = prefix .. source.Name,
			Description = about,
			CreatorId = game.CreatorId,
			CreatorType = (Enum.AssetCreatorType :: any)[game.CreatorType.Name],
		})
		assert(result == Enum.CreateAssetResult.Success, tostring(result))
		return assetId
	end)
	pcall(function()
		mesh:Destroy() -- they are big, and there are a lot of them
	end)
	local part = insist("load", function()
		return AssetService:CreateMeshPartAsync(Content.fromUri("rbxassetid://" .. id), {
			CollisionFidelity = Enum.CollisionFidelity.Box,
		})
	end) :: MeshPart
	part.Name = source.Hash
	part:SetAttribute("Shape", source.Name)
	return part
end

--[[ One jointed body, the way the other enemies' are made: every joint sits in the part
     it turns, and remembers in RestC0 where it rests. `shape` gives a fresh part. ]]
function BossPublisher.Assemble(body: any, index: any, shape: (hash: string) -> BasePart): Model
	local model = Instance.new("Model")
	model.Name = body.Name
	model:SetAttribute("HipHeight", body.Hip)
	model:SetAttribute("MadeBy", "BossPublisher")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CFrame = CFrame.new(0, body.Hip + 1, 0)
	root.Parent = model
	model.PrimaryPart = root

	local parts: { [string]: BasePart } = { Root = root }
	local middles: { [string]: Vector3 } = { Root = Vector3.zero }
	for _, entry in ipairs(body.Parts) do
		local name, number, middle, color, material, clear = table.unpack(entry)
		local part = shape(index.Meshes[number].Hash)
		part.Name = name
		part.Size = index.Meshes[number].Size * body.Resize
		part.Color = color
		part.Material = (Enum.Material :: any)[material]
		part.Transparency = clear
		part.Anchored = false
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		-- See-through or glowing things have no business casting one.
		part.CastShadow = clear == 0 and material ~= "Neon"
		part:SetAttribute("Hash", nil)
		part:SetAttribute("Shape", nil)
		part:SetAttribute("Clear", clear)
		part.CFrame = root.CFrame * CFrame.new(middle)
		part.Parent = model
		parts[name], middles[name] = part, middle
	end
	for _, entry in ipairs(body.Joints) do
		local name, from, to, place = table.unpack(entry)
		local joint = Instance.new("Motor6D")
		joint.Name = name
		joint.Part0, joint.Part1 = parts[from], parts[to]
		joint.C0 = CFrame.new(place - middles[from])
		joint.C1 = CFrame.new(place - middles[to])
		joint:SetAttribute("RestC0", joint.C0)
		-- Whatever changes a part's size has to know what it was.
		joint:SetAttribute("Full", parts[to].Size)
		joint.Parent = parts[to]
	end
	for _, entry in ipairs(body.Points) do
		local name, on, place = table.unpack(entry)
		local point = Instance.new("Attachment")
		point.Name = name
		point.Position = place - middles[on]
		point.Parent = parts[on]
	end
	return model
end

function BossPublisher.Run()
	assert(not RunService:IsRunning(), "Stop the game first: this only works while editing.")
	local folder = ServerScriptService.BossMeshData
	local index = require((folder :: any).Index:Clone()) :: any

	local store = ServerStorage:FindFirstChild("BossMeshes")
	if not store then
		store = Instance.new("Folder")
		store.Name = "BossMeshes"
		store.Parent = ServerStorage
	end
	-- Two at once would upload everything twice.
	if os.time() - (store:GetAttribute("BusyAt") or 0) < 30 then
		warn("[BossPublisher] Already running. Wait for ALL DONE.")
		return
	end
	store:SetAttribute("BusyAt", os.time())

	local jobs: { Mesh } = {}
	for _, mesh in ipairs(index.Meshes) do
		if not store:FindFirstChild(mesh.Hash) then
			table.insert(jobs, mesh)
		end
	end
	print(string.format("[BossPublisher] uploading %d of %d meshes. Leave Studio open; this takes a few minutes.", #jobs, #index.Meshes))

	local finished, failed, working, next = 0, 0, 0, 1
	if #jobs > 0 then
		local ok, data = pcall(BossPublisher.Read, folder, index)
		if not ok then
			store:SetAttribute("BusyAt", nil)
			warn("[BossPublisher] " .. tostring(data))
			return
		end
		for _ = 1, math.min(WORKERS, #jobs) do
			working += 1
			task.spawn(function()
				while jobs[next] do
					local job = jobs[next]
					next += 1
					local fine, result = pcall(BossPublisher.Publish, data, job, "Boss_", "RNG Armory bosses")
					if fine then
						(result :: MeshPart).Parent = store
						finished += 1
						print(string.format("[BossPublisher] %d/%d %s", finished, #jobs, job.Name))
					else
						failed += 1
						warn(string.format("[BossPublisher] %s failed: %s", job.Name, tostring(result)))
						if finished == 0 then
							next = #jobs + 1 -- nothing works at all, so do not try the rest
						end
					end
				end
				working -= 1
			end)
		end
		while working > 0 do
			store:SetAttribute("BusyAt", os.time())
			task.wait(0.2)
		end
	end
	store:SetAttribute("BusyAt", nil)

	-- A body with a hole in it is worse than none, so all or nothing.
	if failed > 0 or finished < #jobs then
		warn(if finished == 0
			then "[BossPublisher] Nothing could be uploaded. The reason is in the lines above."
			else string.format("[BossPublisher] %d failed. Run the same line again to retry just those.", #jobs - finished))
		return
	end
	local models = ServerStorage:FindFirstChild("EnemyModels")
	if not models then
		warn("[BossPublisher] There is no ServerStorage.EnemyModels. Is this the right place?")
		return
	end
	local skipped = 0
	for _, body in ipairs(index.Bodies) do
		local old = models:FindFirstChild(body.Name)
		if old and old:GetAttribute("MadeBy") ~= "BossPublisher" then
			skipped += 1
			warn(string.format("[BossPublisher] EnemyModels.%s is someone else's, so it was left alone.", body.Name))
			continue
		end
		local model = BossPublisher.Assemble(body, index, function(hash)
			return (store :: any)[hash]:Clone()
		end)
		if old then
			old:Destroy()
		end
		model.Parent = models
	end
	-- Shapes nothing uses any more.
	local used: { [string]: boolean } = {}
	for _, mesh in ipairs(index.Meshes) do
		used[mesh.Hash] = true
	end
	for _, part in ipairs(store:GetChildren()) do
		if not used[part.Name] then
			part:Destroy()
		end
	end
	print(string.format("[BossPublisher] ALL DONE. %d bodies are in ServerStorage.EnemyModels. Save the place, then press Play.", #index.Bodies - skipped))
end

return BossPublisher
