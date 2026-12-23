--!strict
--[[
	GooController — everything slime leaves behind: balls in flight, splats on
	the ground, droplets when one bursts, and what being hit by it looks like.

	All of it is for show. The server decides who was hit and slows them with two
	attributes on the character, SlimedUntil and SlimedSlow. MovementController
	reads those for the speed; this reads them for the screen and the drips.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local VFX = require(ReplicatedStorage:WaitForChild("Modules").VFX)

local GooController = {}

local COLOR = Color3.fromRGB(110, 235, 70)
local SPLAT_SECONDS = 2.2
local MAX_SPLATS = 14
local STORAGE = CFrame.new(0, -500, 0)

local player = Players.LocalPlayer

type Ball = { Part: BasePart, Drops: { BasePart }, From: Vector3, To: Vector3, At: number, Seconds: number }
type Splat = { Parts: { BasePart }, Position: Vector3, At: number, Turn: number }
type Drop = { Part: BasePart, From: Vector3, Velocity: Vector3, At: number, Size: number }

local balls: { Ball } = {}
local splats: { Splat } = {}
local drops: { Drop } = {}
local spare: { BasePart } = {}
local lastSplat = 0

--========================================================================
-- Blobs, kept and reused
--========================================================================

local function take(): BasePart
	local part = table.remove(spare)
	if part then
		return part
	end
	-- The slime's own faceted lump, so the ball matches what it brewed.
	local bodies = ReplicatedStorage:FindFirstChild("EnemyBodies")
	local slime = bodies and bodies:FindFirstChild("Slime")
	local lump = slime and slime:FindFirstChild("Core")
	local blob: BasePart
	if lump and lump:IsA("BasePart") then
		blob = lump:Clone()
		blob:ClearAllChildren()
	else
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		blob = ball
	end
	blob.Name = "Goo"
	blob.Color = COLOR
	blob.Material = Enum.Material.Neon
	blob.Anchored = true
	blob.CanCollide = false
	blob.CanQuery = false
	blob.CanTouch = false
	blob.CastShadow = false
	blob.CFrame = STORAGE
	blob.Parent = Workspace
	return blob
end

local function give(part: BasePart)
	part.CFrame = STORAGE
	table.insert(spare, part)
end

local function arc(ball: Ball, t: number): Vector3
	local lift = math.min(5, (ball.To - ball.From).Magnitude * 0.12)
	return ball.From:Lerp(ball.To, t) + Vector3.new(0, t * (1 - t) * 4 * lift, 0)
end

--[[ Droplets flying out of a point. ]]
function GooController.Burst(position: Vector3, count: number, power: number)
	for _ = 1, count do
		if #drops > 90 then
			return
		end
		local part = take()
		part.Transparency = 0.1
		local angle = math.random() * math.pi * 2
		local out = power * (0.35 + math.random() * 0.65)
		table.insert(drops, {
			Part = part, From = position, At = os.clock(), Size = 0.22 + math.random() * 0.32,
			Velocity = Vector3.new(math.cos(angle) * out, power * (0.7 + math.random() * 0.8), math.sin(angle) * out),
		})
	end
end

--[[ A slime ball leaves a mouth and lands `seconds` later. ]]
function GooController.Throw(from: Vector3, to: Vector3, seconds: number)
	local ball: Ball = { Part = take(), Drops = {}, From = from, To = to, At = os.clock(), Seconds = seconds }
	ball.Part.Transparency = 0.05
	for i = 1, 3 do
		ball.Drops[i] = take()
		ball.Drops[i].Transparency = 0.15
	end
	table.insert(balls, ball)
	GooController.Burst(from, 3, 5)
	VFX.Sound("Spit", ball.Part)
end

local function clearSplat(index: number)
	for _, part in ipairs(table.remove(splats, index).Parts) do
		give(part)
	end
end

local function land(ball: Ball, now: number)
	give(ball.Part)
	for _, part in ipairs(ball.Drops) do
		give(part)
	end
	GooController.Burst(ball.To + Vector3.new(0, 0.3, 0), 6, 13)
	if #splats >= MAX_SPLATS then
		clearSplat(1)
	end
	local splat: Splat = { Parts = {}, Position = ball.To, At = now, Turn = math.random() * 6 }
	for i = 1, 6 do
		splat.Parts[i] = take()
		splat.Parts[i].Transparency = 0.2
	end
	if now - lastSplat > 0.05 then
		lastSplat = now
		splat.Parts[1].CFrame = CFrame.new(ball.To)
		VFX.Sound("Splat", splat.Parts[1])
	end
	table.insert(splats, splat)
end

--========================================================================
-- Being slimed
--========================================================================

--[[ Seconds of slime left on a character. ]]
local function slimeLeft(character: Model?): number
	local untilTime = character and character:GetAttribute("SlimedUntil")
	return if type(untilTime) == "number" then untilTime - Workspace:GetServerTimeNow() else 0
end

local overlay: ScreenGui
local edges: { Frame } = {}
type Run = { Frame: Frame, X: number, Width: number, Length: number, Speed: number }
local runs: { Run } = {}

local function buildOverlay()
	overlay = Instance.new("ScreenGui")
	overlay.Name = "Slimed"
	overlay.IgnoreGuiInset = true
	overlay.ResetOnSpawn = false
	overlay.DisplayOrder = -5 -- under every bit of the HUD
	overlay.Enabled = false

	for i, e in ipairs({
		{ UDim2.fromScale(1, 0.2), UDim2.fromScale(0, 0), 90 },
		{ UDim2.fromScale(1, 0.2), UDim2.fromScale(0, 0.8), -90 },
		{ UDim2.fromScale(0.16, 1), UDim2.fromScale(0, 0), 0 },
		{ UDim2.fromScale(0.16, 1), UDim2.fromScale(0.84, 0), 180 },
	}) do
		local frame = Instance.new("Frame")
		frame.Size, frame.Position = e[1] :: UDim2, e[2] :: UDim2
		frame.BackgroundColor3 = Color3.fromRGB(70, 200, 60)
		frame.BorderSizePixel = 0
		local fade = Instance.new("UIGradient")
		fade.Rotation = e[3] :: number
		fade.Transparency = NumberSequence.new(0.1, 1)
		fade.Parent = frame
		frame.Parent = overlay
		edges[i] = frame
	end

	-- Runs of slime down from the top edge, clear of the middle of the screen.
	local random = Random.new(5)
	for i = 1, 14 do
		local left = i % 2 == 0
		local frame = Instance.new("Frame")
		frame.BackgroundColor3 = COLOR:Lerp(Color3.fromRGB(30, 140, 60), random:NextNumber(0, 0.6))
		frame.BorderSizePixel = 0
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = frame
		frame.Parent = overlay
		local x = random:NextNumber(0, 0.3)
		runs[i] = {
			Frame = frame, X = if left then x else 1 - x,
			Width = random:NextNumber(0.012, 0.034),
			-- Longest at the sides, so they never hang over the crosshair.
			Length = random:NextNumber(0.1, 0.42) * (1 - x * 2.2) + 0.05,
			Speed = random:NextNumber(0.7, 1.5),
		}
	end
	overlay.Parent = player:WaitForChild("PlayerGui")
end

local hitAt = 0
local lastUntil: any = nil

local function drawOverlay(now: number)
	local character = player.Character
	local left = slimeLeft(character)
	local mark = character and character:GetAttribute("SlimedUntil")
	if mark ~= lastUntil then
		if left > 0 and not overlay.Enabled then
			hitAt = now
		end
		lastUntil = mark
	end
	local on = left > 0
	overlay.Enabled = on
	if not on then
		return
	end
	local strength = math.clamp(left / 0.7, 0, 1)
	for _, edge in ipairs(edges) do
		edge.BackgroundTransparency = 1 - 0.4 * strength
	end
	local age = now - hitAt
	for _, run in ipairs(runs) do
		local reach = run.Length * (1 - math.exp(-age * 2.4 * run.Speed))
		run.Frame.Size = UDim2.fromScale(run.Width, reach + 0.12)
		run.Frame.Position = UDim2.fromScale(run.X - run.Width / 2, -0.12)
		run.Frame.BackgroundTransparency = 1 - 0.75 * strength
	end
end

-- Teammates drip while they are slowed.
local dripping: { [Model]: ParticleEmitter } = {}

local function drawDrips()
	for character, emitter in pairs(dripping) do
		if not character.Parent then
			dripping[character] = nil
		else
			emitter.Enabled = slimeLeft(character) > 0
		end
	end
	for _, other in ipairs(Players:GetPlayers()) do
		local character = other.Character
		if other ~= player and character and not dripping[character] and slimeLeft(character) > 0 then
			local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("HumanoidRootPart")
			if torso then
				local emitter = Instance.new("ParticleEmitter")
				emitter.Name = "Slimed"
				emitter.Color = ColorSequence.new(COLOR)
				emitter.LightEmission = 0.4
				emitter.Rate = 26
				emitter.Lifetime = NumberRange.new(0.5, 0.8)
				emitter.Speed = NumberRange.new(0.5, 2)
				emitter.SpreadAngle = Vector2.new(180, 180)
				emitter.Acceleration = Vector3.new(0, -14, 0)
				emitter.Size = NumberSequence.new(0.5, 0.15)
				emitter.Transparency = NumberSequence.new(0.1, 0.6)
				emitter.Parent = torso
				dripping[character] = emitter
			end
		end
	end
end

--========================================================================
-- Every frame
--========================================================================

local function step()
	local now = os.clock()
	for i = #balls, 1, -1 do
		local ball = balls[i]
		local t = (now - ball.At) / ball.Seconds
		if t >= 1 then
			table.remove(balls, i)
			land(ball, now)
		else
			local at, ahead = arc(ball, t), arc(ball, t + 0.04)
			local wobble = 1 + math.sin(now * 28) * 0.12
			ball.Part.Size = Vector3.new(0.85 * wobble, 0.85 / wobble, 1.2)
			ball.Part.CFrame = if (ahead - at).Magnitude > 0.01 then CFrame.lookAt(at, ahead) else CFrame.new(at)
			for k, part in ipairs(ball.Drops) do
				part.Size = Vector3.one * (0.5 - k * 0.11)
				part.CFrame = CFrame.new(arc(ball, math.max(0, t - k * 0.07)))
			end
		end
	end

	for i = #splats, 1, -1 do
		local splat = splats[i]
		local age = now - splat.At
		if age > SPLAT_SECONDS then
			clearSplat(i)
		else
			local spread = 1 - (1 - math.min(1, age / 0.22)) ^ 3
			local dry = 1 - math.max(0, age - (SPLAT_SECONDS - 0.7)) / 0.7
			for k, part in ipairs(splat.Parts) do
				local angle = splat.Turn + k * 2.4
				local out = if k == 1 then 0 else (1.2 + (k % 3) * 0.5) * spread
				local size = (if k == 1 then 3.1 else 1.7 - (k % 3) * 0.35) * spread * dry
				part.Size = Vector3.new(math.max(size, 0.05), 0.22 * dry + 0.03, math.max(size, 0.05))
				part.CFrame = CFrame.new(splat.Position + Vector3.new(math.cos(angle) * out, 0.05, math.sin(angle) * out))
					* CFrame.Angles(0, angle, 0)
			end
		end
	end

	for i = #drops, 1, -1 do
		local drop = drops[i]
		local age = now - drop.At
		local at = drop.From + drop.Velocity * age + Vector3.new(0, -32 * age * age, 0)
		if age > 1.2 or at.Y < drop.From.Y - 1.6 then
			table.remove(drops, i)
			give(drop.Part)
		else
			drop.Part.Size = Vector3.one * drop.Size
			drop.Part.CFrame = CFrame.new(at)
		end
	end

	drawOverlay(now)
	drawDrips()
end

local started = false

function GooController.Start()
	if started then
		return
	end
	started = true
	buildOverlay()
	RunService.RenderStepped:Connect(step)
end

return GooController
