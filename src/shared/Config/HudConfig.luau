--!strict
--[[
	HudConfig — how each class's fight screen differs: its lettering, where its bars begin and
	end, and its crosshair. Skin builds it; HudAtlas says where the pictures are.

	Measures are in the units the pieces were modelled in (tools/hud/sets.py), with the middle
	of the badge at 85, 95. BARS in tools/hud/pack.py has the same bars: change both.
]]

export type Look = {
	Font: Enum.Font,
	Bold: boolean?, -- for those whose ordinary cut is too thin to read in a fight
	Digits: Enum.Font?, -- when its own numbers are hard to read
	Wave: number, -- size of the wave's lettering
	Top: Color3, -- lettering, from top
	Bottom: Color3, -- to bottom
	Glow: Color3, -- behind the badge, and where health ends
	Health: { number }, -- from, to
	Level: { number },
	Steps: number?, -- health goes in this many pieces, not smoothly
	Edge: boolean, -- a bright line where health ends
	Taper: number?, -- where the bar starts to narrow towards its end
	Slope: number, -- how far the bar climbs from one end to the other
	Arms: { number }, -- degrees, clockwise from the right, of each arm of the crosshair
	Tilt: { number }?, -- how crooked each of them is
	Tints: { Color3 }?,
	Plain: number?, -- which arm has no marks on it
	Kick: number, -- pixels the arms jump outwards while the hit mark shows, if it would cover them
}

local HudConfig = {}

local rgb = Color3.fromRGB
local STRAIGHT, CORNERS = { 0, 90, 180, 270 }, { 45, 135, 225, 315 }

HudConfig.Looks = {
	Scout = {
		Font = Enum.Font.Oswald, Bold = true, Wave = 34, Top = rgb(255, 255, 255), Bottom = rgb(143, 196, 230), Glow = rgb(159, 220, 255),
		Health = { 203, 563 }, Level = { 202, 562 }, Edge = true, Slope = 0, Arms = STRAIGHT, Plain = 4, Kick = 0,
	},
	Sheriff = {
		Font = Enum.Font.SpecialElite, Wave = 34, Top = rgb(255, 243, 207), Bottom = rgb(224, 166, 72), Glow = rgb(255, 210, 122),
		Health = { 185.5, 591.5 }, Level = { 196, 584 }, Steps = 14, Edge = false, Slope = 0, Arms = CORNERS, Kick = 0,
	},
	Gunner = {
		Font = Enum.Font.Sarpanch, Bold = true, Wave = 34, Top = rgb(246, 255, 234), Bottom = rgb(156, 192, 122), Glow = rgb(184, 240, 140),
		Health = { 172, 604 }, Level = { 194, 580 }, Edge = false, Slope = 0, Arms = CORNERS, Kick = 0,
	},
	Warlock = {
		Font = Enum.Font.Fondamento, Wave = 36, Top = rgb(255, 255, 255), Bottom = rgb(198, 140, 255), Glow = rgb(220, 160, 255),
		Health = { 190, 591 }, Level = { 200, 575 }, Edge = true, Taper = 556, Slope = 0, Arms = STRAIGHT, Kick = 0,
	},
	BloodKnight = {
		Font = Enum.Font.GrenzeGotisch, Bold = true, Wave = 42, Top = rgb(255, 230, 224), Bottom = rgb(232, 72, 90), Glow = rgb(255, 106, 90),
		Health = { 194, 594 }, Level = { 204, 560 }, Edge = true, Taper = 550, Slope = 0, Arms = CORNERS, Kick = 9,
	},
	Jester = {
		Font = Enum.Font.Creepster, Wave = 36, Top = rgb(234, 255, 250), Bottom = rgb(63, 224, 184), Glow = rgb(125, 255, 224),
		Health = { 165, 613 }, Level = { 180, 590 }, Edge = true, Slope = 20, Arms = STRAIGHT, Tilt = { 8, -14, 11, -9 },
		Tints = { rgb(95, 251, 216), rgb(255, 95, 174), rgb(95, 251, 216), rgb(255, 95, 174) }, Kick = 0,
	},
	Zealot = {
		Font = Enum.Font.Antique, Digits = Enum.Font.Fondamento, Wave = 36, Top = rgb(255, 248, 216), Bottom = rgb(255, 171, 46), Glow = rgb(255, 201, 74),
		Health = { 168, 634 }, Level = { 200, 560 }, Edge = true, Taper = 496, Slope = 0, Arms = {}, Kick = 0,
	},
} :: { [string]: Look }

-- How big it is, next to the units: usually, on a touch screen, and while cards to choose from
-- need the room (on a wide screen, and on a narrow one where they go above it).
HudConfig.Scale, HudConfig.Touch = 0.92, 0.6
HudConfig.Tucked, HudConfig.TuckedNarrow = 0.62, 0.5

-- The badge before F is ready, and how low health gets before it throbs.
HudConfig.Dim = rgb(92, 88, 100)
HudConfig.Low = 0.3
-- After a hit, how long what you lost stays visible, in seconds.
HudConfig.Ghost = 0.35
-- The Gunner's needle, empty to full, in degrees.
HudConfig.Needle = { 140, 400 }
-- The chambers of the Sheriff's cylinder go round this, and the Jester's cards start here, this far apart.
HudConfig.Chambers = { X = 668, Y = 95, Out = 25, Count = 6 }
HudConfig.Cards = { X = 191, Apart = 42 }

function HudConfig.Get(class: any): Look?
	return if type(class) == "string" then HudConfig.Looks[class] else nil
end

return HudConfig
