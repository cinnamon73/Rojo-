--!strict
--[[
	SunController — the sun over the forest, on your screen only, and it watches you.

	A real model (ServerStorage.Sun, made by tools/sun/pack_sun.py and SunPublisher), hung
	up the way MoonController hangs the moon: at one distance from the camera, in the
	direction of a point far behind the forest. MapService puts out either the sun or, if
	it has not been uploaded, the moon.

	Its eyes never leave you. When you move the head is slower than the eyes, so it is
	still turned the old way while they are already on you, and then it comes round.

	The pupils are parts of their own, on flat sheets behind the openings in the face, so
	they only ever slide and the lids cover them. Numbers are in AtmosphereConfig.Sun.
]]

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local Logger = require(Modules.Logger)
local AtmosphereConfig = require(Config.AtmosphereConfig)
local MoonController = require(script.Parent.MoonController)

local log = Logger.new("SunController")
local SUN = AtmosphereConfig.Sun
local PLACE = AtmosphereConfig.Moon -- the same places to see it from

local SunController = {}
local started = false

--[[ Waits until every piece has been fetched. Half a face in the sky is worse than none. ]]
local function whole(model: Model)
	while true do
		local missing = 0
		ContentProvider:PreloadAsync(model:GetChildren(), function(_, status)
			if status ~= Enum.AssetFetchStatus.Success then
				missing += 1
			end
		end)
		if missing == 0 then
			return
		end
		log:Warn(string.format("%d pieces of the sun did not load, trying again", missing))
		task.wait(5)
	end
end

local function run(template: Model)
	local model = template:Clone()
	whole(model)
	model:ScaleTo(SUN.Radius / SUN.ModelRadius)
	local parts: { BasePart } = {}
	local rests: { CFrame } = {}
	local pupil: { boolean } = {}
	local places: { CFrame } = {}
	local origin = model:GetPivot()
	for _, item in model:GetChildren() do
		if item:IsA("BasePart") then
			table.insert(parts, item)
			table.insert(rests, origin:ToObjectSpace(item.CFrame))
			table.insert(pupil, string.sub(item.Name, 1, 5) == "Pupil")
		end
	end
	model.Parent = Workspace

	-- Which way is left and right for the sun, wherever you stand.
	local facing = CFrame.lookAt(Vector3.zero, -SUN.Far)
	local head = 0 -- how far to the side it is facing, in studs
	local last = Vector3.new(0, math.huge, 0) -- where you were a frame ago

	RunService.RenderStepped:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local now = os.clock()
		local eye = camera.CFrame.Position
		local home = if eye.Z > AtmosphereConfig.IslandZ then PLACE.IslandHome else PLACE.Home
		local middle = eye + (home + SUN.Far - eye).Unit * SUN.Distance
		local at = CFrame.lookAt(middle, eye)
			* CFrame.new(0, math.sin(now * 0.35) * SUN.Bob, 0)
			* CFrame.Angles(0, 0, math.sin(now * 0.23) * SUN.Sway)

		-- `at` looks straight at you. The turn away from that is overdone, or from this far
		-- off you would never see it.
		local side = facing:VectorToObjectSpace(eye - home).X
		if (eye - last).Magnitude > 60 then
			head = side -- you were moved there, not running
		end
		last = eye
		local from = head
		from += (side - from) * (1 - math.exp(-dt * SUN.HeadSpeed))
		head = from
		local turn = math.clamp((side - from) / SUN.LookStuds, -1, 1) * SUN.HeadTurn
		at *= CFrame.Angles(0, turn, 0)
		local slide = CFrame.new(math.sin(turn) * SUN.EyeSlide * SUN.Radius, 0, 0)

		for i, rest in rests do
			places[i] = at * (if pupil[i] then slide * rest else rest)
		end
		Workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	end)
	log:Info("ready")
end

function SunController.Start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local giveUp = os.clock() + 30
		while os.clock() < giveUp do
			local template = ReplicatedStorage:FindFirstChild("Sun")
			if template and template:IsA("Model") and template:FindFirstChild("Halo") then
				run(template)
				return
			elseif ReplicatedStorage:FindFirstChild("Moon") then
				MoonController.Start()
				return
			end
			task.wait(0.25)
		end
		log:Warn("nothing is in the sky: ServerStorage has no Sun and no Moon")
	end)
end

return SunController
