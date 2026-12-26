--!strict
--[[
	CircleController — the green circles that open in the ground under a boneling
	climbing out. Purely for show. The warlock's own circle is part of his body.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CircleController = {}

local STORAGE = CFrame.new(0, -500, 0)
local OPEN, CLOSE = 0.25, 0.4
-- Against the size of the warlock's own.
local SCALE = 0.62

type Circle = { Part: BasePart, Full: Vector3, At: number, Seconds: number, Position: Vector3 }
local circles: { Circle } = {}
local spare: { BasePart } = {}

local function make(): BasePart?
	local bodies = ReplicatedStorage:FindFirstChild("EnemyBodies")
	local warlock = bodies and bodies:FindFirstChild("BoneWarlock")
	local rune = warlock and warlock:FindFirstChild("Rune")
	if not rune or not rune:IsA("BasePart") then
		return nil
	end
	local part = rune:Clone()
	part:ClearAllChildren()
	part.Name = "SummonCircle"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 0
	part:SetAttribute("Full", rune.Size)
	return part
end

function CircleController.Open(position: Vector3, seconds: number)
	local part = table.remove(spare) or make()
	if not part then
		return
	end
	part.Parent = Workspace
	table.insert(circles, {
		Part = part, Full = part:GetAttribute("Full") :: Vector3, At = os.clock(), Seconds = seconds,
		Position = position + Vector3.new(0, 0.12, 0),
	})
end

local function step()
	local now = os.clock()
	for i = #circles, 1, -1 do
		local circle = circles[i]
		local age = now - circle.At
		if age >= circle.Seconds + CLOSE then
			table.remove(circles, i)
			circle.Part.CFrame = STORAGE
			table.insert(spare, circle.Part)
		else
			local open = math.min(age / OPEN, 1, (circle.Seconds + CLOSE - age) / CLOSE)
			local wide = SCALE * math.max(open * (2 - open), 0.02)
			circle.Part.Size = Vector3.new(circle.Full.X * wide, circle.Full.Y, circle.Full.Z * wide)
			circle.Part.CFrame = CFrame.new(circle.Position) * CFrame.Angles(0, age * 2, 0)
		end
	end
end

local started = false

function CircleController.Start()
	if started then
		return
	end
	started = true
	RunService.RenderStepped:Connect(step)
end

return CircleController
