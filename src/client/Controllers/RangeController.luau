--!strict
--[[
	RangeController — the shooting range on the lobby island.

	Targets fall over when shot enough and stand up again. Knocking the first one over
	starts a short challenge. It all happens on this screen alone and counts for
	nothing, so the server is not told.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LobbyConfig = require(ReplicatedStorage:WaitForChild("Config").LobbyConfig)
local Create = require(ReplicatedStorage:WaitForChild("Modules").UI.Create)
local Theme = require(ReplicatedStorage.Modules.UI.Theme)
local VFX = require(ReplicatedStorage.Modules.VFX)

local DamageNumbers = require(script.Parent.DamageNumbers)

local RangeController = {}

local config = LobbyConfig.Range
local GOLD = Color3.fromRGB(255, 205, 92)
local FALL_SECONDS = 0.22

type Target = { Home: CFrame, Health: number, DownAt: number?, HitAt: number, Seed: number }
local targets: { [Model]: Target } = {}
local count = 0
local challengeAt: number? = nil
local score, best = 0, 0
local words: { Title: TextLabel, Detail: TextLabel }? = nil

local function targetOf(model: Model): Target
	local target = targets[model]
	if not target then
		count += 1
		target = { Home = model:GetPivot(), Health = config.Health, DownAt = nil, HitAt = -10, Seed = count }
		targets[model] = target
	end
	return target
end

--[[ A bullet has hit `part`. True if that was a target, false if it was anything else. ]]
function RangeController.Strike(part: Instance, position: Vector3, damage: number): (boolean, boolean)
	local model = part.Parent
	if not model or model.Name ~= "Target" or not model:IsA("Model") then
		return false, false
	end
	local target = targetOf(model)
	if target.DownAt then
		return false, false
	end
	local now = os.clock()
	local bull = part.Name == "Bull"
	local dealt = damage * (if bull then config.Bullseye else 1)
	target.Health -= dealt
	target.HitAt = now
	local down = target.Health <= 0
	DamageNumbers.Show(-target.Seed, position, dealt, bull, down)
	if down then
		target.DownAt = now
		VFX.Sound("Thud", part)
		if not challengeAt then
			challengeAt, score = now, 0
		end
		score += 1
	end
	return true, down
end

local function show()
	local folder = Workspace:FindFirstChild("LobbyRangeScore")
	if folder then
		folder:Destroy()
	end
	local post = Instance.new("Part")
	post.Name = "LobbyRangeScore"
	post.Size = Vector3.one * 0.2
	post.Transparency = 1
	post.Anchored, post.CanCollide, post.CanQuery, post.CanTouch = true, false, false, false
	post.Position = config.Score
	local board = Create.new("BillboardGui", {
		Name = "Words", Size = UDim2.fromScale(12, 3.2), LightInfluence = 0, MaxDistance = 90, Parent = post,
	})
	local function line(from: number, tall: number, color: Color3, font: Enum.Font): TextLabel
		return Create.new("TextLabel", {
			Size = UDim2.fromScale(1, tall), Position = UDim2.fromScale(0, from), BackgroundTransparency = 1,
			Font = font, TextScaled = true, TextColor3 = color, TextStrokeTransparency = 0.35, Text = "", Parent = board,
		}) :: TextLabel
	end
	words = { Title = line(0, 0.6, GOLD, Theme.Font.Display), Detail = line(0.62, 0.36, Theme.Color.Text, Theme.Font.Medium) }
	post.Parent = Workspace
end

local function step()
	local character = (Players.LocalPlayer :: Player).Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not LobbyConfig.OnIsland(root.Position) then
		return
	end
	local island = Workspace:FindFirstChild("LobbyIsland")
	local range = island and island:FindFirstChild("Range")
	if not range then
		return
	end
	local now = os.clock()
	for _, model in ipairs(range:GetChildren()) do
		local slide = model:GetAttribute("Slide") :: number?
		if model.Name ~= "Target" or not model:IsA("Model") or (not slide and not targets[model]) then
			continue
		end
		local target = targetOf(model)
		local fallen = 0
		if target.DownAt then
			local since = now - target.DownAt
			if since >= config.Down + FALL_SECONDS then
				target.DownAt, target.Health = nil, config.Health
			else
				fallen = math.min(since / FALL_SECONDS, (config.Down + FALL_SECONDS - since) / FALL_SECONDS, 1)
			end
		end
		local shake = math.max(1 - (now - target.HitAt) / 0.25, 0)
		if slide or fallen > 0 or now - target.HitAt < config.Down + 1 then
			local across = if slide then math.sin(now * 0.9 + target.Seed) * slide else 0
			model:PivotTo(target.Home * CFrame.new(across, 0, 0)
				* CFrame.Angles(math.rad(84) * fallen * fallen + math.sin(now * 45) * 0.09 * shake, 0, 0))
		end
	end

	if challengeAt and now - challengeAt >= config.Challenge then
		challengeAt = nil
		best = math.max(best, score)
		VFX.Sound("LevelUp", Workspace.CurrentCamera)
	end
	if words then
		if challengeAt then
			words.Title.Text = string.format("%d DOWN", score)
			words.Detail.Text = string.format("%d seconds left", math.ceil(config.Challenge - (now - challengeAt)))
		elseif best > 0 then
			words.Title.Text = string.format("BEST %d", best)
			words.Detail.Text = string.format("You got %d. Shoot a target to go again", score)
		else
			words.Title.Text = "TARGET CHALLENGE"
			words.Detail.Text = string.format("How many can you drop in %d seconds?", config.Challenge)
		end
	end
end

local started = false

function RangeController.Start()
	if started then
		return
	end
	started = true
	show()
	RunService.Heartbeat:Connect(step)
end

return RangeController
