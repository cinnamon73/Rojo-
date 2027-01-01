--!strict
--[[
	ShopService — the coin shop, the bag, the presents for playing, the wheel, and what comes
	of paying Robux. ShopConfig says what there is and what it costs.

	It is in the profile under Shop:
	  Items     how many of each are in the bag
	  Ready     perks waiting for the next run
	  Boosts    seconds left of each potion; see BoostService
	  Deals     which of today's deals have been taken
	  Play      seconds played today, and which presents have been taken
	  SpunAt    when the wheel was last spun
	  Bundle    has the starter bundle
	  Login     the last day played, how far the streak is, and how many presents are unopened
	Cosmetics holds the trails and auras owned, and which are on.

	Clients ask for everything through ShopRequest: what to do, and to what.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = ReplicatedStorage:WaitForChild("Config")
local ClassConfig = require(Config.ClassConfig)
local DataSchema = require(ReplicatedStorage:WaitForChild("Modules").DataSchema)
local LobbyConfig = require(Config.LobbyConfig)
local Logger = require(ReplicatedStorage:WaitForChild("Modules").Logger)
local MonetizationConfig = require(Config.MonetizationConfig)
local PetConfig = require(Config.PetConfig)
local QuestConfig = require(Config.QuestConfig)
local Remotes = require(ReplicatedStorage:WaitForChild("Modules").Remotes)
local RunPhase = require(ReplicatedStorage:WaitForChild("Modules").RunPhase)
local ShopConfig = require(Config.ShopConfig)
local TrainingConfig = require(Config.TrainingConfig)

local BoostService = require(script.Parent.BoostService)
local DataService = require(script.Parent.DataService)
local HurtService = require(script.Parent.HurtService)
local LoadoutService = require(script.Parent.LoadoutService)
local NetGuard = require(script.Parent.NetGuard)
local PassService = require(script.Parent.PassService)
local PetService = require(script.Parent.PetService)
local QuestService = require(script.Parent.QuestService)
local ReplicationService = require(script.Parent.ReplicationService)
local StatsService = require(script.Parent.StatsService)

local log = Logger.new("ShopService")
local random = Random.new()

local ShopService = {}

type Answer = { Success: boolean, Error: string?, Said: string?, Slice: number? }

local runState: Instance
local usedThisRun: { [Player]: { [string]: boolean } } = {}

local function no(why: string): Answer
	return { Success = false, Error = why }
end

local function yes(said: string?): Answer
	return { Success = true, Said = said }
end

local function inRun(player: Player): boolean
	local phase = RunPhase.Of(player)
	return phase == "Wave" or phase == "Starting"
end

local function onIsland(player: Player): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return RunPhase.Of(player) == "Lobby" and root ~= nil and LobbyConfig.OnIsland(root.Position)
end

--========================================================================
-- Giving
--========================================================================

local function addItem(profile: any, id: string, count: number)
	local items = profile.Shop.Items
	items[id] = math.min((items[id] or 0) + count, ShopConfig.MostOfOne)
end

local function take(profile: any, id: string): boolean
	local items = profile.Shop.Items
	local left = items[id] or 0
	if left < 1 then
		return false
	end
	items[id] = if left > 1 then left - 1 else nil
	return true
end

local dress: (Player, any) -> ()

local function give(player: Player, profile: any, reward: ShopConfig.Reward)
	local look = reward.Look and ShopConfig.Cosmetics[reward.Look]
	if look and profile.Cosmetics.Owned[look.Id] then
		-- Got it some other way while Roblox was asking, so they have what it is worth instead.
		profile.Currency.Coins += look.Price or 500000
	elseif look then
		profile.Cosmetics.Owned[look.Id] = true
		profile.Cosmetics.Equipped[look.Kind] = look.Id
		dress(player, profile)
	end
	if reward.Coins then
		profile.Currency.Coins += reward.Coins
	end
	if reward.Item then
		addItem(profile, reward.Item, reward.Count or 1)
	end
	if reward.Pet then
		PetService.Give(player, reward.Pet)
	end
end

--[[ What everyone can see someone wearing. ]]
function dress(player: Player, profile: any)
	local on = profile.Cosmetics.Equipped
	for _, kind in ipairs({ "Trail", "Aura" }) do
		local look = ShopConfig.Cosmetics[on[kind] or ""]
		player:SetAttribute(kind, if look and (not look.Pass or PassService.Has(player, look.Pass)) and (not look.Owner or PassService.IsOwner(player)) then look.Id else nil)
	end
end

--========================================================================
-- Perks
--========================================================================

--[[ Puts one to work in the run that is on. ]]
local function apply(player: Player, id: string): boolean
	local used = usedThisRun[player] or {}
	usedThisRun[player] = used
	if used[id] then
		return false
	elseif id == "HeadStart" then
		if not LoadoutService.GetStats(player) then
			return false
		end
		LoadoutService.GrantPicks(player, 1)
	elseif id == "Experience" then
		if not LoadoutService.AddExperienceBonus(ShopConfig.ExperienceBoost, ShopConfig.MostExperience) then
			return false
		end
	end
	used[id] = true
	log:Info("%s uses %s", player.Name, id)
	return true
end

--[[ The ones they set aside for this run. An Undying Heart stays ready until it is needed. ]]
local function begin(player: Player)
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	for _, id in ipairs({ "HeadStart", "Experience" }) do
		if profile.Shop.Ready[id] and apply(player, id) then
			profile.Shop.Ready[id] = nil
			ReplicationService.Notify(player, ShopConfig.Items[id].Name .. " is on", "Shop")
		end
	end
	ReplicationService.Push(player)
end

--[[ A blow is about to kill them. ]]
local function secondWind(player: Player): boolean
	local profile = DataService.Get(player)
	local used = usedThisRun[player] or {}
	if not profile or not profile.Shop.Ready.SecondWind or used.SecondWind or RunPhase.Of(player) ~= "Wave" then
		return false
	end
	used.SecondWind = true
	usedThisRun[player] = used
	profile.Shop.Ready.SecondWind = nil
	ReplicationService.Push(player)
	ReplicationService.Notify(player, "Your Undying Heart saved you", "Shop")
	;(Remotes.Get("FXEvent") :: RemoteEvent):FireAllClients({ Kind = "SecondWind", UserId = player.UserId })
	return true
end

--========================================================================
-- What clients can ask for
--========================================================================

local asks: { [string]: (Player, any, any) -> Answer } = {}

--[[ Pays, and hands over an item or something to wear. ]]
local function sell(player: Player, profile: any, id: string, price: number): Answer
	local item = ShopConfig.Items[id]
	local look = ShopConfig.Cosmetics[id]
	if item and (profile.Shop.Items[id] or 0) >= ShopConfig.MostOfOne then
		return no("Your bag is full of those.")
	elseif look and profile.Cosmetics.Owned[id] then
		return no("You already have that one.")
	elseif profile.Currency.Coins < price then
		return no("Not enough coins.")
	end
	profile.Currency.Coins -= price
	log:Info("%s bought %s for %d", player.Name, id, price)
	if look then
		profile.Cosmetics.Owned[id] = true
		profile.Cosmetics.Equipped[look.Kind] = id
		dress(player, profile)
		return yes(look.Name .. " is yours, and it is on")
	end
	if item.Kind == "Perk" and not profile.Shop.Ready[id] then
		profile.Shop.Ready[id] = true
		return yes(item.Name .. " is ready for your next run")
	end
	addItem(profile, id, 1)
	return yes(item.Name .. " is in your bag")
end

asks.Buy = function(player, id)
	local profile = DataService.Get(player)
	local thing: any = type(id) == "string" and (ShopConfig.Items[id] or ShopConfig.Cosmetics[id])
	if not profile or not thing or not thing.Price then
		return no("That is not for sale.")
	elseif not onIsland(player) then
		return no("The shop is on the island.")
	end
	return sell(player, profile, id, thing.Price)
end

local function today(profile: any): any
	local day = ShopConfig.Day(os.time())
	if profile.Shop.Deals.Day ~= day then
		profile.Shop.Deals = { Day = day, Taken = {} }
	end
	return profile.Shop.Deals
end

--[[ One more level of something, as "Class:Id". See TrainingConfig. ]]
asks.Train = function(player, which)
	local profile = DataService.Get(player)
	local class, id = string.match(if type(which) == "string" then which else "", "^(%a+):(%a+)$")
	local skill: TrainingConfig.Skill? = nil
	for _, one in ipairs(if ClassConfig.Get(class) then TrainingConfig.For(class :: string) else {}) do
		skill = if one.Id == id then one else skill
	end
	if not profile or not skill then
		return no("There is no such training.")
	elseif not onIsland(player) then
		return no("You train on the island.")
	end
	local pass = (ClassConfig.Get(class) :: ClassConfig.Class).Pass
	if pass and not PassService.Has(player, pass) then
		return no("That class is not yours yet.")
	end
	local levels = profile.Training[class] or {}
	local price = TrainingConfig.Price(levels, skill.Id)
	if not price then
		return no("That is as good as it gets.")
	elseif profile.Currency.Coins < price then
		return no("Not enough coins.")
	end
	profile.Currency.Coins -= price
	levels[skill.Id] = TrainingConfig.Level(levels, skill.Id) + 1
	profile.Training[class] = levels
	LoadoutService.Retrain(player)
	log:Info("%s trained %s %s to %d", player.Name, class :: string, skill.Id, levels[skill.Id])
	return yes(skill.Name .. ": " .. skill.Says(levels[skill.Id]))
end

asks.Deal = function(player, index)
	local profile = DataService.Get(player)
	local day = ShopConfig.Day(os.time())
	local deal = type(index) == "number" and ShopConfig.Deals(day)[index]
	if not profile or not deal or not onIsland(player) then
		return no("That is not for sale.")
	end
	local taken = today(profile).Taken
	if taken[deal.Id] then
		return no("Only one of each deal a day.")
	end
	local answer = sell(player, profile, deal.Id, deal.Price)
	if answer.Success then
		taken[deal.Id] = true
	end
	return answer
end

asks.Use = function(player, id)
	local profile = DataService.Get(player)
	local item = type(id) == "string" and ShopConfig.Items[id]
	if not profile or not item then
		return no("You do not have that.")
	end
	local ready = profile.Shop.Ready
	-- A perk set aside goes back in the bag if you press it again.
	if item.Kind == "Perk" and ready[id] and not (inRun(player) and id ~= "SecondWind") then
		ready[id] = nil
		addItem(profile, id, 1)
		return yes(item.Name .. " is back in your bag")
	end
	if (profile.Shop.Items[id] or 0) < 1 then
		return no("You have none left.")
	elseif item.Kind == "Boost" then
		if not BoostService.Add(player, item.Boost :: string, ShopConfig.BoostSeconds) then
			return no("That is running for as long as it can.")
		end
		take(profile, id)
		return yes(item.Name .. " is on")
	elseif item.Kind == "Perk" then
		if inRun(player) and id ~= "SecondWind" then
			if not apply(player, id) then
				return no("Only one a run.")
			end
			take(profile, id)
			return yes(item.Name .. " is on")
		elseif inRun(player) and (usedThisRun[player] or {})[id] then
			return no("Only one a run.")
		end
		take(profile, id)
		ready[id] = true
		return yes(item.Name .. " is ready")
	elseif item.Kind == "Token" then
		if not LoadoutService.Reroll(player, ShopConfig.RerollsPerRun) then
			return no("Use it when you have level-up cards. Up to " .. ShopConfig.RerollsPerRun .. " a run.")
		end
		take(profile, id)
		return yes()
	end
	if item.Kind == "Revive" then
		if RunPhase.Of(player) ~= "Wave" then
			return no("Save it for a run.")
		end
		local name = PetService.Revive(player)
		if not name then
			return no("None of your pets need it.")
		end
		take(profile, id)
		return yes(name .. " is back!")
	end
	return no("Take it to that egg on the island. It opens for free.")
end

local drankAt: { [Player]: number } = {}

--[[ A health potion. It heals a moment later, when it has been drunk, and is only gone from the
     bag then. Going down or dying first spills nothing. ]]
asks.Drink = function(player, id)
	local profile = DataService.Get(player)
	local item = type(id) == "string" and ShopConfig.Items[id]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local now = os.clock()
	if not profile or not item or item.Kind ~= "Heal" or (profile.Shop.Items[id] or 0) < 1 then
		return no("You have none left.")
	elseif RunPhase.Of(player) ~= "Wave" then
		return no("Save it for a run.")
	elseif not humanoid or humanoid.Health <= 0 or HurtService.IsDown(player) then
		return no("Too late for that.")
	elseif humanoid.Health >= humanoid.MaxHealth then
		return no("You are not hurt.")
	elseif now < (drankAt[player] or -math.huge) + ShopConfig.DrinkCooldown then
		return no("Not so soon after the last one.")
	end
	drankAt[player] = now
	task.delay(ShopConfig.DrinkHealsAt, function()
		local still = DataService.Get(player) == profile and player.Character == character and humanoid.Health > 0 and not HurtService.IsDown(player)
		if not still or RunPhase.Of(player) ~= "Wave" or not take(profile, id) then
			drankAt[player] = nil
			return
		end
		humanoid.Health = math.min(humanoid.Health + humanoid.MaxHealth * (item.Heal :: number), humanoid.MaxHealth)
		if item.Safe then
			HurtService.Protect(player, item.Safe)
		end
		ReplicationService.Push(player)
		;(Remotes.Get("FXEvent") :: RemoteEvent):FireAllClients({ Kind = "Drink", UserId = player.UserId, Id = id })
	end)
	return yes()
end

asks.Wear = function(player, id)
	local profile = DataService.Get(player)
	local look = type(id) == "string" and ShopConfig.Cosmetics[id]
	if not profile or not look then
		return no("You do not have that.")
	elseif look.Owner and not PassService.IsOwner(player) then
		return no("You do not have that.")
	elseif look.Pass and not PassService.Has(player, look.Pass) then
		return no("That one comes with " .. look.Pass .. ".")
	elseif not look.Pass and not profile.Cosmetics.Owned[id] then
		return no("You do not have that.")
	end
	local on = profile.Cosmetics.Equipped
	on[look.Kind] = if on[look.Kind] == id then nil else id
	dress(player, profile)
	return yes()
end

--[[ Today's time and presents. Anything earned yesterday and never opened is handed over. ]]
local function playOf(player: Player, profile: any): any
	local play = profile.Shop.Play
	local day = ShopConfig.Day(os.time())
	if play.Day ~= day then
		local late = false
		for index, step in ipairs(ShopConfig.Playtime) do
			if play.Seconds >= step.Minutes * 60 and not play.Taken[tostring(index)] then
				give(player, profile, step.Reward)
				late = true
			end
		end
		play = { Day = day, Seconds = 0, Taken = {} }
		profile.Shop.Play = play
		ReplicationService.Push(player)
		if late then
			ReplicationService.Notify(player, "A new day! Yesterday's gifts were put in your bag", "Shop")
		end
	end
	return play
end

--[[ Counts today towards the streak, and missed days as far as they are forgiven. Presents from
     before that nobody opened go straight to them. ]]
local function countLogin(player: Player, profile: any): any
	local login = profile.Shop.Login
	local day = ShopConfig.Day(os.time())
	if login.Day < day then
		if login.Owed > 0 then
			for number = login.Streak - login.Owed + 1, login.Streak do
				give(player, profile, ShopConfig.Login[ShopConfig.LoginPlace(number)])
			end
			ReplicationService.Notify(player, "Login rewards you left were given to you", "Shop")
		end
		local days = if login.Streak == 0 then 1 else math.min(day - login.Day, 1 + ShopConfig.LoginSaves)
		login.Day, login.Streak, login.Owed = day, login.Streak + days, days
		log:Info("%s: login day %d, %d to take", player.Name, login.Streak, days)
		ReplicationService.Push(player)
	end
	return login
end

asks.Login = function(player)
	local profile = DataService.Get(player)
	if not profile then
		return no("Try again")
	end
	local login = countLogin(player, profile)
	if login.Owed < 1 then
		return no("Come back tomorrow for the next one.")
	end
	-- The oldest first.
	local number = login.Streak - login.Owed + 1
	login.Owed -= 1
	local reward = ShopConfig.Login[ShopConfig.LoginPlace(number)]
	give(player, profile, reward)
	log:Info("%s took day %d", player.Name, number)
	if reward.Pet then
		local pet = PetConfig.Get(reward.Pet) :: PetConfig.Pet
		ReplicationService.Announce(string.format("%s got %s for %d days of logging in!", player.DisplayName, pet.Name, number), pet.Rarity)
	end
	return yes()
end

--[[ Today's quests, and anything done yesterday but never taken. ]]
local function rollQuests(player: Player, profile: any)
	local before = profile.Quests.Day
	local owed = QuestService.Roll(profile)
	for _, reward in ipairs(owed) do
		give(player, profile, reward)
	end
	if profile.Quests.Day ~= before then
		ReplicationService.Push(player)
	end
	if #owed > 0 then
		ReplicationService.Notify(player, "New quests! What you earned yesterday is yours", "Shop")
	end
end

asks.Quest = function(player, id)
	local profile = DataService.Get(player)
	if not profile or type(id) ~= "string" then
		return no("There is nothing to take.")
	end
	rollQuests(player, profile)
	local saved = profile.Quests
	local reward: ShopConfig.Reward? = nil
	if id == QuestConfig.BonusId then
		reward = if QuestService.AllDone(profile) then QuestConfig.Bonus else nil
	else
		for tier, quest in ipairs(QuestConfig.List(saved.Day)) do
			if quest.Id == id and QuestService.IsDone(profile, quest) then
				reward = QuestConfig.Tiers[tier].Reward
			end
		end
	end
	if not reward then
		return no("Not yet.")
	elseif saved.Taken[id] then
		return no("You already took that one.")
	end
	saved.Taken[id] = true
	give(player, profile, reward)
	log:Info("%s took quest %s", player.Name, id)
	return yes()
end

asks.Claim = function(player, index)
	local profile = DataService.Get(player)
	local step = type(index) == "number" and ShopConfig.Playtime[index]
	if not profile or not step then
		return no("There is nothing to open.")
	end
	local play = playOf(player, profile)
	if play.Taken[tostring(index)] then
		return no("You already opened that one.")
	elseif play.Seconds < step.Minutes * 60 then
		return no("Not yet.")
	end
	play.Taken[tostring(index)] = true
	give(player, profile, step.Reward)
	return yes()
end

--[[ VIP spins come sooner, except where paying for more chances is not allowed. ]]
local function nextSpin(player: Player, profile: any): number
	return ShopConfig.NextSpin(profile.Shop.SpunAt, PassService.Has(player, "VIP") and player:GetAttribute("PaidRandom") == true)
end

asks.Spin = function(player)
	local profile = DataService.Get(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not profile or not root or not onIsland(player) or (root.Position - LobbyConfig.Wheel.Position).Magnitude > LobbyConfig.WheelReach then
		return no("Walk up to the wheel first.")
	elseif os.time() < nextSpin(player, profile) then
		return no("Not yet.")
	end
	profile.Shop.SpunAt = os.time()
	local at = random:NextNumber() * 100
	local slice = 1
	for index, entry in ipairs(ShopConfig.Wheel) do
		slice = index
		at -= entry.Odds
		if at <= 0 then
			break
		end
	end
	local reward = ShopConfig.Wheel[slice].Reward
	give(player, profile, reward)
	log:Info("%s spun slice %d", player.Name, slice)
	if reward.Pet then
		local pet = PetConfig.Get(reward.Pet) :: PetConfig.Pet
		task.delay(ShopConfig.SpinSeconds + 0.5, function()
			ReplicationService.Announce(string.format("%s won %s on the wheel!", player.DisplayName, pet.Name), pet.Rarity)
		end)
	end
	local answer = yes()
	answer.Slice = slice
	return answer
end

--========================================================================
-- Robux
--========================================================================

--[[ Roblox calls this until it hears that the purchase was handed over, so each one is
     written down in the profile, and only a profile that was saved counts. ]]
local function receipt(info: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(info.PlayerId)
	local profile = player and DataService.Get(player)
	local key, product = MonetizationConfig.GetProductById(info.ProductId)
	if not player or not profile or not product then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local done = profile.Purchases.ProcessedReceipts
	if not table.find(done, info.PurchaseId) then
		-- Never shown to them, so this should not happen. Roblox gives the Robux back.
		if product.Random and player:GetAttribute("PaidRandom") == false then
			log:Warn("%s may not buy %s", player.Name, key)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		for _, reward in ipairs(product.Grant) do
			give(player, profile, reward)
		end
		if key == "StarterBundle" then
			profile.Shop.Bundle = true
		end
		table.insert(done, info.PurchaseId)
		DataSchema.TrimReceipts(profile)
		StatsService.Spent(player, info.CurrencySpent or 0)
		ReplicationService.Push(player)
		ReplicationService.Notify(player, product.Name .. ": thank you!", "Shop")
		log:Info("%s bought %s", player.Name, key)
	end
	return if DataService.Save(player) then Enum.ProductPurchaseDecision.PurchaseGranted else Enum.ProductPurchaseDecision.NotProcessedYet
end

--[[ In a Team Test Roblox takes the pretend payment and never calls ProcessReceipt, which it
     knows about. So in Studio, and only there, one that no receipt came for is handed over anyway. ]]
local TEST_WAIT = 2.5
local testing: { [string]: boolean } = {}
local lastReceipt: { [string]: number } = {} -- the real ones

local function testBought(player: Player, productId: any)
	if not RunService:IsStudio() or type(productId) ~= "number" or not MonetizationConfig.GetProductById(productId) then
		return
	end
	-- The server's own event and the buyer both say so.
	local key = player.UserId .. ":" .. productId
	if testing[key] then
		return
	end
	testing[key] = true
	local paidAt = os.clock()
	task.delay(TEST_WAIT, function()
		testing[key] = nil
		if player.Parent and (lastReceipt[key] or -math.huge) < paidAt - TEST_WAIT then
			receipt({ PlayerId = player.UserId, ProductId = productId, PurchaseId = "studio" .. os.time() .. key, CurrencySpent = 0 })
		end
	end)
end

asks.TestPaid = function(player, productId)
	testBought(player, productId)
	return yes()
end

--[[ Some countries do not allow paying for chances. PaidRandom is true once Roblox says it is
     allowed for this player; until then nothing of the kind is sold to them. ]]
local function askPolicy(player: Player)
	for try = 1, 4 do
		local ok, policy = pcall(function()
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		if ok then
			player:SetAttribute("PaidRandom", not policy.ArePaidRandomItemsRestricted)
			return
		end
		task.wait(2 ^ try)
		if not player.Parent then
			return
		end
	end
	log:Warn("no policy for %s, so nothing with chances is sold to them", player.Name)
end

--========================================================================

local started = false

--[[ After PetService and WaveService. ]]
function ShopService.Start()
	if started then
		return
	end
	started = true
	runState = ReplicatedStorage:WaitForChild("RunState")

	NetGuard.OnFunction("ShopRequest", function(player: Player, what: any, which: any)
		local ask = type(what) == "string" and asks[what]
		if not ask then
			return no("What?")
		end
		local answer = ask(player, which, nil)
		if answer.Success then
			ReplicationService.Push(player)
		end
		return answer
	end)
	HurtService.AddSaver(secondWind, ShopConfig.SecondWindHealth, ShopConfig.SecondWindSafe)
	MarketplaceService.ProcessReceipt = function(info)
		lastReceipt[info.PlayerId .. ":" .. info.ProductId] = os.clock()
		return receipt(info)
	end
	if RunService:IsStudio() then
		MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, bought)
			local player = Players:GetPlayerByUserId(userId)
			if player and bought then
				testBought(player, productId)
			end
		end)
	end

	local function load(player: Player, profile: any)
		-- An owner's own things are theirs from the start, and on the first time.
		if PassService.IsOwner(player) then
			for id, look in pairs(ShopConfig.Cosmetics) do
				if look.Owner and not profile.Cosmetics.Owned[id] then
					profile.Cosmetics.Owned[id] = true
					profile.Cosmetics.Equipped[look.Kind] = id
				end
			end
		end
		dress(player, profile)
		playOf(player, profile)
		rollQuests(player, profile)
		countLogin(player, profile)
		if inRun(player) then
			-- LoadoutService may still be giving them somewhere to put it.
			task.delay(2, begin, player)
		end
	end
	DataService.ProfileLoaded:Connect(load)
	local function join(player: Player)
		task.spawn(askPolicy, player)
		-- The VIP aura has to wait until the pass is known.
		player:GetAttributeChangedSignal("Pass_VIP"):Connect(function()
			local profile = DataService.Get(player)
			if profile then
				dress(player, profile)
			end
		end)
		-- Someone who sat the start out has joined after all.
		player:GetAttributeChangedSignal("Waiting"):Connect(function()
			if inRun(player) then
				begin(player)
			end
		end)
		local profile = DataService.Get(player)
		if profile then
			load(player, profile)
		end
	end
	Players.PlayerAdded:Connect(join)
	for _, player in ipairs(Players:GetPlayers()) do
		join(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		usedThisRun[player] = nil
		drankAt[player] = nil
	end)
	runState:GetAttributeChangedSignal("Phase"):Connect(function()
		if runState:GetAttribute("Phase") == "Starting" then
			usedThisRun = {}
			for _, player in ipairs(RunPhase.Playing()) do
				begin(player)
			end
		end
	end)

	task.spawn(function()
		while true do
			local dt = task.wait(1)
			for _, player in ipairs(Players:GetPlayers()) do
				local profile = DataService.Get(player)
				if profile then
					playOf(player, profile).Seconds += dt
					rollQuests(player, profile)
					countLogin(player, profile)
				end
			end
		end
	end)

	if RunService:IsStudio() then
		-- For testing, and all of it is KEPT: "Name:CoinBoost:3" puts things in a bag,
		-- "Name:Play:3600" sets the time played today, "Name:Spin:0" lets them spin again,
		-- "Name:Login:6" makes the streak six days as of yesterday, 0 starts it over, and
		-- "Name:Away:3" is coming back after being gone for two whole days,
		-- "Name:Quests:50" counts that much towards each of today's quests, 0 starts them over,
		-- "Name:Paid:<product id>" hands over a Robux product as if it had just been paid for, and
		-- "Name:Unbundle:0" forgets they bought the starter bundle, so it is offered again, and
		-- "Name:Reset:0" takes back everything from the shop, trails and auras too.
		runState:GetAttributeChangedSignal("ShopAsk"):Connect(function()
			local name, what, amount = string.match(tostring(runState:GetAttribute("ShopAsk")), "^([%w_]+):(%w+):(%d+)$")
			local player = name and Players:FindFirstChild(name) :: Player?
			local profile = player and DataService.Get(player)
			if not player or not profile then
				return
			end
			local count = tonumber(amount) or 0
			if what == "Paid" then
				receipt({ PlayerId = player.UserId, ProductId = count, PurchaseId = "test" .. os.clock() })
			elseif what == "Play" then
				profile.Shop.Play = { Day = ShopConfig.Day(os.time()), Seconds = count, Taken = {} }
			elseif what == "Login" then
				profile.Shop.Login = { Day = ShopConfig.Day(os.time()) - 1, Streak = count, Owed = 0 }
			elseif what == "Away" then
				profile.Shop.Login.Day, profile.Shop.Login.Owed = ShopConfig.Day(os.time()) - count, 0
			elseif what == "Untrain" then
				profile.Training = {}
				LoadoutService.Retrain(player)
			elseif what == "Unbundle" then
				profile.Shop.Bundle = false
			elseif what == "Spin" then
				profile.Shop.SpunAt = 0
			elseif what == "Quests" then
				for _, quest in ipairs(QuestConfig.List(profile.Quests.Day)) do
					QuestService.Count(player, quest.What, count)
				end
				if count == 0 then
					profile.Quests = { Day = profile.Quests.Day, Count = {}, Taken = {} }
				end
			elseif what == "Reset" then
				local new = DataSchema.CreateDefault()
				profile.Shop, profile.Cosmetics = new.Shop, new.Cosmetics
				for _, id in ipairs(ShopConfig.BoostOrder) do
					player:SetAttribute("Boost_" .. id, nil)
				end
				dress(player, profile)
			elseif ShopConfig.Items[what] then
				profile.Shop.Items[what] = if count > 0 then count else nil
			end
			ReplicationService.Push(player)
		end)
	end
	log:Info("started")
end

return ShopService
