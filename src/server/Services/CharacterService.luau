--!strict
--[[
	CharacterService — standardised bodies, and the gun in the hand.

	Body standardisation works by taking the player's OWN applied description
	and overwriting only the body fields. Head, Face, hair, hats, and every
	other accessory are left exactly as they were, so players still look like
	themselves; only the frame the armour welds to becomes uniform.

	Using GetAppliedDescription rather than GetHumanoidDescriptionFromUserId
	matters: the former reads what is already loaded, the latter is a web call
	that can fail or rate-limit on a full server.

	Guns are built by GunModels and held as an ordinary Tool. Which gun is in
	hand is LoadoutService's decision; this module only puts it there.
]]

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local BodyConfig = require(Config.BodyConfig)
local ClassBody = require(Modules.ClassBody)
local GunConfig = require(Config.GunConfig)
local GunModels = require(Modules.GunModels)
local Logger = require(Modules.Logger)
local Signal = require(Modules.Signal)

local DataService = require(script.Parent.DataService)

local log = Logger.new("CharacterService")

local CharacterService = {}

--[[
	Fires (player) once a spawned character is fully built and its profile is
	loaded. LoadoutService listens for this to apply stats and hand over the
	gun, which keeps this module from having to know what a run is.
]]
CharacterService.CharacterReady = Signal.new()

--[[
	Players do not collide with each other. Being body-blocked would stop someone
	dead at grapple speed, which is the one thing movement must never do.
]]
CharacterService.PLAYER_GROUP = "RNGA_Players"

-- Warned once per server rather than per spawn.
local warnedAboutRig = false

--========================================================================
-- Body
--========================================================================

--[[
	Normalises the body fields of `description`, leaving head, face, and
	accessories alone.
]]
local function applyStandardBody(description: HumanoidDescription)
	local body = BodyConfig.Standard

	description.Torso = body.Torso
	description.LeftArm = body.LeftArm
	description.RightArm = body.RightArm
	description.LeftLeg = body.LeftLeg
	description.RightLeg = body.RightLeg

	description.BodyTypeScale = body.BodyTypeScale
	description.HeightScale = body.HeightScale
	description.WidthScale = body.WidthScale
	description.DepthScale = body.DepthScale
	description.HeadScale = body.HeadScale
	description.ProportionScale = body.ProportionScale

	if BodyConfig.ClearClothing then
		description.Shirt = 0
		description.Pants = 0
		description.GraphicTShirt = 0
	end
end

--[[
	Applies the player's chosen body to their current character.
	Safe to call repeatedly; ApplyDescription is idempotent.
]]
function CharacterService.ApplyBody(player: Player): boolean
	local character = player.Character
	if not character then
		return false
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return false
	end

	if humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		if not warnedAboutRig then
			warnedAboutRig = true
			log:Warn(
				"characters are loading as %s, but the equipment attach points assume R15. "
					.. "Set Game Settings > Avatar > Avatar Type to R15.",
				humanoid.RigType.Name
			)
		end
		return false
	end

	local ok, err = pcall(function()
		local description = humanoid:GetAppliedDescription()
		applyStandardBody(description)
		humanoid:ApplyDescription(description)
	end)

	if not ok then
		log:Warn("could not apply body for %s: %s", player.Name, tostring(err))
		return false
	end

	return true
end

--========================================================================
-- The gun in hand
--========================================================================

local LEFT_HAND_IK = "GunLeftHand"

--[[ Gives a player the body of their class. Nothing happens until ClassPublisher has
     uploaded them. Call it before EquipGun: the hand moves. ]]
function CharacterService.WearClass(player: Player, class: string?)
	local character = player.Character
	local body = ClassBody.Find(ServerStorage, class)
	if character and body and not ClassBody.Wear(character, body) then
		log:Warn("could not put the %s body on %s", body.Name, player.Name)
	end
end

--[[
	Swaps the held gun. Destroys and rebuilds rather than keeping every owned
	gun around: only one is ever visible, and nothing can be left behind.
]]
function CharacterService.EquipGun(player: Player, gunId: string, element: string?, alone: boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return
	end

	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") and child:GetAttribute("GunId") then
			child:Destroy()
		end
	end
	local oldIK = humanoid:FindFirstChild(LEFT_HAND_IK)
	if oldIK then
		oldIK:Destroy()
	end

	local tool = GunModels.Build(gunId, element)
	if not tool then
		return
	end
	tool.Parent = character

	-- The stock hold pose only raises the right arm. For two-handed guns the
	-- left hand is solved onto the foregrip, unless it has a gun of its own.
	local gun = GunConfig.Get(gunId)
	local handle = tool:FindFirstChild("Handle")
	local grip = handle and handle:FindFirstChild("LeftGrip")
	local hand = character:FindFirstChild("LeftHand")
	local arm = character:FindFirstChild("LeftUpperArm")
	if alone and gun and gun.TwoHanded and grip and hand and arm then
		local ik = Instance.new("IKControl")
		ik.Name = LEFT_HAND_IK
		ik.Type = Enum.IKControlType.Position
		ik.ChainRoot = arm
		ik.EndEffector = hand
		ik.Target = grip
		ik.SmoothTime = 0.04
		ik.Parent = humanoid
	end
end

--========================================================================
-- Lifecycle
--========================================================================

local function onCharacterAdded(player: Player, character: Model)
	-- Wait for the humanoid and the parts we weld to before touching anything.
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end

	character:WaitForChild("UpperTorso", 10)

	-- The profile may still be loading on a fast spawn.
	local deadline = os.clock() + 15
	while not DataService.Get(player) and os.clock() < deadline and player.Parent do
		task.wait(0.15)
	end

	if not player.Parent then
		return
	end

	CharacterService.ApplyBody(player)

	-- ApplyDescription rebuilds body parts, so anything welded must come after
	-- it or it attaches to parts that are about to be replaced.
	task.wait(0.2)
	if player.Character ~= character then
		return -- already replaced by a newer one
	end

	local function join(instance: Instance)
		if instance:IsA("BasePart") then
			instance.CollisionGroup = CharacterService.PLAYER_GROUP
		end
	end
	for _, descendant in ipairs(character:GetDescendants()) do
		join(descendant)
	end
	character.DescendantAdded:Connect(join)

	CharacterService.CharacterReady:Fire(player)
end

--[[
	Clients cannot see ServerStorage, so the sculpted guns are copied to where
	they can while the game runs. The originals are never touched.
]]
local function shareGuns()
	local bodies = ServerStorage:FindFirstChild("GunBodies")
	if bodies then
		bodies:Clone().Parent = ReplicatedStorage
	else
		log:Warn("ServerStorage.GunBodies is missing; guns will be plain bars. See GunPublisher.")
	end
	local classes = ServerStorage:FindFirstChild(ClassBody.FOLDER)
	if classes then
		classes:Clone().Parent = ReplicatedStorage -- for the figures at the shrines
	end
end

local started = false

function CharacterService.Start()
	if started then
		return
	end
	started = true

	shareGuns()

	PhysicsService:RegisterCollisionGroup(CharacterService.PLAYER_GROUP)
	PhysicsService:CollisionGroupSetCollidable(CharacterService.PLAYER_GROUP, CharacterService.PLAYER_GROUP, false)

	local function hook(player: Player)
		player.CharacterAppearanceLoaded:Connect(function(character)
			task.spawn(onCharacterAdded, player, character)
		end)

		if player.Character then
			task.spawn(onCharacterAdded, player, player.Character)
		end
	end

	Players.PlayerAdded:Connect(hook)
	for _, player in ipairs(Players:GetPlayers()) do
		hook(player)
	end

	log:Info("started (standard R15 body for all players)")
end

return CharacterService
