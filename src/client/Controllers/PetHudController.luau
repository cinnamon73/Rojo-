--!strict
--[[
	PetHudController — your own pets in a run: a tile each in the bottom right, with how much
	health they have left. A dead one goes dark and counts down to when it is back, and V, or
	the biscuit over them, brings it back at once.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local UIModules = Modules:WaitForChild("UI")
local Create = require(UIModules.Create)
local PetConfig = require(ReplicatedStorage:WaitForChild("Config").PetConfig)
local RunPhase = require(Modules.RunPhase)
local ShopConfig = require(ReplicatedStorage:WaitForChild("Config").ShopConfig)
local Theme = require(UIModules.Theme)
local Worn = require(UIModules.Worn)

local StoreKit = require(script.Parent.StoreKit)

local PetHudController = {}

local player = Players.LocalPlayer
local SIZE, GAP = 74, 12
local LOW, WELL = Color3.fromRGB(235, 62, 66), Color3.fromRGB(120, 226, 96)
local DARK = Color3.fromRGB(70, 66, 84)

type Tile = { Frame: Frame, View: ViewportFrame, Fill: Frame, Track: Frame, Time: TextLabel, Ring: UIStroke, Pop: UIScale, Color: Color3, Dead: boolean, Health: number }

local row: Frame
local tiles: { Tile } = {}
local states: { PetConfig.State } = {}
local biscuit: TextButton
local left: TextLabel -- how many there are
local asking = false

--[[ Feeds one to whichever pet has the longest to wait. ]]
local function revive()
	if asking or RunPhase.Of(player) ~= "Wave" or #tiles == 0 then
		return
	end
	local dead = false
	for _, tile in ipairs(tiles) do
		dead = dead or tile.Dead
	end
	if not dead then
		return
	elseif (StoreKit.Shop().Items.PetRevive or 0) < 1 then
		StoreKit.Toast("No Revive Biscuits left", Theme.Color.Warning)
		return
	end
	asking = true
	StoreKit.Ask("Use", "PetRevive")
	asking = false
end

local function buildBiscuit(sheet: Instance)
	local item = ShopConfig.Items.PetRevive
	biscuit = Create.new("TextButton", {
		Name = "Revive", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 1), Size = UDim2.fromOffset(160, 56), Position = UDim2.new(1, -52, 1, -46 - SIZE - 16),
		BackgroundColor3 = Theme.Worn.Dark, BackgroundTransparency = 0.25, BorderSizePixel = 0, Visible = false, Parent = sheet,
	}, { Create.Corner(UDim.new(0, 8)), Create.Stroke(item.Color:Lerp(Theme.Worn.Metal, 0.25), 2) }) :: TextButton
	StoreKit.Picture(item.Model, biscuit, UDim2.fromOffset(54, 54), UDim2.fromOffset(104, 1), 2.3)
	local key = Worn.Line("Key", biscuit, UDim2.fromOffset(100, 26), UDim2.fromOffset(12, 5), 22, { ZIndex = 4 })
	key.Text = if UserInputService.KeyboardEnabled then ShopConfig.ReviveKey.Name .. "  Revive" else "Revive"
	left = Worn.Line("Left", biscuit, UDim2.fromOffset(90, 20), UDim2.fromOffset(12, 30), 16, { ZIndex = 4, TextColor3 = item.Color })
	biscuit.Activated:Connect(revive)
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == ShopConfig.ReviveKey and not processed then
			revive()
		end
	end)
end

local function build()
	for _, tile in ipairs(tiles) do
		tile.Frame:Destroy()
	end
	table.clear(tiles)
	local list = PetConfig.Read(player:GetAttribute("Pets"))
	row.Size = UDim2.fromOffset(math.max(#list * (SIZE + GAP) - GAP, 0), SIZE)
	for slot, out in ipairs(list) do
		local pet = PetConfig.Get(out.Id) :: PetConfig.Pet
		local color = PetConfig.RarityColor[pet.Rarity]:Lerp(Theme.Worn.Metal, 0.25)
		local ring = Create.Stroke(color, 2) :: UIStroke
		local pop = Create.new("UIScale", {}) :: UIScale
		local frame = Create.new("Frame", {
			Name = out.Id, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(SIZE, SIZE), Position = UDim2.fromOffset((slot - 1) * (SIZE + GAP) + SIZE / 2, SIZE / 2),
			BackgroundColor3 = Theme.Worn.Dark, BackgroundTransparency = 0.25, BorderSizePixel = 0, Parent = row,
		}, { Create.Corner(UDim.new(0, 8)), ring, pop }) :: Frame
		local view = StoreKit.Picture(out.Id, frame, UDim2.new(1, -6, 1, -12), UDim2.fromOffset(3, 1), 2.3)
		local track = Create.new("Frame", {
			Name = "Track", Size = UDim2.new(1, -12, 0, 6), Position = UDim2.new(0, 6, 1, -10), BackgroundColor3 = Color3.fromRGB(18, 15, 24), BorderSizePixel = 0, ZIndex = 3, Parent = frame,
		}, { Create.Corner(UDim.new(1, 0)) }) :: Frame
		local fill = Create.new("Frame", { Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WELL, BorderSizePixel = 0, ZIndex = 4, Parent = track }, { Create.Corner(UDim.new(1, 0)) }) :: Frame
		local time = Worn.Line("Time", frame, UDim2.fromScale(1, 1), UDim2.new(), 28, { TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5, Visible = false })
		tiles[slot] = { Frame = frame, View = view, Fill = fill, Track = track, Time = time, Ring = ring, Pop = pop, Color = color, Dead = false, Health = 1 }
	end
end

local function read()
	states = PetConfig.ReadHealth(player:GetAttribute("PetHealth"))
end

local function step(dt: number)
	local shown = #tiles > 0 and RunPhase.Of(player) == "Wave"
	row.Visible = shown
	if not shown then
		biscuit.Visible = false
		return
	end
	local anyDead = false
	for slot, tile in ipairs(tiles) do
		local state = states[slot]
		local back = state and state.Back
		local dead = back ~= nil
		anyDead = anyDead or dead
		if dead ~= tile.Dead then
			tile.Dead = dead
			tile.View.ImageColor3 = if dead then DARK else Color3.new(1, 1, 1)
			tile.Ring.Color = if dead then LOW:Lerp(Color3.new(), 0.45) else tile.Color
			tile.Time.Visible, tile.Track.Visible = dead, not dead
			tile.Pop.Scale = if dead then 0.8 else 1.3
			TweenService:Create(tile.Pop, Theme.Tween.Pop, { Scale = 1 }):Play()
		end
		if back then
			tile.Time.Text = tostring(math.max(math.ceil(back - Workspace:GetServerTimeNow()), 0))
			tile.Health = 0
		else
			local health = if state then state.Health else 1
			tile.Health += (health - tile.Health) * (1 - math.exp(-dt * 10))
			tile.Fill.Size = UDim2.fromScale(math.clamp(tile.Health, 0.04, 1), 1)
			tile.Fill.BackgroundColor3 = LOW:Lerp(WELL, math.clamp(tile.Health * 1.3 - 0.2, 0, 1))
		end
	end
	local many = StoreKit.Shop().Items.PetRevive or 0
	biscuit.Visible = anyDead and many > 0
	left.Text = many .. " left"
end

local started = false

--[[ After StoreKit. ]]
function PetHudController.Start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		ReplicatedStorage:WaitForChild("PetModels")
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		local gui = Create.new("ScreenGui", { Name = "PetHealth", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") }) :: ScreenGui
		local sheet = Worn.Sheet(gui)
		buildBiscuit(sheet)
		row = Create.new("Frame", { Name = "Row", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -52, 1, -46), BackgroundTransparency = 1, Visible = false, Parent = sheet }) :: Frame
		player:GetAttributeChangedSignal("Pets"):Connect(build)
		player:GetAttributeChangedSignal("PetHealth"):Connect(read)
		build()
		read()
		RunService.RenderStepped:Connect(step)
	end)
end

return PetHudController
