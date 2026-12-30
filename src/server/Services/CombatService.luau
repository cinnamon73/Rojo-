--!strict
--[[
	CombatService — bullets, explosions and kill rewards.

	The client says "these guns fired, these are the enemies they hit", twenty
	times a second. It never says how much damage. LoadoutService decides whether
	each shot was possible at all (loaded, not firing too fast); this checks that
	each claimed hit is somewhere that enemy really is and within the gun's
	range, then rolls the damage.

	Hits are taken from the shooter's screen rather than re-traced here on
	purpose: enemies are slightly further along on the server, and re-tracing
	would turn shots that visibly landed into misses. Known limit: walls are not
	re-checked, so a cheater could shoot through one.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Modules = ReplicatedStorage:WaitForChild("Modules")

local ElementConfig = require(ReplicatedStorage:WaitForChild("Config").ElementConfig)
local GunConfig = require(ReplicatedStorage:WaitForChild("Config").GunConfig)
local WaveConfig = require(ReplicatedStorage:WaitForChild("Config").WaveConfig)
local Logger = require(Modules.Logger)
local Remotes = require(Modules.Remotes)

local BoostService = require(script.Parent.BoostService)
local DataService = require(script.Parent.DataService)
local ElementService = require(script.Parent.ElementService)
local EnemyService = require(script.Parent.EnemyService)
local HurtService = require(script.Parent.HurtService)
local LoadoutService = require(script.Parent.LoadoutService)
local QuestService = require(script.Parent.QuestService)
local StatsService = require(script.Parent.StatsService)
local NetGuard = require(script.Parent.NetGuard)
local ReplicationService = require(script.Parent.ReplicationService)

local log = Logger.new("CombatService")
local random = Random.new()

local CombatService = {}

-- Slack for a player moving at grapple speed: 150 studs/s for ~0.15s of lag.
local RANGE_MARGIN = 25
-- Slack between where an enemy was on the shooter's screen and where it is.
local HIT_MARGIN = 9
local VOLATILE_RADIUS = 9
local VOLATILE_SHARE = 0.5
-- Lightning drawn per send. The rest still hurts, it just is not seen.
local MAX_ZAPS = 4
-- Most explosions one shot of a Volatile gun can set off.
local MAX_VOLATILE = 4
-- Each bite of burning ground, as a share of one pellet.
local SCORCH_SHARE = 1.4
-- Combo words one player is shown per send.
local MAX_COMBOS = 3
-- A skull is far quicker than an enemy, so it gets more.
local SKULL_MARGIN = 16
-- More than eight guns could fire in one batch, even after a hitch.
local MAX_SHOTS = 48

local function isPosition(value: any): boolean
	-- NaN is the one number not equal to itself.
	return typeof(value) == "Vector3" and value == value and value.Magnitude < 1e5
end

local function fxToOthers(shooter: Player?, payload: any)
	local fx = Remotes.Get("FXEvent") :: RemoteEvent
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= shooter then
			fx:FireClient(player, payload)
		end
	end
end

-- Eight guns land a hundred hits a second. Numbers are added up per enemy and
-- sent as one list, twenty times a second.
type Tally = { Id: number, Pos: Vector3, Amount: number, Crit: boolean, Killed: boolean }
local tallies: { [Player]: { [any]: Tally } } = {}

local function dealt(player: Player, enemy: any, position: Vector3, amount: number, crit: boolean, killed: boolean)
	local list = tallies[player]
	if not list then
		list = {}
		tallies[player] = list
	end
	local tally = list[enemy]
	if tally then
		tally.Pos = position
		tally.Amount += amount
		tally.Crit = tally.Crit or crit
		tally.Killed = tally.Killed or killed
	else
		list[enemy] = { Id = enemy.Id, Pos = position, Amount = amount, Crit = crit, Killed = killed }
	end
end

local function sendTallies()
	local remote = Remotes.Get("CombatEvent") :: RemoteEvent
	for player, list in pairs(tallies) do
		tallies[player] = nil
		if player.Parent then
			local hits = {}
			for _, tally in pairs(list) do
				table.insert(hits, tally)
			end
			remote:FireClient(player, { Kind = "Damage", Hits = hits })
		end
	end
end

-- Team combos since the last send. Both players see them.
local combos: { [Player]: { any } } = {}

local function combo(word: string, element: string, position: Vector3, one: Player, other: Player)
	for _, player in ipairs({ one, other }) do
		local list = combos[player] or {}
		combos[player] = list
		if #list < MAX_COMBOS then
			table.insert(list, { Word = word, Element = element, Pos = position })
		end
	end
end

local function sendCombos()
	local remote = Remotes.Get("CombatEvent") :: RemoteEvent
	for player, list in pairs(combos) do
		combos[player] = nil
		if player.Parent then
			remote:FireClient(player, { Kind = "Combo", Combos = list })
		end
	end
end

-- Shocks since the last send, each a list of points.
local zaps: { { Vector3 } } = {}

local function sendZaps()
	if #zaps > 0 then
		local fx = Remotes.Get("FXEvent") :: RemoteEvent
		fx:FireAllClients({ Kind = "Zaps", Paths = zaps })
		zaps = {}
	end
end

--[[ The friend whose ice this enemy is in, if it is not your own. ]]
local function frozenBy(enemy: any, player: Player): Player?
	local friend = enemy.FrostBy
	return if os.clock() < enemy.FrostUntil and friend ~= player and friend and friend.Parent then friend else nil
end

--[[ The blast of a combo. Its own hits never start another. ]]
local function comboBlast(player: Player, position: Vector3, radius: number, damage: number, element: string)
	for _, enemy in ipairs(EnemyService.InRadius(position, radius)) do
		CombatService.Hurt(player, enemy, damage, false, true)
	end
	local fx = Remotes.Get("FXEvent") :: RemoteEvent
	fx:FireAllClients({ Kind = "Blast", Pos = position, Radius = radius, Element = element })
end

--[[ One hit from any source. PowerService and ElementService use it too.
     `alone` is a hit that must not start a team combo. ]]
function CombatService.Hurt(player: Player, enemy: any, damage: number, crit: boolean, alone: boolean?)
	local position = EnemyService.Centre(enemy)
	local stats = LoadoutService.GetStats(player)
	local iceFriend = if alone then nil else frozenBy(enemy, player)
	if stats and stats.Shatter > 0 and os.clock() < enemy.FrostUntil then
		damage *= 1 + stats.Shatter
	end
	local amount = EnemyService.Damage(enemy, math.floor(damage + 0.5), player)
	if amount > 0 then
		dealt(player, enemy, position, amount, crit, enemy.Health <= 0)
		if enemy.Health <= 0 then
			ElementService.Died(enemy)
			if iceFriend then
				combo("SHATTER", "Frost", position, player, iceFriend)
				comboBlast(player, position, ElementConfig.ShatterRadius, enemy.MaxHealth * ElementConfig.ShatterShare, "Frost")
			end
		elseif crit and not alone and enemy.Burn > 0 then
			local fireFriend = enemy.BurnBy
			if fireFriend and fireFriend ~= player and fireFriend.Parent then
				local left = enemy.Burn
				enemy.Burn = 0
				combo("DETONATE", "Fire", position, player, fireFriend)
				comboBlast(player, position, ElementConfig.DetonateRadius, left * ElementConfig.DetonateScale, "Fire")
			end
		end
	end
end

--[[ A chance for a hit to jump to the nearest few enemies, or a certainty. ]]
local function shock(player: Player, enemy: any, damage: number, certain: boolean?)
	local stats = LoadoutService.GetStats(player)
	if not stats or not certain and random:NextNumber() * 100 >= stats.ShockChance then
		return
	end
	local from = EnemyService.Centre(enemy)
	local near = {}
	for _, other in ipairs(EnemyService.InRadius(from, ElementConfig.ShockRadius)) do
		if other ~= enemy then
			table.insert(near, { Enemy = other, Distance = (EnemyService.Centre(other) - from).Magnitude })
		end
	end
	if #near == 0 then
		return
	end
	table.sort(near, function(a, b)
		return a.Distance < b.Distance
	end)
	local path = { from }
	local jumps, share = stats.ShockJumps, ElementConfig.ShockShare
	local friend = frozenBy(enemy, player)
	if friend then
		jumps, share = jumps + ElementConfig.ConductJumps, 1
		combo("CONDUCT", "Shock", from, player, friend)
	end
	for i = 1, math.min(#near, jumps) do
		table.insert(path, EnemyService.Centre(near[i].Enemy))
		CombatService.Hurt(player, near[i].Enemy, damage * share, false)
	end
	if #zaps < MAX_ZAPS then
		table.insert(zaps, path)
	end
end

function CombatService.Explode(player: Player, position: Vector3, radius: number, damage: number, crit: boolean, element: string?)
	local closest, closestDistance = nil, math.huge
	for _, enemy in ipairs(EnemyService.InRadius(position, radius)) do
		local distance = (EnemyService.Centre(enemy) - position).Magnitude
		local amount = damage * (1 - 0.5 * math.clamp(distance / radius, 0, 1))
		CombatService.Hurt(player, enemy, amount, crit)
		EnemyService.KnockDown(enemy)
		ElementService.Apply(player, enemy, element, amount)
		if distance < closestDistance then
			closest, closestDistance = enemy, distance
		end
	end
	EnemyService.BlastSkulls(position, radius)
	-- One blast is one shock, however many it caught.
	if element == "Shock" and closest then
		shock(player, closest, damage)
	end
	local fx = Remotes.Get("FXEvent") :: RemoteEvent
	fx:FireAllClients({ Kind = "Blast", Pos = position, Radius = radius, Element = element })
end

--[[ More blasts on the nearest few enemies around a first one, one after another. ]]
local function chain(player: Player, position: Vector3, gun: GunConfig.Gun, shot: any, element: string?)
	local config = gun.Chain :: any
	local near = {}
	for _, enemy in ipairs(EnemyService.InRadius(position, config.Radius)) do
		table.insert(near, { Position = EnemyService.Centre(enemy), Distance = (EnemyService.Centre(enemy) - position).Magnitude })
	end
	table.sort(near, function(a, b)
		return a.Distance < b.Distance
	end)
	-- Spread over whoever is there, not all on the one it hit.
	local count = math.min(config.Count, #near)
	for i = 1, count do
		local at = near[math.ceil(i * #near / count)].Position
		task.delay(0.09 * i, function()
			if player.Parent then
				CombatService.Explode(player, at, shot.BlastRadius * 0.75, shot.Damage * config.Share, false, element)
			end
		end)
	end
end

--[[ Rolls a critical hit: whether, and how much to multiply by. ]]
function CombatService.RollCrit(stats: any, bonus: number?): (boolean, number)
	local crit = random:NextNumber() * 100 < stats.CritChance + (bonus or 0)
	return crit, if crit then 1 + stats.CritDamage else 1
end

--[[ One shot of one gun. Returns where its bullets went, for other players. ]]
local function fireOne(player: Player, origin: Vector3, slot: any, hits: any, ends: any): any
	if type(hits) ~= "table" or type(ends) ~= "table" then
		return nil
	end
	local gunId, shot, stats, element = LoadoutService.TryShoot(player, slot)
	if not gunId or not stats then
		return nil
	end

	local gun = GunConfig.Get(gunId) :: GunConfig.Gun
	local reach = shot.Range + RANGE_MARGIN
	local paths: { Vector3 } = {}
	for i = 1, math.min(#ends, shot.Pellets) do
		if isPosition(ends[i]) and (ends[i] - origin).Magnitude <= reach + RANGE_MARGIN then
			table.insert(paths, ends[i])
		end
	end
	local seen = { Gun = gunId, Element = element, Ends = paths }

	local crit, critScale = CombatService.RollCrit(stats, gun.CritBonus)
	if shot.BlastRadius > 0 then
		if paths[1] then
			CombatService.Explode(player, paths[1], shot.BlastRadius, shot.Damage * critScale, crit, element)
			for _, enemy in ipairs(EnemyService.InRadius(paths[1], shot.BlastRadius)) do
				EnemyService.Provoke(enemy, player)
			end
			if gun.Chain then
				chain(player, paths[1], gun, shot, element)
			end
		end
		return seen
	end

	-- Pellets are totalled per enemy, so a shotgun shows one big number.
	local counts: { [any]: number } = {}
	for i = 1, math.min(#hits, shot.Pellets * (1 + shot.Pierce)) do
		local hit = hits[i]
		local enemy = type(hit) == "table" and EnemyService.Get(hit.Id)
		local position = type(hit) == "table" and hit.Pos
		if not enemy and isPosition(position) and (position - origin).Magnitude <= reach then
			EnemyService.ShootSkull(hit.Id, position, SKULL_MARGIN)
		end
		if enemy
			and EnemyService.CanHurt(enemy, player)
			and isPosition(position)
			and (position - origin).Magnitude <= reach
			and (position - EnemyService.Centre(enemy)).Magnitude
				<= enemy.Definition.Appearance.Hitbox.Magnitude / 2 + HIT_MARGIN
		then
			-- One bullet passes through each enemy once.
			counts[enemy] = math.min((counts[enemy] or 0) + 1, shot.Pellets)
		end
	end

	local blasts = 0
	for enemy, count in pairs(counts) do
		local position = EnemyService.Centre(enemy)
		local damage = shot.Damage * count * critScale * random:NextNumber(0.95, 1.05)
		CombatService.Hurt(player, enemy, damage, crit)
		EnemyService.Provoke(enemy, player)
		EnemyService.KnockDown(enemy)
		if gun.Execute and not enemy.Boss and enemy.Health > 0 and enemy.Health < enemy.MaxHealth * gun.Execute then
			-- Its last breath is one more hit, so credit and rewards work as ever.
			local left = enemy.Health
			enemy.Health = 1
			enemy.DamageBy[player] = (enemy.DamageBy[player] or 0) + left
			CombatService.Hurt(player, enemy, 1, true)
		end
		if element == "Shock" or gun.CritShock and crit then
			shock(player, enemy, damage, gun.CritShock and crit)
		end
		if element ~= "Shock" then
			ElementService.Apply(player, enemy, element, damage, gun.Chill)
		end
		if gun.Scorch then
			ElementService.Scorch(player, Vector3.new(enemy.X, enemy.Y, enemy.Z), gun.Scorch, shot.Damage * SCORCH_SHARE)
		end
		if gun.Volatile and blasts < MAX_VOLATILE
			or stats.CritBlast and crit and blasts < 1 -- see PactConfig
			or random:NextNumber() * 100 < stats.ExplodeChance then
			blasts += 1
			CombatService.Explode(player, position, VOLATILE_RADIUS * stats.Area, shot.Damage * count * VOLATILE_SHARE, false)
		end
	end
	return seen
end

--[[ `shots` is a list of { gun slot, hits, ends }. ]]
function CombatService.Fire(player: Player, shots: any)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if type(shots) ~= "table" or not root or not humanoid or humanoid.Health <= 0 or HurtService.IsDown(player) then
		return
	end

	local seen = {}
	for i = 1, math.min(#shots, MAX_SHOTS) do
		local shot = shots[i]
		if type(shot) == "table" then
			local path = fireOne(player, root.Position, shot[1], shot[2], shot[3])
			if path then
				table.insert(seen, path)
			end
		end
	end
	if #seen > 0 then
		fxToOthers(player, { Kind = "Shots", UserId = player.UserId, Shots = seen })
	end
end

-- Kills come dozens a second; the profile is sent at most once a second.
local changed: { [Player]: boolean } = {}

local function onEnemyKilled(player: Player, definition: any, _: Vector3, _: string, elite: boolean)
	LoadoutService.OnKill(player, elite)
	StatsService.Count(player, "Kills")
	if definition.IsBoss then
		StatsService.Count(player, "Bosses")
		QuestService.CountAll("Bosses")
	end
	QuestService.Count(player, "Kills", 1)
	if definition.Id == "Catapult" then
		QuestService.CountAll("Catapult")
	else
		QuestService.Count(player, definition.Id, 1)
	end

	local profile = DataService.Get(player)
	if not profile then
		return
	end

	BoostService.Earn(player, definition.CoinReward * (if elite then WaveConfig.EliteCoins else 1))
	changed[player] = true
end

local started = false

function CombatService.Start()
	if started then
		return
	end
	started = true

	ElementService.Start(CombatService.Hurt)
	NetGuard.OnEvent("FireRequest", CombatService.Fire)

	-- Cosmetic: other players see the rope.
	NetGuard.OnEvent("GrappleRequest", function(player, position)
		if position ~= nil and not isPosition(position) then
			return
		end
		fxToOthers(player, { Kind = "Grapple", UserId = player.UserId, Pos = position })
	end)

	EnemyService.EnemyKilled:Connect(onEnemyKilled)
	Players.PlayerRemoving:Connect(function(player)
		tallies[player] = nil
		combos[player] = nil
		changed[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.05)
			sendTallies()
			sendCombos()
			sendZaps()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			for player in pairs(changed) do
				changed[player] = nil
				if player.Parent then
					ReplicationService.Push(player)
				end
			end
		end
	end)
	log:Info("started")
end

return CombatService
