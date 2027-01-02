--!strict
--[[
	BoonService — the boons that fall from enemies, and what they do. Numbers in BoonConfig.

	Each wave it decides how many fall and after how many kills. One lies where its enemy
	died until someone walks over it, and then the whole team has it. Pets leave them alone,
	so when to use one is up to you.

	Lying ones are Configurations in RunState.Boons, so anyone joining sees them. Double
	damage and one hit kills are applied in EnemyService.Damage, where everything that hurts
	an enemy ends up; free shots in LoadoutService.TryShoot.

	In Studio, setting BoonAsk on RunState to an id, on the server, drops one before each player.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Config = ReplicatedStorage:WaitForChild("Config")

local BoonConfig = require(Config.BoonConfig)
local Logger = require(Modules.Logger)
local Remotes = require(Modules.Remotes)
local RunPhase = require(Modules.RunPhase)

local ElementService = require(script.Parent.ElementService)
local EnemyService = require(script.Parent.EnemyService)
local HurtService = require(script.Parent.HurtService)
local LoadoutService = require(script.Parent.LoadoutService)
local QuestService = require(script.Parent.QuestService)

local log = Logger.new("BoonService")
local random = Random.new()

local BoonService = {}

type Lying = { Boon: BoonConfig.Boon, Position: Vector3, GoesAt: number, Item: Instance }

local runState: Instance
local folder: Folder
local lying: { Lying } = {}

local waveNow = 0
local kills = 0 -- this wave
local due: { number } = {} -- after how many kills each of this wave's falls
local lastId = ""

-- The Doombell, while its toll is on its way out.
local toll: { Player: Player, Position: Vector3, At: number, Done: { [any]: boolean } }? = nil
local TOLL_REACH = 750
local tolling = false
-- Stillglass.
local still: { Player: Player, Until: number, NextAt: number }? = nil
local EVERYWHERE = 3000

local repair: (number) -> () = function() end

--[[ Registers how to mend the castle by a share of its full health. ]]
function BoonService.SetRepair(handler: (number) -> ())
	repair = handler
end

local function castle(): number
	return (runState:GetAttribute("CastleHealth") or 0) / math.max(runState:GetAttribute("CastleMax") or 1, 1)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if root and humanoid and humanoid.Health > 0 and not HurtService.IsDown(player) then root else nil
end

local function choose(): BoonConfig.Boon?
	local total = 0
	local fit = {}
	for _, boon in ipairs(BoonConfig.List) do
		if waveNow >= boon.From and boon.Id ~= lastId and (boon.Id ~= "Stoneheart" or castle() < BoonConfig.MendBelow) then
			table.insert(fit, boon)
			total += boon.Weight
		end
	end
	local roll = random:NextNumber() * total
	for _, boon in ipairs(fit) do
		roll -= boon.Weight
		if roll <= 0 then
			return boon
		end
	end
	return fit[#fit]
end

local function drop(boon: BoonConfig.Boon, position: Vector3)
	lastId = boon.Id
	local item = Instance.new("Configuration")
	item.Name = boon.Id
	item:SetAttribute("At", position)
	item:SetAttribute("GoesAt", Workspace:GetServerTimeNow() + BoonConfig.LieSeconds)
	item.Parent = folder
	table.insert(lying, { Boon = boon, Position = position, GoesAt = os.clock() + BoonConfig.LieSeconds, Item = item })
	log:Info("%s fell on wave %d", boon.Id, waveNow)
end

local function use(boon: BoonConfig.Boon, player: Player, position: Vector3)
	QuestService.Count(player, "Boons", 1)
	if boon.Id == "EndlessPowder" then
		LoadoutService.FillAll()
	end
	if boon.Seconds then
		runState:SetAttribute("Boon_" .. boon.Id, Workspace:GetServerTimeNow() + boon.Seconds)
	end
	if boon.Id == "Stillglass" then
		still = { Player = player, Until = os.clock() + (boon.Seconds :: number), NextAt = 0 }
	elseif boon.Id == "Stoneheart" then
		repair(BoonConfig.MendShare)
	elseif boon.Id == "Doombell" then
		toll = { Player = player, Position = position, At = os.clock(), Done = {} }
	end
	;(Remotes.Get("FXEvent") :: RemoteEvent):FireAllClients({ Kind = "Boon", Id = boon.Id, UserId = player.UserId, Pos = position })
	log:Info("%s took %s", player.Name, boon.Id)
end

--[[ Its toll goes out like a ripple, and whatever it passes is done for. ]]
local function stepToll()
	local bell = toll
	if not bell then
		return
	end
	local reach = (os.clock() - bell.At) * BoonConfig.BellSpeed
	tolling = true
	for _, enemy in ipairs(EnemyService.InRadius(bell.Position, reach)) do
		if not bell.Done[enemy] then
			bell.Done[enemy] = true
			local share = if enemy.Boss or enemy.Master then BoonConfig.BellBoss elseif enemy.Machine or enemy.Elite then BoonConfig.BellTough else 1
			EnemyService.Damage(enemy, math.ceil(enemy.MaxHealth * share), bell.Player, true)
		end
	end
	tolling = false
	if reach > TOLL_REACH then
		toll = nil
	end
end

local function stepStill(now: number)
	local glass = still
	if not glass then
		return
	end
	if now >= glass.Until or not glass.Player.Parent then
		still = nil
		return
	end
	if now >= glass.NextAt then
		-- Again and again, for those still arriving and those that were in the middle of a leap.
		glass.NextAt = now + 0.25
		for _, enemy in ipairs(EnemyService.InRadius(Vector3.zero, EVERYWHERE)) do
			if (enemy.SolidUntil or 0) < glass.Until - 0.3 and EnemyService.CanHurt(enemy, glass.Player) then
				ElementService.Freeze(glass.Player, enemy, glass.Until - now)
			end
		end
	end
end

local function reset()
	for _, one in ipairs(lying) do
		one.Item:Destroy()
	end
	table.clear(lying)
	table.clear(due)
	waveNow, kills, lastId = 0, 0, ""
	toll, still = nil, nil
	for _, boon in ipairs(BoonConfig.List) do
		if boon.Seconds then
			runState:SetAttribute("Boon_" .. boon.Id, nil)
		end
	end
end

--[[ A new wave: how many will fall, and when. ]]
local function plan(wave: number)
	waveNow, kills = wave, 0
	table.clear(due)
	local count = BoonConfig.PerWave
		+ (if random:NextNumber() < BoonConfig.ExtraChance then 1 else 0)
		+ (if castle() < BoonConfig.CastleLow then 1 else 0)
	local size = runState:GetAttribute("Remaining") or 0
	for _ = 1, count do
		table.insert(due, math.floor(size * random:NextNumber(BoonConfig.Earliest, BoonConfig.Latest)))
	end
	table.sort(due)
	log:Info("wave %d will drop %d", wave, count)
end

local function onKilled(position: Vector3)
	kills += 1
	if tolling or not due[1] or kills < due[1] or #lying >= BoonConfig.MostDown then
		return
	end
	for _, one in ipairs(lying) do
		if (one.Position - position).Magnitude < BoonConfig.Apart then
			return
		end
	end
	for _, player in ipairs(RunPhase.Playing()) do
		local root = rootOf(player)
		if root and (root.Position - position).Magnitude <= BoonConfig.Reach then
			local boon = choose()
			if boon then
				table.remove(due, 1)
				drop(boon, position)
			end
			return
		end
	end
end

local function step()
	if runState:GetAttribute("Phase") ~= "Wave" then
		if waveNow ~= 0 then
			reset()
		end
		return
	end
	local wave = runState:GetAttribute("Wave") or 1
	if wave ~= waveNow then
		plan(wave)
	end
	if RunService:IsStudio() and runState:GetAttribute("BoonAsk") then
		local boon = BoonConfig.Get(runState:GetAttribute("BoonAsk"))
		runState:SetAttribute("BoonAsk", nil)
		for _, player in ipairs(RunPhase.Playing()) do
			local root = rootOf(player)
			if boon and root then
				drop(boon, (root.CFrame * CFrame.new(0, -3, -16)).Position)
			end
		end
	end

	local now = os.clock()
	for i = #lying, 1, -1 do
		local one = lying[i]
		local taker: Player? = nil
		for _, player in ipairs(RunPhase.Playing()) do
			local root = rootOf(player)
			if root and (root.Position - Vector3.new(0, 2, 0) - one.Position).Magnitude <= BoonConfig.PickupRadius then
				taker = player
				break
			end
		end
		if taker or now >= one.GoesAt then
			table.remove(lying, i)
			one.Item:Destroy()
			if taker then
				use(one.Boon, taker, one.Position)
			end
		end
	end
	stepToll()
	stepStill(now)
end

local started = false

--[[ After WaveService, which makes RunState. ]]
function BoonService.Start()
	if started then
		return
	end
	started = true
	runState = ReplicatedStorage:WaitForChild("RunState")
	folder = Instance.new("Folder")
	folder.Name = "Boons"
	folder.Parent = runState

	EnemyService.EnemyKilled:Connect(function(_, _, position: Vector3)
		onKilled(position)
	end)
	task.spawn(function()
		while true do
			task.wait(0.1)
			step()
		end
	end)
	log:Info("started")
end

return BoonService
