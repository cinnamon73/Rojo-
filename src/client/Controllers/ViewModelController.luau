--!strict
--[[
	ViewModelController — everything you are carrying, as you see it.

	Up to eight guns along the bottom, spells over open hands at the sides, arms
	hanging from the top. All local copies fixed to the camera, not the Tool in
	the character's hand: other players see that one, and it is hidden here.
	Everything is posed from scratch each frame, so no motion can build up.

	It draws and nothing else. GunController says which guns, when each fired and
	how far each reload has got; PowerController does the same for powers;
	MovementController says where the hook is. How a gun moves is in GunMoves.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")
local GunInfo = Modules:WaitForChild("GunInfo")
local GunConfig = require(Config.GunConfig)
local GunMeshes = require(Modules.GunMeshes)
local GunMoves = require(Modules.GunMoves)
local PowerConfig = require(Config.PowerConfig)
local CharmConfig = require(Config.CharmConfig)
local RelicConfig = require(Config.RelicConfig)
local UpgradeConfig = require(Config.UpgradeConfig)

local player = Players.LocalPlayer

local DownController = require(script.Parent.DownController)

local ViewModelController = {}

-- Where each gun's grip sits: right, up, back from the eye. Filled in this
-- order, so the two sides stay even. The first two are in your hands.
type Mount = { At: Vector3, Side: number, Hand: string?, Lean: number }
local MOUNTS: { Mount } = {
	{ At = Vector3.new(0.34, -0.44, -0.80), Side = 1, Hand = "HandRight", Lean = 0 },
	{ At = Vector3.new(-0.34, -0.44, -0.80), Side = -1, Hand = "HandLeft", Lean = 0 },
	{ At = Vector3.new(0.66, -0.50, -0.86), Side = 1, Hand = nil, Lean = 8 },
	{ At = Vector3.new(-0.66, -0.50, -0.86), Side = -1, Hand = nil, Lean = 8 },
	{ At = Vector3.new(0.98, -0.44, -0.94), Side = 1, Hand = nil, Lean = 16 },
	{ At = Vector3.new(-0.98, -0.44, -0.94), Side = -1, Hand = nil, Lean = 16 },
	{ At = Vector3.new(1.30, -0.30, -1.04), Side = 1, Hand = nil, Lean = 24 },
	{ At = Vector3.new(-1.30, -0.30, -1.04), Side = -1, Hand = nil, Lean = 24 },
}
-- Each gun past the second makes all of them this much smaller, to leave room.
local CROWDING = 0.055
-- Long guns are drawn smaller, or two of them hide the whole road.
local SCALE: { [string]: number } = {
	Pistol = 0.42, Revolver = 0.40, SMG = 0.34, Shotgun = 0.32, Rifle = 0.31, Marksman = 0.29, Launcher = 0.25,
	Embers = 0.38, Winter = 0.36, Storms = 0.35, Seekers = 0.42,
}

-- Powers: where the hand or arm is, and how it is turned.
type Perch = { At: Vector3, Turn: CFrame, Scale: number, Float: Vector3 }
local PERCHES: { [string]: Perch } = {
	PalmLeft = { At = Vector3.new(-1.22, 0.13, -1.16), Turn = CFrame.Angles(math.rad(12), math.rad(-38), math.rad(-8)), Scale = 0.32, Float = Vector3.new(0, 0.62, -0.16) },
	PalmRight = { At = Vector3.new(1.22, 0.13, -1.16), Turn = CFrame.Angles(math.rad(12), math.rad(38), math.rad(8)), Scale = 0.32, Float = Vector3.new(0, 0.74, -0.16) },
	Mortar = { At = Vector3.new(-0.62, 0.60, -1.25), Turn = CFrame.Angles(math.rad(-4), math.rad(-16), math.rad(-9)), Scale = 0.27, Float = Vector3.zero },
	Saw = { At = Vector3.new(0.62, 0.60, -1.25), Turn = CFrame.Angles(math.rad(-4), math.rad(16), math.rad(9)), Scale = 0.27, Float = Vector3.zero },
}

local HOOK_PLACE = Vector3.new(-0.30, -0.24, -0.98)
local HOOK_SCALE = 0.40
local EVOLVED_SCALE = 1.1
local DRAW_SECONDS = 0.34
local FLASH_SECONDS = 0.045
local FAR = CFrame.new(0, -5000, 0)
-- The framing above is for this shape of screen; others are spread to match.
local ASPECT = 16 / 9
local BASE_TAN = math.tan(math.rad(80) / 2)

type Piece = { Part: BasePart, Offset: CFrame, Group: string?, Full: Vector3 }
type Charm = { Chain: { Piece }, Body: { Piece }, Spot: CharmConfig.Spot, Size: number, Phase: number }
type Gun = {
	Charms: { Charm }, Hung: string, -- what Charms was built from
	Id: string, Element: string?, Mount: Mount, Scale: number, Real: boolean, Pieces: { Piece },
	Pivots: { [string]: Vector3 }, Muzzle: Vector3, Flash: BasePart,
	DrawnAt: number, FiredAt: number, FireLength: number, Reload: number?,
	Base: CFrame, Label: Vector3,
}
type Power = {
	Id: string, Color: Color3, Perch: Perch, Real: boolean, Pieces: { Piece }, Item: { Piece },
	Pivots: { [string]: Vector3 }, Tip: Vector3, CastAt: number, Cooldown: number, AddedAt: number,
	Spin: number, Base: CFrame, Grown: number, Label: Vector3,
}

local model: Model -- holds all of it
local guns: { Gun } = {}
local powers: { Power } = {}
type Wanted = { Id: string, Element: string? }
local wanted: { Wanted } = {}
local wantedPowers: { string } = {}

local hookHand: { Piece } = {}
local hookAt: Vector3? = nil
local hookOut = 0
local ropeEnd: Attachment? = nil
local light: PointLight? = nil
local lightUntil = 0

local bob, bobSize = 0, 0
local swayX, swayY = 0, 0
local lean = 0
local lastLook: Vector3? = nil
local clock = 0

local function ease(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

--========================================================================
-- Building
--========================================================================

local function prepare(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = model
end

--[[ Copies a mesh. Offsets are from its own origin, at the drawn size. ]]
local function pieces(name: string, scale: number, group: string?, tint: Color3?): { Piece }
	local list = {}
	for _, part in ipairs(GunMeshes.Copy(name, scale, CFrame.identity, tint)) do
		prepare(part)
		local moving = GunMeshes.Split(part.Name)
		table.insert(list, { Part = part, Offset = part.CFrame, Group = group or moving, Full = part.Size })
	end
	return list
end

local function bar(size: Vector3, offset: CFrame): Piece
	local part = Instance.new("Part")
	part.Name = "StandIn"
	part.Size = size
	part.Color = Color3.fromRGB(58, 62, 72)
	part.Material = Enum.Material.Metal
	prepare(part)
	return { Part = part, Offset = offset, Group = nil, Full = size }
end

local function clear(list: { Piece })
	for _, piece in ipairs(list) do
		piece.Part:Destroy()
	end
	table.clear(list)
end

local function infoOf(name: string): any
	local module = GunInfo:FindFirstChild(name)
	return if module then require(module) :: any else {}
end

local function buildGun(want: Wanted, slot: number, crowd: number, drawnAt: number): Gun
	local id = want.Id
	local color = GunConfig.ColorOf(id, want.Element)
	local body = GunConfig.BodyOf(id)
	local info = infoOf(body)
	local mount = MOUNTS[slot]
	local scale = SCALE[body] * crowd * (if body ~= id then EVOLVED_SCALE else 1)
	local hand = mount.Hand
	local real = GunMeshes.Has(id) and (hand == nil or GunMeshes.Has(hand))

	local list = pieces(id, scale, nil, color)
	if #list == 0 then
		-- Until the mesh arrives, or if ServerStorage.GunBodies is missing.
		table.insert(list, bar(
			Vector3.new(0.24, 0.32, -info.Muzzle.Z) * scale,
			CFrame.new(Vector3.new(0, info.Muzzle.Y, info.Muzzle.Z / 2) * scale)
		))
	end
	if hand then
		for _, piece in ipairs(pieces(hand, scale, "Hand")) do
			table.insert(list, piece)
		end
	end

	local flash = Instance.new("Part")
	flash.Name = "Flash"
	flash.Shape = Enum.PartType.Ball
	flash.Material = Enum.Material.Neon
	flash.Color = color
	flash.Size = Vector3.one * (if (GunConfig.Get(id) :: GunConfig.Gun).Kick > 2 then 0.34 else 0.19)
	prepare(flash)
	flash.CFrame = FAR

	return {
		Id = id, Element = want.Element, Charms = {}, Hung = "",
		Mount = mount, Scale = scale, Real = real, Pieces = list,
		Pivots = info.Pivots or {}, Muzzle = info.Muzzle * scale, Flash = flash,
		DrawnAt = drawnAt, FiredAt = -100, FireLength = 0.1, Reload = nil,
		Base = FAR, Label = Vector3.zero,
	}
end

local racks: { [number]: { any } } = {}

local function dropCharms(gun: Gun)
	for _, charm in ipairs(gun.Charms) do
		clear(charm.Chain)
		clear(charm.Body)
	end
	table.clear(gun.Charms)
end

--[[ A few sparks for an upgrade that has gone as far as it goes. ]]
local function sparkle(part: BasePart, color: Color3)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4))
	sparks.Size = NumberSequence.new(0.035, 0)
	sparks.Lifetime = NumberRange.new(0.4, 0.8)
	sparks.Speed = NumberRange.new(0.1, 0.25)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 7
	sparks.LightEmission = 1
	sparks.LockedToPart = true
	sparks.Parent = part
end

--[[ Hangs what the rack says on a gun, if that is not what is there already. ]]
local function meshOf(charm: any): string
	local relic = charm.Relic and RelicConfig.Get(charm.Id)
	return if relic then relic.Mesh else CharmConfig.MeshOf(charm.Id)
end

local function hangCharms(gun: Gun, slot: number)
	local rack = racks[slot] or {}
	local signs = {}
	for _, charm in ipairs(rack) do
		local ready = GunMeshes.Has(meshOf(charm)) and GunMeshes.Has(CharmConfig.Chain)
		table.insert(signs, string.format("%s %d %d %s", charm.Id, charm.Stacks, charm.Spot, tostring(ready)))
	end
	local signature = table.concat(signs, ",")
	if signature == gun.Hung then
		return
	end
	gun.Hung = signature
	dropCharms(gun)
	local spots = CharmConfig.Spots[GunConfig.BodyOf(gun.Id)]
	for _, charm in ipairs(rack) do
		local upgrade: any = if charm.Relic then RelicConfig.Get(charm.Id) else UpgradeConfig.Get(charm.Id)
		local spot = spots and spots[charm.Spot]
		if upgrade and spot then
			local size = if charm.Relic then CharmConfig.RelicSize else CharmConfig.SizeAt(charm.Stacks, upgrade.Max)
			local body = pieces(meshOf(charm), size * gun.Scale)
			if #body > 0 then
				if charm.Relic or charm.Stacks >= upgrade.Max then
					sparkle(body[1].Part, upgrade.Color)
				end
				table.insert(gun.Charms, {
					Body = body, Spot = spot, Size = size, Phase = charm.Spot * 1.7 + slot,
					Chain = if spot.Kind == "Top" then {} else pieces(CharmConfig.Chain, CharmConfig.ChainSize * gun.Scale),
				})
			end
		end
	end
end

local function dropGun(gun: Gun)
	dropCharms(gun)
	clear(gun.Pieces)
	gun.Flash:Destroy()
end

local function buildPower(id: string, addedAt: number): Power
	local config = PowerConfig.Get(id) :: PowerConfig.Power
	local perch = PERCHES[config.Holder]
	local info = infoOf(config.Holder)
	local real = GunMeshes.Has(config.Holder) and (config.Item == nil or GunMeshes.Has(config.Item :: string))
	local list = pieces(config.Holder, perch.Scale)
	local item: { Piece } = {}
	local pivots = info.Pivots or {}
	if config.Item then
		item = pieces(config.Item :: string, perch.Scale * 0.9)
		pivots = infoOf(config.Item :: string).Pivots or {}
	end
	if #list == 0 then
		local block = bar(Vector3.one * 0.18, CFrame.identity)
		block.Part.Color = config.Color
		table.insert(list, block)
	end
	return {
		Id = id, Color = config.Color, Perch = perch, Real = real, Pieces = list, Item = item, Pivots = pivots,
		Tip = (if config.Item then perch.Float else info.Muzzle or Vector3.zero) * perch.Scale,
		CastAt = -100, Cooldown = 1, AddedAt = addedAt, Spin = 0, Base = FAR, Grown = -1, Label = Vector3.zero,
	}
end

local function dropPower(power: Power)
	clear(power.Pieces)
	clear(power.Item)
end

local crowdNow = 1

--[[ Makes what is on screen match what is wanted, rebuilding only what differs. ]]
local function refresh()
	local crowd = 1 - CROWDING * math.max(#wanted - 2, 0)
	local resized = crowd ~= crowdNow
	crowdNow = crowd
	for slot = math.max(#guns, #wanted), 1, -1 do
		local gun, want = guns[slot], wanted[slot]
		local same = gun and want and gun.Id == want.Id and gun.Element == want.Element
		if gun and (resized or not same or (not gun.Real and GunMeshes.Has(gun.Id))) then
			dropGun(gun)
			if want then
				guns[slot] = buildGun(want, slot, crowd, if same then gun.DrawnAt else clock)
			else
				table.remove(guns, slot)
			end
		end
	end
	for slot = #guns + 1, #wanted do
		guns[slot] = buildGun(wanted[slot], slot, crowd, clock)
	end
	for slot, gun in ipairs(guns) do
		hangCharms(gun, slot)
	end

	for i = #powers, 1, -1 do
		local power = powers[i]
		if not table.find(wantedPowers, power.Id) then
			dropPower(power)
			table.remove(powers, i)
		elseif not power.Real and GunMeshes.Has((PowerConfig.Get(power.Id) :: PowerConfig.Power).Holder) then
			dropPower(power)
			powers[i] = buildPower(power.Id, power.AddedAt)
		end
	end
	for _, id in ipairs(wantedPowers) do
		local have = false
		for _, power in ipairs(powers) do
			have = have or power.Id == id
		end
		if not have then
			table.insert(powers, buildPower(id, clock))
		end
	end

	if #hookHand == 0 and GunMeshes.Has("HandLeft") then
		hookHand = pieces("HandLeft", HOOK_SCALE)
	end
end

local function powerCalled(id: string): Power?
	for _, power in ipairs(powers) do
		if power.Id == id then
			return power
		end
	end
	return nil
end

--========================================================================
-- What the other controllers call
--========================================================================

--[[ The guns to show, by slot. The same one may appear more than once. ]]
function ViewModelController.SetGuns(list: { Wanted })
	wanted = list
	refresh()
end

--[[ The charms on each gun, by slot. See CharmRack. ]]
function ViewModelController.SetCharms(list: { [number]: { any } })
	racks = list
	for slot, gun in ipairs(guns) do
		hangCharms(gun, slot)
	end
end

function ViewModelController.SetPowers(ids: { string })
	wantedPowers = ids
	refresh()
end

--[[ 0 to 1 through a reload, or nil. ]]
function ViewModelController.SetReload(slot: number, progress: number?)
	local gun = guns[slot]
	if gun then
		gun.Reload = progress
	end
end

--[[ One shot from a gun that can fire again after `interval` seconds. ]]
function ViewModelController.Fire(slot: number, interval: number)
	local gun = guns[slot]
	if gun then
		gun.FiredAt = clock
		-- Always finished before the next shot, or it would start with a jump.
		gun.FireLength = math.min(GunMoves.Get(gun.Id).FireLength, interval * 0.95)
		gun.Flash.CFrame = CFrame.new(gun.Base:PointToWorldSpace(gun.Muzzle))
		if light then
			(light.Parent :: BasePart).CFrame = gun.Flash.CFrame
			light.Color = gun.Flash.Color
			light.Enabled = true
			lightUntil = clock + FLASH_SECONDS
		end
	end
end

--[[ A power has gone off and is empty for `cooldown` seconds. ]]
function ViewModelController.Cast(id: string, cooldown: number)
	local power = powerCalled(id)
	if power then
		power.CastAt = clock
		power.Cooldown = math.max(cooldown, 0.1)
	end
end

--[[ How charged a power is, 0 to 1. ]]
function ViewModelController.Charge(id: string): number
	local power = powerCalled(id)
	return if power then math.clamp((clock - power.CastAt) / power.Cooldown, 0, 1) else 0
end

--[[ Where a power leaves from, in the world. ]]
function ViewModelController.PowerTip(id: string): Vector3?
	local power = powerCalled(id)
	return if power then power.Base:PointToWorldSpace(power.Tip) else nil
end

--[[ The end of a gun's barrel, in the world. ]]
function ViewModelController.Muzzle(slot: number): Vector3?
	local gun = guns[slot]
	return if gun then gun.Base:PointToWorldSpace(gun.Muzzle) else nil
end

local function onScreen(at: Vector3): Vector2?
	local camera = Workspace.CurrentCamera
	if not camera or at.Z > -0.05 then
		return nil
	end
	local size = camera.ViewportSize
	local tall = math.tan(math.rad(camera.FieldOfView) / 2) * -at.Z
	return Vector2.new(0.5 + at.X / (tall * size.X / math.max(size.Y, 1)) / 2, 0.5 - at.Y / tall / 2)
end

--[[ Where to write a gun's ammo, as a share of the screen. ]]
function ViewModelController.GunLabel(slot: number): Vector2?
	local gun = guns[slot]
	return if gun then onScreen(gun.Label) else nil
end

function ViewModelController.PowerLabel(id: string): Vector2?
	local power = powerCalled(id)
	return if power then onScreen(power.Label) else nil
end

--[[ Where the hook has caught, or nil when it lets go. ]]
function ViewModelController.SetHook(position: Vector3?)
	hookAt = position
end

--[[ Where our own rope starts. ]]
function ViewModelController.RopeEnd(): Attachment?
	return ropeEnd
end

--========================================================================
-- Every frame
--========================================================================

-- Moved in one call at the end of the frame, which is far cheaper than one by one.
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}

local function put(part: BasePart, at: CFrame)
	table.insert(moveParts, part)
	table.insert(moveFrames, at)
end

local function turnAbout(pivot: Vector3, offset: CFrame): CFrame
	return CFrame.new(pivot) * offset * CFrame.new(-pivot)
end

--[[
	Charms hang from the gun but stay half upright when it tips, and swing: a jolt
	with every shot, and a sway with your steps and turns.
]]
local function poseCharms(gun: Gun, eye: CFrame, alive: boolean)
	local since = clock - gun.FiredAt
	local jolt = if since < 1.2 then 0.4 * math.exp(-5 * since) * math.sin(15 * since) else 0
	local turn = gun.Base.Rotation:Lerp(eye.Rotation, 0.5)
	for _, charm in ipairs(gun.Charms) do
		local spot, scale = charm.Spot, gun.Scale
		local side = if spot.Kind == "Top" then 0 elseif spot.Kind == "In" then -gun.Mount.Side else gun.Mount.Side
		local hook = gun.Base:PointToWorldSpace(Vector3.new(spot.At.X * side, spot.At.Y, spot.At.Z) * scale)
		local hanging: CFrame
		if side == 0 then
			hanging = CFrame.new(hook) * gun.Base.Rotation * CFrame.Angles(jolt * 0.3, 0, 0)
				* CFrame.new(0, 0.44 * charm.Size * scale, 0)
		else
			local swing = CFrame.new(hook) * turn * CFrame.Angles(
				jolt + math.sin(clock * 1.9 + charm.Phase) * 0.05 + lean * 0.35,
				0,
				-swayX * 3 + math.sin(bob + charm.Phase) * 0.16 * bobSize
			)
			hanging = swing * CFrame.new(0, -(CharmConfig.Drop + 0.5 * charm.Size) * scale, 0)
				* CFrame.Angles(0, -0.3 * side, 0)
			-- Its peg points back into the gun, whichever side that is.
			local chain = swing * CFrame.Angles(0, if side > 0 then 0 else math.pi, 0)
				* CFrame.new(0, -0.44 * CharmConfig.ChainSize * scale, 0)
			for _, piece in ipairs(charm.Chain) do
				put(piece.Part, if alive then chain * piece.Offset else FAR)
			end
		end
		for _, piece in ipairs(charm.Body) do
			put(piece.Part, if alive then hanging * piece.Offset else FAR)
		end
	end
end

local function poseGun(gun: Gun, eye: CFrame, drift: Vector3, spread: number, hooked: boolean, alive: boolean)
	local moves = GunMoves.Get(gun.Id)
	local mount = gun.Mount
	local side = mount.Side

	local tracks, t = nil, 0
	if gun.Reload then
		tracks, t = moves.Reload, gun.Reload :: number
	elseif clock - gun.FiredAt < gun.FireLength then
		tracks, t = moves.Fire, (clock - gun.FiredAt) / gun.FireLength
	end

	-- Coming up into view: each gun has its own way of being drawn.
	local low = 1 - ease((clock - gun.DrawnAt) / DRAW_SECONDS)
	local drawn = if low > 0 then GunMoves.Part(moves.Draw, low, gun.Scale * 1.6, side) else CFrame.identity
	-- The left hand is busy with the rope.
	local away = if hooked and side < 0 and mount.Hand then hookOut else 0

	local breathe = math.sin(clock * 1.6 + mount.At.X * 5) * 0.004
	local at = CFrame.new(mount.At.X * spread + drift.X, mount.At.Y + drift.Y + breathe - 0.5 * away, mount.At.Z + 0.1 * away)
		* CFrame.Angles(math.rad(1), math.rad(2 * side), math.rad(-mount.Lean * side))
		* CFrame.Angles(0, -swayX * 1.2, -swayX * 1.5)
		* drawn
	local whole = if tracks and tracks.Gun then GunMoves.At(tracks.Gun, t, gun.Scale, side) else CFrame.identity
	gun.Base = eye * at * whole
	-- Steady: written on the mount, not on the kicking gun.
	gun.Label = Vector3.new(mount.At.X * spread, mount.At.Y, mount.At.Z)

	local groups: { [string]: CFrame } = {}
	local function groupFrame(name: string): CFrame
		local known = groups[name]
		if known then
			return known
		end
		local frame = CFrame.identity
		local track = tracks and tracks[name]
		local pivot = gun.Pivots[name]
		if track and pivot then
			-- Parts are built one way round, so they never mirror.
			frame = turnAbout(pivot * gun.Scale, GunMoves.At(track, t, gun.Scale, 1))
		end
		local parent = GunMoves.Parent[name]
		if parent then
			frame = groupFrame(parent) * frame
		end
		groups[name] = frame
		return frame
	end

	for _, piece in ipairs(gun.Pieces) do
		if not alive then
			put(piece.Part, FAR)
		elseif piece.Group then
			put(piece.Part, gun.Base * groupFrame(piece.Group :: string) * piece.Offset)
		else
			put(piece.Part, gun.Base * piece.Offset)
		end
	end
	poseCharms(gun, eye, alive)
	if clock - gun.FiredAt < FLASH_SECONDS and alive then
		put(gun.Flash, CFrame.new(gun.Base:PointToWorldSpace(gun.Muzzle)))
	else
		put(gun.Flash, FAR)
	end
end

local function posePower(power: Power, eye: CFrame, drift: Vector3, spread: number, zoom: number, alive: boolean, dt: number)
	local perch = power.Perch
	local since = clock - power.CastAt
	local charge = math.clamp(since / power.Cooldown, 0, 1)
	-- A shove forward as it goes, and a slow settle.
	local thrust = if since < 0.45 then math.sin(math.min(since / 0.45, 1) ^ 0.55 * math.pi) else 0
	local arm = perch.At.Y > 0.3
	local low = 1 - ease((clock - power.AddedAt) / 0.6)
	local float = math.sin(clock * 1.3 + perch.At.X * 3) * 0.012

	-- Kept in the same place on screen however wide the view is.
	local at = CFrame.new(
		perch.At.X * spread + drift.X * 0.6 + math.sign(perch.At.X) * 0.5 * low,
		perch.At.Y + drift.Y * 0.6 + float + (if arm then 0.9 * low else -0.2 * low),
		perch.At.Z / zoom - (if arm then -0.14 else 0.22) * thrust
	) * perch.Turn * CFrame.Angles(math.rad(if arm then 13 * thrust else -26 * thrust), 0, 0)
	power.Base = eye * at
	power.Label = Vector3.new(perch.At.X * spread, perch.At.Y + (if arm then -0.24 else -0.2), perch.At.Z / zoom)

	-- Faster as it charges.
	power.Spin += dt * (1.2 + 13 * charge * charge)

	for _, piece in ipairs(power.Pieces) do
		local frame = CFrame.identity
		local pivot = piece.Group and power.Pivots[piece.Group :: string]
		if piece.Group == "Disc" and pivot then
			-- Gone until the blade it threw is back.
			frame = if since < PowerConfig.SawSeconds then FAR
				else turnAbout(pivot * perch.Scale, CFrame.Angles(-power.Spin * 2, 0, 0))
		elseif piece.Group == "Shot" then
			-- The next grenade slides up from inside the tube.
			frame = CFrame.new(0, 0, 0.62 * perch.Scale * (1 - ease((charge - 0.55) / 0.45)))
		elseif piece.Group == "Tube" then
			frame = CFrame.new(0, 0, 0.3 * perch.Scale * thrust)
		end
		put(piece.Part, if alive then power.Base * frame * piece.Offset else FAR)
	end

	if #power.Item > 0 then
		-- Grows back over the hand as it charges.
		local grown = math.floor((0.12 + 0.88 * ease(charge)) * 40 + 0.5) / 40
		if grown ~= power.Grown then
			power.Grown = grown
			for _, piece in ipairs(power.Item) do
				piece.Part.Size = piece.Full * grown
			end
		end
		local centre = power.Base * CFrame.new(perch.Float * perch.Scale + Vector3.new(0, math.sin(clock * 2.6) * 0.012, 0))
		for _, piece in ipairs(power.Item) do
			local turn = if piece.Group == "Ring" then CFrame.Angles(power.Spin * 0.7, power.Spin * 0.3, 0)
				elseif piece.Group == "Band" then CFrame.Angles(0.35, -power.Spin, 0)
				else CFrame.Angles(0, power.Spin * 0.5, 0)
			put(piece.Part, if alive then centre * turn * CFrame.new(piece.Offset.Position * grown) else FAR)
		end
	end
end

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	clock += dt
	local eye = camera.CFrame
	table.clear(moveParts)
	table.clear(moveFrames)

	-- Turning: everything trails the view a little.
	local look = eye.LookVector
	local last = lastLook or look
	lastLook = look
	swayX = math.clamp(swayX + last:Dot(eye.RightVector) * 0.5, -0.09, 0.09)
	swayY = math.clamp(swayY + last:Dot(eye.UpVector) * 0.5, -0.07, 0.07)
	local settle = math.exp(-11 * dt)
	swayX *= settle
	swayY *= settle

	-- Moving: a bob in step with the feet, and a lean with rises and falls.
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	-- Hands empty while down, as well.
	local alive = humanoid ~= nil and humanoid.Health > 0 and not DownController.IsDown(character)
	local velocity = if root then root.AssemblyLinearVelocity else Vector3.zero
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local walking = humanoid ~= nil and humanoid.FloorMaterial ~= Enum.Material.Air and speed > 3
	bob += dt * math.min(4 + speed * 0.22, 14)
	bobSize += ((if walking then math.min(speed / 39, 1) else 0) - bobSize) * (1 - math.exp(-9 * dt))
	lean += (math.clamp(velocity.Y / 90, -1, 1) - lean) * (1 - math.exp(-8 * dt))
	hookOut += ((if hookAt then 1 else 0) - hookOut) * (1 - math.exp(-20 * dt))

	local drift = Vector3.new(
		swayX + math.sin(bob) * 0.022 * bobSize,
		swayY - math.abs(math.cos(bob)) * 0.026 * bobSize - lean * 0.05,
		0
	)
	local size = camera.ViewportSize
	local spread = math.clamp(size.X / math.max(size.Y, 1) / ASPECT, 0.55, 1.45)
	local zoom = math.tan(math.rad(camera.FieldOfView) / 2) / BASE_TAN

	for _, gun in ipairs(guns) do
		poseGun(gun, eye, drift, spread, hookOut > 0.03, alive)
	end
	for _, power in ipairs(powers) do
		posePower(power, eye, drift, spread, zoom, alive, dt)
	end

	-- The left hand, thrown out toward the hook.
	local hand = eye * CFrame.new(HOOK_PLACE + Vector3.new(drift.X, drift.Y - 0.7 * (1 - hookOut), 0.35 * (1 - hookOut)))
	for _, piece in ipairs(hookHand) do
		put(piece.Part, if hookOut > 0.03 and alive then hand * piece.Offset else FAR)
	end
	if ropeEnd then
		put(ropeEnd.Parent :: BasePart, hand * CFrame.new(0, 0, -0.12))
	end
	if light and clock > lightUntil then
		light.Enabled = false
	end

	Workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
end

--========================================================================
-- Start
--========================================================================

--[[ Our own Tool would hang in front of the camera; only others see it. ]]
local function hideOwnTools(character: Model)
	local function hide(tool: Instance)
		if not tool:IsA("Tool") then
			return
		end
		local function hidePart(part: Instance)
			if part:IsA("BasePart") then
				part.LocalTransparencyModifier = 1
				part.CastShadow = false
			end
		end
		tool.DescendantAdded:Connect(hidePart)
		for _, part in ipairs(tool:GetDescendants()) do
			hidePart(part)
		end
	end
	character.ChildAdded:Connect(hide)
	for _, child in ipairs(character:GetChildren()) do
		hide(child)
	end
end

local function hiddenPart(name: string): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.one * 0.05
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Parent = Workspace
	return part
end

local started = false

function ViewModelController.Start()
	if started then
		return
	end
	started = true

	model = Instance.new("Model")
	model.Name = "ViewModel"
	model.Parent = Workspace

	local attachment = Instance.new("Attachment")
	attachment.Parent = hiddenPart("RopeAnchor")
	ropeEnd = attachment
	-- One light shared by every barrel; a light each would be eight in one spot.
	local glow = Instance.new("PointLight")
	glow.Range = 12
	glow.Brightness = 2.5
	glow.Enabled = false
	glow.Parent = hiddenPart("MuzzleLight")
	light = glow

	player.CharacterAdded:Connect(hideOwnTools)
	if player.Character then
		hideOwnTools(player.Character)
	end

	-- Swap the stand-ins for the real things as pieces arrive.
	GunMeshes.Ready:Connect(refresh)

	-- After CameraController, or everything would trail the view by a frame.
	RunService:BindToRenderStep("RNGA_ViewModel", Enum.RenderPriority.Camera.Value + 2, step)
end

return ViewModelController
