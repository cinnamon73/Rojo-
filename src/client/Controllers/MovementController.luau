--!strict
--[[
	MovementController — running, air control, air jumps, the grapple and the dash.

	Roblox's Humanoid drags you back to WalkSpeed the moment you go faster than
	it, which kills all momentum. So horizontal speed is driven from here with a
	LinearVelocity constraint, using the rules in Modules/MoveMath. The Humanoid
	still does everything it is good at: standing, slopes, stairs, animation.

	It remembers the speed it asked for and builds on that, because the measured
	one jitters on every kerb and stair. The measured one wins only when the two
	disagree for more than a moment, which means you ran into something.

	The client owns its own movement, as in every Roblox game by default. The
	server is only told where the hook is, so other players can see the rope.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local ClassConfig = require(Config.ClassConfig)
local GameConfig = require(Config.GameConfig)
local MoveMath = require(Modules.MoveMath)
local Remotes = require(Modules.Remotes)
local Rope = require(Modules.Rope)
local VFX = require(Modules.VFX)

local DownController = require(script.Parent.DownController)
local ViewModelController = require(script.Parent.ViewModelController)

local player = Players.LocalPlayer
local move = GameConfig.Movement
local hookConfig = GameConfig.Grapple

local MovementController = {}

type Body = {
	Character: Model,
	Root: BasePart,
	Humanoid: Humanoid,
	Drive: LinearVelocity, -- horizontal, on whenever the player is in control
	Lift: LinearVelocity, -- vertical, on only while on the rope
	AirJumpsUsed: number,
	LandedAt: number,
	WasGrounded: boolean,
	GroundedAt: number, -- last moment on the ground
	JumpedAt: number,
	WantedJumpAt: number, -- a press waiting for the ground
	Velocity: Vector3, -- horizontal, as last asked for
	BlockedFor: number,
	LungeUntil: number?, -- then back to a run, or a leap at someone would fly past them
}

-- Something else has the say over where you are: see Carry.
type Carried = { Where: () -> Vector3?, Stop: () -> (), Last: Vector3? }
type Hook = { Position: Vector3, Rope: number, StartedAt: number, Line: any }

local client: any = nil
local body: Body? = nil
local hook: Hook? = nil
local nextGrappleAt = 0
local carried: Carried? = nil

local LUNGE_SPEED, LUNGE_LEAST = 170, 45
-- Further than this from where you were carried to, and the server has put you elsewhere.
local CARRY_LOST = 120

local DRIVEN_STATES = {
	[Enum.HumanoidStateType.Running] = true,
	[Enum.HumanoidStateType.RunningNoPhysics] = true,
	[Enum.HumanoidStateType.Landed] = true,
	[Enum.HumanoidStateType.Jumping] = true,
	[Enum.HumanoidStateType.Freefall] = true,
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

--[[ Share of speed lost to slime right now. The server sets both attributes. ]]
local function slimed(): number
	local character = player.Character
	local untilTime = character and character:GetAttribute("SlimedUntil")
	if type(untilTime) ~= "number" or Workspace:GetServerTimeNow() >= untilTime then
		return 0
	end
	return math.clamp(((character :: Model):GetAttribute("SlimedSlow") :: number?) or 0, 0, 0.9)
end

--[[ A thumbstick pushed all the way means sprint: a phone has no Shift. ]]
local function pushedFully(): boolean
	local last = UserInputService:GetLastInputType()
	return (last == Enum.UserInputType.Touch or last == Enum.UserInputType.Gamepad1)
		and body ~= nil and body.Humanoid.MoveDirection.Magnitude > 0.95
end

local function topSpeed(): number
	if DownController.IsDown(player.Character) then
		return GameConfig.Down.CrawlSpeed
	end
	local sprinting = not UserInputService:GetFocusedTextBox()
		and (UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
			or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
			or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonL3)
			or pushedFully())
	local speed = move.RunSpeed * client.Stats.MoveSpeed * (1 - slimed())
	return if sprinting then speed * move.SprintMultiplier else speed
end

--========================================================================
-- Grapple
--========================================================================

--[[ What the crosshair would hook onto, or nil. Used by the HUD as well. ]]
function MovementController.FindHook(): Vector3?
	local camera = Workspace.CurrentCamera
	local current = body
	if not camera or not current then
		return nil
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	-- Leaves, enemies and bullets' hitboxes are all non-colliding.
	params.RespectCanCollide = true
	local exclude: { Instance } = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	local enemies = Workspace:FindFirstChild("Horde")
	if enemies then
		table.insert(exclude, enemies)
	end
	params.FilterDescendantsInstances = exclude

	local range = client.Stats.GrappleRange
	-- Start level with the character so the camera's own distance is free.
	local origin = camera.CFrame.Position
	local look = camera.CFrame.LookVector
	local lead = math.max((current.Root.Position - origin):Dot(look), 0)
	local result = Workspace:Raycast(origin + look * lead, look * range, params)
	if result and (result.Position - current.Root.Position).Magnitude > hookConfig.MinRope then
		return result.Position
	end
	return nil
end

function MovementController.IsGrappling(): boolean
	return hook ~= nil
end

--[[ 0 when ready, up to 1 just after letting go. ]]
function MovementController.GrappleCooldown(): number
	local left = nextGrappleAt - os.clock()
	return math.clamp(left / math.max(client.Stats.GrappleCooldown, 0.01), 0, 1)
end

local function release(pop: boolean)
	local current = hook
	if not current then
		return
	end
	hook = nil
	ViewModelController.SetHook(nil)
	current.Line:Destroy()
	nextGrappleAt = os.clock() + client.Stats.GrappleCooldown
	;(Remotes.Get("GrappleRequest") :: RemoteEvent):FireServer(nil)

	local b = body
	if b and b.Root.Parent then
		b.Lift.Enabled = false
		if pop then
			b.Root.AssemblyLinearVelocity += Vector3.new(0, hookConfig.ReleaseLift, 0)
		end
		b.Velocity = flat(b.Root.AssemblyLinearVelocity)
		b.JumpedAt = os.clock()
		-- A swing refreshes air jumps, so hooks and jumps chain together.
		b.AirJumpsUsed = 0
	end
end

--[[ Throws the hook at whatever is under the crosshair. ]]
function MovementController.Hook()
	local b = body
	if not b or hook or carried or os.clock() < nextGrappleAt or b.Humanoid.Health <= 0 or DownController.IsDown(b.Character) then
		return
	end
	local position = MovementController.FindHook()
	if not position then
		return
	end

	local toHook = position - b.Root.Position
	local velocity = b.Root.AssemblyLinearVelocity
	if b.Humanoid.FloorMaterial ~= Enum.Material.Air then
		velocity = flat(velocity) + Vector3.new(0, hookConfig.Lift, 0)
		b.Humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	b.Root.AssemblyLinearVelocity = velocity

	hook = {
		Position = position,
		Rope = toHook.Magnitude,
		StartedAt = os.clock(),
		Line = Rope.new(b.Character, position, ViewModelController.RopeEnd()),
	}
	ViewModelController.SetHook(position)
	VFX.Sound("Grapple", b.Root)
	;(Remotes.Get("GrappleRequest") :: RemoteEvent):FireServer(position)
end

function MovementController.Unhook()
	release(true)
end

--[[ A burst of speed the way you are moving, or looking if you are not. ]]
function MovementController.Dash()
	local b, camera = body, Workspace.CurrentCamera
	if not b or not camera then
		return
	end
	local way = flat(b.Humanoid.MoveDirection)
	if way.Magnitude < 0.1 then
		way = flat(camera.CFrame.LookVector)
	end
	if way.Magnitude < 0.01 then
		return
	end
	local speed = math.max(ClassConfig.DashSpeed, b.Velocity.Magnitude)
	b.Velocity = way.Unit * speed
	b.JumpedAt = os.clock()
	b.WasGrounded = false
	b.BlockedFor = 0
	b.Humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	b.Root.AssemblyLinearVelocity = b.Velocity
		+ Vector3.new(0, math.max(b.Root.AssemblyLinearVelocity.Y, ClassConfig.DashLift), 0)
end

--[[ Straight at a point, to end up `short` of it in `seconds`. ]]
function MovementController.Lunge(at: Vector3, short: number, seconds: number)
	local b = body
	if not b or hook or carried then
		return
	end
	local away = at - b.Root.Position
	local gap = away.Magnitude - short
	if gap < 1.5 then
		return
	end
	local speed = math.clamp(gap / seconds, LUNGE_LEAST, LUNGE_SPEED)
	local way = away.Unit
	local rise = way.Y * speed
	b.Velocity = flat(way) * speed
	b.JumpedAt = os.clock()
	b.WasGrounded = false
	b.BlockedFor = 0
	b.LungeUntil = os.clock() + math.min(gap / speed, seconds)
	b.Humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	b.Root.AssemblyLinearVelocity = b.Velocity
		-- Someone on the same ground is only a hop away.
		+ Vector3.new(0, if math.abs(way.Y * gap) < 5 then math.max(b.Root.AssemblyLinearVelocity.Y, 10) else rise + Workspace.Gravity * seconds / 2, 0)
end

--[[
	Carried along a path instead of moving: `where` is asked for your place every step, until
	it says nil. `stop` is called if something else ends it first, like a respawn.
]]
function MovementController.Carry(where: () -> Vector3?, stop: () -> ()): boolean
	local b = body
	if not b or carried or b.Humanoid.Health <= 0 or DownController.IsDown(b.Character) then
		return false
	end
	release(false)
	b.LungeUntil = nil
	b.Humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	carried = { Where = where, Stop = stop, Last = nil }
	return true
end

function MovementController.IsCarried(): boolean
	return carried ~= nil
end

local function drop()
	local current = carried
	carried = nil
	if current then
		current.Stop()
	end
end

--[[ True while you are being carried. ]]
local function carry(b: Body, now: number): boolean
	local current = carried
	if not current then
		return false
	end
	if current.Last and (b.Root.Position - current.Last).Magnitude > CARRY_LOST then
		b.Lift.Enabled = false
		drop()
		return false
	end
	local at = current.Where()
	b.Velocity = Vector3.zero
	b.Root.AssemblyLinearVelocity = Vector3.zero
	b.JumpedAt = now
	b.WasGrounded = false
	b.AirJumpsUsed = 0
	if not at then
		carried = nil
		b.Lift.Enabled = false
		return false
	end
	current.Last = at
	-- Both hold you still between steps, or you would sag.
	b.Lift.LineVelocity = 0
	b.Lift.Enabled = true
	b.Drive.PlaneVelocity = Vector2.zero
	b.Drive.Enabled = true
	b.Root.CFrame = CFrame.new(at) * b.Root.CFrame.Rotation
	return true
end

--========================================================================
-- Per-frame
--========================================================================

--[[
	Keeps feet on the ground over kerbs, stairs and downhill. At a sprint the
	Humanoid would otherwise fly off each one and fall for a few frames, over
	and over, which is most of what makes fast running feel rough.
	Returns true while the ground is close enough to count as standing on it.
]]
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true

local function followGround(b: Body, state: Enum.HumanoidStateType, now: number): boolean
	local v = b.Root.AssemblyLinearVelocity
	if not b.WasGrounded or now - b.JumpedAt < 0.3 or state == Enum.HumanoidStateType.Jumping or v.Y > 12 then
		return false
	end
	groundParams.FilterDescendantsInstances = { b.Character }
	local standing = b.Humanoid.HipHeight + b.Root.Size.Y / 2
	local hit = Workspace:Raycast(b.Root.Position, Vector3.new(0, -(standing + move.StickDistance), 0), groundParams)
	if not hit or hit.Normal.Y < 0.7 then
		return false
	end
	local gap = math.max(hit.Distance - standing, 0)
	local slope = -flat(v):Dot(hit.Normal) / hit.Normal.Y
	b.Root.AssemblyLinearVelocity = Vector3.new(v.X, math.min(slope, 0) - gap * 14, v.Z)
	if state == Enum.HumanoidStateType.Freefall then
		b.Humanoid:ChangeState(Enum.HumanoidStateType.Running)
	end
	return true
end

local function step(dt: number)
	local b = body
	if not b or not b.Root.Parent then
		return
	end
	local humanoid, root = b.Humanoid, b.Root

	local state = humanoid:GetState()
	if humanoid.Health <= 0 or not DRIVEN_STATES[state] then
		release(false)
		drop()
		b.Lift.Enabled = false
		b.Drive.Enabled = false
		b.Velocity = flat(root.AssemblyLinearVelocity)
		return
	end

	local now = os.clock()
	if carry(b, now) then
		return
	end
	local velocity = root.AssemblyLinearVelocity
	local wish = flat(humanoid.MoveDirection)
	if wish.Magnitude > 1 then
		wish = wish.Unit
	end

	local current = hook
	if current then
		local toHook = current.Position - root.Position
		if MoveMath.Arrived(velocity, toHook, hookConfig) or now - current.StartedAt > hookConfig.MaxSeconds then
			release(true)
			velocity = root.AssemblyLinearVelocity
		else
			local pull = hookConfig.Pull * client.Stats.GrapplePull
			if now - current.StartedAt < hookConfig.SnapSeconds then
				pull += hookConfig.Snap / hookConfig.SnapSeconds
			end
			velocity, current.Rope = MoveMath.Swing(
				velocity, toHook, current.Rope, wish, pull, Workspace.Gravity, dt, hookConfig
			)
			b.Lift.LineVelocity = velocity.Y
			b.Lift.Enabled = true
			b.Drive.PlaneVelocity = Vector2.new(velocity.X, velocity.Z)
			b.Drive.Enabled = true
			b.WasGrounded = false
			return
		end
	end

	local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
		and state ~= Enum.HumanoidStateType.Jumping
		and state ~= Enum.HumanoidStateType.Freefall
	if not grounded and followGround(b, state, now) then
		grounded = true
	end
	if grounded then
		if not b.WasGrounded then
			b.LandedAt = now
			b.AirJumpsUsed = 0
		end
		b.GroundedAt = now
		if now - b.WantedJumpAt < move.BufferSeconds then
			b.WantedJumpAt = 0
			humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
			grounded = false
		end
	end
	b.WasGrounded = grounded

	-- Ran into something? Then what the physics says is the truth.
	local real, asked = flat(velocity), b.Velocity
	if asked.Magnitude > 2 and real:Dot(asked.Unit) < asked.Magnitude * 0.7 then
		b.BlockedFor += dt
		if b.BlockedFor > 0.05 then
			asked = real
		end
	else
		b.BlockedFor = 0
	end

	local top = topSpeed()
	if b.LungeUntil and now >= b.LungeUntil then
		b.LungeUntil = nil
		if asked.Magnitude > top then
			asked = asked.Unit * top
		end
		root.AssemblyLinearVelocity = Vector3.new(asked.X, math.min(velocity.Y, 12), asked.Z)
	end
	local moved = MoveMath.Steer(asked, wish, top, grounded, now - b.LandedAt < move.LandingGrace, dt, move)
	-- Speed above a run normally lasts. In slime it does not, or a sprinter would
	-- hardly notice. In the air it mostly does, so a dash or a hook still escapes.
	if moved.Magnitude > top and (slimed() > 0 or DownController.IsDown(b.Character)) then
		local keep = math.exp(-(if grounded then move.SlimeDrag else move.SlimeAirDrag) * dt)
		moved = moved.Unit * (top + (moved.Magnitude - top) * keep)
	end
	if moved.Magnitude > move.MaxSpeed then
		moved = moved.Unit * move.MaxSpeed
	end

	b.Velocity = moved
	b.Drive.PlaneVelocity = Vector2.new(moved.X, moved.Z)
	b.Drive.Enabled = true
	-- Kept in step so the Humanoid is not pulling the other way, and so the
	-- run animation plays at the speed you are really moving.
	humanoid.WalkSpeed = math.max(top, moved.Magnitude)
end

local function airJump()
	local b = body
	if not b or carried or b.Humanoid.Health <= 0 or DownController.IsDown(b.Character) then
		return
	end
	if hook then
		release(true)
		return
	end
	local now = os.clock()
	if b.WasGrounded or now - b.JumpedAt < 0.12 then
		return -- the Humanoid does this one
	end
	local v = b.Root.AssemblyLinearVelocity
	if now - b.GroundedAt < move.CoyoteSeconds and b.JumpedAt < b.GroundedAt then
		b.JumpedAt = now
		b.Root.AssemblyLinearVelocity = Vector3.new(v.X, math.sqrt(2 * Workspace.Gravity * move.JumpHeight), v.Z)
		return
	end
	if b.AirJumpsUsed >= client.Stats.AirJumps then
		b.WantedJumpAt = now
		return
	end
	b.AirJumpsUsed += 1
	b.JumpedAt = now

	local up = math.sqrt(2 * Workspace.Gravity * move.AirJumpHeight)
	b.Root.AssemblyLinearVelocity = Vector3.new(v.X, math.max(up, v.Y + up * 0.5), v.Z)
	VFX.GroundRing(b.Root.Position - Vector3.new(0, 2.8, 0), Color3.fromRGB(190, 220, 255), 3, 0.3)
end

local function setupCharacter(character: Model)
	release(false)
	drop()
	body = nil

	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not root or not humanoid then
		return
	end

	humanoid.UseJumpPower = false
	humanoid.JumpHeight = move.JumpHeight
	-- Tripping over at speed would throw control away.
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)

	local attachment = Instance.new("Attachment")
	attachment.Name = "DriveAttachment"
	attachment.Parent = root

	local function constraint(name: string): LinearVelocity
		local c = Instance.new("LinearVelocity")
		c.Name = name
		c.Attachment0 = attachment
		c.RelativeTo = Enum.ActuatorRelativeTo.World
		c.ForceLimitsEnabled = true
		-- Strong enough to win against the Humanoid, not strong enough to
		-- push a character through a wall.
		c.MaxForce = root.AssemblyMass * 2500
		c.Enabled = false
		c.Parent = root
		return c
	end

	local drive = constraint("Drive")
	drive.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	drive.PrimaryTangentAxis = Vector3.xAxis
	drive.SecondaryTangentAxis = Vector3.zAxis

	local lift = constraint("Lift")
	lift.VelocityConstraintMode = Enum.VelocityConstraintMode.Line
	lift.LineDirection = Vector3.yAxis

	local b: Body = {
		Character = character,
		Root = root,
		Humanoid = humanoid,
		Drive = drive,
		Lift = lift,
		AirJumpsUsed = 0,
		LandedAt = 0,
		WasGrounded = true,
		GroundedAt = 0,
		JumpedAt = 0,
		WantedJumpAt = 0,
		Velocity = Vector3.zero,
		BlockedFor = 0,
	}
	body = b

	character:GetAttributeChangedSignal("Downed"):Connect(function()
		local down = DownController.IsDown(character)
		if down then
			release(false)
		end
		humanoid.JumpHeight = if down then 0 else move.JumpHeight
	end)
	humanoid.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Jumping then
			b.JumpedAt = os.clock()
		end
	end)
end

local started = false

function MovementController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState

	if player.Character then
		task.spawn(setupCharacter, player.Character)
	end
	player.CharacterAdded:Connect(setupCharacter)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and (input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA) then
			airJump()
		end
	end)
	-- The jump button on a phone is no key. This fires over and over while it is
	-- held, so only the first after a gap is a press.
	local askedAt = 0
	UserInputService.JumpRequest:Connect(function()
		local now = os.clock()
		if now - askedAt > 0.2 and UserInputService:GetLastInputType() == Enum.UserInputType.Touch then
			airJump()
		end
		askedAt = now
	end)

	RunService.PreSimulation:Connect(step)
end

return MovementController
