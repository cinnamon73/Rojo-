--!strict
--[[
	ClassCourt — puts the class court up on the lobby island: clears the ground, lays the
	floor, and stands a podium for each class on it.

	ClassPublisher does it in the place itself, so that the court is there while you edit.
	What it takes away goes into ServerStorage.BeforeClassCourt and can be put back: see
	ClassPublisher.TakeDown. If the place has no court, LobbyService puts one up as the
	game runs. Where everything stands is in LobbyConfig.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local ClassConfig = require(ReplicatedStorage:WaitForChild("Config").ClassConfig)
local LobbyConfig = require(ReplicatedStorage:WaitForChild("Config").LobbyConfig)

local ClassCourt = {}

ClassCourt.KEPT = "BeforeClassCourt" -- in ServerStorage
local NAME = "ClassCourt" -- both of what was uploaded, in ServerStorage, and of what stands on the island
local VOXEL = 4 -- studs in one step of the terrain

local function snap(value: number): number
	return math.floor(value / VOXEL) * VOXEL
end

--[[ Every step of the terrain the court touches, and the height its ground starts at. ]]
local function bounds(): (Vector3, Vector3)
	local middle, reach = LobbyConfig.CourtMiddle, LobbyConfig.CourtReach
	local low = Vector3.new(snap(middle.X - reach.X - 12), snap(middle.Y), snap(middle.Z - reach.Z - 12))
	local high = Vector3.new(snap(middle.X + reach.X + 12) + VOXEL, low.Y + VOXEL * 4, snap(middle.Z + reach.Z + 12) + VOXEL)
	return low, high
end

local function region(): Region3int16
	local low, high = bounds()
	local function cell(at: Vector3): Vector3int16
		return Vector3int16.new(at.X / VOXEL, at.Y / VOXEL, at.Z / VOXEL)
	end
	return Region3int16.new(cell(low - Vector3.one * VOXEL), cell(high)) -- and one all round
end

--[[ Takes a thing away, or puts it in `kept`, under the name of what it was in. ]]
local function remove(thing: Instance, kept: Folder?)
	if not kept then
		thing:Destroy()
		return
	end
	local from = (thing.Parent :: Instance).Name
	local group = kept:FindFirstChild(from)
	if not group then
		group = Instance.new("Folder")
		;(group :: Instance).Name = from
		;(group :: Instance).Parent = kept
	end
	thing.Parent = group
end

--[[ Makes room: what grows there goes, and the ground is made level. ]]
local function clearGround(on: Instance, kept: Folder?)
	for _, name in ipairs({ "Nature", "Lights" }) do
		local group = on:FindFirstChild(name)
		for _, thing in ipairs(if group then group:GetChildren() else {}) do
			-- The two lanterns stay: they stand where you walk in.
			local part = if thing:IsA("BasePart") then thing else thing:FindFirstChildWhichIsA("BasePart", true)
			if part and thing.Name ~= "Lantern" and math.abs((part :: BasePart).Position.Y - LobbyConfig.CourtMiddle.Y) < 30
				and LobbyConfig.OverCourt((part :: BasePart).Position) < 1.08
			then
				remove(thing, kept)
			end
		end
	end
	-- Whole voxels, so that nothing is left half full, and no new ground: rock and slate are
	-- drawn lumpy and came up through the floor.
	local terrain = Workspace.Terrain
	local low, high = bounds()
	local column = Vector3.new(VOXEL, high.Y - low.Y, VOXEL)
	for x = low.X + VOXEL / 2, high.X, VOXEL do
		for z = low.Z + VOXEL / 2, high.Z, VOXEL do
			local over = LobbyConfig.OverCourt(Vector3.new(x, 0, z))
			local podium = math.huge
			for _, stand in ipairs(LobbyConfig.Stands) do
				podium = math.min(podium, Vector3.new(x - stand.X, 0, z - stand.Z).Magnitude)
			end
			if over < 1.1 or podium < 11 then
				terrain:FillBlock(CFrame.new(x, low.Y + column.Y / 2, z), column, Enum.Material.Air)
			end
			-- Right under the floor there is a hollow, or grass would grow up through it.
			if over < 0.86 or podium < 3 then
				terrain:FillBlock(CFrame.new(x, low.Y - VOXEL / 2, z), Vector3.one * VOXEL, Enum.Material.Air)
			end
		end
	end
end

--[[ What was uploaded, if all of it was. ]]
local function uploaded(): Instance?
	local built = ServerStorage:FindFirstChild(NAME)
	local whole = built ~= nil and built:FindFirstChild("Court") ~= nil
	for _, id in ipairs(ClassConfig.Order) do
		whole = whole and (built :: Instance):FindFirstChild(id) ~= nil
	end
	return if whole then built else nil
end

--[[ The floor and the podiums, where they stand on the island. ]]
local function assemble(built: Instance): Folder
	local court = Instance.new("Folder")
	court.Name = NAME
	local function put(name: string, at: CFrame)
		local model = (built :: any)[name]:Clone()
		for _, part in ipairs(model:GetChildren()) do
			if part:IsA("BasePart") then
				part.CFrame = at * part.CFrame
			end
		end
		model.Parent = court
	end
	put("Court", CFrame.new(LobbyConfig.CourtMiddle))
	for index, id in ipairs(ClassConfig.Order) do
		local stand = LobbyConfig.StandFrame(index)
		put(id, stand.Rotation + Vector3.new(stand.X, LobbyConfig.CourtMiddle.Y, stand.Z))
	end
	return court
end

--[[ Until the court has been uploaded: a copy of the old shrine at each place instead, in
     the class's own colour. ]]
local function standIn(on: Instance)
	local shrines = on:FindFirstChild("Shrines")
	local first = shrines and shrines:FindFirstChild(ClassConfig.Order[1])
	if not shrines or not first then
		return
	end
	local pattern, from = first:Clone(), LobbyConfig.OldShrine(1)
	shrines:ClearAllChildren()
	for index, id in ipairs(ClassConfig.Order) do
		local to = LobbyConfig.StandFrame(index)
		local shrine = pattern:Clone()
		shrine.Name = id
		for _, part in ipairs(shrine:GetDescendants()) do
			if part:IsA("BasePart") then
				part.CFrame = to * from:ToObjectSpace(part.CFrame)
				if part.Name == "Glow" then
					part.Color = (ClassConfig.Get(id) :: ClassConfig.Class).Color
				end
			end
		end
		shrine.Parent = shrines
	end
end

--[[ As the game runs. Leaves a court that is part of the place alone. False if there is none
     to put up. ]]
function ClassCourt.Raise(on: Instance): boolean
	local there = on:FindFirstChild(NAME)
	local built = if there then nil else uploaded()
	ReplicatedStorage:SetAttribute("ClassCourt", there ~= nil or built ~= nil)
	if there then
		return true
	end
	clearGround(on)
	if not built then
		standIn(on)
		return false
	end
	local shrines = on:FindFirstChild("Shrines")
	if shrines then
		shrines:Destroy()
	end
	assemble(built).Parent = on
	return true
end

--[[ While editing: makes the court part of the place, or the newest one if it is already.
     Everything in its way is kept. ]]
function ClassCourt.Build(on: Instance): boolean
	local built = uploaded()
	if not built then
		return false
	end
	local kept = ServerStorage:FindFirstChild(ClassCourt.KEPT) :: Folder?
	if not kept then
		local new = Instance.new("Folder")
		new.Name = ClassCourt.KEPT
		-- The ground as it was, for Undo to paste back.
		local ground = Workspace.Terrain:CopyRegion(region())
		ground.Name = "Ground"
		ground:SetAttribute("Corner", bounds() - Vector3.one * VOXEL)
		ground.Parent = new
		new.Parent = ServerStorage
		kept = new
	end
	clearGround(on, kept)
	local shrines = on:FindFirstChild("Shrines")
	if shrines then
		shrines.Parent = kept
	end
	local court = assemble(built)
	local old = on:FindFirstChild(NAME)
	court.Parent = on
	if old then
		old:Destroy()
	end
	return true
end

--[[ While editing: the island as it was before Build. ]]
function ClassCourt.Undo(on: Instance): boolean
	local kept = ServerStorage:FindFirstChild(ClassCourt.KEPT)
	if not kept then
		return false
	end
	local ground = kept:FindFirstChild("Ground")
	if ground then
		local corner = ground:GetAttribute("Corner") :: Vector3
		Workspace.Terrain:PasteRegion(ground :: TerrainRegion, Vector3int16.new(corner.X / VOXEL, corner.Y / VOXEL, corner.Z / VOXEL), true)
		ground:Destroy()
	end
	for _, group in ipairs(kept:GetChildren()) do
		local home = on:FindFirstChild(group.Name)
		if home then
			for _, thing in ipairs(group:GetChildren()) do
				thing.Parent = home
			end
			group:Destroy()
		else
			group.Parent = on -- the shrines
		end
	end
	local court = on:FindFirstChild(NAME)
	if court then
		court:Destroy()
	end
	kept:Destroy()
	return true
end

return ClassCourt
