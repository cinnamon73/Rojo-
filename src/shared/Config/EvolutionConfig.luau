--!strict
--[[
	EvolutionConfig — what a gun turns into when you build for it.

	A gun at EvolutionConfig.Mark, plus the one upgrade or power it Needs, puts
	an evolution card in the next offer. Taking it swaps the gun for its evolved
	form in the same slot; Mark and element stay.

	GunConfig turns each entry into a gun of its own, by copying the gun it comes
	From and applying Changes. It keeps the old body and moves, recoloured by
	Skin, so nothing new has to be uploaded.
]]

local PowerConfig = require(script.Parent.PowerConfig)
local UpgradeConfig = require(script.Parent.UpgradeConfig)

export type Evolution = {
	Id: string,
	From: string,
	Needs: string, -- an upgrade's id or a power's
	Name: string,
	Blurb: string,
	Color: Color3,
	Skin: { [string]: Color3 }, -- GunMeshes material to colour
	Changes: { [string]: any }, -- fields of GunConfig.Gun
}

local PactConfig = require(script.Parent.PactConfig)

local EvolutionConfig = {}

EvolutionConfig.Mark = 3
-- The card for a missing half turns up this much more, once the gun is on its way.
EvolutionConfig.PartnerWeight = 2.5
EvolutionConfig.PartnerFromMark = 2

local rgb = Color3.fromRGB
local GOLD = rgb(255, 196, 74)
local BLACK = rgb(44, 42, 52)

local list: { Evolution } = {
	{
		Id = "PistolEvolved", From = "Pistol", Needs = "FireRate",
		Name = "Twin Fangs", Blurb = "Two shots at once, and faster.",
		Color = rgb(255, 226, 130), Skin = { Steel = GOLD, Iron = BLACK, Wood = rgb(120, 30, 36) },
		Changes = { Pellets = 2, FireRate = 9, Magazine = 30, Spread = 0.9, Bloom = 0.15, Pierce = 1, Sound = { 2.9, 0.22 } },
	},
	{
		Id = "SMGEvolved", From = "SMG", Needs = "Magazine",
		Name = "Endless Hornet", Blurb = "A minigun that never reloads.",
		Color = rgb(90, 255, 214), Skin = { Steel = BLACK, Iron = rgb(26, 118, 112), Brass = rgb(90, 255, 214) },
		Changes = { Endless = true, FireRate = 24, Damage = 13, Magazine = 60, Spread = 1.8, Bloom = 0.05, Range = 200, Sound = { 3.8, 0.13 } },
	},
	{
		Id = "ShotgunEvolved", From = "Shotgun", Needs = "Explode",
		Name = "Gatecrasher", Blurb = "Everything it hits explodes.",
		Color = rgb(255, 92, 48), Skin = { Steel = rgb(150, 40, 30), Iron = BLACK, Wood = BLACK, Brass = GOLD },
		Changes = { Volatile = true, FireRate = 1.8, Magazine = 8, Range = 95, Pierce = 2, Sound = { 1.2, 0.5 } },
	},
	{
		Id = "RifleEvolved", From = "Rifle", Needs = "Pierce",
		Name = "Kingsguard", Blurb = "Its bullets go through everything.",
		Color = rgb(130, 255, 150), Skin = { Steel = rgb(240, 240, 232), Iron = rgb(46, 92, 60), Wood = rgb(46, 92, 60), Brass = GOLD },
		Changes = { Pierce = 20, Damage = 32, FireRate = 10, Magazine = 40, Range = 340, Sound = { 1.9, 0.24 } },
	},
	{
		Id = "RevolverEvolved", From = "Revolver", Needs = "CritChance",
		Name = "Stormhanger", Blurb = "Every critical hit calls chain lightning.",
		Color = rgb(150, 210, 255), Skin = { Steel = rgb(66, 84, 150), Iron = BLACK, Brass = rgb(150, 210, 255), Wood = rgb(40, 46, 84) },
		Changes = { CritShock = true, Damage = 65, FireRate = 3.4, Magazine = 9, Pierce = 3, CritBonus = 20 },
	},
	{
		Id = "MarksmanEvolved", From = "Marksman", Needs = "CritDamage",
		Name = "Headsman", Blurb = "Finishes anything left under a third of its health.",
		Color = rgb(255, 70, 96), Skin = { Steel = BLACK, Iron = rgb(110, 22, 36), Wood = rgb(110, 22, 36), Brass = rgb(255, 70, 96) },
		Changes = { Execute = 1 / 3, Damage = 205, FireRate = 1.7, Magazine = 8, Pierce = 8, Sound = { 1.05, 0.5 } },
	},
	{
		Id = "LauncherEvolved", From = "Launcher", Needs = "Grenade",
		Name = "Worldbreaker", Blurb = "Each blast sets off four more around it.",
		Color = rgb(255, 150, 40), Skin = { Steel = rgb(196, 90, 30), Iron = BLACK, Wood = BLACK, Brass = GOLD },
		Changes = { Chain = { Count = 4, Radius = 30, Share = 0.5 }, Damage = 150, Magazine = 6, Sound = { 0.75, 0.6 } },
	},
	{
		Id = "EmbersEvolved", From = "Embers", Needs = "Wildfire",
		Name = "Dragon's Breath", Blurb = "Leaves the ground burning behind it.",
		Color = rgb(255, 72, 24), Skin = { Char = rgb(120, 20, 16), Brass = GOLD, Iron = BLACK, Paper = rgb(255, 160, 90) },
		Changes = { Scorch = 7, Damage = 7, Magazine = 55, Range = 60, Spread = 9, Sound = { 0.55, 0.2 } },
	},
	{
		Id = "WinterEvolved", From = "Winter", Needs = "DeepCold",
		Name = "Absolute Zero", Blurb = "Stops everything but bosses in its tracks.",
		Color = rgb(210, 246, 255), Skin = { Rime = rgb(240, 248, 255), Brass = rgb(150, 225, 255), Iron = rgb(24, 52, 104), Steel = rgb(52, 116, 190), Leather = rgb(24, 40, 78) },
		Changes = { Chill = 0.96, Pellets = 7, Damage = 21, Magazine = 20, Spread = 6, Pierce = 4 },
	},
	{
		Id = "StormsEvolved", From = "Storms", Needs = "Conductor",
		Name = "Eye of the Storm", Blurb = "Three more bolts fall around the first.",
		Color = rgb(255, 250, 190), Skin = { Navy = BLACK, Brass = rgb(214, 200, 255), Iron = rgb(84, 58, 170), Steel = rgb(84, 58, 170), Leather = rgb(40, 30, 72) },
		Changes = { Chain = { Count = 3, Radius = 34, Share = 0.7 }, Damage = 54, FireRate = 2.4, Magazine = 14 },
	},
	{
		Id = "SeekersEvolved", From = "Seekers", Needs = "Recharge",
		Name = "Thousand Eyes", Blurb = "Four darts a shot, each after its own enemy.",
		Color = rgb(255, 110, 230), Skin = { Violet = rgb(66, 20, 84), Brass = rgb(255, 150, 236), Iron = BLACK },
		Changes = { Pellets = 4, Fan = true, Damage = 17, Seek = 22, Magazine = 30, Range = 180 },
	},
}

local byGun: { [string]: Evolution } = {}
for _, evolution in ipairs(list) do
	byGun[evolution.From] = evolution
end

EvolutionConfig.List = list

--[[ What this gun can become, or nil if it already has. ]]
function EvolutionConfig.For(gunId: any): Evolution?
	return if type(gunId) == "string" then byGun[gunId] else nil
end

--[[ The name on the card of what it needs. ]]
function EvolutionConfig.NeedName(evolution: Evolution): string
	local need: any = UpgradeConfig.Get(evolution.Needs) or PowerConfig.Get(evolution.Needs)
	return need.Name
end

--[[ `loadout` is anything with Guns, Powers and Upgrades, on either side. ]]
function EvolutionConfig.HasNeed(evolution: Evolution, loadout: any): boolean
	if (loadout.Upgrades[evolution.Needs] or 0) > 0 then
		return true
	end
	for _, power in ipairs(loadout.Powers) do
		if power.Id == evolution.Needs then
			return true
		end
	end
	return false
end

--[[ The Mark at which this player's guns evolve. ]]
function EvolutionConfig.MarkFor(loadout: any): number
	return PactConfig.Rule(loadout, "EvolveMark") or EvolutionConfig.Mark
end

--[[ Will this gun ever get there? Not without Marks, unless it already has them. ]]
function EvolutionConfig.CanReach(mark: number, loadout: any): boolean
	return mark >= EvolutionConfig.MarkFor(loadout) or not PactConfig.Rule(loadout, "NoMarks")
end

function EvolutionConfig.IsReady(gun: any, loadout: any): boolean
	local evolution = byGun[gun.Id]
	return evolution ~= nil and gun.Mark >= EvolutionConfig.MarkFor(loadout) and EvolutionConfig.HasNeed(evolution, loadout)
end

--[[ The highest-Mark gun carried that is still waiting for this upgrade or power. ]]
function EvolutionConfig.WaitingFor(needId: string, loadout: any): any
	local best: any = nil
	for _, gun in ipairs(loadout.Guns) do
		local evolution = byGun[gun.Id]
		if evolution and evolution.Needs == needId and not EvolutionConfig.HasNeed(evolution, loadout)
			and (not best or gun.Mark > best.Mark)
		then
			best = gun
		end
	end
	return best
end

return EvolutionConfig
