--!strict
--[[
	ClassBodyController — what moves on the class bodies players wear.

	The body is one mesh with a bone for every limb. Roblox animates the hidden avatar
	underneath, and each frame the bones are put where its limbs are. See ClassBody.
	A Zealot's eyes follow you, whoever is looking, and a Blood Knight's heart is as bright
	as the health they have left and beats faster the less that is.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ClassBody = require(ReplicatedStorage:WaitForChild("Modules").ClassBody)
local ClassBodyConfig = require(ReplicatedStorage:WaitForChild("Config").ClassBodyConfig)

local ClassBodyController = {}

-- Further away than this nobody can see a knee bend.
local DETAIL = 260

type Limb = { Part: BasePart, Hinge: CFrame }
type Worn = { Skin: BasePart, Humanoid: Humanoid, Bones: { [string]: Bone }, Limbs: { [string]: Limb } }

type Heart = { Humanoid: Humanoid, Beat: number }
-- The weld of each pair of pupils, where it rests, and where the eyes would be from its limb.
local pupils: { [BasePart]: { Weld: Weld, Rest: CFrame } | false } = {}
local hearts: { [BasePart]: Heart | false } = {}
local FULL, EMPTY = Color3.fromRGB(255, 40, 40), Color3.fromRGB(64, 6, 14)
local CLOSE = 90 -- how far off an eye or a heart can be made out

local worn: { [BasePart]: Worn | false } = {}

--[[ Nil until everything it needs has arrived. ]]
local function read(skin: BasePart): Worn?
	local character = skin.Parent and skin.Parent.Parent
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid then
		return nil
	end
	local bones, limbs = ClassBody.Bones(skin), {}
	for _, entry in ipairs(ClassBodyConfig.Limbs) do
		local name = entry[1] :: string
		local limb = character:FindFirstChild(name) :: BasePart?
		local hinge = limb and ClassBody.Hinge(limb)
		if not limb or not hinge or not bones[name] then
			return nil
		end
		limbs[name] = { Part = limb, Hinge = CFrame.new(hinge) }
	end
	return { Skin = skin, Humanoid = humanoid, Bones = bones, Limbs = limbs }
end

local function watch(eye: Vector3)
	for part, known in pairs(pupils) do
		local pair = known
		if not pair then
			local weld = part:FindFirstChildOfClass("Weld")
			if not weld then
				continue
			end
			pair = { Weld = weld, Rest = weld.C0 }
			pupils[part] = pair
		end
		local limb = (pair :: any).Weld.Part0
		if limb and (part.Position - eye).Magnitude < CLOSE then
			local rest = (pair :: any).Rest;
			(pair :: any).Weld.C0 = rest * ClassBody.Gaze(limb.CFrame * rest, eye, 1)
		end
	end
end

local function beat(eye: Vector3, dt: number)
	for part, known in pairs(hearts) do
		local heart = known
		if not heart then
			local character = part.Parent and part.Parent.Parent
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if not humanoid then
				continue
			end
			heart = { Humanoid = humanoid, Beat = 0 }
			hearts[part] = heart
		end
		if (part.Position - eye).Magnitude < CLOSE then
			local one = heart :: Heart
			local share = math.clamp(one.Humanoid.Health / math.max(one.Humanoid.MaxHealth, 1), 0, 1)
			-- Once a second when they are well, three times when they are nearly gone.
			one.Beat = (one.Beat + dt * (3 - 2 * share)) % 1
			local thump = math.exp(-9 * one.Beat) + 0.6 * math.exp(-9 * ((one.Beat - 0.22) % 1))
			part.Color = EMPTY:Lerp(FULL, share):Lerp(Color3.fromRGB(255, 130, 110), math.min(thump, 1) * 0.4)
		end
	end
end

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	watch(eye)
	beat(eye, dt)
	for skin, known in pairs(worn) do
		local body = known or read(skin)
		if not body then
			continue
		end
		worn[skin] = body
		-- Our own is hidden in first person. A dead one comes apart, and would stretch.
		if skin.LocalTransparencyModifier >= 1 or body.Humanoid.Health <= 0 or (skin.Position - eye).Magnitude > DETAIL then
			continue
		end
		local joints = {}
		for name, limb in pairs(body.Limbs) do
			joints[name] = limb.Part.CFrame * limb.Hinge
		end
		ClassBody.Bend(skin, body.Bones, joints)
	end
end

local started = false

function ClassBodyController.Start()
	if started then
		return
	end
	started = true
	local function add(skin: Instance)
		worn[skin :: BasePart] = false
	end
	CollectionService:GetInstanceAddedSignal(ClassBody.TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(ClassBody.TAG):Connect(function(skin)
		worn[skin :: BasePart] = nil
	end)
	for _, skin in ipairs(CollectionService:GetTagged(ClassBody.TAG)) do
		add(skin)
	end
	for tag, list in pairs({ [ClassBody.PUPILS] = pupils :: any, [ClassBody.HEART] = hearts :: any }) do
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(part)
			list[part] = false
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(part)
			list[part] = nil
		end)
		for _, part in ipairs(CollectionService:GetTagged(tag)) do
			list[part] = false
		end
	end
	RunService.RenderStepped:Connect(step)
end

return ClassBodyController
