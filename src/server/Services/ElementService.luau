--!strict
--[[
	ElementService — what fire and frost do to an enemy after the hit.

	Both are a few fields on the enemy itself, so they vanish with it:
	  Burn         damage still to come, dealt a share at a time
	  BurnBy       who gets the credit
	  FrostUntil   slowed until then, by Slow (EnemyService does the slowing)

	Shock has no after-effect, so it lives in CombatService with the hits.
	Numbers are in ElementConfig, and the upgrades to them in UpgradeConfig.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ElementConfig = require(ReplicatedStorage:WaitForChild("Config").ElementConfig)
local EnemyNet = require(ReplicatedStorage:WaitForChild("Modules").EnemyNet)

local EnemyService = require(script.Parent.EnemyService)
local LoadoutService = require(script.Parent.LoadoutService)

type Enemy = EnemyService.Enemy
type Hurt = (player: Player, enemy: any, damage: number, crit: boolean) -> ()

local ElementService = {}

-- Everyone burning or frozen right now.
local affected: { [Enemy]: boolean } = {}
local hurt: Hurt

local function showStatus(enemy: Enemy, now: number)
	local bits = (if enemy.Burn > 0 then ElementConfig.Burning else 0)
		+ (if enemy.FrostUntil > now then ElementConfig.Frozen else 0)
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

--[[ A hit of `damage` from something with this element landed and did not kill. ]]
function ElementService.Apply(player: Player, enemy: Enemy, element: string?, damage: number)
	local stats = LoadoutService.GetStats(player)
	if not stats or enemy.Health <= 0 then
		return
	end
	local now = os.clock()
	if element == "Fire" then
		ignite(player, enemy, damage * ElementConfig.BurnShare * stats.BurnDamage, now)
	elseif element == "Frost" then
		-- The strongest slow wins, for as long as anyone keeps it going.
		enemy.Slow = if enemy.FrostUntil > now then math.max(enemy.Slow, stats.Slow) else stats.Slow
		enemy.FrostUntil = now + ElementConfig.FrostSeconds
		affected[enemy] = true
	else
		return
	end
	showStatus(enemy, now)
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

local function step(now: number)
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
			if enemy.Status == 0 then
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
