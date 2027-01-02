--!strict
--[[
	Remotes — the single source of truth for the client/server wire contract.

	Every remote in the game is declared here with its kind and a description of
	what it does. The server builds the actual instances at runtime from this
	manifest; the client only ever looks them up by name. Adding a remote means
	adding one entry here, not hunting for where instances get created.

	The folder is built at RUNTIME rather than checked into the Rojo tree on
	purpose: Rojo manages ReplicatedStorage's children, so a checked-in Remotes
	folder would be torn down and rebuilt on every sync while a server is live.

	Direction is documented, not enforced by the engine — a RemoteEvent is
	bidirectional. Treat "C->S" as "the server must validate everything here".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

export type RemoteKind = "Event" | "Function" | "Unreliable"

export type RemoteDefinition = {
	Kind: RemoteKind,
	Direction: string,
	Description: string,
	-- Per-player token bucket. nil falls back to GameConfig.Network defaults.
	Burst: number?,
	RefillPerSecond: number?,
}

local Remotes = {}

Remotes.FolderName = "Remotes"

Remotes.Definitions = {
	--========================================================================
	-- Server -> Client (pushes; the client never validates these)
	--========================================================================

	ProfileUpdated = {
		Kind = "Event" :: RemoteKind,
		Direction = "S->C",
		Description = "Pushes a replicated view of the player's profile. Sent on load and after any authoritative change.",
	},

	Notify = {
		Kind = "Event" :: RemoteKind,
		Direction = "S->C",
		Description = "Transient toast for this player: errors, rewards, quest completions.",
	},

	GlobalAnnounce = {
		Kind = "Event" :: RemoteKind,
		Direction = "S->C",
		Description = "Server-wide banner for exceptionally rare drops and boss kills.",
	},

	LoadoutUpdated = {
		Kind = "Event" :: RemoteKind,
		Direction = "S->C",
		Description = "This player's guns, powers, upgrades and pending card offer for the current run.",
	},

	FXEvent = {
		Kind = "Event" :: RemoteKind,
		Direction = "S->C",
		Description = "Presentation bus: other players' shots and ropes, explosions, spells. Tiny payloads; every client renders the effect locally so strike frames are smooth instead of replicated at network rate.",
	},

	EnemyMoved = {
		Kind = "Unreliable" :: RemoteKind,
		Direction = "S->C",
		Description = "Packed positions of the horde, 10 a second. Format in Modules/EnemyNet.",
	},

	EnemyEvents = {
		Kind = "Event" :: RemoteKind,
		Direction = "S->C",
		Description = "Batched spawns, deaths, swings, hits and crystals. Format in Modules/EnemyNet.",
	},

	EnemySync = {
		Kind = "Event" :: RemoteKind,
		Direction = "C->S",
		Description = "A client is ready to draw the horde; the server answers with everything alive.",
		Burst = 2,
		RefillPerSecond = 0.2,
	},

	CombatEvent = {
		Kind = "Event" :: RemoteKind,
		Direction = "S->C",
		Description = "Damage numbers, team combos, and where a blow to this player came from. Presentation only — the damage is already applied server-side.",
	},

	--========================================================================
	-- Client -> Server (every one of these is untrusted input)
	--========================================================================

	SettingsRequest = {
		Kind = "Event" :: RemoteKind,
		Direction = "C->S",
		Description = "Persists a client setting change (volumes, reduced effects, damage numbers).",
	},

	FireRequest = {
		Kind = "Event" :: RemoteKind,
		Direction = "C->S",
		Description = "Every shot of the last twentieth of a second, from all guns: which gun, what it hit, where the bullets ended. Server checks each one for fire rate, ammo and range, then rolls the damage itself.",
		Burst = 40,
		RefillPerSecond = 40,
	},

	ReloadRequest = {
		Kind = "Event" :: RemoteKind,
		Direction = "C->S",
		Description = "Reloads every gun that is not full. Empty guns reload by themselves.",
		Burst = 6,
		RefillPerSecond = 4,
	},

	PickRequest = {
		Kind = "Event" :: RemoteKind,
		Direction = "C->S",
		Description = "Takes one of the offered cards, by index.",
		Burst = 5,
		RefillPerSecond = 3,
	},

	ClassRequest = {
		Kind = "Event" :: RemoteKind,
		Direction = "C->S",
		Description = "Picks a class, by id. In the lobby as often as you like; in a run only while you have none.",
		Burst = 4,
		RefillPerSecond = 2,
	},

	DifficultyRequest = {
		Kind = "Event" :: RemoteKind,
		Direction = "C->S",
		Description = "Votes for how hard the next run is, by id. Only in the lobby.",
		Burst = 6,
		RefillPerSecond = 3,
	},

	AbilityRequest = {
		Kind = "Event" :: RemoteKind,
		Direction = "C->S",
		Description = "Uses the class's F ability. Server checks its cooldown. The Zealot's sends Dive, Steer and Land after it, with where. The Scout's grapple does not come this way.",
		Burst = 12, -- a Sunfall is up to ten of them
		RefillPerSecond = 4,
	},

	GiveUpRequest = {
		Kind = "Event" :: RemoteKind,
		Direction = "C->S",
		Description = "A downed player would rather respawn than wait for a friend. Ignored unless they are down.",
		Burst = 3,
		RefillPerSecond = 1,
	},

	GrappleRequest = {
		Kind = "Event" :: RemoteKind,
		Direction = "C->S",
		Description = "Hook position, or nil on release. Cosmetic: relayed so other players see the rope.",
		Burst = 12,
		RefillPerSecond = 6,
	},

	HatchRequest = {
		Kind = "Function" :: RemoteKind,
		Direction = "C->S",
		Description = "Buys and opens an egg, by id, and how many: 1, or 3 with the gamepass. The server takes the coins, rolls, and answers with what hatched.",
		Burst = 3,
		RefillPerSecond = 1,
	},

	PetScrap = {
		Kind = "Event" :: RemoteKind,
		Direction = "C->S",
		Description = "Takes a pet apart for coins: its id, and true for every copy or false for one. Only in the lobby.",
		Burst = 5,
		RefillPerSecond = 3,
	},

	PetRequest = {
		Kind = "Event" :: RemoteKind,
		Direction = "C->S",
		Description = "Takes a pet along or leaves it behind, by id, or PetConfig.PickBest or PickNone. Only in the lobby.",
		Burst = 8,
		RefillPerSecond = 4,
	},

	ShopRequest = {
		Kind = "Function" :: RemoteKind,
		Direction = "C->S",
		Description = "Everything in ShopService: what to do (Buy, Deal, Use, Wear, Claim, Spin), and the id or number of what to do it to. Robux goes through MarketplaceService instead.",
		Burst = 6,
		RefillPerSecond = 3,
	},

	ZoneTravelRequest = {
		Kind = "Function" :: RemoteKind,
		Direction = "C->S",
		Description = "Requests travel to a zone. Server re-checks the unlock requirements every time.",
		Burst = 4,
		RefillPerSecond = 1,
	},
} :: { [string]: RemoteDefinition }

--[[
	Creates the remote instances. Server only, idempotent — safe to call twice,
	and safe if another script already built the folder.
]]
function Remotes.Build(): Folder
	assert(RunService:IsServer(), "Remotes.Build must be called on the server")

	local folder = ReplicatedStorage:FindFirstChild(Remotes.FolderName)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = Remotes.FolderName
		folder.Parent = ReplicatedStorage
	end

	for name, definition in pairs(Remotes.Definitions) do
		local existing = folder:FindFirstChild(name)
		local expectedClass = if definition.Kind == "Function"
			then "RemoteFunction"
			elseif definition.Kind == "Unreliable" then "UnreliableRemoteEvent"
			else "RemoteEvent"

		if existing and not existing:IsA(expectedClass) then
			existing:Destroy()
			existing = nil
		end

		if not existing then
			local remote = Instance.new(expectedClass)
			remote.Name = name
			remote.Parent = folder
		end
	end

	return folder :: Folder
end

--[[
	Looks up a remote by name.

	On the client this yields until the instance replicates, so callers do not
	need their own WaitForChild dance. On the server it asserts, because a
	missing remote there means Build() was never run.
]]
function Remotes.Get(name: string): RemoteEvent | RemoteFunction
	local definition = Remotes.Definitions[name]
	assert(definition, string.format("Remotes: unknown remote '%s'", name))

	local folder: Instance?
	if RunService:IsServer() then
		folder = ReplicatedStorage:FindFirstChild(Remotes.FolderName)
		assert(folder, "Remotes: folder missing — call Remotes.Build() during server startup")
	else
		folder = ReplicatedStorage:WaitForChild(Remotes.FolderName, 30)
		assert(folder, "Remotes: folder never replicated to the client")
	end

	local remote = (folder :: Folder):WaitForChild(name, 30)
	assert(remote, string.format("Remotes: '%s' never replicated", name))

	return remote :: any
end

return Remotes
