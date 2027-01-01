--!strict
--[[
	PowerService — fires every player's spells and arms when they are ready.

	Ten times a second it looks at who has something charged, finds it a target
	and lets it go. Nothing is asked of the client, so there is nothing to cheat.
	Every client is told what was cast and draws it; the damage lands here when
	the thing would have arrived. Both sides use the same flight times, from
	PowerConfig.

	A power with nobody in range waits, charged, until there is.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PowerConfig = require(ReplicatedStorage:WaitForChild("Config").PowerConfig)
local Modules = ReplicatedStorage:WaitForChild("Modules")
local Logger = require(Modules.Logger)
local Remotes = require(Modules.Remotes)

local CombatService = require(script.Parent.CombatService)
local EnemyService = require(script.Parent.EnemyService)
local HurtService = require(script.Parent.HurtService)
local LoadoutService = require(script.Parent.LoadoutService)

local log = Logger.new("PowerService")

local PowerService = {}

-- Between two of the same cast, so they read as separate.
local STAGGER = 0.14
-- How many enemies are worth a line-of-sight check per cast.
local MAX_LOOKS = 10
-- Close enough to be a threat even behind you.
local CLOSE = 24

local readyAt: { [Player]: { [string]: number } } = {}

type Aim = { Root: BasePart, Eye: Vector3, Look: Vector3 }

local function aimOf(player: Player): Aim?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 or HurtService.IsDown(player) then
		return nil
	end
	return { Root = root, Eye = root.Position + Vector3.new(0, 2, 0), Look = root.CFrame.LookVector }
end

--[[
	Up to `count` enemies worth hitting, best first. In front of you beats
	behind, near beats far, and it must be in plain sight unless `lobbed`.
]]
local function targets(player: Player, aim: Aim, range: number, count: number, lobbed: boolean): { any }
	local scored = {}
	for _, enemy in ipairs(EnemyService.InRadius(aim.Eye, range)) do
		local away = EnemyService.Centre(enemy) - aim.Eye
		local distance = math.max(away.Magnitude, 0.1)
		local ahead = away:Dot(aim.Look) / distance
		if (ahead > 0.35 or distance < CLOSE) and EnemyService.CanHurt(enemy, player) then
			table.insert(scored, { Enemy = enemy, Score = distance * (if ahead > 0.35 then 1 else 1.8) })
		end
	end
	table.sort(scored, function(a, b)
		return a.Score < b.Score
	end)

	local found = {}
	for i = 1, math.min(#scored, math.max(MAX_LOOKS, count * 2)) do
		local enemy = scored[i].Enemy
		if lobbed or EnemyService.Visible(aim.Eye, enemy) then
			table.insert(found, enemy)
			if #found >= count then
				break
			end
		end
	end
	return found
end

-- PetService aims the same way.
PowerService.AimOf = aimOf
PowerService.Targets = targets

local function announce(player: Player, id: string, cooldown: number, body: any)
	body.Kind = "Cast"
	body.UserId = player.UserId
	body.Power = id
	body.Cooldown = cooldown
	local fx = Remotes.Get("FXEvent") :: RemoteEvent
	fx:FireAllClients(body)
end

-- Each returns false if there was nothing to aim at.
local casts: { [string]: (Player, Aim, any, any) -> boolean } = {}

casts.Fireball = function(player, aim, power, stats)
	local found = targets(player, aim, power.Range, power.Count, false)
	if #found == 0 then
		return false
	end
	local shots = {}
	for i = 1, power.Count do
		local enemy = found[(i - 1) % #found + 1]
		local centre = EnemyService.Centre(enemy)
		local wait = (i - 1) * STAGGER
		local flight = math.max((centre - aim.Eye).Magnitude / PowerConfig.FireballSpeed, 0.12)
		shots[i] = { Id = enemy.Id, Pos = centre, Wait = wait, Time = flight }
		task.delay(wait + flight, function()
			local crit, scale = CombatService.RollCrit(stats)
			-- Enemies are never moved once dead, so this is where it fell.
			CombatService.Explode(player, EnemyService.Centre(enemy), power.Radius, power.Damage * scale, crit, if stats.SpellElements then "Fire" else nil)
		end)
	end
	announce(player, "Fireball", power.Cooldown, { Shots = shots })
	return true
end

casts.Lightning = function(player, aim, power, stats)
	local first = targets(player, aim, power.Range, 1, false)[1]
	if not first then
		return false
	end
	local struck = { [first] = true }
	local points = { EnemyService.Centre(first) }
	local chain = { first }
	while #chain < power.Count do
		local from = points[#points]
		local best, nearest = nil, math.huge
		for _, enemy in ipairs(EnemyService.InRadius(from, PowerConfig.LightningJump)) do
			local distance = (EnemyService.Centre(enemy) - from).Magnitude
			if not struck[enemy] and distance < nearest then
				best, nearest = enemy, distance
			end
		end
		if not best then
			break
		end
		struck[best] = true
		table.insert(chain, best)
		table.insert(points, EnemyService.Centre(best))
	end
	local crit, scale = CombatService.RollCrit(stats)
	for i, enemy in ipairs(chain) do
		CombatService.Hurt(player, enemy, power.Damage * scale * 0.93 ^ (i - 1), crit)
		if stats.SpellElements then
			CombatService.Shocked(enemy, stats)
		end
	end
	announce(player, "Lightning", power.Cooldown, { Points = points })
	return true
end

casts.Grenade = function(player, aim, power, stats)
	local seconds = PowerConfig.GrenadeSeconds
	local crowd = targets(player, aim, power.Range, 14, true)
	if #crowd == 0 then
		return false
	end
	-- The thickest spots first, leading them by the time it takes to land.
	local spots = {}
	for _, enemy in ipairs(crowd) do
		table.insert(spots, {
			Pos = EnemyService.Ahead(enemy, seconds),
			Near = #EnemyService.InRadius(EnemyService.Centre(enemy), power.Radius * 0.8),
		})
	end
	table.sort(spots, function(a, b)
		return a.Near > b.Near
	end)
	local shots = {}
	for i = 1, power.Count do
		-- Spread the rest about, instead of all on one goblin.
		local spot = spots[1 + ((i - 1) * 4) % #spots]
		local wait = (i - 1) * STAGGER
		shots[i] = { Pos = spot.Pos, Wait = wait, Time = seconds }
		task.delay(wait + seconds, function()
			local crit, scale = CombatService.RollCrit(stats)
			CombatService.Explode(player, spot.Pos + Vector3.new(0, 1, 0), power.Radius, power.Damage * scale, crit)
		end)
	end
	announce(player, "Grenade", power.Cooldown, { Shots = shots })
	return true
end

casts.Saw = function(player, aim, power, stats)
	local first = targets(player, aim, power.Range, 1, false)[1]
	if not first then
		return false
	end
	local start = aim.Root.Position
	local straight = EnemyService.Centre(first) - start
	local shots = {}
	for i = 1, power.Count do
		-- Later blades fan out to either side of the first.
		local turn = math.rad(16) * math.ceil((i - 1) / 2) * (if i % 2 == 0 then 1 else -1)
		local path = CFrame.Angles(0, turn, 0) * straight.Unit * PowerConfig.SawReach
		shots[i] = { From = start, Path = path, Wait = 0, Time = PowerConfig.SawSeconds }
		task.spawn(function()
			local crit, scale = CombatService.RollCrit(stats)
			local cut: { [any]: number } = {}
			local begun = os.clock()
			repeat
				task.wait(0.08)
				local t = (os.clock() - begun) / PowerConfig.SawSeconds
				local at = start + path * PowerConfig.SawOut(t)
				-- Once on the way out and once on the way back.
				local leg = if t < 0.5 then 1 else 2
				for _, enemy in ipairs(EnemyService.InRadius(at, power.Radius)) do
					if cut[enemy] ~= leg then
						cut[enemy] = leg
						CombatService.Hurt(player, enemy, power.Damage * scale, crit)
					end
				end
			until t >= 1
		end)
	end
	announce(player, "Saw", power.Cooldown, { Shots = shots })
	return true
end

local function stepPlayer(player: Player, now: number)
	local powers = LoadoutService.GetPowers(player)
	if #powers == 0 then
		return
	end
	local stats = LoadoutService.GetStats(player)
	local aim = aimOf(player)
	if not stats or not aim then
		return
	end
	local timers = readyAt[player]
	if not timers then
		timers = {}
		readyAt[player] = timers
	end
	for _, owned in ipairs(powers) do
		if now >= (timers[owned.Id] or 0) then
			local power = PowerConfig.Get(owned.Id) :: PowerConfig.Power
			local numbers = PowerConfig.Resolve(power, owned.Mark, stats)
			if casts[owned.Id](player, aim, numbers, stats) then
				timers[owned.Id] = now + numbers.Cooldown
			end
		end
	end
end

local started = false

function PowerService.Start()
	if started then
		return
	end
	started = true

	Players.PlayerRemoving:Connect(function(player)
		readyAt[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.1)
			for _, player in ipairs(Players:GetPlayers()) do
				local ok, err = pcall(stepPlayer, player, os.clock())
				if not ok then
					log:Error("power failed for %s: %s", player.Name, tostring(err))
				end
			end
		end
	end)
	log:Info("started")
end

return PowerService
