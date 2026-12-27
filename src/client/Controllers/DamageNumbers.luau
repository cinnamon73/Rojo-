--!strict
--[[
	DamageNumbers — the numbers that jump off an enemy when you hurt it.

	Eight guns land far too many hits to give each its own number, so quick hits
	on one enemy add up in a single number that jumps with every hit, then
	floats away. White is a normal hit, gold is a critical, red is the kill.

	Always whole numbers. The damage itself is not rounded, only what is shown.
	The labels are made once and reused.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Theme = require(ReplicatedStorage:WaitForChild("Modules").UI.Theme)

local DamageNumbers = {}

-- More than this at once and none of them can be read.
local MAX = 24
-- Hits closer together than JOIN share a number, for at most GROW seconds.
local JOIN = 0.3
local GROW = 1.1
-- How long a number stays after its last hit, then how long it takes to leave.
local HOLD = 0.35
local FADE = 0.3
-- Studs above the middle of the enemy.
local LIFT = 2.6

type Look = { Size: number, Top: Color3, Bottom: Color3, Stroke: Color3 }

local LOOKS: { [string]: Look } = {
	Normal = {
		Size = 25,
		Top = Color3.fromRGB(255, 255, 255),
		Bottom = Color3.fromRGB(205, 214, 235),
		Stroke = Color3.fromRGB(20, 22, 32),
	},
	Crit = {
		Size = 35,
		Top = Color3.fromRGB(255, 241, 150),
		Bottom = Color3.fromRGB(255, 156, 32),
		Stroke = Color3.fromRGB(66, 28, 6),
	},
	Kill = {
		Size = 33,
		Top = Color3.fromRGB(255, 160, 128),
		Bottom = Color3.fromRGB(240, 52, 52),
		Stroke = Color3.fromRGB(56, 8, 12),
	},
}

type Number = {
	Label: TextLabel, Stroke: UIStroke, Gradient: UIGradient, Scale: UIScale,
	Live: boolean, Id: number?, Amount: number, Look: string,
	Pos: Vector3, Side: number, Born: number, HitAt: number, Pop: number,
}

local pool: { Number } = {}
local growing: { [number]: Number } = {}
local side = 1

local function written(amount: number): string
	local whole = math.max(1, math.floor(amount + 0.5))
	if whole >= 1_000_000 then
		return string.format("%dM", whole // 1_000_000)
	elseif whole >= 10_000 then
		return string.format("%dK", whole // 1_000)
	end
	return tostring(whole)
end

local function wear(number: Number, name: string)
	number.Look = name
	local look = LOOKS[name]
	number.Label.TextSize = look.Size
	number.Label.ZIndex = if name == "Normal" then 1 else 2
	number.Stroke.Color = look.Stroke
	number.Gradient.Color = ColorSequence.new(look.Top, look.Bottom)
end

local function retire(number: Number)
	number.Live = false
	number.Label.Visible = false
	if number.Id and growing[number.Id] == number then
		growing[number.Id] = nil
	end
end

--[[ A free number, or the one that has been up longest. ]]
local function take(): Number
	local oldest = pool[1]
	for _, number in ipairs(pool) do
		if not number.Live then
			return number
		end
		if number.HitAt < oldest.HitAt then
			oldest = number
		end
	end
	retire(oldest)
	return oldest
end

--[[ Shows a hit. `id` is the enemy's number, so quick hits on it add up. ]]
function DamageNumbers.Show(id: number?, position: Vector3, amount: number, crit: boolean, killed: boolean)
	if #pool == 0 then
		return
	end
	local now = os.clock()
	local name = if killed then "Kill" elseif crit then "Crit" else "Normal"

	local number = if id then growing[id] else nil
	if number and now - number.HitAt < JOIN and now - number.Born < GROW then
		number.Amount += amount
		number.Pop = if crit or killed then 0.45 else 0.16
		-- One critical keeps the whole number gold.
		if killed or (crit and number.Look == "Normal") then
			wear(number, name)
		end
	else
		number = take()
		side = -side
		number.Live = true
		number.Id = id
		number.Amount = amount
		number.Born = now
		number.Side = side * (16 + math.random() * 22)
		number.Pop = if name == "Normal" then 0.35 else 0.7
		wear(number, name)
		if id then
			growing[id] = number
		end
	end
	number.Pos = position + Vector3.new(0, LIFT, 0)
	number.HitAt = now
	number.Label.Text = written(number.Amount)
	-- Enemy numbers are used again, so nothing may add to a dead one's.
	if killed and id then
		growing[id] = nil
	end
end

--[[ A word in place of a number, for a team combo. ]]
function DamageNumbers.Say(position: Vector3, word: string, color: Color3)
	if #pool == 0 then
		return
	end
	local now = os.clock()
	local number = take()
	number.Live, number.Id, number.Amount = true, nil, 0
	number.Born, number.HitAt = now, now + 0.35 -- stays up longer than a number
	number.Side, number.Pop = 0, 0.8
	wear(number, "Crit")
	number.Gradient.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	number.Pos = position + Vector3.new(0, LIFT + 2, 0)
	number.Label.Text = word
end

local function step()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local now = os.clock()
	for _, number in ipairs(pool) do
		if number.Live then
			local quiet = math.max(now - number.HitAt, 0)
			if quiet >= HOLD + FADE then
				retire(number)
				continue
			end
			local at = camera:WorldToViewportPoint(number.Pos)
			if at.Z <= 0 then
				number.Label.Visible = false
				continue
			end
			local gone = math.clamp((quiet - HOLD) / FADE, 0, 1)
			local out = 1 - (1 - math.min((now - number.Born) / 0.25, 1)) ^ 3
			local settle = 1 - math.min(quiet / 0.16, 1)
			local far = math.clamp(1.1 - at.Z / 260, 0.6, 1)

			number.Label.Position = UDim2.fromOffset(
				at.X + number.Side * out * far,
				at.Y - (10 * out + 34 * gone * gone) * far
			)
			number.Scale.Scale = far * (1 + number.Pop * settle * settle) * (1 - 0.25 * gone)
			number.Label.TextTransparency = gone
			number.Stroke.Transparency = gone
			number.Label.Visible = true
		end
	end
end

function DamageNumbers.Start()
	if #pool > 0 then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "DamageNumbers"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	-- Behind the rest of the HUD.
	gui.DisplayOrder = -1
	gui.Parent = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")

	for i = 1, MAX do
		local label = Instance.new("TextLabel")
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Size = UDim2.fromOffset(160, 50)
		label.BackgroundTransparency = 1
		label.Font = Theme.Font.Display
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Visible = false
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2.5
		stroke.LineJoinMode = Enum.LineJoinMode.Round
		stroke.Parent = label
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = 90
		gradient.Parent = label
		local scale = Instance.new("UIScale")
		scale.Parent = label
		label.Parent = gui
		pool[i] = {
			Label = label, Stroke = stroke, Gradient = gradient, Scale = scale,
			Live = false, Id = nil, Amount = 0, Look = "Normal",
			Pos = Vector3.zero, Side = 0, Born = 0, HitAt = 0, Pop = 0,
		}
	end
	-- After the camera has moved, or the numbers would trail behind it.
	RunService:BindToRenderStep("RNGA_DamageNumbers", Enum.RenderPriority.Last.Value, step)
end

return DamageNumbers
