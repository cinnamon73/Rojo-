--!strict
--[[
	Quality — eases off what is drawn when this device cannot keep up, and puts it back
	when it can.

	Only looks are touched, and only on this screen: shadows under enemies further off, how
	often distant ones are posed, bits that fly off things, and bodies on the ground. How
	many enemies there are, and what anything does, is the same for everyone.

	Read `Quality.Now` each time. It changes.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Quality = {}

export type Level = {
	Shadows: number, -- studs within which enemies cast one
	Far: number, -- enemies are posed as if this many times as far off
	Bits: number, -- the share of shards and sparks
	Corpses: number, -- bodies lying about at once
}

Quality.Levels = {
	{ Shadows = 120, Far = 1, Bits = 1, Corpses = 24 },
	{ Shadows = 70, Far = 1.25, Bits = 0.7, Corpses = 16 },
	{ Shadows = 35, Far = 1.6, Bits = 0.45, Corpses = 10 },
	{ Shadows = 0, Far = 2.2, Bits = 0.25, Corpses = 6 },
} :: { Level }
Quality.Now = Quality.Levels[1] :: Level

local SLOW, FAST = 45, 56 -- frames a second
local EASE, RESTORE = 3, 15 -- seconds of it in a row before anything changes
local SETTLE = 3 -- seconds after a change that do not count
local LONGEST = 240

local level = 1
local slow, fast, settle = 0, 0, 0
local patience = RESTORE -- longer each time that putting it back turned out too much
local restoredAt = -1000

local function change(to: number)
	level = to
	Quality.Now = Quality.Levels[to]
	slow, fast, settle = 0, 0, SETTLE
	Players.LocalPlayer:SetAttribute("Quality", to) -- to see while testing
end

--[[ One second has gone by: how many frames, and the longest of them in seconds. ]]
function Quality.Second(frames: number, longest: number)
	if settle > 0 then
		settle -= 1
		return
	end
	-- A device held at 30 on purpose is as smooth as it is going to be: every frame the same.
	local held = frames >= 29 and frames <= 31 and longest < 0.042
	if frames < SLOW and not held then
		slow, fast = slow + 1, 0
	elseif frames > FAST or held then
		slow, fast = 0, fast + 1
	else
		slow, fast = 0, 0
	end
	if slow >= EASE and level < #Quality.Levels then
		if os.clock() - restoredAt < 30 then
			patience = math.min(patience * 2, LONGEST)
		end
		change(level + 1)
	elseif fast >= patience and level > 1 then
		restoredAt = os.clock()
		change(level - 1)
	end
end

local started = false

function Quality.Start()
	if started then
		return
	end
	started = true
	local away = false -- a window nobody is looking at is slowed down by the system
	UserInputService.WindowFocusReleased:Connect(function()
		away = true
	end)
	UserInputService.WindowFocused:Connect(function()
		away = false
	end)
	local frames, passed, longest = 0, 0, 0
	RunService.RenderStepped:Connect(function(dt)
		frames, passed, longest = frames + 1, passed + dt, math.max(longest, dt)
		if passed >= 1 then
			-- One long stop is something loading, not a slow device.
			if not away and longest < 0.5 then
				Quality.Second(frames / passed, longest)
			end
			frames, passed, longest = 0, 0, 0
		end
	end)
end

return Quality
