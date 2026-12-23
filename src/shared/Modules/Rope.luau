--!strict
--[[ Rope — the grapple line, drawn locally for whoever is using it. ]]

local Workspace = game:GetService("Workspace")

local Rope = {}
Rope.__index = Rope

local COLOR = Color3.fromRGB(150, 215, 255)

--[[ `from` is where the rope starts. Without it, the left hand: right for
     other players, but your own body is invisible to you. ]]
function Rope.new(character: Model, position: Vector3, from: Attachment?)
	local hand = character:FindFirstChild("LeftHand") or character:FindFirstChild("HumanoidRootPart")

	local claw = Instance.new("Part")
	claw.Name = "GrappleHook"
	claw.Shape = Enum.PartType.Ball
	claw.Size = Vector3.one * 0.7
	claw.Color = COLOR
	claw.Material = Enum.Material.Neon
	claw.Anchored = true
	claw.CanCollide = false
	claw.CanQuery = false
	claw.CanTouch = false
	claw.CastShadow = false
	claw.Position = position

	local far = Instance.new("Attachment")
	far.Parent = claw
	local near = from
	if not near then
		near = Instance.new("Attachment")
		near.Name = "RopeAttachment"
		near.Parent = hand
	end

	local beam = Instance.new("Beam")
	beam.Attachment0 = near
	beam.Attachment1 = far
	beam.Width0 = 0.12
	beam.Width1 = 0.16
	beam.FaceCamera = true
	beam.LightEmission = 0.7
	beam.Color = ColorSequence.new(COLOR)
	beam.Transparency = NumberSequence.new(0)
	beam.Segments = 1
	beam.CurveSize0 = 0
	beam.CurveSize1 = 0
	beam.Parent = claw

	claw.Parent = Workspace
	return setmetatable({ _claw = claw, _near = if from then nil else near }, Rope)
end

function Rope:Destroy()
	self._claw:Destroy()
	if self._near then
		self._near:Destroy()
	end
end

return Rope
