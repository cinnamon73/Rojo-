--!strict
--[[
	AbilityController — what F does, which depends on your class.

	The Scout's F is the grapple, run by MovementController. The others press it
	once for a burst: magazines filled and better numbers for a few seconds, from
	ClassConfig. The Zealot's is flown by SunfallController, and UltController makes a moment
	of each. It starts here the moment you press, and the server starts its
	own from the same press; the server's is the one that counts.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local ClassConfig = require(Config.ClassConfig)
local SunfallConfig = require(Config.SunfallConfig)
local Modules = ReplicatedStorage:WaitForChild("Modules")
local Remotes = require(Modules.Remotes)
local VFX = require(Modules.VFX)

local DownController = require(script.Parent.DownController)
local GunController = require(script.Parent.GunController)
local MovementController = require(script.Parent.MovementController)
local SunfallController = require(script.Parent.SunfallController)
local UltController = require(script.Parent.UltController)

local player = Players.LocalPlayer

local AbilityController = {}

local client: any = nil
local shownFor = "" -- the run and class the rest of this is about
local readyAt = 0
local startedAt = 0
local cooldown = 1
local uses = 0

local function class(): ClassConfig.Class?
	return ClassConfig.Get(client.Loadout.Class)
end

--[[ How far F has recharged, 0 to 1. ]]
function AbilityController.Charge(): number
	local current = class()
	if current and current.Ability.Id == "Grapple" then
		return 1 - MovementController.GrappleCooldown()
	end
	return math.clamp(1 - (readyAt - os.clock()) / cooldown, 0, 1)
end

--[[ Seconds until F is back. 0 when it is, and for the grapple, which is never long. ]]
function AbilityController.Wait(): number
	local current = class()
	return if current and current.Ability.Id ~= "Grapple" then math.max(readyAt - os.clock(), 0) else 0
end

--[[ How much of the burst is left, 0 to 1. 0 when it is not running. ]]
function AbilityController.Active(): number
	local current = class()
	if not current or not client.Boosted then
		return 0
	end
	return math.clamp(1 - (os.clock() - startedAt) / current.Ability.Seconds, 0, 1)
end

local function use(ability: ClassConfig.Ability)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local now = os.clock()
	if now < readyAt or not root or not humanoid or humanoid.Health <= 0 or DownController.IsDown(character) then
		return
	end
	cooldown = ability.Cooldown / client.Stats.AbilityRecharge
	readyAt = now + cooldown
	startedAt = now
	uses += 1
	local this = uses

	-- Shots already fired must reach the server before the refill does.
	GunController.Flush()
	local remote = Remotes.Get("AbilityRequest") :: RemoteEvent
	remote:FireServer()
	client.SetBoosted(ability.Seconds > 0)
	GunController.Refill()
	if ability.Id == "QuickDraw" then
		MovementController.Dash()
	elseif ability.Id == "Sunfall" then
		SunfallController.Use(root, SunfallConfig.Radius * client.Stats.Reach)
	end
	local current = class() :: ClassConfig.Class
	UltController.Cast(current, root, client.Loadout.Past)
	VFX.GroundRing(root.Position - Vector3.new(0, 2.8, 0), current.Color, 16, 0.5)
	VFX.Sound("Ability", root)

	task.delay(ability.Seconds, function()
		if this == uses then
			client.SetBoosted(false)
		end
	end)
end

local function onLoadout()
	local current = class()
	local now = tostring(client.Loadout.Run) .. (client.Loadout.Class or "")
	if now == shownFor then
		return
	end
	shownFor = now
	readyAt = 0
	uses += 1
	if client.Boosted then
		client.SetBoosted(false)
	end
	UltController.Stop()
	if current then
		ContextActionService:SetTitle("RNGA_Ability", current.Ability.Name)
	end
end

--[[ F goes down, or comes up again. ]]
function AbilityController.Press(down: boolean)
	local current = class()
	if current and current.Ability.Id == "Grapple" then
		if down then
			MovementController.Hook()
		else
			MovementController.Unhook()
		end
	elseif current and down then
		use(current.Ability)
	end
end

local started = false

function AbilityController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState

	ContextActionService:BindAction("RNGA_Ability", function(_, state)
		AbilityController.Press(state == Enum.UserInputState.Begin)
		return Enum.ContextActionResult.Sink
	end, true, Enum.KeyCode.F, Enum.KeyCode.ButtonL1)

	client.LoadoutChanged:Connect(onLoadout)
	onLoadout()
end

return AbilityController
