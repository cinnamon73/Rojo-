--!strict
--[[
	CharmConfig — the charms that hang on your guns, one for every upgrade you own.

	Each upgrade needs a model called Charm<its Id>, made by tools/blender_trinkets.py.
	One without a model yet simply does not show.
]]

export type Spot = {
	-- "In" hangs on the side nearer the middle of the screen, "Out" on the other,
	-- and "Top" stands on the gun.
	Kind: string,
	At: Vector3, -- from the grip, as the gun's mesh is measured. X is how far out.
}

local CharmConfig = {}

-- A charm's size next to its gun, and how much bigger the last stack makes it.
CharmConfig.Size = 0.5
CharmConfig.Grow = 0.4
CharmConfig.ChainSize = 0.55
-- A relic takes the top of your first gun, and is bigger than any charm.
CharmConfig.RelicSize = 0.7
CharmConfig.Chain = "CharmChain"
-- How far under the hook a charm's top is.
CharmConfig.Drop = 0.27

-- Upgrades with no trinket of their own yet, and the one they share.
CharmConfig.Shared = {
	Headhunter = "CritDamage", LongShot = "CritChance", Ricochet = "Pierce",
	LastRound = "Reload", Bounty = "Magnet", MostWanted = "Ability",
	Barrage = "Magazine", Meltdown = "Explode", Armour = "Health",
	Hex = "Echo", Devotion = "Recharge", Confluence = "Area",
	Feast = "HealOnKill", LastBreath = "CritDamage", ThickBlood = "Health",
	CrookedSmile = "CritChance", Encore = "Echo", CurtainCall = "Ability",
	Fervour = "Kindling", LongReach = "Area", Sunplate = "Health",
} :: { [string]: string }

function CharmConfig.MeshOf(upgradeId: string): string
	return "Charm" .. (CharmConfig.Shared[upgradeId] or upgradeId)
end

--[[ Which of a gun's places is the one on top. ]]
function CharmConfig.TopOf(body: string): number?
	for index, spot in ipairs(CharmConfig.Spots[body] or {}) do
		if spot.Kind == "Top" then
			return index
		end
	end
	return nil
end

function CharmConfig.SizeAt(stacks: number, most: number): number
	local share = math.clamp((stacks - 1) / math.max(most - 1, 1), 0, 1)
	return CharmConfig.Size * (1 + CharmConfig.Grow * share)
end

-- By gun, the best seen place first. Measured off the meshes, some then lowered so
-- nothing hangs nearer the crosshair than about where the gun is; an evolved gun uses
-- the places of the gun it came from.
CharmConfig.Spots = {
	SunAxe = {
		{ Kind = "In", At = Vector3.new(0.07, 0.42, 0.12) },
		{ Kind = "Top", At = Vector3.new(0.00, 3.08, 0.12) },
		{ Kind = "Out", At = Vector3.new(0.07, 0.42, 0.12) },
		{ Kind = "In", At = Vector3.new(0.07, 0.10, 0.12) },
		{ Kind = "Out", At = Vector3.new(0.07, 0.10, 0.12) },
	},
	Pistol = {
		{ Kind = "In", At = Vector3.new(0.41, 0.69, 0.00) },
		{ Kind = "Top", At = Vector3.new(0.00, 0.74, -0.75) },
		{ Kind = "In", At = Vector3.new(0.45, 0.49, -0.75) },
		{ Kind = "Out", At = Vector3.new(0.41, 0.64, 0.15) },
		{ Kind = "In", At = Vector3.new(0.38, 0.40, -1.70) },
	},
	SMG = {
		{ Kind = "In", At = Vector3.new(0.45, 0.85, 0.00) },
		{ Kind = "Top", At = Vector3.new(0.00, 0.90, -0.75) },
		{ Kind = "In", At = Vector3.new(0.42, 0.85, -0.75) },
		{ Kind = "Out", At = Vector3.new(0.48, 0.71, 0.15) },
		{ Kind = "In", At = Vector3.new(0.44, 0.66, -1.70) },
	},
	Shotgun = {
		{ Kind = "In", At = Vector3.new(0.53, 0.67, 0.00) },
		{ Kind = "Top", At = Vector3.new(0.00, 0.72, -0.75) },
		{ Kind = "In", At = Vector3.new(0.55, 0.67, -0.75) },
		{ Kind = "Out", At = Vector3.new(0.50, 0.47, 0.15) },
		{ Kind = "In", At = Vector3.new(0.54, 0.64, -1.70) },
	},
	Rifle = {
		{ Kind = "In", At = Vector3.new(0.44, 0.84, 0.00) },
		{ Kind = "Top", At = Vector3.new(0.00, 0.67, -1.75) },
		{ Kind = "In", At = Vector3.new(0.60, 0.85, -0.75) },
		{ Kind = "Out", At = Vector3.new(0.44, 0.70, 0.15) },
		{ Kind = "In", At = Vector3.new(0.41, 0.62, -1.70) },
	},
	Revolver = {
		{ Kind = "In", At = Vector3.new(0.41, 0.79, 0.00) },
		{ Kind = "Top", At = Vector3.new(0.00, 0.84, -0.75) },
		{ Kind = "In", At = Vector3.new(0.58, 0.44, -0.75) },
		{ Kind = "Out", At = Vector3.new(0.40, 0.73, 0.15) },
		{ Kind = "In", At = Vector3.new(0.39, 0.56, -1.70) },
	},
	Marksman = {
		{ Kind = "In", At = Vector3.new(0.41, 1.15, 0.00) },
		{ Kind = "Top", At = Vector3.new(0.00, 1.20, -0.75) },
		{ Kind = "In", At = Vector3.new(0.41, 1.15, -0.75) },
		{ Kind = "Out", At = Vector3.new(0.44, 1.00, 0.15) },
		{ Kind = "In", At = Vector3.new(0.44, 0.61, -1.70) },
	},
	Launcher = {
		{ Kind = "In", At = Vector3.new(0.73, 1.34, 0.00) },
		{ Kind = "Top", At = Vector3.new(0.00, 1.27, -0.75) },
		{ Kind = "In", At = Vector3.new(0.70, 1.22, -0.75) },
		{ Kind = "Out", At = Vector3.new(0.80, 1.20, 0.15) },
		{ Kind = "In", At = Vector3.new(0.68, 1.11, -1.70) },
	},
	Embers = {
		{ Kind = "In", At = Vector3.new(0.62, 0.78, 0.00) },
		{ Kind = "Top", At = Vector3.new(0.00, 0.83, -0.75) },
		{ Kind = "In", At = Vector3.new(0.64, 0.48, -0.75) },
		{ Kind = "Out", At = Vector3.new(0.61, 0.63, 0.15) },
		{ Kind = "In", At = Vector3.new(0.43, 0.48, -1.70) },
	},
	Winter = {
		{ Kind = "In", At = Vector3.new(0.76, 0.59, 0.00) },
		{ Kind = "Top", At = Vector3.new(0.00, 0.82, -0.75) },
		{ Kind = "In", At = Vector3.new(0.49, 0.77, -0.75) },
		{ Kind = "Out", At = Vector3.new(0.76, 0.69, 0.15) },
		{ Kind = "In", At = Vector3.new(0.58, 0.45, -1.70) },
	},
	Storms = {
		{ Kind = "In", At = Vector3.new(0.47, 1.14, 0.00) },
		{ Kind = "In", At = Vector3.new(0.39, 0.15, -0.75) },
		{ Kind = "Out", At = Vector3.new(0.47, 1.14, 0.00) },
		{ Kind = "Top", At = Vector3.new(0.00, 0.54, -1.60) },
		{ Kind = "In", At = Vector3.new(0.52, 0.54, -1.70) },
	},
	Seekers = {
		{ Kind = "In", At = Vector3.new(0.56, 0.66, 0.00) },
		{ Kind = "Top", At = Vector3.new(0.00, 0.93, -0.75) },
		{ Kind = "In", At = Vector3.new(0.56, 0.43, -0.75) },
		{ Kind = "Out", At = Vector3.new(0.37, 0.47, 0.15) },
		{ Kind = "In", At = Vector3.new(0.44, 0.31, -1.70) },
	},
} :: { [string]: { Spot } }

return CharmConfig
