# RNG: ARMORY

**Medieval co-op wave survival / village defense**, built in Roblox.

Hold a walled village against waves that come up the road from the wilds beyond
the gate. Fight on the ground, on the wall-walk and at the choke point; recover
between waves; go back out for the boss.

> ### This design is not locked
>
> The game is being built **iteratively**. Systems, enemies, wave structure,
> objectives, progression, map areas and bosses are all still being decided,
> and the direction has already changed once — the project began as an RNG
> equipment RPG, and much of what exists was built for that shape.
>
> **The latest instruction wins.** When something new is asked for, adapt the
> existing game around it rather than rebuilding. Keep what works. These
> documents describe the *current* state and the *current* direction, not a
> finished specification, and they are expected to change as the game does.

---

## Where the game stands

The **world is built to a good standard**: a walled town you can walk through,
climb and defend, one gate, and a hostile forest with paths running out of it.
The **systems are the rough half**, and waves do not exist yet.

| System | State |
|---|---|
| World | Walled town, castle and a dark forest zone on voxel terrain. 9,333 parts, 344 light sources |
| Combat | 7 enemy types, aggro/chase/attack/leash AI, crits, melee combos, ranged aim-zoom |
| Enemies | **4 of the 7 remade** — Goblin, Slime, Skeleton and Wolf are sculpted models with their own idle, movement, attack and hit reaction. The other three are still blocks that cannot move |
| Classes | 8 classes across 3 tiers plus a paid one. A class **is** the loadout |
| Weapons | The weapon carries the combo, stance, walk and ability (`WeaponConfig`) |
| Movement | Hold **Shift** to sprint at 1.5x class speed |
| Abilities | One per class, implemented in `AbilityService` |
| Minions | Necromancer and King summon squads via `MinionService` |
| Enemy spawning | Attribute-driven — any part with an `EnemyId` becomes a spawner |
| Data & saving | DataStore with session locking, retry/backoff, autosave, shutdown flush |
| Atmosphere | Fog and ambient blended by player position, village vs wilds |
| Anti-exploit | Server decides every outcome; token-bucket limits on all remotes |

**Not built yet:** waves themselves, the boss fight, objectives, defenses,
audio, monetization.

**Enemies are being redone one at a time**, each with a new body and its own
animations made from scratch. Done: Goblin, Slime, Skeleton, Wolf. Still to do:
Goblin Warrior, Elite Goblin, Goblin King.

**Enemy bodies live in the place, not in this repo**, under
`ServerStorage.EnemyModels`. Do not delete that folder: without it every remade
enemy falls back to a blocky placeholder.

**Rolling is gone.** `RNGService`, `EquipmentService`, `ItemConfig`,
`ItemInstance`, `RarityConfig`, `ModifierConfig`, `MultiplierConfig` and the
roll, inventory and gear controllers are deleted. Do not reintroduce them — if
the game wants a reward economy, design one around waves.

**There is no levelling.** Kills pay coins only. Tiers describe how complex a
class is to play; every class is free except the King.

**Joining is a menu.** `ClassService` sets `CharacterAutoLoads = false`, so a
player gets no character until they pick a class. Nothing else spawns them.

**Still open:** whether zone travel and zone gates survive at all, and what
actually rewards holding the wall.

---

## The world

Everything sits under `Workspace.World`. Ground is voxel Terrain throughout.

```
Village/                        6,981 parts   <- the thing you defend
  Fortifications/  2,374  curtain wall, 11 towers, gatehouse, stairs
  Foliage/         1,264  trees, shrubs, ground cover
  Castle/          1,065  walls, 4 corner towers, keep and royal house
  Town/              738  24 buildings: tavern, 4 shops, 18 homes, a barn
  Interiors/         614  furniture and lights inside them
  Lamps/             347  street and door lanterns
  Farm/              225  wheat, cabbages, paddocks, animals
  Streets/           221  street dressing
  Torches/           120  wall and gate torches
  Market/  Plaza/  Outbuildings/   six stalls, the fountain, the windmill
  _WallLine  _WallTowers  _WallGate    the wall geometry - do not delete
  _PathRoutes  _PathMask  _LampSpots   roads and lanterns - do not delete

StarterZone/                    2,352 parts   <- where they come from
  Vegetation/      1,336  the forest
  Structures/        466  camps, watchtowers, river, slime pool, wolf den,
                          boss arena, the gate to Zone 2
  Props/             409  boulders, fallen logs, stumps
  Lights/            127  hanging lanterns, shrines, glowing fungus
  EnemySpawns/        14  spawn markers (three more sit in the camps)
  _ZonePaths  _ForestPaths             the forest paths - do not delete
```

Counted 22 December 2026.

---

## The town and its walls

**The town is uneven on purpose.** Winding cobbled streets run off a market
square with the buildings at odd angles, and the castle sits on a mound in one
corner. Every building can be entered and is furnished.

**You can fight from the walls, the towers and the castle.** Five stair flights
climb from the town to a continuous walk at `y = 28.8` right round the town,
about 1,900 studs. All 11 towers have stone stairs inside, up to a roofed deck.
There are no ladders in the town, by request.

**The wall line is stored, not derived.** `_WallLine` holds the ordered joint
points, `_WallTowers` the 9 wall tower centres, `_WallGate` the gate. Anything
attached to the wall must read these — the wall is a curve, and treating it as a
circle or a rectangle has broken geometry repeatedly.

---

## Zone 1 — the wilds

A dark, mystic forest running south from the gate, and the natural source of
any attack on the town.

| | |
|---|---|
| Edges | Misty cliffs and ridges all round, with a river and waterfall in the ravine |
| Paths | Sunken cobble paths, lit by hanging lanterns, to every camp and the arena |
| Goblin camp and outpost | Spiked log walls, hide tents, a skull gate; three watchtowers |
| Skeleton camp | A mossy crypt against the cliff |
| Wolf den | A den on a hillside among bones and boulders |
| Slime pool | Dark swirling slime, a giant horned skull, a slimefall and glowing mushrooms |
| Boss arena | Built, but nothing spawns in it yet |
| Zone 2 gate | Decorative; carries `RequiresPower = 1200`, which nothing reads |

Spawn markers: **Slime x4, Wolf x5, Goblin x3, GoblinWarrior x2, Skeleton x2,
EliteGoblin x1**, up to 51 enemies alive, plus a `BossSpawn` carrying
`BossId = "GoblinKing"`.

---

## The ground, the roads and the grass

**Ground is voxel Terrain everywhere, and so are the roads**, so there is no
second surface for them to flicker against. The painted look comes from custom
materials in `MaterialService` (`TownCobble`, `TownDirt`, `ForestGrass`,
`ForestPath` and others). Deleting one changes the ground wherever it is used.

**Only `Grass` and `LeafyGrass` grow blades**, so anywhere people walk is
painted with something else on purpose.

---

## Lighting and air

**It is a dark overcast afternoon** — `ClockTime 13.8`, `Brightness 1.50`, soft
shadows and a desaturated grade. The sun stays high enough that it cannot read
as evening; the gloom comes from ambient, atmosphere and colour grading.

There are 344 light sources: 255 in the village (room lights, street and door
lanterns, torches) and 89 in the zone (hanging lanterns, shrines, glowing
fungus, camp fires). **Only 5 cast shadows**, on purpose, because shadow-casting
lights are expensive.

**The sky is the one thing that does not match.** `Sky` is a clear-blue asset,
so the zenith stays blue however grey the rest is. Fixing it properly needs a
cloudy skybox uploaded (six images) and its ids put into the `Sky` object.

**Fog is not static.** `AtmosphereController` blends fog and ambient by player
position across `BoundaryZ = -10`, so the wilds read heavier than the village.
Tune `AtmosphereConfig`, never `Lighting` directly — and note the controller
overwrites `FogColor`, `FogStart`, `FogEnd` and `OutdoorAmbient` on join, so
the config and the Edit datamodel have to agree or the world changes the moment
you press play.

Two traps documented in that config: an `Atmosphere` object **overrides legacy
`FogStart`/`FogEnd` entirely**, and the controller adopts an existing
`Atmosphere` rather than adding a second, because two of them fight.

**Fog density is tested, not guessed.** An early profile at
`Density 0.72 / Offset 0.40` hid everything past about 40 studs, which made
enemies invisible at `CombatController`'s 95-stud reach. Village now runs `0.38 / 0.02`, a little brighter than the forest, and Wilds
`0.54 / 0.02`. `Offset` is the dial that pulls fog
toward the camera, so it stays near zero and density can carry the distance.
The test: reference blocks at 30/60/90/95 studs down the road from the gate,
with the Wilds profile applied, all four still clearly readable.

---

## The world lives in the cloud, not in the repo

**Read this before you go looking for a save button.**

This is a **Team Create place** (place `76196845987264`, group-owned). Both
collaborators edit the same live `Workspace` and see each other's changes
immediately. Roblox holds the version history, and every earlier version is
recoverable from the Creator Dashboard or File → Open from Roblox. **That is
the first resort if the world is destroyed**, not the repo.

`RNGArmory.rbxl` here is a **backup snapshot**, not the source of truth and not
a sync mechanism. Refresh it before anything destructive, around a large
structural job, and at milestones — **not after every world change**.

To refresh: File → **Download a Copy** (a cloud-opened place has no "Save to
File As"), overwrite `RNGArmory.rbxl`, commit. The file is binary: it restores
perfectly, does not diff, and cannot be merged.

`tools/BuildWorld.luau` is legacy and would destroy the current world; it
carries a warning banner. `tools/RestoreGround.luau` is its safe counterpart —
it only adds missing floors and never wipes.

---

## Architecture in short

The server decides everything that matters — class selection, currency, damage,
abilities, rewards. The client requests and displays; it never determines an
outcome. Anything a designer might reasonably want to tune lives in
`src/shared/Config/`, not in gameplay code. Full detail in [CLAUDE.md](CLAUDE.md).

```
src/shared/   -> ReplicatedStorage      configs, shared modules, remote manifest
src/server/   -> ServerScriptService    services (Class, Ability, Minion, Combat, Enemy, Data, …)
src/client/   -> StarterPlayerScripts   controllers (ClassSelect, Ability, Combat, Sprint, FX, UI, …)
tools/        -> not synced             one-off world scripts
RNGArmory.rbxl                          backup snapshot of the world
```

**The world and the combat system meet at exactly one place: attributes.**
`EnemyService` walks every descendant of `Workspace.World` and spawns from any
`BasePart` carrying an `EnemyId` string attribute, reading `MaxAlive` and
`Radius` alongside it. Nothing is matched by name and no folder path is
hardcoded — so a zone can be torn down and rebuilt freely, and **wave spawners
are a change to *when* it spawns rather than *how***. A typo'd `EnemyId` fails
silently. See CLAUDE.md, "The enemy spawn contract".

---

## Setting up a machine

One-time. Windows instructions; macOS differs where noted.

### 1. Clone

```bash
git clone https://github.com/cinnamon73/Rojo-.git
```

### 2. Install the toolchain

Install [Rokit](https://github.com/rojo-rbx/rokit/releases), then from the
project folder:

```bash
rokit install
```

That reads `rokit.toml` and installs the pinned Rojo version (7.7.0). If it
refuses because the tool is untrusted, run `rokit trust rojo-rbx/rojo` first.

### 3. Install the Rojo Studio plugin

In Studio: **Toolbox → Creator Store → Plugins → search Rojo → Install**
(publisher `rojo-rbx`).

Do **not** use `rojo plugin install`. It looks up a
`HKCU\Software\Roblox\RobloxStudio\ContentFolder` registry value that current
Studio builds no longer write, and fails with a misleading "Roblox might not be
installed".

### 4. Enable Studio as an MCP server

In Studio: **Assistant → … → Manage MCP Servers → Enable Studio as MCP server**.

`.mcp.json` already points Claude Code at the launcher via
`%LOCALAPPDATA%\Roblox\mcp.bat`, so Windows machines need no further config —
just restart Claude Code so it picks the server up. On macOS the path is
`/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP` and `.mcp.json` needs
editing to match.

### 5. Open the world

Open the Team Create place from Studio's home screen. `RNGArmory.rbxl` in this
folder is only a backup snapshot — see "The world lives in the cloud" above.

### 6. Sync and play

Run this from the project folder — Rokit resolves the tool from `rokit.toml`,
so it fails from anywhere else:

```bash
rojo serve
```

Click **Connect** in the Rojo panel, then press Play.

---

## Daily workflow

```bash
git pull
```

…work…

World edits need no step here — the place is Team Create and your geometry is
already shared and already versioned by Roblox. Refresh `RNGArmory.rbxl` only
at a milestone or before something destructive.

```bash
git add -A && git commit -m "what changed" && git push
```

**Pull before you start and push when you finish.** Two people work on this repo
and git will not merge Studio's world for you — but it does not have to, because
the world does not live here.

**Only one person can Rojo-sync at a time.** The plugin claims a lock at
`ServerStorage.__Rojo_SessionLock`; if the other side holds it you get *"Could
not sync because user 'X' is already syncing"*. Delete that ObjectValue and
press Connect to take it over. It does not remove anyone from Team Create.

---

## Manual steps still outstanding

These cannot be done from code. Nothing breaks without them — the affected
features stay inert rather than erroring — but they are required before launch.

- [ ] **Decide on `Lighting.LightingStyle`** in Properties. It is `Soft` today.
      `Realistic` gives sharper light and shadow but costs performance.
- [ ] **Enable Studio Access to API Services** — Game Settings → Security.
      Without it every DataStore call fails.
- [ ] **Create gamepasses and developer products** on the Creator Dashboard and
      paste their ids into `src/shared/Config/MonetizationConfig.luau`. Every id
      is `0` today, which reads as inactive — nothing is granted, nothing errors.
- [ ] **Upload audio and icons**, then fill in
      `src/shared/Config/AssetConfig.luau`. Ids of `0` make the helpers return
      `nil` and callers no-op, so the game is silent rather than broken.

---

## Troubleshooting

**Rojo says it cannot find the tool.** You are not in the project folder. Rokit
resolves tools from `rokit.toml`, so it must be run from here.

**Rojo connects but changes never appear.** Check Plugins → Manage Plugins →
Rojo has script injection permission. Denying it silently blocks updates to
*existing* scripts while still allowing new ones, which presents as a partial
sync rather than an error.

**"Could not load your save data" on every rejoin in Studio.** A stale session
lock. Studio uses a stable job id and a 20-second lock timeout so this should
clear itself within a minute; if it persists the DataStore is genuinely
unreachable.

**Enemies spawn but never move.** They only step while at least one player is in
the server, and they leash back to their marker if pulled too far.

**Enemies move around but never animate.** Three separate causes, in the order
worth checking. First, only **Goblin**, **Slime**, **Skeleton** and **Wolf** can animate —
goblin warriors, elites and the king are still welded blocks. Second, nothing
animates past **220 studs** of the camera, so from the village spawn the whole
zone looks frozen. Third, if a shared module
failed to compile earlier in the Edit
session, Roblox serves that cached failure to every later `require` — press
Play, which gets a clean module cache, before believing anything is broken.

**Only *some* enemies animate.** This was a real bug, fixed 21 Aug. Rigs were
assembled once, a frame after the model appeared, and StreamingEnabled delivers
the body over the following frames — so whether an enemy animated was a race.
The controller now retries until the rig assembles. If it ever returns, look at
`pending` in `EnemyAnimationController`.

**Enemies are blocky again.** `ServerStorage.EnemyModels` is missing a model;
the server output names which one. Restore it from Roblox's version history or
`RNGArmory.rbxl`.

**Shift locks the camera instead of sprinting.** `EnableMouseLockOption` has
been switched back on in `StarterPlayer`. It must be off.

**Play-testing a change did nothing.** Rojo syncs to the Edit datamodel. A play
session started before the sync landed is running the old code — stop, confirm
the change is in Edit, and start again.
