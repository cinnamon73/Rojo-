--!strict
--[[
	HitController — the mark on the crosshair when you hit or kill something, its sound and
	the small jolt of a kill. Every number is in KillConfig.

	GunController says what happened once the server has confirmed it, so a mark is never
	shown for something that was not hurt.
]]

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local AssetConfig = require(Config.AssetConfig)
local KillConfig = require(Config.KillConfig)
local VFX = require(Modules.VFX)
local Create = require(Modules:WaitForChild("UI").Create)

local CameraController = require(script.Parent.CameraController)
local GunController = require(script.Parent.GunController)

local HitController = {}

-- Enough that a burst of kills does not cut off its own beginning.
local VOICES = 10

local arms: { Frame } = {}
local strokes: { UIStroke } = {}
local showing: KillConfig.Mark? = nil
local shownAt = 0

local voices: { Sound } = {} -- empty until the sounds can be played
local nextVoice = 1
local tickedAt, killedAt, streak = 0, 0, 0

--[[ Puts the mark in the middle of `cross`, which hides it when there is no crosshair. ]]
function HitController.Mount(cross: GuiObject)
	for i = 1, 4 do
		strokes[i] = Create.Stroke(Color3.new(0, 0, 0), 1, 1)
		arms[i] = Create.new("Frame", {
			Name = "Mark" .. i, AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, Rotation = 90 * i - 45,
			BackgroundTransparency = 1, ZIndex = 3, Parent = cross,
		}, { strokes[i] })
	end
end

local function play(what: string, faster: number)
	local entry = KillConfig.Sounds[what]
	if #voices == 0 then
		for _, one in ipairs(entry.Stand) do
			VFX.Sound(one[1], Workspace.CurrentCamera, { one[2] * faster, one[3] })
		end
		return
	end
	local voice = voices[nextVoice]
	nextVoice = nextVoice % #voices + 1
	local from = entry.Slot * KillConfig.Slot
	voice.PlaybackRegion = NumberRange.new(from, from + KillConfig.SoundLong)
	voice.PlaybackSpeed = faster * (0.97 + math.random() * 0.06)
	voice.Volume = entry.Volume
	voice:Play()
end

local function mark(what: string, now: number)
	local new = KillConfig.Marks[what]
	local old = showing
	if old and old.Rank > new.Rank and now - shownAt < old.Stay then
		return
	end
	showing, shownAt = new, now
	for i, arm in ipairs(arms) do
		arm.BackgroundColor3 = new.Color
		arm.Size = UDim2.fromOffset(new.Long, new.Thick)
	end
end

--[[ `what` is the best of it, from KillConfig.Marks, and `kills` how many died. ]]
function HitController.Show(what: string, kills: number)
	local now = os.clock()
	if kills == 0 then
		if now - GunController.LastShotAt() > KillConfig.Yours then
			return
		end
		mark(what, now)
		if now - tickedAt >= KillConfig.HitGap then
			tickedAt = now
			play(what, 1)
		end
		return
	end
	mark(what, now)
	CameraController.Punch(-KillConfig.Pull[what])
	CameraController.Shake(KillConfig.Shake[what])
	for i = 1, math.min(kills, KillConfig.Together) do
		streak = if now - killedAt < KillConfig.Streak.Seconds then math.min(streak + 1, KillConfig.Streak.Most) else 0
		killedAt = now
		local sound, faster = if i == 1 then what else "Kill", 1 + streak * KillConfig.Streak.Step
		if i == 1 then
			play(sound, faster)
		else
			task.delay((i - 1) * KillConfig.TogetherGap, play, sound, faster)
		end
	end
end

local function step()
	local look = showing
	if not look then
		return
	end
	local age = os.clock() - shownAt
	local gone = math.clamp((age - look.Stay) / look.Fade, 0, 1)
	local moved = 1 - (1 - math.min(age / KillConfig.Snap, 1)) ^ 3
	local out = look.From + (look.To - look.From) * moved + gone * 3
	for i, arm in ipairs(arms) do
		local angle = math.rad(90 * i - 45)
		arm.Position = UDim2.fromOffset(math.cos(angle) * out, math.sin(angle) * out)
		arm.BackgroundTransparency = gone
		strokes[i].Transparency = 0.45 + 0.55 * gone
	end
	if gone >= 1 then
		showing = nil
	end
end

--[[ Whether the mark is on the crosshair right now. ]]
function HitController.Showing(): boolean
	return showing ~= nil
end

local started = false

function HitController.Start()
	if started then
		return
	end
	started = true
	GunController.HitConfirmed:Connect(HitController.Show)
	RunService.RenderStepped:Connect(step)

	local id = AssetConfig.GetSound("Hits")
	if not id then
		return
	end
	local first = Instance.new("Sound")
	first.Name, first.SoundId, first.PlaybackRegionsEnabled = "Hit", id, true
	first.Parent = SoundService
	task.spawn(function()
		ContentProvider:PreloadAsync({ first }, function(_, status)
			if status ~= Enum.AssetFetchStatus.Success then
				warn(`[HitController] the hit sounds did not load ({status.Name}), so stock ones are played`)
				return
			end
			for i = 1, VOICES do
				local voice = first:Clone()
				voice.Parent = SoundService
				voices[i] = voice
			end
		end)
	end)
end

return HitController
