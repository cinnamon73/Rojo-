--!strict
--[[
	FXController — draws what OTHER players and the server are doing.

	The server announces tiny events on the FXEvent bus and every client renders
	them itself. A player's own shots and rope are drawn immediately by
	GunController and MovementController, so the server never echoes those back.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local ElementConfig = require(Config.ElementConfig)
local GunConfig = require(Config.GunConfig)
local GunMeshes = require(Modules.GunMeshes)
local Logger = require(Modules.Logger)
local Remotes = require(Modules.Remotes)
local Rope = require(Modules.Rope)
local VFX = require(Modules.VFX)

local MeleeController = require(script.Parent.MeleeController)
local RigController = require(script.Parent.RigController)
local SunfallController = require(script.Parent.SunfallController)

local log = Logger.new("FXController")

local FXController = {}

local ropes: { [number]: any } = {}

local function characterOf(userId: any): Model?
	local player = Players:GetPlayerByUserId(tonumber(userId) or 0)
	return player and player.Character
end

local function dropRope(userId: number)
	local rope = ropes[userId]
	if rope then
		ropes[userId] = nil
		rope:Destroy()
	end
end

local handlers: { [string]: (any) -> () } = {}

-- Someone with eight guns makes a lot of these; past this many a frame, nobody
-- can tell one more from none.
local MAX_STREAKS = 14

handlers.Shots = function(payload)
	local character = characterOf(payload.UserId)
	if not character or type(payload.Shots) ~= "table" then
		return
	end
	local tool = character:FindFirstChildOfClass("Tool")
	local handle = tool and tool:FindFirstChild("Handle")
	local muzzle = handle and handle:FindFirstChild("Muzzle")
	local from = if muzzle then (muzzle :: Attachment).WorldPosition else character:GetPivot().Position
	local drawn = 0
	local loudest: any = nil
	for _, shot in ipairs(payload.Shots) do
		local gun = GunConfig.Get(shot.Gun)
		if gun and gun.Melee then
			MeleeController.Seen(character, shot.Swing == 2, shot.Element, shot.Ends)
		elseif gun then
			-- Out of the gun that fired, wherever they carry it.
			local barrel = RigController.Fire(payload.UserId, shot.Gun) or from
			if barrel ~= from then
				VFX.MuzzleFlash(barrel, gun.Color, 0.5)
			end
			for _, finish in ipairs(shot.Ends) do
				if drawn < MAX_STREAKS then
					drawn += 1
					VFX.Shot(gun.Look, barrel, finish, GunConfig.ColorOf(gun.Id, shot.Element))
				end
			end
			if not loudest or gun.Sound[2] > loudest.Sound[2] then
				loudest = gun
			end
		end
	end
	if loudest then
		VFX.MuzzleFlash(from, loudest.Color, 0.6)
		VFX.Sound("Shot", handle or character.PrimaryPart or character, loudest.Sound)
	end
end

handlers.Grapple = function(payload)
	local userId = tonumber(payload.UserId) or 0
	dropRope(userId)
	local character = characterOf(userId)
	if character and typeof(payload.Pos) == "Vector3" then
		ropes[userId] = Rope.new(character, payload.Pos)
	end
end

handlers.Blast = function(payload)
	if typeof(payload.Pos) == "Vector3" then
		local element = ElementConfig.Get(payload.Element)
		VFX.Blast(payload.Pos, tonumber(payload.Radius) or 10, element and element.Color)
	end
end

-- What an axe knocked back, a bullet that bounced, or a dart that split. Anything else is a shock.
local JUMPS = { Ember = Color3.fromRGB(255, 134, 40), Bullet = Color3.fromRGB(255, 224, 150), Arcane = ElementConfig.Arcane.Color }

handlers.Zaps = function(payload)
	local color = JUMPS[payload.Look] or (ElementConfig.Get("Shock") :: ElementConfig.Element).Color
	for _, path in ipairs(payload.Paths) do
		VFX.Zap(path, color)
	end
end

-- A Warlock's Blizzard, every time it bites, and each bolt of their Tempest.
handlers.Blizzard = function(payload)
	if typeof(payload.Pos) == "Vector3" then
		local color = (ElementConfig.Get("Frost") :: ElementConfig.Element).Color
		VFX.GroundRing(payload.Pos - Vector3.new(0, 2.8, 0), color, tonumber(payload.Radius) or 30, 0.7)
	end
end

handlers.Strike = function(payload)
	if typeof(payload.Pos) == "Vector3" then
		VFX.Shot("Bolt", payload.Pos + Vector3.new(0, 46, 0), payload.Pos, (ElementConfig.Get("Shock") :: ElementConfig.Element).Color)
	end
end

handlers.Sunfall = SunfallController.Seen
handlers.Ignite = MeleeController.Ignite

handlers.Scorch = function(payload)
	if typeof(payload.Pos) == "Vector3" then
		VFX.Scorch(payload.Pos, tonumber(payload.Radius) or 7, tonumber(payload.Seconds) or 4)
	end
end

--[[ Gives every gun in anyone's hands its sculpted body. ]]
local function dressGuns()
	local function dress(tool: Instance)
		-- Your own is hidden in first person; ViewModelController draws it.
		if tool.Parent == (Players.LocalPlayer :: Player).Character then
			return
		end
		if tool:IsA("Tool") and tool:WaitForChild("Handle", 10) and tool:WaitForChild("StandIn", 10) then
			GunMeshes.Dress(tool)
		end
	end
	local function watchCharacter(character: Model)
		character.ChildAdded:Connect(dress)
		for _, child in ipairs(character:GetChildren()) do
			task.spawn(dress, child)
		end
	end
	local function watchPlayer(player: Player)
		player.CharacterAdded:Connect(watchCharacter)
		if player.Character then
			watchCharacter(player.Character)
		end
	end
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		watchPlayer(player)
	end

	-- Guns already out when their mesh finishes building.
	GunMeshes.Ready:Connect(function()
		for _, player in ipairs(Players:GetPlayers()) do
			local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
			if tool then
				task.spawn(dress, tool)
			end
		end
	end)
	GunMeshes.Preload()
end

function FXController.Start()
	dressGuns()

	local fx = Remotes.Get("FXEvent") :: RemoteEvent
	fx.OnClientEvent:Connect(function(payload)
		local handler = type(payload) == "table" and handlers[payload.Kind]
		if handler then
			-- One bad payload must not kill the bus for the session.
			local ok, err = pcall(handler, payload)
			if not ok then
				log:Warn("%s handler failed: %s", tostring(payload.Kind), tostring(err))
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		dropRope(player.UserId)
	end)
end

return FXController
