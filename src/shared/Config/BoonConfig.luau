--!strict
--[[
	BoonConfig — the boons enemies drop: short, strong help for the whole team.

	BoonService decides when one falls and what it does; BoonController draws it. One that
	lasts is an attribute on RunState, "Boon_<Id>", holding when it ends in server time, so
	both sides ask BoonConfig.On.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

export type Boon = {
	Id: string, -- and its model in PetModels
	Name: string,
	Blurb: string,
	Color: Color3,
	Weight: number, -- how likely, next to the others
	From: number, -- the first wave it can fall on
	Seconds: number?, -- how long it lasts, if it does
}

local BoonConfig = {}

BoonConfig.List = {
	{
		Id = "Wyrmblood", Name = "Wyrmblood", Blurb = "Double damage", Color = Color3.fromRGB(235, 62, 44),
		Weight = 3, From = 2, Seconds = 20,
	},
	{
		Id = "ReapersDue", Name = "Reaper's Due", Blurb = "One hit kills. Bosses and elites take triple", Color = Color3.fromRGB(72, 226, 150),
		Weight = 2, From = 3, Seconds = 15,
	},
	{
		Id = "EndlessPowder", Name = "Endless Powder", Blurb = "Full guns, and no reloading", Color = Color3.fromRGB(250, 160, 60),
		Weight = 2.5, From = 2, Seconds = 10,
	},
	{
		Id = "Stillglass", Name = "Stillglass", Blurb = "The horde is frozen", Color = Color3.fromRGB(110, 196, 255),
		Weight = 2, From = 3, Seconds = 6,
	},
	{
		Id = "Stoneheart", Name = "Stoneheart", Blurb = "The castle is mended", Color = Color3.fromRGB(246, 214, 132),
		Weight = 2, From = 2,
	},
	{
		Id = "Doombell", Name = "The Doombell", Blurb = "It tolls for all of them", Color = Color3.fromRGB(255, 122, 36),
		Weight = 1, From = 4,
	},
} :: { Boon }

-- How many fall in a wave, and the chance of one more.
BoonConfig.PerWave = 1
BoonConfig.ExtraChance = 0.3
-- One more again while the castle has less than this share left.
BoonConfig.CastleLow = 0.4
-- It falls once this share of a wave is dead, picked at random between the two.
BoonConfig.Earliest, BoonConfig.Latest = 0.2, 0.75
BoonConfig.Reach = 85 -- only from something that died this near to a player
BoonConfig.MostDown = 3 -- lying about at once
BoonConfig.Apart = 12 -- and never closer together than this
BoonConfig.LieSeconds = 25
BoonConfig.WarnSeconds = 6 -- the last of those, when it flickers
BoonConfig.PickupRadius = 7

BoonConfig.Might = 2 -- Wyrmblood
BoonConfig.ReaperBoss = 3 -- Reaper's Due, on what it cannot kill outright
BoonConfig.MendShare = 0.15 -- Stoneheart
BoonConfig.MendBelow = 0.9 -- it does not fall for a castle in better shape than this
-- The Doombell takes this share of the full health of what it cannot kill outright.
BoonConfig.BellBoss, BoonConfig.BellTough = 0.12, 0.5
BoonConfig.BellSpeed = 150 -- studs a second its toll travels
-- The server goes on allowing free shots this long after, for ones already on their way.
BoonConfig.Slack = 0.35

local byId: { [string]: Boon } = {}
for _, boon in ipairs(BoonConfig.List) do
	byId[boon.Id] = boon
end

function BoonConfig.Get(id: any): Boon?
	return if type(id) == "string" then byId[id] else nil
end

local runState: Instance? = nil

--[[ How many more seconds the team has it for, 0 if they do not. ]]
function BoonConfig.Left(id: string): number
	if not runState or not runState.Parent then
		runState = ReplicatedStorage:FindFirstChild("RunState")
	end
	local ends = runState and runState:GetAttribute("Boon_" .. id) :: number?
	return if ends then math.max(ends - Workspace:GetServerTimeNow(), 0) else 0
end

--[[ `slack` keeps it going that much longer. ]]
function BoonConfig.On(id: string, slack: number?): boolean
	if not runState or not runState.Parent then
		runState = ReplicatedStorage:FindFirstChild("RunState")
	end
	local ends = runState and runState:GetAttribute("Boon_" .. id) :: number?
	return ends ~= nil and Workspace:GetServerTimeNow() < ends + (slack or 0)
end

return BoonConfig
