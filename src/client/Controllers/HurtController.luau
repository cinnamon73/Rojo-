--!strict
--[[
	HurtController — where that came from.

	The server says where each blow to you started. A red arc round the crosshair
	points at it, and keeps pointing as you turn, so a shot from behind can be
	found. The edges of the screen flush with it, more for a harder hit.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Create = require(Modules.UI.Create)
local Remotes = require(Modules.Remotes)

local player = Players.LocalPlayer

local HurtController = {}

local COLOR = Color3.fromRGB(255, 52, 44)
local MARKS = 5
local SECONDS = 1.5
-- Each arc is a few short bars, so it needs no picture.
local PIECES = 9
local PIECE_DEGREES = 5
local RADIUS = 118
-- Blows from nearly the same way share an arc.
local JOIN_DEGREES = 25
local FLUSH = 0.42 -- the most the edges ever cover

type Mark = { From: Vector3, At: number, Strength: number, Pieces: { Frame } }

local marks: { Mark } = {}
local edges: { Frame } = {}
local flush = 0

--[[ Degrees clockwise from straight ahead, seen from above. ]]
function HurtController.AngleTo(camera: CFrame, from: Vector3): number
	local look, away = camera.LookVector, from - camera.Position
	local ahead = math.atan2(look.X, -look.Z)
	local toward = math.atan2(away.X, -away.Z)
	return (math.deg(toward - ahead) + 180) % 360 - 180
end

local function hurt(from: Vector3, share: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local now = os.clock()
	local strength = math.clamp(0.45 + share * 3, 0.45, 1)
	flush = math.min(math.max(flush, 0.2 + share * 2.2), 1)

	local angle = HurtController.AngleTo(camera.CFrame, from)
	local chosen = marks[1]
	for _, mark in ipairs(marks) do
		if now - mark.At < SECONDS then
			local gap = math.abs((angle - HurtController.AngleTo(camera.CFrame, mark.From) + 180) % 360 - 180)
			if gap < JOIN_DEGREES then
				chosen = mark
				break
			end
		end
		if mark.At < chosen.At then
			chosen = mark
		end
	end
	chosen.From, chosen.At, chosen.Strength = from, now, strength
end

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local now = os.clock()
	for _, mark in ipairs(marks) do
		local age = (now - mark.At) / SECONDS
		local shown = age < 1
		local angle = if shown then HurtController.AngleTo(camera.CFrame, mark.From) else 0
		-- Starts a little wide and snaps in, which is what catches the eye.
		local radius = RADIUS + 26 * math.max(1 - age * 7, 0)
		for i, piece in ipairs(mark.Pieces) do
			piece.Visible = shown
			if shown then
				local off = i - (PIECES + 1) / 2
				local at = math.rad(angle + off * PIECE_DEGREES)
				piece.Position = UDim2.new(0.5, math.sin(at) * radius, 0.5, -math.cos(at) * radius)
				piece.Rotation = math.deg(at)
				-- Fades toward its ends, and away over the last half.
				local solid = mark.Strength * (1 - math.abs(off) / (PIECES / 2) * 0.75) * math.min((1 - age) * 2, 1)
				piece.BackgroundTransparency = 1 - solid
			end
		end
	end

	flush = math.max(flush - (0.35 + flush * 2.4) * dt, 0)
	for _, edge in ipairs(edges) do
		edge.Visible = flush > 0.01
		edge.BackgroundTransparency = 1 - flush * FLUSH
	end
end

function HurtController.Start()
	if #marks > 0 then
		return
	end
	local gui = Create.new("ScreenGui", {
		Name = "HurtHud", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = -1,
	}) :: ScreenGui

	local function edge(anchor: Vector2, position: UDim2, size: UDim2, rotation: number)
		table.insert(edges, Create.new("Frame", {
			AnchorPoint = anchor, Position = position, Size = size, BorderSizePixel = 0,
			BackgroundColor3 = COLOR, BackgroundTransparency = 1, Visible = false, Parent = gui,
		}, { Create.new("UIGradient", {
			Rotation = rotation, Transparency = NumberSequence.new(0, 1),
		}) }) :: Frame)
	end
	edge(Vector2.new(0, 0), UDim2.fromScale(0, 0), UDim2.fromScale(0.16, 1), 0)
	edge(Vector2.new(1, 0), UDim2.fromScale(1, 0), UDim2.fromScale(0.16, 1), 180)
	edge(Vector2.new(0, 0), UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.2), 90)
	edge(Vector2.new(0, 1), UDim2.fromScale(0, 1), UDim2.fromScale(1, 0.2), 270)

	for i = 1, MARKS do
		local pieces = {}
		for p = 1, PIECES do
			pieces[p] = Create.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(12, 8), BorderSizePixel = 0,
				BackgroundColor3 = COLOR, Visible = false, Parent = gui,
			}) :: Frame
		end
		marks[i] = { From = Vector3.zero, At = -100, Strength = 0, Pieces = pieces }
	end
	gui.Parent = player:WaitForChild("PlayerGui")

	;(Remotes.Get("CombatEvent") :: RemoteEvent).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and payload.Kind == "Hurt" and typeof(payload.From) == "Vector3" then
			hurt(payload.From, tonumber(payload.Share) or 0)
		end
	end)
	RunService.RenderStepped:Connect(step)
end

return HurtController
