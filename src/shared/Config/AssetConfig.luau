--!strict
--[[
	AssetConfig — every external asset id in one place.

	IDs are deliberately left as 0 rather than filled with plausible-looking
	numbers. A 0 is an obvious "not configured yet"; a wrong id is a silent
	failure that sounds like a bug in the audio system.

	Helpers below return nil for unconfigured ids so callers can no-op cleanly
	instead of spamming "Unable to load asset" into the console.

	To wire real assets: upload them, then paste the ids here. Nothing else in
	the codebase needs to change.
]]

local AssetConfig = {}

--[[ Sound ids by logical name. ]]
AssetConfig.Sounds = {
	Ult = 97158416870072, -- every class's F, in one file from tools/ult_sounds.py: see UltConfig.Sounds
	Hits = 132916796418667, -- hitting and killing, in one file from tools/hit_sounds.py: see KillConfig.Sounds
	ButtonClick = 0,
	ButtonHover = 0,


	Error = 0,

	AttackSwing = 0,
	AttackHit = 0,
	EnemyDeath = 0,
	BossAttack = 0,
	BossDeath = 0,

	QuestComplete = 0,
	LevelUp = 0,
	GlobalAnnounce = 0,
}

--[[
	Image ids. Chrome only.

	Hud<Class> is everything on that class's fight screen, one sheet each from
	tools/hud/sheets, uploaded under the group that owns the game. HudAtlas says what is
	where on them. At 0 that class keeps the plain screen.

	The gear panel artwork and per-slot icons were removed with the inventory
	UI. The uploaded panel asset still exists in the CGS Student Development
	group if it is ever wanted for a class select or shop screen — it is not
	referenced by any code now.
]]
AssetConfig.Images = {
	CoinIcon = 0,
	GemIcon = 0,
	LuckIcon = 0,
	PowerIcon = 0,

	HudScout = 136909125907255,
	HudSheriff = 97414954952037,
	HudGunner = 89461352716145,
	HudWarlock = 107719568045919,
	HudBloodKnight = 107510097703922,
	HudJester = 93541205543189,
	HudZealot = 113448780588933,
}

--[[
	Sounds that ship inside Roblox itself, so they need no upload. Stand-ins:
	the gunshot is the stock explosion played fast. { file, speed, volume }
]]
AssetConfig.Builtin = {
	Shot = { "rbxasset://sounds/impact_explosion_03.mp3", 2.6, 0.32 },
	Blast = { "rbxasset://sounds/impact_explosion_03.mp3", 1.1, 0.6 },
	Spit = { "rbxasset://sounds/action_jump.mp3", 0.55, 0.5 },
	Splat = { "rbxasset://sounds/impact_water.mp3", 1.5, 0.45 },
	SkullCast = { "rbxasset://sounds/action_swim.mp3", 0.7, 0.5 },
	SkullBreak = { "rbxasset://sounds/impact_explosion_03.mp3", 2.1, 0.4 },
	Leap = { "rbxasset://sounds/action_jump.mp3", 0.45, 0.6 },
	Thud = { "rbxasset://sounds/action_jump_land.mp3", 0.6, 0.7 },
	Launch = { "rbxasset://sounds/impact_explosion_03.mp3", 1.7, 0.5 },
	Slam = { "rbxasset://sounds/impact_explosion_03.mp3", 0.6, 1 },
	Swing = { "rbxasset://sounds/action_swim.mp3", 2.1, 0.7 },
	Wind = { "rbxasset://sounds/action_falling.ogg", 0.8, 0 },
	Step = { "rbxasset://sounds/action_jump_land.mp3", 0.4, 0.7 },
	Roar = { "rbxasset://sounds/uuhhh.mp3", 0.32, 1.4 },
	Grapple = { "rbxasset://sounds/action_jump.mp3", 1.7, 0.45 },
	Cast = { "rbxasset://sounds/action_jump.mp3", 0.8, 0.35 },
	Zap = { "rbxasset://sounds/impact_explosion_03.mp3", 3.6, 0.3 },
	Ability = { "rbxasset://sounds/action_get_up.mp3", 1.25, 0.7 },
	Reload = { "rbxasset://sounds/action_jump_land.mp3", 1.9, 0.5 },
	Crystal = { "rbxasset://sounds/volume_slider.ogg", 1.9, 0.35 },
	LevelUp = { "rbxasset://sounds/action_get_up.mp3", 0.9, 0.7 },
	Pick = { "rbxasset://sounds/action_get_up.mp3", 1.6, 0.4 },
} :: { [string]: { any } }

AssetConfig.Volume = {
	UI = 0.4,
	Reveal = 0.6,
	Combat = 0.5,
	Ambient = 0.25,
}

--[[
	Resolves a sound name to a content string, or nil when unconfigured.
	Callers should treat nil as "play nothing".
]]
function AssetConfig.GetSound(name: string): string?
	local id = AssetConfig.Sounds[name]
	if type(id) ~= "number" or id <= 0 then
		return nil
	end
	return "rbxassetid://" .. tostring(id)
end

--[[ Reveal sound for a rarity's SoundTier, or nil. ]]
function AssetConfig.GetRevealSound(tier: number): string?
	return AssetConfig.GetSound("Reveal" .. tostring(math.clamp(tier, 1, 6)))
end

--[[ Resolves an image name to a content string, or nil when unconfigured. ]]
function AssetConfig.GetImage(name: string): string?
	local id = AssetConfig.Images[name]
	if type(id) ~= "number" or id <= 0 then
		return nil
	end
	return "rbxassetid://" .. tostring(id)
end

--[[ Names of every asset still left at 0. Printed once at startup. ]]
function AssetConfig.GetUnconfigured(): { string }
	local missing = {}

	for name, id in pairs(AssetConfig.Sounds) do
		if type(id) == "number" and id <= 0 then
			table.insert(missing, "Sounds." .. name)
		end
	end

	for name, id in pairs(AssetConfig.Images) do
		if type(id) == "number" and id <= 0 then
			table.insert(missing, "Images." .. name)
		end
	end

	table.sort(missing)
	return missing
end

return AssetConfig
