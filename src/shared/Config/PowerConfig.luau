--!strict
--[[
	PowerConfig — spells and mechanical arms that fire by themselves.

	Each one is on screen from the moment you own it: spells float over an open
	hand at the side, arms hang from the top. They recharge, pick a target and go
	off with nothing to press. PowerService decides targets and damage;
	PowerController draws them.

	Adding a power: an entry here, a `cast` in PowerService, a `draw` in
	PowerController, and a model in tools/blender_guns.py.
]]

export type Power = {
	Id: string,
	Name: string,
	Blurb: string,
	Damage: number,
	Cooldown: number,
	Range: number,
	Count: number, -- how many it throws, or how many enemies lightning jumps to
	CountPerExtra: number, -- added at Mark 3, at Mark 5 and by each Echo
	Radius: number, -- blast size, or how wide the saw cuts
	Color: Color3,
	Holder: string, -- the hand or arm that is always there
	Item: string?, -- what floats over a spell hand
	Thrown: string, -- the mesh that flies
}

local PowerConfig = {}

PowerConfig.DamagePerMark = 0.4
PowerConfig.MaxMark = 6

-- Shared, so what you see and what hurts follow the same path.
PowerConfig.FireballSpeed = 95
PowerConfig.GrenadeSeconds = 0.95
PowerConfig.SawSeconds = 1.8
PowerConfig.SawReach = 58
PowerConfig.LightningJump = 26

local powers: { [string]: Power } = {
	Fireball = {
		Id = "Fireball", Name = "Fireball", Blurb = "Homes in on an enemy and explodes.",
		Damage = 70, Cooldown = 2.8, Range = 130, Count = 1, CountPerExtra = 1, Radius = 8,
		Color = Color3.fromRGB(255, 132, 48), Holder = "PalmLeft", Item = "Flame", Thrown = "Flame",
	},
	Lightning = {
		Id = "Lightning", Name = "Chain Lightning", Blurb = "Jumps between four enemies.",
		Damage = 60, Cooldown = 3.2, Range = 120, Count = 4, CountPerExtra = 2, Radius = 0,
		Color = Color3.fromRGB(130, 200, 255), Holder = "PalmRight", Item = "Storm", Thrown = "Storm",
	},
	Grenade = {
		Id = "Grenade", Name = "Mortar Arm", Blurb = "Lobs grenades into the thickest crowd.",
		Damage = 105, Cooldown = 4.6, Range = 95, Count = 1, CountPerExtra = 1, Radius = 13,
		Color = Color3.fromRGB(255, 196, 80), Holder = "Mortar", Item = nil, Thrown = "Grenade",
	},
	Saw = {
		Id = "Saw", Name = "Saw Arm", Blurb = "Throws a blade that cuts there and back.",
		Damage = 48, Cooldown = 4.8, Range = 70, Count = 1, CountPerExtra = 1, Radius = 3.4,
		Color = Color3.fromRGB(255, 96, 96), Holder = "Saw", Item = nil, Thrown = "Blade",
	},
}

PowerConfig.Order = { "Fireball", "Lightning", "Grenade", "Saw" }

function PowerConfig.Get(id: any): Power?
	return if type(id) == "string" then powers[id] else nil
end

--[[ A power's numbers after its Mark and the player's upgrades. ]]
function PowerConfig.Resolve(power: Power, mark: number, stats: any)
	local extra = (if mark >= 3 then 1 else 0) + (if mark >= 5 then 1 else 0) + stats.Echo
	return {
		Damage = power.Damage * (1 + (mark - 1) * PowerConfig.DamagePerMark) * stats.Damage,
		Cooldown = power.Cooldown / stats.Recharge,
		Count = power.Count + extra * power.CountPerExtra,
		Radius = power.Radius * stats.Area,
		Range = power.Range,
	}
end

--[[ How far out a saw is, 0 to 1, at `t` from 0 to 1 through its flight. ]]
function PowerConfig.SawOut(t: number): number
	return math.sin(math.clamp(t, 0, 1) * math.pi) ^ 0.8
end

return PowerConfig
