--!strict
--[[
	PerkController — what a class does by itself that you have to see to play.

	Sheriff   a WANTED sign over the one with a price on it, whoever else is in the way
	Gunner    how full Barrage is, which GunController's shots fill as the server does
	Blood     how many more must die before Blood Rush ends
	Jester    how many guns Last Laugh would bring back
	Zealot    how hot they are

	Scout     how many they have killed this run

	RunHudController writes it by your health, or Line next to F while the class has no
	screen of its own. The server's own count is in PerkService.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ClassConfig = require(ReplicatedStorage:WaitForChild("Config").ClassConfig)
local Modules = ReplicatedStorage:WaitForChild("Modules")
local Create = require(Modules:WaitForChild("UI").Create)
local Remotes = require(Modules.Remotes)
local Theme = require(Modules.UI.Theme)

local GunController = require(script.Parent.GunController)
local HordeController = require(script.Parent.HordeController)

local PerkController = {}

local player = Players.LocalPlayer
local LOOK = Theme.Worn
-- Over the middle of whoever it is.
local LIFT = Vector3.new(0, 4.6, 0)

local client: any = nil
local wanted: number? = nil
local sign: BasePart
local heat, shotAt = 0, 0

--[[ How full Barrage is, 0 to 1. ]]
local function barrage(): number
	local config = ClassConfig.Barrage
	local idle = math.max(os.clock() - shotAt - config.Grace, 0)
	return math.clamp((heat - idle * config.Drain) / config.Full, 0, 1)
end

local function percent(share: number): string
	return string.format("%d%%", math.floor(share * 100 + 0.5))
end

--[[ What this class keeps an eye on: a number, the words after it, whether that is good news
     right now, and how full its gauge is, 0 to 1. ]]
function PerkController.Reading(): (string, string, boolean, number)
	if not client then
		return "", "", false, 0
	end
	local stats = client.Stats
	if stats.Barrage > 0 then
		local share = barrage()
		if share > 0.01 then
			return percent(share), "Barrage", share >= 1, share
		end
	elseif stats.Bounty > 0 then
		local count = client.Loadout.Bounties or 0
		if count > 0 then
			return tostring(count), if count == 1 then "bounty" else "bounties", wanted ~= nil, 0
		end
		return "", "", wanted ~= nil, 0
	elseif stats.BloodCost > 0 then
		local left = player:GetAttribute("RushLeft")
		if left then
			return if left > 0 then tostring(left) else "", if left > 0 then "more to live" else "You will live", left <= 0, 0
		end
	elseif ClassConfig.Rule(client.Loadout, "Cursed") then
		local count = #(client.Loadout.Past or {})
		if count > 0 then
			return tostring(count), if count == 1 then "gun waiting" else "guns waiting", count >= ClassConfig.Troupe, count / ClassConfig.Troupe
		end
	elseif player:GetAttribute("Ablaze") then
		return "", "Ablaze", true, 1
	elseif (player:GetAttribute("Heat") or 0) > 0 then
		local heated = player:GetAttribute("Heat")
		return percent(heated), "Heat", false, heated
	elseif client.Loadout.Class == "Scout" then
		local kills = player:GetAttribute("RunKills") or 0
		if kills > 0 then
			return tostring(kills), if kills == 1 then "kill" else "kills", false, 0
		end
	end
	return "", "", false, 0
end

--[[ The same in one line, for beside F. ]]
function PerkController.Line(): (string, boolean)
	local big, small, good = PerkController.Reading()
	return if big ~= "" then big .. " " .. small else small, good
end

local function step()
	local last = GunController.LastShotAt()
	if last ~= shotAt then
		heat = if client.Stats.FreeAmmo then ClassConfig.Barrage.Full else ClassConfig.Warm(heat, last - shotAt)
		shotAt = last
	end
	local at = if wanted then HordeController.CentreOf(wanted) else nil
	sign.Parent = if at then Workspace else nil
	if at then
		sign.CFrame = CFrame.new(at + LIFT)
	end
end

local started = false

function PerkController.Start(clientState: any)
	if started then
		return
	end
	started = true
	client = clientState

	sign = Create.new("Part", {
		Name = "Wanted", Size = Vector3.one * 0.1, Transparency = 1, Anchored = true,
		CanCollide = false, CanQuery = false, CanTouch = false,
	}) :: BasePart
	local gui = Create.new("BillboardGui", {
		Name = "Sign", Size = UDim2.fromOffset(150, 46), AlwaysOnTop = true, LightInfluence = 0, MaxDistance = 1000, Parent = sign,
	}) :: BillboardGui
	Create.Label("WANTED", {
		Name = "Word", Size = UDim2.new(1, 0, 0, 30), Font = LOOK.Font, TextSize = 28, TextColor3 = LOOK.Gold,
		TextStrokeTransparency = 0.2, TextXAlignment = Enum.TextXAlignment.Center, Parent = gui,
	})
	Create.new("Frame", {
		Name = "Point", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 37), Size = UDim2.fromOffset(9, 9),
		Rotation = 45, BackgroundColor3 = LOOK.Gold, BorderSizePixel = 0, Parent = gui,
	}, { Create.Stroke(LOOK.Pit, 1.5, 0.2) })

	;(Remotes.Get("CombatEvent") :: RemoteEvent).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and payload.Kind == "Wanted" then
			wanted = tonumber(payload.Id)
		end
	end)
	RunService.Heartbeat:Connect(step)
end

return PerkController
