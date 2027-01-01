--!strict
--[[
	UltConfig — whose eyes cut across the screen when a class uses F, and how they are framed.
	The rest of that moment is UltController's. Its sound is AssetConfig.Sounds.Ult.
]]

local UltConfig = {}

-- The face in the band across the screen: how high the eyes are above the neck, how far
-- away the camera is, and how long it stays. Nobody here means no band, like the grapple.
UltConfig.Faces = {
	Sheriff = { Eyes = 0.72, Away = 1.75, Seconds = 0.6 },
	Gunner = { Eyes = 0.92, Away = 1.8, Seconds = 0.8 },
	Warlock = { Eyes = 0.72, Away = 1.75, Seconds = 0.8 },
	BloodKnight = { Eyes = 0.89, Away = 1.75, Seconds = 0.8 },
	Jester = { Eyes = 0.8, Away = 1.75, Seconds = 0.8 },
	Zealot = { Eyes = 0.89, Away = 1.5, Seconds = 0.85 },
} :: { [string]: { Eyes: number, Away: number, Seconds: number } }

-- What each sounds like: cocked and fired, barrels winding up, a choir, a heart and bats,
-- cards and a laugh, a furnace; and the Zealot reaching the ground. All of them are in one
-- file, AssetConfig.Sounds.Ult, each in its own slot, in the order tools/ult_sounds.py has
-- them. Stand is what plays until that is uploaded: when, which of AssetConfig.Builtin, its
-- speed and how loud. The crash makes enough noise of its own.
UltConfig.Slot, UltConfig.SoundLong = 3, 2.7 -- seconds from one to the next, and in each
UltConfig.Sounds = {
	Sheriff = { Slot = 0, Stand = { { 0, "Reload", 2.4, 0.9 }, { 0.1, "Reload", 2.7, 0.9 }, { 0.2, "Reload", 3, 1 }, { 0.3, "Slam", 0.9, 2 }, { 0.34, "Crystal", 2.6, 0.6 } } },
	Gunner = { Slot = 1, Stand = { { 0, "Swing", 1.2, 1.2 }, { 0.3, "Shot", 1.1, 1.3 }, { 0.38, "Shot", 1.15, 1.3 }, { 0.46, "Shot", 1.1, 1.3 }, { 0.54, "Shot", 1.2, 1.3 }, { 0.62, "Shot", 1.1, 1.3 }, { 0.7, "Slam", 0.7, 1.4 } } },
	Warlock = { Slot = 2, Stand = { { 0, "SkullCast", 0.35, 1.6 }, { 0.1, "Ability", 0.4, 1.3 }, { 0.15, "Ability", 0.57, 1 }, { 0.2, "Slam", 0.25, 1 } } },
	BloodKnight = { Slot = 3, Stand = { { 0, "Thud", 0.32, 2.4 }, { 0.17, "Thud", 0.27, 2 }, { 0.2, "Swing", 2.8, 0.8 }, { 0.45, "Swing", 3.2, 0.7 }, { 0.72, "Thud", 0.32, 2.4 }, { 0.89, "Thud", 0.27, 2 } } },
	Jester = { Slot = 4, Stand = { { 0, "Reload", 3.2, 0.7 }, { 0.06, "Reload", 3.5, 0.7 }, { 0.12, "Reload", 3.8, 0.7 }, { 0.2, "Crystal", 2, 0.9 }, { 0.3, "Crystal", 1.89, 0.9 }, { 0.41, "Crystal", 1.41, 0.9 }, { 0.53, "Crystal", 1.5, 0.9 }, { 0.66, "Crystal", 1, 1 }, { 0.2, "Slam", 0.6, 0.9 } } },
	Zealot = { Slot = 5, Stand = { { 0, "Swing", 0.5, 1.6 }, { 0.05, "Slam", 0.35, 1.6 }, { 0.3, "Ability", 0.5, 1 } } },
	Crash = { Slot = 6, Stand = {} },
} :: { [string]: { Slot: number, Stand: { { any } } } }

return UltConfig
