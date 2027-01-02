# RNG: ARMORY — project context

Read this before making changes. It is written for Claude Code instances
working on this repo, and there are **two of us** — one per collaborator.
Coordination rules are at the bottom and they matter more than anything else
here.

## The direction, and how to treat it

**Co-op, first-person gun roguelike in a medieval town.** Waves march from the forest to the
castle; players hold them off with guns, a grapple and upgrades earned by
levelling up. The brief is `docs/GUN_ROGUELIKE.md`.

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
- **The eight melee classes are GONE** (22 December 2026), with their weapons, abilities, minions,
  stances and join menu. Guns replaced them. They are in git history before that
  date, and `tools/moveset_ids.json` keeps the sword animation ids.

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

Censused 28 Dec 2026: `Workspace.World` holds `Village` (7,064 parts) and
`StarterZone` (2,760) — 9,824 parts, over half of them MeshParts, and 435 light
sources, 5 of which cast shadows.

**The lobby island is `Workspace.LobbyIsland`**, with terrain of its own at
`(0, 500, 5000)`, away from `World` so nothing of one shows from the other. It is live
content that exists only in the place: never delete it. Code finds its parts by name
(`Portal`, `Dais`, `Boards`, `Range`, `Shop` with its invisible `Keeper`, `Hatchery` with a `Spot` for each egg), and
`LobbyConfig` holds the spots. If it is missing, `LobbyService` starts runs by itself.

**The town was rebuilt from scratch, on purpose, with an uneven layout.** 24
buildings (`Town`) sit at odd angles along winding streets off the market
square, every one can be walked into and is furnished (`Interiors`), and the
castle stands on a mound in one corner. Do not "tidy" the layout into a grid.

**The walls, towers and castle are walkable, with stone stairs and NO LADDERS.**
The user asked for that explicitly. `Fortifications` is 62 curtain bays with the
walk at `y = 28.8`, 11 towers (9 on the wall, 2 at the gate) with stairs inside
up to a roofed deck, a gatehouse, and 5 stair flights up from the town.

**The wall geometry is stored on the Village folder, not derived.** `_WallLine`
(ordered joints), `_WallTowers` (9 centres), `_WallGate`. Anything attaching to
the wall must read them. The wall is a *curve*: treating it as a circle or a
rectangle has broken geometry repeatedly. `_LampSpots` records the street
lanterns.

**Ground is voxel Terrain everywhere, and so are the roads.** There is no second
surface, so nothing can z-fight. Their look comes from MaterialVariants in
`MaterialService` (`TownCobble`, `TownDirt`, `TownTurf`, `ForestGrass`,
`ForestPath`, `ForestCliff`, `SlimePool` and others). Deleting one changes the
ground everywhere it is painted.

**Do not delete the route records.** `_PathRoutes` and `_PathMask` on Village,
`_ZonePaths` and `_ForestPaths` on StarterZone. `_PathRoutes` is
`kind|width|name|x,z;x,z;...`, `C` cobbled and `D` dirt. **It is out of date:**
it predates the town rebuild and runs through two buildings. Enemies follow
`WaveConfig.Routes`, which were searched out of the real streets.

**Zone 1** is a dark, mystic forest: rebuilt trees, rocks and logs, glowing
fungus, hanging lanterns, shrines, a river, the goblin camp and outpost, three
watchtowers, the skeleton crypt, the wolf den, the slime pool, the boss arena
and the Zone 2 gate.

**The battlefield** is `StarterZone.Structures.Battlefield`, the field between the
forest and the front walls: `Barricades` along the road, `Ruin` (a watchtower
with stairs inside), `SiegeCamp` and `Graveyard`. **Keep the road clear:** nothing
solid within 15 studs of `x = 0`, because the horde fills it. Things you should
not trip on (arrows, ropes, cloth, grave mounds) have `CanCollide` off.

**`ServerStorage.EnemyModels`, `Villagers` (the townspeople and the shopkeeper), `PetModels`
(pets and eggs), `Moon` and `Sun` are live game content — never delete them.** The
`temphawk_*` items beside it are hawkwonder's session's kits and backups; leave
those alone too. Loose `goblin` models directly under `Workspace` are not part
of the world and their owner is not known.

## Guns, loadouts and runs

A player's power is their **loadout**: up to 8 guns with a Mark each, powers that
fire by themselves, and stacks of upgrades. It lives in memory in `LoadoutService`, resets when a run ends and is
never saved.

| Piece | Where |
|---|---|
| Guns, spell books, powers, upgrades | `GunConfig`, `PowerConfig`, `UpgradeConfig` |
| **Easy, Normal, Hard, Nightmare** | `DifficultyConfig`, voted for on the dais (`LobbyService`, `DifficultyController`), put into force by `WaveConfig.SetDifficulty`. Normal is all ones: tune the game there |
| **Training**: lasting stats per class, bought with coins | `TrainingConfig`, added up in `ClassConfig.Stats`; `TrainingController` is the window |
| Coin shop, bag, presents, wheel, seven day login, daily and weekly quests, potions | `ShopConfig`, `QuestConfig` (a new kind of quest needs a `QuestService.Count` or `Reach` where the thing happens); `ShopService`, `QuestService`, `BoostService`. Windows and the pictures at the sides of the island are built with `StoreKit`, and `StoreKit.IconSpot` is where each picture goes |
| The donators' stand on the island | `BoardController`. Until someone has given something, figures from `SkinConfig` keep the places, with no name and no amount. **Never put made-up donators or amounts there**: players spend real Robux against it |
| What costs Robux, and who owns a pass | `MonetizationConfig`, `PassService`, `TreasuryController`, which also has the starter bundle card |
| Boons that fall from enemies | `BoonConfig`, `BoonService`, `BoonController` |
| Scout, Sheriff, Gunner, Warlock, Blood Knight, Jester, Zealot; **every final player stat** | `ClassConfig` (`ClassConfig.Stats`, called by both sides). Each class's `Rules` say which guns and powers its cards can be, how many it carries, and whether its Marks and upgrades have a limit: ask `CanCarry`, `CanCast`, `MaxGuns`, `MaxMark` and `MaxOf`, never `GunConfig.MaxGuns` or `upgrade.Max`. What matching books give a Warlock is the `tiers` table |
| What only one class does to enemies: overkill, ricochets, bounties, Barrage, Blizzard, Tempest, ice bursts | `PerkService`, from numbers in the stats; it never asks which class. `PerkController` draws the Wanted sign and the words beside F |
| **Hitting and killing** | `KillConfig` has every number. `HitController` is the mark on the crosshair, the sound and the jolt, for whoever did it; `ShardController` is the shards and embers out of the body, for everyone; `HordeController.die` lights it up and throws it back. It is the same for every enemy on purpose: a new one needs nothing but its colours in `EnemyConfig`. The sounds come from `tools/hit_sounds.py` and are one upload, `AssetConfig.Sounds.Hits`; stock ones play until that is set |
| The moment when F is used | `UltController`: the colour drains, your class's eyes cut across the screen in a band, the Jester is dealt their old guns as cards, and a hit of the class's own shakes the view. `UltFX` is what bursts out of someone, for everyone to see. Faces are in `UltConfig`. Every class sounds different: all of them are in one file from `tools/ult_sounds.py`, uploaded by hand under the group that owns the game (as .wav: the site refused the .ogg); its id is `AssetConfig.Sounds.Ult`. `UltConfig.Sounds` says which slice is whose, and which stock sounds stand in if it does not load. The Jester's cards have grins on them and never suits, numbers or bets: Roblox restricts gambling content |
| Telling players what a class does | `ClassShowController`: who you are when you pick one and as a run begins, F's name, effect and time left while it runs, a glow round the screen, and flames on others using theirs (the `Using` attribute, set by `LoadoutService`). The words are `Plays`, `Ability.Short` and `Ability.During` in `ClassConfig`; the podium signs use them too |
| A card for one class only | `Class` on it in `UpgradeConfig`. `Ceiling` is where it stops for the Scout, who has no other limit. Until it has a trinket of its own, name the one it borrows in `CharmConfig.Shared` |
| Fire, frost, shock numbers | `ElementConfig` |
| Burning and freezing enemies, burning ground | `ElementService`. Shock and team combos are in `CombatService` |
| **Counting what players do**, results, leaderboards | `StatsService.Count` for a run and for good, `LeaderboardService` for the global lists, `StatsController` draws all of it, `StatsConfig` lists the rows and boards, one for the highest wave on each difficulty with Nightmare as the main one. Studio uses its own `_Studio` lists |
| **Anything that hurts a player**, being down, being picked up | `HurtService.Hurt`. Never call `TakeDamage` on a player: it would skip the hit marker and the downed state |
| What a gun evolves into | `EvolutionConfig`. `GunConfig` makes each a gun of its own; use `GunConfig.BodyOf(id)` for its mesh, moves and `GunInfo` |
| F on the client | `AbilityController`; the grapple and dash themselves are in `MovementController` |
| How each gun moves when fired, reloaded and drawn | `GunMoves`, plain keyframe data |
| Gun bodies | Modelled by `tools/blender_guns.py`, uploaded by `GunPublisher`, copied by `GunMeshes`. `GunModels` makes the server's Tool: Handle is the grip, barrel along -Z, `Muzzle` and `LeftGrip` attachments |
| Owned guns, ammo, fire rate, levels, cards | `LoadoutService` |
| Crystals and who reached them | `CrystalService` |
| Hits, damage, explosions, coins | `CombatService` |
| When powers fire, at whom, for how much | `PowerService` |
| Drawing powers in flight | `PowerController` |
| Trigger, reload, tracers | `GunController` |
| Running, air control, grapple | `MovementController`, with the rules in `MoveMath` |
| Mouse lock, aiming, recoil, field of view | `CameraController`, and nothing else touches the camera |
| Run HUD, level-up choices, end screen | `RunHudController`. Kept bare on purpose; its look is `UI/Worn` and `Theme.Worn` |
| **Each class's own fight screen** | `Skin` builds and moves it, `HudConfig` has each class's lettering, bars and crosshair, `RunHudController.dress` puts it on. The pieces are 3D models: `tools/hud/sets.py` (Blender) pictures them, `pack.py` cuts them into one sheet per class in `tools/hud/sheets` and writes `HudAtlas`. The sheets are uploaded as images under the group; their ids are `AssetConfig.Images.Hud<Class>`. Without one, or if it will not load, that class has the plain screen (`Worn`). Few things on it, each richly made: do not add more. What stands above the health bar asks `Skin.Room` how high |
| Everything you carry, while Tab is held | `BuildController`. New run info goes here before it goes on the HUD |
| The charms on your guns, one per upgrade | `CharmConfig` for the places and sizes, `CharmRack` decides which gun, `ViewModelController` draws and swings them. Models: `tools/blender_trinkets.py`, in the guns' own materials, then `GunPublisher`. (Relics: `tools/blender_charms.py`.) A new upgrade needs a `T_<Id>` function there |
| **Pacts** | `PactConfig` (what each gives and costs), offered by `LoadoutService`. `Apply` changes numbers through `ClassConfig.Stats`, so both sides agree; `Rules` change what cards do, read with `PactConfig.Rule`. It must never require `GunConfig`: that is a loop |
| **How far beta players get** | `InsightService`, to Roblox analytics. Never renumber its funnel steps |
| **The lobby island** | `LobbyConfig` (where), `LobbyService` holds the run back and moves everyone between island and town, `LobbyController` draws the classes, portal, dais and travel screen |
| The class court | A floor and a podium for each class, west of the plaza. Modelled and baked by `tools/blender_court.py` into `CourtMeshData`, uploaded by `ClassPublisher` (the same line as the bodies) into `ServerStorage.ClassCourt`, and built by that line into the island in the place itself, so it is there while you edit. `src/server/ClassCourt.luau` does the building: it clears the trees, levels the ground and takes the old shrines away, and keeps all of it in `ServerStorage.BeforeClassCourt`, which `ClassPublisher.TakeDown()` puts back. In a place without it, `LobbyService` has it put up as the game runs, and until it has been uploaded copies of the old shrine stand in. You walk on plain unseen parts, listed as `SOLIDS` in the tool; heights are `LobbyConfig.PodiumTops` |
| Its shooting range, its shopkeeper | `RangeController`, `MerchantController`. Both are client only, and nothing in them is kept |
| **Pets and eggs** | `PetConfig` (every number; the DPS the user chose for each egg and rarity is in the comment above the pets, keep to it), `PetService` hatches, saves and fights, `PetController` draws everyone's, `PetMenuController` is the hatchery and its window. Who has which out is the `Pets` attribute on the Player. Models: `tools/blender_pets.py`; there is no uploader in the repo, they were uploaded by a one-off script |
| An enemy frozen solid | `ElementService.Freeze`, `enemy.SolidUntil`. Never bosses, their hands or catapults |
| A window that needs the mouse | `CameraController.SetFree`. Guns hold fire meanwhile |
| The sun in the sky, whose eyes follow you | `SunController`, numbers in `AtmosphereConfig.Sun`. Model by `tools/sun/pack_sun.py`, uploaded with `SunPublisher`. Its parts must be `RenderFidelity.Precise`: past 500 studs Roblox draws anything else at its roughest, and pieces of the face went missing. `MapService` puts out the sun, or the moon while there is no `ServerStorage.Sun` |
| The evil moon | `MoonController`, numbers in `AtmosphereConfig.Moon`, model by `tools/blender_moon.py` |
| **Town events** | `EventConfig`, `EventService` runs them, `EventController` draws them and the people (`VillagerMoves`) |
| What other players see you carry | `RigController`, from the `Rig` attribute `LoadoutService` writes |
| **Lairs in the forest and their relics** | `LairConfig` (where, when, who guards it), `RelicConfig`, `LairService` runs them, `LairController` draws the beam, ring and relic. `Relief` makes the horde falter meanwhile, or a lone player loses the castle: measured, do not remove it |
| Your own guns, hands and arms on screen | `ViewModelController`. Close to a wall it draws them smaller and nearer, so they do not poke through |
| Minimap | `MinimapController`, with the town outline measured by `MapService` |
| Drawing enemies and crystals | `HordeController` |
| Slime balls and the pools they leave; homing skulls, on the client | `GooController`; `SkullController` |
| How the bosses fight; what they leave in the world | `BossBrain` (the king, and hands the rest on by `Boss.Style`), `BoneLordBrain`, `AlphaBrain`, `MegaSlimeBrain`, and `BossKit`, which they share; `BossController` |
| The three staged bosses' bodies | Modelled by `tools/blender_bonelord.py`, `blender_alpha.py`, `blender_megaslime.py`, packed by `tools/pack_bosses.py` into `BossMeshData`, uploaded by `BossPublisher`: `require(game.ServerScriptService.BossPublisher:Clone()).Run()` in the command bar, game stopped |
| The bodies of the classes | Realistic low poly with painted colours. `ClassBody` puts one over the hidden avatar (`LoadoutService.showGun` asks), `ClassBodyController` bends it, slides a Zealot's pupils so they watch you and beats a Blood Knight's heart, `LobbyController` stands them on the podiums. Modelled by `tools/blender_classes.py` (the newest three in `blender_new_classes.py`, which it runs) into `ClassMeshData` and `ClassBodyConfig`, uploaded by `ClassPublisher`: `require(game.ServerScriptService.ClassPublisher:Clone()).Run()` in the command bar, game stopped. Pass `--keep` the names of the bodies you did not change, or all of them must be uploaded again. Someone who bends in other places than the rest has a table in `LimbsOf` |
| **The Zealot's axe** | `MeleeService` decides what a swing, a parry, heat and Sunfall do; `MeleeController` swings on your screen; `MovementController.Lunge` moves you. Sunfall is flown by `SunfallController` (through `MovementController.Carry`), drawn by `SunfallFX`, and its numbers and where one may land are in `SunfallConfig`; you go up and then fall where you look, which the client sends as `Steer` and `MeleeService` checks; `AxeMoves` is how the axe moves in your hands: Cleave, Slam, Backhand, Slam. The axe is a gun in `GunConfig` with a `Melee` table. Its mesh comes from `blender_new_classes.py` and goes up with `GunPublisher` |
| **A Zealot on fire** (the passive) | Numbers are `ClassConfig.Heat`. Kills heat them up, which shows on the axe (`ViewModelController.heatAxe`); at full heat they are ablaze: a blast as it starts (`Ignite`), a wave off every cleave (`Wave`), burning ground under every slam (`Ground`). `MeleeService` decides what each hits, `AblazeFX` draws them, and both ask `SunPath` which way a wave runs, so they agree. `ClassShowController.drawBlaze` is the name and the glow round the screen. By the bot it is as strong as the plain version it replaced, and they are ablaze about a third of the time |
| The Blood Knight's health for ammo, the Jester's changing gun, Last Laugh | `LoadoutService` (`bleed`, `conjure`, `curse`). Blood Rush is in `PerkService`. Numbers are in `ClassConfig`. **Never give the Jester anything a player bets, spins or draws for**: Roblox bans playable gambling and limits games that show it |
| Classes that cost Robux | `Pass` on the class in `ClassConfig`, and the pass of that name in `MonetizationConfig`. The server refuses a class without it (`LoadoutService`), and so does `ShopService` for its training |
| The Bone Warlock's raising and teleporting; his magic circles | `SpellBrain`; `CircleController` |
| Damage numbers | `DamageNumbers` |

- **`GunConfig.Resolve` is the only place a gun's final numbers are worked out.**
  Both sides call it, so the ammo on screen matches the ammo that counts.
- **A gun is known by its slot, not its name.** The same gun can be held twice, and
  each copy has its own Mark, element, ammo and reload. Never key anything by gun id.
- **Bullets against enemies are arithmetic, not raycasts.** `HordeController.Along`
  tests a line against every body. Eight guns through 150 enemies is too much for
  the physics engine. One raycast per bullet finds the wall.
- **Shots and damage numbers travel in batches**, twenty times a second. Do not send
  a remote per shot.
- **The client says what it hit, never how hard.** The server checks ownership,
  ammo, fire rate, range and that the enemy is really there. It does **not**
  check for walls in between.
- **Horizontal speed is driven by a `LinearVelocity`, not the Humanoid.** The
  Humanoid pulls you back to `WalkSpeed`, which would kill all momentum. Do not
  set `WalkSpeed` anywhere else; `MovementController` keeps it in step.
- **`CharacterService` does not know what a run is.** It fires `CharacterReady`
  and `LoadoutService` listens. The other way round is a require cycle.
- **The one time the view leaves your eyes is when you die.** `DeathController` lays down a copy of
  your class's body (`Fallen` has the pose) and looks at it from above through
  `CameraController.Watch`, which places the camera after Roblox's own has run. It is never
  `Scriptable`. Being down is still first person.
- **The game is first person only.** `CameraController` locks it. The gun you see is
  a local copy fixed to the camera; your real Tool is hidden from you and is what
  everyone else sees (the newest gun you took). Where each of the eight guns and
  four powers sits is `MOUNTS` and `PERCHES` in `ViewModelController`; everything
  shrinks a little per gun so the middle of the screen stays clear.
- **Parts that move are separate meshes** named `Group_Material`, such as
  `Slide_Steel`, turning about the `Pivots` in `GunInfo`. `GunMoves` animates groups.
- **The minimap cannot read the town from the client**, because the world streams in.
  `MapService` measures it once on the server and sends one attribute.
- **`ServerStorage.GunBodies` is live game content, like `EnemyModels`: never delete
  it.** It holds the uploaded gun, hand and crystal meshes. `CharacterService`
  shares a copy when the game starts.
- **To change a gun's shape:** edit `tools/blender_guns.py`, run it with `--out src`,
  then with the game stopped run
  `require(game.ServerScriptService.GunPublisher:Clone()).Run()` in the command bar.
  Only what changed is uploaded. Colours are in `GunMeshes` and need no upload.
- **A running game may not build meshes.** `EditableMesh` fails in Play, even in
  Studio, unless an experience setting is on. It does work from the command bar,
  which is why the uploader runs there.
- Sprint needs `StarterPlayer.EnableMouseLockOption = false`, set in the place.

## Waves and the castle

`WaveService` runs the game: wave after wave with no break, until the ward falls.
The next wave starts when this one is dead or its 45 seconds are up. What the HUD
shows is attributes on `ReplicatedStorage.RunState`. `WaveConfig` holds the road,
the ward's position, the enemy mix, the scaling and the crystals.

- **Enemies are not Instances on the server.** Each is a table in `EnemyService`,
  moved by arithmetic ten times a second, because a Humanoid each would cap a
  wave at a few dozen. `EnemyNet` packs them; `HordeController` draws them. There
  is nothing in Workspace on the server to find, touch or raycast.
- **An enemy is named by its number.** The client reports hits as ids and
  `EnemyService.Get(id)` answers. Damage goes through `EnemyService.Damage`.
- **`EnemyService.Spawn(kind, options)` is the only way enemies appear**, and only
  kinds in `WaveConfig.Order`. That order is the wire format: add to the end.
- **Every enemy needs a `Hitbox` in `EnemyConfig.Appearance`.** The sculpted
  bodies are all `CanQuery = false`, so without it bullets pass through.
- **An enemy spawned with a `Lair` option has nothing to do with the road.** It has a
  `Post`, state `Guard`, does not count in `CountAlive` or `GetBoss`, and can only be
  hurt from inside the ring (`EnemyService.CanHurt`). A new lair boss needs `Prowl`,
  not the road, for walking.
- **A boss comes every fifth wave**, sent by `WaveService`, never by the mix. The Goblin
  King, the Bone Lord, the Alpha and the Gorger (`WaveConfig.Bosses`) take turns in an order
  shuffled for each run. One whose body is missing from `EnemyModels` is left out. A boss's
  walk speed ignores the wave's speed-up.
- **Never a boss on the road and one in the camp at once; the user asked for that.** An
  empty camp shuts when a road boss is due (`LairService.MakeWay`). If someone is fighting in
  the camp, the road boss waits until that is over. The camp does not open while there is
  a boss on the road.
- **A staged boss cannot be hurt past the end of its stage** (`enemy.Floor`), and not at all
  while it changes (`Boss.Shield`). Each stage has a body of its own, `Alpha`, `Alpha_2`,
  `Alpha_3`, and `HordeController` swaps them in the middle of the move (`SwapAt`).
- **One boss can be several enemies**: the Bone Lord's hands, the Gorger's three pieces. A
  `Group` shares one health bar and pays once.
- **Chasing enemies steer round solid things** (`wayRound` in `EnemyService`): a short
  ray ahead at knee height, then a turn to whichever side is open. If every
  way is shut they go straight on rather than get stuck. On the road they do
  not check, which is why it must stay clear.
- **There are six routes** (`WaveConfig.Routes`), and each enemy takes one at random. `Never`
  lists kinds that would look silly on one: no Goblin King or wolves up the siege tower. The
  castle gate and doors are shut on purpose, so players cannot hide inside.
- **For testing in Studio**, set `CatapultAsk`, `TownAsk`, `EndAsk` or
  `BossAsk` (`"BoneLord"`, `"Alpha"`, `"MegaSlime"`, `"GoblinKing"`) on `RunState` from the server. `PetAsk` (`"Yeti:3,Fox:1"`) gives everyone those
  pets and `EggAsk` (`true`) opens eggs for nothing, and neither touches a save: Studio plays on
  your real one. `TrainAsk` (0 to 10) plays as if every skill had that level, and `NoRecord` keeps a
  run out of the best waves, and quests still count. **`ShopAsk` and `CoinAsk` ARE kept in the save**: see the end of `ShopService.
- **The road's width is measured at start** with raycasts to both sides, so the
  horde fills the street. If the streets or the castle gate move, redo
  `WaveConfig.Routes` and `WardPosition`: they are coordinates, not references.
- `WaveConfig.MaxAlive` is the performance dial. So are `ShadowPieces` (how many pieces of an
  enemy cast a shadow; a boss's all do) and `Ready` (how many bodies each player's game builds
  before they are needed).
- **`Quality` eases off what is drawn on a device that cannot keep up**, and puts it back: shadows,
  distant posing, shards and corpses. Looks only, never numbers. Your own level is the
  `Quality` attribute on your Player, 1 to 4.
- **Effect pieces come from `PartPool`**, not `Instance.new`: `Take` one, move it, `Give` it back.
  Do not `Destroy` or `Debris` one. `VFX` and `AblazeFX` use it; `UltFX` and `SunfallFX` are rare
  enough not to.

## Articulated enemies

**Nine are done: `Goblin`, `Slime`, `Skeleton`, `Wolf`, `GoblinWarrior`,
`GoblinKing`, `BoneWarlock`, `Boneling`, `Catapult`.** They are chunky low-poly bodies made in
December 2026 to one style, and that is the style for any new one. The three staged bosses,
`BoneLord` (a flying skull and two hands, no body: the user was firm on that), `Alpha` and
`MegaSlime`, have the same style with more polygons, which the user asked for. The Elite
Goblin was scrapped and the grim reaper rejected. A bomber was wanted once.
**Do not start one unasked.**

| Piece | Where |
|---|---|
| Body | `ServerStorage.EnemyModels.<Name>` — **in the place, NOT in this repo** |
| Poses | `GunGoblinMoves`, `SpitSlimeMoves`, `MageMoves`, `WarWolfMoves`, `SmgWarriorMoves`, `KingMoves`, `WarlockMoves`, `BonelingMoves`, `CatapultMoves` in `Modules/`: Idle, Walk, Attack, Flinch, Death and their timing numbers |
| How a body was made | `tools/blender_goblin.py` (also the shared toolkit), `blender_slime.py`, `blender_skeleton.py`, `blender_wolf.py`, `blender_warrior.py`, `blender_king.py`, `blender_warlock.py`, `blender_catapult.py`. The townspeople: `blender_villagers.py` |
| Lookup | `EnemyAnimation.Sets`, read through `EnemyAnimation.Get(rigName)` |
| Sharing | `EnemyService.shareBodies` copies each one in `WaveConfig.Order` to `ReplicatedStorage.EnemyBodies` when the server starts |
| Playback | `EnemyAnimationController`, told what to play by `HordeController` |

What each one does. Numbers are in `EnemyConfig`:

| | Attack | The answer to it |
|---|---|---|
| Goblin | Fires a gun; aim locks just before the shot | Move |
| Slime | Lobs a goo ball (`Ranged.Lob`). It hurts and slows whoever it touches, and hit or miss it leaves a pool that slows (`stepGoo` in `EnemyService`) | Change direction, jump the pools |
| Skeleton | A mage. Throws a skull that homes in (`Ranged.Chase`) | Shoot the skull: one bullet breaks it |
| Wolf | Crouches, then leaps from up to 36 studs (`Pounce`). Bites up close | Change direction, or shoot it mid-leap: it crashes and lies stunned |
| Goblin Warrior | Six-round SMG burst whose aim creeps after you | Keep moving, or use cover |
| Bone Warlock | Three homing skulls; raises Bonelings; teleports when hurt | Shoot the skulls, kill him first: his Bonelings die with him |
| Boneling | Runs in and swings a club | Shoot it, it is weak |
| Catapult | `CatapultBrain`. Stops in the field and throws goblins into the town. Main road only, the user asked for that | Destroy it |
| Goblin King | Rifle, grenades, slam, roar (`Boss` in `EnemyConfig`) | Leave the red circles, jump the shockwave |
| Bone Lord | Spits fireballs; its hands punch and fire. 2: no hands, swoops. 3: burns blue, rings of fire | Shoot the fireballs. Break both hands to skip stage 1 |
| Alpha | Slashes, leaps with a shockwave, howls for wolves. 2: on fire, leaps twice. 3: a ghost that appears beside you | Shoot it hard while it leaps: it falls and lies stunned, taking half as much again |
| Gorger | Hops onto people, spits goo, sheds slimes. 2: burning goo. 3: bursts into three | Leave the circles, jump the shockwave |

- **A skull shares the enemies' id numbers** and travels in `EnemyMoved`, so a
  bullet can name either. `EnemyService.freeId` keeps them apart.
- **A leap is server state** (`enemy.Leap`): Ready, Fly, Land or Knocked, sent as
  one `Leap` event each. While in the air an enemy is skipped by `settle`, which
  would otherwise pull it to the ground.
- **`Standoff` keeps a long body out of the player's face.** In first person the
  wolf filled the whole screen without it.

`GoblinMoves`, `SlimeMoves`, `SkeletonMoves` and `WolfMoves` belong to the old
bodies and nothing plays them. `EnemyRigs.luau`, which built bodies out of parts, is **deleted**.

**Because bodies live in the place, the repo alone cannot build an enemy.** A
missing template warns `ServerStorage.EnemyModels.X is missing` and that enemy
is invisible. Recover it from Roblox's version history or from
`RNGArmory.rbxl`.

What a template needs:

- A `PrimaryPart` root, and a `RestC0` attribute on every joint. A joint is a
  `Motor6D` or a `Bone`.
- A `HipHeight` attribute: how far the root sits above the ground.
- `Textured = true`. Colour is baked into the mesh, so part colour is no use and
  the hit flash uses a Highlight.
- **`Scale = 1` in `EnemyConfig`.** Poses are in studs and nothing rescales
  them, so any other scale breaks a rig.

**Poses say where things GO, not what angle a joint is at.** A pose places the
hands, feet, paws or slime shape in studs and `Apply` solves the limbs, so a
planted foot stays planted. Everything is rebuilt from `RestC0` each frame and
never compounded onto the live value. `GunGoblinMoves.Tools` is the shared limb
solver; no poses are shared. Each enemy gets its own animations, made from scratch.

**The blow or the shot goes at the right frame**, at `AttackDuration * AttackImpactPhase`,
read from the same set by server and client:

| | Duration | Goes at |
|---|---|---|
| Goblin | 1.25s | 0.55s |
| Slime | 1.45s | 0.81s |
| Skeleton | 1.6s | 0.96s |
| Wolf's bite | 0.95s | 0.40s |
| Goblin Warrior, first of six | 2.0s | 0.60s |
| Bone Warlock's skulls | 2.3s | 1.29s |
| Boneling | 0.95s | 0.47s |
| Goblin King's rifle, first shot | 2.7s | 0.75s |

A bite is checked again at impact, so backing off dodges it. A leap hits
whoever its claws pass close to on the way. A player who has just been hit cannot be hit again for 0.3 seconds, or
a crowd would kill in one frame.

**Nothing animates beyond 220 studs** (`DETAIL` in `EnemyAnimationController`), so from the village
spawn the whole zone looks frozen. That is the gate working, not a bug.

Before that, far bodies are posed only every few frames.

**Bodies are copied from `ReplicatedStorage`, not streamed.** That is why
`HordeController` waits for the game to load first: a body copied half-arrived
would never animate.

**Known limit:** bodies stay level on slopes, so the long wolf's legs can sink
into a hillside.

**Working on the next one:** show the body, then every animation including the
hit reaction and the death, on a preview in Studio, and wait for the user's yes before it goes
in the game.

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

- **Always offset from the stored rest**, never compound onto the live value; it
  drifts within seconds.
- **Solve poses by measurement, in a live preview.** Guessed angles have been
  wrong every single time.
- **Independent axis sweeps do not compose.** Rotations multiply, so test whole
  candidate poses rather than adding up separately measured angles.
- **Give the joint chain time to settle before reading positions**, and prove
  the wait is long enough before trusting a sweep.
- **Seat a model on the thing that touches the ground**, not on its bounding
  box. The wolf's lowest point was once its tail.
- **A hilt must sit ON the fist, and fingers must cross the weapon.** Derive
  both from the grip's own axis; world-axis guesses are meaningless on a hand
  rotated by a whole arm chain.
- **Check a skinned mesh in its most extreme pose.** The wolf's tails were fused
  to its back legs, which only showed when it ran.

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

`Lighting` is night (`ClockTime 23.4`, `Brightness 2`) in
the Edit datamodel — that is what the place saves. The town is deliberately a
little brighter than the forest. **`AtmosphereController` applies profiles at runtime**,
blending fog and ambient by player position across `AtmosphereConfig.BoundaryZ`.

Tune `AtmosphereConfig`, never `Lighting` directly. Two traps documented there:
an `Atmosphere` object **overrides legacy `FogStart`/`FogEnd` entirely**, and the
controller adopts an existing `Atmosphere` rather than adding a second, because
two of them fight.

**Fog must keep enemies visible at engagement range.** Guns
reach 80 to 500 studs, and only the near half of that has been tested. An early Wilds profile (`Density 0.72 / Offset 0.40`) hid everything past ~40
studs. At night Wilds is `0.39 / 0` and Village `0.36 / 0`. The blocks at 30/60/90/95 studs
were tested on the older daytime fog; at night only wave 1 and 2 have been looked at.
`Offset` is the dial that pulls fog toward the camera — lower it to buy back the
near field. Re-run that test if you retune.

## Layout

```
src/
├── shared/          → ReplicatedStorage
│   ├── Config/      Designer-tunable values. No magic numbers in services.
│   └── Modules/     Shared utilities, types, the remote manifest
├── server/          → ServerScriptService
│   └── Services/    34: AlphaBrain, BoneLordBrain, Boon, Boost, BossBrain, BossKit, CatapultBrain, Character, Combat, Crystal, Data, Element, Enemy, Event,
│                       Hurt, Insight, Lair, Leaderboard, Loadout, Lobby, Map, MegaSlimeBrain, Melee, NetGuard, Pass, Perk, Pet, Power, Quest,
│                       Replication, Shop, SpellBrain, Stats, Wave
└── client/          → StarterPlayerScripts
    └── Controllers/ 54: Ability, Atmosphere, Bag, Board, Boon, Boss, Build, Camera, CharmRack, Circle, ClassBody, ClassShow, CoinShop, Cosmetic, DamageNumbers, Difficulty, Down, EnemyAnimation,
                        Event, FX, Gifts, Goo, Gun, HatchCard, Hatchery, Horde, Hurt, Lair, Lobby, Login, Melee, Merchant, Minimap, Moon, Movement, Perk, Pet, PetHud, PetMenu, Potion, Power, Quest, Sun,
                        Range, Rig, RunHud, Skull, Stats, StoreKit, Training, Treasury, UI, ViewModel, Wheel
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

- **Both zone gates are decorative.** The village gate and the Zone 2 gate carry
  `RequiresPower = 1200`; nothing reads it, so players walk through.
- **The classes are balanced only by a bot playing alone on Normal** (`tools/testbot`, Studio only), which loses the
  castle on about wave 13 to 16. The user's order: Scout, Sheriff and Gunner equal; Warlock, Blood Knight and Jester a
  little better; Zealot a little better again. Runs are meant to end by the castle falling.
- **Pets were made much weaker on 2 January 2027** and have not been played in a run since.
- **The server still holds 50 players.** It should be 4, which the user sets on the Creator Dashboard.
- **The Zealot's pass has no id yet** (`MonetizationConfig`, `Zealot`, `Id = 0`), so nobody can buy it. In Studio
  the other passes' rules apply.
  The cards that belong to one class or to Hex borrow other upgrades' trinkets.
- **Easy, Hard and Nightmare are estimates from Normal.** Teams, voting with several players and the
  classes' training have not been tried.
- **The boss arena is unused.** Bosses march down the road instead.
- **Audio is only stock Roblox gun, hook and card sounds.** Every uploaded id in
  `AssetConfig` is `0`.
- **Other players do not see your arm tilt with your aim.** Bullets go where you look.
- **The village has no NPCs** outside town events. Buildings are furnished but empty of people.
- **Mobile is untested on hardware.**

## Outstanding manual steps

These cannot be done from code. Ask the user; do not work around them.

- [ ] **Decide on `Lighting.LightingStyle`.** It is `Soft` today. `Realistic`
      gives sharper light and shadow but costs performance.
- [ ] **Enable Studio Access to API Services** — File → Game Settings →
      Security. Until this is on, every DataStore call fails.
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
local EnemyService  = require(Services.EnemyService)   -- THROWS: a module it needs is missing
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
