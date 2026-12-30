--!strict
--[[
	GameConfig — global tunables.

	Anything a designer might want to change without reading gameplay code
	belongs here or in a sibling config module. No magic numbers in services.
]]

local GameConfig = {}

GameConfig.Debug = {
	-- Info is the normal signal; Verbose is per-roll / per-hit spam.
	LogInfo = true,
	LogVerbose = false,
}

GameConfig.Data = {
	-- Bump this to start every player on a fresh save. Never reuse an old name
	-- after a destructive schema change.
	StoreName = "PlayerData_v1",

	-- Autosave cadence. Roblox throttles writes per key, so keep this well
	-- above the 6s minimum interval.
	AutosaveInterval = 120,

	-- Retry policy for load/save. Delay is multiplied each attempt.
	MaxRetries = 4,
	RetryBaseDelay = 1,
	RetryBackoff = 2,

	-- A session lock older than this is treated as abandoned (server crashed
	-- without releasing). Must exceed the longest plausible autosave gap, but a
	-- crash keeps everyone on that server out of the game for this long.
	SessionLockTimeout = 300,

	-- Someone who leaves and comes straight back can beat their old server's last
	-- save. Try this many more times, this many seconds apart, before giving up.
	LockRetries = 4,
	LockRetryDelay = 3,

	-- If a profile cannot be loaded after all retries, kick rather than let the
	-- player build progress on an empty profile that would overwrite their real
	-- save. This is the single most important data-safety rule in the game.
	KickOnLoadFailure = true,
	LoadFailureMessage = "Could not load your save data. Please rejoin in a moment — your progress is safe.",
}

GameConfig.Economy = {
	StartingCoins = 100,

}

GameConfig.Progression = {
	MaxLevel = 100,

	-- XP required for level N is Base * (N ^ Exponent). Tuned so early levels
	-- come fast and midgame requires real investment.
	XPBase = 85,
	XPExponent = 1.55,
}

--[[
	Movement. Speeds are studs per second, accelerations studs per second².

	Nothing brakes hard above MaxGround: speed gained from the grapple or a jump
	bleeds off slowly, and jumping again on landing keeps nearly all of it.
]]
GameConfig.Movement = {
	RunSpeed = 28,
	-- Holding Shift multiplies run speed by this.
	SprintMultiplier = 1.4,

	-- Speed eases toward where you push: this many times over per second, but
	-- never harder than the limit. Higher is snappier, lower is heavier.
	GroundResponse = 13,
	GroundLimit = 420,
	StopResponse = 11, -- the same, with no keys held
	StopLimit = 210,
	GroundBleed = 0.55, -- share of the speed above a run lost per second
	FastTurn = 5, -- how quickly direction bends when faster than a run
	LandingGrace = 0.14, -- seconds after landing with no slowing at all

	SlimeDrag = 7, -- how fast speed above a run goes while slimed, on the ground
	SlimeAirDrag = 1, -- and in the air

	AirAcceleration = 95,
	AirDrag = 2,

	CoyoteSeconds = 0.14, -- a jump just after leaving a ledge still counts
	BufferSeconds = 0.16, -- a jump pressed just before landing still counts
	StickDistance = 2.2, -- drops shorter than this are walked down, not fallen

	JumpHeight = 10,
	AirJumpHeight = 11,
	MaxSpeed = 150,

	RespawnSeconds = 6,
}

--[[ The F grapple: hold to reel in, let go to keep everything you gained. ]]
GameConfig.Grapple = {
	Pull = 150, -- acceleration toward the hook
	Gravity = 0.35, -- share of normal gravity while on the rope
	Snap = 40, -- extra speed toward the hook, eased in over SnapSeconds
	SnapSeconds = 0.16,
	Lift = 18, -- upward kick when fired from the ground
	Steer = 45, -- acceleration toward where you are pushing
	MaxSpeed = 125,
	Homing = 1.6, -- how quickly sideways drift fades; 0 would orbit the hook
	MinRope = 9, -- lets go by itself this close to the hook
	PassRope = 26, -- or this close, once flying past it
	ReleaseLift = 10, -- small upward pop on release, for clearing ledges
	MaxSeconds = 6,
}

--[[ Down but not out, with a friend still standing. See HurtService. ]]
GameConfig.Down = {
	Seconds = 12, -- how long you last
	ReviveSeconds = 1.6, -- how long a friend has to stand by you
	Radius = 10, -- and how close
	Health = 0.5, -- share of your health you get up with
	SafeSeconds = 2, -- nothing hurts you just after
	CrawlSpeed = 6,
	GiveUpAfter = 0.7, -- seconds before you may choose to respawn instead
}

GameConfig.Network = {
	-- Token-bucket rate limits per remote, per player. Requests over budget are
	-- dropped silently rather than erroring, so a laggy client is not punished.
	DefaultBurst = 12,
	DefaultRefillPerSecond = 6,

	-- Logged if a single player trips the limiter this many times in a session.
	SuspiciousStrikeThreshold = 25,
}

GameConfig.UI = {
	-- Minimum touch target on mobile, in pixels.
	MinTouchTargetPx = 44,
	DefaultTweenTime = 0.18,
}

return GameConfig
