--!strict
--[[
	ElementService — what fire and frost do to an enemy after the hit.

	Both are a few fields on the enemy itself, so they vanish with it:
	  Burn         damage still to come, dealt a share at a time
	  BurnBy       who gets the credit
	  FrostUntil   slowed until then, by Slow (EnemyService does the slowing)
	  FrostBy      who froze it, for team combos (see CombatService)
	  SolidUntil   cannot move or attack at all until then

	Shock has no after-effect, so it lives in CombatService with the hits.
	Numbers are in ElementConfig, and the upgrades to them in UpgradeConfig.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ElementConfig = require(ReplicatedStorage:WaitForChild("Config").ElementConfig)
local EnemyNet = require(ReplicatedStorage:WaitForChild("Modules").EnemyNet)
local Remotes = require(ReplicatedStorage:WaitForChild("Modules").Remotes)

local EnemyService = require(script.Parent.EnemyService)
local LoadoutService = require(script.Parent.LoadoutService)

type Enemy = EnemyService.Enemy
type Hurt = (player: Player, enemy: any, damage: number, crit: boolean) -> ()

local ElementService = {}

local STUN_REST = 1.6

-- Everyone burning or frozen right now.
local affected: { [Enemy]: boolean } = {}
local hurt: Hurt

local function showStatus(enemy: Enemy, now: number)
	local bits = (if enemy.Burn > 0 then ElementConfig.Burning else 0)
		+ (if enemy.FrostUntil > now then ElementConfig.Frozen else 0)
		+ (if (enemy.SolidUntil or 0) > now and not enemy.Stunned then ElementConfig.Solid else 0)
		+ (if enemy.Elite then enemy.Elite.Bit else 0)
	if bits ~= enemy.Status then
		enemy.Status = bits
		EnemyService.PushEvent(EnemyNet.Op.Status, enemy.Id, bits)
	end
end

local function ignite(player: Player, enemy: Enemy, damage: number, now: number)
	if enemy.Burn <= 0 then
		enemy.NextBurnAt = now + ElementConfig.BurnTick
	end
	enemy.Burn += damage
	enemy.BurnBy = player
	affected[enemy] = true
end

--[[ A hit of `damage` from something with this element landed and did not kill.
     `chill` is a stronger slow than usual, which a boss shrugs off. ]]
function ElementService.Apply(player: Player, enemy: Enemy, element: string?, damage: number, chill: number?)
	local stats = LoadoutService.GetStats(player)
	if not stats or enemy.Health <= 0 then
		return
	end
	local now = os.clock()
	if element == "Fire" then
		ignite(player, enemy, damage * ElementConfig.BurnShare * stats.BurnDamage, now)
	elseif element == "Frost" then
		-- The strongest slow wins, for as long as anyone keeps it going.
		local slow = if chill and not enemy.Boss then math.max(chill, stats.Slow) else stats.Slow
		enemy.Slow = if enemy.FrostUntil > now then math.max(enemy.Slow, slow) else slow
		enemy.FrostBy = player
		enemy.FrostUntil = now + ElementConfig.FrostSeconds
		affected[enemy] = true
	else
		return
	end
	showStatus(enemy, now)
end

--[[ Freezes one solid: it cannot move or attack. A boss, its hands and a catapult only slow
     down, and so does something in the middle of a leap. ]]
function ElementService.Freeze(player: Player, enemy: Enemy, seconds: number)
	if enemy.Health <= 0 then
		return
	end
	ElementService.Apply(player, enemy, "Frost", 0, 0.6)
	if enemy.Boss or enemy.Master or enemy.Machine or enemy.Leap or enemy.Thrown then
		return
	end
	local now = os.clock()
	enemy.SolidUntil = now + seconds
	enemy.Stunned = false
	enemy.FrostUntil = math.max(enemy.FrostUntil, now + seconds)
	enemy.LandAt, enemy.LandOn, enemy.Fired = nil, nil, 0 -- whatever blow it was about to land
	affected[enemy] = true
	showStatus(enemy, now)
end

--[[ Holds one still for a moment, with no ice on it. Not again until it has had as long to
     move as STUN_REST, or a crowd would never get anywhere. ]]
function ElementService.Stun(enemy: Enemy, seconds: number)
	local now = os.clock()
	if enemy.Health <= 0 or enemy.Boss or enemy.Master or enemy.Machine or enemy.Leap or enemy.Thrown
		or now < (enemy.SolidUntil or 0) or now < (enemy.StunnableAt or 0)
	then
		return
	end
	enemy.SolidUntil, enemy.Stunned = now + seconds, true
	enemy.StunnableAt = now + seconds + STUN_REST
	enemy.LandAt, enemy.LandOn, enemy.Fired = nil, nil, 0
end

--[[ An enemy has just died. With Wildfire, whoever stands near it catches. ]]
function ElementService.Died(enemy: Enemy)
	local player = enemy.BurnBy
	local stats = player and LoadoutService.GetStats(player)
	if not player or not stats or enemy.Burn <= 0 or stats.Wildfire <= 0 then
		return
	end
	local now = os.clock()
	local damage = enemy.MaxHealth * ElementConfig.WildfireShare * stats.Wildfire * stats.BurnDamage
	for _, near in ipairs(EnemyService.InRadius(EnemyService.Centre(enemy), ElementConfig.WildfireRadius)) do
		ignite(player, near, damage, now)
		showStatus(near, now)
	end
end

-- Burning ground, from a gun with Scorch.
type Patch = { Player: Player, Position: Vector3, Radius: number, Damage: number, Until: number, NextAt: number }
local patches: { Patch } = {}

--[[ Sets the ground alight, unless it already is there. `damage` is per bite. ]]
function ElementService.Scorch(player: Player, position: Vector3, radius: number, damage: number)
	local own = 0
	for _, patch in ipairs(patches) do
		if patch.Player == player then
			own += 1
			if (patch.Position - position).Magnitude < radius * 0.8 then
				return
			end
		end
	end
	if own >= ElementConfig.ScorchMax then
		return
	end
	local now = os.clock()
	table.insert(patches, {
		Player = player, Position = position, Radius = radius, Damage = damage,
		Until = now + ElementConfig.ScorchSeconds, NextAt = now + ElementConfig.ScorchTick,
	})
	local fx = Remotes.Get("FXEvent") :: RemoteEvent
	fx:FireAllClients({ Kind = "Scorch", Pos = position, Radius = radius, Seconds = ElementConfig.ScorchSeconds })
end

local function burnGround(now: number)
	for i = #patches, 1, -1 do
		local patch = patches[i]
		local stats = LoadoutService.GetStats(patch.Player)
		if now >= patch.Until or not patch.Player.Parent or not stats then
			table.remove(patches, i)
		elseif now >= patch.NextAt then
			patch.NextAt = now + ElementConfig.ScorchTick
			for _, enemy in ipairs(EnemyService.InRadius(patch.Position, patch.Radius)) do
				ignite(patch.Player, enemy, patch.Damage * stats.BurnDamage, now)
				showStatus(enemy, now)
			end
		end
	end
end

local function step(now: number)
	burnGround(now)
	-- A copy: a burn that kills can set light to others while we loop.
	for enemy in pairs(table.clone(affected)) do
		if EnemyService.Get(enemy.Id) ~= enemy then
			affected[enemy] = nil
			continue
		end
		local player = enemy.BurnBy
		if enemy.Burn > 0 and now >= enemy.NextBurnAt then
			enemy.NextBurnAt = now + ElementConfig.BurnTick
			-- A share of what is left, so new hits flare up and old ones fade.
			local amount = math.max(enemy.Burn * ElementConfig.BurnPerTick, math.min(enemy.Burn, 4))
			enemy.Burn -= amount
			if player and player.Parent then
				hurt(player, enemy, amount, false)
			else
				enemy.Burn = 0
			end
		end
		if enemy.Health > 0 then
			showStatus(enemy, now)
			if enemy.Status == (if enemy.Elite then enemy.Elite.Bit else 0) then
				affected[enemy] = nil
			end
		end
	end
end

local started = false

--[[ Started by CombatService, which hands over how damage is dealt. ]]
function ElementService.Start(deal: Hurt)
	if started then
		return
	end
	started = true
	hurt = deal
	task.spawn(function()
		while true do
			task.wait(0.1)
			step(os.clock())
		end
	end)
end

return ElementService
