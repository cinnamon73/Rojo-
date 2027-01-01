--!strict
--[[
	GunMoves — how each gun moves when it fires, reloads and is drawn.

	Pure data and arithmetic: give it a gun and a time, get offsets back. Every
	line is { time, x, y, z, rx, ry, rz }, in the gun's own space: +y up, +z back
	toward you, +rx tips the muzzle up, degrees. Between lines it eases.

	Fire times are in seconds, Reload times are 0 to 1 of the reload. "Gun" moves
	the whole thing. Any other name is a part modelled separately in
	tools/blender_guns.py, turning about its pivot in GunInfo.

	To hide a jump, do it while the part is off screen: a magazine falls out of
	view, moves in a hundredth of a second, and rises again as the next one.
]]

export type Key = { number }
export type Track = { Key }
export type Tracks = { [string]: Track }
type Moves = { FireLength: number, Fire: Tracks, Reload: Tracks, Draw: Key }

local AxeMoves = require(script.Parent.AxeMoves)
local GunConfig = require(script.Parent.Parent.Config.GunConfig)

local GunMoves = {}

-- A part that rides on another.
GunMoves.Parent = { Shells = "Barrels", Leaf = "Book" } :: { [string]: string }

local moves: { [string]: Moves } = {
	-- Swung, which is in AxeMoves. This is only how it is brought up.
	SunAxe = { FireLength = AxeMoves.Seconds, Fire = {}, Reload = {}, Draw = { 0, 0, -1.6, 0.4, -70 } },

	-- Slide snaps back. Reload: slide locks open, magazine drops from the grip.
	Pistol = {
		FireLength = 0.16,
		Fire = {
			Gun = { { 0 }, { 0.2, 0, 0.04, 0.3, 9 }, { 1 } },
			Slide = { { 0 }, { 0.18, 0, 0, 0.46 }, { 0.42, 0, 0, 0.46 }, { 0.8 } },
			Hammer = { { 0 }, { 0.2, 0, 0, 0, 40 }, { 0.6, 0, 0, 0, 40 }, { 1 } },
		},
		Reload = {
			Gun = {
				{ 0 }, { 0.16, 0, 0.3, 0.1, 24, 0, -22 }, { 0.5, 0, 0.34, 0.1, 27, 0, -18 }, { 0.61, 0, 0.55, 0, 20, 0, -14 },
				{ 0.7, 0, 0.3, 0, 22, 0, -10 }, { 0.84, 0, 0.1, 0, 12 }, { 0.88, 0, 0.05, 0.2, 5 }, { 1 },
			},
			Slide = { { 0 }, { 0.06, 0, 0, 0.46 }, { 0.83, 0, 0, 0.46 }, { 0.87 } },
			Mag = { { 0.1 }, { 0.32, 0, -2.8, 0.75, -8 }, { 0.38, 0, -2.8, 0.75 }, { 0.6 } },
		},
		Draw = { 0, 0, -1.0, 0.3, -60 },
	},

	-- A buzz, with the drum ticking round. Reload: the drum spins off and on.
	SMG = {
		FireLength = 0.07,
		Fire = {
			Gun = { { 0 }, { 0.35, 0, 0, 0.12, 0.9, 0, 0.8 }, { 1 } },
			Bolt = { { 0 }, { 0.4, 0, 0, 0.42 }, { 1 } },
			Mag = { { 0 }, { 1, 0, 0, 0, -45 } },
		},
		Reload = {
			Gun = {
				{ 0 }, { 0.14, 0, 0.25, 0, 8, 0, 34 }, { 0.5, 0, 0.3, 0, 10, 0, 28 }, { 0.63, 0, 0.5, 0, 6, 0, 36 },
				{ 0.74, 0, 0.1, 0, 4, 0, -12 }, { 0.83, 0, 0.1, 0.25, 6, 0, -12 }, { 1 },
			},
			Mag = { { 0.08 }, { 0.16, 0, -0.25 }, { 0.36, 0, -3.4, 0, -300 }, { 0.42, 0, -3.4, 0, -420 }, { 0.62, 0, 0, 0, -720 } },
			Bolt = { { 0.73 }, { 0.8, 0, 0, 0.46 }, { 0.86 } },
		},
		Draw = { 0, -0.6, -0.9, 0.2, 10, 0, 90 },
	},

	-- Kicks like a horse, hammers fall. Reload: breaks open, shells fly out.
	Shotgun = {
		FireLength = 0.46,
		Fire = {
			Gun = { { 0 }, { 0.1, 0, 0.14, 1.0, 17 }, { 0.32, 0, 0.08, 0.5, 11 }, { 1 } },
			Barrels = { { 0 }, { 0.1, 0, 0, 0.16 }, { 0.4 } },
			Hammer = { { 0 }, { 0.05, 0, 0, 0, -34 }, { 0.45, 0, 0, 0, -34 }, { 0.75, 0, 0, 0, 12 }, { 0.9 } },
		},
		Reload = {
			Gun = {
				{ 0 }, { 0.12, 0, 0.35, 0.2, 14, 0, 10 }, { 0.26, 0, 0.3, 0.3, 30, 0, 12 }, { 0.6, 0, 0.3, 0.3, 27, 0, 12 },
				{ 0.72, 0, 0.55, -0.1, -8, 0, 0 }, { 0.82, 0, 0, 0.1, 6 }, { 1 },
			},
			Barrels = { { 0.12 }, { 0.24, 0, 0, 0, -40 }, { 0.62, 0, 0, 0, -40 }, { 0.71 } },
			Shells = { { 0.22 }, { 0.27, 0, 0, 0.7 }, { 0.42, 0, 3.4, 3.2, 320 }, { 0.425, 0, 2.4, 2.6, 0 }, { 0.54, 0, 0, 0.9 }, { 0.61 } },
			Hammer = { { 0.7 }, { 0.8, 0, 0, 0, 12 }, { 0.88 } },
		},
		Draw = { 0, 0, -1.2, 0, -75 },
	},

	-- Steady hammering. Reload: magazine rocks out forward, then the bolt.
	Rifle = {
		FireLength = 0.1,
		Fire = {
			Gun = { { 0 }, { 0.3, 0, 0.02, 0.26, 1.8, 0.5 }, { 1 } },
			Bolt = { { 0 }, { 0.35, 0, 0, 0.5 }, { 1 } },
		},
		Reload = {
			Gun = {
				{ 0 }, { 0.12, 0, 0.3, 0.1, 13, 0, -16 }, { 0.4, 0, 0.35, 0.1, 17, 0, -20 }, { 0.57, 0, 0.6, 0, 11, 0, -14 },
				{ 0.68, 0, 0.2, 0, 7, 0, 18 }, { 0.78, 0, 0.2, 0.3, 9, 0, 18 }, { 0.85, 0, 0.15, 0, 5, 0, 12 }, { 1 },
			},
			Mag = { { 0.07 }, { 0.14, 0, -0.1, 0, 24 }, { 0.33, 0, -3.4, -1.2, 80 }, { 0.38, 0, -3.4, -0.6, 30 }, { 0.52, 0, -0.2, 0, 20 }, { 0.58 } },
			Bolt = { { 0.7 }, { 0.78, 0, 0, 0.6 }, { 0.83 } },
		},
		Draw = { 0, 0.4, -1.0, 0, -35, 40, 25 },
	},

	-- Leaps in the hand, cylinder turns. Reload: cylinder out, spun, flicked
	-- shut, then the whole gun twirled round the trigger finger.
	Revolver = {
		FireLength = 0.32,
		Fire = {
			Gun = { { 0 }, { 0.14, 0, 0.16, 0.6, 27 }, { 0.42, 0, 0.1, 0.3, 17 }, { 1 } },
			Hammer = { { 0 }, { 0.06, 0, 0, 0, -22 }, { 0.5, 0, 0, 0, 32 }, { 0.85 } },
			Cylinder = { { 0.35 }, { 0.8, 0, 0, 0, 0, 0, 60 } },
		},
		Reload = {
			Gun = {
				{ 0 }, { 0.12, 0, 0.3, 0, 30, 0, 22 }, { 0.3, 0, 0.45, 0, 42, 0, 30 }, { 0.46, 0, 0.3, 0, 14, 0, 40 },
				{ 0.56, 0, 0.35, 0, 8, 0, -28 }, { 0.66, 0, 0.3, 0, 0 }, { 0.95, 0, 0.3, 0, 360 }, { 1, 0, 0, 0, 360 },
			},
			Cylinder = { { 0.1 }, { 0.2, -0.66 }, { 0.47, -0.66, 0, 0, 0, 0, 900 }, { 0.55, 0, 0, 0, 0, 0, 1080 } },
		},
		Draw = { 0, 0, -0.6, 0, -360 },
	},

	-- A long shove, then the bolt is worked: up, back, forward, down.
	Marksman = {
		FireLength = 0.78,
		Fire = {
			Gun = {
				{ 0 }, { 0.08, 0, 0.12, 1.3, 10 }, { 0.3, 0, 0.05, 0.4, 4 }, { 0.42, 0, 0, 0.3, 3, 0, -7 },
				{ 0.58, 0, 0, 0.45, 4, 0, -9 }, { 0.74, 0, 0, 0.1, 1, 0, -6 }, { 1 },
			},
			Bolt = { { 0.28 }, { 0.38, 0, 0, 0, 0, 0, 62 }, { 0.54, 0, 0, 0.8, 0, 0, 62 }, { 0.7, 0, 0, 0, 0, 0, 62 }, { 0.8 } },
		},
		Reload = {
			Gun = {
				{ 0 }, { 0.14, 0, 0.3, 0, 16, 0, -14 }, { 0.42, 0, 0.35, 0, 19, 0, -16 }, { 0.58, 0, 0.55, 0, 12, 0, -10 },
				{ 0.7, 0, 0.1, 0.2, 5, 0, -8 }, { 0.8, 0, 0.1, 0.4, 6, 0, -9 }, { 1 },
			},
			Mag = { { 0.1 }, { 0.32, 0, -3, 0.4, -20 }, { 0.38, 0, -3, 0.4 }, { 0.57 } },
			Bolt = { { 0.64 }, { 0.7, 0, 0, 0, 0, 0, 62 }, { 0.79, 0, 0, 0.8, 0, 0, 62 }, { 0.87, 0, 0, 0, 0, 0, 62 }, { 0.93 } },
		},
		Draw = { 0, 0, -0.8, 0.8, 55 },
	},

	-- Rocks right back, core whirling. Reload: muzzle up, a ball drops in.
	Launcher = {
		FireLength = 0.85,
		Fire = {
			Gun = { { 0 }, { 0.07, 0, 0.25, 1.9, 20 }, { 0.34, 0, 0.1, 0.8, 9 }, { 1 } },
			Core = { { 0 }, { 1, 0, 0, 0, 0, 0, 180 } },
		},
		Reload = {
			Gun = {
				{ 0 }, { 0.18, 0, -0.9, 0.9, 40 }, { 0.56, 0, -0.9, 0.9, 42 }, { 0.62, 0, -1.35, 1.1, 36 },
				{ 0.72, 0, -0.9, 0.9, 41 }, { 1 },
			},
			Ball = { { 0.16 }, { 0.165, 0, 2.6, -5 }, { 0.36, 0, 0.2, -2.7, -120 }, { 0.44, 0, 0, -2.2, -150 }, { 0.6, 0, 0, 0, -360 } },
			Core = { { 0.6 }, { 1, 0, 0, 0, 0, 0, 360 } },
		},
		Draw = { 0, 0.5, -1.3, 0.6, -30, 0, -40 },
	},

	-- Book guns. The cover is a mouth that flaps while it breathes. Reload: the
	-- fuel tank drops, a new one is shoved up, and the book chews twice and coughs.
	Embers = {
		FireLength = 0.12,
		Fire = {
			Gun = { { 0 }, { 0.4, 0.02, 0.02, 0.07, 1.5, 0, 1.5 }, { 1 } },
			Lid = { { 0 }, { 0.45, 0, 0, 0, 13 }, { 1 } },
		},
		Reload = {
			Gun = {
				{ 0 }, { 0.13, 0.25, 0.25, -0.5, 8, 58, 6 }, { 0.36, 0.25, 0.28, -0.5, 10, 62, 8 }, { 0.5, 0.25, 0.5, -0.5, 6, 60, 4 },
				{ 0.6, 0.25, 0.25, -0.5, 4, 58, 0 }, { 0.8, 0.2, 0.25, -0.5, 4, 48, 0 }, { 0.9, 0, 0.3, 0.4, 18, 4 }, { 1 },
			},
			Tank = { { 0.1 }, { 0.17, 0, -0.14, 0, -8 }, { 0.34, 0, -3.2, 0.6, -90 }, { 0.38, 0, -3.2, 0, 30 }, { 0.5 } },
			Lid = {
				{ 0.04 }, { 0.15, 0, 0, 0, 38 }, { 0.52, 0, 0, 0, 38 }, { 0.59 }, { 0.65, 0, 0, 0, 30 }, { 0.71 },
				{ 0.77, 0, 0, 0, 30 }, { 0.83 }, { 0.88, 0, 0, 0, 44 }, { 0.97 },
			},
		},
		Draw = { 0, 0, -1.1, 0.2, -50 },
	},

	-- A cannon whose breech is a book. Reload: the cover swings open like a vault
	-- door, the spent case drops, a new shard is rammed in, the cover slams.
	Winter = {
		FireLength = 0.36,
		Fire = {
			Gun = { { 0 }, { 0.14, 0, 0.12, 0.7, 13 }, { 0.42, 0, 0.06, 0.35, 7 }, { 1 } },
			Crown = { { 0 }, { 0.06, 0, 0, 1.0 }, { 0.5, 0, 0, 1.0 }, { 0.85, 0, 0, -0.1 }, { 1 } },
		},
		Reload = {
			Gun = {
				{ 0 }, { 0.13, 0, 0.25, -0.1, -15, 12 }, { 0.5, 0, 0.25, -0.1, -15, 12 }, { 0.58, 0, 0.2, -0.45, -10, 9 },
				{ 0.64, 0, 0.2, -0.2, -10, 9 }, { 0.72, 0, 0.2, -0.3, -4, -6 }, { 0.8, 0, 0.2, 0.3, 12, 0, -5 }, { 1 },
			},
			Door = { { 0.07 }, { 0.2, 0, 0, 0, 0, -118 }, { 0.6, 0, 0, 0, 0, -118 }, { 0.7 } },
			Shard = { { 0.18 }, { 0.34, 0.5, -2.8, 0.9, 110 }, { 0.37, 0.4, -2.4, 0.9, 40 }, { 0.5, 0, 0, 0.75 }, { 0.58 } },
			Crown = { { 0 }, { 0.08, 0, 0, 1.0 }, { 0.73, 0, 0, 1.0 }, { 0.79, 0, 0, -0.16 }, { 0.86 } },
		},
		Draw = { 0, -0.4, -1.0, 0, -20, 0, 50 },
	},

	-- Coils whirl round the rod. Reload: the book is thrown up out of the gun,
	-- turns over twice, and drops back in like a magazine.
	Storms = {
		FireLength = 0.45,
		Fire = {
			Gun = { { 0 }, { 0.1, 0, 0.06, 0.5, 8 }, { 0.35, 0, 0.03, 0.25, 5 }, { 1 } },
			Coil = { { 0 }, { 0.12, 0, 0, 0.2 }, { 1, 0, 0, 0, 0, 0, 360 } },
			Leaf = { { 0 }, { 0.15, 0, 0.14 }, { 0.6 } },
		},
		Reload = {
			Gun = {
				{ 0 }, { 0.1, 0, -0.2, 0.05, -4 }, { 0.18, 0, 0.3, 0.05, 9 }, { 0.4, 0, 0.05, 0.05, 6 }, { 0.6, 0, 0.12, 0.05, 6 },
				{ 0.66, 0, -0.3, 0.05, 2 }, { 0.76, 0, 0.1, 0, 5, 0, -8 }, { 0.88, 0, 0.05, 0.1, 5, 0, -4 }, { 1 },
			},
			Book = { { 0.13 }, { 0.38, 0, 1.25, 0, 380 }, { 0.63, 0, 0, 0, 720 } },
			Leaf = { { 0.63 }, { 0.69, 0, 0.16 }, { 0.8 } },
			Coil = { { 0.6 }, { 1, 0, 0, 0, 0, 0, 1080 } },
		},
		Draw = { 0, 0, -1.0, 0.3, 45 },
	},

	-- The page wheel turns a notch a dart. Reload: the wheel jumps out and spins
	-- like a saw while the eye rolls back to watch, then drops in.
	Seekers = {
		FireLength = 0.18,
		Fire = {
			Gun = { { 0 }, { 0.3, 0.02, 0.05, 0.22, 6 }, { 1 } },
			Wheel = { { 0 }, { 0.9, 0, 0, 0, -60 } },
			Eye = { { 0 }, { 0.3, 0, 0, 0.06 }, { 1 } },
		},
		Reload = {
			Gun = {
				{ 0 }, { 0.12, 0, 0.05, 0, 10, 0, 12 }, { 0.35, 0, 0, 0, 8, 0, 14 }, { 0.62, 0, 0.1, 0, 8, 0, 10 },
				{ 0.7, 0, -0.15, 0.05, 3, 0, -10 }, { 0.82, 0, 0.1, 0.1, 9, 0, -5 }, { 1 },
			},
			Wheel = { { 0.08 }, { 0.26, 0, 1.0, 0.1, -500, 0, 14 }, { 0.54, 0, 1.0, 0.1, -1900, 0, -14 }, { 0.68, 0, 0, 0, -2160 } },
			Eye = { { 0.1 }, { 0.22, 0, 0, 0, -38 }, { 0.6, 0, 0, 0, -38 }, { 0.68 }, { 0.9, 0, 0, 0, 360 } },
		},
		Draw = { 0, 0.4, -0.9, 0.2, 0, 90, 40 },
	},
}

function GunMoves.Get(gunId: string): Moves
	return moves[GunConfig.BodyOf(gunId)]
end

--[[ Where a track is at `t`, as six numbers. ]]
local function sample(track: Track, t: number): (number, number, number, number, number, number)
	local before = track[1]
	local after = before
	for _, key in ipairs(track) do
		after = key
		if key[1] >= t then
			break
		end
		before = key
	end
	local k = 1
	if after[1] > before[1] then
		k = math.clamp((t - before[1]) / (after[1] - before[1]), 0, 1)
		k = k * k * (3 - 2 * k)
	end
	local function at(i: number): number
		local a, b = before[i] or 0, after[i] or 0
		return a + (b - a) * k
	end
	return at(2), at(3), at(4), at(5), at(6), at(7)
end

--[[
	A track as an offset. `side` is -1 for a gun on the left, which leans and
	turns the other way. `scale` fits the distances to the size it is drawn at.
]]
function GunMoves.At(track: Track, t: number, scale: number, side: number): CFrame
	local x, y, z, rx, ry, rz = sample(track, t)
	return CFrame.new(x * scale * side, y * scale, z * scale)
		* CFrame.Angles(math.rad(rx), math.rad(ry * side), math.rad(rz * side))
end

--[[ One line on its own, faded in by `amount`. Used for drawing a gun. ]]
function GunMoves.Part(key: Key, amount: number, scale: number, side: number): CFrame
	return CFrame.new((key[2] or 0) * scale * side * amount, (key[3] or 0) * scale * amount, (key[4] or 0) * scale * amount)
		* CFrame.Angles(math.rad((key[5] or 0) * amount), math.rad((key[6] or 0) * side * amount), math.rad((key[7] or 0) * side * amount))
end

return GunMoves
