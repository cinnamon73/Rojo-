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
		Inside the walls, on a dark overcast afternoon. Heavy grey air — the far
		side of the village goes soft and the hills read as silhouettes — but
		the near field stays clear enough to fight in.
	]]
	Village = {
		Name = "Village",
		FogColor = Color3.fromRGB(138, 143, 150),
		FogStart = 45,
		FogEnd = 700,
		Density = 0.38,
		Offset = 0.02,
		Color = Color3.fromRGB(146, 150, 156),
		Decay = Color3.fromRGB(86, 90, 97),
		Glare = 0.03,
		Haze = 1.90,
		OutdoorAmbient = Color3.fromRGB(136, 133, 130),
	} :: Profile,

	--[[
		Beyond the gate. Heavier again than the village so the treeline
		dissolves rather than ends. Still daylight, just a thoroughly grim
		afternoon.

		Whatever you retune this to, FOG MUST NOT HIDE ENEMIES AT ENGAGEMENT
		RANGE. CombatController targets to 95 studs and bows reach 90. An
		earlier dusk profile at Density 0.72 / Offset 0.40 hid everything past
		about 40 studs, which made enemies invisible at both. Offset is the
		dial that pulls fog toward the camera — raising it eats the near field
		fastest, which is why it stays at 0.02 even though Density is high.

		Density 0.54 here was TESTED, not guessed: reference blocks at
		30/60/90/95 studs down the route from the gate, with this profile
		applied to Lighting, all four still clearly readable. Re-run that test
		if you retune. Do not eyeball it.
	]]
	Wilds = {
		Name = "Wilds",
		FogColor = Color3.fromRGB(122, 128, 137),
		FogStart = 38,
		FogEnd = 520,
		Density = 0.54,
		Offset = 0.02,
		Color = Color3.fromRGB(134, 139, 147),
		Decay = Color3.fromRGB(70, 75, 84),
		Glare = 0.05,
		Haze = 2.80,
		OutdoorAmbient = Color3.fromRGB(104, 108, 115),
	} :: Profile,

	-- The lobby island: clear violet dusk, with stars.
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
			ClockTime = 18.25, Brightness = 2, Stars = 3000,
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
