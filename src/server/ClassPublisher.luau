--!strict
--[[
	ClassPublisher — uploads the bodies of the classes, and the court they stand in. NOT part of the running game.

	With the game stopped, paste this into Studio's command bar:

	  require(game.ServerScriptService.ClassPublisher:Clone()).Run()

	It turns the data in ClassMeshData into meshes, one stiff piece for every limb, uploads
	them to whoever owns the experience, and puts the bodies in ServerStorage.ClassBodies.
	Uploaded meshes are kept in ServerStorage.ClassMeshes, so it is safe to run again: only
	what tools/blender_classes.py has changed goes up. Colour is baked into the meshes.
	CourtMeshData, from tools/blender_court.py, goes the same way into CourtMeshes and ClassCourt,
	and then the court is put up on the lobby island, in the place itself. The old shrines and
	the plants in its way are kept in ServerStorage.BeforeClassCourt. To have them back:

	  require(game.ServerScriptService.ClassPublisher:Clone()).TakeDown()
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local BossPublisher = require(ServerScriptService:WaitForChild("BossPublisher"))
local ClassBody = require(ReplicatedStorage:WaitForChild("Modules").ClassBody)

local ClassPublisher = {}

-- Fresh, or editing it would not show until Studio is opened again.
local function court(): any
	return require(ServerScriptService:WaitForChild("ClassCourt"):Clone())
end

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
		-- A "Pupils" piece slides about by itself: see ClassBodyController.
		part.Name = entry.Name or entry.Limb .. (if entry.Glow then "Glow" else "Piece")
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

--[[ One podium, or the floor, built round the world's middle. What you bump into is plain
     shapes that cannot be seen: a mesh this fine is far too much to walk on. ]]
local function raise(piece: any, index: any, store: Folder): Model
	local model = Instance.new("Model")
	model.Name = piece.Name
	for _, entry in ipairs(piece.Pieces) do
		local part = (store :: any)[index.Meshes[entry.Mesh].Hash]:Clone() :: MeshPart
		part.Name = if entry.Glow then "Glow" else "Stone"
		part.Color = entry.Glow or SHADE
		part.Material = if entry.Glow then Enum.Material.Neon else Enum.Material.SmoothPlastic
		part.CastShadow = entry.Glow == nil
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part:SetAttribute("Shape", nil)
		part.CFrame = CFrame.new(entry.Offset)
		part.Parent = model
	end
	for _, solid in ipairs(piece.Solids) do
		local part = Instance.new("Part")
		part.Name = "Solid"
		part.Shape = (Enum.PartType :: any)[solid[1]]
		part.Size = solid[3]
		part.Transparency = 1
		part.Anchored = true
		part.CastShadow = false
		part.CanTouch = false
		-- A cylinder lies along X until it is stood up.
		part.CFrame = CFrame.new(solid[2]) * (if solid[1] == "Cylinder" then CFrame.Angles(0, 0, math.pi / 2) else CFrame.identity)
		part.Parent = model
	end
	model:SetAttribute("Hash", piece.Hash)
	return model
end

-- What goes up: the data, where its meshes are kept, and where the finished models go.
local JOBS = {
	{ Data = "ClassMeshData", Store = "ClassMeshes", Out = ClassBody.FOLDER, List = "Bodies", Prefix = "Class_", Make = assemble },
	{ Data = "CourtMeshData", Store = "CourtMeshes", Out = "ClassCourt", List = "Models", Prefix = "Court_", Make = raise },
}

local function run(job: any): boolean
	local folder = ServerScriptService:FindFirstChild(job.Data)
	assert(folder, job.Data .. " is not here yet. Is Rojo connected?")
	local index = require((folder :: any).Index:Clone()) :: any
	local store = folderAt(job.Store)
	-- Two at once would upload everything twice.
	if os.time() - (store:GetAttribute("BusyAt") or 0) < 60 then
		warn("[ClassPublisher] Already running. Wait for ALL DONE.")
		return false
	end
	store:SetAttribute("BusyAt", os.time())

	local ok, problem = pcall(function()
		local data = BossPublisher.Read(folder, index)
		for number, mesh in ipairs(index.Meshes) do
			if not store:FindFirstChild(mesh.Hash) then
				store:SetAttribute("BusyAt", os.time())
				BossPublisher.Publish(data, mesh, job.Prefix, "RNG Armory classes").Parent = store
				print(string.format("[ClassPublisher] %d/%d %s", number, #index.Meshes, mesh.Name))
			end
		end
	end)
	store:SetAttribute("BusyAt", nil)
	if not ok then
		warn("[ClassPublisher] Stopped: " .. tostring(problem))
		warn("[ClassPublisher] Run the same line again to carry on from here.")
		return false
	end
	local bodies = folderAt(job.Out)
	for _, body in ipairs(index[job.List]) do
		local old = bodies:FindFirstChild(body.Name)
		if not old or old:GetAttribute("Hash") ~= body.Hash then
			job.Make(body, index, store).Parent = bodies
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
	return true
end

function ClassPublisher.Run()
	assert(not RunService:IsRunning(), "Stop the game first: this only works while editing.")
	for _, job in ipairs(JOBS) do
		if not run(job) then
			return
		end
	end
	local island = Workspace:FindFirstChild("LobbyIsland")
	if island then
		ChangeHistoryService:SetWaypoint("Before the class court")
		if court().Build(island) then
			print("[ClassPublisher] The class court is on the island. What was there is in ServerStorage.BeforeClassCourt")
		end
		ChangeHistoryService:SetWaypoint("Class court")
	end
	print("[ClassPublisher] ALL DONE. Save the place, then look at the class court.")
end

--[[ The island as it was before the court. The game still puts one up when it runs. ]]
function ClassPublisher.TakeDown()
	assert(not RunService:IsRunning(), "Stop the game first: this only works while editing.")
	local island = Workspace:FindFirstChild("LobbyIsland")
	ChangeHistoryService:SetWaypoint("Class court")
	local done = island and court().Undo(island)
	ChangeHistoryService:SetWaypoint("Before the class court")
	print(if done then "[ClassPublisher] The island is as it was." else "[ClassPublisher] There is nothing to put back.")
end

return ClassPublisher
