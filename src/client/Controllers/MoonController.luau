--!strict
--[[
	MoonController — the evil moon over the forest, on your screen only.

	A real model (ServerStorage.Moon, made by tools/blender_moon.py), not a picture on
	the sky. The haze swallows anything a long way off, so it is kept at one distance
	from the camera, in the direction of a point far behind the forest: it looks as if
	it hangs there, and hills and trees still go in front of it.

	Its eyes follow you, its jaw grumbles now and then, the rocks blown off its top
	drift about, and it laughs when the castle falls. Numbers are in AtmosphereConfig.Moon.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local Logger = require(Modules.Logger)
local AtmosphereConfig = require(Config.AtmosphereConfig)

local log = Logger.new("MoonController")
local MOON = AtmosphereConfig.Moon

local MoonController = {}
local started = false

type Piece = { Part: BasePart, Rest: CFrame, Kind: string, Middle: Vector3, Seed: number }

--[[ What a part does, from its name. ]]
local function kindOf(name: string): string
	if string.sub(name, 1, 3) == "Eye" then
		return "Eye"
	elseif string.sub(name, 1, 3) == "Bit" then
		return "Bit"
	elseif string.sub(name, 1, 4) == "Brow" then
		return "Brow"
	elseif name == "Jaw" or name == "Tusks" then
		return "Jaw"
	end
	return "Still"
end

local function run(template: Model)
	local model = template:Clone()
	model:ScaleTo(MOON.Radius / MOON.ModelRadius)
	local pieces: { Piece } = {}
	local parts: { BasePart } = {}
	local places: { CFrame } = {}
	local origin = model:GetPivot()
	for i, item in model:GetChildren() do
		if item:IsA("BasePart") then
			local eye = MOON.Eyes[item.Name]
			table.insert(pieces, {
				Part = item, Rest = origin:ToObjectSpace(item.CFrame), Kind = kindOf(item.Name),
				Middle = if eye then eye * MOON.Radius else Vector3.zero, Seed = i * 1.7,
			})
			table.insert(parts, item)
		end
	end
	model.Parent = Workspace

	local runState = ReplicatedStorage:WaitForChild("RunState")
	local laughUntil = 0
	runState:GetAttributeChangedSignal("Phase"):Connect(function()
		if runState:GetAttribute("Phase") == "Ended" then
			laughUntil = os.clock() + MOON.LaughSeconds
		end
	end)

	local random = Random.new()
	local look, glance = Vector2.zero, Vector2.zero
	local glanceUntil, nextGlance = 0, os.clock() + 6
	local grumbleAt = os.clock() + 8
	local jaw = 0

	RunService.RenderStepped:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local now = os.clock()
		local eye = camera.CFrame.Position
		local home = if eye.Z > AtmosphereConfig.IslandZ then MOON.IslandHome else MOON.Home
		local toward = (home + MOON.Far - eye).Unit
		local at = CFrame.lookAt(eye + toward * MOON.Distance, eye + toward * MOON.Distance - MOON.Far)
			* CFrame.new(0, math.sin(now * 0.35) * MOON.Bob, 0)
			* CFrame.Angles(0, math.sin(now * 0.17) * 0.05, math.sin(now * 0.23) * 0.035)

		-- Looks where you are, overdone so that it shows, and now and then somewhere else.
		if now > nextGlance then
			glance = Vector2.new(random:NextNumber(-1, 1), random:NextNumber(-0.6, 0.6))
			glanceUntil = now + random:NextNumber(0.6, 1.4)
			nextGlance = now + random:NextNumber(7, 15)
		end
		local off = at:VectorToObjectSpace(eye - home) / MOON.LookStuds
		local want = if now < glanceUntil then glance
			else Vector2.new(math.clamp(off.X, -1, 1), math.clamp(off.Y - 0.3, -1, 1))
		look = look:Lerp(want, 1 - math.exp(-dt * 9))

		local open = 0
		if now < laughUntil then
			open = math.abs(math.sin(now * 9))
		elseif now > grumbleAt then
			local t = now - grumbleAt
			open = math.max(math.sin(t * 7), 0) * 0.6
			if t > 1.8 then
				grumbleAt = now + random:NextNumber(10, 22)
			end
		end
		jaw += (open - jaw) * (1 - math.exp(-dt * 16))

		for i, piece in pieces do
			local rest = piece.Rest
			local place = rest
			if piece.Kind == "Eye" then
				place = CFrame.new(piece.Middle)
					* CFrame.Angles(0, -look.X * MOON.EyeTurn, 0) * CFrame.Angles(look.Y * MOON.EyeTurn * 0.7, 0, 0)
					* CFrame.new(-piece.Middle) * rest
			elseif piece.Kind == "Jaw" then
				place = CFrame.new(0, -jaw * MOON.JawDrop * MOON.Radius, 0) * rest
			elseif piece.Kind == "Brow" then
				place = CFrame.new(0, jaw * MOON.JawDrop * 0.45 * MOON.Radius, 0) * rest
			elseif piece.Kind == "Bit" then
				local s = piece.Seed
				place = CFrame.new(Vector3.new(math.sin(now * 0.31 + s), math.sin(now * 0.43 + s * 2), math.cos(now * 0.37 + s)) * 0.028 * MOON.Radius)
					* rest * CFrame.Angles(now * 0.11 + s, now * 0.16, 0)
			end
			places[i] = at * place
		end
		Workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	end)
	log:Info("ready")
end

function MoonController.Start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local template = ReplicatedStorage:WaitForChild("Moon", 30)
		if template and template:IsA("Model") then
			run(template)
		else
			log:Warn("there is no moon: ServerStorage.Moon is missing")
		end
	end)
end

return MoonController
