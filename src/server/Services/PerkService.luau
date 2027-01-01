--!strict
--[[
	PerkService — what one class does and no other can, done to enemies.

	ClassConfig and UpgradeConfig put the numbers in a player's stats; this acts on
	them. Nothing here asks which class someone is, only whether a number is set.

	  Shot      how much harder this shot hits: Barrage, Skyfall from the air, and Wrath
	            the nearer a Blood Knight is to death
	  Weigh     how much more an enemy takes, for the elements on it
	  Struck    after a bullet: what it bounces, splits or spills on to
	  Died      after any kill: ice bursts, and Inferno
	  the loop  bounties, Blizzard, Tempest, and the end of a Blood Rush

	The Zealot has MeleeService.

	CombatService starts it and hands over how damage is dealt.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local ClassConfig = require(Config.ClassConfig)
local ElementConfig = require(Config.ElementConfig)
local GunConfig = require(Config.GunConfig)
local Modules = ReplicatedStorage:WaitForChild("Modules")
local Logger = require(Modules.Logger)
local Remotes = require(Modules.Remotes)
local RunPhase = require(Modules.RunPhase)

local ElementService = require(script.Parent.ElementService)
local EnemyService = require(script.Parent.EnemyService)
local HurtService = require(script.Parent.HurtService)
local LoadoutService = require(script.Parent.LoadoutService)
local MeleeService = require(script.Parent.MeleeService)

local log = Logger.new("PerkService")
local random = Random.new()

local PerkService = {}

type Tools = {
	-- Returns what was dealt, which is more than it had left if it was overkill.
	Hurt: (player: Player, enemy: any, damage: number, crit: boolean, alone: boolean?) -> number,
	Explode: (player: Player, position: Vector3, radius: number, damage: number, crit: boolean, element: string?) -> (),
	Path: (look: string, points: { Vector3 }) -> (),
	Say: (player: Player, word: string, element: string, position: Vector3) -> (),
}
local tools: Tools

-- Scout
local SPILL_REACH, SPILL_MOST = 26, 4
local BOUNCE_REACH, BOUNCE_SHARE = 34, 0.6
-- Warlock
local SPLIT_REACH, SPLIT_COUNT = 20, 2
local BURST_RADIUS, BURST_SHARE = 11, 0.3
local INFERNO_RADIUS, INFERNO_SHARE = 13, 0.45
local BLIZZARD_RADIUS, BLIZZARD_EVERY, BLIZZARD_DAMAGE = 34, 0.75, 45
local TEMPEST_REACH, TEMPEST_EVERY, TEMPEST_BOLTS, TEMPEST_RADIUS, TEMPEST_DAMAGE = 60, 0.8, 3, 9, 110
-- Blasts from the dead one player can set off in BLAST_EVERY, or a horde going up
-- together would be one endless bang.
local BLASTS, BLAST_EVERY = 5, 0.25
-- Sheriff
local BOUNTY_REACH, BOUNTY_SECONDS, BOUNTY_WAIT = 150, 16, 7
local BOUNTY_HEAL = 0.1
-- Blood Knight: never asked for more kills than there are enemies this near.
local RUSH_REACH = 140

type Rush = { Until: number, Kills: number, Need: number, Character: Model? }
type Memory = {
	Heat: number, ShotAt: number,
	AirAt: number, InAir: boolean,
	Blasts: number, BlastsAt: number,
	BlizzardAt: number, TempestAt: number,
	Wanted: any, WantedUntil: number, NextBountyAt: number,
	Rush: Rush?,
}
local memories: { [Player]: Memory } = {}

local function memoryOf(player: Player): Memory
	local memory = memories[player]
	if not memory then
		memory = {
			Heat = 0, ShotAt = 0, AirAt = 0, InAir = false, Blasts = 0, BlastsAt = 0,
			BlizzardAt = 0, TempestAt = 0, Wanted = nil, WantedUntil = 0, NextBountyAt = 0, Rush = nil,
		}
		memories[player] = memory
	end
	return memory
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 or HurtService.IsDown(player) then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

--========================================================================
-- Every shot
--========================================================================

--[[ How full Barrage is, 0 to 1. ]]
local function barrage(memory: Memory): number
	local config = ClassConfig.Barrage
	local idle = math.max(os.clock() - memory.ShotAt - config.Grace, 0)
	return math.clamp((memory.Heat - idle * config.Drain) / config.Full, 0, 1)
end

--[[ How much harder a shot hits, and what is added to its chance to explode. ]]
function PerkService.Shot(player: Player, stats: any): (number, number)
	local scale, explode = 1, 0
	if stats.Barrage > 0 then
		local memory = memoryOf(player)
		local now = os.clock()
		memory.Heat = if stats.FreeAmmo then ClassConfig.Barrage.Full else ClassConfig.Warm(memory.Heat, now - memory.ShotAt)
		memory.ShotAt = now
		local share = memory.Heat / ClassConfig.Barrage.Full
		scale += stats.Barrage * share
		explode = if share >= 1 then stats.Meltdown else 0
	end
	if stats.Skyfall > 0 then
		local memory = memoryOf(player)
		local now = os.clock()
		if now - memory.AirAt > 0.1 then
			local root = rootOf(player)
			memory.AirAt, memory.InAir = now, root ~= nil and EnemyService.InAir(root.Position)
		end
		if memory.InAir then
			scale += stats.Skyfall
		end
	end
	if stats.Wrath > 0 then
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			scale += stats.Wrath * (1 - math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1))
		end
	end
	return scale, explode
end

--[[ How much more damage this enemy takes from them, whatever it is hit with. ]]
function PerkService.Weigh(stats: any, enemy: any): number
	local now = os.clock()
	local scale = 1
	local hexed = now < (enemy.HexedUntil or 0)
	if hexed then
		scale += stats.Hex
	end
	if stats.Prism > 0 then
		local count = (if enemy.Burn > 0 then 1 else 0) + (if now < enemy.FrostUntil then 1 else 0)
			+ (if now < (enemy.ShockedUntil or 0) then 1 else 0) + (if hexed then 1 else 0)
		scale *= 1 + stats.Prism * math.max(count - 1, 0)
	end
	return scale
end

--[[ The nearest enemy to a point that is not in `hit`. ]]
local function nearest(player: Player, from: Vector3, reach: number, hit: { [any]: any }): any
	local best, least = nil, math.huge
	for _, enemy in ipairs(EnemyService.InRadius(from, reach)) do
		local distance = (EnemyService.Centre(enemy) - from).Magnitude
		if not hit[enemy] and distance < least and EnemyService.CanHurt(enemy, player) then
			best, least = enemy, distance
		end
	end
	return best
end

--[[ Damage a kill did not need, carried from one to the next until it is used up. ]]
local function spill(player: Player, from: Vector3, left: number, hit: { [any]: any })
	local path = { from }
	for _ = 1, SPILL_MOST do
		local enemy = if left >= 1 then nearest(player, path[#path], SPILL_REACH, hit) else nil
		if not enemy then
			break
		end
		hit[enemy] = true
		table.insert(path, EnemyService.Centre(enemy))
		local health = enemy.Health
		left = tools.Hurt(player, enemy, left, false) - health
	end
	if #path > 1 then
		tools.Path("Bullet", path)
	end
end

local function bounce(player: Player, from: Vector3, damage: number, count: number, hit: { [any]: any })
	local path = { from }
	for _ = 1, count do
		local enemy = nearest(player, path[#path], BOUNCE_REACH, hit)
		if not enemy then
			break
		end
		hit[enemy] = true
		table.insert(path, EnemyService.Centre(enemy))
		tools.Hurt(player, enemy, damage * BOUNCE_SHARE, false)
	end
	if #path > 1 then
		tools.Path("Bullet", path)
	end
end

--[[
	A bullet has landed. `hit` is every enemy it went through, and how much damage
	each did not need, which is 0 or less for one still standing.
]]
function PerkService.Struck(player: Player, stats: any, gun: GunConfig.Gun, element: string?, damage: number, hit: { [any]: number })
	local dart = gun.Look == "Seeker" and element == nil
	if not dart and not stats.Overkill and stats.Ricochet <= 0 then
		return
	end
	-- Looked at while more are added to it.
	local struck = table.clone(hit)
	local last: Vector3? = nil
	for enemy, left in pairs(struck) do
		local position = EnemyService.Centre(enemy)
		last = position
		if dart then
			enemy.HexedUntil = os.clock() + ElementConfig.TraceSeconds
			if stats.Swarm > 0 then
				local near: { [any]: any } = { [enemy] = true }
				for _ = 1, SPLIT_COUNT do
					local other = nearest(player, position, SPLIT_REACH, near)
					if not other then
						break
					end
					near[other] = true
					tools.Path("Arcane", { position, EnemyService.Centre(other) })
					other.HexedUntil = os.clock() + ElementConfig.TraceSeconds
					tools.Hurt(player, other, damage * stats.Swarm, false)
				end
			end
		end
		if stats.Overkill and left > 0 then
			spill(player, position, left, hit)
		end
	end
	if stats.Ricochet > 0 and last then
		bounce(player, last, damage, stats.Ricochet, hit)
	end
end

--========================================================================
-- The dead
--========================================================================

local function mayBlast(player: Player): boolean
	local memory = memoryOf(player)
	local now = os.clock()
	if now - memory.BlastsAt > BLAST_EVERY then
		memory.BlastsAt, memory.Blasts = now, 0
	end
	memory.Blasts += 1
	return memory.Blasts <= BLASTS
end

local function burst(player: Player, position: Vector3, radius: number, damage: number, element: string)
	-- A moment later, so a chain of them runs through a crowd instead of all at once.
	task.delay(0.1, function()
		if not player.Parent then
			return
		end
		for _, enemy in ipairs(EnemyService.InRadius(position, radius)) do
			tools.Hurt(player, enemy, damage, false, true)
			ElementService.Apply(player, enemy, element, damage)
		end
		;(Remotes.Get("FXEvent") :: RemoteEvent):FireAllClients({ Kind = "Blast", Pos = position, Radius = radius, Element = element })
	end)
end

--[[ They have just killed it. What was on it is still there to read. ]]
function PerkService.Died(player: Player, stats: any, enemy: any)
	local rush = memoryOf(player).Rush
	if rush then
		rush.Kills += 1
		player:SetAttribute("RushLeft", math.max(rush.Need - rush.Kills, 0))
	end
	if stats.IceBurst > 0 and os.clock() < enemy.FrostUntil and mayBlast(player) then
		burst(player, EnemyService.Centre(enemy), BURST_RADIUS * stats.Area, enemy.MaxHealth * BURST_SHARE, "Frost")
	end
	if stats.Inferno > 0 and enemy.Burn > 0 and mayBlast(player) then
		burst(player, EnemyService.Centre(enemy), INFERNO_RADIUS * stats.Area, enemy.MaxHealth * INFERNO_SHARE, "Fire")
	end
end

--========================================================================
-- Blood Rush
--========================================================================

--[[ How many enemies there are around someone to kill. Bosses are not asked for. ]]
local function preyOf(player: Player): number
	local root = rootOf(player)
	local count = 0
	for _, enemy in ipairs(if root then EnemyService.InRadius(root.Position, RUSH_REACH) else {}) do
		if not enemy.Boss and not enemy.Machine and EnemyService.CanHurt(enemy, player) then
			count += 1
		end
	end
	return count
end

local function beginRush(player: Player)
	local class = ClassConfig.Get("BloodKnight") :: ClassConfig.Class
	local need = math.min(ClassConfig.RushKills(LoadoutService.GetWave()), preyOf(player))
	memoryOf(player).Rush = { Until = os.clock() + class.Ability.Seconds, Kills = 0, Need = need, Character = player.Character }
	player:SetAttribute("RushLeft", need)
end

--[[ The time is up. They live if they killed enough, or if nothing is left to kill. ]]
local function endRush(player: Player, memory: Memory)
	local rush = memory.Rush :: Rush
	memory.Rush = nil
	player:SetAttribute("RushLeft", nil)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or character ~= rush.Character then
		return
	end
	if rush.Kills >= rush.Need or preyOf(player) == 0 then
		humanoid.Health = math.max(humanoid.Health, humanoid.MaxHealth * ClassConfig.RushHealth)
	else
		HurtService.Fell(player)
	end
end

--========================================================================
-- What goes on by itself
--========================================================================

local function blizzard(player: Player, stats: any, root: BasePart)
	local radius = BLIZZARD_RADIUS * stats.Area
	local found = EnemyService.InRadius(root.Position, radius)
	if #found == 0 then
		return
	end
	for _, enemy in ipairs(found) do
		ElementService.Apply(player, enemy, "Frost", 0)
		tools.Hurt(player, enemy, BLIZZARD_DAMAGE * stats.Blizzard * stats.SpellPower * stats.Damage, false, true)
	end
	;(Remotes.Get("FXEvent") :: RemoteEvent):FireAllClients({ Kind = "Blizzard", Pos = root.Position, Radius = radius })
end

local function tempest(player: Player, stats: any, root: BasePart)
	local found = EnemyService.InRadius(root.Position, TEMPEST_REACH)
	-- All of them fall, on the same one if it is alone.
	for _ = 1, if #found > 0 then TEMPEST_BOLTS else 0 do
		local enemy = found[random:NextInteger(1, #found)]
		local position = EnemyService.Centre(enemy)
		;(Remotes.Get("FXEvent") :: RemoteEvent):FireAllClients({ Kind = "Strike", Pos = position })
		tools.Explode(player, position, TEMPEST_RADIUS * stats.Area, TEMPEST_DAMAGE * stats.Tempest * stats.SpellPower * stats.Damage, false, "Shock")
	end
end

local function tellWanted(player: Player, enemy: any)
	local remote = Remotes.Get("CombatEvent") :: RemoteEvent
	remote:FireClient(player, { Kind = "Wanted", Id = enemy and enemy.Id })
end

--[[ One enemy at a time has a price on it. Elites first, then the toughest around. ]]
local function bounties(player: Player, stats: any, root: BasePart, memory: Memory, now: number)
	local wanted = memory.Wanted
	if wanted then
		if EnemyService.Get(wanted.Id) == wanted then
			if now >= memory.WantedUntil then
				memory.Wanted = nil -- it got away
				memory.NextBountyAt = now + 1
				tellWanted(player, nil)
			end
			return
		end
		memory.Wanted = nil
		memory.NextBountyAt = now + BOUNTY_WAIT / stats.BountyHaste
		tellWanted(player, nil)
		-- Yours if you put a bullet in it, whoever finished it.
		if wanted.Health <= 0 and (wanted.DamageBy[player] or 0) > 0 then
			LoadoutService.AddBounty(player, BOUNTY_HEAL)
			tools.Say(player, "BOUNTY", "Fire", EnemyService.Centre(wanted))
		end
		return
	end
	if now < memory.NextBountyAt then
		return
	end
	local best, most = nil, 0
	for _, enemy in ipairs(EnemyService.InRadius(root.Position, BOUNTY_REACH)) do
		if not enemy.Boss and not enemy.Master and not enemy.Machine and EnemyService.CanHurt(enemy, player) then
			local score = enemy.MaxHealth * (if enemy.Elite then 4 else 1) * random:NextNumber(0.7, 1)
			if score > most then
				best, most = enemy, score
			end
		end
	end
	if best then
		memory.Wanted, memory.WantedUntil = best, now + BOUNTY_SECONDS
		tellWanted(player, best)
	end
end

local function step(player: Player, now: number)
	local stats = LoadoutService.GetStats(player)
	local root = rootOf(player)
	local memory = memoryOf(player)
	if memory.Rush and now >= memory.Rush.Until then
		endRush(player, memory)
	end
	if not stats or not root or RunPhase.Of(player) ~= "Wave" then
		if memory.Wanted then
			memory.Wanted = nil
			tellWanted(player, nil)
		end
		return
	end
	if stats.Blizzard > 0 and now >= memory.BlizzardAt then
		memory.BlizzardAt = now + BLIZZARD_EVERY
		blizzard(player, stats, root)
	end
	if stats.Tempest > 0 and now >= memory.TempestAt then
		memory.TempestAt = now + TEMPEST_EVERY
		tempest(player, stats, root)
	end
	if stats.Bounty > 0 then
		bounties(player, stats, root, memory, now)
	end
end

local started = false

function PerkService.Start(given: Tools)
	if started then
		return
	end
	started = true
	tools = given

	HurtService.SetArmour(function(player: Player): number
		local stats = LoadoutService.GetStats(player)
		if not stats then
			return 0
		end
		return if stats.Armour > 0 then stats.Armour * barrage(memoryOf(player)) else MeleeService.Guard(player, stats)
	end)
	HurtService.SetUndying(function(player: Player): boolean
		local memory = memories[player]
		return memory ~= nil and memory.Rush ~= nil
	end)
	LoadoutService.Ability:Connect(function(player: Player, id: string, stage: string)
		if id == "BloodRush" and stage == "Use" then
			beginRush(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		memories[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.15)
			for _, player in ipairs(Players:GetPlayers()) do
				local ok, err = pcall(step, player, os.clock())
				if not ok then
					log:Error("perks failed for %s: %s", player.Name, tostring(err))
				end
			end
		end
	end)
	log:Info("started")
end

return PerkService
