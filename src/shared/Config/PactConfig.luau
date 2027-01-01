--!strict
--[[
	PactConfig — deals that change how a whole run is played.

	Each player is offered three when the waves in PactConfig.Waves begin, on the
	same cards as a level up, and keeps the one they take until the run ends.
	Apply changes the numbers, last of all. Rules change what cards do; both sides
	read them with PactConfig.Rule.
]]

export type Rules = {
	MaxGuns: number?, -- carry no more than this
	EvolveMark: number?, -- guns evolve at this Mark
	Element: string?, -- every gun has this, and no book has another
	NoMarks: boolean?, -- no more Mark cards
	DoubleGuns: boolean?, -- a gun card gives two
}

-- GunConfig asks EvolutionConfig, which asks this, so nothing here may ask GunConfig.

export type Pact = {
	Id: string,
	Name: string,
	Blurb: string, -- the good, then the price
	Color: Color3,
	Clash: string?, -- never held together with another that has the same
	Hides: string?, -- an upgrade that would be useless with it
	FirstOnly: boolean?, -- too late for it once a build is under way
	Apply: ((stats: any) -> ())?,
	Rules: Rules?,
}

local PactConfig = {}

PactConfig.Waves = { 2, 7 }
PactConfig.PerOffer = 3

local list: { Pact } = {
	{
		Id = "OneTrueGun", Name = "One True Gun", Color = Color3.fromRGB(255, 214, 120), Clash = "Guns", FirstOnly = true,
		Blurb = "Your best gun hits 3 times as hard and evolves a Mark sooner. You can only carry that one.",
		Rules = { MaxGuns = 1, EvolveMark = 2 },
		Apply = function(s) s.GunDamage *= 3 end,
	},
	{
		Id = "Hoarder", Name = "Hoarder", Color = Color3.fromRGB(150, 235, 150), Clash = "Guns", FirstOnly = true,
		Blurb = "Every gun card gives you two. No more Marks, so new guns never evolve.",
		Rules = { DoubleGuns = true, NoMarks = true },
	},
	{
		Id = "GlassCannon", Name = "Glass Cannon", Color = Color3.fromRGB(255, 110, 110),
		Blurb = "Double damage from everything. Half your health.",
		Apply = function(s) s.Damage *= 2; s.MaxHealth *= 0.5 end,
	},
	{
		Id = "BloodPrice", Name = "Blood Price", Color = Color3.fromRGB(200, 50, 70), Hides = "HealOnKill", Clash = "Blood",
		Blurb = "Critical hits explode, and +10% critical chance. A fifth less health, and kills never heal you.",
		Apply = function(s) s.CritBlast = true; s.CritChance += 10; s.HealOnKill = 0; s.MaxHealth *= 0.8 end,
	},
	{
		Id = "Featherweight", Name = "Featherweight", Color = Color3.fromRGB(96, 190, 255), Clash = "Magazines",
		Blurb = "40% faster, with two more jumps in the air. Magazines are half the size.",
		Apply = function(s) s.MoveSpeed += 0.4; s.AirJumps += 2; s.Magazine *= 0.5 end,
	},
	{
		Id = "Pyromaniac", Name = "Pyromaniac", Color = Color3.fromRGB(255, 122, 40), Clash = "Element",
		Blurb = "Every gun sets enemies alight, and burning hurts 50% more. No other element.",
		Rules = { Element = "Fire" },
		Apply = function(s) s.BurnDamage += 0.5 end,
	},
	{
		Id = "Frostbound", Name = "Frostbound", Color = Color3.fromRGB(130, 215, 255), Clash = "Element",
		Blurb = "Every gun freezes, and frozen enemies take 30% more damage. No other element.",
		Rules = { Element = "Frost" },
		Apply = function(s) s.Shatter += 0.3 end,
	},
	{
		Id = "Stormbound", Name = "Stormbound", Color = Color3.fromRGB(255, 232, 90), Clash = "Element",
		Blurb = "Every gun can shock, 20% more often. No other element.",
		Rules = { Element = "Shock" },
		Apply = function(s) s.ShockChance += 20 end,
	},
}
PactConfig.List = list

local byId: { [string]: Pact } = {}
for _, pact in ipairs(list) do
	byId[pact.Id] = pact
end

function PactConfig.Get(id: any): Pact?
	return if type(id) == "string" then byId[id] else nil
end

--[[ What the pacts in a loadout say about one thing, or nil. ]]
function PactConfig.Rule(loadout: any, name: string): any
	for _, id in ipairs(loadout.Pacts or {}) do
		local rules: any = byId[id] and byId[id].Rules
		if rules and rules[name] ~= nil then
			return rules[name]
		end
	end
	return nil
end

function PactConfig.Hidden(loadout: any, upgradeId: string): boolean
	for _, id in ipairs(loadout.Pacts or {}) do
		if byId[id] and byId[id].Hides == upgradeId then
			return true
		end
	end
	return false
end

function PactConfig.Apply(stats: any, loadout: any)
	for _, id in ipairs(loadout.Pacts or {}) do
		local pact = byId[id]
		if pact and pact.Apply then
			pact.Apply(stats)
		end
	end
	stats.MaxHealth = math.floor(stats.MaxHealth + 0.5)
end

--[[ How many a player should have been offered by the time a wave has begun. ]]
function PactConfig.DueBy(wave: number): number
	local due = 0
	for _, at in ipairs(PactConfig.Waves) do
		due += if wave >= at then 1 else 0
	end
	return due
end

--[[ Up to three to choose from, no two of them the same sort. `books` is the
     elements of the spell books already carried: no pact goes against one. `barred` are
     the Clash names that make no sense for a class. ]]
function PactConfig.Offer(held: { string }, books: { string }, random: Random, barred: { string }?): { Pact }
	local pool, clashes = {}, {}
	for _, id in ipairs(held) do
		local pact = byId[id]
		if pact and pact.Clash then
			clashes[pact.Clash] = true
		end
	end
	for _, pact in ipairs(list) do
		local element = pact.Rules and pact.Rules.Element
		if not table.find(held, pact.Id) and not (pact.FirstOnly and #held > 0)
			and not (barred and pact.Clash and table.find(barred, pact.Clash))
		then
			local against = false
			for _, book in ipairs(books) do
				against = against or element ~= nil and book ~= element
			end
			if not against then
				table.insert(pool, pact)
			end
		end
	end
	local offer = {}
	while #offer < PactConfig.PerOffer and #pool > 0 do
		local pact = table.remove(pool, random:NextInteger(1, #pool)) :: Pact
		if not pact.Clash or not clashes[pact.Clash] then
			if pact.Clash then
				clashes[pact.Clash] = true
			end
			table.insert(offer, pact)
		end
	end
	return offer
end

return PactConfig
