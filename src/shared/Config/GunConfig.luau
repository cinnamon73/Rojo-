--!strict
--[[
	GunConfig — every gun and spell book, as data.

	You carry up to MaxGuns at once and they all fire together where you aim.
	The same gun can be taken more than once: each copy has its own Mark,
	element, ammo and reload. ClassConfig says which one a run starts with.

	A spell book is a gun in every way that matters: it takes a slot, has pages
	for ammo and turns back to the start instead of reloading. That way every
	upgrade works on both.

	Adding a gun: an entry here, a model in tools/blender_guns.py, and its
	movements in Modules/GunMoves.
]]

export type Gun = {
	Id: string,
	Name: string,
	Blurb: string,
	Damage: number, -- per pellet
	FireRate: number, -- shots per second
	Magazine: number,
	ReloadTime: number,
	Range: number,
	Pellets: number,
	Spread: number, -- degrees from the crosshair, standing still
	Bloom: number, -- degrees added per shot, decays quickly
	Pierce: number, -- extra enemies one bullet passes through
	Kick: number, -- camera recoil, degrees per shot
	BlastRadius: number, -- 0 for ordinary bullets
	TwoHanded: boolean,
	Color: Color3,
	Size: number, -- how large other players see it
	Sound: { number }, -- playback speed and volume of its shot
	FromWave: number, -- earliest wave its card can appear in
	Pistol: boolean?, -- counts for the Sheriff
	Book: boolean?, -- a spell book, which is a gun in every way but its card
	Element: string?, -- always has this element; ordinary guns roll for one
	Look: string?, -- "Flame", "Bolt" or "Seeker" instead of a streak; see VFX.Shot
	Seek: number?, -- finds an enemy within this many degrees of the crosshair
	Melee: Melee?, -- swung, not fired: see MeleeController

	-- Evolved guns only; see EvolutionConfig.
	Base: string?, -- the gun it was, whose body and moves it still uses
	Skin: { [string]: Color3 }?, -- colours over that body
	Endless: boolean?, -- never reloads
	Fan: boolean?, -- each pellet seeks its own enemy
	Volatile: boolean?, -- everything it hits explodes
	CritShock: boolean?, -- critical hits jump, as shock does
	CritBonus: number?, -- added to the chance of one, in percent
	Execute: number?, -- kills what it leaves under this share of its health
	Chill: number?, -- slows by this much instead
	Scorch: number?, -- leaves burning ground this wide
	Chain: { Count: number, Radius: number, Share: number }?, -- more blasts around the first
}

-- Its swings go in turn: a wide cleave, then an overhead slam. Range is how far both carry.
export type Melee = {
	Arc: number, -- how wide the cleave is, in degrees
	Lunge: number, -- a swing leaps at an enemy this near to where you aim
	Slam: number, SlamRadius: number, -- the slam's damage next to the cleave's, and how wide it lands
	Strike: number, -- seconds from the click to the blow
}

local ElementConfig = require(script.Parent.ElementConfig)
local EvolutionConfig = require(script.Parent.EvolutionConfig)

local GunConfig = {}

GunConfig.MaxGuns = 8

-- Each Mark above the first adds this much damage.
GunConfig.DamagePerMark = 0.35
GunConfig.MaxMark = 6
-- Chance that a gun on a card has an element, from this wave on.
GunConfig.ElementChance = 0.5
GunConfig.ElementFromWave = 2

local guns: { [string]: Gun } = {
	Pistol = {
		Id = "Pistol", Pistol = true, Name = "Sidearm", Blurb = "Accurate and quick to reload.",
		Damage = 16, FireRate = 6.5, Magazine = 12, ReloadTime = 0.9, Range = 240,
		Pellets = 1, Spread = 0.4, Bloom = 0.35, Pierce = 0, Kick = 0.5, BlastRadius = 0,
		TwoHanded = false, Color = Color3.fromRGB(255, 214, 120), Size = 0.8, Sound = { 2.6, 0.22 }, FromWave = 0,
	},
	SMG = {
		Id = "SMG", Name = "Hornet SMG", Blurb = "Sprays while you fly.",
		Damage = 12, FireRate = 15, Magazine = 36, ReloadTime = 1.2, Range = 170,
		Pellets = 1, Spread = 1.4, Bloom = 0.22, Pierce = 0, Kick = 0.28, BlastRadius = 0,
		TwoHanded = true, Color = Color3.fromRGB(120, 220, 255), Size = 0.7, Sound = { 3.3, 0.13 }, FromWave = 1,
	},
	Shotgun = {
		Id = "Shotgun", Name = "Gatebreaker", Blurb = "Nine pellets that tear through a crowd.",
		Damage = 15, FireRate = 1.5, Magazine = 6, ReloadTime = 1.6, Range = 80,
		Pellets = 9, Spread = 4.2, Bloom = 0, Pierce = 1, Kick = 2.6, BlastRadius = 0,
		TwoHanded = true, Color = Color3.fromRGB(255, 150, 90), Size = 0.68, Sound = { 1.5, 0.42 }, FromWave = 1,
	},
	Rifle = {
		Id = "Rifle", Name = "Warden Rifle", Blurb = "Good at everything.",
		Damage = 25, FireRate = 9, Magazine = 30, ReloadTime = 1.6, Range = 280,
		Pellets = 1, Spread = 0.7, Bloom = 0.26, Pierce = 1, Kick = 0.42, BlastRadius = 0,
		TwoHanded = true, Color = Color3.fromRGB(150, 235, 150), Size = 0.64, Sound = { 2.2, 0.2 }, FromWave = 2,
	},
	Revolver = {
		Id = "Revolver", Pistol = true, Name = "Hangman", Blurb = "Six heavy rounds that punch through two enemies.",
		Damage = 54, FireRate = 2.8, Magazine = 6, ReloadTime = 1.4, Range = 280,
		Pellets = 1, Spread = 0.3, Bloom = 1.0, Pierce = 2, Kick = 2.2, BlastRadius = 0,
		TwoHanded = false, Color = Color3.fromRGB(255, 110, 110), Size = 0.8, Sound = { 1.8, 0.4 }, FromWave = 2,
	},
	Marksman = {
		Id = "Marksman", Name = "Longbow .50", Blurb = "One shot down the whole road.",
		Damage = 170, FireRate = 1.2, Magazine = 5, ReloadTime = 2.0, Range = 500,
		Pellets = 1, Spread = 0.05, Bloom = 0, Pierce = 4, Kick = 3.2, BlastRadius = 0,
		TwoHanded = true, Color = Color3.fromRGB(200, 160, 255), Size = 0.64, Sound = { 1.25, 0.45 }, FromWave = 4,
	},
	Launcher = {
		Id = "Launcher", Name = "Siege Cannon", Blurb = "Explodes on impact.",
		Damage = 130, FireRate = 1.1, Magazine = 4, ReloadTime = 2.2, Range = 220,
		Pellets = 1, Spread = 0.6, Bloom = 0, Pierce = 0, Kick = 3.4, BlastRadius = 14,
		TwoHanded = true, Color = Color3.fromRGB(255, 190, 70), Size = 0.7, Sound = { 0.9, 0.5 }, FromWave = 5,
	},

	-- Spell books.
	Embers = {
		Id = "Embers", Name = "Tome of Embers", Blurb = "Breathes fire over everything close.",
		Damage = 6, FireRate = 8, Magazine = 40, ReloadTime = 1.6, Range = 46,
		Pellets = 4, Spread = 8, Bloom = 0, Pierce = 3, Kick = 0.08, BlastRadius = 0,
		TwoHanded = false, Color = Color3.fromRGB(255, 120, 40), Size = 0.8, Sound = { 0.7, 0.16 }, FromWave = 2,
		Book = true, Element = "Fire", Look = "Flame",
	},
	Winter = {
		Id = "Winter", Name = "Tome of Winter", Blurb = "Throws a fan of ice that goes through a crowd.",
		Damage = 17, FireRate = 2.4, Magazine = 14, ReloadTime = 1.5, Range = 120,
		Pellets = 5, Spread = 4, Bloom = 0, Pierce = 2, Kick = 0.3, BlastRadius = 0,
		TwoHanded = false, Color = Color3.fromRGB(150, 225, 255), Size = 0.8, Sound = { 4.2, 0.2 }, FromWave = 2,
		Book = true, Element = "Frost",
	},
	Storms = {
		Id = "Storms", Name = "Tome of Storms", Blurb = "Calls lightning down where you look.",
		Damage = 46, FireRate = 2, Magazine = 9, ReloadTime = 1.8, Range = 200,
		Pellets = 1, Spread = 0, Bloom = 0, Pierce = 0, Kick = 0.3, BlastRadius = 8,
		TwoHanded = false, Color = Color3.fromRGB(255, 236, 110), Size = 0.8, Sound = { 3.4, 0.26 }, FromWave = 3,
		Book = true, Element = "Shock", Look = "Bolt",
	},
	Seekers = {
		Id = "Seekers", Name = "Tome of Seekers", Blurb = "Its darts find an enemy near your crosshair.",
		Damage = 23, FireRate = 5, Magazine = 22, ReloadTime = 1.4, Range = 150,
		Pellets = 1, Spread = 0, Bloom = 0, Pierce = 0, Kick = 0.12, BlastRadius = 0,
		TwoHanded = false, Color = Color3.fromRGB(205, 120, 255), Size = 0.8, Sound = { 4.6, 0.12 }, FromWave = 2,
		Book = true, Look = "Seeker", Seek = 14,
	},

	-- Only the Zealot's, and never on a card.
	SunAxe = {
		Id = "SunAxe", Name = "Sun Axe", Blurb = "A wide cleave, then a slam.",
		Damage = 145, FireRate = 2, Magazine = 1, ReloadTime = 1, Range = 15,
		Pellets = 1, Spread = 0, Bloom = 0, Pierce = 0, Kick = 0, BlastRadius = 0,
		TwoHanded = true, Color = Color3.fromRGB(255, 118, 24), Size = 1, Sound = { 0.7, 0.35 }, FromWave = 0,
		Endless = true, Melee = { Arc = 150, Lunge = 36, Slam = 1.5, SlamRadius = 11, Strike = 0.15 },
	},
}

for _, evolution in ipairs(EvolutionConfig.List) do
	local gun: any = table.clone(guns[evolution.From])
	for key, value in pairs(evolution.Changes) do
		gun[key] = value
	end
	gun.Id, gun.Base = evolution.Id, evolution.From
	gun.Name, gun.Blurb = evolution.Name, evolution.Blurb
	gun.Color, gun.Skin = evolution.Color, evolution.Skin
	guns[evolution.Id] = gun
end

GunConfig.Guns = guns
-- The ones that turn up on cards by themselves.
GunConfig.Order = {
	"Pistol", "SMG", "Shotgun", "Rifle", "Revolver", "Marksman", "Launcher",
	"Embers", "Winter", "Storms", "Seekers",
}

function GunConfig.Get(gunId: any): Gun?
	return if type(gunId) == "string" then guns[gunId] else nil
end

--[[ Whose body and moves a gun uses: its own, unless it has evolved. ]]
function GunConfig.BodyOf(id: string): string
	local gun = guns[id]
	return gun and gun.Base or id
end

--[[ What a gun is called and coloured with an element on it. ]]
function GunConfig.NameOf(gunId: string, element: string?): string
	local gun = guns[gunId]
	local kind = ElementConfig.Get(element)
	return if kind and not gun.Element then kind.Prefix .. " " .. gun.Name else gun.Name
end

function GunConfig.ColorOf(gunId: string, element: string?): Color3
	local gun = guns[gunId]
	local kind = ElementConfig.Get(element)
	return if kind and not gun.Element then kind.Color else gun.Color
end

--[[
	One gun's numbers after its Mark and the player's upgrades.

	Server and client both call this, so the ammo count, reload bar and fire
	rate on screen cannot drift from what the server enforces.
]]
function GunConfig.Resolve(gun: Gun, mark: number, stats: any)
	-- The Warlock's darts. See ClassConfig.
	local dart = gun.Look == "Seeker"
	local darts, through = if dart then stats.Darts or 0 else 0, if dart then stats.DartPierce or 0 else 0
	return {
		Damage = gun.Damage * (1 + (mark - 1) * GunConfig.DamagePerMark) * stats.Damage * (stats.GunDamage or 1),
		Interval = 1 / (gun.FireRate * stats.FireRate),
		Magazine = math.max(1, math.floor(gun.Magazine * stats.Magazine + 0.5)),
		ReloadTime = gun.ReloadTime / stats.ReloadSpeed,
		Pierce = gun.Pierce + stats.Pierce + through,
		Range = gun.Range,
		Pellets = gun.Pellets + darts,
		Fan = gun.Fan or darts > 0,
		BlastRadius = gun.BlastRadius * stats.Area,
	}
end

return GunConfig
