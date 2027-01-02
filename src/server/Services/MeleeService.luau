--!strict
--[[
	MeleeService — the Zealot: swings, heat, and Sunfall.

	A swing comes in like a shot and has been through the same checks of whether it was
	possible. Here it is decided who it reached. They go in turn, a cleave and then a
	slam: the client says which, and two slams running are not believed.

	Every kill heats them up. At full heat they are ablaze until it has all burned away,
	and kills do not feed it meanwhile: see Heat in ClassConfig. Catching fire is a blast.
	Ablaze, a cleave sends a wave on ahead and a slam leaves the ground burning. The player's
	Heat and Ablaze attributes say so to every client, which draw it and reach further by
	themselves.

	CombatService starts it and hands over how damage is dealt.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local ClassConfig = require(Config.ClassConfig)
local GunConfig = require(Config.GunConfig)
local SunfallConfig = require(Config.SunfallConfig)
local Modules = ReplicatedStorage:WaitForChild("Modules")
local Logger = require(Modules.Logger)
local Remotes = require(Modules.Remotes)
local SunPath = require(Modules.SunPath)

local EnemyService = require(script.Parent.EnemyService)
local HurtService = require(script.Parent.HurtService)
local LoadoutService = require(script.Parent.LoadoutService)
local QuestService = require(script.Parent.QuestService)

local log = Logger.new("MeleeService")

local MeleeService = {}

type Tools = {
	Hurt: (player: Player, enemy: any, damage: number, crit: boolean, alone: boolean?) -> number,
	Explode: (player: Player, position: Vector3, radius: number, damage: number, crit: boolean, element: string?) -> (),
	Strike: (player: Player, enemy: any, damage: number, crit: boolean, element: string?) -> (),
	Path: (look: string, points: { Vector3 }) -> (),
	Say: (player: Player, word: string, element: string, position: Vector3) -> (),
}
local tools: Tools
local scorch: (player: Player, position: Vector3, radius: number, damage: number) -> ()
-- Up at the sun nothing can hurt you. It is renewed all the while, so it ends when you land.
local UP_SAFE = 0.7

-- Someone lunging covers this much before the server hears of it.
local MARGIN = 16
-- One swing cannot reach more than this many.
local MOST = 40
-- How long after a swing the armour holds.
local GUARD_SECONDS = 0.6
-- What is knocked out of the air flies at an enemy this near, and hits this much harder
-- than the swing did.
local PARRY_REACH, PARRY_DAMAGE = 70, 2
type Memory = { Heat: number, KillAt: number, Ablaze: boolean, Slammed: boolean, SwungAt: number, UpAt: number?, DiveAt: number?, DiveTo: Vector3?, SteeredAt: number? }
local memories: { [Player]: Memory } = {}

local function memoryOf(player: Player): Memory
	local memory = memories[player]
	if not memory then
		memory = { Heat = 0, KillAt = 0, Ablaze = false, Slammed = true, SwungAt = 0 }
		memories[player] = memory
	end
	return memory
end

local function show(player: Player, memory: Memory)
	-- In twentieths, so it is not sent for every kill.
	player:SetAttribute("Heat", math.floor(memory.Heat * 20 + 0.5) / 20)
	player:SetAttribute("Ablaze", memory.Ablaze)
end

--[[ They catch fire: everything near them is hit and set alight. ]]
local function ignite(player: Player)
	local memory, stats = memories[player], LoadoutService.GetStats(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local shot, element = LoadoutService.Numbers(player, 1)
	-- On the way to the sun there is nobody near, and the landing is a blast of its own.
	if not memory or not stats or not root or not shot or memory.UpAt or HurtService.IsDown(player) then
		return
	end
	local config = ClassConfig.Heat.Ignite
	local at, radius = root.Position, config.Radius * stats.Reach
	local fx = Remotes.Get("FXEvent") :: RemoteEvent
	fx:FireAllClients({ Kind = "Ignite", UserId = player.UserId, Pos = at, Radius = radius })
	for _, enemy in ipairs(EnemyService.InRadius(at, radius)) do
		tools.Strike(player, enemy, shot.Damage * config.Damage, false, element or "Fire")
	end
end

local function warm(player: Player, memory: Memory, by: number)
	if memory.Ablaze then
		return -- it has to burn out first
	end
	memory.Heat = math.min(memory.Heat + by, 1)
	memory.KillAt = os.clock()
	if memory.Heat >= 1 then
		memory.Ablaze = true
		task.defer(ignite, player) -- once whatever killed that one is done
	end
	show(player, memory)
end

--[[ The share of a blow that swinging stops. ]]
function MeleeService.Guard(player: Player, stats: any): number
	local memory = memories[player]
	return if memory and os.clock() - memory.SwungAt < GUARD_SECONDS then stats.Guard else 0
end

--[[ They killed something, with whatever it was. ]]
function MeleeService.Died(player: Player, stats: any)
	local memory = memories[player]
	if memory then
		warm(player, memory, ClassConfig.Heat.Kill * stats.Fervour)
	end
end

local function parry(player: Player, origin: Vector3, look: Vector3, reach: number, damage: number)
	local struck = EnemyService.Deflect(origin, look, reach)
	QuestService.Count(player, "Skulls", #struck)
	for index, at in ipairs(struck) do
		local best, least = nil, math.huge
		for _, enemy in ipairs(EnemyService.InRadius(at, PARRY_REACH)) do
			local away = EnemyService.Centre(enemy) - at
			if away.Magnitude < least and away:Dot(look) > 0 and EnemyService.CanHurt(enemy, player) then
				best, least = enemy, away.Magnitude
			end
		end
		if best then
			tools.Path("Ember", { at, EnemyService.Centre(best) })
			tools.Hurt(player, best, damage * PARRY_DAMAGE, false)
		end
		if index == 1 then
			tools.Say(player, "PARRY", "Fire", at)
		end
	end
end

export type Swing = {
	Slam: boolean,
	Element: string?,
	Hit: { any }, -- who a cleave reached
	At: Vector3?, Radius: number, -- where a slam lands
	Ablaze: boolean,
	Look: Vector3?, -- where a cleave sends a wave, if they are ablaze
}

--[[ What one swing does. `slam` is what the client says it was. A slam comes with where it
     landed, and a cleave with the way they looked. ]]
function MeleeService.Swing(player: Player, root: BasePart, gun: GunConfig.Gun, shot: any, stats: any, element: string?, hits: any, ends: any, slam: any): Swing
	local melee = gun.Melee :: GunConfig.Melee
	local memory = memoryOf(player)
	local origin = root.Position
	memory.SwungAt = os.clock()
	memory.Slammed = slam == true and not memory.Slammed
	local reach = shot.Range * stats.Reach * (if memory.Ablaze then ClassConfig.Heat.Reach else 1)
	local swing: Swing = {
		Slam = memory.Slammed, Element = element or (if memory.Ablaze then "Fire" else nil),
		Ablaze = memory.Ablaze, Hit = {}, At = nil, Radius = melee.SlamRadius * stats.Reach * (if memory.Ablaze then ClassConfig.Heat.Reach else 1),
	}
	parry(player, origin, root.CFrame.LookVector, reach, shot.Damage)
	if swing.Slam then
		local at = ends[1]
		if typeof(at) == "Vector3" and (at - origin).Magnitude <= reach + MARGIN then -- NaN is never less
			swing.At = at
			if memory.Ablaze then
				local ground = ClassConfig.Heat.Ground
				scorch(player, SunPath.Ground(at, SunPath.Solid()) or at, ground.Radius * stats.Reach, shot.Damage * ground.Damage)
			end
		end
		return swing
	end
	local look = ends[1]
	if memory.Ablaze and typeof(look) == "Vector3" and math.abs(look.Magnitude - 1) < 0.1 then
		swing.Look = look
	end
	local seen = {}
	for i = 1, math.min(#hits, MOST) do
		local hit = hits[i]
		local enemy = type(hit) == "table" and EnemyService.Get(hit.Id)
		if enemy and not seen[enemy] and EnemyService.CanHurt(enemy, player)
			and (EnemyService.Centre(enemy) - origin).Magnitude <= reach + MARGIN + enemy.Definition.Appearance.Hitbox.Magnitude / 2
		then
			seen[enemy] = true
			table.insert(swing.Hit, enemy)
		end
	end
	return swing
end

--[[ The wave a cleave threw, running on. It hits everyone it passes once, and not who the
     axe itself reached. ]]
function MeleeService.Ride(player: Player, from: Vector3, swing: Swing, stats: any, damage: number, crit: boolean)
	local config = ClassConfig.Heat.Wave
	local wide = config.Wide * stats.Reach
	local struck: { [any]: boolean } = {}
	for _, enemy in ipairs(swing.Hit) do
		struck[enemy] = true
	end
	task.spawn(function()
		for _, place in ipairs(SunPath.Run(from, swing.Look :: Vector3, config.Range, SunPath.Solid())) do
			task.wait(SunPath.Step / config.Speed)
			if not player.Parent then
				return
			end
			for _, enemy in ipairs(EnemyService.InRadius(place.At, wide)) do
				if not struck[enemy] then
					struck[enemy] = true
					tools.Strike(player, enemy, damage * config.Damage, crit, swing.Element)
				end
			end
		end
	end)
end

local function tell(player: Player, stage: string, at: Vector3, radius: number?, seconds: number?)
	local fx = Remotes.Get("FXEvent") :: RemoteEvent
	fx:FireAllClients({ Kind = "Sunfall", Stage = stage, UserId = player.UserId, Pos = at, Radius = radius, Seconds = seconds })
end

--[[
	Sunfall: up, then falling at a place, then down on it. The client flies, so it says when.
	The place is moved to where one may land. On the way down it can be steered elsewhere, no
	faster than SunfallConfig.Steer allows, and it cannot land sooner than the dive could have taken.
]]
local function allowed(at: any): Vector3?
	-- NaN is never less.
	if typeof(at) == "Vector3" and at.Magnitude < 2000 and math.abs(at.Y) < 200 then
		local x, z = SunfallConfig.Fit(at.X, at.Z)
		return Vector3.new(x, at.Y, z)
	end
	return nil
end

local function steer(memory: Memory, at: any, now: number): boolean
	local place, to = allowed(at), memory.DiveTo
	-- Some over, for what the connection does to the time between two of them, and for the
	-- step from one piece of ground where one may land to the next.
	local last = memory.SteeredAt or now
	local fallen = math.clamp((last - (memory.DiveAt or last)) / SunfallConfig.Dive, 0, 1) ^ SunfallConfig.Weight
	local most = 1.5 * SunfallConfig.Steer * math.max(1 - fallen, SunfallConfig.SteerLate) * (now - last + SunfallConfig.TellEvery) + SunfallConfig.OffRoad
	if not place or not to or (place - to).Magnitude > most then
		return false
	end
	memory.DiveTo, memory.SteeredAt = place, now
	return true
end

local function sunfall(player: Player, stage: string, at: any)
	local stats = LoadoutService.GetStats(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not stats or not root then
		return
	end
	local memory = memoryOf(player)
	local now = os.clock()
	local radius = SunfallConfig.Radius * stats.Reach
	if stage == "Use" then
		memory.UpAt, memory.DiveAt, memory.DiveTo = now, nil, nil
		HurtService.Protect(player, UP_SAFE)
		tell(player, "Rise", root.Position)
		return
	end
	local from = memory.UpAt
	if not from or now - from > SunfallConfig.Most or HurtService.IsDown(player) then
		memory.UpAt = nil
		return
	end
	if stage == "Dive" then
		local place = allowed(at)
		if not memory.DiveTo and place then
			memory.DiveTo, memory.DiveAt, memory.SteeredAt = place, now, now
			tell(player, "Dive", place, radius, SunfallConfig.Dive)
		end
		return
	elseif stage == "Steer" then
		if steer(memory, at, now) then
			tell(player, "Steer", memory.DiveTo :: Vector3)
		end
		return
	end
	steer(memory, at, now)
	local place, dived = memory.DiveTo, memory.DiveAt
	if not place or not dived or now - dived < SunfallConfig.Dive * 0.6 then
		return
	end
	memory.UpAt, memory.DiveTo, memory.DiveAt = nil, nil, nil
	local shot, element = LoadoutService.Numbers(player, 1)
	warm(player, memory, SunfallConfig.Heat)
	HurtService.Protect(player, SunfallConfig.SafeAfter)
	tell(player, "Land", place, radius)
	if shot then
		tools.Explode(player, place, radius, shot.Damage * SunfallConfig.Damage, false, element or "Fire")
		scorch(player, place, SunfallConfig.Crater * stats.Reach, shot.Damage * SunfallConfig.CraterDamage)
	end
end

local function cool(player: Player, now: number, dt: number)
	local memory = memories[player]
	if not memory then
		return
	end
	local class = ClassConfig.Get(LoadoutService.GetClass(player))
	local stats = LoadoutService.GetStats(player)
	local gun = class and GunConfig.Get(class.Gun)
	if not stats or not gun or not gun.Melee then
		memories[player] = nil -- a new run, or another class
		player:SetAttribute("Heat", nil)
		player:SetAttribute("Ablaze", nil)
		return
	end
	if memory.UpAt and now - memory.UpAt < SunfallConfig.Most then
		HurtService.Protect(player, UP_SAFE)
	end
	local heat = ClassConfig.Heat
	if memory.Ablaze then
		memory.Heat = math.max(memory.Heat - dt / (heat.Burn * stats.Fervour), 0)
		memory.Ablaze = memory.Heat > 0
		show(player, memory)
	elseif memory.Heat > 0 and now - memory.KillAt > heat.Hold then
		memory.Heat = math.max(memory.Heat - heat.Drain * dt, 0)
		show(player, memory)
	end
end

local started = false

function MeleeService.Start(given: Tools, burn: typeof(scorch))
	if started then
		return
	end
	started = true
	tools = given
	scorch = burn

	LoadoutService.Ability:Connect(function(player: Player, id: string, stage: string, at: any)
		if id == "Sunfall" then
			sunfall(player, stage, at)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		memories[player] = nil
	end)
	task.spawn(function()
		while true do
			local dt = task.wait(0.15)
			for player in pairs(table.clone(memories)) do
				cool(player, os.clock(), dt)
			end
		end
	end)
	log:Info("started")
end

return MeleeService
