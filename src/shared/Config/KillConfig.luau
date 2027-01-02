--!strict
--[[
	KillConfig — what it feels like to hit and to kill something. The same for every enemy:
	its own way of falling over comes on top of this.

	  Hit   it took damage             Crit  a critical hit
	  Kill  you killed it              Big   it was an elite, a boss or a machine

	HitController draws the mark on the crosshair and plays the sound, for whoever did it.
	ShardController is what bursts out of the body, for everyone.
]]

local KillConfig = {}

-- The four strokes of the mark: how long and thick they are, and how far out they start and
-- end up, in pixels. A hit closes in; a kill bursts outwards. Then how long it stays, and
-- fades, in seconds. Nothing of a lower Rank replaces one that is still staying, or an
-- automatic gun would wipe out the mark of every kill with its next bullet.
export type Mark = { Rank: number, Color: Color3, Long: number, Thick: number, From: number, To: number, Stay: number, Fade: number }
KillConfig.Marks = {
	Hit = { Rank = 1, Color = Color3.fromRGB(255, 255, 255), Long = 10, Thick = 2, From = 19, To = 12, Stay = 0.07, Fade = 0.1 },
	Crit = { Rank = 2, Color = Color3.fromRGB(255, 200, 60), Long = 13, Thick = 3, From = 23, To = 14, Stay = 0.1, Fade = 0.12 },
	Kill = { Rank = 3, Color = Color3.fromRGB(255, 48, 40), Long = 18, Thick = 4, From = 8, To = 20, Stay = 0.2, Fade = 0.2 },
	Big = { Rank = 4, Color = Color3.fromRGB(255, 48, 40), Long = 28, Thick = 5, From = 8, To = 28, Stay = 0.38, Fade = 0.3 },
} :: { [string]: Mark }
KillConfig.Snap = 0.07 -- seconds a mark takes to get from one place to the other

-- All four sounds are in one file, AssetConfig.Sounds.Hits, a Slot apart, in the order
-- tools/hit_sounds.py has them. Stand is what plays until that is uploaded: which of
-- AssetConfig.Builtin, its speed and how loud.
KillConfig.Slot, KillConfig.SoundLong = 1, 0.8
KillConfig.Sounds = {
	Hit = { Slot = 0, Volume = 0.45, Stand = { { "Reload", 3.4, 0.3 } } },
	Crit = { Slot = 1, Volume = 0.5, Stand = { { "Reload", 3.4, 0.35 }, { "Crystal", 3.2, 0.3 } } },
	Kill = { Slot = 2, Volume = 0.8, Stand = { { "Thud", 0.95, 1 }, { "Reload", 1.3, 0.8 } } },
	Big = { Slot = 3, Volume = 1, Stand = { { "Thud", 0.5, 1.6 }, { "Slam", 1.1, 0.6 } } },
} :: { [string]: { Slot: number, Volume: number, Stand: { { any } } } }
KillConfig.HitGap = 0.07 -- seconds between ticks at least
KillConfig.Together = 3 -- of many killed at once, how many are heard, and how far apart
KillConfig.TogetherGap = 0.06
-- Each kill within so many seconds of the last sounds a little higher, up to so many steps.
KillConfig.Streak = { Seconds = 1.3, Step = 0.035, Most = 8 }

-- How hard the view is pulled in, in degrees, and shaken.
KillConfig.Pull = { Kill = 0.9, Big = 2.5 }
KillConfig.Shake = { Kill = 0, Big = 0.7 }
-- Pets and spells hit all the time by themselves. Their kills always count, but what they
-- only hurt is not marked unless you have shot within so many seconds.
KillConfig.Yours = 0.5

-- The body: how long it is lit up, how far it is thrown back and how high it hops (studs),
-- and in how many seconds.
KillConfig.Lit = 0.11
KillConfig.Thrown, KillConfig.Hop, KillConfig.ThrownSeconds = 4, 0.9, 0.38
-- Out of it: shards in its own colours, and the same embers and smoke for all of them.
KillConfig.Shards = { Kill = 7, Big = 16 }
KillConfig.ShardSeconds = 0.9
KillConfig.Ember = Color3.fromRGB(255, 70, 40)
KillConfig.Near, KillConfig.Far = 90, 170 -- studs: all of it, half of it, and past that nothing

return KillConfig
