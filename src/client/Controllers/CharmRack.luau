--!strict
--[[
	CharmRack — which gun each upgrade's charm hangs on.

	An upgrade that would evolve a gun hangs on that gun; the rest go to whichever
	has the fewest. Once hung, a charm stays put while others come and go. When
	every place is taken the newest upgrades are the ones that show. A relic always
	has the top of the first gun, and whatever was there moves.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local CharmConfig = require(Config.CharmConfig)
local EvolutionConfig = require(Config.EvolutionConfig)
local GunConfig = require(Config.GunConfig)
local UpgradeConfig = require(Config.UpgradeConfig)

local CharmRack = {}

-- Relic is true for one from RelicConfig, and its Id is that.
export type Charm = { Id: string, Stacks: number, Spot: number, Relic: boolean? }
type Place = { Slot: number, Spot: number }

-- One per player whose guns are being hung: ourselves, or a character.
type Memory = { Run: any, Order: { string }, Places: { [string]: Place } }
local memories: { [any]: Memory } = setmetatable({}, { __mode = "k" }) :: any

local order: { string } = {} -- oldest first
local places: { [string]: Place } = {}
local crowned: number? = nil -- the place on the first gun that a relic has

local function firstFree(slot: number, gunId: string): number?
	local taken: { [number]: boolean } = {}
	if slot == 1 and crowned then
		taken[crowned] = true
	end
	for _, place in pairs(places) do
		if place.Slot == slot then
			taken[place.Spot] = true
		end
	end
	for spot = 1, #(CharmConfig.Spots[GunConfig.BodyOf(gunId)] or {}) do
		if not taken[spot] then
			return spot
		end
	end
	return nil
end

local function findPlace(id: string, guns: { any }): Place?
	local count: { [number]: number } = {}
	for _, place in pairs(places) do
		count[place.Slot] = (count[place.Slot] or 0) + 1
	end
	local best: Place? = nil
	local bestScore = math.huge
	for slot, gun in ipairs(guns) do
		local spot = firstFree(slot, gun.Id)
		if spot then
			local evolution = EvolutionConfig.For(GunConfig.BodyOf(gun.Id))
			local score = (count[slot] or 0) - (if evolution and evolution.Needs == id then 100 else 0)
			if score < bestScore then
				best, bestScore = { Slot = slot, Spot = spot }, score
			end
		end
	end
	return best
end

--[[ What hangs on each gun, by slot. `who` is whose they are; leave it out for our own. ]]
function CharmRack.Arrange(loadout: any, who: any): { [number]: { Charm } }
	local memory = memories[who or CharmRack]
	if not memory or memory.Run ~= loadout.Run then
		memory = { Run = loadout.Run, Order = {}, Places = {} }
		memories[who or CharmRack] = memory
	end
	order, places = memory.Order, memory.Places
	local owned = loadout.Upgrades
	for index = #order, 1, -1 do
		if not owned[order[index]] then
			places[order[index]] = nil
			table.remove(order, index)
		end
	end
	for _, upgrade in ipairs(UpgradeConfig.List) do
		if (owned[upgrade.Id] or 0) > 0 and not table.find(order, upgrade.Id) then
			table.insert(order, upgrade.Id)
		end
	end
	local relic = (loadout.Relics or {})[1]
	local first = loadout.Guns[1]
	crowned = if relic and first then CharmConfig.TopOf(GunConfig.BodyOf(first.Id)) else nil
	for id, place in pairs(places) do
		local gun = loadout.Guns[place.Slot]
		if not gun or place.Slot == 1 and place.Spot == crowned or place.Spot > #(CharmConfig.Spots[GunConfig.BodyOf(gun.Id)] or {}) then
			places[id] = nil
		end
	end

	for index = #order, 1, -1 do
		local id = order[index]
		if places[id] then
			continue
		end
		local place = findPlace(id, loadout.Guns)
		if not place then
			-- Full. Take over from the oldest one showing, if it is older than this.
			for older = 1, index - 1 do
				local other = places[order[older]]
				if other then
					places[order[older]] = nil
					place = other
					break
				end
			end
		end
		if not place then
			break -- everything older is out of luck as well
		end
		places[id] = place
	end

	local racks: { [number]: { Charm } } = {}
	if crowned then
		racks[1] = { { Id = relic, Stacks = 1, Spot = crowned :: number, Relic = true } }
	end
	for _, id in ipairs(order) do
		local place = places[id]
		if place then
			racks[place.Slot] = racks[place.Slot] or {}
			table.insert(racks[place.Slot], { Id = id, Stacks = owned[id], Spot = place.Spot })
		end
	end
	return racks
end

return CharmRack
