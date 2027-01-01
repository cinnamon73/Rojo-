--!strict
--[[
	AtmosphereConfig — fog and air, per region.

	Lighting is not managed by Rojo (default.project.json only claims
	ReplicatedStorage, ServerScriptService and StarterPlayerScripts), so the
	only mergeable way to own atmosphere is to drive it from a script at
	runtime. That is also what ROADMAP Phase 5b asks for: a client script that
	blends fog by player position rather than one global setting.

	Two profiles, blended by depth into the zone:

	  - **Village** — inside the walls. Air is clear enough to read the market
	    and the castle from across the square. Fog exists mostly to soften the
	    skyline, not to hide anything.
	  - **Wilds** — beyond the gate. Genuinely thick: the brief is mist you
	    push through, so draw distance drops hard and the far treeline
	    disappears into it.

	Geometry these numbers depend on, from CLAUDE.md:
	  - the gate faces south at z = 66, road running out to z ~= 24
	  - Ground_Pasture (village ground) ends at about z = -31
	  - Zone 1 runs from there south to roughly z = -470

	So the blend is centred just past the gate and spread wide enough that
	walking out is a gradual thickening rather than a visible line.

	WHICH PROPERTIES ACTUALLY DO ANYTHING
	-------------------------------------
	**An Atmosphere object overrides legacy fog.** While one is parented to
	Lighting, FogStart / FogEnd / FogColor are ignored entirely, and all the
	visible thickness comes from Density, Offset and Haze. The legacy values
	are still set below, but only as a fallback for the case where something
	removes the Atmosphere — do NOT tune them expecting to see a change.

	Tuning notes, because "heavy fog" and "playable" pull against each other:
	  - Density is the main dial. ~0.3 is a light haze, ~0.5 reads as weather,
	    0.7+ is genuinely heavy. Past ~0.85 it whites out and the HUD stops
	    reading against it.
	  - Offset pushes the fog toward the camera. It is what makes air feel
	    close and oppressive rather than merely distant.
	  - Haze and Glare are what sell it as weather instead of a distance fade.
	  - Whatever you do, enemies must stay visible at engagement range.
	    CombatController targets out to 95 studs and bows reach 90, so the
	    effective view distance has to stay comfortably above that or players
	    get hit by things they cannot see.
]]

local AtmosphereConfig = {}

export type Profile = {
	Name: string,
	-- Classic Lighting fog. Still does the heavy lifting for draw distance.
	FogColor: Color3,
	FogStart: number,
	FogEnd: number,
	-- Atmosphere object. This is what makes it look like air rather than a
	-- distance fade.
	Density: number,
	Offset: number,
	Color: Color3,
	Decay: Color3,
	Glare: number,
	Haze: number,
	-- Ambient bounce, so the ground does not stay black under thick air.
	OutdoorAmbient: Color3,
	-- Only a place far from the others can have a time of day of its own.
	Sky: { ClockTime: number, Brightness: number, Stars: number, Ambient: Color3, Exposure: number }?,
}

AtmosphereConfig.Profiles = {
	--[[
		Inside the walls, at night, under the same violet sky as the lobby. The lamps
		do most of the lighting; the ambient is what keeps enemies readable
		between them, so do not turn it down.
	]]
	Village = {
		Name = "Village",
		FogColor = Color3.fromRGB(70, 56, 116),
		FogStart = 45,
		FogEnd = 700,
		Density = 0.36,
		Offset = 0,
		-- Any thicker and the haze turns the red moon pink.
		Color = Color3.fromRGB(142, 112, 196),
		Decay = Color3.fromRGB(88, 60, 146),
		Glare = 0.1,
		Haze = 1.75,
		OutdoorAmbient = Color3.fromRGB(146, 132, 200),
	} :: Profile,

	--[[
		Beyond the gate. Heavier again than the village so the treeline
		dissolves rather than ends, and a deeper violet.

		Whatever you retune this to, FOG MUST NOT HIDE ENEMIES AT ENGAGEMENT
		RANGE. CombatController targets to 95 studs and bows reach 90. An
		earlier dusk profile at Density 0.72 / Offset 0.40 hid everything past
		about 40 studs, which made enemies invisible at both. Offset is the
		dial that pulls fog toward the camera — raising it eats the near field
		fastest, which is why it stays at 0.

		The daytime profile, Density 0.54, was TESTED, not guessed, and this one
		is thinner because night hides more: reference blocks at
		30/60/90/95 studs down the route from the gate, with this profile
		applied to Lighting, all four still clearly readable. Re-run that test
		if you retune. Do not eyeball it.
	]]
	Wilds = {
		Name = "Wilds",
		FogColor = Color3.fromRGB(60, 46, 108),
		FogStart = 38,
		FogEnd = 520,
		Density = 0.39,
		Offset = 0,
		Color = Color3.fromRGB(138, 104, 192),
		Decay = Color3.fromRGB(86, 54, 144),
		Glare = 0.1,
		Haze = 1.9,
		OutdoorAmbient = Color3.fromRGB(150, 134, 208),
	} :: Profile,

	-- The lobby island: a clear violet night, with stars, and the moon over the portal.
	Island = {
		Name = "Island",
		FogColor = Color3.fromRGB(84, 74, 128),
		FogStart = 60,
		FogEnd = 900,
		Density = 0.3,
		Offset = 0,
		Color = Color3.fromRGB(150, 128, 196),
		Decay = Color3.fromRGB(76, 58, 126),
		Glare = 0.1,
		Haze = 1.4,
		OutdoorAmbient = Color3.fromRGB(122, 112, 158),
		Sky = {
			ClockTime = 23.4, Brightness = 2, Stars = 3000,
			-- Moonlight alone leaves the shadows black.
			Ambient = Color3.fromRGB(130, 120, 168), Exposure = 0.3,
		},
	} :: Profile,
}

-- Anywhere past this is the island, all at once: nobody walks there.
AtmosphereConfig.IslandZ = 3000

--[[
	Blend geometry. Z decreases as the player leaves the village, so a lower Z
	means more Wilds. Centred a little past the gate so the change starts on
	the approach rather than at the arch itself.
]]
AtmosphereConfig.BoundaryZ = -10
AtmosphereConfig.BlendStuds = 110

--[[
	The moon, drawn by MoonController. `Far` is where it hangs, seen from Home (the
	gate) or IslandHome (the lobby). It is the way Lighting:GetMoonDirection() points too,
	so the moonlight comes from it. Past 900 studs or so the haze would dim it.
]]
AtmosphereConfig.Moon = {
	Home = Vector3.new(0, 10, 62), IslandHome = Vector3.new(0, 505, 5070),
	Far = Vector3.new(84, 533, -1182), Distance = 750,
	Radius = 170, ModelRadius = 10,
	-- The middles of the eyes, for a moon with a radius of 1. From tools/blender_moon.py.
	Eyes = { EyeL = Vector3.new(-0.335, 0.115, -0.725), EyeR = Vector3.new(0.345, 0.135, -0.725) } :: { [string]: Vector3 },
	EyeTurn = math.rad(24), LookStuds = 160, -- how far to the side you have to be for a full turn
	Bob = 7, JawDrop = 0.09, LaughSeconds = 6,
}

-- The sun, drawn by SunController. It towers over the forest: 30 degrees up, and about 70 across
-- with its rays. Far is further than the moon's, so that it stays there as you go towards it.
AtmosphereConfig.Sun = {
	Far = Vector3.new(210, 1710, -2955), Distance = 750,
	Radius = 330, ModelRadius = 10, -- the rays reach 1.6 times as far
	-- The eyes stay on you. The head follows more slowly: HeadSpeed is how fast, LookStuds
	-- how far it has to be behind you to be turned away by all of HeadTurn.
	HeadSpeed = 1.2, HeadTurn = math.rad(18), LookStuds = 40,
	EyeSlide = 0.23, -- what the pupils move, times the sine of that turn, to stay on you
	Bob = 10, Sway = 0.03,
}

-- Glowing specks that drift about wherever you are.
AtmosphereConfig.Motes = {
	Box = Vector3.new(90, 26, 90), Rate = 16, Life = NumberRange.new(5, 9), Size = 0.16, Glow = 0.9,
	Colors = { Color3.fromRGB(110, 220, 255), Color3.fromRGB(190, 130, 255), Color3.fromRGB(255, 90, 90) },
}

-- What is left of the haze when you look down on the map from the sun.
AtmosphereConfig.HighScale = 0.25

--[[ How often the controller re-evaluates, in seconds. ]]
AtmosphereConfig.UpdateInterval = 0.2

--[[
	Seconds to ease toward a newly computed target. Without this, respawning or
	teleporting snaps the fog and it reads as a graphics glitch.
]]
AtmosphereConfig.EaseSeconds = 0.8

--[[
	Scale applied to Density and Haze when the player has ReducedEffects on.
	Not zero — the fog is a gameplay boundary cue as much as a look, so it
	thins rather than disappearing.
]]
AtmosphereConfig.ReducedEffectsScale = 0.62

--[[
	Returns 0 for fully Village, 1 for fully Wilds.

	Clamped smoothstep rather than linear so the transition has no visible
	start or stop as you walk through it.
]]
function AtmosphereConfig.GetBlend(z: number): number
	local half = AtmosphereConfig.BlendStuds * 0.5
	local raw = (AtmosphereConfig.BoundaryZ + half - z) / AtmosphereConfig.BlendStuds
	local t = math.clamp(raw, 0, 1)
	return t * t * (3 - 2 * t)
end

return AtmosphereConfig
