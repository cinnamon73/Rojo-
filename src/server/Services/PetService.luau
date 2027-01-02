--!strict
--[[
	PetService — hatching eggs, who has which pets, and what the pets do in a run.

	What someone owns is in their profile, under Pets:
	  Owned      how many copies of each, by id. Copies make levels (PetConfig.LevelOf)
	  Equipped   ids of the ones that come along
	  Eggs       how many they have ever opened; the first is free
	  Pity       how many in a row without an Epic or better

	Which ones are out is the Pets attribute on the Player, for every client to draw.
	Each has a Mind here: where it is, and who it is after. Ten times a second it is walked on
	and hits someone or does its own thing if it can, and everyone is told. The damage lands when the thing arrives.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local LobbyConfig = require(Config.LobbyConfig)
local PetConfig = require(Config.PetConfig)
local ShopConfig = require(Config.ShopConfig)
local Modules = ReplicatedStorage:WaitForChild("Modules")
local RunPhase = require(Modules.RunPhase)
local Logger = require(Modules.Logger)
local Remotes = require(Modules.Remotes)

local BoostService = require(script.Parent.BoostService)
local CombatService = require(script.Parent.CombatService)
local CrystalService = require(script.Parent.CrystalService)
local DataService = require(script.Parent.DataService)
local ElementService = require(script.Parent.ElementService)
local EnemyService = require(script.Parent.EnemyService)
local HurtService = require(script.Parent.HurtService)
local LoadoutService = require(script.Parent.LoadoutService)
local NetGuard = require(script.Parent.NetGuard)
local PassService = require(script.Parent.PassService)
local PowerService = require(script.Parent.PowerService)
local QuestService = require(script.Parent.QuestService)
local ReplicationService = require(script.Parent.ReplicationService)

local log = Logger.new("PetService")
local random = Random.new()

local PetService = {}

type Out = { Id: string, Level: number }

local out: { [Player]: { Out } } = {}
local readyAt: { [Player]: { [string]: number } } = {}
-- How long it stands still for its own thing, where that is not a moment.
local BUSY = { Charge = 0.6, Whirl = 0.7, Breath = 0.9, Beam = 1.15, Slam = 0.8, Bite = 0.45, Roar = 0.6, Souls = 1 } :: { [string]: number }
local wallParams = RaycastParams.new()
wallParams.RespectCanCollide = true
wallParams.FilterType = Enum.RaycastFilterType.Include
local FARTHEST = 1000 -- from its owner, for anything it does

local reborn: { [Player]: boolean } = {} -- has had their second life this run
local runState: Instance

--========================================================================
-- Owning them
--========================================================================

--[[ Everyone sees the pets someone has out, in the order they were picked. ]]
local function show(player: Player, profile: any)
	local owned = profile.Pets.Owned
	local list, words = {}, {}
	for _, id in ipairs(profile.Pets.Equipped) do
		local level = PetConfig.LevelOf(owned[id] or 0)
		local pet = PetConfig.Get(id)
		if pet and level > 0 and #list < PetConfig.MaxOut and (not pet.Owner or PassService.IsOwner(player)) then
			table.insert(list, { Id = id, Level = level })
			table.insert(words, id .. ":" .. level)
		end
	end
	out[player] = list
	player:SetAttribute("Pets", table.concat(words, ","))
end

--[[ An owner's own pets are theirs from the start, and come along the first time. ]]
local function arrive(player: Player, profile: any)
	if PassService.IsOwner(player) then
		local mine = profile.Pets
		for _, id in ipairs(PetConfig.Order) do
			if (PetConfig.Get(id) :: PetConfig.Pet).Owner and not mine.Owned[id] then
				mine.Owned[id] = PetConfig.Copies[PetConfig.MaxLevel]
				while #mine.Equipped >= PetConfig.MaxOut do
					table.remove(mine.Equipped)
				end
				table.insert(mine.Equipped, 1, id)
			end
		end
	end
	show(player, profile)
end

local function inLobby(player: Player): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return RunPhase.Of(player) == "Lobby" and root ~= nil and LobbyConfig.OnIsland(root.Position)
end

local EPIC = table.find(PetConfig.Rarities, "Epic") :: number

--[[ One roll of an egg. `sure` leaves out everything under Epic. ]]
local function roll(egg: PetConfig.Egg, sure: boolean, luck: number): string
	local odds = PetConfig.OddsOf(egg, luck)
	local total = 0
	local open: { { Rarity: string, Weight: number } } = {}
	for place, rarity in ipairs(PetConfig.Rarities) do
		local weight = odds[rarity] or 0
		if weight > 0 and (place >= EPIC or not sure) then
			total += weight
			table.insert(open, { Rarity = rarity, Weight = weight })
		end
	end
	local at = random:NextNumber() * total
	local rarity = open[1].Rarity
	for _, entry in ipairs(open) do
		rarity = entry.Rarity
		at -= entry.Weight
		if at <= 0 then
			break
		end
	end
	local pool = {}
	for _, id in ipairs(egg.Pets) do
		if (PetConfig.Get(id) :: PetConfig.Pet).Rarity == rarity then
			table.insert(pool, id)
		end
	end
	return pool[random:NextInteger(1, #pool)]
end

--[[ Rolls one that is already paid for, and puts it with their pets. ]]
local function hatchOne(player: Player, egg: PetConfig.Egg, profile: any): any
	local pets = profile.Pets
	local id = roll(egg, pets.Pity + 1 >= PetConfig.Pity, ShopConfig.LuckTimes(BoostService.Has(player, "Luck"), PassService.Has(player, "LuckyEggs"), PassService.Has(player, "VIP") and player:GetAttribute("PaidRandom") == true))
	local pet = PetConfig.Get(id) :: PetConfig.Pet
	local place = table.find(PetConfig.Rarities, pet.Rarity) or 1
	pets.Eggs += 1
	pets.Pity = if place >= EPIC then 0 else pets.Pity + 1

	local copies = pets.Owned[id] or 0
	local before = PetConfig.LevelOf(copies)
	local result: any = { Id = id, New = copies == 0, Before = before }
	if before >= PetConfig.MaxLevel then
		result.Refund = math.floor(egg.Price * PetConfig.Refund)
		profile.Currency.Coins += result.Refund
		result.Level = before
	else
		pets.Owned[id] = copies + 1
		result.Level = PetConfig.LevelOf(copies + 1)
	end
	-- A new pet comes along by itself while there is room for it.
	if result.New and #pets.Equipped < PetConfig.MaxOut then
		table.insert(pets.Equipped, id)
	end
	if place > EPIC then
		-- Not before the egg has opened on their own screen.
		task.delay(PetConfig.HatchSeconds + 0.5, function()
			ReplicationService.Announce(string.format("%s hatched %s!", player.DisplayName, pet.Name), pet.Rarity)
		end)
	end
	return result
end

local function hatch(player: Player, eggId: any, asked: any): any
	local egg = PetConfig.GetEgg(eggId)
	local profile = DataService.Get(player)
	local count = if asked == PetConfig.MaxHatch then PetConfig.MaxHatch else 1
	if not egg or not profile then
		return { Success = false, Error = "That egg is not for sale." }
	elseif not inLobby(player) then
		return { Success = false, Error = "Eggs only hatch on the island." }
	elseif count > 1 and not PassService.Has(player, "TripleHatch") then
		return { Success = false, Error = "You do not own Open 3x." }
	end
	local results = {}
	if RunService:IsStudio() and runState:GetAttribute("EggAsk") then
		-- For testing: opens for nothing, and nothing is kept.
		for i = 1, count do
			results[i] = { Id = roll(egg, false, false), New = true, Before = 0, Level = 1 }
		end
		return { Success = true, Results = results }
	end
	-- Eggs from the bag go first. The very first one of all is not in it.
	local free = math.min(ShopConfig.FreeEggs(profile, egg.Id), count)
	local price = egg.Price * (count - free)
	if profile.Currency.Coins < price then
		return { Success = false, Error = "Not enough coins." }
	end
	profile.Currency.Coins -= price
	local item = "Egg" .. egg.Id
	local spent = free - (if ShopConfig.FreeEggs({ Pets = profile.Pets }, egg.Id) > 0 then 1 else 0)
	if spent > 0 then
		local left = profile.Shop.Items[item] - spent
		profile.Shop.Items[item] = if left > 0 then left else nil
	end
	for i = 1, count do
		results[i] = hatchOne(player, egg, profile)
	end
	show(player, profile)
	QuestService.Count(player, "Eggs", count)
	ReplicationService.Push(player)
	return { Success = true, Results = results }
end

--[[ One more of a pet, from somewhere other than an egg. ]]
function PetService.Give(player: Player, id: string)
	local profile = DataService.Get(player)
	local pet = PetConfig.Get(id)
	if not profile or not pet then
		return
	end
	local pets = profile.Pets
	local copies = pets.Owned[id] or 0
	if PetConfig.LevelOf(copies) >= PetConfig.MaxLevel then
		profile.Currency.Coins += PetConfig.ScrapOf(pet)
		return
	end
	pets.Owned[id] = copies + 1
	if copies == 0 and #pets.Equipped < PetConfig.MaxOut then
		table.insert(pets.Equipped, id)
	end
	show(player, profile)
	log:Info("%s was given %s", player.Name, id)
end

--[[ Takes copies of a pet apart for coins: one, or every one of them. ]]
local function scrap(player: Player, id: any, all: any)
	local profile = DataService.Get(player)
	local pet = PetConfig.Get(id)
	if not profile or not pet or pet.Owner or not inLobby(player) then
		return
	end
	local pets = profile.Pets
	local copies = pets.Owned[id] or 0
	if copies < 1 then
		return
	end
	local count = if all == true then copies else 1
	pets.Owned[id] = if copies > count then copies - count else nil
	local at = table.find(pets.Equipped, id)
	if at and copies == count then
		table.remove(pets.Equipped, at)
	end
	profile.Currency.Coins += PetConfig.ScrapOf(pet) * count
	log:Info("%s took apart %d %s", player.Name, count, id)
	show(player, profile)
	ReplicationService.Push(player)
end

--[[ Their strongest ones come along, or none at all. ]]
local function pickMany(player: Player, best: boolean)
	local profile = DataService.Get(player)
	if not profile or not inLobby(player) then
		return
	end
	local owned = table.clone(profile.Pets.Owned)
	for id in pairs(owned) do
		local pet = PetConfig.Get(id)
		if pet and pet.Owner and not PassService.IsOwner(player) then
			owned[id] = nil
		end
	end
	profile.Pets.Equipped = if best then PetConfig.Best(owned) else {}
	show(player, profile)
	ReplicationService.Push(player)
end

--[[ Takes a pet along, or leaves it behind. The one out the longest makes room. ]]
local function pick(player: Player, id: any)
	if id == PetConfig.PickBest or id == PetConfig.PickNone then
		pickMany(player, id == PetConfig.PickBest)
		return
	end
	local profile = DataService.Get(player)
	if not profile or not PetConfig.Get(id) or not inLobby(player) or (profile.Pets.Owned[id] or 0) < 1 then
		return
	end
	local equipped = profile.Pets.Equipped
	local at = table.find(equipped, id)
	if at then
		table.remove(equipped, at)
	else
		while #equipped >= PetConfig.MaxOut do
			table.remove(equipped, 1)
		end
		table.insert(equipped, id)
	end
	show(player, profile)
	ReplicationService.Push(player)
end

--========================================================================
-- What they do
--========================================================================

type Mind = {
	Id: string, Pos: Vector3, Enemy: any, Friend: Player?, Avoid: any,
	Since: number, PickAt: number, StrikeAt: number, FarAt: number, BusyUntil: number, Home: boolean,
	Fetch: any, FetchUntil: number, Out: boolean, -- a crystal it is after; how long that comes before fighting; in a run
	Health: number, Most: number, -- 0 to 1, and of how much. Nothing gives any back
	Dead: number?, Safe: number, -- when it comes back; until when nothing can hurt it
	Prey: any, -- what enemies see of it
	Told: string?,
}
local minds: { [Player]: { [number]: Mind } } = {}
local tokens = 0 -- see Prey

type Numbers = { Damage: number, Strike: number, Radius: number, Heal: number, Level: number }

local function announce(player: Player, slot: number, pet: PetConfig.Pet, body: any)
	body.Kind = "Pet"
	body.UserId = player.UserId
	body.Slot = slot
	body.Pet = pet.Id
	;(Remotes.Get("FXEvent") :: RemoteEvent):FireAllClients(body)
end

--[[ Something has hit a pet. At nothing left it is gone for a minute. ]]
local function hurt(player: Player, slot: number, mind: Mind, amount: number)
	local now = os.clock()
	if mind.Dead or now < mind.Safe or not mind.Out then
		return
	end
	local share = PetConfig.HurtShare * (if mind.Enemy then 1 else PetConfig.HomeShare)
	mind.Health -= amount * share / math.max(mind.Most, 1)
	if mind.Health <= 0 then
		mind.Health, mind.Dead = 0, now + PetConfig.RespawnSeconds
		mind.Enemy, mind.Friend, mind.Fetch, mind.Avoid, mind.Home = nil, nil, nil, nil, true
		log:Info("%s's %s has fallen", player.Name, mind.Id)
	end
end

--[[ Lets everyone draw how a player's pets are doing. Nothing to say outside a run. ]]
local function tell(player: Player)
	local words = nil
	for slot in ipairs(out[player] or {}) do
		local mind = minds[player] and minds[player][slot]
		if mind and mind.Out then
			local word = if mind.Dead then string.format("%.1f", -(Workspace:GetServerTimeNow() + mind.Dead - os.clock())) else tostring(math.max(math.ceil(mind.Health * 100), 1))
			if mind.Dead and mind.Told then
				word = mind.Told -- the same words until it is back, or it would be sent again and again
			end
			mind.Told = if mind.Dead then word else nil
			words = if words then words .. "," .. word else word
		end
	end
	if player:GetAttribute("PetHealth") ~= words then
		player:SetAttribute("PetHealth", words)
	end
end

--[[ Gives everyone hurt near a point some health back. Who that was. ]]
local function heal(player: Player, from: Vector3, reach: number, amount: number): { number }
	local healed = {}
	for _, friend in ipairs(Players:GetPlayers()) do
		local character = friend.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if root and humanoid and humanoid.Health > 0 and humanoid.Health < humanoid.MaxHealth - 0.5
			and not HurtService.IsDown(friend) and (root.Position - from).Magnitude <= reach
		then
			humanoid.Health = math.min(humanoid.Health + amount * humanoid.MaxHealth / 100, humanoid.MaxHealth)
			table.insert(healed, friend.UserId)
		end
	end
	return healed
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

--[[ Whoever near a point has the least of their health left, if anyone is hurt. ]]
local function worst(from: Vector3, reach: number): Player?
	local best, least = nil, 0.99
	for _, friend in ipairs(Players:GetPlayers()) do
		local root = rootOf(friend)
		local humanoid = root and (root.Parent :: Instance):FindFirstChildOfClass("Humanoid")
		if root and humanoid and humanoid.Health > 0 and not HurtService.IsDown(friend) and (root.Position - from).Magnitude <= reach then
			local left = humanoid.Health / humanoid.MaxHealth
			if left < least then
				best, least = friend, left
			end
		end
	end
	return best
end

--[[ A little health for whoever needs it most. ]]
local function tend(player: Player, amount: number): { number }
	local root = rootOf(player)
	local friend = root and worst(root.Position, PetConfig.Care)
	local at = friend and rootOf(friend)
	return if at then heal(player, at.Position, 1, amount) else {}
end

--[[ Up to `count` enemies in reach of the pet and not too far from its owner, nearest
     first, and in plain sight of the pet unless what it throws goes over things. ]]
local function targets(player: Player, aim: any, range: number, count: number, lobbed: boolean): { any }
	local near = {}
	for _, enemy in ipairs(EnemyService.InRadius(aim.Eye, range)) do
		local centre = EnemyService.Centre(enemy)
		if (centre - aim.Owner).Magnitude <= FARTHEST and EnemyService.CanHurt(enemy, player) then
			table.insert(near, { Enemy = enemy, Away = (centre - aim.Eye).Magnitude })
		end
	end
	table.sort(near, function(a, b)
		return a.Away < b.Away
	end)
	local found = {}
	for i = 1, math.min(#near, math.max(10, count * 2)) do
		if #found < count and (lobbed or EnemyService.Visible(aim.Eye, near[i].Enemy)) then
			table.insert(found, near[i].Enemy)
		end
	end
	return found
end

--[[ The middle of the thickest bunch in range. ]]
local function crowd(player: Player, aim: any, range: number, radius: number): any
	local best, most = nil, 0
	for _, enemy in ipairs(targets(player, aim, range, 10, true)) do
		local near = #EnemyService.InRadius(EnemyService.Centre(enemy), radius * 0.8)
		if near > most then
			best, most = enemy, near
		end
	end
	return best
end

-- Each returns false if there was nothing for it to do.
local acts: { [string]: (Player, number, PetConfig.Pet, Numbers, any, any) -> boolean } = {}

acts.Bolt = function(player, slot, pet, numbers, aim, stats)
	local enemy = targets(player, aim, pet.Range, 1, false)[1]
	if not enemy then
		return false
	end
	local healed = if numbers.Heal > 0 then tend(player, numbers.Heal) else {}
	local centre = EnemyService.Centre(enemy)
	local flight = math.max((centre - aim.Eye).Magnitude / PetConfig.BoltSpeed, 0.15)
	announce(player, slot, pet, { Id = enemy.Id, Pos = centre, Time = flight, Healed = healed })
	task.delay(flight, function()
		local crit, scale = CombatService.RollCrit(stats)
		if pet.Radius then
			CombatService.Explode(player, EnemyService.Centre(enemy), numbers.Radius, numbers.Damage * scale, crit, pet.Element)
		else
			CombatService.Hurt(player, enemy, numbers.Damage * scale, crit)
			ElementService.Apply(player, enemy, pet.Element, numbers.Damage)
		end
	end)
	return true
end

acts.Bite = function(player, slot, pet, numbers, aim, stats)
	local enemy = targets(player, aim, pet.Range, 1, false)[1]
	if not enemy then
		return false
	end
	local healed = if numbers.Heal > 0 then tend(player, numbers.Heal) else {}
	announce(player, slot, pet, { Id = enemy.Id, Pos = EnemyService.Centre(enemy), Time = PetConfig.BiteSeconds, Healed = healed })
	minds[player][slot].Pos = Vector3.new(enemy.X, enemy.Y, enemy.Z)
	task.delay(PetConfig.BiteSeconds, function()
		local crit, scale = CombatService.RollCrit(stats)
		CombatService.Hurt(player, enemy, numbers.Damage * scale, crit)
	end)
	return true
end

--[[ One each for as many enemies as it has quills, or more for the last ones left. ]]
acts.Quills = function(player, slot, pet, numbers, aim, stats)
	local found = targets(player, aim, pet.Range, pet.Count or 1, false)
	if #found == 0 then
		return false
	end
	local shots = {}
	for i = 1, pet.Count or 1 do
		local enemy = found[1 + (i - 1) % #found]
		local centre = EnemyService.Centre(enemy)
		local flight = math.max((centre - aim.Eye).Magnitude / PetConfig.BoltSpeed, 0.15)
		shots[i] = { Id = enemy.Id, Pos = centre, Wait = (i - 1) * 0.07, Time = flight }
		task.delay((i - 1) * 0.07 + flight, function()
			local crit, scale = CombatService.RollCrit(stats)
			CombatService.Hurt(player, enemy, numbers.Damage * scale, crit)
		end)
	end
	announce(player, slot, pet, { Shots = shots })
	return true
end

acts.Heal = function(player, slot, pet, numbers, aim)
	local healed = heal(player, aim.Eye, pet.Range, numbers.Heal)
	if #healed == 0 then
		return false
	end
	announce(player, slot, pet, { Healed = healed })
	return true
end

acts.Zap = function(player, slot, pet, numbers, aim, stats)
	local first = targets(player, aim, pet.Range, 1, false)[1]
	if not first then
		return false
	end
	local chain, struck = { first }, { [first] = true }
	while #chain < (pet.Count or 1) do
		local from = EnemyService.Centre(chain[#chain])
		local best, nearest = nil, math.huge
		for _, enemy in ipairs(EnemyService.InRadius(from, PetConfig.ZapJump)) do
			local distance = (EnemyService.Centre(enemy) - from).Magnitude
			if not struck[enemy] and distance < nearest and EnemyService.CanHurt(enemy, player) then
				best, nearest = enemy, distance
			end
		end
		if not best then
			break
		end
		struck[best] = true
		table.insert(chain, best)
	end
	local points = {}
	for i, enemy in ipairs(chain) do
		points[i] = EnemyService.Centre(enemy)
	end
	announce(player, slot, pet, { Points = points })
	local crit, scale = CombatService.RollCrit(stats)
	for _, enemy in ipairs(chain) do
		CombatService.Hurt(player, enemy, numbers.Damage * scale, crit)
	end
	return true
end

acts.Goo = function(player, slot, pet, numbers, aim)
	local enemy = crowd(player, aim, pet.Range, numbers.Radius)
	if not enemy then
		return false
	end
	local spot = EnemyService.Ahead(enemy, PetConfig.LobSeconds)
	local seconds = pet.Seconds or 1
	announce(player, slot, pet, { Pos = spot, Radius = numbers.Radius, Seconds = seconds, Time = PetConfig.LobSeconds })
	task.delay(PetConfig.LobSeconds, function()
		for _ = 1, math.floor(seconds / 0.5) do
			for _, stuck in ipairs(EnemyService.InRadius(spot, numbers.Radius)) do
				if player.Parent and EnemyService.CanHurt(stuck, player) then
					CombatService.Hurt(player, stuck, numbers.Damage, false)
					ElementService.Apply(player, stuck, "Frost", 0, pet.Slow)
				end
			end
			task.wait(0.5)
		end
	end)
	return true
end

acts.Freeze = function(player, slot, pet, numbers, aim)
	local enemy = crowd(player, aim, pet.Range, numbers.Radius)
	if not enemy then
		return false
	end
	local centre = EnemyService.Centre(enemy)
	announce(player, slot, pet, { Pos = centre, Radius = numbers.Radius, Time = 0.35 })
	task.delay(0.35, function()
		local left = pet.Count or 1
		for _, caught in ipairs(EnemyService.InRadius(centre, numbers.Radius)) do
			if left > 0 and EnemyService.CanHurt(caught, player) then
				left -= 1
				CombatService.Hurt(player, caught, numbers.Damage, false)
				ElementService.Freeze(player, caught, (pet.Seconds or 1) + PetConfig.FreezePerLevel * (numbers.Level - 1))
			end
		end
	end)
	return true
end

acts.Slam = function(player, slot, pet, numbers, aim, stats)
	local enemy = crowd(player, aim, pet.Range, numbers.Radius)
	if not enemy then
		return false
	end
	local spot = EnemyService.Ahead(enemy, PetConfig.SlamSeconds)
	announce(player, slot, pet, { Pos = spot, Radius = numbers.Radius, Time = PetConfig.SlamSeconds })
	minds[player][slot].Pos = spot
	task.delay(PetConfig.SlamSeconds, function()
		local crit, scale = CombatService.RollCrit(stats)
		CombatService.Explode(player, spot + Vector3.new(0, 1, 0), numbers.Radius, numbers.Damage * scale, crit)
	end)
	return true
end

acts.Breath = function(player, slot, pet, numbers, aim)
	local enemy = targets(player, aim, pet.Range, 1, false)[1]
	if not enemy then
		return false
	end
	announce(player, slot, pet, { Id = enemy.Id, Pos = EnemyService.Centre(enemy), Time = PetConfig.BreathTicks * PetConfig.BreathTick })
	task.spawn(function()
		for tick = 1, PetConfig.BreathTicks do
			task.wait(PetConfig.BreathTick)
			local left = pet.Count or 1
			for _, burnt in ipairs(EnemyService.InRadius(EnemyService.Centre(enemy), numbers.Radius)) do
				if left > 0 and EnemyService.CanHurt(burnt, player) then
					left -= 1
					CombatService.Hurt(player, burnt, numbers.Damage, false)
					ElementService.Apply(player, burnt, pet.Element, numbers.Damage)
				end
			end
			if tick == PetConfig.BreathTicks and player.Parent then
				ElementService.Scorch(player, Vector3.new(enemy.X, enemy.Y, enemy.Z), numbers.Radius * 0.8, numbers.Damage)
			end
		end
	end)
	return true
end

acts.Meteor = function(player, slot, pet, numbers, aim, stats)
	local found = targets(player, aim, pet.Range, 14, true)
	if #found == 0 then
		return false
	end
	local shots = {}
	for i = 1, pet.Count or 1 do
		local enemy = found[1 + ((i - 1) * 3) % #found]
		local wait = (i - 1) * 0.22
		local spot = EnemyService.Ahead(enemy, wait + PetConfig.MeteorSeconds)
		shots[i] = { Pos = spot, Wait = wait }
		task.delay(wait + PetConfig.MeteorSeconds, function()
			local crit, scale = CombatService.RollCrit(stats)
			CombatService.Explode(player, spot + Vector3.new(0, 1, 0), numbers.Radius, numbers.Damage * scale, crit, pet.Element)
		end)
	end
	announce(player, slot, pet, { Shots = shots })
	return true
end

acts.Bomb = function(player, slot, pet, numbers, aim, stats)
	local found = targets(player, aim, pet.Range, 10, false)
	if #found == 0 then
		return false
	end
	local shots = {}
	for i = 1, pet.Count or 1 do
		local wait = (i - 1) * 0.16
		local spot = EnemyService.Ahead(found[1 + ((i - 1) * 3) % #found], wait + PetConfig.LobSeconds)
		shots[i] = { Pos = spot, Wait = wait }
		task.delay(wait + PetConfig.LobSeconds, function()
			local crit, scale = CombatService.RollCrit(stats)
			CombatService.Explode(player, spot + Vector3.new(0, 1, 0), numbers.Radius, numbers.Damage * scale, crit)
		end)
	end
	announce(player, slot, pet, { Shots = shots })
	return true
end

acts.Roots = function(player, slot, pet, numbers, aim, stats)
	local found = targets(player, aim, pet.Range, 12, false)
	if #found == 0 then
		return false
	end
	local shots = {}
	for i = 1, pet.Count or 1 do
		local wait = PetConfig.RootSeconds + (i - 1) * 0.18
		local spot = EnemyService.Ahead(found[1 + ((i - 1) * 4) % #found], wait)
		shots[i] = { Pos = spot, Wait = wait }
		task.delay(wait, function()
			local crit, scale = CombatService.RollCrit(stats)
			-- Like a blast, less towards the edge, but without the fire over the roots.
			for _, held in ipairs(EnemyService.InRadius(spot, numbers.Radius)) do
				if player.Parent and EnemyService.CanHurt(held, player) then
					local away = math.clamp((EnemyService.Centre(held) - spot).Magnitude / numbers.Radius, 0, 1)
					ElementService.Apply(player, held, "Frost", 0, pet.Slow)
					CombatService.Hurt(player, held, numbers.Damage * scale * (1 - 0.5 * away), crit)
				end
			end
		end)
	end
	announce(player, slot, pet, { Shots = shots, Radius = numbers.Radius })
	return true
end

--[[ A star in the sky over the thickest crowd holds them where they are. A ghost fox for each
     of them, or more for the last ones left, and then the star comes down on all of them. ]]
acts.Souls = function(player, slot, pet, numbers, aim, stats)
	local middle = crowd(player, aim, pet.Range, numbers.Radius)
	if not middle then
		return false
	end
	local spot = EnemyService.Ahead(middle, 0.2)
	local function inside(): { any }
		local list = {}
		for _, enemy in ipairs(EnemyService.InRadius(spot + Vector3.new(0, 2, 0), numbers.Radius)) do
			if player.Parent and EnemyService.CanHurt(enemy, player) then
				table.insert(list, enemy)
			end
		end
		return list
	end
	local caught = inside()
	if #caught == 0 then
		caught = { middle }
	end
	for _, enemy in ipairs(caught) do
		ElementService.Apply(player, enemy, "Frost", 0, pet.Slow)
	end
	local shots = {}
	for i = 1, pet.Count or 1 do
		local enemy = caught[1 + (i - 1) % #caught]
		local wait = PetConfig.SoulsOpen + (i - 1) * PetConfig.SoulsEvery
		shots[i] = { Id = enemy.Id, Pos = EnemyService.Centre(enemy), Wait = wait }
		task.delay(wait + PetConfig.SoulsDive, function()
			-- Whoever it was after may be gone already.
			local prey = if player.Parent and EnemyService.Get(enemy.Id) == enemy and EnemyService.CanHurt(enemy, player) then enemy else inside()[1]
			if prey then
				local crit, scale = CombatService.RollCrit(stats)
				CombatService.Hurt(player, prey, numbers.Damage * scale, crit)
			end
		end)
	end
	task.delay(PetConfig.SoulsFinale, function()
		local crit, scale = CombatService.RollCrit(stats)
		for _, enemy in ipairs(inside()) do
			CombatService.Hurt(player, enemy, numbers.Damage * (pet.Finale or 1) * scale, crit)
		end
	end)
	announce(player, slot, pet, { Pos = spot, Radius = numbers.Radius, Shots = shots })
	return true
end

--[[ Up out of the ground under the thickest crowd, and back down on it. The first blow slows
     them, so most are still there for the second. ]]
acts.Breach = function(player, slot, pet, numbers, aim, stats)
	local middle = crowd(player, aim, pet.Range, numbers.Radius)
	if not middle then
		return false
	end
	local spot = EnemyService.Ahead(middle, PetConfig.BreachRise)
	for _, wait in ipairs({ PetConfig.BreachRise, PetConfig.BreachCrash }) do
		task.delay(wait, function()
			local crit, scale = CombatService.RollCrit(stats)
			for _, enemy in ipairs(EnemyService.InRadius(spot + Vector3.new(0, 2, 0), numbers.Radius)) do
				if player.Parent and EnemyService.CanHurt(enemy, player) then
					local away = math.clamp((EnemyService.Centre(enemy) - spot).Magnitude / numbers.Radius, 0, 1)
					ElementService.Apply(player, enemy, "Frost", 0, pet.Slow)
					CombatService.Hurt(player, enemy, numbers.Damage * scale * (1 - 0.5 * away), crit)
				end
			end
		end)
	end
	announce(player, slot, pet, { Pos = spot, Radius = numbers.Radius })
	return true
end

--[[ Everyone who has come close. ]]
acts.Roar = function(player, slot, pet, numbers, aim, stats)
	local near = {}
	for _, enemy in ipairs(EnemyService.InRadius(aim.Eye, pet.Range)) do
		if EnemyService.CanHurt(enemy, player) then
			table.insert(near, enemy)
		end
	end
	if #near == 0 then
		return false
	end
	announce(player, slot, pet, {})
	local crit, scale = CombatService.RollCrit(stats)
	for _, enemy in ipairs(near) do
		ElementService.Apply(player, enemy, "Frost", 0, pet.Slow)
		CombatService.Hurt(player, enemy, numbers.Damage * scale, crit)
	end
	return true
end

--[[ A line from the pet through one enemy and on, for about a second. ]]
acts.Beam = function(player, slot, pet, numbers, aim)
	local enemy = targets(player, aim, pet.Range, 1, false)[1]
	if not enemy then
		return false
	end
	local centre = EnemyService.Centre(enemy)
	local along = (centre - aim.Eye).Unit
	announce(player, slot, pet, { Pos = centre, Time = PetConfig.BeamTicks * PetConfig.BeamTick })
	task.spawn(function()
		for _ = 1, PetConfig.BeamTicks do
			task.wait(PetConfig.BeamTick)
			if not player.Parent then
				return
			end
			local burnt = {}
			for far = numbers.Radius, pet.Range, numbers.Radius * 1.5 do
				for _, caught in ipairs(EnemyService.InRadius(aim.Eye + along * far, numbers.Radius)) do
					if not burnt[caught] and EnemyService.CanHurt(caught, player) then
						burnt[caught] = true
						CombatService.Hurt(player, caught, numbers.Damage, false)
						ElementService.Apply(player, caught, if pet.Water then "Frost" else pet.Element, numbers.Damage, pet.Slow)
					end
				end
			end
		end
	end)
	return true
end

--[[ Straight through whoever it is after and out at the far side, hitting everyone on
     the way as it gets to them. ]]
acts.Charge = function(player, slot, pet, numbers, aim, stats)
	local enemy = targets(player, aim, 22, 1, false)[1]
	if not enemy then
		return false
	end
	local mind = minds[player][slot]
	local from = mind.Pos
	local to = Vector3.new(enemy.X, enemy.Y, enemy.Z)
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	if flat.Magnitude < 0.5 then
		return false
	end
	local way = flat.Unit
	-- Not through a wall.
	local long = PetConfig.ChargeFar
	local wall = Workspace:Raycast(from + Vector3.new(0, 3, 0), way * long, wallParams)
	if wall then
		long = math.max(wall.Distance - 2, math.min(flat.Magnitude, long))
	end
	local finish = Vector3.new(from.X, to.Y, from.Z) + way * long
	mind.Pos = finish
	announce(player, slot, pet, { Pos = finish, Time = PetConfig.ChargeSeconds })
	local crit, scale = CombatService.RollCrit(stats)
	for _, caught in ipairs(EnemyService.InRadius(from + way * long / 2, long / 2 + numbers.Radius)) do
		local centre = EnemyService.Centre(caught)
		local along = (centre.X - from.X) * way.X + (centre.Z - from.Z) * way.Z
		local beside = math.abs((centre.X - from.X) * way.Z - (centre.Z - from.Z) * way.X)
		if along > -3 and along < long + 3 and beside <= numbers.Radius + caught.Radius then
			task.delay(PetConfig.ChargeSeconds * math.clamp(along / long, 0, 1), function()
				if player.Parent and EnemyService.CanHurt(caught, player) then
					CombatService.Hurt(player, caught, numbers.Damage * scale, crit)
				end
			end)
		end
	end
	return true
end

--[[ Round and round, hitting everyone close by each time. ]]
acts.Whirl = function(player, slot, pet, numbers, aim, stats)
	if not targets(player, aim, numbers.Radius, 1, false)[1] then
		return false
	end
	announce(player, slot, pet, { Radius = numbers.Radius, Time = PetConfig.WhirlTicks * PetConfig.WhirlTick })
	task.spawn(function()
		for _ = 1, PetConfig.WhirlTicks do
			task.wait(PetConfig.WhirlTick)
			local crit, scale = CombatService.RollCrit(stats)
			for _, near in ipairs(EnemyService.InRadius(aim.Eye, numbers.Radius)) do
				if player.Parent and EnemyService.CanHurt(near, player) then
					CombatService.Hurt(player, near, numbers.Damage * scale, crit)
				end
			end
		end
	end)
	return true
end

--[[ Tells everyone who a pet is after now, or that it is after no one. ]]
local function decide(player: Player, slot: number, pet: PetConfig.Pet, mind: Mind, enemy: any, friend: Player?, now: number, fetch: any)
	local home = enemy == nil and friend == nil and fetch == nil
	if enemy ~= mind.Enemy or fetch ~= mind.Fetch or friend ~= mind.Friend or home ~= mind.Home then
		if mind.Enemy and not enemy then
			mind.FetchUntil = now + PetConfig.FetchSeconds
		end
		mind.Enemy, mind.Friend, mind.Fetch, mind.Home, mind.Since = enemy, friend, fetch, home, now
		announce(player, slot, pet, { Goal = true, Id = if enemy then enemy.Id else nil, Friend = if friend then friend.UserId else nil, Spot = if fetch then fetch.Position else nil })
	end
end

--[[ Who to go and hit: near the pet, and a little for being near its owner, in plain sight of either, and not
     whoever its owner's other pet is busy with. ]]
local function prey(player: Player, slot: number, pet: PetConfig.Pet, mind: Mind, eye: Vector3): any
	local other = minds[player][3 - slot]
	local taken = other and other.Enemy
	local scored = {}
	for _, enemy in ipairs(EnemyService.InRadius(eye, if pet.Guard then PetConfig.GuardHunt else PetConfig.Hunt)) do
		if EnemyService.CanHurt(enemy, player) then
			local centre = EnemyService.Centre(enemy)
			local score = (centre - mind.Pos).Magnitude + (centre - eye).Magnitude * 0.15
				+ (if enemy == taken then 30 else 0) + (if enemy == mind.Avoid then 200 else 0)
			table.insert(scored, { Enemy = enemy, Score = score })
		end
	end
	table.sort(scored, function(a, b)
		return a.Score < b.Score
	end)
	for i = 1, math.min(#scored, 8) do
		local enemy = scored[i].Enemy
		if EnemyService.Visible(mind.Pos + Vector3.new(0, 3, 0), enemy) or EnemyService.Visible(eye, enemy) then
			return enemy
		end
	end
	-- No one in sight, so round the corner to whoever is close.
	return if scored[1] then scored[1].Enemy else nil
end

local function stepPet(player: Player, slot: number, pet: PetConfig.Pet, mind: Mind, numbers: Numbers, owner: any, stats: any, now: number, dt: number)
	local feet = owner.Root.Position - Vector3.new(0, 3, 0)
	if (mind.Pos - feet).Magnitude > PetConfig.Leash + 25 then
		mind.Pos = feet
	end

	-- Who it is after.
	local enemy, friend, fetch = mind.Enemy, mind.Friend, nil
	if pet.Act == "Heal" then
		if now >= mind.PickAt then
			mind.PickAt = now + 0.5
			friend = worst(owner.Eye, PetConfig.Care)
		end
		if friend and not rootOf(friend) then
			friend = nil
		end
		if not friend then
			fetch = CrystalService.Nearest(feet, PetConfig.FetchHealer)
		end
	elseif pet.Strike then
		if enemy and (EnemyService.Get(enemy.Id) ~= enemy or not EnemyService.CanHurt(enemy, player)
			or (EnemyService.Centre(enemy) - owner.Eye).Magnitude > (if pet.Guard then PetConfig.GuardHunt + 12 else PetConfig.Leash))
		then
			enemy = nil
		elseif enemy and now - math.max(mind.Since, mind.StrikeAt, mind.FarAt) > PetConfig.GiveUp then
			mind.Avoid, enemy = enemy, nil
		end
		-- Someone just fell: what they dropped first, then on to the next.
		if not enemy and (mind.Enemy or now < mind.FetchUntil) then
			fetch = CrystalService.Nearest(mind.Pos, PetConfig.FetchClose)
		end
		if not enemy and not fetch and now >= mind.PickAt then
			enemy = prey(player, slot, pet, mind, owner.Eye)
			if not enemy then
				mind.PickAt = now + 0.3
			end
		end
		if not enemy and not fetch then
			fetch = CrystalService.Nearest(mind.Pos, if pet.Guard then PetConfig.GuardHunt else PetConfig.Hunt)
		end
	end
	decide(player, slot, pet, mind, enemy, friend, now, fetch)

	-- Off it goes.
	local goal, stop = feet, 6
	if enemy then
		goal, stop = Vector3.new(enemy.X, enemy.Y, enemy.Z), enemy.Radius + 3
	elseif friend then
		goal, stop = (rootOf(friend) :: BasePart).Position - Vector3.new(0, 3, 0), 4
	elseif fetch then
		goal, stop = fetch.Position, 2
	end
	local away = goal - mind.Pos
	local flat = Vector3.new(away.X, 0, away.Z)
	local far = flat.Magnitude
	if far > stop then
		local go = math.min((if pet.Flies then PetConfig.Fly else PetConfig.Run) * dt, far - stop)
		mind.Pos += flat.Unit * go + Vector3.new(0, away.Y * math.min(go / far, 1), 0)
		far -= go
		if far > 25 then
			mind.FarAt = now
		end
	end
	if now < mind.BusyUntil then
		return
	end

	-- Its own thing, if that is ready, or else a blow.
	local timers = readyAt[player]
	local act = acts[pet.Act]
	if act and now >= (timers[pet.Id] or 0) and (pet.Act ~= "Heal" or friend and far <= 12) then
		local aim = { Eye = mind.Pos + Vector3.new(0, if pet.Flies then 5 else 3, 0), Owner = owner.Eye }
		if act(player, slot, pet, numbers, aim, stats) then
			timers[pet.Id] = now + pet.Cooldown * random:NextNumber(0.94, 1.06)
			mind.BusyUntil = now + (BUSY[pet.Act] or 0.35)
			return
		end
	end
	if enemy and pet.Strike and far <= stop + 1.5 and now >= mind.StrikeAt + PetConfig.StrikeEvery then
		mind.StrikeAt = now + random:NextNumber(-0.08, 0.08)
		mind.BusyUntil = now + 0.3
		announce(player, slot, pet, { Strike = true, Id = enemy.Id, Pos = EnemyService.Centre(enemy) })
		task.delay(PetConfig.StrikeSeconds, function()
			if player.Parent and EnemyService.CanHurt(enemy, player) then
				local crit, scale = CombatService.RollCrit(stats)
				CombatService.Hurt(player, enemy, numbers.Strike * scale, crit)
			end
		end)
	end
end

local function stepPlayer(player: Player, now: number, dt: number)
	local list = out[player]
	if not list or #list == 0 then
		tell(player)
		return
	end
	local stats = LoadoutService.GetStats(player)
	local owner = PowerService.AimOf(player)
	local mine = minds[player]
	if not mine then
		mine = {}
		minds[player], readyAt[player] = mine, readyAt[player] or {}
	end
	local wave = tonumber(runState:GetAttribute("Wave")) or 1
	local running = RunPhase.Of(player) == "Wave"
	local treats = if BoostService.Has(player, "Pets") then ShopConfig.PetBoost else 1
	for slot, owned in ipairs(list) do
		local pet = PetConfig.Get(owned.Id) :: PetConfig.Pet
		local mind = mine[slot]
		if not mind or mind.Id ~= pet.Id then
			mind = {
				Id = pet.Id, Pos = if owner then owner.Root.Position else Vector3.zero, Enemy = nil, Friend = nil, Avoid = nil,
				Since = now, PickAt = 0, StrikeAt = 0, FarAt = 0, BusyUntil = 0, Home = true, Fetch = nil, FetchUntil = 0, Out = false,
				Health = 1, Most = 1, Dead = nil, Safe = 0, Told = nil,
			}
			local new: Mind = mind
			-- Above any real UserId, and never the same twice.
			tokens += 1
			new.Prey = {
				Player = { UserId = 1e14 + tokens }, Pet = pet.Id, Position = Vector3.zero, Root = { AssemblyLinearVelocity = Vector3.zero },
				Hurt = function(amount: number)
					hurt(player, slot, new, amount)
				end,
			}
			mine[slot] = mind
		end
		mind.Out = stats ~= nil and running
		if not mind.Out then
			mind.Health, mind.Dead, mind.Safe = 1, nil, 0 -- each run starts with all of them well
		end
		if not stats or not owner then
			decide(player, slot, pet, mind, nil, nil, now) -- its owner is down
			continue
		end
		mind.Most = PetConfig.MaxHealth(pet, owned.Level) * (1 + PetConfig.HealthPerWave * (wave - 1))
		if mind.Dead then
			if now < mind.Dead then
				continue
			end
			mind.Dead, mind.Health, mind.Safe = nil, 1, now + PetConfig.SafeSeconds
			mind.Pos, mind.PickAt, mind.BusyUntil = owner.Root.Position - Vector3.new(0, 3, 0), now + 0.8, now + 0.8
		end
		local was = mind.Pos
		local power = PetConfig.Power(owned.Level)
		local hard = power * stats.Damage * (PetConfig.PowerAtStart + PetConfig.PowerPerWave * (wave - 1)) * treats
		stepPet(player, slot, pet, mind, {
			Damage = pet.Damage * hard, Strike = (pet.Strike or 0) * hard,
			Radius = (pet.Radius or 0) * stats.Area, Heal = (pet.Heal or 0) * PetConfig.HealPower(owned.Level), Level = owned.Level,
		}, owner, stats, now, dt)
		mind.Prey.Position = mind.Pos + Vector3.new(0, if pet.Flies then 5.5 else 3, 0)
		mind.Prey.Root.AssemblyLinearVelocity = (mind.Pos - was) / math.max(dt, 0.05)
	end
	tell(player)
end

--[[ Is the pet in this slot up and about? One that has not been seen to yet is. ]]
local function up(player: Player, slot: number): boolean
	local mind = minds[player] and minds[player][slot]
	return not (mind and mind.Dead)
end

--[[ Brings back the dead pet that would have had to wait the longest. Its name, or nil if there is none. ]]
function PetService.Revive(player: Player): string?
	local now = os.clock()
	local found: Mind? = nil
	for slot in ipairs(out[player] or {}) do
		local mind = minds[player] and minds[player][slot]
		-- One that is as good as back is not worth a biscuit.
		if mind and mind.Out and mind.Dead and mind.Dead > now + 1 and (not found or mind.Dead > (found.Dead :: number)) then
			found = mind
		end
	end
	if not found then
		return nil
	end
	found.Dead = now
	local pet = PetConfig.Get(found.Id) :: PetConfig.Pet
	log:Info("%s brought back %s", player.Name, pet.Name)
	return pet.Name
end

--[[ A blow is about to kill them. True if a pet will not have it. ]]
local function save(player: Player): boolean
	if reborn[player] or runState:GetAttribute("Phase") ~= "Wave" then
		return false
	end
	for slot, owned in ipairs(out[player] or {}) do
		local pet = PetConfig.Get(owned.Id) :: PetConfig.Pet
		if pet.Reborn and up(player, slot) then
			reborn[player] = true
			announce(player, slot, pet, { Saved = true })
			log:Info("%s was saved by %s", player.Name, pet.Name)
			return true
		end
	end
	return false
end

--[[ The coin pet's share of a kill. CombatService sends the profile a moment later. ]]
local function pay(player: Player, definition: any)
	for slot, owned in ipairs(out[player] or {}) do
		if (PetConfig.Get(owned.Id) :: PetConfig.Pet).Act == "Coins" and up(player, slot) then
			BoostService.Earn(player, definition.CoinReward * (PetConfig.CoinShare + PetConfig.CoinShareLevel * (owned.Level - 1)))
		end
	end
end

local started = false

--[[ After WaveService, which makes RunState. ]]
function PetService.Start()
	if started then
		return
	end
	started = true
	runState = ReplicatedStorage:WaitForChild("RunState")
	wallParams.FilterDescendantsInstances = { Workspace:WaitForChild("World") }

	-- Clients cannot see ServerStorage.
	local models = ServerStorage:FindFirstChild("PetModels")
	if models and not ReplicatedStorage:FindFirstChild("PetModels") then
		models:Clone().Parent = ReplicatedStorage
	elseif not models then
		log:Warn("ServerStorage.PetModels is missing, so pets and eggs cannot be seen")
	end

	NetGuard.OnFunction("HatchRequest", hatch)
	NetGuard.OnEvent("PetRequest", pick)
	NetGuard.OnEvent("PetScrap", scrap)
	HurtService.AddSaver(save, PetConfig.RebornHealth)
	CrystalService.SetGatherers(function()
		local list = {}
		for player, mine in pairs(minds) do
			for slot in ipairs(out[player] or {}) do
				if mine[slot] and mine[slot].Out and not mine[slot].Dead then
					table.insert(list, { Player = player, Position = mine[slot].Pos })
				end
			end
		end
		return list
	end)
	EnemyService.SetPets(function()
		local list = {}
		for player, mine in pairs(minds) do
			for slot in ipairs(out[player] or {}) do
				local mind = mine[slot]
				if mind and mind.Out and not mind.Dead and mind.Prey.Position ~= Vector3.zero then
					table.insert(list, mind.Prey)
				end
			end
		end
		return list
	end)
	EnemyService.EnemyKilled:Connect(pay)
	DataService.ProfileLoaded:Connect(arrive)
	for _, player in ipairs(Players:GetPlayers()) do
		local profile = DataService.Get(player)
		if profile then
			arrive(player, profile)
		end
	end
	runState:GetAttributeChangedSignal("Phase"):Connect(function()
		if runState:GetAttribute("Phase") ~= "Wave" then
			reborn = {}
		end
	end)
	if RunService:IsStudio() then
		-- For testing: "Yeti:3,Fox:1" gives everyone those, and nobody's save is touched.
		runState:GetAttributeChangedSignal("PetAsk"):Connect(function()
			local ask = runState:GetAttribute("PetAsk")
			for _, player in ipairs(Players:GetPlayers()) do
				out[player] = PetConfig.Read(ask)
				player:SetAttribute("Pets", ask)
			end
		end)
		-- "Name:500" sets that player's coins, and this one IS kept.
		runState:GetAttributeChangedSignal("CoinAsk"):Connect(function()
			local name, amount = string.match(tostring(runState:GetAttribute("CoinAsk")), "^([%w_]+):(%d+)$")
			local player = name and Players:FindFirstChild(name) :: Player?
			local profile = player and DataService.Get(player)
			if player and profile then
				profile.Currency.Coins = tonumber(amount) or 0
				ReplicationService.Push(player)
				log:Info("%s now has %d coins", player.Name, profile.Currency.Coins)
			end
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		out[player], readyAt[player], reborn[player], minds[player] = nil, nil, nil, nil
	end)
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(0.1)
			local now = os.clock()
			for _, player in ipairs(Players:GetPlayers()) do
				local ok, err = pcall(stepPlayer, player, now, math.min(now - last, 0.5))
				if not ok then
					log:Error("pet failed for %s: %s", player.Name, tostring(err))
				end
			end
			last = now
		end
	end)
	log:Info("started (%d pets)", #PetConfig.Order)
end

return PetService
