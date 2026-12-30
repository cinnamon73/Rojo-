--!strict
--[[
	HatcheryController — the eggs on their stands on the lobby island. Opening one happens
	there and then: names spin past over it while it rocks, it breaks, and out comes a pet.

	Three at once stand like a podium, the best of them in the middle. Automatic repeats
	whatever you opened last until you stop it, walk off or run out of coins. Both are
	gamepasses (PassService), and the buttons are HatchCard. The pets you own are in
	PetMenuController. The server takes the coins and rolls (see PetService).
	The stands are Workspace.LobbyIsland.Hatchery, each with an invisible Spot for the egg.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local RunPhase = require(Modules.RunPhase)
local UIModules = Modules:WaitForChild("UI")
local Create = require(UIModules.Create)
local Config = ReplicatedStorage:WaitForChild("Config")
local MonetizationConfig = require(Config.MonetizationConfig)
local PetConfig = require(Config.PetConfig)
local Remotes = require(Modules.Remotes)
local ShopConfig = require(Config.ShopConfig)
local Theme = require(UIModules.Theme)
local VFX = require(Modules.VFX)

local CameraController = require(script.Parent.CameraController)
local HatchCard = require(script.Parent.HatchCard)
local PetController = require(script.Parent.PetController)

local HatcheryController = {}

local EGG_SCALE = 1.35
local PET_SCALE = 1.3
local SIDE_SCALE = 1.05 -- the two beside it, when three open
local ASIDE = Vector3.new(4.1, -1.05, -1.1) -- where they stand: on the step of the stand
local REACH = 13 -- how close you have to be
local SHOWN = 2.6 -- seconds a pet stands there
local AGAIN = 0.45 -- and how soon you may start the next one
local AUTO = 1.3 -- or how soon it starts by itself on automatic
local AUTO_GOOD = 2.4 -- longer if there is something to look at
local ORDER = { 0.36, 0, 0.18 } -- three break one after another, the best one last
local EPIC = table.find(PetConfig.Rarities, "Epic") :: number
local DROP = 0.35 -- seconds a new egg takes to land
local SIGN = Vector3.new(0, 9.6, 0) -- over the spot

type Slot = {
	At: CFrame, Model: Model, Pieces: { any }, Board: BillboardGui, Reel: Frame, Name: TextLabel, Rarity: TextLabel, News: TextLabel,
	Answer: any, OpensAt: number, Opened: boolean, Ticked: number, Light: PointLight,
	Pet: Model?, PetPieces: { any }, PetId: string,
}
type Stand = {
	Egg: PetConfig.Egg, Spot: CFrame, Root: BasePart, Slots: { Slot }, Count: number,
	Offer: Frame, Price: TextLabel, Odds: { [string]: TextLabel }, Luck: number,
	State: string, -- Idle, Shaking, Open, Landing
	Since: number, Answered: boolean, Rest: number, Complain: number, Complaint: string,
}

local player = Players.LocalPlayer
local client: any = nil
local runState: Instance
local stands: { Stand } = {}
local auto: Stand? = nil -- the one that keeps opening by itself
local last = 1 -- how many were opened last
local modal: TextButton -- lets the mouse go while Roblox asks about a purchase
local facing: Stand? = nil -- the one the card is on
local parts: { BasePart }, frames: { CFrame } = {}, {}

local function comma(value: number): string
	local grouped = string.reverse((string.gsub(string.reverse(tostring(math.floor(value))), "(%d%d%d)", "%1,")))
	return (string.gsub(grouped, "^,", ""))
end

local function sound(name: string, pitch: number, loud: number?)
	VFX.Sound(name, SoundService, { pitch, loud or 0.8 })
end

local function has(key: string): boolean
	return player:GetAttribute("Pass_" .. key) == true
end

--[[ What this many cost you just now, after the free ones in your bag, and what you have. ]]
local function priceOf(egg: PetConfig.Egg, count: number): (number, number)
	local profile = client.Profile
	return egg.Price * math.max(count - ShopConfig.FreeEggs(profile, egg.Id), 0), profile and profile.Currency and profile.Currency.Coins or 0
end

local function near(stand: Stand, extra: number): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and (root.Position - stand.Spot.Position).Magnitude < REACH + extra
end

--========================================================================
-- Hatching
--========================================================================

local function clearPet(slot: Slot)
	if slot.Pet then
		slot.Pet:Destroy()
		slot.Pet = nil
	end
	slot.Light.Enabled = false
end

local function reset(stand: Stand, state: string, count: number?)
	for index, slot in ipairs(stand.Slots) do
		clearPet(slot)
		for _, piece in ipairs(slot.Pieces) do
			piece.Part.Transparency = 0
		end
		slot.Answer, slot.Opened, slot.Ticked = nil, false, 0
		slot.Reel.Visible = false
		slot.Model.Parent = if index <= (count or 1) then Workspace else nil
	end
	stand.Count = count or 1
	stand.State, stand.Since, stand.Answered = state, os.clock(), false
	stand.Offer.Visible = true
end

local function complain(stand: Stand, words: string)
	stand.Complaint, stand.Complain = words, os.clock() + 2.5
	sound("Reload", 0.7)
end

local function spin(stand: Stand, count: number)
	if stand.State == "Shaking" then
		return
	elseif stand.State == "Open" and os.clock() - stand.Since < AGAIN then
		return
	end
	local price, coins = priceOf(stand.Egg, count)
	if coins < price and not runState:GetAttribute("EggAsk") then
		auto = nil
		if stand.State == "Open" then
			reset(stand, "Landing")
		end
		complain(stand, string.format("You need %s more coins", comma(price - coins)))
		return
	end
	last = count
	reset(stand, "Shaking", count)
	stand.Offer.Visible = false
	for index = 1, count do
		local slot = stand.Slots[index]
		slot.Reel.Visible, slot.News.Text = true, ""
		local middle = index == 1
		slot.Board.Size = if count == 1 then UDim2.fromScale(8.4, 2.9) else UDim2.fromScale(5.4, 1.9)
		slot.Board.StudsOffsetWorldSpace = if count == 1 then SIGN elseif middle then Vector3.new(0, 7.7, 0) else Vector3.new(0, 5.6, 0)
	end
	sound("Pick", 1.5)
	-- It rocks while the server answers, so there is never a wait.
	task.spawn(function()
		local ok, answer = pcall(function()
			return (Remotes.Get("HatchRequest") :: RemoteFunction):InvokeServer(stand.Egg.Id, count)
		end)
		if ok and type(answer) == "table" and answer.Success then
			local results = answer.Results
			local function rank(result: any): number
				return table.find(PetConfig.Rarities, (PetConfig.Get(result.Id) :: PetConfig.Pet).Rarity) or 1
			end
			-- The best one goes in the middle.
			for index = 2, #results do
				if rank(results[index]) > rank(results[1]) then
					results[1], results[index] = results[index], results[1]
				end
			end
			for index, result in ipairs(results) do
				stand.Slots[index].Answer = result
			end
			stand.Rest = if rank(results[1]) > EPIC then AUTO_GOOD else AUTO
			stand.Answered = true
			return
		end
		auto = nil
		if stand.Root.Parent then
			reset(stand, "Idle")
			complain(stand, if ok and type(answer) == "table" and answer.Error then answer.Error else "Try again")
		end
	end)
end

local function open(stand: Stand, slot: Slot)
	local answer = slot.Answer
	local pet = PetConfig.Get(answer.Id) :: PetConfig.Pet
	local color = PetConfig.RarityColor[pet.Rarity]
	local place = table.find(PetConfig.Rarities, pet.Rarity) or 1
	slot.Opened = true
	local model, list = PetController.Copy(answer.Id, if slot == stand.Slots[1] then PET_SCALE else SIDE_SCALE)
	if model then
		model.Name = "Hatched"
		slot.Pet, slot.PetPieces, slot.PetId = model, list, answer.Id
		PetController.Pose(answer.Id, list, slot.At, os.clock(), 0, 0, 0, parts, frames)
		model.Parent = Workspace
	end
	slot.Name.Text, slot.Name.TextColor3 = pet.Name, Theme.Color.Text
	slot.Rarity.Text, slot.Rarity.TextColor3 = string.upper(pet.Rarity) .. "  ·  " .. pet.Role, color
	slot.News.Text = if answer.New then "NEW!"
		elseif answer.Refund then comma(answer.Refund) .. " coins back"
		elseif answer.Level > answer.Before then "Now level " .. answer.Level
		else "One more copy"
	slot.News.TextColor3 = if answer.New then Theme.Color.Positive else Theme.Color.TextMuted
	slot.Light.Color, slot.Light.Enabled = color, true

	local middle = slot.At.Position + Vector3.new(0, 2.4, 0)
	VFX.Burst(middle, color, 0.6 + place * 0.3)
	VFX.GroundRing(slot.At.Position + Vector3.new(0, 0.2, 0), color, (3 + place * 1.4) * (if stand.Count > 1 then 0.6 else 1), 0.5)
	if place > EPIC then
		VFX.Blast(middle, 5 + place, color)
	end
	sound(if place >= EPIC then "LevelUp" else "Pick", 1.35 - place * 0.1, 0.7 + place * 0.1)
	sound("SkullBreak", 1.1, 0.7)
end

--========================================================================
-- The buttons
--========================================================================

--[[ Roblox's own window asks, and only the player can say yes in it. ]]
local function offerPass(stand: Stand, key: string)
	local pass = MonetizationConfig.Gamepasses[key]
	if not MonetizationConfig.IsConfigured(pass) then
		complain(stand, pass.Name .. " is not on sale yet")
		return
	end
	CameraController.SetFree(true)
	modal.Visible = true
	local ok = pcall(function()
		MarketplaceService:PromptGamePassPurchase(player, pass.Id)
	end)
	if not ok then
		CameraController.SetFree(false)
		modal.Visible = false
		complain(stand, "Try again")
	end
end

local function pressed(stand: Stand, kind: string)
	if kind == "Three" and not has("TripleHatch") then
		offerPass(stand, "TripleHatch")
	elseif kind == "Auto" and not has("AutoHatch") then
		offerPass(stand, "AutoHatch")
	elseif kind == "Auto" then
		auto = if auto == stand then nil else stand
		sound("Pick", if auto then 1.7 else 1)
		if auto then
			spin(stand, last)
		end
	else
		-- On automatic this also changes how many it goes on with.
		last = if kind == "Three" then PetConfig.MaxHatch else 1
		spin(stand, last)
	end
end

local function drawCard(now: number)
	local at: Stand? = nil
	local camera = Workspace.CurrentCamera
	if not CameraController.IsFree() and camera then
		for _, stand in ipairs(stands) do
			local _, seen = camera:WorldToViewportPoint(stand.Spot.Position + Vector3.new(0, 1.5, 0))
			if seen and near(stand, 0) then
				at = stand
			end
		end
	end
	facing = at
	HatchCard.Show(if at then at.Root else nil, if at then at.Egg.Color else nil, if at then at.Egg.Model else nil)
	if not at then
		return
	end
	local function coinsFor(count: number): (string, Color3)
		local price, coins = priceOf((at :: Stand).Egg, count)
		return if price == 0 then "FREE" else comma(price), if price == 0 then Theme.Color.Positive elseif coins >= price then Theme.Color.Coins else Theme.Color.Negative
	end
	local function lock(key: string): string
		return MonetizationConfig.Gamepasses[key].Price .. " Robux"
	end
	local busy = at.State == "Shaking"
	local one, oneColor = coinsFor(1)
	local three, threeColor = coinsFor(PetConfig.MaxHatch)
	local tripled, automated, on = has("TripleHatch"), has("AutoHatch"), auto == at
	HatchCard.Draw({
		{ Title = "OPEN", Below = one, Color = oneColor, Locked = false, On = false, Dull = busy },
		{ Title = "OPEN 3x", Below = if tripled then three else lock("TripleHatch"), Color = threeColor, Locked = not tripled, On = false, Dull = busy and tripled },
		{
			Title = if on then "STOP" else "AUTO", Below = if not automated then lock("AutoHatch") elseif on then "Opening " .. last .. "x" else "Off",
			Color = if on then Theme.Color.Text else Theme.Color.TextMuted, Locked = not automated, On = on, Dull = false,
		},
	}, if at.Complain > now then at.Complaint else nil, Theme.Color.Warning, now)
end

--========================================================================
-- Every frame
--========================================================================

local function step(now: number)
	table.clear(parts)
	table.clear(frames)
	if auto and not near(auto, 3) then
		auto = nil
	end
	for index, stand in ipairs(stands) do
		local since = now - stand.Since
		local price, coins = priceOf(stand.Egg, 1)
		local free = ShopConfig.FreeEggs(client.Profile, stand.Egg.Id)
		stand.Price.Text = if free > 0 then free .. " FREE" else comma(price) .. " coins"
		local luck = ShopConfig.LuckTimes(player:GetAttribute("Boost_Luck") ~= nil, has("LuckyEggs"), has("VIP") and player:GetAttribute("PaidRandom") == true)
		if luck ~= stand.Luck then
			-- The board always shows the odds as they are for you.
			stand.Luck = luck
			for rarity, odds in pairs(PetConfig.OddsOf(stand.Egg, luck)) do
				local label = stand.Odds[rarity]
				local better = odds > stand.Egg.Odds[rarity] + 0.0001
				label.Text = string.format("%g%%", math.round(odds * 100) / 100)
				label.TextColor3 = if better then Theme.Color.Positive else Theme.Color.Text
			end
		end
		stand.Price.TextColor3 = if price == 0 then Theme.Color.Positive elseif coins >= price then Theme.Color.Coins else Theme.Color.TextMuted

		local far = 0
		if stand.State == "Shaking" then
			far = math.min(since / PetConfig.HatchSeconds, 1)
			if far >= 1 and stand.Answered then
				for i = 1, stand.Count do
					stand.Slots[i].OpensAt = now + (if stand.Count > 1 then ORDER[i] else 0)
				end
				-- Counted from when the last of them breaks.
				stand.State, stand.Since = "Open", now + (if stand.Count > 1 then ORDER[1] else 0)
				since = now - stand.Since
			end
		elseif stand.State == "Landing" and since >= DROP then
			stand.State, stand.Since = "Idle", now
			sound("Thud", 1.4, 0.5)
		end

		for i = 1, stand.Count do
			local slot = stand.Slots[i]
			local rock, lift, home = 0, 0, slot.At
			if stand.State == "Open" and not slot.Opened and now >= slot.OpensAt then
				open(stand, slot)
			end
			if stand.State == "Shaking" or stand.State == "Open" and not slot.Opened then
				local hard = if stand.State == "Open" then 1 else far
				rock = math.sin(now * (12 + hard * 24) + i) * (0.06 + 0.22 * hard * hard)
				lift = math.abs(math.sin(now * (6 + hard * 12) + i)) * 0.35 * hard
				if i > 1 and stand.State == "Shaking" then
					-- The other two hop out of the first.
					local out = math.min(since / 0.28, 1)
					home = stand.Spot:Lerp(slot.At, out)
					lift += math.sin(out * math.pi) * 2.4
				end
				-- Names go past, slower and slower.
				if now >= slot.Ticked then
					slot.Ticked = now + 0.05 + 0.13 * hard * hard
					local pet = PetConfig.Get(stand.Egg.Pets[math.random(#stand.Egg.Pets)]) :: PetConfig.Pet
					local color = PetConfig.RarityColor[pet.Rarity]
					slot.Name.Text, slot.Name.TextColor3 = pet.Name, color
					slot.Rarity.Text, slot.Rarity.TextColor3 = string.upper(pet.Rarity), color
					if i == 1 then
						sound("Crystal", 0.9 + hard * 0.7, 0.5)
					end
				end
			elseif stand.State == "Idle" then
				-- Every few seconds something inside gives it a kick.
				local beat = (now + index * 1.9) % 4.2
				rock = if beat < 0.8 then math.sin(beat * 24) * 0.13 * (1 - beat / 0.8) else 0
			elseif stand.State == "Landing" then
				local t = math.min(since / DROP, 1)
				lift = (1 - t * t) * 7
			end

			if slot.Opened then
				local gone = now - slot.OpensAt
				for _, piece in ipairs(slot.Pieces) do
					local top = piece.Name == "Top"
					if gone > (if top then 0.4 else 0.22) then
						piece.Part.Transparency = 1
					else
						local throw = if top then CFrame.new(gone * 5, gone * 17 - gone * gone * 20, gone * 6) else CFrame.new(0, gone * -9, 0)
						table.insert(parts, piece.Part)
						table.insert(frames, slot.At * throw * piece.Rest * (if top then CFrame.Angles(gone * 9, 0, gone * -7) else CFrame.identity))
					end
				end
				if slot.Pet then
					local hop = math.max(math.sin(math.min(gone / 0.45, 1) * math.pi), 0) * 2.6
					local turn = (1 - math.min(gone / 0.45, 1)) ^ 2 * math.pi * 2
					local act = if gone < 0.9 then math.sin(gone / 0.9 * math.pi) else 0
					PetController.Pose(slot.PetId, slot.PetPieces, slot.At * CFrame.new(0, hop, 0) * CFrame.Angles(0, turn + math.sin(now * 0.9) * 0.3, 0), now, 0, 0, act, parts, frames)
				end
			else
				for _, piece in ipairs(slot.Pieces) do
					table.insert(parts, piece.Part)
					table.insert(frames, home * CFrame.new(0, lift, 0) * CFrame.Angles(0, 0, rock) * piece.Rest)
				end
			end
		end

		if stand.State == "Open" then
			if auto == stand and since > stand.Rest then
				spin(stand, last)
			elseif since > SHOWN then
				reset(stand, "Landing")
			end
		elseif stand.State == "Idle" and auto == stand then
			spin(stand, last)
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	drawCard(now)
end

--========================================================================
-- Putting them out
--========================================================================

local function clear()
	HatchCard.Show(nil)
	for _, stand in ipairs(stands) do
		for _, slot in ipairs(stand.Slots) do
			clearPet(slot)
			slot.Model:Destroy()
		end
	end
	stands = {}
	auto, facing = nil, nil
end

local function line(parent: Instance, from: number, tall: number, words: string, color: Color3, font: Enum.Font, across: number?, wide: number?, side: Enum.TextXAlignment?): TextLabel
	return Create.new("TextLabel", {
		Name = "Line", Size = UDim2.fromScale(wide or 1, tall), Position = UDim2.fromScale(across or 0, from), BackgroundTransparency = 1,
		Font = font, TextScaled = true, TextColor3 = color, TextStrokeTransparency = 0.2, Text = words,
		TextXAlignment = side or Enum.TextXAlignment.Center, Parent = parent,
	}) :: TextLabel
end

--[[ A board in the air, measured in studs like the ones over the class shrines. ]]
local function board(root: BasePart, name: string, size: Vector2, up: Vector3, far: number): Frame
	local gui = Create.new("BillboardGui", {
		Name = name, Size = UDim2.fromScale(size.X, size.Y), StudsOffsetWorldSpace = up, MaxDistance = far, LightInfluence = 0,
		Adornee = root, Parent = root,
	})
	local back = Create.new("Frame", {
		Name = "Back", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Color.Backdrop, BackgroundTransparency = 0.25, BorderSizePixel = 0, Parent = gui,
	}, { Create.Corner(UDim.new(0.08, 0)) }) :: Frame
	Create.new("Frame", { Name = "Inside", Size = UDim2.fromScale(0.9, 0.88), Position = UDim2.fromScale(0.05, 0.06), BackgroundTransparency = 1, Parent = back })
	return back
end

--[[ One egg of up to three, with the names that spin past over it. ]]
local function slotAt(egg: PetConfig.Egg, at: CFrame, scale: number): Slot?
	local model, list = PetController.Copy(egg.Model, scale)
	if not model then
		return nil
	end
	local root = model.PrimaryPart :: BasePart
	root.CFrame = at
	local reel = board(root, "Reel", Vector2.new(8.4, 2.9), SIGN, 90)
	reel.Visible = false
	local words = reel:FindFirstChild("Inside") :: Frame
	local hold = Instance.new("Attachment")
	hold.Position = Vector3.new(0, 3, 0)
	hold.Parent = root
	local light = Instance.new("PointLight")
	light.Range, light.Brightness, light.Enabled = 14, 0.7, false
	light.Parent = hold
	return {
		At = at, Model = model, Pieces = list, Board = reel.Parent :: BillboardGui, Reel = reel, Light = light,
		Name = line(words, 0, 0.46, "", Theme.Color.Text, Theme.Font.Display),
		Rarity = line(words, 0.47, 0.25, "", Theme.Color.Text, Theme.Font.Bold),
		News = line(words, 0.74, 0.25, "", Theme.Color.Text, Theme.Font.Bold),
		Answer = nil, OpensAt = 0, Opened = false, Ticked = 0, Pet = nil, PetPieces = {}, PetId = "",
	}
end

local function place()
	local island = Workspace:FindFirstChild("LobbyIsland")
	local hatchery = island and island:FindFirstChild("Hatchery")
	if not hatchery or not game:IsLoaded() or not ReplicatedStorage:FindFirstChild("PetModels") then
		return
	end
	for _, id in ipairs(PetConfig.EggOrder) do
		local egg = PetConfig.GetEgg(id) :: PetConfig.Egg
		local home = hatchery:FindFirstChild(id)
		local spot = home and home:FindFirstChild("Spot") :: BasePart?
		local slots: { Slot } = {}
		if spot then
			for index = 1, PetConfig.MaxHatch do
				local side = if index == 1 then nil elseif index == 2 then 1 else -1
				local slot = slotAt(egg, if side then spot.CFrame * CFrame.new(ASIDE.X * side, ASIDE.Y, ASIDE.Z) else spot.CFrame, if side then SIDE_SCALE else EGG_SCALE)
				if slot then
					table.insert(slots, slot)
				end
			end
		end
		if not spot or #slots < PetConfig.MaxHatch then
			clear() -- still streaming in
			return
		end
		local root = slots[1].Model.PrimaryPart :: BasePart

		local rarities = {}
		for _, rarity in ipairs(PetConfig.Rarities) do
			if egg.Odds[rarity] then
				table.insert(rarities, rarity)
			end
		end
		local offer = board(root, "Offer", Vector2.new(7.6, 2.5 + #rarities * 0.55), SIGN + Vector3.new(0, #rarities * 0.27, 0), 70)
		local inside = offer:FindFirstChild("Inside") :: Frame
		local unit = 1 / (2 + #rarities * 0.55)
		line(inside, 0, 1.05 * unit, egg.Name, egg.Color, Theme.Font.Display)
		local price = line(inside, 1.05 * unit, 0.85 * unit, "", Theme.Color.Coins, Theme.Font.Bold)
		local odds = {}
		for i, rarity in ipairs(rarities) do
			local y = (2 + (i - 1) * 0.55) * unit
			line(inside, y, 0.5 * unit, rarity, PetConfig.RarityColor[rarity], Theme.Font.Bold, 0.06, 0.55, Enum.TextXAlignment.Left)
			odds[rarity] = line(inside, y, 0.5 * unit, string.format("%g%%", egg.Odds[rarity]), Theme.Color.Text, Theme.Font.Bold, 0.6, 0.34, Enum.TextXAlignment.Right)
		end

		slots[1].Model.Parent = Workspace
		local stand: Stand = {
			Egg = egg, Spot = spot.CFrame, Root = root, Slots = slots, Count = 1, Offer = offer, Price = price, Odds = odds, Luck = 1,
			State = "Idle", Since = 0, Answered = false, Rest = AUTO, Complain = 0, Complaint = "",
		}
		table.insert(stands, stand)
	end
end

local started = false

function HatcheryController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState
	runState = ReplicatedStorage:WaitForChild("RunState")
	HatchCard.Start(function(kind)
		if facing then
			pressed(facing, kind)
		end
	end)
	modal = Create.new("TextButton", {
		Name = "Modal", Modal = true, Visible = false, Text = "", BackgroundTransparency = 1, Size = UDim2.fromOffset(1, 1),
		Parent = Create.new("ScreenGui", { Name = "PassWindow", ResetOnSpawn = false, Parent = player:WaitForChild("PlayerGui") }),
	}) :: TextButton
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(who, _, bought)
		if who ~= player or not modal.Visible then
			return
		end
		modal.Visible = false
		CameraController.SetFree(false)
		if bought then
			sound("LevelUp", 1)
		end
	end)
	RunService.RenderStepped:Connect(function()
		if #stands > 0 then
			step(os.clock())
		end
	end)
	-- The island streams in, and all of this is put away while a run is on.
	task.spawn(function()
		while true do
			local lobby = RunPhase.Of(player) == "Lobby"
			if lobby and #stands == 0 then
				place()
			elseif not lobby and #stands > 0 then
				clear()
			end
			task.wait(0.4)
		end
	end)
end

return HatcheryController
