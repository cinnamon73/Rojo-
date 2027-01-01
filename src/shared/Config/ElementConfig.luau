--!strict
--[[
	ElementConfig — fire, frost and shock.

	A gun card can come with an element, and most spell books have one built in.
	What an element does is here; the upgrades that make it better are in
	UpgradeConfig, and only turn up once you carry that element. ElementService
	applies fire and frost, CombatService applies shock.
]]

export type Element = { Id: string, Name: string, Prefix: string, Color: Color3, Blurb: string }

local ElementConfig = {}

-- Fire: this share of every hit is dealt again, over a couple of seconds.
ElementConfig.BurnShare = 0.4
ElementConfig.BurnTick = 0.4 -- seconds between burns
ElementConfig.BurnPerTick = 0.3 -- share of what is left that each one deals
-- Wildfire: how far it spreads, and the share of the victim's health it carries.
ElementConfig.WildfireRadius = 11
ElementConfig.WildfireShare = 0.12

-- Frost: how long one hit slows for. How much is UpgradeConfig's Slow.
ElementConfig.FrostSeconds = 2.5

-- Shock: how far it jumps and the share of the hit each jump deals.
ElementConfig.ShockRadius = 18
ElementConfig.ShockShare = 0.5

-- Burning ground: how long it lasts, seconds between bites, and how many
-- patches one player can have.
ElementConfig.ScorchSeconds = 4
ElementConfig.ScorchTick = 0.5
ElementConfig.ScorchMax = 6

--[[
	Team combos: one player's element, another player's hit.

	SHATTER   kill something a friend froze, and the ice bursts
	DETONATE  a critical hit on something a friend set alight, and the rest of
	          the fire goes off at once
	CONDUCT   shock something a friend froze, and it jumps further at full strength
]]
ElementConfig.ShatterRadius = 12
ElementConfig.ShatterShare = 0.3 -- of the health the frozen one had
ElementConfig.DetonateRadius = 10
ElementConfig.DetonateScale = 2.5 -- times the fire that was left
ElementConfig.ConductJumps = 3

-- Bits, as sent to clients.
ElementConfig.Burning = 1
ElementConfig.Frozen = 2
ElementConfig.Solid = 4 -- cannot move at all

local elements: { [string]: Element } = {
	Fire = {
		Id = "Fire", Name = "FIRE", Prefix = "Burning", Color = Color3.fromRGB(255, 122, 40),
		Blurb = "Sets enemies alight.",
	},
	Frost = {
		Id = "Frost", Name = "FROST", Prefix = "Frozen", Color = Color3.fromRGB(130, 215, 255),
		Blurb = "Slows enemies down.",
	},
	Shock = {
		Id = "Shock", Name = "SHOCK", Prefix = "Charged", Color = Color3.fromRGB(255, 232, 90),
		Blurb = "Can jump to enemies nearby.",
	},
}

ElementConfig.Order = { "Fire", "Frost", "Shock" }

-- What the Warlock calls a book with none of them. No gun rolls it, so it is not in Order.
ElementConfig.Arcane = {
	Id = "Arcane", Name = "ARCANE", Prefix = "Arcane", Color = Color3.fromRGB(205, 120, 255), Blurb = "Finds its own way.",
} :: Element

-- How long being shocked or struck by a dart counts for, towards Prism and Hex.
ElementConfig.TraceSeconds = 3

function ElementConfig.Get(id: any): Element?
	return if type(id) == "string" then elements[id] else nil
end

return ElementConfig
