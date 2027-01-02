# RNG: ARMORY

**A co-op, first-person gun roguelike in a medieval town**, built in Roblox.

Waves march out of the forest, up the streets and at the castle. Stop them with
guns, a grappling hook and upgrades earned by levelling up, for as long as the
castle stands. The brief and the controls are in
[docs/GUN_ROGUELIKE.md](docs/GUN_ROGUELIKE.md).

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
The **run loop is new**: waves, guns, cards and the grapple all exist, and none
of it has been balanced by real players yet.

| System | State |
|---|---|
| Difficulty | **Easy, Normal, Hard and Nightmare**, voted for on the dais. Enemy health, damage, numbers and coins all change |
| Training | Five lasting stats per class, ten levels each, bought with coins. Hard and Nightmare are meant for trained classes |
| Shops | Fergus's coin shop, a bag, presents for playing, a seven day login, daily and weekly quests, a lucky wheel, and the Treasury for Robux |
| World | Walled town, castle and a dark forest zone on voxel terrain. 9,824 parts, 435 light sources, at night under a towering sun. Between runs everyone is on a floating lobby island, a world of its own |
| Lobby | A class court with a themed podium for each of the seven classes, a dais in front of a portal (one player starts a longer countdown, everyone on it makes it 5 seconds), leaderboards for every difficulty, a shooting range, a lookout, the hatchery, the wheel and Fergus Pennywhistle's coin shop |
| Pets | 52 of them, hatched from three eggs with coins at the hatchery on the island and kept for good. Three come along on a run, fight, and can fall. Copies level them up |
| Waves | Hordes of up to 150 at once march to the shut castle gate with no break between waves, over six routes: four through the streets, one through a hole in the wall and one over a siege tower. The run ends when the ward falls |
| Town events | Every few waves goblins raid Mad Barnaby's cabbages, or a family shut in their house. Save them for a card each and a heal or a castle repair |
| Levels | Enemies drop crystals; the team shares the experience; each level is a card for everyone |
| Guns | 7 guns modelled in Blender, each with its own firing, reload and draw animation. Carry up to 8 at once, repeats allowed, all firing together |
| Powers | Fireball, chain lightning, mortar arm and saw arm: they show on screen as extra hands and arms and fire by themselves when charged |
| Classes | Picked at the start of each run, each with its own weapons. **Scout**: one sniper rifle with no limit to its upgrades. **Sheriff**: six pistols, and bounties to hunt. **Gunner**: big guns and machines that hit harder the longer they fire. **Warlock**: four spell books, stronger for matching or for all differing. **Blood Knight**: never reloads, shots cost health and kills give it back. **Jester**: one cursed gun that turns into another at every reload. **Zealot** (bought with Robux): no guns, a great axe that leaps at what you aim at |
| Elements | Guns can come with fire, frost or shock; four spell books, each a gun built round a book, take a gun slot |
| Upgrades | 24 stacking upgrades; some appear only when they would be useful |
| Your build | Hold Tab: class, guns and what they evolve into, spells, upgrades, pacts and relics |
| Minimap | Round, top right, turns with you: road, buildings, enemies, crystals, teammates and the castle |
| Movement | Fast momentum-keeping run, **Shift** sprint, double jump; the Scout holds **F** to grapple |
| Combat | 9 enemy types that march, chase and siege, each with its own attack; crits, piercing, explosions; quick hits on one enemy add up in one damage number |
| Enemies | **All 9 sculpted and animated**: Goblin (shoots), Slime (spits goo that hurts, slows and leaves pools), Skeleton (a mage whose skull hunts you until you shoot it), Wolf (leaps at you; shoot it out of the air), Goblin Warrior (SMG bursts), Bone Warlock (three skulls at once, raises helpers, teleports), Boneling (his helpers: they run in and club you), the Catapult (throws goblins over the walls from wave 4 until you destroy it) and the Goblin King. Chasing enemies walk round walls and props |
| Boss | The **Goblin King** comes every fifth wave: rifle, grenades with warning circles, a ground slam to jump over, and a temper below half health |
| Data & saving | DataStore with session locking, retry/backoff, autosave, shutdown flush |
| Atmosphere | Fog and ambient blended by player position, village vs wilds |
| Anti-exploit | Server decides every outcome; token-bucket limits on all remotes |

**Not built yet:** defenses and real audio.

**The enemy remake is finished.** The Elite Goblin was scrapped. Wanted next, names
not final: a bomber. The Bone Lord, the Alpha and the Gorger are in as bosses.

**Enemy bodies live in the place, not in this repo**, under
`ServerStorage.EnemyModels`. Do not delete that folder: without it the horde
is invisible. The same goes for `ServerStorage.Villagers` (the townspeople and the
shopkeeper), `ServerStorage.PetModels` (pets and eggs), `ServerStorage.Moon`, `ServerStorage.Sun` and
`Workspace.LobbyIsland` with the terrain under it.

**Rolling is gone.** `RNGService`, `EquipmentService`, `ItemConfig`,
`ItemInstance`, `RarityConfig`, `ModifierConfig`, `MultiplierConfig` and the
roll, inventory and gear controllers are deleted. Do not reintroduce them — if
the game wants a reward economy, design one around waves. The pet eggs are a new thing of
their own and use none of it.

**The eight melee classes are gone too**, with their weapons, minions and join menu.
The classes in `ClassConfig` are new and share nothing with them. Levels last one run; kills pay coins.

**Still open:** whether zone travel and zone gates survive at all, and what
the coin shop will sell. Coins hatch pets.

---

## The world

The town and the forest sit under `Workspace.World`. Ground is voxel Terrain throughout.
The lobby island is `Workspace.LobbyIsland` 5,000 studs
away at `(0, 500, 5000)` so that nothing of either can be seen from the other.

```
Village/                        7,064 parts   <- the thing you defend
  Fortifications/  2,379  curtain wall, 11 towers, gatehouse, stairs
  Foliage/         1,264  trees, shrubs, ground cover
  Castle/          1,109  walls, 4 corner towers, keep and royal house
  Town/              738  24 buildings: tavern, 4 shops, 18 homes, a barn
  Interiors/         614  furniture and lights inside them
  Lamps/             347  street and door lanterns
  Farm/              225  wheat, cabbages, paddocks, animals
  Streets/           221  street dressing
  Torches/           120  wall and gate torches
  Market/  Plaza/  Outbuildings/   six stalls, the fountain, the windmill
  Crystals/                glowing crystals
  _WallLine  _WallTowers  _WallGate    the wall geometry - do not delete
  _PathRoutes  _PathMask  _LampSpots   roads and lanterns - do not delete

StarterZone/                    2,760 parts   <- where they come from
  Vegetation/      1,336  the forest
  Structures/        812  camps, watchtowers, river, slime pool, wolf den,
                          boss arena, the gate to Zone 2, and the
                          battlefield in front of the walls (346)
  Props/             409  boulders, fallen logs, stumps
  Lights/            127  hanging lanterns, shrines, glowing fungus
  Crystals/                glowing crystals
  EnemySpawns/        14  spawn markers (three more sit in the camps)
  _ZonePaths  _ForestPaths             the forest paths - do not delete
```

Counted 28 December 2026.

---

## The town and its walls

**The town is uneven on purpose.** Winding cobbled streets run off a market
square with the buildings at odd angles, and the castle sits on a mound in one
corner. Every building can be entered and is furnished, except the castle: its gate
and doors are shut, so nobody can sit safely inside.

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
| Battlefield | The field in front of the walls. Spikes, plank walls and sandbags line the road; a ruined watchtower you can climb, wrecked siege gear and an army camp on one side, a fenced graveyard on the other. The road itself is kept clear |
| Goblin camp and outpost | Spiked log walls, hide tents, a skull gate; three watchtowers |
| Skeleton camp | A mossy crypt against the cliff |
| Wolf den | A den on a hillside among bones and boulders |
| Slime pool | Dark swirling slime, a giant horned skull, a slimefall and glowing mushrooms |
| Boss arena | Built, but unused: the Goblin King marches down the road with his wave |
| Zone 2 gate | Decorative; carries `RequiresPower = 1200`, which nothing reads |

The old spawn markers are still here, but nothing reads them. Waves start on the
road just south of the gate.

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

**It is night, under a towering sun with a face** — `ClockTime 23.4`, `Brightness 2`, soft shadows,
stars and a violet haze. The sun is a real model, `ServerStorage.Sun`, that
`SunController` keeps in the sky over the forest, and its eyes stay on you. It was made by
`tools/sun/pack_sun.py` and uploaded with `SunPublisher`. The evil moon, `ServerStorage.Moon`
and `MoonController`, is still here and comes out if there is no sun.

There are 435 light sources in the world: 282 in the village (room lights, street and door
lanterns, torches, crystals) and 153 in the zone (hanging lanterns, shrines, glowing
fungus, camp fires). **Only 5 cast shadows**, on purpose, because shadow-casting
lights are expensive.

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
enemies invisible at fighting range. At night Village runs `0.36 / 0`, a little brighter than the forest, and Wilds
`0.39 / 0`. The lobby island has a night sky of its own (`Island` in that config). `Offset` is the dial that pulls fog
toward the camera, so it stays near zero and density can carry the distance.
The test, last run on the daytime fog: reference blocks at 30/60/90/95 studs down the road from the gate,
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

The server decides everything that matters — guns owned, ammo, damage, cards,
currency, castle health. The client requests and displays; it never determines an
outcome. Anything a designer might reasonably want to tune lives in
`src/shared/Config/`, not in gameplay code. Full detail in [CLAUDE.md](CLAUDE.md).

```
src/shared/   -> ReplicatedStorage      configs, shared modules, remote manifest
src/server/   -> ServerScriptService    services (Wave, Loadout, Combat, Enemy, Character, Data, …)
src/client/   -> StarterPlayerScripts   controllers (Movement, Camera, Gun, RunHud, FX, UI, …)
tools/        -> not synced             one-off world scripts
RNGArmory.rbxl                          backup snapshot of the world
```

**The world and the waves meet in `WaveConfig`**: the road enemies walk and the
castle gate they attack are coordinates there. Move a street or the gate and
those need redoing.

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

**There are no enemies in Workspace on the server.** That is by design: they are
data there and each client draws its own, in `Workspace.Horde`.

**Enemies move around but never animate.** Three separate causes, in the order
worth checking. First, the body must be in `ServerStorage.EnemyModels`, and its moves
listed in `EnemyAnimation.Sets`. Second, nothing
animates past **220 studs** of the camera, so from the village spawn the whole
zone looks frozen. Third, if a shared module
failed to compile earlier in the Edit
session, Roblox serves that cached failure to every later `require` — press
Play, which gets a clean module cache, before believing anything is broken.

**Enemies are invisible.** `ServerStorage.EnemyModels` is missing a model; the
server output names which one. Restore it from Roblox's version history or
`RNGArmory.rbxl`.

**Guns look like plain bars.** `ServerStorage.GunBodies` is missing. With the game
stopped, run this in the command bar to upload and rebuild it:
`require(game.ServerScriptService.GunPublisher:Clone()).Run()`

**Shift locks the camera instead of sprinting.** `EnableMouseLockOption` has
been switched back on in `StarterPlayer`. It must be off.

**Play-testing a change did nothing.** Rojo syncs to the Edit datamodel. A play
session started before the sync landed is running the old code — stop, confirm
the change is in Edit, and start again.
