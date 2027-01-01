--!strict
--[[
	UltFX — what bursts out of someone as they use their class's F, for everyone to see.

	  Jester       a storm of cards, all backs: what is on them is for the one who threw them
	  BloodKnight  bats
	  Warlock      eyes that open in the air and look at them
	  Sheriff      six rounds that circle and slam home
	  Gunner       a fountain of brass
	The Zealot's is SunfallFX. Everything here is made of parts and gone in two seconds.
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local UltFX = {}

local DARK = Color3.fromRGB(16, 12, 20)
local HIDE = Color3.fromRGB(120, 16, 32) -- a bat's
local BRASS = Color3.fromRGB(236, 176, 74)

type Piece = { Part: BasePart, Offset: CFrame }
-- One thing flying about. Move gives its place, `t` of the way through, and may change it.
type Thing = { Pieces: { Piece }, Move: (t: number, seconds: number) -> CFrame }

local function part(class: string, size: Vector3, color: Color3, glow: boolean?): any
	local made = Instance.new(class) :: any
	made.Name = "Ult"
	made.Size = size
	made.Color = color
	made.Material = if glow then Enum.Material.Neon else Enum.Material.SmoothPlastic
	made.Anchored = true
	made.CanCollide = false
	made.CanQuery = false
	made.CanTouch = false
	made.CastShadow = false
	return made
end

--[[ An egg of any proportions. Its size can be changed as it goes. ]]
local function egg(size: Vector3, color: Color3, glow: boolean?): any
	local made = part("Part", size, color, glow)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = made
	return made
end

local function fly(things: { Thing }, seconds: number)
	local holder = Instance.new("Model")
	holder.Name = "Ult"
	for _, thing in ipairs(things) do
		for _, piece in ipairs(thing.Pieces) do
			piece.Part.Parent = holder
		end
	end
	local began = os.clock()
	local function place()
		local t = math.min((os.clock() - began) / seconds, 1)
		local parts: { BasePart }, places: { CFrame } = {}, {}
		for _, thing in ipairs(things) do
			local at = thing.Move(t, t * seconds)
			for _, piece in ipairs(thing.Pieces) do
				table.insert(parts, piece.Part)
				table.insert(places, at * piece.Offset)
				if t > 0.8 then
					piece.Part.Transparency = (t - 0.8) / 0.2
				end
			end
		end
		Workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
		return t
	end
	place()
	holder.Parent = Workspace
	local moving: RBXScriptConnection
	moving = RunService.RenderStepped:Connect(function()
		if place() >= 1 then
			moving:Disconnect()
			holder:Destroy()
		end
	end)
end

local bursts: { [string]: (at: CFrame, color: Color3) -> ({ Thing }, number) } = {}

function bursts.Jester(at, color)
	local things = {}
	for i = 1, 26 do
		local other = if i % 2 == 0 then color else Color3.fromRGB(244, 72, 150)
		local edge = part("Part", Vector3.new(1.9, 2.7, 0.06), other, true)
		local back = part("Part", Vector3.new(1.66, 2.46, 0.1), DARK)
		-- A grin, on both sides. Never suits or numbers: these are not for playing with.
		local pieces: { Piece } = { { Part = edge, Offset = CFrame.identity }, { Part = back, Offset = CFrame.identity } }
		for side = -1, 1, 2 do
			table.insert(pieces, { Part = part("Part", Vector3.new(0.52, 0.24, 0.14), other, true), Offset = CFrame.new(side * 0.4, 0.34, 0) * CFrame.Angles(0, 0, side * 0.5) })
			table.insert(pieces, { Part = part("Part", Vector3.new(0.72, 0.2, 0.14), other, true), Offset = CFrame.new(side * 0.44, -0.26, 0) * CFrame.Angles(0, 0, side * 0.95) })
		end
		table.insert(pieces, { Part = part("Part", Vector3.new(0.62, 0.2, 0.14), other, true), Offset = CFrame.new(0, -0.52, 0) })
		local a, spin, tall = i * 2.4, 6 + i % 5 * 2, i % 7 * 0.9 - 2
		table.insert(things, {
			Pieces = pieces,
			Move = function(t)
				local turn = a + t * 4.5
				local out = 4 + 24 * t ^ 1.3
				return at * CFrame.new(math.cos(turn) * out, tall + 7 * t, math.sin(turn) * out) * CFrame.Angles(t * spin + i, -turn, t * spin * 0.6)
			end,
		})
	end
	return things, 1.6
end

function bursts.BloodKnight(at, color)
	local things = {}
	for i = 1, 18 do
		local body = egg(Vector3.new(0.5, 0.5, 1), HIDE)
		local eyes = part("Part", Vector3.new(0.3, 0.08, 0.1), color, true)
		-- A wing is two wedges, lying flat: the near one and the tip.
		local pieces: { Piece } = { { Part = body, Offset = CFrame.identity }, { Part = eyes, Offset = CFrame.new(0, 0.08, -0.48) } }
		local wings = {}
		for side = -1, 1, 2 do
			table.insert(pieces, { Part = part("WedgePart", Vector3.new(0.14, 0.5, 0.26), HIDE), Offset = CFrame.new(side * 0.17, 0.38, -0.25) })
		end
		for side = -1, 1, 2 do
			local near = part("WedgePart", Vector3.new(0.08, 1.1, 1.3), HIDE)
			local tip = part("WedgePart", Vector3.new(0.08, 1.3, 1), HIDE)
			local one, two = { Part = near, Offset = CFrame.identity }, { Part = tip, Offset = CFrame.identity }
			table.insert(pieces, one)
			table.insert(pieces, two)
			table.insert(wings, { Side = side, Near = one, Tip = two })
		end
		local a, rise, pace = i * 2.4, 2 + i % 6 * 2.2, 16 + i % 4 * 5
		table.insert(things, {
			Pieces = pieces,
			Move = function(t, now)
				local flap = math.sin(now * 24 + i) * 0.9
				for _, wing in ipairs(wings) do
					local root = CFrame.Angles(0, 0, wing.Side * flap) * CFrame.new(wing.Side * 0.7, 0, 0)
					-- Root against the body, straight edge in front.
					local flat = CFrame.Angles(0, 0, -wing.Side * math.pi / 2) * CFrame.Angles(0, math.pi, 0)
					wing.Near.Offset = root * flat
					wing.Tip.Offset = root * CFrame.new(wing.Side * 0.5, 0, 0) * CFrame.Angles(0, 0, -wing.Side * flap * 0.7) * CFrame.new(wing.Side * 0.62, 0, -0.15) * flat
				end
				local function spot(k: number): Vector3
					local turn = a + k * 1.6
					local out = 5 + pace * k ^ 1.2 * 1.4
					return (at * CFrame.new(math.cos(turn) * out, rise * k * 1.6 + math.sin(k * 9 + i) * 0.7, math.sin(turn) * out)).Position
				end
				local here = spot(t)
				return CFrame.lookAt(here, spot(t + 0.03))
			end,
		})
	end
	return things, 1.8
end

function bursts.Warlock(at, color)
	local things = {}
	for i = 1, 13 do
		local size = 1.3 + i % 4 * 0.5
		local rim = egg(Vector3.new(size * 1.25, 0.1, 0.3), DARK)
		local white = egg(Vector3.new(size, 0.1, 0.5), Color3.fromRGB(238, 226, 255), true)
		local iris = egg(Vector3.new(size * 0.42, 0.1, 0.6), color, true)
		local slit = egg(Vector3.new(size * 0.13, 0.1, 0.7), DARK)
		local a = i * 2.4
		local spot = (at * CFrame.new(math.cos(a) * (8 + i % 3 * 3), 0.5 + i % 6 * 1.5, math.sin(a) * (8 + i % 3 * 3))).Position
		local late = i % 5 * 0.05
		table.insert(things, {
			Pieces = { { Part = rim, Offset = CFrame.new(0, 0, 0.12) }, { Part = white, Offset = CFrame.identity }, { Part = iris, Offset = CFrame.identity }, { Part = slit, Offset = CFrame.identity } },
			Move = function(t)
				-- Wide open at once, one blink, and shut.
				local open = math.clamp((t - late) / 0.07, 0, 1) * math.clamp((0.97 - t) / 0.08, 0, 1)
				open *= math.clamp(math.abs(t - 0.6 - late) / 0.05, 0.05, 1)
				rim.Size = Vector3.new(size * 1.25, size * 0.95 * open + 0.06, 0.3)
				white.Size = Vector3.new(size, size * 0.7 * open + 0.04, 0.5)
				iris.Size = Vector3.new(size * 0.42, size * 0.62 * open + 0.02, 0.6)
				slit.Size = Vector3.new(size * 0.13, size * 0.5 * open + 0.02, 0.7)
				return CFrame.lookAt(spot, at.Position + Vector3.new(0, 1.5, 0))
			end,
		})
	end
	return things, 1.7
end

function bursts.Sheriff(at, color)
	local things = {}
	for i = 1, 6 do
		local case = part("Part", Vector3.new(1.5, 0.62, 0.62), BRASS)
		case.Shape = Enum.PartType.Cylinder
		local tip = part("Part", Vector3.new(0.6, 0.6, 0.6), color, true)
		tip.Shape = Enum.PartType.Ball
		table.insert(things, {
			Pieces = { { Part = case, Offset = CFrame.Angles(0, math.pi / 2, 0) }, { Part = tip, Offset = CFrame.new(0, 0, -0.75) } },
			Move = function(t)
				-- Round the line of fire as in a cylinder, then home, all at once.
				local turn = i * math.pi / 3 + 7 * t
				local shut = math.clamp((t - 0.55) / 0.2, 0, 1) ^ 2
				return at * CFrame.new(math.cos(turn) * 2.6 * (1 - shut), 1 + math.sin(turn) * 2.6 * (1 - shut), -7 - 26 * math.max(t - 0.75, 0))
			end,
		})
	end
	return things, 0.75
end

function bursts.Gunner(at)
	local things = {}
	for i = 1, 40 do
		local case = part("Part", Vector3.new(0.62, 0.2, 0.2), BRASS)
		case.Shape = Enum.PartType.Cylinder
		local side = if i % 2 == 0 then 1 else -1
		local way = Vector3.new(side * (6 + math.random() * 12), 12 + math.random() * 14, -10 + math.random() * 14)
		local late, spin = (i // 4) * 0.045, 8 + math.random() * 12
		table.insert(things, {
			Pieces = { { Part = case, Offset = CFrame.identity } },
			Move = function(_, now)
				local s = math.max(now - late, 0)
				return at * CFrame.new(way * s + Vector3.new(side * 2.4, -24 * s * s - 0.8, -4)) * CFrame.Angles(s * spin, s * spin * 0.7, i)
			end,
		})
	end
	return things, 1.3
end

--[[ `class` bursts out of someone standing at `at`, facing the way they face. ]]
function UltFX.Burst(class: string, at: CFrame, color: Color3)
	local make = bursts[class]
	if make then
		local things, seconds = make(at, color)
		fly(things, seconds)
	end
end

return UltFX
