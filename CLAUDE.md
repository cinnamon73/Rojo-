# RNG: ARMORY — project context

Read this before making changes. It is written for Claude Code instances
working on this repo, and there are **two of us** — one per collaborator.
Coordination rules are at the bottom and they matter more than anything else
here.

## The direction, and how to treat it

**Medieval co-op wave survival / village defense.** Hold a walled village
against waves coming up the road from the wilds beyond the gate.

**This is not a locked design, and you must not treat it as one.** The project
began as an RNG equipment RPG and much of what exists was built for that shape.
The direction changed. It may change again.

Working rules, in priority order:

1. **Build what is asked for.** Not the adjacent thing you think would be
   better, and not a larger version of it.
2. **Keep what already works.** Preserve existing systems and geometry unless
   told explicitly to change or remove them.
3. **Adapt rather than rebuild.** A new feature means the smallest set of
   changes that makes it work while everything else keeps running. Do not tear
   down large parts of the game to accommodate an addition.
4. **The latest instruction wins.** When a new decision contradicts something
   written here, the new decision is right and this document is stale — update
   it.
5. **Small design calls are yours.** Quality, flow, performance, visuals,
   organisation. Suggest bigger ideas; do not implement them unasked.
6. **Keep the docs honest.** README, ROADMAP and this file are expected to
   change as the game does. They describe the current state, not a spec.

### What the pivot means for existing systems

Nothing below is decided. Recorded so neither instance assumes:

- **Rolling is GONE.** Both collaborators decided to remove it rather than
  demote it. RNGService, MultiplierConfig, RarityConfig, ItemConfig,
  ItemInstance, ModifierConfig, EquipmentService and the four roll/gear
  controllers are deleted. Do not reintroduce them — if a reward economy is
  wanted, design one for waves rather than restoring the old one.
- **Zone travel and zone gates** may not survive at all.
- **The village** has no defensive positions designed as such yet — the
  wall-walk exists, but nothing is placed for players to hold.
- **`EnemyService` already suits waves.** It is attribute-driven, so wave
  spawning is a change to *when* it spawns, not *how*.

## How code reaches the game

Two independent channels. Know which one you are using.

| Channel | Covers | How |
|---|---|---|
| **Rojo** | `ReplicatedStorage`, `ServerScriptService`, `StarterPlayerScripts` | Edit files in `src/`. `rojo serve` pushes to Studio. |
| **Studio MCP** | Everything else — `Workspace` geometry, live inspection, running Luau | `mcp__Roblox_Studio__*` tools against the live session |

**Rojo is authoritative for `src/`.** Anything you write into those three
services *inside Studio* gets overwritten on the next sync. Put Luau in `src/`.

**Workspace is NOT managed by Rojo, and it is NOT delivered by the repo.** This
is a **Team Create cloud place**. Both collaborators edit the same live
`Workspace` and see each other's changes immediately. Roblox holds the version
history — recoverable from the Creator Dashboard or File → Open from Roblox.
**That is the first resort if the world gets destroyed.**

`RNGArmory.rbxl` is a **backup snapshot**, not the source of truth. Refresh it
before anything destructive, around large structural jobs, and at milestones —
not after every change. File → **Download a Copy**, overwrite, commit. Binary:
restores perfectly, does not diff, cannot be merged.

[`tools/BuildWorld.luau`](tools/BuildWorld.luau) is legacy and would destroy the
current world. [`tools/RestoreGround.luau`](tools/RestoreGround.luau) only adds
missing floors and never wipes.

## The world as it stands

`Workspace.World` holds `Village` (9,758 parts) and `StarterZone` (4,498).
14,256 parts and 227 light sources in total; terrain is ~489,000 voxel cells.

**The fortifications were rebuilt from scratch for players to fight from**
(2,789 parts): 62 curtain bays with the walk at `y = 28.8` and merlons to
`34.4`, 9 drum towers open through at walk level, a twin-tower gatehouse, and
**7 stair flights** up from inside the village. The circuit is continuous — a
`Tower_WalkFloor` carries the walk through every tower, so the full 1,907-stud
perimeter is runnable.

**The wall geometry is stored on the Village folder, not derived.** `_WallLine`
(62 ordered joints), `_WallTowers` (9 centres), `_WallGate`. Anything attaching
to the wall must read them. Two warnings from experience: these StringValues
have been reverted by the other session mid-task, so **re-check `_WallTowers`
actually holds corrected values before trusting it**, and the wall is a *curve* —
treating it as a circle or a rectangle has broken geometry repeatedly.

**Ground is voxel Terrain everywhere, and so are the roads.** The old
`Ground_Pasture` Part disc and the 763-part `Paths` folder are both gone. Roads
are `Cobblestone` painted into terrain, dirt lanes `Sandstone`/`Ground`. That
makes z-fighting structurally impossible — there is no second surface.

Village terrain is **dead flat at `y = 0.10`** under every part that meets the
ground, held by a mask built from their real footprints. Hills only in the open
ring between town and curtain wall. **Rebuild that mask from live geometry
before re-sculpting**, or buildings end up on hillsides.

**`_PathRoutes` and `_PathMask` on the Village folder are the only record of the
road network.** The tiles they generated are deleted. Do not remove them.
Format is `kind|width|name|x,z;x,z;...`, `C` cobbled and `D` dirt — and the
`Market` entry is stored with **width 0**, which silently paints nothing unless
you substitute a real width.

**Zone 1 is complete.** Terrain landforms, a route network (nothing steeper than
26°), goblin camps and watchtowers, a scarred battlefield with trench works, a
slime pond, the boss arena, the Zone 2 gate, forest by chapter, and torch-post
lighting along the routes.

## Classes replaced equipment

A player's power is one string: `profile.Class`. There is no inventory, no
equipment slots, no rarity and no item instances. A class IS the loadout.

`ClassConfig` holds eight definitions — stats, weapon archetype and tint, one
ability, and an unlock gate. `ClassService` owns selection and pushes stats onto
the character. Anything that used to ask "what is this player wearing?" now asks
`ClassService.GetStats(profile)`, which returns the same shaped table
`EquipmentService.GetAggregateStats` did, so `CombatService`'s damage roll was
left alone.

| Tier | Classes |
|---|---|
| 1 | Archer, Swordsman |
| 2 | Berserker, Musketeer, Assassin |
| 3 | Paladin, Necromancer |
| Paid | King (gamepass) |

**There is no levelling and no unlock ladder.** Tiers are labels describing
complexity; every class is free except the King. Kills pay coins only —
`Progression`'s XP functions still exist but nothing calls them, and the HUD
shows a single coins pill.

**JOINING IS A MENU, AND SPAWNING IS EXPLICIT.** `ClassService.Start` sets
`Players.CharacterAutoLoads = false`. A joining player gets no character; the
client shows the full-screen class menu (banner + mannequin per class) and the
first `ClassSelectRequest` is what calls `LoadCharacter`. Consequences that
will bite anyone who forgets:

- **Nothing spawns players except ClassService.** A test script that waits for
  `player.Character` after join will wait forever unless a class is picked.
- **Respawn is manual too.** Auto-load off disables automatic respawn;
  ClassService's `Died` hook reinstates it (same class, no menu, 5s delay).
  Remove that hook and every death is permanent.

Things worth knowing before editing any of it:

- **Selection applies on the NEXT spawn**, never immediately. Re-statting a live
  character mid-wave desyncs its health bar, and swapping to Berserker to dodge
  a killing blow would be free.
- **`ApplyToCharacter` preserves the health RATIO.** Setting Health to MaxHealth
  on a stat refresh would be a free full heal — an exploit during a wave.
- **`ClassService.OwnsGamepass` returns false while unconfigured**, so King is
  unreachable until `MonetizationConfig` has real ids. That is correct, not a
  bug: an unconfigured pass should lock a class, not hand it out.
- **`ClassConfig.IsUnlocked(definition, ownsGamepass)`** — two arguments now.
  The old profile/level parameter is gone with the unlock ladder.
- **`CharacterService` does not know classes exist.** It fires `CharacterReady`
  and `ClassService` listens. Going the other way closes a require cycle,
  because `ClassService` already depends on `CharacterService`.
- **Weapon appearance comes from the class.** `WeaponModels.Build` now takes
  `(archetype, colour, material, name)` rather than an item instance.
- **Balance is unproven.** The numbers in `ClassConfig` have never been played.
  One deliberate departure from the brief is recorded in its header: Berserker's
  undying is on a 45s cooldown, not the "medium" it was specified as, because
  10s of immortality on a medium timer is over 50% uptime.

Abilities **are implemented**: `AbilityService` handles all eight and
`AbilityController` is the client half. (This paragraph said the opposite until
21 Aug; the service had been built and the note never updated.) They have no
animation of their own yet.

## The enemy spawn contract

This matters more than it looks: it is the only link between world geometry and
the combat system, and it is entirely attribute-driven.

`EnemyService.populate()` walks **every descendant of `Workspace.World`** and
picks up any `BasePart` carrying an `EnemyId` string attribute. Nothing is
matched by name, and no folder path is hardcoded.

| Attribute | Meaning |
|---|---|
| `EnemyId` | Required, string. Must match an id in `EnemyConfig`. |
| `MaxAlive` | How many live at this marker at once. Defaults to `2`. |
| `Radius` | Scatter radius around the marker. |

Three consequences:

- **Deleting and rebuilding a zone breaks nothing**, provided new markers carry
  the same attributes.
- **Wave spawning is a change to *when*, not *how*.** The discovery mechanism
  already does what a wave system needs.
- **A marker with a typo'd `EnemyId` fails silently.** `EnemyConfig.Get`
  returns nil and the marker is skipped with no warning.

Defined ids: `Slime`, `Goblin`, `Wolf`, `GoblinWarrior`, `EliteGoblin`,
`Skeleton`, `GoblinKing`. The boss marker is `BossSpawn` and carries `BossId`.

## Articulated enemies

**Three of the seven are articulated: `Goblin`, `Skeleton` and `Wolf`.** The
other four — `Slime`, `GoblinWarrior`, `EliteGoblin`, `GoblinKing` — are still
the original bodies welded rigidly to the root and **cannot move at all**. The
wolf conversion took the largest single group (15 alive) out of that list, but
around a third of what is alive is still static, so "the animations don't work"
is usually someone standing next to a slime.

**A QUADRUPED SHARES NOTHING WITH THE BIPED SETS**, and the wolf is the proof.
Not the joint names, not the gait, not the attack, not even the flinch. Its
legs are `LegFL_`/`LegFR_`/`LegBL_`/`LegBR_`, its spine is `Backbone`, its head
is `Skull` — deliberately, because `EnemyAnimation.Get` falls back to the
GOBLIN's set for an unrecognised rig, and had it reused `ShoulderL`/`HipL`/
`Spine` that fallback would have driven a four-legged animal with a two-legged
walk cycle. Its flinch is its own for the same reason: the shared one drives
`Waist`, `Spine` and `ShoulderL`, so on this rig it would have silently done
nothing, which reads as the hit failing to register rather than as a bug.

An enemy opts in with a `Rig` name in `EnemyConfig.Appearance`:

| Piece | Where | Notes |
|---|---|---|
| Body | `EnemyRigs.Build<Name>` | Motor6D chains; every joint stores its `RestC0` |
| Poses | `EnemyAnimation.Sets.<Name>` | Idle, Walk, Attack, Flinch, and the two timing numbers |
| Dispatch | `EnemyService.RIG_BUILDERS` | one line per rig |
| Playback | `EnemyAnimationController` | client-side, reads `Rig` off the model |

`EnemyAnimation.Get(rigName)` returns a set, falling back to the goblin's for an
unknown name. The top-level `EnemyAnimation.Idle/Walk/Attack` are still the
goblin's, so older callers are unaffected.

**RIGS SHARE JOINT NAMES BUT NOT POSES, AND THIS IS NOT OPTIONAL.** The goblin's
club hangs point-DOWN from its fist; the skeleton's sword is held point-UP. That
inverts the weapon relative to the hand, so the exact shoulder arc that raises
the club in front throws the sword back over the shoulder. Measured while
driving the skeleton with the goblin's swing: the blade finished **1.06 studs
behind the skull, 143° from vertical**. Before writing a new rig's attack, check
which way its weapon points out of the hand.

**Damage is timed per rig**, as `AttackDuration * AttackImpactPhase` read from
that rig's own set, so the blow lands when the weapon arrives rather than when
the swing starts — goblin 0.525s into a 1.05s overhead chop, skeleton 0.529s
into a 1.15s slash, wolf 0.462s into a 1.05s lunge, on the snap of the jaw. The
server re-checks everything at impact (enemy alive, player alive, still in
range), so backing off mid-swing dodges the blow. Both sides read the same two
numbers; if they ever live in two places they drift and the hit stops matching
the picture.

**VERIFYING THAT TIMING NEEDS AN ISOLATED ATTACKER.** Inferring it from the
player's health while standing in a camp is worthless: readings of 0.03s and
0.27s were really other creatures landing blows, and a welded enemy hits the
INSTANT it swings because it has no animation to wait for. Two things fix it —
accept a sample only when exactly one attacker swung in the second before the
damage, and lure one enemy into open ground first. Wolves leash 110 studs from
their marker, which is enough to pull one clear of the pack. Done that way the
wolf measured 0.449–0.468s across five clean samples against 0.462s predicted.

**Nothing animates beyond 220 studs** (`ANIMATE_DISTANCE`). Posing ~18 joints
per enemy per frame is not worth spending on something a few pixels wide. The
village spawn is ~500 studs from the nearest articulated enemy, so from spawn
the whole world looks frozen — that is the gate working, not a bug.

**A RIG MUST BE COLLECTED WITH RETRIES, NEVER ONCE.** StreamingEnabled delivers
a `Model` first and its parts over the following frames. The controller
originally tried to assemble a rig a single frame after the model appeared and
silently dropped it if the body had not arrived — no retry. Whether an enemy
animated was therefore **a race against the network**, which presents as *"some
skeletons animate and some don't"*.

It is a nasty one to read, because inspecting a broken rig afterwards shows
nothing wrong: by the time you look, the body HAS arrived. Measured: 5
skeletons at 19–48 studs, 101 parts and 100 joints each, all static — and all
5 animating the instant a fresh collection pass ran. `EnemyAnimationController`
now keeps a `pending` queue and retries every 0.2s until a rig assembles,
giving up after 30s.

**"Some but not all" demands per-instance measurement, not a sample.** An
earlier check teleported to one group, found 9 of 9 goblins animating, and
concluded the system worked — but those had already finished streaming. The
bug only shows if you enumerate *every* rig in range and report each one.

**A rig that fails to build degrades, it does not throw.** A `Rig` name missing
from `RIG_BUILDERS` falls through to the welded placeholder. That matters
between the two sessions: a checkout lacking a builder produces blocky enemies
rather than taking the whole spawn pass down.

## Terrain, geometry and testing lessons

### The rigs have NO Motor6Ds

Measured live, 19 Aug: player characters here use the **AnimationConstraint**
joint system. Every joint (RightShoulder, Waist, ...) is an AnimationConstraint
in the same part, with the same name, exposing C0/C1/Transform as CFrames —
but **C0/C1 are read-only** (derived from its attachments; TweenService refuses
them). To pose a joint procedurally, write **Attachment0.CFrame** — that is the
writable equivalent of Motor6D C0, and the Animator never touches it (it writes
Transform), so poses layer over walk animations.

Anything that assumes `IsA("Motor6D")` finds ZERO joints and fails silently —
that exact assumption kept the swing body-animation invisibly dead through
three rounds of "still boring" reports while every log said healthy. See
FXController.jointRef for the working adapter. Server-built enemy/minion rigs
are unaffected (hand-welded parts, no Animator).

### Posing enemy rigs

These are Motor6D rigs, so they *are* posed by writing `C0` — but always as an
offset from the stored rest, `joint.C0 = RestC0 * CFrame.Angles(...)`, never
compounding onto the live `C0`, which drifts within seconds.

- **Solve poses by measurement, in a live preview.** Every angle in
  `EnemyAnimation` was found by sweeping a joint and recording where the weapon
  actually ended up. Guessed angles have been wrong every single time.
- **INDEPENDENT AXIS SWEEPS DO NOT COMPOSE.** Rotations multiply, so the pose
  you get from combining three separately-measured angles is not the sum of
  their effects. Sweep to find *which axis does what*, then grid-search whole
  candidate poses for the frame you actually want. The skeleton's slash impact
  came from testing 108 complete poses.
- **A blade is laid flat by ROLL, not pitch.** Pitching the wrist (`X`) never
  got the sword past 57° from vertical; the roll axis (`WristR` `Z`) takes it
  to 89° at `-90`. A whole pass was lost before sweeping all three axes and
  reading which one moved the blade tilt.
- **Weapon geometry is built pointing one way and turned by the grip.** The
  skeleton's sword is built hanging DOWN the grip's local `-Y`; a 159° X in the
  grip's `C0` is what stands it up. A consequence that will catch you: after
  that flip, a POSITIVE local Y offset travels DOWNWARD in the world, which is
  why its pommel offset is positive and its guard negative.
- **Roll the weapon about the grip's own axis, and check it.** The skeleton's
  blade shipped edge-on in an early pass — flats facing fore and aft instead of
  left and right. Alignment of the blade's wide axis with fore/aft measured
  `0.00` before the fix and `1.00` after a 90° roll. Rolling about the grip's
  own Y leaves the blade axis untouched, so a finger wrap derived from that axis
  survives it.
- **A hilt must sit ON the fist.** Give the grip no translation so it centres on
  the palm, and place guard and pommel from the hand's own half-height. A
  hand-tuned offset left 0.16 studs of bare leather between fist and guard —
  over half a hand's height — and the sword read as floating beside the hand.
- **Fingers must cross the weapon, not point past it.** Straight forward-pointing
  fingers leave the grip passing through an unbroken block and nothing appears to
  hold it. Derive the wrap directions from the grip's own axis; the hand is
  rotated by the whole arm chain, so world-axis guesses are meaningless — the
  same trap as measuring a rotated building's footprint on world axes.
- **Give the joint chain time to settle before reading positions.** One sweep
  reported the sword tip barely moving across a full 360° of shoulder because it
  sampled too soon. Prove your wait is long enough — pose a joint hard, read
  immediately, read again after a beat, and compare — before trusting a sweep.
- **A leg's lift must be measured against the leg carrying the weight**, not
  against the ground. That is the honest question — does this foot clear the
  planted one — but it means front and rear have to be tuned TOGETHER, because
  raising one lowers the other's reading. Fixing the wolf's rear alone swung it
  to 0.77 rear against 0.20 front; searching the pair together gave 0.44 and
  0.49, which is the symmetry a trot should have.
- **A hock is not a knee reversed.** It looks like it bends the opposite way to
  a front knee, so the wolf's rear knee was driven positive — but the sweep says
  positive EXTENDS the rear leg (lowest paw at +25) and negative lifts it. The
  rear feet skimmed the ground at 0.22 studs until both knees folded negative.
- **Four paws will not land level by luck.** A quadruped's rear legs are built
  longer than its front, so some joint has to give. Sweeping the rear knee alone
  ran to the end of its range still 0.07 studs out; searching rear shoulder and
  knee together landed all four within 0.001.
- **Seat a model on the thing that touches the ground.** Seating the wolf by its
  bounding box left the paws 0.185 studs in the air, because the lowest point of
  the box was the tail. Same trap as the floating-parts test: measure the piece
  that is supposed to be in contact.

### Live-testing the game from the Studio command bar

Hard-won, all three verified this session:

- **The command bar has its OWN module cache.** `require`ing a server module
  from it during Play gives a FRESH instance whose internal state is empty —
  DataService.Get returns nil for loaded players, Select fails with
  ProfileNotLoaded. To exercise real systems, fire the real remotes from the
  CLIENT context instead: `Remotes.X:InvokeServer(...)` goes through NetGuard
  into the server's actual module instances.
- **The client/server toggle** (the monitor icon beside Stop) switches which
  context the command bar executes in. The Output's "All Contexts" dropdown is
  only a display filter.
- **An effect that exists is not an effect that reads.** Part-count polling
  proved VFX spawning and replicating while four consecutive screenshots showed
  nothing: 0.28-0.45s lifetimes are sub-perceptual in normal play. When
  something "does not work" visually, first check whether it is absent or
  merely too fast — the fixes are entirely different. A full sword swing is
  ~1.1s; play one at a third speed when judging its *shape*.
- **ROBLOX CACHES A MODULE'S COMPILE ERROR FOR THE WHOLE SESSION.** Once a
  module fails to compile, every later `require` in that Edit session returns
  the same stale failure — even after Rojo has repaired the source. One syntax
  error made six healthy modules report as broken long after the fix landed,
  and it reads exactly like real breakage. To see the truth: require a
  `:Clone()` (fresh compile), or press Play, which gets a clean module cache.
- **NEVER SET `workspace.CurrentCamera.CameraType = Scriptable`.** It takes the
  viewport away from the user entirely — their camera simply stops responding —
  and every scripted screenshot that re-asserts it fights them again. It is not
  obviously a script doing it, so it reads as Studio being broken. If a
  particular angle is needed, ask the user to point the camera, or move the
  *subject*. Leave the camera on `Fixed`.
- **Rojo's file watcher can silently miss a file.** Twice in one session the
  live tree sat stale while the source on disk was correct, which presents as
  "my edit did nothing". `touch` the file to force a re-push, and verify by
  searching the live `Source` for a marker string rather than trusting that a
  save propagated.


Every one of these cost real bugs. Several cost the same bug twice.

### Terrain

- **Occupancy is measured from the voxel CENTRE, not its bottom.**
  `occ = (h - voxelCentreY) / 4` puts the surface at `h`. The intuitive
  `(h - voxelBottom) / 4` puts it **exactly 2 studs too high, everywhere** —
  and because the error is uniform the terrain still looks plausible. It was
  only caught when village parts pinned at `y = 0.10` came out floating.
  Calibrate against a test strip rather than reasoning about it.
- **Raycasts do not see voxels written earlier in the same script.** Verify
  terrain in a *separate* call or every probe reports the pre-write state. This
  produced two phantom bug reports, including 41 imaginary holes.
- **Repeated carve passes drift.** Sampling "the surrounding ground" as a
  reference re-reads terrain a previous pass already lowered, so each run digs
  deeper. Derive carve depths from a deterministic height function, not from
  the current surface.
- **Only `Grass` and `LeafyGrass` grow blades.** Painting either under paving or
  against a wall pushes grass through it. Anywhere people walk is painted bare
  on purpose.
- **Terrain is not a `Part`** — it cannot be `Anchored` or `CastShadow`, the
  sole exception to that rule. **`Terrain.WaterColor` is global**, so terrain
  water cannot be slime-green in one place and blue in another.
- **A liquid surface should be a flat plane wider than its basin.** Let the
  terrain contour occlude it — that gives an organic shoreline for free. Do not
  try to match the outline with the part.

### Geometry

- **Pitched roofs — and stair rails, and every other sloped slab.** A slab at
  `z = s * run/2` takes rotation `s * pitch`, not `-s * pitch`.
  `CFrame.Angles(φ,0,0)` maps local Z to `(0, -sin φ, cos φ)`. Built off
  `CFrame.lookAt(p, p + ascentDirection)`, a rail wants **`+pitch`**. All eight
  stair rails went in inverted and crossed their own flights like an X — and it
  only showed from a 3/4 view, not from the side.
- **A long assembly following the curtain wall must be built on the wall's arc
  length, not on a chord.** Each stair flight is 57 studs; built along one
  segment's direction it splayed up to 12 studs away from the wall it was
  supposed to hug. Walk `_WallLine` by arc length and take the position and
  frame from the line at each step. Rebuilt that way the centreline holds to
  0.22 studs.
- **A polyline's tangent jumps at every joint — smooth it.** Taking the raw
  segment tangent gave a **15.6° yaw jump between two consecutive treads**, and
  the advance along the flight collapsed from 2.6 studs to 0.18, bunching the
  steps into a visible kink. Average the tangent over a window
  (`(posAt(s+9) - posAt(s-9)).Unit`) and the worst jump falls to 1.34°.
- **Rails, newels and copings belong OUTSIDE the walking strip.** Put them at
  `inset + width/2 + thickness/2`, never inside the tread width — a rail set
  1.6 studs into a 7-stud stair leaves 5.4, and a newel dropped on the
  centreline blocks the entrance outright. Also remember **the curtain's own
  plinth projects inward** and ate the inner 1.8 studs of the lower steps.
- **Alternating colours across many small parts reads as a glitch.** Twenty
  steps cycling four greys looked like corduroy / z-fighting. One stone colour
  with a thin lighter nosing on each tread reads as masonry.
- **A building's footprint must be measured in ITS OWN rotated frame.** Every
  Town building sits at a yaw between −145° and +135°. Taking world-axis
  extents of a rotated box gives its bounding box, not its size: the Tavern's
  44 × 32 ground wall measures 53.7 × 53.7 that way, and a plinth built to
  that is a terrace the building sits in the middle of. Take the size and the
  rotation from the wall part itself.
- **Cylinders lie along local X.** A `Cylinder` needs a 90° roll about Z to
  stand upright. This is also how you make a flat disc.
- **Recovering a yaw from a LookVector is `atan2(-L.X, -L.Z)`**, not
  `atan2(L.X, L.Z)`. **For a part whose LENGTH runs along local X, spanning two
  points, the yaw is `atan2(-dz, dx)`.** Getting this wrong has now spun a
  building backwards twice and thrown a gateway lintel out sideways once.
- **Build assemblies as chains, not from a common origin.** Place each piece
  from the endpoint of the one it attaches to. Rotating a part moves its ends,
  so offsets guessed before the rotation never meet after it.
- **Rings of blocks on an arc need a depth stagger.** Voussoirs rotated about Z
  keep their faces parallel, so every block lands on one plane and they z-fight
  however narrow you make them. Size from measured neighbour spacing AND offset
  alternate blocks along their own normal.
- **Arches must spring from the measured top of their piers.** Guessing the
  spring height buries most of the arch and leaves a scattered row of stones.
- **Roof extents are not wall extents.** Roofs overhang by 8–13 studs here.
  Carving ground from a building's full extent deletes the paving its own door
  opens onto. Use the plinth.
- **Props positioned relative to a plinth top will float** if they stand off the
  plinth. Fixed three separate times.
- **Never move one member of an assembly on its own.** Shifting individual
  `Tower_Leg` parts out of a route corridor pulled the legs out from under their
  own deck. Move the whole thing or move nothing.
- **`Glass` takes its colour from the skybox.** It rendered green slime as blue
  water. Use `SmoothPlastic` with transparency when the colour must hold.

### Tests that lie

Eight separate false positives this project, and one of them was acted on and
broke working geometry. Assume your check is wrong before you assume the world
is.

- **A support test must use WORLD extents, not the part's own `Size`.** A
  rotated part's length may run along a different axis than `Size.X`. A search
  box built from local size missed both gate posts and reported a correctly
  built lintel as floating — which was then "fixed" by dropping it to the
  ground.
- **A floating test must measure the piece that touches the ground.** Testing
  every foliage part reported 869 of 1,010 tree parts as floating, because
  canopies are *meant* to be in the air. Testing trunks gave 0. Equally, the
  test must accept ground support — raycast down before flagging.
- **Rays that start inside geometry return nothing.** A downward ray from a part
  already embedded in its support reports no support. Use a volume query.
- **Coplanar-overlap tests over-report.** They count masses meeting flush inside
  a wall and treat a rolled cylinder as a box. Check a screenshot before acting
  on a large count.
- **A corridor-clearance probe counts the surfaces that define the corridor.**
  Sweeping an 8-stud stair with a 1.4-wide box reported 827 intrusions — every
  one was the box overlapping the wall face or the rail by about a tenth of a
  stud at the very edge of the span. Inset the probe, or measure the gap
  between the two bounding surfaces instead of hit-testing it.
- **A walkable-surface probe must stop at the end of the surface.** Sampling
  past the top landing reported a "25.8-stud jump" that was just the ray
  reaching the ground beyond the structure. Bound the sweep to the thing you
  are testing.
- **A staircase's own ascending mass reads as an obstruction** to any headroom
  check that looks forward and up. Exclude the flight's own steps.
- **`math.noise` can return outside ±0.5.** Using it as a 0–1 roll without
  clamping overflows array indices.

**Screenshot at player eye height before trusting any geometry change.** A
top-down view has hidden almost every bug above.

## Lighting and atmosphere

`Lighting` is fixed at dusk (`ClockTime 18.1`) in the Edit datamodel — that is
what the place saves. **`AtmosphereController` applies profiles at runtime**,
blending fog and ambient by player position across `AtmosphereConfig.BoundaryZ`.

Tune `AtmosphereConfig`, never `Lighting` directly. Two traps documented there:
an `Atmosphere` object **overrides legacy `FogStart`/`FogEnd` entirely**, and the
controller adopts an existing `Atmosphere` rather than adding a second, because
two of them fight.

**Fog must keep enemies visible at engagement range.** `CombatController`
targets to 95 studs and bows reach 90. The authored Wilds profile
(`Density 0.72 / Offset 0.40`) hid everything past ~40 studs and was retuned to
`0.62 / 0.10` after testing against reference blocks at 30/60/90/95 studs.
`Offset` is the dial that pulls fog toward the camera — lower it to buy back the
near field. Re-run that test if you retune.

## Layout

```
src/
├── shared/          → ReplicatedStorage
│   ├── Config/      Designer-tunable values. No magic numbers in services.
│   └── Modules/     Shared utilities, types, the remote manifest
├── server/          → ServerScriptService
│   └── Services/    9: Ability, Character, Class, Combat, Data, Enemy,
│                       Minion, NetGuard, Replication
└── client/          → StarterPlayerScripts
    └── Controllers/ 8: Ability, Atmosphere, ClassSelect, Combat,
                        EnemyAnimation, FX, Stance, UI
```

Rojo suffix conventions: `.server.luau` → `Script`, `.client.luau` →
`LocalScript`, bare `.luau` → `ModuleScript`.

## Conventions

- **The server decides everything that matters.** RNG, currency, inventory,
  damage, rewards, purchases. The client may *request*; it never *determines*.
  Treat every remote argument as hostile input.
- **Config over code.** Drop rates, stats, prices, enemy health, luck and pity
  live in `src/shared/Config/`. If a designer would plausibly want to change it,
  it does not belong in a service.
- **Remotes are declared in one place**: `src/shared/Modules/Remotes.luau`. Add
  an entry; the server builds instances from the manifest at runtime. Never
  create a remote instance ad hoc.
- **Never overwrite good data with empty data.** A failed profile load kicks the
  player rather than handing them a blank profile that would save over the real
  one. See `DataService`.
- Type annotations where they help. `--!strict` on modules that tolerate it.
- Small modules, clear names, comments only where the logic is non-obvious.

## Things that look done but are not

- **Waves do not exist.** Enemies spawn from static markers, not in waves.
- **The boss does not spawn.** The arena is built and `BossSpawn` carries
  `BossId = "GoblinKing"`; nothing reads it.
- **Both zone gates are decorative.** The village gate and the Zone 2 gate carry
  `RequiresPower = 1200`; nothing reads it, so players walk through.
- **Nothing spends coins.** Kills pay them; there is no sink.
- **`Skeleton` is an id in two registries** — a hostile in `EnemyConfig` (the
  barrow camp) and the Necromancer's summon in `MinionConfig`. They never look
  each other up, so nothing breaks, but a player fighting one while another
  fights beside them sees the same name twice. Worth renaming one.
- **Four of the seven enemies still do not animate.** `Goblin`, `Skeleton` and
  `Wolf` are articulated; `Slime`, `GoblinWarrior`, `EliteGoblin` and
  `GoblinKing` are blocks welded to the root. The warrior, elite and king can
  reuse the biped rig with different proportions; the slime needs a rig of its
  own. All minions are still welded too.
- **`AbilityService` exists, but abilities have no animation.**
- **No audio anywhere.** Every id in `AssetConfig` is `0`.
- **Buildings are shells** with no interiors, and the village has no NPCs.
- **Mobile is untested on hardware.**

## Outstanding manual steps

These cannot be done from code. Ask the user; do not work around them.

- [ ] **Set `Lighting.Technology` to `Future`.** Until then all 227 light
      sources glow but do not light the surfaces around them.
- [ ] **Enable Studio Access to API Services** — File → Game Settings →
      Security. Until this is on, every DataStore call fails.
- [ ] **Create gamepasses and developer products**, paste ids into
      `MonetizationConfig`.
- [ ] **Upload audio and icons**, fill in `AssetConfig`.

## Coordination between the two Claudes

The collaborators decided **both Claudes work on everything**. That makes
collisions likely, so:

1. **Pull before you start, push when you finish.** `git pull` then `git push`.
2. **Check the live DataModel before assuming.** The other instance may have
   already built what you are about to build, or moved it. Use
   `search_game_tree` and read `src/` first.
3. **Write idempotent bootstrap code.** Services should be safe to start twice
   and safe to run against a partially-built tree.
4. **Only one person can Rojo-sync at a time.** The plugin claims a lock — an
   `ObjectValue` at `ServerStorage.__Rojo_SessionLock` whose `Value` is the
   holder's `Player`. To take it over, delete that ObjectValue and press
   Connect. This does not remove anyone from Team Create and is not the same as
   evicting a collaborator.

   Ports are irrelevant to this. Each collaborator runs `rojo serve` on their
   own machine bound to `127.0.0.1`, so both can sit on 34872 and never
   collide. `--port` only matters for two servers on ONE machine. The lock is
   the constraint, not the port.

5. **Run world scripts once.** Non-idempotent Command Bar scripts have already
   left duplicate `Atmosphere`, `BloomEffect`, `SunRaysEffect` and `Sky` objects
   in `Lighting`. Two enabled blooms stack and two Atmospheres fight. Adopt an
   existing singleton with `FindFirstChildOfClass` rather than creating a second.
6. **Announce structural changes in a commit message.** Renaming a service or
   changing a remote's signature breaks the other instance's assumptions
   silently.
7. **Work in Workspace can vanish under you.** During the wall rebuild the
   `Towers` folder (1,100 parts) and `WallStairs` (483) were deleted between two
   of this session's own scripts — three separate times, along with the
   `_WallTowers` StringValue reverting to pre-fix values. Team Create allows
   simultaneous Workspace editing and there is no lock on it. So: **build and
   verify in as few scripts as possible**, re-read the stored StringValues
   rather than trusting an earlier write, and count parts before and after
   anything long-running.
8. **NAME EVERY TEMPORARY THING WITH YOUR OWN PREFIX, AND ONLY EVER DELETE
   YOUR OWN.** Previews, test rigs, plinths you stand something on, reference
   blocks, scratch folders — all of it.

   | Session | Prefix | Confirmed with the user? |
   |---|---|---|
   | hawkwonder's | `temphawk_<name>` | yes |
   | the other collaborator's | `templolo_<name>` | **NOT YET — ask** |

   **RAISE THIS WITH YOUR USER BEFORE YOU RELY ON IT.** These prefixes were
   agreed in hawkwonder's session and the second one was derived from the
   Roblox account name visible in the Team Create session — *not* from
   anything that user said. If you are the other instance: ask your user
   which prefix they want, and edit this table to whatever they answer. It
   only has to be unique between the two sessions; the exact word does not
   matter. Do not assume `templolo_` is right just because it is written
   here.

   The prefixes are per-session on purpose: a shared `temp_` would still let
   one Claude delete the other's scratch mid-task, in a world where both edit
   `Workspace` at the same time with no lock. Clean up **only** what matches
   your own prefix. Never delete the other instance's scratch, even if it
   looks abandoned — say so in chat instead.

   This rule exists because a cleanup sweep that deleted "any part named
   `Plinth`" — meaning one test object — removed the stone base from all
   eleven Town buildings, because `Plinth` is a name the village already
   uses. It was not recoverable: Studio's undo does not cover command-bar
   deletions, and the six undo steps attempted also silently reverted the
   session's lighting. The plinths had to be rebuilt from measurements and
   are no longer the originals.

   So, without exception:
   - **Never delete by name pattern** unless the pattern is your own prefix.
     Before any pattern delete, list what it matches and read the list.
   - **Count `Workspace.World` parts before and after** anything destructive.
     A change in the total is the fastest signal that something was hit.
   - **Prefer deleting instances you are holding a reference to** over
     searching for them by name.

   If a temporary object genuinely has to carry a real name to be tested in
   place, park it under a folder named with your prefix — e.g.
   `temphawk_Preview` — and delete the folder.

### The Rojo hand-off, and why things "disappear"

**This has already confused a collaborator, so both instances must handle it
the same way.**

Connecting is not a merge. Rojo **replaces** the whole of `ReplicatedStorage`,
`ServerScriptService` and `StarterPlayerScripts` with the connecting person's
`src/`, and keeps them matching live. `rojo serve` is strictly one-way,
files → Studio.

So: A connects and the live tree becomes A's checkout. B then connects and it
becomes B's checkout. If B's tree is behind, everything A added rolls back out
of Studio. It looks like deletion. It is the projection being repainted from an
older set of files.

What that does and does not put at risk:

- **Committed work is safe.** `src/` on disk and on GitHub is the truth; the
  Studio script tree is a rendering of it.
- **`Workspace` is never touched by Rojo.** World geometry cannot be lost this
  way.
- **Scripts edited inside Studio are genuinely destroyed**, by either side's
  next sync, with no copy anywhere. Put Luau in `src/`.

The sequence that avoids it:

1. `git pull` **immediately before** pressing Connect — not earlier that day.
2. `git push` before disconnecting or handing the lock over.
3. Whoever connects next pulls again first.

If both trees match `origin/main`, the second Connect writes byte-identical
content and nothing changes. The disappearing only happens when the trees
differ. Also: only connect when you actually need to change scripts — world
geometry work needs no Rojo at all.

Do **not** reach for `rojo syncback` to fix this. It runs Studio → files and
would let a stale Studio tree overwrite source. Wrong direction.

#### Disconnecting does NOT delete anything — measured

This was tested directly, because it looked like it did: a watcher on all
three services recorded every add and remove across a real disconnect.
**46 instances before, 46 after, 0 removals.** Rojo leaves the tree alone. If
code appears to vanish when you disconnect, something else did it.

What it actually was, and it is the dangerous failure:

> One session added three NEW modules *and* edited two EXISTING files to
> require them. The other session then connected with a checkout that had the
> edits but not the new files. The live tree ended up holding code that
> requires modules which are not there.

The damage is out of all proportion to the cause, because `Bootstrap` requires
services **in order**:

```
local ClassService  = require(Services.ClassService)   -- fine
local EnemyService  = require(Services.EnemyService)   -- THROWS: needs Modules.EnemyRigs
...
ClassService.Start()                                   -- never reached
```

One missing module stopped every service after it from starting. The class
system was untouched and fully present, but `ClassService.Start()` never ran,
so there was no class menu — and because `ClassService` sets
`CharacterAutoLoads = false`, no player could spawn either. It reads as "the
other person's work was deleted" when nothing was deleted at all.

**So: never disconnect, hand over the lock, or stop a Rojo server without
checking the tree still loads.** Run
[`tools/VerifyLiveTree.luau`](tools/VerifyLiveTree.luau) in the command bar —
it resolves every `require(Container.Name)` and loads every service and
controller. Leaving a broken tree with no server running is the worst case,
because nothing can repaint it.

**When you verify, require the REAL module, never a clone.** A clone has no
parent, so every `script.Parent` lookup inside it fails and the module reports
an error that has nothing to do with the tree. Doing it the clone way reported
7 of 17 services broken when all 17 were fine.

**Tell your collaborator this, in their own session.** Both instances are
expected to raise it with their own user rather than assume the other already
has — the failure is silent, it looks like the other person deleted your work,
and only one of the two people involved can see it happening at a time. When
you take or release the lock, say so in chat and say whether you pulled and
pushed around it.

**Adding a new module is the risky change, not editing one.** Editing a file
both checkouts already have is safe: whoever connects last simply repaints it.
Adding a module *and* pointing existing code at it splits into two states, and
the checkout without the new file produces a tree that cannot load. If you add
modules, push immediately, say so in chat, and make sure the other side pulls
before they next press Connect.
