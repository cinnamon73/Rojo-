--!strict
--[[
	DeathController — dying.

	The body of your class falls on its back where you stood, your gun beside it, and the
	view climbs out of it to look down on you from above, slowly further and slowly round,
	until you respawn. Everyone else sees the body fall too.

	The dead character itself is only hidden: Roblox lets it go limp, and a class body does
	not follow that. What lies there is a copy, moved by Fallen. Someone with no class body
	is left as Roblox has them, and still gets the view.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")
local ClassBody = require(Modules.ClassBody)
local ClassBodyConfig = require(Config.ClassBodyConfig)
local Create = require(Modules.UI.Create)
local Fallen = require(Modules.Fallen)
local GameConfig = require(Config.GameConfig)
local GunMeshes = require(Modules.GunMeshes)
local RunPhase = require(Modules.RunPhase)
local SunPath = require(Modules.SunPath)
local Theme = require(Modules.UI.Theme)
local VFX = require(Modules.VFX)

local CameraController = require(script.Parent.CameraController)

local DeathController = {}

local player = Players.LocalPlayer

-- The view: how far off it is at first and at the end, in studs, and how steeply it looks down.
local NEAR, FAR, STEEP = 9, 20, 84
local WIDE = 62 -- its field of view
local RISE, DRIFT = 1.1, 5.5 -- seconds to get above you, and then to go on climbing
local SWING, TURNING = 110, 6 -- degrees it goes round as it rises, and then every second
local LOWEST = 4 -- however low the ceiling
local GRAVITY = 110 -- for a body that died in the air
local DEEPEST = 200 -- no ground within this, and there is nothing to lie on
local CROUCHED = 0.52 -- how far into the fall someone is who was down already
local GUN = CFrame.new(2.3, 0.15, 2.1) * CFrame.Angles(0, math.rad(28), 0) * CFrame.Angles(0, 0, math.rad(-90))

type Body = {
	Character: Model, Class: string?, Figure: ClassBody.Figure?, Gun: { { Part: BasePart, Offset: CFrame } },
	Floor: CFrame, -- the ground under them, facing the way they did
	Slope: CFrame, Lift: number, Hips: number, Began: number, Early: number, Still: boolean, Landed: boolean,
}
local bodies: { [Model]: Body } = {}
local upAt: { [Model]: number } = {} -- when someone last stopped being down
local folder: Folder
local own: Body? = nil
local words: CanvasGroup
local count: TextLabel
local drained: ColorCorrectionEffect
local diedAt = 0

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function still(part: BasePart)
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
end

--[[ A copy of the class they wore, and its gun. Nil if it has not all been uploaded. ]]
local function dress(body: Body)
	local class = body.Class
	local model = ClassBody.Find(ReplicatedStorage, class)
	if not class or not model then
		return
	end
	local figure = ClassBody.Figure(model, 1)
	figure.Model.Name = "Fallen"
	for _, part in ipairs(figure.Model:GetDescendants()) do
		if part:IsA("BasePart") then
			still(part)
		end
	end
	local hold = ClassBodyConfig.Stands[class]
	if hold and GunMeshes.Has(hold.Gun) then
		for _, piece in ipairs(GunMeshes.Copy(hold.Gun, hold.GunSize, CFrame.identity)) do
			table.insert(body.Gun, { Part = piece, Offset = piece.CFrame })
			still(piece)
			piece.Parent = figure.Model
		end
	end
	body.Figure = figure
	body.Hips = ClassBody.Joint(class, "LowerTorso").Y
end

--[[ Draws a body as it is `t` seconds after it began to fall. ]]
local function pose(body: Body, t: number)
	local figure, class = body.Figure, body.Class
	if not figure or not class then
		return
	end
	local lift = math.max(body.Lift - GRAVITY * t * t / 2, 0)
	local floor = (body.Floor + Vector3.new(0, lift, 0)) * CFrame.identity:Lerp(body.Slope, smooth(t / Fallen.Seconds))
	local hips, turns = Fallen.At(class, body.Hips, t + body.Early)
	local joints = ClassBody.Lay(class, floor * hips, turns)
	local moved, places = {}, {}
	local skin = figure.Skin
	if skin then
		skin.CFrame = floor * hips * CFrame.new((skin:GetAttribute("Offset") :: Vector3) - ClassBody.Joint(class, "LowerTorso"))
		ClassBody.Bend(skin, figure.Bones, joints)
	end
	for _, piece in ipairs(figure.Pieces) do
		table.insert(moved, piece.Part)
		table.insert(places, joints[piece.Limb] * piece.Offset)
	end
	local grip = (joints.RightHand * CFrame.new(ClassBodyConfig.Fist)):Lerp(floor * GUN, smooth((t + body.Early) / (Fallen.Seconds * 0.85)))
	for _, piece in ipairs(body.Gun) do
		table.insert(moved, piece.Part)
		table.insert(places, grip * piece.Offset)
	end
	Workspace:BulkMoveTo(moved, places, Enum.BulkMoveMode.FireCFrameChanged)
end

local function hide(character: Model, how: number)
	for _, part in ipairs(character:GetDescendants()) do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			part.LocalTransparencyModifier = how
		end
	end
end

local function drop(body: Body)
	bodies[body.Character] = nil
	if body.Figure then
		body.Figure.Model:Destroy()
	end
end

--[[ Leaves, roofs and branches all get in the way of a view, solid or not. ]]
local function overhead(): RaycastParams
	local params = SunPath.Solid()
	params.RespectCanCollide = false
	local through = params.FilterDescendantsInstances
	table.insert(through, folder)
	params.FilterDescendantsInstances = through
	return params
end

local function watch(body: Body)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye, look = camera.CFrame.Position, camera.CFrame.LookVector
	local yaw, pitch = math.atan2(-look.X, -look.Z), math.deg(math.asin(math.clamp(look.Y, -1, 1)))
	local clear = overhead()
	local room = FAR
	own = body
	diedAt = os.clock()
	CameraController.Watch(function(dt)
		local t = os.clock() - diedAt
		-- The middle of someone lying there, feet to head.
		local middle = (body.Floor * CFrame.new(0, 0.5 + math.max(body.Lift - GRAVITY * t * t / 2, 0), 1.6 * smooth(t / Fallen.Seconds))).Position
		local turned = math.rad(SWING * smooth(t / 2.4) + TURNING * t)
		local down = pitch + (-STEEP - pitch) * smooth(t / 0.8)
		local way = CFrame.Angles(0, yaw + turned, 0) * CFrame.Angles(math.rad(down), 0, 0)
		local hit = Workspace:Raycast(middle, -way.LookVector * (FAR + 1), clear)
		local most = if hit and t > 0.5 then math.max(hit.Distance - 1, LOWEST) else FAR
		room += (most - room) * (1 - math.exp(-8 * dt))
		local off = NEAR * smooth(t / RISE) + (FAR - NEAR) * smooth((t - RISE * 0.6) / DRIFT)
		local goal = middle - way.LookVector * math.min(off, room)
		local at = eye:Lerp(goal, smooth(t / 0.75))
		local figure = body.Figure
		if figure then
			-- The view starts inside their head.
			local near = (at - middle).Magnitude < 3.2 and t < 0.5
			for _, part in ipairs(figure.Model:GetChildren()) do
				if part:IsA("BasePart") then
					part.LocalTransparencyModifier = if near then 1 else 0
				end
			end
		else
			hide(body.Character, 0)
		end
		return way + at, WIDE
	end)
	drained.Enabled = true
	drained.Saturation, drained.Brightness, drained.Contrast = 0, 0, 0
	TweenService:Create(drained, TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
		Saturation = -0.55, Brightness = -0.05, Contrast = 0.12,
	}):Play()
end

local function unwatch()
	if own then
		own = nil
		CameraController.Watch(nil)
		drained.Enabled = false
		words.Visible = false
	end
end

local function fell(who: Player, character: Model)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if bodies[character] or not root or not humanoid or who.Character ~= character then
		return
	end
	local ground = Workspace:Raycast(root.Position + Vector3.new(0, 1, 0), Vector3.new(0, -DEEPEST, 0), SunPath.Solid())
	if not ground then
		return -- out of the world
	end
	local look = root.CFrame.LookVector
	local level = Vector3.new(look.X, 0, look.Z)
	level = if level.Magnitude > 0.01 then level.Unit else -Vector3.zAxis
	local floor = CFrame.lookAt(ground.Position, ground.Position + level)
	-- On a slope it lies along it, unless that is nearly a wall.
	local up = floor:VectorToObjectSpace(ground.Normal)
	local slope = if up.Y > 0.75 and up.Y < 0.9999
		then CFrame.fromAxisAngle(Vector3.yAxis:Cross(up).Unit, math.acos(up.Y)) else CFrame.identity
	local worn = character:FindFirstChild("ClassBody")
	local body: Body = {
		Character = character, Class = worn and worn:GetAttribute("Class") :: string?, Figure = nil, Gun = {},
		Floor = floor, Slope = slope,
		Lift = math.max(root.Position.Y - humanoid.HipHeight - root.Size.Y / 2 - ground.Position.Y, 0),
		Hips = 2, Began = os.clock(), Early = 0, Still = false, Landed = false,
	}
	if os.clock() - (upAt[character] or -10) < 0.5 then
		body.Early = CROUCHED
		body.Lift = 0
	end
	dress(body)
	bodies[character] = body
	if body.Figure then
		hide(character, 1)
		pose(body, 0)
		body.Figure.Model.Parent = folder
	end
	if who == player then
		watch(body)
	end
end

local function step()
	local now = os.clock()
	for character, body in pairs(bodies) do
		if not character.Parent then
			drop(body)
		elseif not body.Still then
			local t = now - body.Began
			pose(body, t)
			if not body.Landed and t + body.Early >= Fallen.Seconds * 0.75 and body.Lift <= GRAVITY * t * t / 2 then
				body.Landed = true
				local part = body.Figure and body.Figure.Model:FindFirstChildWhichIsA("BasePart")
				if part then
					VFX.Sound("Thud", part)
				end
			end
			-- Lying still, it costs nothing at all.
			body.Still = body.Landed and t + body.Early >= Fallen.Seconds
		end
	end
	local body = own
	if not body then
		return
	end
	if player.Character ~= body.Character or not body.Character.Parent then
		unwatch()
		return
	end
	local t = now - diedAt
	local left = math.max(math.ceil(GameConfig.Movement.RespawnSeconds - t), 0)
	words.Visible = RunPhase.Of(player) ~= "Ended"
	words.GroupTransparency = 1 - smooth((t - 0.9) / 0.6)
	count.Text = if left > 0 then string.format("Back in %d", left) else ""
end

local function follow(who: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 20) :: Humanoid?
	if not humanoid then
		return
	end
	character:GetAttributeChangedSignal("Downed"):Connect(function()
		if not character:GetAttribute("Downed") then
			upAt[character] = os.clock()
		end
	end)
	character.Destroying:Connect(function()
		upAt[character] = nil
	end)
	humanoid.Died:Connect(function()
		fell(who, character)
	end)
end

local function know(who: Player)
	who.CharacterAdded:Connect(function(character)
		if who == player then
			unwatch()
		end
		follow(who, character)
	end)
	if who.Character then
		task.spawn(follow, who, who.Character)
	end
end

local started = false

function DeathController.Start()
	if started then
		return
	end
	started = true
	folder = Instance.new("Folder")
	folder.Name = "FallenPlayers"
	folder.Parent = Workspace

	drained = Instance.new("ColorCorrectionEffect")
	drained.Name = "Dead"
	drained.Enabled = false
	drained.Parent = Lighting

	local gui = Create.new("ScreenGui", { Name = "DeathHud", ResetOnSpawn = false, IgnoreGuiInset = true }) :: ScreenGui
	words = Create.new("CanvasGroup", {
		Name = "Words", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(420, 96), Position = UDim2.fromScale(0.5, 0.7),
		BackgroundTransparency = 1, Visible = false, Parent = gui,
	}) :: CanvasGroup
	local function line(name: string, y: number, size: number, color: Color3): TextLabel
		return Create.Label("", {
			Name = name, Size = UDim2.new(1, 0, 0, size + 8), Position = UDim2.fromOffset(0, y), TextSize = size, Font = Theme.Worn.Font,
			TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = color, TextStrokeTransparency = 0.4, Parent = words,
		})
	end
	line("Title", 0, 46, Theme.Worn.Bright).Text = "You fell"
	count = line("Count", 58, 24, Theme.Worn.Dim)
	gui.Parent = player:WaitForChild("PlayerGui")

	for _, who in ipairs(Players:GetPlayers()) do
		know(who)
	end
	Players.PlayerAdded:Connect(know)
	RunService.RenderStepped:Connect(step)
end

return DeathController
