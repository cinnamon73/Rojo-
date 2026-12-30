--!strict
--[[
	GunModels — a gun as a Tool, built by the server.

	Convention, and the reason it needs no per-gun grip numbers: the Handle is
	where the hand goes, the barrel runs along -Z and up is +Y. That is how
	Roblox's own hold pose presents a Tool. HOLD is where on it the fist closes.

	The server's version carries the attachments and a plain stand-in body. Each
	client replaces the body with the sculpted one; see GunMeshes.

	  Muzzle    where tracers and the flash come from
	  LeftGrip  where the left hand goes on a two-handed gun
]]

local GunConfig = require(script.Parent.Parent.Config.GunConfig)
local Data = script.Parent:WaitForChild("GunInfo")

local GunModels = {}

-- The middle of a gun's handle from its origin, which is up where the thumb goes. A
-- hand closes round this.
GunModels.HOLD = Vector3.new(0, -0.38, 0.12)

local function plain(part: BasePart, tool: Tool)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	part.Parent = tool
end

function GunModels.Build(gunId: string, element: string?): Tool?
	local gun = GunConfig.Get(gunId)
	if not gun then
		return nil
	end
	local info = require(Data:FindFirstChild(GunConfig.BodyOf(gunId))) :: any

	local tool = Instance.new("Tool")
	tool.Name = gun.Name
	tool.CanBeDropped = false
	tool.ManualActivationOnly = true
	tool.RequiresHandle = true
	tool.Grip = CFrame.new(GunModels.HOLD * gun.Size)
	tool:SetAttribute("GunId", gunId)
	tool:SetAttribute("Element", element)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.2, 0.6, 0.3)
	handle.Transparency = 1
	plain(handle, tool)

	local function mark(name: string, at: Vector3)
		local attachment = Instance.new("Attachment")
		attachment.Name = name
		attachment.Position = at * gun.Size
		attachment.Parent = handle
	end
	mark("Muzzle", info.Muzzle)
	if info.LeftGrip then
		mark("LeftGrip", info.LeftGrip)
	end

	local muzzle: Vector3 = info.Muzzle * gun.Size
	local body = Instance.new("Part")
	body.Name = "StandIn"
	body.Size = Vector3.new(0.24, 0.32, -muzzle.Z)
	body.Color = Color3.fromRGB(58, 62, 72)
	body.Material = Enum.Material.Metal
	local weld = Instance.new("Weld")
	weld.C0 = CFrame.new(0, muzzle.Y, muzzle.Z / 2)
	weld.Part0 = handle
	weld.Part1 = body
	weld.Parent = body
	plain(body, tool)

	return tool
end

return GunModels
