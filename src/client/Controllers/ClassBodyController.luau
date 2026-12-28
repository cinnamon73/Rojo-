--!strict
--[[
	ClassBodyController — bends the class bodies players wear.

	The body is one mesh with a bone for every limb. Roblox animates the hidden avatar
	underneath, and each frame the bones are put where its limbs are. See ClassBody.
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

local function step()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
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
	RunService.RenderStepped:Connect(step)
end

return ClassBodyController
