--!strict
--[[
	EventConfig — trouble in the town that you can go and stop, or not.

	A band of goblins leaves the road for something else: the crazy farmer's crops, or
	a family shut in their house. EventService runs them, EventController draws them.
]]

export type Event = {
	Id: string,
	Name: string,
	Opens: string, -- said across the screen
	Won: string,
	Lost: string,
	Prize: string, -- what you get, said under it
	Task: string, -- on the sign and the panel
	Health: string, -- what the bar measures
	Color: Color3,
	Heal: number, -- share of everyone's health given back
	Repair: number, -- share of the castle's
}

local EventConfig = {}

EventConfig.FirstWave = 3
EventConfig.Gap = NumberRange.new(2, 3) -- waves from one to the next
EventConfig.Delay = 7 -- seconds into the wave, so the banners do not collide
EventConfig.Limit = 130 -- never longer than this
EventConfig.AfterSeconds = 14 -- how long everyone celebrates, or does not

-- How many come: this, a bit more each wave, and more again for each extra player.
EventConfig.Raiders = 6
EventConfig.RaidersPerWave = 0.7
EventConfig.RaidersPerPlayer = 1
EventConfig.MaxRaiders = 22 -- and half as many again for every extra player
EventConfig.ArriveSeconds = 22 -- they do not all come at once
EventConfig.WarriorShare = 0.2 -- from this wave on
EventConfig.WarriorsFrom = 5
-- The rest ignore you and keep at it, so standing there being shot is no defence.
EventConfig.FightBack = 0.5
EventConfig.Aggro = 30
-- What is being raided lasts this many blows for each raider sent.
EventConfig.BlowsPerRaider = 24

-- The horde falters while people are away helping, as it does for a lair.
EventConfig.Relief = 0.6
EventConfig.ReliefAfter = 8
EventConfig.Near = 90

-- The middle of the cabbage patch, by the west wall.
EventConfig.Patch = Vector3.new(-141, 0, 168)
EventConfig.PatchRadius = 24
-- Houses with room in front of the door, all a short run from the streets the horde uses.
EventConfig.Homes = { "Home_4_a", "Cottage_5_b", "Cottage_8_e", "Home_18_a", "Cottage_23_f", "Home_9_f", "Home_19_b" }

EventConfig.List = {
	{
		Id = "Farm", Name = "Mad Barnaby's Farm",
		Opens = "THEY'RE AFTER BARNABY'S CABBAGES!", Won = "THE CABBAGES ARE SAVED", Lost = "THE CABBAGES ARE GONE",
		Prize = "A card each, and Barnaby's soup heals everyone",
		Task = "Save the crops", Health = "CROPS",
		Color = Color3.fromRGB(150, 230, 90), Heal = 1, Repair = 0,
	},
	{
		Id = "House", Name = "A Family Is Trapped",
		Opens = "A FAMILY IS TRAPPED!", Won = "THE FAMILY IS SAFE", Lost = "THE DOOR IS DOWN",
		Prize = "A card each, and they help mend the castle",
		Task = "Keep them off the door", Health = "DOOR",
		Color = Color3.fromRGB(255, 196, 80), Heal = 0, Repair = 0.15,
	},
} :: { Event }

function EventConfig.Get(id: any): Event?
	for _, event in ipairs(EventConfig.List) do
		if event.Id == id then
			return event
		end
	end
	return nil
end

function EventConfig.Count(wave: number, players: number): number
	local base = EventConfig.Raiders + EventConfig.RaidersPerWave * (wave - EventConfig.FirstWave)
	local crowd = 1 + math.max(players - 1, 0) * EventConfig.RaidersPerPlayer
	return math.clamp(math.floor(base * crowd + 0.5), 4, math.floor(EventConfig.MaxRaiders * (1 + math.max(players - 1, 0) * 0.5)))
end

return EventConfig
