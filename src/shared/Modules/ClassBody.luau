--!strict
--[[
	ClassBody — the body of the class you picked, worn over your avatar.

	The avatar underneath is hidden, not replaced, so Roblox's own animations, the gun
	in the hand and everything that looks for a body part carry on as before. Its joints
	are moved to where the new body bends, and the new body follows its limbs.

	A body comes in one of two forms, whichever ClassPublisher could upload:
	  - "Skin", one mesh that bends, with a Bone for every limb. ClassBodyController
	    moves the bones, on each player's own screen.
	  - One stiff piece for every limb, welded on.
	Glowing bits are always stiff pieces.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassBodyConfig = require(ReplicatedStorage:WaitForChild("Config").ClassBodyConfig)

local ClassBody = {}

ClassBody.TAG = "ClassSkin"
ClassBody.FOLDER = "ClassBodies"
local WORN = "ClassBody"

-- What Roblox calls the point where each limb meets the one it hangs from.
local HINGES: { [string]: string } = {
	LowerTorso = "RootRigAttachment",
	UpperTorso = "WaistRigAttachment",
	Head = "NeckRigAttachment",
}
for _, side in ipairs({ "Left", "Right" }) do
	HINGES[side .. "UpperArm"] = side .. "ShoulderRigAttachment"
	HINGES[side .. "LowerArm"] = side .. "ElbowRigAttachment"
	HINGES[side .. "Hand"] = side .. "WristRigAttachment"
	HINGES[side .. "UpperLeg"] = side .. "HipRigAttachment"
	HINGES[side .. "LowerLeg"] = side .. "KneeRigAttachment"
	HINGES[side .. "Foot"] = side .. "AnkleRigAttachment"
end

--[[ Where a limb's joint is, from the middle of that limb. Nil until it has loaded. ]]
function ClassBody.Hinge(limb: BasePart): Vector3?
	local hinge = limb:FindFirstChild(HINGES[limb.Name] or "")
	return hinge and (hinge :: Attachment).CFrame.Position
end

--[[ The body for a class, if it has been uploaded and has all arrived. ]]
function ClassBody.Find(holder: Instance, class: string?): Model?
	local bodies = holder:FindFirstChild(ClassBody.FOLDER)
	local body = bodies and class and bodies:FindFirstChild(class)
	if not body or #body:GetDescendants() ~= body:GetAttribute("Whole") then
		return nil
	end
	return body :: Model
end

--[[ Moves the avatar's joints. The same for every class. False if it is not an R15. ]]
local function shape(character: Model, root: BasePart, floor: number): boolean
	local middles: { [string]: Vector3 } = { HumanoidRootPart = Vector3.zero }
	local moves: { { Point: Attachment, At: Vector3, Limb: BasePart } } = {}
	for _, entry in ipairs(ClassBodyConfig.Limbs) do
		local name, parentName, place = entry[1] :: string, entry[2] :: string, entry[3] :: Vector3
		local limb = character:FindFirstChild(name) :: BasePart?
		local parent = if parentName == root.Name then root else character:FindFirstChild(parentName)
		local hinge = limb and ClassBody.Hinge(limb)
		local point = parent and parent:FindFirstChild(HINGES[name])
		if not limb or not hinge or not point then
			return false
		end
		local joint = place + Vector3.new(0, floor, 0)
		middles[name] = joint - hinge
		table.insert(moves, { Point = point :: Attachment, At = joint - middles[parentName], Limb = limb })
	end
	for _, move in ipairs(moves) do
		move.Point.CFrame = move.Point.CFrame.Rotation + move.At
		-- Older bodies are jointed with motors, which keep their own copy of the place.
		for _, joint in ipairs(move.Limb:GetChildren()) do
			if joint:IsA("Motor6D") and joint.Part1 == move.Limb then
				joint.C0 = move.Point.CFrame
			end
		end
	end
	local fist = ClassBodyConfig.Fist
	for side, across in pairs({ Right = 1, Left = -1 }) do
		local hand = character:FindFirstChild(side .. "Hand") :: BasePart?
		local grip = hand and hand:FindFirstChild(side .. "GripAttachment")
		if hand and grip then
			local at = (ClassBody.Hinge(hand) :: Vector3) + fist * Vector3.new(across, 1, 1)
			local point = grip :: Attachment
			point.CFrame = point.CFrame.Rotation + at
		end
	end
	return true
end

--[[
	Server only. Puts `body` on a character in place of any other, and says whether it
	could. Do this before a gun goes in the hand, or the gun is held where the hand was.
]]
function ClassBody.Wear(character: Model, body: Model): boolean
	local old = character:FindFirstChild(WORN)
	if old and old:GetAttribute("Class") == body.Name then
		return true
	end
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then
		return false
	end
	local floor = -(humanoid.HipHeight + root.Size.Y / 2)
	if not shape(character, root, floor) then
		return false
	end
	if old then
		old:Destroy()
	end
	for _, thing in ipairs(character:GetDescendants()) do
		if (thing:IsA("BasePart") or thing:IsA("Decal")) and not thing:FindFirstAncestorOfClass("Tool") then
			(thing :: any).Transparency = 1
		end
	end

	local worn = body:Clone()
	worn.Name = WORN
	worn:SetAttribute("Class", body.Name)
	for _, piece in ipairs(worn:GetChildren()) do
		if not piece:IsA("BasePart") then
			continue
		end
		local offset = piece:GetAttribute("Offset") :: Vector3
		local limb = root
		if piece.Name == "Skin" then
			offset += Vector3.new(0, floor, 0)
			CollectionService:AddTag(piece, ClassBody.TAG)
		else
			limb = character:FindFirstChild(piece:GetAttribute("Limb") :: string) :: BasePart
			offset += ClassBody.Hinge(limb) :: Vector3
		end
		piece.Anchored = false
		piece.CFrame = limb.CFrame * CFrame.new(offset)
		local weld = Instance.new("Weld")
		weld.C0 = CFrame.new(offset)
		weld.Part0 = limb
		weld.Part1 = piece
		weld.Parent = piece
	end
	worn.Parent = character
	return true
end

--[[
	Where each joint goes when a class stands at its shrine, on floor `at`, `size` times
	as big as a player. `breath` goes from -1 to 1. Also gives the gun's place, by its grip.
]]
function ClassBody.Stand(class: string, at: CFrame, breath: number, size: number): ({ [string]: CFrame }, CFrame)
	local stand = ClassBodyConfig.Stands[class]
	local base = at * CFrame.new(0, -stand.Drop * size, 0)
	local joints: { [string]: CFrame } = {}
	local places: { [string]: Vector3 } = { HumanoidRootPart = Vector3.zero }
	for _, entry in ipairs(ClassBodyConfig.Limbs) do
		local name, parent, place = entry[1] :: string, entry[2] :: string, entry[3] :: Vector3
		local turn = stand.Pose[name] or CFrame.identity
		if name == "UpperTorso" then
			turn *= CFrame.Angles(math.rad(breath * 0.9), 0, 0)
		elseif name == "Head" then
			turn *= CFrame.Angles(math.rad(-breath * 1.4), 0, 0)
		elseif string.find(name, "UpperArm") then
			turn *= CFrame.Angles(math.rad(breath * 1.2), 0, 0)
		end
		joints[name] = (joints[parent] or base) * CFrame.new((place - places[parent]) * size) * turn
		places[name] = place
	end
	return joints, joints.RightHand * CFrame.new(ClassBodyConfig.Fist * size) * stand.Hold
end

--[[ Bends a skin so each limb's joint is where `joints` says. ]]
function ClassBody.Bend(skin: BasePart, bones: { [string]: Bone }, joints: { [string]: CFrame })
	local from = skin.CFrame
	for name, bone in pairs(bones) do
		local to = joints[name]
		if to then
			bone.Transform = (from * bone.CFrame):ToObjectSpace(to)
		end
	end
end

function ClassBody.Bones(skin: Instance): { [string]: Bone }
	local bones = {}
	for _, bone in ipairs(skin:GetDescendants()) do
		if bone:IsA("Bone") then
			bones[bone.Name] = bone
		end
	end
	return bones
end

return ClassBody
