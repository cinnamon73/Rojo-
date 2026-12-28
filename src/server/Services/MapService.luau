--!strict
--[[
	MapService — the outline of the town, for the minimap.

	Clients only have the parts of the world near them, so they cannot draw this
	themselves. It is measured once when the server starts, from whatever is
	standing in Village, so moving a house moves it on the map too.

	Sent as one attribute on ReplicatedStorage.RunState: "x,z,width,depth,degrees"
	per building, joined by ";".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Logger = require(ReplicatedStorage:WaitForChild("Modules").Logger)

local log = Logger.new("MapService")

local MapService = {}

-- Every child of these is one building, drawn as one block.
local BUILDINGS = { "Town", "Outbuildings" }
local CASTLE_BUILDINGS = { "Keep", "RoyalHouse", "KeepTower" }
-- Walls and towers, drawn piece by piece.
local WALLS = { "Castle", "Fortifications" }

-- Smaller or lower than this is clutter, not a wall.
local MIN_AREA = 40
local MIN_HEIGHT = 5
local MAX_SHAPES = 420

type Shape = { X: number, Z: number, Width: number, Depth: number, Angle: number }

local function upright(part: Instance): boolean
	-- What rays pass through is only there to stop people, like the castle's KeepOut.
	return part:IsA("BasePart") and part.CanCollide and part.CanQuery and part.Size.Y >= MIN_HEIGHT and math.abs(part.CFrame.UpVector.Y) > 0.9
end

local function angleOf(part: BasePart): number
	local right = part.CFrame.RightVector
	return math.atan2(right.Z, right.X)
end

--[[ One rectangle round all of a building's walls, turned the way its longest
     wall runs. Nil for a thing with no walls. ]]
local function footprint(building: Instance): Shape?
	local walls: { BasePart } = {}
	local angle, longest = 0, 0
	for _, part in ipairs(building:GetDescendants()) do
		if upright(part) then
			local wall = part :: BasePart
			table.insert(walls, wall)
			local length = math.max(wall.Size.X, wall.Size.Z)
			if length > longest then
				angle, longest = angleOf(wall), length
			end
		end
	end
	if #walls == 0 then
		return nil
	end

	-- u runs along the angle, v across it.
	local c, s = math.cos(angle), math.sin(angle)
	local u0, u1, v0, v1 = math.huge, -math.huge, math.huge, -math.huge
	for _, wall in ipairs(walls) do
		local at = wall.CFrame.Position
		local u, v = at.X * c + at.Z * s, -at.X * s + at.Z * c
		local turn = angleOf(wall) - angle
		local tc, ts = math.abs(math.cos(turn)), math.abs(math.sin(turn))
		local halfU = (wall.Size.X * tc + wall.Size.Z * ts) / 2
		local halfV = (wall.Size.X * ts + wall.Size.Z * tc) / 2
		u0, u1 = math.min(u0, u - halfU), math.max(u1, u + halfU)
		v0, v1 = math.min(v0, v - halfV), math.max(v1, v + halfV)
	end
	local u, v = (u0 + u1) / 2, (v0 + v1) / 2
	return { X = u * c - v * s, Z = u * s + v * c, Width = u1 - u0, Depth = v1 - v0, Angle = angle }
end

local function measure(village: Instance): { Shape }
	local shapes: { Shape } = {}
	local function whole(building: Instance?)
		local shape = building and footprint(building)
		if shape and shape.Width * shape.Depth >= MIN_AREA then
			table.insert(shapes, shape)
		end
	end
	for _, name in ipairs(BUILDINGS) do
		local group = village:FindFirstChild(name)
		for _, building in ipairs(if group then group:GetChildren() else {}) do
			whole(building)
		end
	end
	local castle = village:FindFirstChild("Castle")
	for _, name in ipairs(CASTLE_BUILDINGS) do
		whole(castle and castle:FindFirstChild(name))
	end
	for _, name in ipairs(WALLS) do
		local group = village:FindFirstChild(name)
		for _, part in ipairs(if group then group:GetDescendants() else {}) do
			if upright(part) then
				local wall = part :: BasePart
				if wall.Size.X * wall.Size.Z >= MIN_AREA then
					local at = wall.CFrame.Position
					table.insert(shapes, { X = at.X, Z = at.Z, Width = wall.Size.X, Depth = wall.Size.Z, Angle = angleOf(wall) })
				end
			end
		end
	end
	return shapes
end

local started = false

function MapService.Start()
	if started then
		return
	end
	started = true

	-- What hangs in the sky is part of the view too: SunController puts it up on each
	-- client. The sun, or the moon until the sun has been uploaded. Never both.
	local sky = ServerStorage:FindFirstChild("Sun") or ServerStorage:FindFirstChild("Moon")
	if sky and not ReplicatedStorage:FindFirstChild(sky.Name) then
		sky:Clone().Parent = ReplicatedStorage
	end

	local world = Workspace:FindFirstChild("World")
	local village = world and world:FindFirstChild("Village")
	local all = if village then measure(village) else {}
	table.sort(all, function(a, b)
		return a.Width * a.Depth > b.Width * b.Depth
	end)
	local texts = {}
	for i = 1, math.min(#all, MAX_SHAPES) do
		local shape = all[i]
		texts[i] = string.format("%d,%d,%d,%d,%d", shape.X, shape.Z, shape.Width, shape.Depth, math.deg(shape.Angle))
	end
	local runState = ReplicatedStorage:FindFirstChild("RunState")
	if runState then
		runState:SetAttribute("Town", table.concat(texts, ";"))
	end
	log:Info("started (%d buildings on the map)", #texts)
end

return MapService
