--!strict
--[[
	PartPool — plain glowing pieces for effects, kept and used again.

	Making a part and throwing it away costs far more than moving one, and a busy wave
	does it hundreds of times a second. Nothing here is ever taken out of the world: a
	piece that is not in use waits far below it.

	Take one, move it, and Give it back, now or in so many seconds. Whatever was put
	inside it meanwhile is destroyed, except for children named "Keep".
]]

local Workspace = game:GetService("Workspace")

local PartPool = {}

local STORAGE = CFrame.new(0, -480, 0)
-- Nobody gets a piece this soon after it came back: a tween may be on its last frame.
local REST = 0.1
-- More than this many of a kind waiting, and the rest are thrown away after all.
local MOST = 400

export type Kind = "Block" | "Ball" | "Cylinder" | "Wedge" | "Burst"

-- The ones waiting, longest first. `From` is where the first is, so taking one is cheap.
type Line = { Parts: { BasePart }, Since: { number }, From: number, To: number }
local lines: { [string]: Line } = {}
local kinds: { [BasePart]: string } = {}
local folder: Folder? = nil

local function lineOf(kind: string): Line
	local line = lines[kind]
	if not line then
		line = { Parts = {}, Since = {}, From = 1, To = 0 }
		lines[kind] = line
	end
	return line
end

local function make(kind: string): BasePart
	local home = folder
	if not home then
		home = Instance.new("Folder")
		home.Name = "Effects"
		home.Parent = Workspace
		folder = home
	end
	local part: BasePart
	if kind == "Wedge" then
		part = Instance.new("WedgePart")
	else
		local plain = Instance.new("Part")
		plain.Shape = if kind == "Ball" or kind == "Burst" then Enum.PartType.Ball
			elseif kind == "Cylinder" then Enum.PartType.Cylinder else Enum.PartType.Block
		part = plain
	end
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CFrame = STORAGE
	part.Parent = home
	kinds[part] = kind
	return part
end

function PartPool.Take(kind: Kind, size: Vector3, color: Color3, clear: number?): BasePart
	local line = lineOf(kind)
	local part: BasePart
	if line.From <= line.To and os.clock() - line.Since[line.From] >= REST then
		part = line.Parts[line.From]
		line.Parts[line.From], line.Since[line.From] = nil :: any, nil :: any
		line.From += 1
	else
		part = make(kind)
	end
	part.Size = size
	part.Color = color
	part.Transparency = clear or 0
	return part
end

local function give(part: BasePart)
	local kind = kinds[part]
	if not kind or not part.Parent then
		return
	end
	for _, child in ipairs(part:GetChildren()) do
		if child.Name ~= "Keep" then
			child:Destroy()
		end
	end
	part.Name = "Spare"
	part.CFrame = STORAGE
	local line = lineOf(kind)
	if line.To - line.From + 1 >= MOST then
		kinds[part] = nil
		part:Destroy()
		return
	end
	line.To += 1
	line.Parts[line.To], line.Since[line.To] = part, os.clock()
end

function PartPool.Give(part: BasePart, after: number?)
	if after and after > 0 then
		task.delay(after, give, part)
	else
		give(part)
	end
end

return PartPool
