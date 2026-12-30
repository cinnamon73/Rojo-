--!strict
--[[
	MerchantController — Fergus Pennywhistle, behind the counter of the coin shop.

	He says hello when you walk up, and E opens the shop (CoinShopController). He is only on
	your screen. His body is ServerStorage.Villagers.Merchant,
	which EventService shares; he stands where the shop's invisible Keeper part is.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")
local UIModules = Modules:WaitForChild("UI")

local Create = require(UIModules.Create)
local LobbyConfig = require(Config.LobbyConfig)
local Moves: any = require(Modules.VillagerMoves)
local Theme = require(UIModules.Theme)
local VFX = require(Modules.VFX)

local CoinShopController = require(script.Parent.CoinShopController)
local StoreKit = require(script.Parent.StoreKit)

local MerchantController = {}

local MERCHANT = LobbyConfig.Merchant
local SEEN = 130 -- he stands still beyond this
local PROMPT = 16
local TEXT, WIDTH = 18, 300 -- how big he talks, and how wide before a new line
local GOLD = Color3.fromRGB(255, 206, 92)

local player = Players.LocalPlayer
local runState: Instance

type Body = {
	Model: Model, Root: BasePart, Joints: { [string]: Motor6D },
	Bubble: Frame, Line: TextLabel, Prompt: ProximityPrompt,
}

local body: Body? = nil
local heard = false -- he has greeted you since you walked up
local quietAt = 0 -- when the line he is saying goes away
local last = 0 -- which line that was
local talk, look = 0, 0

local function say(first: boolean)
	local who = body
	if not who then
		return
	end
	local pick = 1
	if not first then
		-- Any but the greeting and the one just said.
		repeat
			pick = math.random(2, #MERCHANT.Lines)
		until pick ~= last
	end
	last = pick
	local words = MERCHANT.Lines[pick]
	local room = TextService:GetTextSize(words, TEXT, Theme.Font.Bold, Vector2.new(WIDTH, 200))
	who.Line.Text = words
	who.Bubble.Size = UDim2.fromOffset(room.X + 34, room.Y + 18)
	who.Bubble.Visible = true
	quietAt = os.clock() + MERCHANT.Says
	VFX.Sound("Pick", who.Root)
end

local function build(): Body?
	local island = Workspace:FindFirstChild("LobbyIsland")
	local shop = island and island:FindFirstChild("Shop")
	local keeper = shop and shop:FindFirstChild("Keeper") :: BasePart?
	local people = ReplicatedStorage:FindFirstChild("Villagers")
	local template = people and people:FindFirstChild("Merchant")
	-- Before the game has loaded he could be copied with pieces missing.
	if not game:IsLoaded() or not keeper or not template then
		return nil
	end
	local model = template:Clone() :: Model
	local root = model.PrimaryPart :: BasePart
	local joints = {}
	for _, item in ipairs(model:GetDescendants()) do
		if item:IsA("Motor6D") then
			joints[item.Name] = item
		end
	end
	root.CFrame = keeper.CFrame

	-- Always on top, or the awning would hide what he says.
	local board = Create.new("BillboardGui", {
		Name = "Speech", Size = UDim2.fromOffset(340, 110), StudsOffsetWorldSpace = Vector3.new(0, 8.6, 0),
		MaxDistance = 60, LightInfluence = 0, AlwaysOnTop = true, Adornee = root, Parent = model,
	})
	Create.new("TextLabel", {
		Name = "Who", Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 1, -22), BackgroundTransparency = 1,
		Font = Theme.Font.Display, TextSize = 17, TextColor3 = GOLD, TextStrokeTransparency = 0.2, Text = MERCHANT.Name, Parent = board,
	})
	local bubble = Create.new("Frame", {
		Name = "Bubble", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -28),
		BackgroundColor3 = Color3.fromRGB(250, 244, 228), BorderSizePixel = 0, Visible = false, Parent = board,
	}, {
		Create.Corner(UDim.new(0, 12)),
	}) :: Frame
	local line = Create.new("TextLabel", {
		Name = "Line", Size = UDim2.new(1, -26, 1, 0), Position = UDim2.fromOffset(13, 0), BackgroundTransparency = 1, Font = Theme.Font.Bold,
		TextSize = TEXT, TextWrapped = true, TextColor3 = Color3.fromRGB(48, 28, 74), Text = "", Parent = bubble,
	}) :: TextLabel

	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = MERCHANT.Name
	prompt.ActionText = "Shop"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = PROMPT
	prompt.RequiresLineOfSight = false
	prompt.UIOffset = Vector2.new(0, 60)
	prompt.Triggered:Connect(function()
		say(false)
		CoinShopController.Open()
	end)
	local hold = Instance.new("Attachment")
	hold.Position = Vector3.new(0, 3, 0)
	hold.Parent = root
	prompt.Parent = hold
	model.Parent = Workspace
	return { Model = model, Root = root, Joints = joints, Bubble = bubble, Line = line, Prompt = prompt }
end

local function clear()
	if body then
		body.Model:Destroy()
		body = nil
	end
	heard, last, talk, look = false, 0, 0, 0
end

local function step(dt: number)
	local who = body
	if not who then
		return
	end
	local now = os.clock()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local toward = if root then who.Root.CFrame:PointToObjectSpace(root.Position) else Vector3.new(0, 0, -SEEN)
	local distance = toward.Magnitude
	if CoinShopController.IsOpen() and distance > PROMPT + 12 then
		StoreKit.Show(nil)
	end
	who.Prompt.Enabled = StoreKit.Opened() == nil
	if distance > SEEN then
		return
	end
	if distance < MERCHANT.Hears and not heard then
		heard = true
		say(true)
	elseif distance > MERCHANT.Hears + 8 then
		heard = false
	end
	local talking = now < quietAt
	who.Bubble.Visible = talking
	local ease = math.min(1, dt * 8)
	talk += ((if talking then 1 else 0) - talk) * ease
	-- His eyes follow you, as far as his neck goes.
	local aim = if distance < 45 then math.clamp(math.deg(math.atan2(-toward.X, -toward.Z)), -75, 75) else 0
	look += (aim - look) * ease * 0.6
	Moves.Keep(who.Joints, now, talk, look)
end

local started = false

function MerchantController.Start()
	if started then
		return
	end
	started = true
	runState = ReplicatedStorage:WaitForChild("RunState")
	RunService.RenderStepped:Connect(step)
	-- The shop streams in, and he goes home while a run is on.
	task.spawn(function()
		while true do
			local open = runState:GetAttribute("Phase") == "Lobby"
			if open and not body then
				body = build()
			elseif not open and body then
				clear()
			end
			task.wait(0.5)
		end
	end)
end

return MerchantController
