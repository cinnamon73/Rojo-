--!strict
--[[
	ClassPublisher — uploads the bodies of the four classes. NOT part of the running game.

	With the game stopped, paste this into Studio's command bar:

	  require(game.ServerScriptService.ClassPublisher:Clone()).Run()

	It turns the data in ClassMeshData into meshes, one stiff piece for every limb, uploads
	them to whoever owns the experience, and puts the bodies in ServerStorage.ClassBodies.
	Uploaded meshes are kept in ServerStorage.ClassMeshes, so it is safe to run again: only
	what tools/blender_classes.py has changed goes up. Colour is baked into the meshes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local BossPublisher = require(ServerScriptService:WaitForChild("BossPublisher"))
local ClassBody = require(ReplicatedStorage:WaitForChild("Modules").ClassBody)

local ClassPublisher = {}

-- Over the baked colours, or pale steel burns out white under the shrine lights.
local SHADE = Color3.new(0.84, 0.84, 0.86)

local function folderAt(name: string): Folder
	local folder = ServerStorage:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = ServerStorage
	end
	return folder :: Folder
end

local function assemble(body: any, index: any, store: Folder): Model
	local model = Instance.new("Model")
	model.Name = body.Name
	for _, entry in ipairs(body.Pieces) do
		local source = index.Meshes[entry.Mesh]
		local part = (store :: any)[source.Hash]:Clone() :: MeshPart
		part.Name = entry.Limb .. (if entry.Glow then "Glow" else "Piece")
		part.Color = entry.Glow or SHADE
		part.Material = if entry.Glow then Enum.Material.Neon else Enum.Material.SmoothPlastic
		part.CastShadow = entry.Glow == nil
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part:SetAttribute("Shape", nil)
		part:SetAttribute("Limb", entry.Limb)
		part:SetAttribute("Offset", entry.Offset)
		part.CFrame = CFrame.new(entry.Offset)
		part.Parent = model
	end
	model:SetAttribute("Hash", body.Hash)
	model:SetAttribute("Whole", #model:GetDescendants())
	return model
end

function ClassPublisher.Run()
	assert(not RunService:IsRunning(), "Stop the game first: this only works while editing.")
	local folder = ServerScriptService.ClassMeshData
	local index = require((folder :: any).Index:Clone()) :: any
	local store = folderAt("ClassMeshes")
	-- Two at once would upload everything twice.
	if os.time() - (store:GetAttribute("BusyAt") or 0) < 60 then
		warn("[ClassPublisher] Already running. Wait for ALL DONE.")
		return
	end
	store:SetAttribute("BusyAt", os.time())

	local ok, problem = pcall(function()
		local data = BossPublisher.Read(folder, index)
		for number, mesh in ipairs(index.Meshes) do
			if not store:FindFirstChild(mesh.Hash) then
				store:SetAttribute("BusyAt", os.time())
				BossPublisher.Publish(data, mesh, "Class_", "RNG Armory classes").Parent = store
				print(string.format("[ClassPublisher] %d/%d %s", number, #index.Meshes, mesh.Name))
			end
		end
	end)
	store:SetAttribute("BusyAt", nil)
	if not ok then
		warn("[ClassPublisher] Stopped: " .. tostring(problem))
		warn("[ClassPublisher] Run the same line again to carry on from here.")
		return
	end
	local bodies = folderAt(ClassBody.FOLDER)
	for _, body in ipairs(index.Bodies) do
		local old = bodies:FindFirstChild(body.Name)
		if not old or old:GetAttribute("Hash") ~= body.Hash then
			assemble(body, index, store).Parent = bodies
			if old then
				old:Destroy()
			end
		end
	end
	local used: { [string]: boolean } = {}
	for _, mesh in ipairs(index.Meshes) do
		used[mesh.Hash] = true
	end
	for _, part in ipairs(store:GetChildren()) do
		if not used[part.Name] then
			part:Destroy()
		end
	end
	print("[ClassPublisher] ALL DONE. Save the place, then press Play and look at the class shrines.")
end

return ClassPublisher
