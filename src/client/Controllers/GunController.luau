--!strict
--[[
	GunController — the trigger, reloading, and what a shot looks like.

	Every gun you carry fires together at the crosshair, each at its own rate
	with its own magazine. Everything here is instant on this screen: the streak,
	the recoil, the ammo count. The server is told what was hit, twenty times a
	second, and decides what it was worth; the damage numbers appear when its
	answer comes back.

	Ammo is counted on both sides with the same GunConfig.Resolve numbers. This
	count is the one on screen, the server's is the one that matters.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local RunPhase = require(Modules.RunPhase)
local Config = ReplicatedStorage:WaitForChild("Config")

local BoonConfig = require(Config.BoonConfig)
local ClassConfig = require(Config.ClassConfig)
local ElementConfig = require(Config.ElementConfig)
local GunConfig = require(Config.GunConfig)
local Remotes = require(Modules.Remotes)
local Signal = require(Modules.Signal)
local VFX = require(Modules.VFX)

local CameraController = require(script.Parent.CameraController)
local DamageNumbers = require(script.Parent.DamageNumbers)
local DownController = require(script.Parent.DownController)
local HordeController = require(script.Parent.HordeController)
local MeleeController = require(script.Parent.MeleeController)
local RangeController = require(script.Parent.RangeController)
local SkullController = require(script.Parent.SkullController)
local ViewModelController = require(script.Parent.ViewModelController)
local CharmRack = require(script.Parent.CharmRack)

local player = Players.LocalPlayer
local random = Random.new()

local GunController = {}

--[[ Fires (what: string, kills: number) when we are known to have hit something: the best of
     it, from KillConfig.Marks, and how many died. ]]
GunController.HitConfirmed = Signal.new()

type Gun = {
	Id: string, Mark: number, Element: string?,
	Ammo: number, Magazine: number,
	NextShotAt: number, Bloom: number, LastSoundAt: number,
	ReloadStart: number, ReloadEnd: number?,
}

local client: any = nil
local guns: { Gun } = {}
local run = -1

local triggerHeld = false
local automatic = false
local wasFiring = false

-- Shots waiting to be sent, as { slot, hits, ends, slam }.
local pending: { any } = {}
local lastSentAt = 0
local SEND_EVERY = 0.05

-- How wide a bullet is against enemies only. Forgiving at these speeds.
local BULLET_RADIUS = 0.7
-- Eight guns starting on the same frame look and sound like one.
local RIPPLE = 0.035
-- The server picks what the Jester's gun turns into, so it stays empty until we are told.
-- Longer than this and it is filled as it was.
local CHANGE_SECONDS = 1.5

local function resolved(gun: Gun): any
	return GunConfig.Resolve(GunConfig.Get(gun.Id) :: GunConfig.Gun, gun.Mark, client.Stats)
end

--[[ For the HUD, per gun: id, element, rounds left, magazine size, reload 0 to 1 or nil. ]]
function GunController.GetGuns(): { { Id: string, Mark: number, Element: string?, Ammo: number, Magazine: number, Reload: number? } }
	local list = {}
	local now = os.clock()
	for slot, gun in ipairs(guns) do
		local progress: number? = nil
		if gun.ReloadEnd then
			progress = math.clamp((now - gun.ReloadStart) / math.max(gun.ReloadEnd - gun.ReloadStart, 0.01), 0, 1)
		end
		list[slot] = { Id = gun.Id, Mark = gun.Mark, Element = gun.Element, Ammo = gun.Ammo, Magazine = gun.Magazine, Reload = progress }
	end
	return list
end

--[[ Nothing to shoot at in the lobby, so automatic waits there. ]]
local function resting(): boolean
	return RunPhase.Of(player) == "Lobby"
end

--[[ True while the guns fire by themselves. ]]
function GunController.IsAutomatic(): boolean
	return automatic
end

local function spreadOf(gun: Gun): number
	local spread = (GunConfig.Get(gun.Id) :: GunConfig.Gun).Spread + gun.Bloom
	return if CameraController.IsAiming() then spread * 0.45 else spread
end

--[[ The guns' average spread in degrees, which is how open the crosshair is. ]]
function GunController.GetSpread(): number
	local total = 0
	for _, gun in ipairs(guns) do
		total += spreadOf(gun)
	end
	return total / math.max(#guns, 1)
end

local function alive(): boolean
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0 and not DownController.IsDown(player.Character)
end

--========================================================================
-- Reloading
--========================================================================

local function startReload(gun: Gun)
	gun.ReloadStart = os.clock()
	gun.ReloadEnd = gun.ReloadStart + resolved(gun).ReloadTime
	VFX.Sound("Reload", Workspace.CurrentCamera)
end

--[[ R: every gun that is not full. Empty ones never need asking. ]]
local function reloadAll()
	local any = false
	for _, gun in ipairs(guns) do
		if not gun.ReloadEnd and gun.Ammo < gun.Magazine then
			startReload(gun)
			any = true
		end
	end
	if any then
		local remote = Remotes.Get("ReloadRequest") :: RemoteEvent
		remote:FireServer()
	end
end

--========================================================================
-- Shooting
--========================================================================

local walls = RaycastParams.new()
walls.FilterType = Enum.RaycastFilterType.Exclude
walls.RespectCanCollide = true

local function ignoreBodies()
	local ignore: { Instance } = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local folder = Workspace:FindFirstChild("Horde")
	if folder then
		table.insert(ignore, folder)
	end
	walls.FilterDescendantsInstances = ignore
end

--[[
	Traces one bullet. Returns where it ended, every enemy it went through, and
	whether a wall stopped it. A thin ray finds the wall; the enemies in front of
	it are found with a little width, so near misses count.
]]
local function trace(origin: Vector3, direction: Vector3, range: number, pierce: number): (Vector3, { any }, boolean, Instance?)
	local wall = Workspace:Raycast(origin, direction * range, walls)
	local reach = if wall then wall.Distance else range
	local hits: { any } = {}
	for i, found in ipairs(HordeController.Along(origin, direction, reach, BULLET_RADIUS)) do
		hits[i] = { Id = found.Id, Pos = found.Pos }
		if i > pierce then
			return found.Pos, hits, false
		end
	end
	return origin + direction * reach, hits, wall ~= nil, if wall then wall.Instance else nil
end

--[[
	Where a seeking shot goes: straight at one of `near`, the enemies closest to
	the crosshair, unless it is behind something. Nil if they all are. `from`
	starts further down the list, so many shots do not all pick the same one.
]]
local function seek(aim: CFrame, near: { Vector3 }, from: number): Vector3?
	for i = 0, #near - 1 do
		local away = near[(from + i) % #near + 1] - aim.Position
		if not Workspace:Raycast(aim.Position, away, walls) then
			return away.Unit
		end
	end
	return nil
end

local function spreadDirection(aim: CFrame, degrees: number): Vector3
	local angle = random:NextNumber() * math.pi * 2
	-- Square root spreads pellets evenly over the circle, not bunched inside.
	local offset = math.rad(degrees) * math.sqrt(random:NextNumber())
	return (aim * CFrame.Angles(0, 0, angle) * CFrame.Angles(offset, 0, 0)).LookVector
end

-- When the last one left, from any gun.
local lastShotAt = 0

function GunController.LastShotAt(): number
	return lastShotAt
end

local function shoot(slot: number, gun: Gun, shot: any, aim: CFrame)
	local config = GunConfig.Get(gun.Id) :: GunConfig.Gun
	local origin = aim.Position
	local muzzle = ViewModelController.Muzzle(slot) or origin
	local spread = spreadOf(gun)
	local color = GunConfig.ColorOf(gun.Id, gun.Element)
	-- The Warlock's ability makes every gun seek, each shot its own enemy.
	local everyGun = client.Stats.Seek > 0
	local fan = config.Fan or shot.Fan
	local degrees = math.max(config.Seek or 0, client.Stats.Seek)
	local near = if degrees > 0
		then HordeController.Near(origin, aim.LookVector, shot.Range, degrees, if everyGun or fan then 8 else 3)
		else {}

	local ends: { Vector3 } = {}
	local hits: { any } = {}
	for pellet = 1, shot.Pellets do
		local found = if #near > 0 then seek(aim, near, if everyGun then slot + pellet - 2 elseif fan then pellet - 1 else 0) else nil
		local finish, struck, solid, wall = trace(origin, found or spreadDirection(aim, spread), shot.Range, shot.Pierce)
		table.insert(ends, finish)
		for _, hit in ipairs(struck) do
			table.insert(hits, hit)
			-- A haunted skull breaks here and now, and ticks like a kill.
			if SkullController.Strike(hit.Id) then
				GunController.HitConfirmed:Fire("Kill", 1)
			end
		end
		if wall then
			local target, down = RangeController.Strike(wall, finish, shot.Damage)
			if target then
				GunController.HitConfirmed:Fire(if down then "Kill" else "Hit", if down then 1 else 0)
			end
		end
		-- Starting a little way out, or the streak fills the screen.
		local flight = finish - muzzle
		if flight.Magnitude > 4 then
			VFX.Shot(config.Look, muzzle + flight.Unit * (if config.Look then 0 else 2.5), finish, color)
		end
		if solid and shot.BlastRadius == 0 and config.Look ~= "Flame" then
			VFX.Spark(finish, color)
		end
	end
	table.insert(pending, { slot, hits, ends })
	lastShotAt = os.clock()

	-- A Blood Knight's are never empty. LoadoutService takes the health.
	local endless = config.Endless and not ClassConfig.Rule(client.Loadout, "Cursed")
	if not client.Stats.FreeAmmo and not endless and client.Stats.BloodCost <= 0 and not BoonConfig.On("EndlessPowder") then
		gun.Ammo -= 1
	end
	gun.Bloom = math.min(gun.Bloom + config.Bloom, 5)
	-- Shared out, or eight guns would point you at the sky.
	local kick = config.Kick / (1 + 0.7 * (#guns - 1))
	CameraController.Kick(if CameraController.IsAiming() then kick * 0.6 else kick)
	ViewModelController.Fire(slot, shot.Interval)

	-- Fast guns blur into one noise anyway.
	local now = os.clock()
	if now - gun.LastSoundAt > 0.09 then
		gun.LastSoundAt = now
		VFX.Sound("Shot", Workspace.CurrentCamera, config.Sound)
	end
end

--[[ The axe. Its blow falls a little later, and then it is a shot like any other. ]]
local function swing(slot: number, gun: Gun, shot: any)
	local config = GunConfig.Get(gun.Id) :: GunConfig.Gun
	lastShotAt = os.clock()
	MeleeController.Swing(slot, config, shot, client.Stats, gun.Element, walls, function(hits, ends, slam)
		if guns[slot] ~= gun then
			return
		end
		table.insert(pending, { slot, hits, ends, slam })
		local aim = (Workspace.CurrentCamera :: Camera).CFrame
		local wall = Workspace:Raycast(aim.Position, aim.LookVector * shot.Range, walls)
		if wall then
			local target, down = RangeController.Strike(wall.Instance, wall.Position, shot.Damage)
			if target then
				GunController.HitConfirmed:Fire(if down then "Kill" else "Hit", if down then 1 else 0)
			end
		end
	end)
end

--[[ Tells the server about every shot so far. ]]
function GunController.Flush()
	if #pending > 0 then
		lastSentAt = os.clock()
		;(Remotes.Get("FireRequest") :: RemoteEvent):FireServer(pending)
		pending = {}
	end
end

--[[ Every magazine full at once, with no reload. ]]
function GunController.Refill()
	for _, gun in ipairs(guns) do
		gun.Ammo = gun.Magazine
		gun.ReloadEnd = nil
	end
end

local function step(dt: number)
	local now = os.clock()
	local camera = Workspace.CurrentCamera
	local firing = (triggerHeld or automatic and not resting()) and alive() and camera ~= nil and not CameraController.IsFree() and not ViewModelController.IsStowed()
	if firing then
		ignoreBodies()
	end

	for slot, gun in ipairs(guns) do
		gun.Bloom = math.max(gun.Bloom - gun.Bloom * 6 * dt - 0.4 * dt, 0)
		if gun.ReloadEnd and now >= gun.ReloadEnd + (if ClassConfig.Rule(client.Loadout, "Cursed") then CHANGE_SECONDS else 0) then
			gun.ReloadEnd = nil
			gun.Ammo = gun.Magazine
		end

		if firing and not wasFiring then
			gun.NextShotAt = math.max(gun.NextShotAt, now + (slot - 1) * RIPPLE)
		end
		if firing and not gun.ReloadEnd and gun.Ammo > 0 and now >= gun.NextShotAt then
			local shot = resolved(gun)
			-- Carry the remainder so 15 shots a second really is 15 at any
			-- frame rate, and catch up by one if a frame was slow.
			for _ = 1, 2 do
				if now >= gun.NextShotAt and gun.Ammo > 0 then
					gun.NextShotAt = math.max(gun.NextShotAt, now - dt) + shot.Interval
					if (GunConfig.Get(gun.Id) :: GunConfig.Gun).Melee then
						swing(slot, gun, shot)
					else
						shoot(slot, gun, shot, (camera :: Camera).CFrame)
					end
				end
			end
		end
		if gun.Ammo <= 0 and not gun.ReloadEnd then
			startReload(gun)
		end

		local progress = if gun.ReloadEnd then math.min((now - gun.ReloadStart) / (gun.ReloadEnd - gun.ReloadStart), 1) else nil
		ViewModelController.SetReload(slot, progress)
	end
	wasFiring = firing
	if now - lastSentAt >= SEND_EVERY then
		GunController.Flush()
	end
end

--========================================================================
-- Start
--========================================================================

local function fresh(id: string, mark: number, element: string?): Gun
	local gun: Gun = {
		Id = id, Mark = mark, Element = element, Ammo = 0, Magazine = 1, NextShotAt = os.clock() + 0.3, Bloom = 0,
		LastSoundAt = 0, ReloadStart = 0, ReloadEnd = nil,
	}
	gun.Magazine = resolved(gun).Magazine
	gun.Ammo = gun.Magazine
	return gun
end

--[[ The server's view of our guns changed: new run, new gun, new Mark. ]]
local function onLoadout()
	local loadout = client.Loadout
	if loadout.Run ~= run then
		run = loadout.Run
		table.clear(guns)
		pending = {}
	end
	local shown = {}
	-- Last Laugh's fire along with your own, in the places after them.
	local held = table.clone(loadout.Guns)
	table.move(loadout.Laugh or {}, 1, #(loadout.Laugh or {}), #held + 1, held)
	for slot, owned in ipairs(held) do
		local gun = guns[slot]
		if not gun or gun.Id ~= owned.Id then
			guns[slot] = fresh(owned.Id, owned.Mark, owned.Element)
		else
			gun.Mark = owned.Mark
			gun.Magazine = resolved(gun).Magazine
		end
		shown[slot] = { Id = owned.Id, Element = owned.Element }
	end
	for slot = #guns, #held + 1, -1 do
		table.remove(guns, slot)
	end
	ViewModelController.SetGuns(shown)
	ViewModelController.SetCharms(CharmRack.Arrange(loadout))
end

--[[ The trigger, whatever pulls it. ]]
function GunController.Hold(on: boolean)
	triggerHeld = on
end

local started = false

function GunController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState

	-- Guns are switched with our own keys, so the stock hotbar is just clutter.
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
		-- RunHudController draws health.
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
		-- Its key is Tab, and its place is the minimap's. See BuildController.
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	end)

	DamageNumbers.Start()

	ReplicatedStorage:WaitForChild("RunState"):GetAttributeChangedSignal("Boon_EndlessPowder"):Connect(function()
		if BoonConfig.On("EndlessPowder") then
			GunController.Refill()
		end
	end)
	client.LoadoutChanged:Connect(onLoadout)
	onLoadout()

	player.CharacterAdded:Connect(function()
		-- A fresh life starts with every magazine full, on both sides.
		pending = {}
		GunController.Refill()
	end)

	ContextActionService:BindAction("RNGA_Fire", function(_, state)
		GunController.Hold(state == Enum.UserInputState.Begin)
		return Enum.ContextActionResult.Pass
	end, true, Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2)
	ContextActionService:SetTitle("RNGA_Fire", "Fire")

	ContextActionService:BindAction("RNGA_Aim", function(_, state)
		CameraController.SetAiming(state == Enum.UserInputState.Begin)
		return Enum.ContextActionResult.Pass
	end, false, Enum.UserInputType.MouseButton2, Enum.KeyCode.ButtonL2)

	ContextActionService:BindAction("RNGA_Reload", function(_, state)
		if state == Enum.UserInputState.Begin then
			reloadAll()
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.R, Enum.KeyCode.ButtonX)
	ContextActionService:SetTitle("RNGA_Reload", "Reload")

	ContextActionService:BindAction("RNGA_Auto", function(_, state)
		if state == Enum.UserInputState.Begin then
			automatic = not automatic
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.T, Enum.KeyCode.ButtonY)
	ContextActionService:SetTitle("RNGA_Auto", "Auto")
	-- One thumb cannot hold Fire and look around, so a phone starts on automatic.
	automatic = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

	;(Remotes.Get("CombatEvent") :: RemoteEvent).OnClientEvent:Connect(function(payload)
		if type(payload) ~= "table" then
			return
		elseif payload.Kind == "Combo" then
			for _, combo in ipairs(payload.Combos) do
				local element = ElementConfig.Get(combo.Element)
				DamageNumbers.Say(combo.Pos, combo.Word, if element then element.Color else Color3.new(1, 1, 1))
			end
			return
		elseif payload.Kind ~= "Damage" then
			return
		end
		local what, kills = "Hit", 0
		local settings = (client.Profile and client.Profile.Settings) or {}
		for _, hit in ipairs(payload.Hits) do
			if settings.DamageNumbers ~= false then
				DamageNumbers.Show(hit.Id, hit.Pos, hit.Amount, hit.Crit, hit.Killed)
			end
			if hit.Killed then
				HordeController.Fell(hit.Id)
				kills += 1
				what = if hit.Big or what == "Big" then "Big" else "Kill"
			elseif hit.Crit and kills == 0 then
				what = "Crit"
			end
		end
		GunController.HitConfirmed:Fire(what, kills)
	end)

	RunService.RenderStepped:Connect(step)
end

return GunController
