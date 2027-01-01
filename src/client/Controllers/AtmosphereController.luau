--!strict
--[[
	AtmosphereController — drives fog and air from the player's position.

	Lighting is not in the Rojo tree, so this is the only way to own atmosphere
	in version control rather than in the place file. It runs entirely on the
	client: fog is presentation, nothing here is authoritative, and a player
	with it broken sees ugly weather rather than a broken game.

	Idempotent by construction, per the repo's bootstrap rule. It reuses an
	existing Atmosphere instance if one is already in Lighting rather than
	stacking a second one — two Atmosphere objects do not blend, they fight,
	and the result is a flicker that is very hard to trace back to here.

	Position is read from the character, so before one spawns the profile sits
	wherever the last update left it. That is intentional: snapping to Village
	on every respawn would flash the screen each time you die in the wilds.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local Logger = require(Modules.Logger)
local AtmosphereConfig = require(Config.AtmosphereConfig)

local log = Logger.new("AtmosphereController")
local player = Players.LocalPlayer

local AtmosphereController = {}

local ATMOSPHERE_NAME = "RNGA_Atmosphere"

local client: any = nil
local atmosphere: Atmosphere? = nil
local started = false
local clear = false -- seen from high up

-- Current on-screen values, eased toward the target each step.
local current: { [string]: any } = {}

--========================================================================
-- Helpers
--========================================================================

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

--[[
	Reuses an Atmosphere already in Lighting whatever its name, so a hand-placed
	one from Studio is adopted instead of duplicated.
]]
local function ensureAtmosphere(): Atmosphere
	local existing = Lighting:FindFirstChildOfClass("Atmosphere")
	if existing then
		existing.Name = ATMOSPHERE_NAME
		return existing
	end

	local created = Instance.new("Atmosphere")
	created.Name = ATMOSPHERE_NAME
	created.Parent = Lighting
	return created
end

local function reducedEffects(): boolean
	local profile = client and client.Profile
	return profile ~= nil
		and profile.Settings ~= nil
		and profile.Settings.ReducedEffects == true
end

--[[ The blended target for a given depth into the zone. ]]
local function targetFor(z: number): { [string]: any }
	if z > AtmosphereConfig.IslandZ then
		return AtmosphereConfig.Profiles.Island
	end
	local village = AtmosphereConfig.Profiles.Village
	local wilds = AtmosphereConfig.Profiles.Wilds
	local t = AtmosphereConfig.GetBlend(z)

	local densityScale = if clear then AtmosphereConfig.HighScale elseif reducedEffects() then AtmosphereConfig.ReducedEffectsScale else 1

	return {
		FogColor = village.FogColor:Lerp(wilds.FogColor, t),
		FogStart = lerp(village.FogStart, wilds.FogStart, t),
		FogEnd = lerp(village.FogEnd, wilds.FogEnd, t),
		Density = lerp(village.Density, wilds.Density, t) * densityScale,
		Offset = lerp(village.Offset, wilds.Offset, t),
		Color = village.Color:Lerp(wilds.Color, t),
		Decay = village.Decay:Lerp(wilds.Decay, t),
		Glare = lerp(village.Glare, wilds.Glare, t),
		Haze = lerp(village.Haze, wilds.Haze, t) * densityScale,
		OutdoorAmbient = village.OutdoorAmbient:Lerp(wilds.OutdoorAmbient, t),
	}
end

-- How the place itself is lit, to go back to.
local usual: { ClockTime: number, Brightness: number, Stars: number, Ambient: Color3, Exposure: number }? = nil
local onIsland = false

--[[ The time of day changes in one go, behind the travel screen. ]]
local function applySky(z: number): boolean
	local now = z > AtmosphereConfig.IslandZ
	if now == onIsland then
		return false
	end
	onIsland = now
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if not usual then
		usual = {
			ClockTime = Lighting.ClockTime, Brightness = Lighting.Brightness, Stars = if sky then sky.StarCount else 0,
			Ambient = Lighting.Ambient, Exposure = Lighting.ExposureCompensation,
		}
	end
	local look = if now then AtmosphereConfig.Profiles.Island.Sky else usual
	if look then
		Lighting.ClockTime = look.ClockTime
		Lighting.Brightness = look.Brightness
		Lighting.Ambient = look.Ambient
		Lighting.ExposureCompensation = look.Exposure
		if sky then
			sky.StarCount = look.Stars
		end
	end
	return true
end

--[[ One emitter for each colour, in a box that is moved along with the camera. ]]
local function startMotes()
	local motes = AtmosphereConfig.Motes
	local box = Instance.new("Part")
	box.Name = "Motes"
	box.Size = motes.Box
	box.Transparency = 1
	box.Anchored = true
	box.CanCollide = false
	box.CanTouch = false
	box.CanQuery = false
	box.CastShadow = false
	for _, color in motes.Colors do
		local emitter = Instance.new("ParticleEmitter")
		emitter.Color = ColorSequence.new(color)
		emitter.Size = NumberSequence.new(motes.Size)
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.15),
			NumberSequenceKeypoint.new(0.7, 0.3), NumberSequenceKeypoint.new(1, 1),
		})
		emitter.LightEmission = motes.Glow
		emitter.LightInfluence = 0
		emitter.Lifetime = motes.Life
		emitter.Speed = NumberRange.new(0.4, 1.6)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Acceleration = Vector3.new(0.12, 0.16, 0)
		emitter.Shape = Enum.ParticleEmitterShape.Box
		emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		emitter.Rate = motes.Rate / #motes.Colors
		emitter.Parent = box
	end
	box.Parent = Workspace
	task.spawn(function()
		while true do
			local camera = Workspace.CurrentCamera
			if camera then
				box.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, motes.Box.Y * 0.2, 0))
			end
			for _, emitter in box:GetChildren() do
				(emitter :: ParticleEmitter).Enabled = not reducedEffects()
			end
			task.wait(0.25)
		end
	end)
end

local function applyImmediate(values: { [string]: any })
	current = values

	Lighting.FogColor = values.FogColor
	Lighting.FogStart = values.FogStart
	Lighting.FogEnd = values.FogEnd
	Lighting.OutdoorAmbient = values.OutdoorAmbient

	local air = atmosphere
	if air then
		air.Density = values.Density
		air.Offset = values.Offset
		air.Color = values.Color
		air.Decay = values.Decay
		air.Glare = values.Glare
		air.Haze = values.Haze
	end
end

--[[ Eases current toward target. `alpha` is this step's share of the ease. ]]
local function applyEased(target: { [string]: any }, alpha: number)
	if not next(current) then
		applyImmediate(target)
		return
	end

	applyImmediate({
		FogColor = current.FogColor:Lerp(target.FogColor, alpha),
		FogStart = lerp(current.FogStart, target.FogStart, alpha),
		FogEnd = lerp(current.FogEnd, target.FogEnd, alpha),
		Density = lerp(current.Density, target.Density, alpha),
		Offset = lerp(current.Offset, target.Offset, alpha),
		Color = current.Color:Lerp(target.Color, alpha),
		Decay = current.Decay:Lerp(target.Decay, alpha),
		Glare = lerp(current.Glare, target.Glare, alpha),
		Haze = lerp(current.Haze, target.Haze, alpha),
		OutdoorAmbient = current.OutdoorAmbient:Lerp(target.OutdoorAmbient, alpha),
	})
end

--========================================================================
-- Public
--========================================================================

--[[ Forces the profile for a position immediately, skipping the ease. ]]
function AtmosphereController.SnapTo(z: number)
	atmosphere = ensureAtmosphere()
	applySky(z)
	applyImmediate(targetFor(z))
end

--[[ Thins the air at once, to see the whole map from the sky. Given false, it thickens again. ]]
function AtmosphereController.Clear(on: boolean)
	clear = on
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if on and root then
		applyImmediate(targetFor(root.Position.Z))
	end
end

function AtmosphereController.Start(clientState: any)
	if started then
		return
	end
	started = true

	client = clientState
	atmosphere = ensureAtmosphere()

	-- Start from wherever the character already is, so joining inside the
	-- wilds does not begin with a village sky that fades in.
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	AtmosphereController.SnapTo(if root then (root :: BasePart).Position.Z else 200)

	startMotes()

	task.spawn(function()
		while true do
			task.wait(AtmosphereConfig.UpdateInterval)

			local ok, err = pcall(function()
				local char = player.Character
				local hrp = char and char:FindFirstChild("HumanoidRootPart")
				if not hrp then
					return
				end

				local depth = (hrp :: BasePart).Position.Z
				local target = targetFor(depth)
				if applySky(depth) then
					applyImmediate(target)
					return
				end

				-- Share of the remaining distance to cover this tick. Framed
				-- as a fraction of EaseSeconds so the ease feels the same
				-- regardless of UpdateInterval.
				local alpha = math.clamp(
					AtmosphereConfig.UpdateInterval / math.max(AtmosphereConfig.EaseSeconds, 0.01),
					0,
					1
				)

				applyEased(target, alpha)
			end)

			if not ok then
				log:Warn("update failed: %s", tostring(err))
			end
		end
	end)

	log:Info("ready (fog driven by position, boundary z=%d)", AtmosphereConfig.BoundaryZ)
end

return AtmosphereController
