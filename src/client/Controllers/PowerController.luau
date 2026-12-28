--!strict
--[[
	PowerController — draws spells and arms going off, ours and everyone's.

	The server decides when a power fires and what it hits, and says so on the
	FXEvent bus as "Cast". Things fly here for exactly as long as the server
	waits before doing the damage. Explosions come as their own event, so what
	you see blow up is what was really hit.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local PowerConfig = require(ReplicatedStorage:WaitForChild("Config").PowerConfig)
local GunMeshes = require(Modules.GunMeshes)
local Remotes = require(Modules.Remotes)
local VFX = require(Modules.VFX)

local HordeController = require(script.Parent.HordeController)
local RigController = require(script.Parent.RigController)
local ViewModelController = require(script.Parent.ViewModelController)

local player = Players.LocalPlayer

local PowerController = {}

-- Something in the air. `At` gives its place from 0 to 1 through the flight.
type Flyer = { Parts: { { Part: BasePart, Offset: CFrame } }, Begin: number, Time: number, At: (number) -> CFrame }
local flyers: { Flyer } = {}

local function trail(part: BasePart, color: Color3)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color, Color3.fromRGB(70, 30, 20))
	emitter.LightEmission = 0.8
	emitter.Lifetime = NumberRange.new(0.25, 0.45)
	emitter.Rate = 70
	emitter.Speed = NumberRange.new(0, 2)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.1), NumberSequenceKeypoint.new(1, 0) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	emitter.Parent = part
end

local function fly(power: PowerConfig.Power, size: number, smoky: boolean, wait: number, time: number, at: (number) -> CFrame)
	local copies = GunMeshes.Copy(power.Thrown, size, CFrame.identity)
	if #copies == 0 then
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.one * size
		ball.Color = power.Color
		ball.Material = Enum.Material.Neon
		copies = { ball :: any }
	end
	local parts = {}
	for i, part in ipairs(copies) do
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		parts[i] = { Part = part, Offset = part.CFrame }
	end
	if smoky then
		trail(copies[1], power.Color)
	end
	table.insert(flyers, { Parts = parts, Begin = os.clock() + wait, Time = time, At = at })
end

local function step()
	local now = os.clock()
	for i = #flyers, 1, -1 do
		local flyer = flyers[i]
		local t = (now - flyer.Begin) / flyer.Time
		if t >= 1 then
			table.remove(flyers, i)
			for _, piece in ipairs(flyer.Parts) do
				piece.Part:Destroy()
			end
		elseif t >= 0 then
			local frame = flyer.At(t)
			for _, piece in ipairs(flyer.Parts) do
				piece.Part.CFrame = frame * piece.Offset
				if not piece.Part.Parent then
					piece.Part.Parent = Workspace
				end
			end
		end
	end
end

--[[ Where a cast leaves from: our own hand, or the other player's. ]]
local function sourceOf(userId: any, id: string): (Vector3?, boolean)
	local caster = Players:GetPlayerByUserId(tonumber(userId) or 0)
	if not caster then
		return nil, false
	end
	if caster == player then
		return ViewModelController.PowerTip(id), true
	end
	local character = caster.Character
	local tip = RigController.Cast(userId, id)
	if tip then
		return tip, false
	end
	return if character then character:GetPivot().Position + Vector3.new(0, 2.5, 0) else nil, false
end

local draw: { [string]: (Vector3, any, PowerConfig.Power) -> () } = {}

draw.Fireball = function(from, payload, power)
	for _, shot in ipairs(payload.Shots) do
		local last = shot.Pos
		fly(power, 1.3, true, shot.Wait, shot.Time, function(t)
			-- Follows its target, which is still walking.
			last = HordeController.CentreOf(shot.Id) or last
			local at = from:Lerp(last, t) + Vector3.new(0, math.sin(t * math.pi) * 1.6, 0)
			-- The flame trails behind, so its tip points back along the path.
			return CFrame.lookAt(at, last + Vector3.new(0, 0.01, 0.01)) * CFrame.Angles(math.rad(90), 0, 0)
		end)
	end
end

draw.Grenade = function(from, payload, power)
	for _, shot in ipairs(payload.Shots) do
		local rise = 7 + (shot.Pos - from).Magnitude * 0.12
		fly(power, 1.5, false, shot.Wait, shot.Time, function(t)
			local at = from:Lerp(shot.Pos, t) + Vector3.new(0, 4 * rise * t * (1 - t), 0)
			return CFrame.new(at) * CFrame.Angles(t * -11, t * 3, 0)
		end)
	end
end

draw.Saw = function(from, payload, power)
	for _, shot in ipairs(payload.Shots) do
		fly(power, 4.2, false, shot.Wait, shot.Time, function(t)
			local out = PowerConfig.SawOut(t)
			-- Leaves the arm and drops onto its real path in the first few studs.
			local at = (shot.From + shot.Path * out):Lerp(from + shot.Path * out, math.max(1 - out * 5, 0))
			-- Lying flat, so it reads as cutting through legs.
			return CFrame.lookAt(at, at + shot.Path) * CFrame.Angles(0, 0, math.rad(78)) * CFrame.Angles(t * -60, 0, 0)
		end)
	end
end

draw.Lightning = function(from, payload, power)
	local points = { from }
	for _, point in ipairs(payload.Points) do
		table.insert(points, point)
	end
	VFX.Arc(points, power.Color)
end

local function onCast(payload: any)
	local power = PowerConfig.Get(payload.Power)
	if not power then
		return
	end
	local from, ours = sourceOf(payload.UserId, power.Id)
	if ours then
		ViewModelController.Cast(power.Id, payload.Cooldown)
	end
	if from then
		draw[power.Id](from, payload, power)
		if ours then
			VFX.Sound(if power.Id == "Lightning" then "Zap" else "Cast", Workspace.CurrentCamera)
		end
	end
end

local started = false

function PowerController.Start(client: any)
	if started then
		return
	end
	started = true

	local function onLoadout()
		local ids = {}
		for i, power in ipairs(client.Loadout.Powers) do
			ids[i] = power.Id
		end
		ViewModelController.SetPowers(ids)
	end
	client.LoadoutChanged:Connect(onLoadout)
	onLoadout()

	;(Remotes.Get("FXEvent") :: RemoteEvent).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and payload.Kind == "Cast" then
			onCast(payload)
		end
	end)
	RunService.RenderStepped:Connect(step)
end

return PowerController
