--!strict
--[[
	MinimapController — the round map in the top right.

	Up is always the way you are facing. Red dots are enemies, blue are crystals,
	green are teammates, and the gold mark is the castle gate, which stays on the
	rim when it is out of range so you can always find your way back. A lair that is
	open has a mark of its own that does the same.

	The town and road are drawn once onto a sheet that slides and turns under the
	middle of the map; only the dots move by themselves.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local RunPhase = require(Modules.RunPhase)
local UIModules = Modules:WaitForChild("UI")
local BuildController = require(script.Parent.BuildController)
local Create = require(UIModules.Create)
local Skin = require(UIModules.Skin)
local Theme = require(UIModules.Theme)
local Worn = require(UIModules.Worn)
local WaveConfig = require(ReplicatedStorage:WaitForChild("Config").WaveConfig)

local EventController = require(script.Parent.EventController)
local HordeController = require(script.Parent.HordeController)
local LairController = require(script.Parent.LairController)

local player = Players.LocalPlayer

local MinimapController = {}

local SIZE = 150
local PLACE = UDim2.new(1, -44 - SIZE, 0, 40)
local RANGE = 125 -- studs from the middle to the rim
local SCALE = SIZE / 2 / RANGE
local DOTS_PER_SECOND = 15

local ENEMY = Color3.fromRGB(214, 64, 50)
local CRYSTAL = Color3.fromRGB(132, 180, 206)
local FRIEND = Color3.fromRGB(156, 204, 118)
local GOLD = Color3.fromRGB(255, 205, 92)
local ROAD = Color3.fromRGB(87, 74, 57)
local BUILDING = Color3.fromRGB(58, 52, 44)

local map: ScreenGui
local face: CanvasGroup
local turner: Frame -- turns with the view, about the middle of the map
local sheet: Frame -- slides under it; its children are placed in world studs
local gate: Frame
local lairMark: Frame
local townMark: Frame
local paper: Frame
local rim: Frame
local ring: ImageLabel? = nil
local worn: string? = nil -- the class whose ring is round it
local pools: { [string]: { Frame } } = {}
local used: { [string]: number } = {}

local function box(name: string, parent: Instance, props: any): Frame
	props.Name = name
	props.BorderSizePixel = 0
	props.AnchorPoint = Vector2.new(0.5, 0.5)
	props.Parent = parent
	return Create.new("Frame", props) :: Frame
end

--[[ World studs to a place on the sheet. North on the map is -Z. ]]
local function place(x: number, z: number): UDim2
	return UDim2.fromOffset(x * SCALE, z * SCALE)
end

local function drawRoad(route: { Vector2 })
	for i = 1, #route - 1 do
		local from, to = route[i], route[i + 1]
		local middle, along = (from + to) / 2, to - from
		box("Road", sheet, {
			Position = place(middle.X, middle.Y), Size = UDim2.fromOffset((along.Magnitude + 5) * SCALE, 11 * SCALE),
			Rotation = math.deg(math.atan2(along.Y, along.X)), BackgroundColor3 = ROAD, ZIndex = 1,
		})
	end
end

local function drawTown(text: any)
	for _, child in ipairs(sheet:GetChildren()) do
		if child.Name == "Building" then
			child:Destroy()
		end
	end
	for shape in string.gmatch(tostring(text or ""), "[^;]+") do
		local x, z, width, depth, degrees = string.match(shape, "^(%-?%d+),(%-?%d+),(%d+),(%d+),(%-?%d+)$")
		if x then
			box("Building", sheet, {
				Position = place(tonumber(x) :: number, tonumber(z) :: number),
				Size = UDim2.fromOffset(math.max(tonumber(width) :: number * SCALE, 2), math.max(tonumber(depth) :: number * SCALE, 2)),
				Rotation = tonumber(degrees), BackgroundColor3 = BUILDING, ZIndex = 2,
			})
		end
	end
end

local function build()
	local gui = Create.new("ScreenGui", {
		Name = "Minimap", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 1,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}) :: ScreenGui
	paper = Worn.Sheet(gui)
	-- A CanvasGroup, because only that clips what is inside it to a circle.
	face = Create.new("CanvasGroup", {
		Name = "Face", Size = UDim2.fromOffset(SIZE, SIZE), Position = PLACE, BorderSizePixel = 0,
		BackgroundColor3 = Color3.fromRGB(33, 29, 24), GroupTransparency = 0.08, Parent = paper,
	}, { Create.Corner(UDim.new(0.5, 0)) }) :: CanvasGroup
	turner = box("Turner", face, { Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(), BackgroundTransparency = 1 })
	sheet = box("Sheet", turner, { Size = UDim2.new(), BackgroundTransparency = 1 })
	for _, route in ipairs(WaveConfig.Routes) do
		drawRoad(route.Points)
	end

	-- You: a small arrowhead that never moves.
	box("You", face, { Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(7, 7), Rotation = 45, BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 9 })
	box("Ahead", face, { Position = UDim2.new(0.5, 0, 0.5, -7), Size = UDim2.fromOffset(2, 8), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 9 })
	gate = box("Gate", face, { Size = UDim2.fromOffset(11, 11), Rotation = 45, BackgroundColor3 = GOLD, ZIndex = 8 })
	Create.Stroke(Color3.new(0, 0, 0), 1, 0.4).Parent = gate
	local function round(name: string): Frame
		local mark = box(name, face, { Size = UDim2.fromOffset(13, 13), Visible = false, ZIndex = 8 })
		Create.Corner(UDim.new(0.5, 0)).Parent = mark
		Create.Stroke(Color3.new(0, 0, 0), 2, 0.2).Parent = mark
		return mark
	end
	lairMark, townMark = round("Lair"), round("Town")

	rim = Create.new("Frame", {
		Name = "Rim", Size = UDim2.fromOffset(SIZE, SIZE), Position = PLACE,
		BackgroundTransparency = 1, ZIndex = 2, Parent = paper,
	}, { Create.Corner(UDim.new(0.5, 0)), Create.Stroke(Theme.Worn.Metal, 2, 0) }) :: Frame

	local playerGui = player:WaitForChild("PlayerGui")
	local old = playerGui:FindFirstChild("Minimap")
	if old then
		old:Destroy()
	end
	map = gui
	gui.Parent = playerGui
	MinimapController.Wear(worn)
end

--[[ Puts the ring of a class round the map, or the plain rim back. Its sheet must have loaded. ]]
function MinimapController.Wear(class: string?)
	worn = class
	if not paper then
		return -- build will
	end
	if ring then
		ring:Destroy()
		ring = nil
	end
	rim.Visible = class == nil
	if class then
		ring = Skin.Ring(class, paper, PLACE + UDim2.fromOffset(SIZE / 2, SIZE / 2), SIZE / 2)
	end
end

local function dot(kind: string, at: Vector3, centre: Vector3, size: number, color: Color3)
	local dx, dz = at.X - centre.X, at.Z - centre.Z
	if dx * dx + dz * dz > (RANGE + 4) * (RANGE + 4) then
		return
	end
	local index = used[kind] + 1
	used[kind] = index
	local mark = pools[kind][index]
	if not mark then
		mark = box(kind, sheet, { Size = UDim2.fromOffset(size, size), BackgroundColor3 = color, ZIndex = if kind == "Crystal" then 3 else 5 })
		Create.Corner(UDim.new(0.5, 0)).Parent = mark
		pools[kind][index] = mark
	end
	mark.Position = place(at.X, at.Z)
	mark.Visible = true
end

local dotsAt = 0

local function step()
	local camera = Workspace.CurrentCamera
	-- The lobby island is not on the map, and the page of your build is written over it.
	local shown = RunPhase.Of(player) ~= "Lobby" and not BuildController.IsOpen()
	map.Enabled = shown
	if not camera or not shown then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local centre = if root then root.Position else camera.CFrame.Position

	-- Facing -Z, which is up on the sheet, needs no turn at all.
	local look = camera.CFrame.LookVector
	local heading = math.atan2(look.X, -look.Z)
	turner.Rotation = -math.deg(heading)
	sheet.Position = UDim2.fromOffset(-centre.X * SCALE, -centre.Z * SCALE)

	--[[ Puts a mark where something is, or on the rim if it is further than that. ]]
	local function pin(mark: Frame, at: Vector3)
		local gx, gz = (at.X - centre.X) * SCALE, (at.Z - centre.Z) * SCALE
		local far = math.sqrt(gx * gx + gz * gz)
		local fit = math.min(1, (SIZE / 2 - 9) / math.max(far, 0.01))
		local c, s = math.cos(-heading), math.sin(-heading)
		mark.Position = UDim2.new(0.5, (gx * c - gz * s) * fit, 0.5, (gx * s + gz * c) * fit)
	end
	pin(gate, WaveConfig.WardPosition)
	local function show(mark: Frame, at: Vector3?, color: Color3?)
		mark.Visible = at ~= nil
		if at and color then
			mark.BackgroundColor3 = color
			pin(mark, at)
		end
	end
	show(lairMark, LairController.Where())
	show(townMark, EventController.Where())

	local now = os.clock()
	if now < dotsAt then
		return
	end
	dotsAt = now + 1 / DOTS_PER_SECOND
	for kind in pairs(pools) do
		used[kind] = 0
	end
	HordeController.ForEach(function(at)
		dot("Enemy", at, centre, 5, ENEMY)
	end, function(at)
		dot("Crystal", at, centre, 3, CRYSTAL)
	end)
	for _, other in ipairs(Players:GetPlayers()) do
		local body = other ~= player and other.Character
		local there = body and body:FindFirstChild("HumanoidRootPart") :: BasePart?
		if there then
			dot("Friend", there.Position, centre, 7, FRIEND)
		end
	end
	for kind, pool in pairs(pools) do
		for i = used[kind] + 1, #pool do
			pool[i].Visible = false
		end
	end
end

local started = false

function MinimapController.Start()
	if started then
		return
	end
	started = true

	pools = { Enemy = {}, Crystal = {}, Friend = {} }
	build()
	local runState = ReplicatedStorage:WaitForChild("RunState")
	runState:GetAttributeChangedSignal("Town"):Connect(function()
		drawTown(runState:GetAttribute("Town"))
	end)
	drawTown(runState:GetAttribute("Town"))
	RunService.RenderStepped:Connect(step)
end

return MinimapController
