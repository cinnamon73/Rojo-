--!strict
--[[
	PetService — hatching eggs, who has which pets, and what the pets do in a run.

	What someone owns is in their profile, under Pets:
	  Owned      how many copies of each, by id. Copies make levels (PetConfig.LevelOf)
	  Equipped   ids of the ones that come along
	  Eggs       how many they have ever opened; the first is free
	  Pity       how many in a row without an Epic or better

	Which ones are out is the Pets attribute on the Player, for every client to draw.
	Fighting works like PowerService: ten times a second it looks at whose pet is ready,
	finds it a target and tells everyone. The damage lands when the thing arrives.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local LobbyConfig = require(Config.LobbyConfig)
local PetConfig = require(Config.PetConfig)
local Modules = ReplicatedStorage:WaitForChild("Modules")
local Logger = require(Modules.Logger)
local Remotes = require(Modules.Remotes)

local CombatService = require(script.Parent.CombatService)
local DataService = require(script.Parent.DataService)
local ElementService = require(script.Parent.ElementService)
local EnemyService = require(script.Parent.EnemyService)
local HurtService = require(script.Parent.HurtService)
local LoadoutService = require(script.Parent.LoadoutService)
local NetGuard = require(script.Parent.NetGuard)
local PowerService = require(script.Parent.PowerService)
local ReplicationService = require(script.Parent.ReplicationService)

local log = Logger.new("PetService")
local random = Random.new()

local PetService = {}

type Out = { Id: string, Level: number }

local out: { [Player]: { Out } } = {}
local readyAt: { [Player]: { [string]: number } } = {}
local reborn: { [Player]: boolean } = {} -- has had their second life this run
local change: { [Player]: number } = {} -- parts of a coin still owed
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
		if PetConfig.Get(id) and level > 0 and #list < PetConfig.MaxOut then
			table.insert(list, { Id = id, Level = level })
			table.insert(words, id .. ":" .. level)
		end
	end
	out[player] = list
	player:SetAttribute("Pets", table.concat(words, ","))
end

local function inLobby(player: Player): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return runState:GetAttribute("Phase") == "Lobby" and root ~= nil and LobbyConfig.OnIsland(root.Position)
end

--[[ One roll of an egg. `sure` leaves out everything under Epic. ]]
local function roll(egg: PetConfig.Egg, sure: boolean): string
	local total = 0
	local open: { { Rarity: string, Weight: number } } = {}
	for place, rarity in ipairs(PetConfig.Rarities) do
		local weight = egg.Odds[rarity] or 0
		if weight > 0 and (place >= 3 or not sure) then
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
	for _, id in ipairs(PetConfig.Order) do
		if (PetConfig.Get(id) :: PetConfig.Pet).Rarity == rarity then
			table.insert(pool, id)
		end
	end
	return pool[random:NextInteger(1, #pool)]
end

local function hatch(player: Player, eggId: any, count: any): any
	local egg = PetConfig.GetEgg(eggId)
	local profile = DataService.Get(player)
	if not egg or not profile or not table.find(PetConfig.Batches, count) then
		return { Success = false, Error = "That egg is not for sale." }
	elseif not inLobby(player) then
		return { Success = false, Error = "Eggs only hatch on the island." }
	end
	if RunService:IsStudio() and runState:GetAttribute("EggAsk") then
		-- For testing: opens for nothing, and nothing is kept.
		local shown = {}
		for i = 1, count do
			shown[i] = { Id = roll(egg, false), New = i % 2 == 1, Before = 1, Level = 1 + i % 3 // 2 }
		end
		return { Success = true, Egg = egg.Id, Results = shown }
	end
	local pets = profile.Pets
	local free = pets.Eggs == 0 and egg.Id == PetConfig.EggOrder[1] and count == 1
	local price = if free then 0 else egg.Price * count
	if profile.Currency.Coins < price then
		return { Success = false, Error = "Not enough coins." }
	end
	profile.Currency.Coins -= price

	local results = {}
	for i = 1, count do
		local id = roll(egg, pets.Pity + 1 >= PetConfig.Pity)
		local pet = PetConfig.Get(id) :: PetConfig.Pet
		local place = table.find(PetConfig.Rarities, pet.Rarity) or 1
		pets.Eggs += 1
		pets.Pity = if place >= 3 then 0 else pets.Pity + 1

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
		results[i] = result
		-- A new pet comes along by itself while there is room for it.
		if result.New and #pets.Equipped < PetConfig.MaxOut then
			table.insert(pets.Equipped, id)
		end
		if place >= 4 then
			ReplicationService.Announce(string.format("%s hatched %s!", player.DisplayName, pet.Name), pet.Rarity)
		end
	end
	show(player, profile)
	ReplicationService.Push(player)
	return { Success = true, Egg = egg.Id, Results = results }
end

--[[ Takes a pet along, or leaves it behind. The one out the longest makes room. ]]
local function pick(player: Player, id: any)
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

type Numbers = { Damage: number, Radius: number, Heal: number, Level: number }

local function announce(player: Player, slot: number, pet: PetConfig.Pet, body: any)
	body.Kind = "Pet"
	body.UserId = player.UserId
	body.Slot = slot
	body.Pet = pet.Id
	;(Remotes.Get("FXEvent") :: RemoteEvent):FireAllClients(body)
end

--[[ Gives everyone hurt near the owner some health back. True if anyone was. ]]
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

--[[ The middle of the thickest bunch in range. ]]
local function crowd(player: Player, aim: any, range: number, radius: number): any
	local best, most = nil, 0
	for _, enemy in ipairs(PowerService.Targets(player, aim, range, 10, true)) do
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
	local healed = if numbers.Heal > 0 then heal(player, aim.Eye, 6, numbers.Heal) else {}
	local enemy = PowerService.Targets(player, aim, pet.Range, 1, false)[1]
	if not enemy then
		return false
	end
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
	local enemy = PowerService.Targets(player, aim, pet.Range, 1, false)[1]
	if not enemy then
		return false
	end
	announce(player, slot, pet, { Id = enemy.Id, Pos = EnemyService.Centre(enemy), Time = PetConfig.BiteSeconds })
	task.delay(PetConfig.BiteSeconds, function()
		local crit, scale = CombatService.RollCrit(stats)
		CombatService.Hurt(player, enemy, numbers.Damage * scale, crit)
	end)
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
	local first = PowerService.Targets(player, aim, pet.Range, 1, false)[1]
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
				ElementService.Freeze(player, caught, (pet.Seconds or 1) + 0.25 * (numbers.Level - 1))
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
	task.delay(PetConfig.SlamSeconds, function()
		local crit, scale = CombatService.RollCrit(stats)
		CombatService.Explode(player, spot + Vector3.new(0, 1, 0), numbers.Radius, numbers.Damage * scale, crit)
	end)
	return true
end

acts.Breath = function(player, slot, pet, numbers, aim)
	local enemy = PowerService.Targets(player, aim, pet.Range, 1, false)[1]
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
	local found = PowerService.Targets(player, aim, pet.Range, 14, true)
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

local function stepPlayer(player: Player, now: number)
	local list = out[player]
	if not list or #list == 0 then
		return
	end
	local stats = LoadoutService.GetStats(player)
	local aim = PowerService.AimOf(player)
	if not stats or not aim then
		return
	end
	local timers = readyAt[player]
	if not timers then
		timers = {}
		readyAt[player] = timers
	end
	local wave = tonumber(runState:GetAttribute("Wave")) or 1
	for slot, owned in ipairs(list) do
		local pet = PetConfig.Get(owned.Id) :: PetConfig.Pet
		local act = acts[pet.Act]
		if act and now >= (timers[pet.Id] or 0) then
			local power = PetConfig.Power(owned.Level)
			local numbers = {
				Damage = pet.Damage * power * stats.Damage * (1 + PetConfig.PowerPerWave * (wave - 1)),
				Radius = (pet.Radius or 0) * stats.Area, Heal = (pet.Heal or 0) * power, Level = owned.Level,
			}
			if act(player, slot, pet, numbers, aim, stats) then
				timers[pet.Id] = now + pet.Cooldown * random:NextNumber(0.94, 1.06)
			end
		end
	end
end

--[[ A blow is about to kill them. True if a pet will not have it. ]]
local function save(player: Player): boolean
	if reborn[player] or runState:GetAttribute("Phase") ~= "Wave" then
		return false
	end
	for slot, owned in ipairs(out[player] or {}) do
		local pet = PetConfig.Get(owned.Id) :: PetConfig.Pet
		if pet.Reborn then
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
	for _, owned in ipairs(out[player] or {}) do
		if (PetConfig.Get(owned.Id) :: PetConfig.Pet).Act == "Coins" then
			local profile = DataService.Get(player)
			if profile then
				local share = PetConfig.CoinShare + PetConfig.CoinShareLevel * (owned.Level - 1)
				local owed = (change[player] or 0) + definition.CoinReward * share
				local whole = math.floor(owed)
				change[player] = owed - whole
				profile.Currency.Coins += whole
				profile.Stats.CoinsEarned += whole
			end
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

	-- Clients cannot see ServerStorage.
	local models = ServerStorage:FindFirstChild("PetModels")
	if models and not ReplicatedStorage:FindFirstChild("PetModels") then
		models:Clone().Parent = ReplicatedStorage
	elseif not models then
		log:Warn("ServerStorage.PetModels is missing, so pets and eggs cannot be seen")
	end

	NetGuard.OnFunction("HatchRequest", hatch)
	NetGuard.OnEvent("PetRequest", pick)
	HurtService.SetSaver(save)
	EnemyService.EnemyKilled:Connect(pay)
	DataService.ProfileLoaded:Connect(show)
	for _, player in ipairs(Players:GetPlayers()) do
		local profile = DataService.Get(player)
		if profile then
			show(player, profile)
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
	end
	Players.PlayerRemoving:Connect(function(player)
		out[player], readyAt[player], reborn[player], change[player] = nil, nil, nil, nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.1)
			for _, player in ipairs(Players:GetPlayers()) do
				local ok, err = pcall(stepPlayer, player, os.clock())
				if not ok then
					log:Error("pet failed for %s: %s", player.Name, tostring(err))
				end
			end
		end
	end)
	log:Info("started (%d pets)", #PetConfig.Order)
end

return PetService
