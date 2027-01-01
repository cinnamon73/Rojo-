--!strict
--[[
	SunfallController — the Zealot's F, flown and drawn on your own screen.

	You go up in a pillar of light, come out in front of the big sun with the whole map under
	you, and fall where you look. There is nothing to press: you hang for a moment, and then
	it is faster and heavier all the way down, and the crash stops everything for a blink.

	MovementController carries the body along the path given here, so the camera stays
	Roblox's own all the way. The server is told when the dive starts, so that everyone else
	can see a comet leave the sun, now and then while it turns, and again when it lands. Numbers are in SunfallConfig.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local AssetConfig = require(ReplicatedStorage:WaitForChild("Config").AssetConfig)
local Create = require(Modules.UI.Create)
local Remotes = require(Modules.Remotes)
local SunfallConfig = require(ReplicatedStorage:WaitForChild("Config").SunfallConfig)
local SunfallFX = require(Modules.SunfallFX)
local VFX = require(Modules.VFX)
local Worn = require(Modules.UI.Worn)

local AtmosphereController = require(script.Parent.AtmosphereController)
local CameraController = require(script.Parent.CameraController)
local HordeController = require(script.Parent.HordeController)
local MovementController = require(script.Parent.MovementController)
local SunController = require(script.Parent.SunController)
local UltController = require(script.Parent.UltController)
local ViewModelController = require(script.Parent.ViewModelController)

local player = Players.LocalPlayer

local SunfallController = {}

local GOLD, ORANGE = Color3.fromRGB(255, 214, 120), Color3.fromRGB(255, 120, 30)
local ENEMY, FRIEND = Color3.fromRGB(255, 84, 60), Color3.fromRGB(156, 204, 118) -- as on the map
local FEET = Vector3.new(0, 3, 0) -- from the ground to the middle of you
local MOST_DOTS = 140

type Flight = {
	Stage: string, -- Rise, Dive, Crash
	At: number, -- when that began
	Start: Vector3, Perch: Vector3,
	To: Vector3, -- on the ground
	Radius: number,
	Where: Vector3, Was: number, -- on the way down: the body, and how much of the time had gone
	Eye: Vector3, -- from the body to your eyes, as the dive began
	SteerAt: number, -- when it was last steered
	Told: Vector3, ToldAt: number, -- the landing everyone else knows of
	Swung: boolean,
	Wind: Sound?,
	Target: SunfallFX.Target?,
}
local flight: Flight? = nil
-- Everyone else on their way down, by UserId.
local falling: { [number]: { Send: (Vector3) -> (), Target: SunfallFX.Target } } = {}

local gui: ScreenGui? = nil
local sheet: Frame
local flash: Frame
local edges: { Frame } = {}
local line: TextLabel
local dots: { Frame } = {}

local function build()
	local made = Create.new("ScreenGui", {
		Name = "Sunfall", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 40, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}) :: ScreenGui
	flash = Create.new("Frame", { Name = "Flash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = GOLD, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 5, Parent = made }) :: Frame
	edges = Worn.Edges(made, ORANGE, 0.3) -- fire, as you fall
	sheet = Worn.Sheet(made)
	line = Worn.Line("Line", sheet, UDim2.fromOffset(500, 30), UDim2.new(0.5, -250, 0.5, 60), 22, { TextXAlignment = Enum.TextXAlignment.Center, Visible = false })
	made.Parent = player:WaitForChild("PlayerGui")
	gui = made
end

local function shine(from: number, seconds: number)
	flash.BackgroundTransparency = from
	TweenService:Create(flash, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
end

--[[ Where everybody is, from up there: red for enemies, green for friends. ]]
local function mark(shown: boolean)
	local used = 0
	local camera = Workspace.CurrentCamera
	local function dot(at: Vector3, size: number, color: Color3)
		if used >= MOST_DOTS or not camera or not gui then
			return
		end
		local seen = camera:WorldToViewportPoint(at)
		if seen.Z <= 0 then
			return
		end
		used += 1
		local spot = dots[used]
		if not spot then
			spot = Create.new("Frame", { Name = "Dot", AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, Parent = gui }, { Create.Corner(UDim.new(0.5, 0)) }) :: Frame
			dots[used] = spot
		end
		spot.Size = UDim2.fromOffset(size, size)
		spot.Position = UDim2.fromOffset(seen.X, seen.Y)
		spot.BackgroundColor3 = color
		spot.Visible = true
	end
	if shown then
		for _, other in ipairs(Players:GetPlayers()) do
			local root = other ~= player and other.Character and other.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				dot(root.Position, 10, FRIEND)
			end
		end
		HordeController.ForEach(function(at)
			dot(at, 5, ENEMY)
		end, function() end)
	end
	for i = used + 1, #dots do
		dots[i].Visible = false
	end
end

--[[ The ground under the crosshair, or the nearest to it that will do. Seen from `from`, if
     that is not where your eyes are; then `now` is kept unless you look at some ground. ]]
local function aimed(now: Vector3, from: Vector3?): Vector3
	local camera = Workspace.CurrentCamera :: Camera
	local solid = SunfallFX.Solid()
	local origin, look = from or camera.CFrame.Position, camera.CFrame.LookVector
	local hit = Workspace:Raycast(origin, look * SunfallConfig.Reach, solid)
	if from and not hit then
		return now
	end
	local wanted = if hit then hit.Position else origin + look * SunfallConfig.Reach
	if hit and hit.Normal.Y < 0.6 then
		wanted += Vector3.new(hit.Normal.X, 0, hit.Normal.Z) * 3 -- a wall: beside it, not in it
	end
	local x, z = SunfallConfig.Fit(wanted.X, wanted.Z)
	local near = hit ~= nil and math.abs(x - wanted.X) + math.abs(z - wanted.Z) < 1
	local top = if near then wanted.Y + 5 else 120
	local ground = Workspace:Raycast(Vector3.new(x, top, z), Vector3.new(0, -300, 0), solid)
	return if ground then ground.Position else now
end

local function stage(current: Flight, name: string)
	current.Stage, current.At = name, os.clock()
end

local function finish()
	local current = flight
	flight = nil
	if current and current.Target then
		current.Target:Destroy()
	end
	if current and current.Wind then
		current.Wind:Destroy()
	end
	line.Visible = false
	mark(false)
	Worn.Glow(edges, 0)
	SunController.Pin(nil)
	AtmosphereController.Clear(false)
	CameraController.Rush(0)
end

--[[ You are down. Everything stops, black and white, and then it goes off. ]]
local function land(current: Flight)
	stage(current, "Crash")
	;(Remotes.Get("AbilityRequest") :: RemoteEvent):FireServer("Land", current.To)
	if current.Target then
		current.Target:Destroy()
		current.Target = nil
	end
	if current.Wind then
		current.Wind:Destroy()
		current.Wind = nil
	end
	line.Visible = false
	mark(false)
	Worn.Glow(edges, 0)
	CameraController.Rush(0)
	CameraController.Punch(-22)
	CameraController.Dip(2.3)
	VFX.Sound("Thud", Workspace.CurrentCamera, { 0.3, 2 })
	UltController.Drop(SunfallConfig.Freeze)
	-- You were looking at your feet. Up, and the way you were going.
	local camera = Workspace.CurrentCamera :: Camera
	local look = camera.CFrame.LookVector
	local level = Vector3.new(look.X, 0, look.Z)
	if level.Magnitude > 0.01 then
		CameraController.Face(level.Unit - Vector3.new(0, 0.12, 0))
	end
	local at, radius = current.To, current.Radius
	task.delay(SunfallConfig.Freeze, function()
		SunfallFX.Crash(at, radius)
		shine(0.1, 0.45)
		CameraController.Punch(20)
		CameraController.Shake(5)
	end)
end

--[[ On the way down: the landing goes after where you look. ]]
local function steer(current: Flight, t: number)
	local now = os.clock()
	local done = SunfallFX.Fall(t)
	local step = SunfallConfig.Steer * math.max(1 - done, SunfallConfig.SteerLate) * math.clamp(now - current.SteerAt, 0, 0.1)
	current.SteerAt = now
	local function put(x: number, y: number, z: number)
		local ground = Workspace:Raycast(Vector3.new(x, y + 40, z), Vector3.new(0, -300, 0), SunfallFX.Solid())
		current.To = Vector3.new(x, if ground then ground.Position.Y else y, z)
	end
	if (1 - t) * SunfallConfig.Dive < SunfallConfig.Settled then
		-- It may still have been on its way across somewhere nobody may land.
		local x, z = SunfallConfig.Fit(current.To.X, current.To.Z)
		if math.abs(x - current.To.X) + math.abs(z - current.To.Z) > 0.5 then
			put(x, current.To.Y, z)
		end
		return
	end
	-- Looked at from your eyes as you start and from your feet as you land, so that the
	-- mark stays where it is for as long as you hold still.
	local wanted = aimed(current.To, current.Where + current.Eye * (1 - done) - FEET * done)
	local away = wanted - current.To
	if away.Magnitude < SunfallConfig.SteerLeast then
		return
	end
	local next = if away.Magnitude <= step then wanted else current.To + away.Unit * step
	put(next.X, next.Y, next.Z)
	if now - current.ToldAt >= SunfallConfig.TellEvery and (current.To - current.Told).Magnitude > 8 then
		current.Told, current.ToldAt = current.To, now
		;(Remotes.Get("AbilityRequest") :: RemoteEvent):FireServer("Steer", current.To)
	end
end

--[[ Where the body is now, asked every step. Nil once it is over. ]]
local function fly(): Vector3?
	local current = flight
	if not current then
		return nil
	end
	local since = os.clock() - current.At
	if current.Stage == "Rise" then
		local t = since / SunfallConfig.Rise
		if t < 1 then
			flash.BackgroundTransparency = 1 - t ^ 3
			CameraController.Rush(t)
			return current.Start + Vector3.new(0, 80 * t ^ 2, 0)
		end
		stage(current, "Dive")
		flash.BackgroundTransparency = 0
		shine(0, 0.45)
		CameraController.Rush(0)
		CameraController.Face((current.Start - current.Perch).Unit)
		SunController.Pin(current.Perch + SunController.Way(current.Perch) * SunfallConfig.SunAway)
		SunController.Flare()
		AtmosphereController.Clear(true)
		local target = SunfallFX.Target(current.Radius)
		current.Target = target
		current.To = aimed(current.Start - FEET)
		target:Move(current.To)
		current.Where, current.Was = current.Perch, 0
		current.Eye = Vector3.new(0, 2, 0)
		current.SteerAt, current.Told, current.ToldAt = current.At, current.To, current.At
		;(Remotes.Get("AbilityRequest") :: RemoteEvent):FireServer("Dive", current.To)
		CameraController.Shake(1)
		VFX.Sound("Slam", Workspace.CurrentCamera, { 0.5, 0.9 })
		local wind = Instance.new("Sound")
		wind.SoundId, wind.PlaybackSpeed, wind.Volume = AssetConfig.Builtin.Wind[1], AssetConfig.Builtin.Wind[2], 0
		wind.Parent = gui
		wind:Play()
		current.Wind = wind
		return current.Perch
	elseif current.Stage == "Crash" then
		if since >= SunfallConfig.Stuck then
			finish()
			return nil
		end
		return current.To + FEET
	end
	local t = since / SunfallConfig.Dive
	if t >= 1 then
		land(current)
		return current.To + FEET
	end
	steer(current, t)
	current.Where = SunfallFX.Next(current.Where, current.To + FEET, current.Was, t)
	current.Was = t
	local weight = SunfallFX.Fall(t)
	CameraController.Rush(math.min(weight * 1.6, 1))
	CameraController.Shake(0.15 + 1.1 * weight)
	Worn.Glow(edges, math.min(weight * 1.8, 0.95))
	if current.Wind then
		current.Wind.Volume, current.Wind.PlaybackSpeed = 0.2 + 1.8 * weight, 0.7 + 0.8 * weight
	end
	if not current.Swung and SunfallConfig.Dive - since < 0.22 then
		current.Swung = true
		ViewModelController.Fire(1, 0.6, true)
	end
	return current.Where
end

--[[ F. `radius` is how wide the crash will be. ]]
function SunfallController.Use(root: BasePart, radius: number)
	if flight then
		return
	end
	if not gui then
		build()
	end
	local start = root.Position
	local way = SunController.Way(start)
	local back = Vector3.new(way.X, 0, way.Z).Unit * SunfallConfig.Back
	flight = {
		Stage = "Rise", At = os.clock(), Start = start,
		Perch = Vector3.new(start.X, math.max(start.Y, 8), start.Z) + back + Vector3.new(0, SunfallConfig.Height, 0),
		To = start - FEET, Radius = radius, Swung = false, Target = nil, Wind = nil,
		Where = start, Was = 0, Eye = Vector3.zero, SteerAt = 0, Told = start, ToldAt = 0,
	}
	SunfallFX.Pillar(start - FEET, 12, 300, 0.7)
	VFX.Sound("Swing", Workspace.CurrentCamera, { 0.8, 1.2 })
	-- If something else takes the body, a respawn or the end of the run, it is called off.
	if not MovementController.Carry(fly, finish) then
		finish()
	end
end

--[[ Someone else's. ]]
function SunfallController.Seen(payload: any)
	if payload.UserId == player.UserId then
		return -- already drawn
	end
	local at = payload.Pos
	if typeof(at) ~= "Vector3" then
		return
	end
	if payload.Stage == "Rise" then
		SunfallFX.Pillar(at - FEET, 12, 300, 0.8)
	elseif payload.Stage == "Dive" then
		local seconds = math.clamp(tonumber(payload.Seconds) or 0.8, 0.3, 2)
		SunController.Flare()
		local target = SunfallFX.Target(tonumber(payload.Radius) or SunfallConfig.Radius)
		target:Move(at)
		local seen = { Send = SunfallFX.Comet(SunController.Mouth(), at, seconds), Target = target }
		falling[payload.UserId] = seen
		task.delay(seconds, function()
			target:Destroy()
			if falling[payload.UserId] == seen then
				falling[payload.UserId] = nil
			end
		end)
	elseif payload.Stage == "Steer" then
		local seen = falling[payload.UserId]
		if seen then
			seen.Send(at)
			seen.Target:Move(at)
		end
	elseif payload.Stage == "Land" then
		SunfallFX.Crash(at, tonumber(payload.Radius) or SunfallConfig.Radius)
		local camera = Workspace.CurrentCamera
		local away = if camera then (camera.CFrame.Position - at).Magnitude else math.huge
		CameraController.Shake(3 * math.clamp(1 - away / 160, 0, 1))
	end
end

local started = false

function SunfallController.Start()
	if started then
		return
	end
	started = true

	RunService.RenderStepped:Connect(function()
		local current = flight
		if not current or not current.Target then
			return
		end
		-- The sky is clear of words once you are really falling.
		line.Text = "Look where you want to land"
		line.Visible = os.clock() - current.At < 1.1
		mark(true)
		current.Target:Move(current.To)
	end)
end

return SunfallController
