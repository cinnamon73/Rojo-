--!strict
--[[
	RigController — everything another player is carrying, as you see it on them.

	LoadoutService writes each player's guns, powers and upgrades on them as the
	"Rig" attribute. The first gun is a real Tool in the right hand. This draws the
	rest: the second in the left hand, up to six on metal arms from a backpack, spells
	over floating hands and the mortar and saw over the shoulders, charms included.

	Our own is never drawn: ViewModelController does that. Everything is welded to the
	upper body, so it moves with the player and only kicks and breathes by itself.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")
local GunInfo = Modules:WaitForChild("GunInfo")
local CharmConfig = require(Config.CharmConfig)
local GunConfig = require(Config.GunConfig)
local GunMeshes = require(Modules.GunMeshes)
local PowerConfig = require(Config.PowerConfig)
local RelicConfig = require(Config.RelicConfig)
local UpgradeConfig = require(Config.UpgradeConfig)

local CharmRack = require(script.Parent.CharmRack)
local DownController = require(script.Parent.DownController)

local RigController = {}

-- Guns three to eight: where the grip is from the middle of the upper body, and
-- how far each leans out. Odd slots are on the right, as in first person.
type Place = { At: Vector3, Lean: number, Elbow: Vector3 }
local PLACES: { [number]: Place } = {
	[3] = { At = Vector3.new(3.0, -0.25, 0.1), Lean = 14, Elbow = Vector3.new(2.0, -0.55, 1.5) },
	[5] = { At = Vector3.new(3.15, 1.45, 0.1), Lean = 26, Elbow = Vector3.new(2.1, 1.0, 1.6) },
	[7] = { At = Vector3.new(2.0, 2.75, 0.1), Lean = 12, Elbow = Vector3.new(1.4, 1.9, 1.6) },
}
-- Next to what the same gun measures in a hand.
local CARRIED = 0.85
local EVOLVED = 1.1

type Perch = { At: CFrame, Scale: number, Float: Vector3 }
local PERCHES: { [string]: Perch } = {
	PalmLeft = { At = CFrame.new(-4.5, 0.75, -0.7) * CFrame.Angles(math.rad(10), math.rad(-10), 0), Scale = 0.8, Float = Vector3.new(0, 0.62, -0.16) },
	PalmRight = { At = CFrame.new(4.5, 0.75, -0.7) * CFrame.Angles(math.rad(10), math.rad(10), 0), Scale = 0.8, Float = Vector3.new(0, 0.74, -0.16) },
	-- Built hanging from above, so here they are turned over and stand on the pack.
	Mortar = { At = CFrame.new(-0.75, 3.6, 0.1) * CFrame.Angles(0, 0, math.pi), Scale = 0.72, Float = Vector3.zero },
	Saw = { At = CFrame.new(0.75, 3.6, 0.1) * CFrame.Angles(0, 0, math.pi), Scale = 0.72, Float = Vector3.zero },
}

-- The left hand, straight out in front like the stock pose holds the right one.
local LEFT_HAND = CFrame.new(-1.5, 0.45, -1.75) * CFrame.Angles(math.pi / 2, 0, 0)
local PACK = Vector3.new(0, 0.1, 0.85)
-- Charms are too small to see from further than this.
local CHARMS_WITHIN = 90
local KICK_SECONDS = 0.16

type Gun = { Id: string, Weld: Weld, Rest: CFrame, Root: BasePart, Muzzle: Vector3, FiredAt: number, Phase: number }
type Power = { Id: string, Weld: Weld, Rest: CFrame, Tip: CFrame, CastAt: number, Item: Weld?, ItemRest: CFrame }
type Rig = {
	Character: Model, Torso: BasePart, Text: string, Model: Model, Charms: Model,
	Guns: { Gun }, Powers: { Power }, Loose: { Instance }, Next: number, Complete: boolean,
}

local rigs: { [Model]: Rig } = {}
local holder: Folder

local function clean(part: BasePart, parent: Instance)
	part.Anchored = false
	part.Massless = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
end

local function join(base: BasePart, part: BasePart, at: CFrame): Weld
	local weld = Instance.new("Weld")
	weld.C0 = at
	weld.Part0 = base
	weld.Part1 = part
	weld.Parent = part
	return weld
end

local function infoOf(name: string): any
	local module = GunInfo:FindFirstChild(name)
	return if module then require(module) :: any else {}
end

--[[ A mesh on a hidden root, so moving the root's weld moves all of it. ]]
local function assemble(rig: Rig, base: BasePart, at: CFrame, name: string, scale: number, tint: Color3?): (BasePart, Weld)
	local root = Instance.new("Part")
	root.Name = name
	root.Size = Vector3.one * 0.1
	root.Transparency = 1
	root.CFrame = base.CFrame * at
	clean(root, rig.Model)
	local weld = join(base, root, at)
	for _, part in ipairs(GunMeshes.Copy(name, scale, CFrame.identity, tint)) do
		local offset = part.CFrame
		part.CFrame = root.CFrame * offset
		clean(part, rig.Model)
		join(root, part, offset)
	end
	return root, weld
end

local function metal(rig: Rig, shape: Enum.PartType, size: Vector3, material: string, at: CFrame)
	local look = GunMeshes.Materials[material]
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = size
	part.Color = look.Color:Lerp(Color3.new(), 0.25)
	part.Material = look.Material
	part.Reflectance = look.Reflectance
	part.CFrame = rig.Torso.CFrame * at
	clean(part, rig.Model)
	join(rig.Torso, part, at)
end

local function rod(rig: Rig, from: Vector3, to: Vector3, width: number, material: string)
	local along = CFrame.lookAt(from:Lerp(to, 0.5), to) * CFrame.Angles(0, math.pi / 2, 0)
	metal(rig, Enum.PartType.Cylinder, Vector3.new((to - from).Magnitude, width, width), material, along)
end

local function pack(rig: Rig)
	metal(rig, Enum.PartType.Block, Vector3.new(1.5, 1.35, 0.6), "Iron", CFrame.new(PACK))
	metal(rig, Enum.PartType.Block, Vector3.new(1.6, 0.16, 0.7), "Brass", CFrame.new(PACK + Vector3.new(0, 0.62, 0)))
	metal(rig, Enum.PartType.Block, Vector3.new(1.6, 0.16, 0.7), "Brass", CFrame.new(PACK - Vector3.new(0, 0.62, 0)))
	metal(rig, Enum.PartType.Cylinder, Vector3.new(0.14, 0.45, 0.45), "Brass", CFrame.new(PACK + Vector3.new(0, 0, 0.32)) * CFrame.Angles(0, math.pi / 2, 0))
	for side = -1, 1, 2 do
		-- Straps over the shoulders and down the front.
		metal(rig, Enum.PartType.Block, Vector3.new(0.26, 0.08, 1.2), "Leather", CFrame.new(0.62 * side, 0.83, 0.05))
		metal(rig, Enum.PartType.Block, Vector3.new(0.26, 1.5, 0.08), "Leather", CFrame.new(0.62 * side, 0.1, -0.53))
	end
end

local function arm(rig: Rig, place: Place, side: number, grip: Vector3)
	local function mirrored(at: Vector3): Vector3
		return Vector3.new(at.X * side, at.Y, at.Z)
	end
	local elbow = mirrored(place.Elbow)
	local shoulder = PACK + Vector3.new(0.7 * side, math.clamp(place.Elbow.Y * 0.35, -0.4, 0.5), 0.1)
	rod(rig, shoulder, elbow, 0.2, "Iron")
	rod(rig, elbow, grip, 0.15, "Iron")
	for _, joint in ipairs({ { shoulder, 0.34 }, { elbow, 0.3 }, { grip, 0.24 } } :: { any }) do
		metal(rig, Enum.PartType.Ball, Vector3.one * joint[2], "Iron", CFrame.new(joint[1]))
	end
end

--[[ The charms on one gun. `side` is which side of the player it is on. ]]
local function hang(rig: Rig, root: BasePart, gunId: string, scale: number, side: number, charms: { any }?)
	local spots = CharmConfig.Spots[GunConfig.BodyOf(gunId)]
	for _, charm in ipairs(charms or {}) do
		local relic = charm.Relic and RelicConfig.Get(charm.Id)
		local upgrade: any = relic or UpgradeConfig.Get(charm.Id)
		local spot = spots and spots[charm.Spot]
		if upgrade and spot then
			local size = if relic then CharmConfig.RelicSize else CharmConfig.SizeAt(charm.Stacks, upgrade.Max)
			local out = if spot.Kind == "Top" then 0 elseif spot.Kind == "In" then -side else side
			local hook = CFrame.new(Vector3.new(spot.At.X * out, spot.At.Y, spot.At.Z) * scale)
			local at = if out == 0 then hook * CFrame.new(0, 0.44 * size * scale, 0)
				else hook * CFrame.new(0, -(CharmConfig.Drop + 0.5 * size) * scale, 0)
			local function add(name: string, by: number, frame: CFrame)
				for _, part in ipairs(GunMeshes.Copy(name, by * scale, CFrame.identity)) do
					local offset = frame * part.CFrame
					part.CFrame = root.CFrame * offset
					clean(part, rig.Charms)
					join(root, part, offset)
				end
			end
			add(if relic then relic.Mesh else CharmConfig.MeshOf(charm.Id), size, at)
			if out ~= 0 then
				add(CharmConfig.Chain, CharmConfig.ChainSize, hook
					* CFrame.Angles(0, if out > 0 then 0 else math.pi, 0)
					* CFrame.new(0, -0.44 * CharmConfig.ChainSize * scale, 0))
			end
		end
	end
end

local function sizeOf(id: string): number
	local gun = GunConfig.Get(id) :: GunConfig.Gun
	return gun.Size * (if GunConfig.BodyOf(id) ~= id then EVOLVED else 1)
end

local function addGun(rig: Rig, base: BasePart, at: CFrame, slot: number, gun: any, scale: number): BasePart
	local root, weld = assemble(rig, base, at, gun.Id, scale, GunConfig.ColorOf(gun.Id, gun.Element))
	rig.Guns[slot] = {
		Id = gun.Id, Weld = weld, Rest = at, Root = root, FiredAt = -100, Phase = slot * 1.7,
		Muzzle = infoOf(GunConfig.BodyOf(gun.Id)).Muzzle * scale,
	}
	return root
end

local function leftHand(rig: Rig, gun: any): BasePart?
	local character = rig.Character
	local hand = character:FindFirstChild("LeftHand") :: BasePart?
	local upper = character:FindFirstChild("LeftUpperArm")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local grip = hand and hand:FindFirstChild("LeftGripAttachment") :: Attachment?
	if not hand or not upper or not humanoid or not grip then
		return nil
	end
	local target = Instance.new("Attachment")
	target.Name = "RigLeftHand"
	target.CFrame = LEFT_HAND
	target.Parent = rig.Torso
	local ik = Instance.new("IKControl")
	ik.Name = "RigLeftHand"
	ik.Type = Enum.IKControlType.Transform
	ik.ChainRoot = upper
	ik.EndEffector = hand
	ik.Target = target
	ik.SmoothTime = 0.04
	ik.Parent = humanoid
	table.insert(rig.Loose, target)
	table.insert(rig.Loose, ik)
	return addGun(rig, hand, grip.CFrame, 2, gun, sizeOf(gun.Id))
end

local function addPower(rig: Rig, id: string)
	local power = PowerConfig.Get(id)
	local perch = power and PERCHES[power.Holder]
	if not power or not perch then
		return
	end
	local root, weld = assemble(rig, rig.Torso, perch.At, power.Holder, perch.Scale)
	local float = CFrame.new(perch.Float * perch.Scale)
	local item: Weld? = nil
	if power.Item then
		local _, itemWeld = assemble(rig, root, float, power.Item, perch.Scale * 0.9)
		item = itemWeld
	end
	local muzzle = infoOf(power.Holder).Muzzle
	table.insert(rig.Powers, {
		Id = id, Weld = weld, Rest = perch.At, CastAt = -100, Item = item, ItemRest = float,
		Tip = if item then float else CFrame.new((muzzle or Vector3.zero) * perch.Scale),
	})
end

local function drop(character: Model)
	local rig = rigs[character]
	if rig then
		rigs[character] = nil
		rig.Model:Destroy()
		rig.Charms:Destroy()
		for _, thing in ipairs(rig.Loose) do
			thing:Destroy()
		end
	end
end

--[[
	Puts a loadout on a character, in place of whatever was on it. Public so a test
	dummy can wear one: `loadout` needs Guns, Powers, Upgrades and Relics.
]]
function RigController.Dress(character: Model, loadout: any, text: string)
	drop(character)
	local torso = character:FindFirstChild("UpperTorso") :: BasePart?
	if not torso then
		return
	end
	local rig: Rig = {
		Character = character, Torso = torso, Text = text, Model = Instance.new("Model"), Charms = Instance.new("Model"),
		Guns = {}, Powers = {}, Loose = {}, Next = 0, Complete = GunMeshes.Has("Saw") and GunMeshes.Has(CharmConfig.Chain),
	}
	rig.Model.Name = "Rig"
	rig.Charms.Name = "Charms"
	rigs[character] = rig

	local racks = CharmRack.Arrange(loadout, character)
	local packed = #loadout.Guns > 2
	for slot, gun in ipairs(loadout.Guns) do
		local side = if slot % 2 == 1 then 1 else -1
		local root: BasePart? = nil
		local scale = sizeOf(gun.Id)
		if slot == 1 then
			-- The Tool is this one. Only its charms are ours.
			local tool = character:FindFirstChildOfClass("Tool")
			root = tool and tool:FindFirstChild("Handle") :: BasePart?
			scale = (GunConfig.Get(gun.Id) :: GunConfig.Gun).Size
		elseif slot == 2 then
			root = leftHand(rig, gun)
		else
			local place = PLACES[if side > 0 then slot else slot - 1]
			if place then
				scale *= CARRIED
				local grip = Vector3.new(place.At.X * side, place.At.Y, place.At.Z)
				root = addGun(rig, torso, CFrame.new(grip) * CFrame.Angles(0, 0, math.rad(-place.Lean * side)), slot, gun, scale)
				arm(rig, place, side, grip)
			end
		end
		if root then
			hang(rig, root, gun.Id, scale, side, racks[slot])
		end
	end
	for _, id in ipairs(loadout.Powers) do
		local power = PowerConfig.Get(id)
		packed = packed or power ~= nil and power.Item == nil
		addPower(rig, id)
	end
	if packed then
		pack(rig)
	end
	rig.Model.Parent = holder
	rig.Charms.Parent = holder
end

local function rigOf(userId: any): Rig?
	local player = Players:GetPlayerByUserId(tonumber(userId) or 0)
	local character = player and player.Character
	return character and rigs[character]
end

--[[
	A player fired one of these: kicks it and says where its barrel ends. Several of
	the same gun take turns. Nil means it is the one in the right hand.
]]
function RigController.Fire(userId: any, gunId: string): Vector3?
	local rig = rigOf(userId)
	if not rig then
		return nil
	end
	local oldest: Gun? = nil
	for _, gun in pairs(rig.Guns) do
		if gun.Id == gunId and (not oldest or gun.FiredAt < oldest.FiredAt) then
			oldest = gun
		end
	end
	local tool = rig.Character:FindFirstChildOfClass("Tool")
	if tool and tool:GetAttribute("GunId") == gunId and (not oldest or rig.Next < oldest.FiredAt) then
		rig.Next = os.clock()
		return nil
	end
	if not oldest or not rig.Model.Parent then
		return nil
	end
	oldest.FiredAt = os.clock()
	return oldest.Root.CFrame:PointToWorldSpace(oldest.Muzzle)
end

--[[ The same for a power going off. ]]
function RigController.Cast(userId: any, id: string): Vector3?
	local rig = rigOf(userId)
	for _, power in ipairs(if rig and rig.Model.Parent then rig.Powers else {}) do
		if power.Id == id then
			power.CastAt = os.clock()
			return ((power.Weld.Part1 :: BasePart).CFrame * power.Tip).Position
		end
	end
	return nil
end

local function pose(rig: Rig, now: number)
	for slot, gun in pairs(rig.Guns) do
		local since = (now - gun.FiredAt) / KICK_SECONDS
		local kick = if since < 1 then (1 - since) ^ 2 else 0
		local float = if slot > 2 then math.sin(now * 1.6 + gun.Phase) * 0.05 else 0
		gun.Weld.C0 = gun.Rest * CFrame.new(0, float, 0.28 * kick) * CFrame.Angles(0.12 * kick, 0, 0)
	end
	for index, power in ipairs(rig.Powers) do
		local since = now - power.CastAt
		local thrust = if since < 0.45 then math.sin((since / 0.45) ^ 0.55 * math.pi) else 0
		local float = if power.Item then math.sin(now * 1.3 + index * 2) * 0.09 else 0
		power.Weld.C0 = CFrame.new(0, float, -0.4 * thrust) * power.Rest
		if power.Item then
			power.Item.C0 = power.ItemRest * CFrame.Angles(0, now * 2.2, 0)
		end
	end
end

--[[ Other players' rigs, kept to what their attribute says. ]]
local function update()
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local text = player:GetAttribute("Rig")
		local tool = character and character:FindFirstChildOfClass("Tool")
		if player ~= Players.LocalPlayer and character and type(text) == "string" and tool and character:FindFirstChild("UpperTorso") then
			-- The Tool is swapped when the first gun changes, and its charms go with it.
			local sign = text .. tostring(tool:GetAttribute("GunId"))
			local rig = rigs[character]
			if not rig or rig.Text ~= sign or not rig.Complete and GunMeshes.Has("Saw") then
				local ok, loadout = pcall(HttpService.JSONDecode, HttpService, text)
				if ok then
					RigController.Dress(character, loadout, sign)
				end
			end
		end
	end
	local camera = Workspace.CurrentCamera
	for character, rig in pairs(rigs) do
		if not character:IsDescendantOf(Workspace) or rig.Torso.Parent ~= character then
			drop(character)
			continue
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local shown = humanoid ~= nil and humanoid.Health > 0 and not DownController.IsDown(character)
		local near = camera ~= nil and (camera.CFrame.Position - rig.Torso.Position).Magnitude < CHARMS_WITHIN
		rig.Model.Parent = if shown then holder else nil
		rig.Charms.Parent = if shown and near then holder else nil
		for _, thing in ipairs(rig.Loose) do
			if thing:IsA("IKControl") then
				thing.Enabled = shown
			end
		end
	end
end

local started = false

function RigController.Start()
	if started then
		return
	end
	started = true
	holder = Instance.new("Folder")
	holder.Name = "Rigs"
	holder.Parent = Workspace

	local checked = 0
	RunService.PreRender:Connect(function()
		local now = os.clock()
		if now - checked > 0.25 then
			checked = now
			update()
		end
		for _, rig in pairs(rigs) do
			if rig.Model.Parent then
				pose(rig, now)
			end
		end
	end)
end

return RigController
