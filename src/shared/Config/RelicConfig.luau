--!strict
--[[
	RelicConfig — what the bosses in the forest guard. See LairConfig.

	A relic lasts the run, and taking one gives it to the whole team, whoever is
	there. Stronger and stranger than an upgrade, and there is only one of each.
]]

export type Relic = {
	Id: string,
	Name: string,
	Short: string, -- what it does, for the corner of the screen
	Mesh: string, -- made by tools/blender_charms.py
	Color: Color3,
}

local RelicConfig = {}

-- Enemies that fall within CrownRadius of anyone on the team leave this much more.
RelicConfig.CrownRadius = 35
RelicConfig.CrownCrystals = 2

local relics: { [string]: Relic } = {
	Crown = {
		Id = "Crown", Name = "King's Crown", Short = "Double crystals from enemies that fall near you",
		Mesh = "RelicCrown", Color = Color3.fromRGB(255, 196, 74),
	},
}
RelicConfig.All = relics

function RelicConfig.Get(id: string?): Relic?
	return if id then relics[id] else nil
end

return RelicConfig
