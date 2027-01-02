# RNG: ARMORY — roadmap

**Direction: co-op gun roguelike in a medieval town.** See
[docs/GUN_ROGUELIKE.md](docs/GUN_ROGUELIKE.md).

> ### These phases are provisional
>
> The direction changed once already — the project began as an RNG equipment
> RPG, and Phases 1–5b were built for that shape. What follows is the current
> best plan, not a commitment. Expect it to be reordered, cut and added to as
> the game is played and decided on.
>
> **Preserve what works.** New features adapt the existing game; they do not
> justify rebuilding it.

---

## Done

| Phase | Scope |
|---|---|
| 1 | Foundation — structure, config, remotes, data schema, saving, UI shell |
| 2 | ~~RNG~~ — **removed**, see below |
| 3 | ~~Inventory~~ — **removed**, see below |
| 4 | Combat — weapons, attacks, damage, enemy AI, rewards |
| 5 | World — village, castle, paths, lighting, dressing |
| 5b | **Zone 1 rebuild** — the wilds beyond the gate, on voxel terrain |

### Phases 2 and 3 were removed, not demoted

Both collaborators decided to strip rolling rather than keep it as a
between-wave reward. Deleted: `RNGService`, `MultiplierConfig`, `RarityConfig`,
`ItemConfig`, `ItemInstance`, `ModifierConfig`, `EquipmentService`, and the
roll, inventory and gear controllers. `profile.Inventory`, `profile.Equipment`,
`profile.Luck` and `profile.Pity` are gone from the schema.

Classes replaced all of it, and were removed in turn on 22 December 2026 when
guns replaced them.

### Phase 6 — the run loop — built, needs playing

Hordes up the road to the castle gate with no break between waves, 7 guns held
up to 8 at a time, 4 powers that fire by themselves, 24 upgrades, 4 classes, elements and spell books, a minimap, crystals and shared levels that pay cards, momentum movement with an F
grapple, and a castle ward that can fall.

### Phase 5b as built

Five review checkpoints, all complete.

| | Stage | Result |
|---|---|---|
| 1 | Perimeter and terrain | Cliffs, ravine, hollows, battlefield scarring, arena bowl. World sealed all round. |
| 2 | Route and combat spaces | Walkable spine plus four spurs, nothing over 26°. 14 spawn markers wired to the attribute contract *(17 today)*. |
| 3 | Structures | Goblin camp and outpost, 3 watchtowers, trench works, ruins, siege engine, slime pond, arena, Zone 2 gate. |
| 4 | Vegetation | 234 trees by chapter, 452 bushes and tufts, 451 boulders, logs, stumps, dead trees on the battlefield. |
| 5 | Atmosphere | 21 torch posts, 4 junction cairns, glowing fungus. Wilds fog retuned against measured visibility. |

At completion: **4,337 parts (72% of the 6,000 budget)**, zero holes over 5,625
samples, zero floating parts, every `EnemyId` resolving. Zone 1 has grown since,
to **4,498 parts and 17 spawn markers**, with the skeleton camp and wolf den
added on top of the phase plan. All 17 ids still resolve.

Also done outside the phase plan: the **village floor converted to voxel
terrain** with the roads painted into it and the `Paths` folder deleted, the
**outer treeline** bridging the village wall to the Zone 1 hills, the **skeleton
camp and wolf den** added to Zone 1, the atmosphere moved to a **dark overcast
afternoon**, and the **enemy rework** begun — see below.

### World overhaul — done

Since Phase 5b the town was rebuilt from scratch (uneven street layout, 24
furnished buildings you can enter, climbable walls, towers and castle, a farm)
and Zone 1 became a dark mystic forest with new trees, camps, paths, river and
slime pool. The old battlefield was removed, and in December 2026 a new one was built
in front of the walls: barricades along the road, a ruined watchtower, siege
wrecks, an army camp and a graveyard. The counts in the table above describe
the original build; the README has the current ones.

### Lobby, routes and town events — done, 28 December 2026

- **Lobby island**: class shrines, ready-up dais and portal, leaderboards, shooting range,
  lookout. It replaced the ring in the plaza.
- **Six routes** to the castle, among them a hole in the wall and a siege tower, and the
  castle itself is shut, so one safe spot no longer wins.
- **Catapults** that throw goblins over the walls, and **town events**.
- Other players see everything you carry, and crystals go after two minutes.

### Night, moon and pets — done, 28 December 2026

- The town and forest are at night, with crystals and an evil moon that watches you.
- **Pets**: 12, from two eggs bought with coins at the island's hatchery. Two fight beside you.

### Enemy rework — done

Every enemy was rebuilt in one chunky low-poly style, with animations made
from scratch.

| Enemy | State |
|---|---|
| Goblin | Done. Carries a gun |
| Slime | Done. See-through; spits goo balls that slow you, and bursts when it dies |
| Skeleton | Done. A mage; its skull homes in on you, and one bullet breaks it |
| Wolf | Done. One tail, scarred; leaps from range, and a hit in the air stuns it |
| Goblin Warrior | Done. Six-round SMG bursts |
| Goblin King | Done. The boss: a rifle in one hand, a grenade launcher in the other |
| Bone Warlock | Done, new. Three skulls at once, raises Bonelings, teleports when hurt |
| Boneling | Done, new. Small, runs in and clubs you. Falls apart when its warlock dies |
| Catapult | Done, new. Stops in the field and throws goblins into the town |
| Elite Goblin | Scrapped |

**Wanted next**, names not final: a skeleton grim reaper boss, a mega slime, an
alpha wolf and a bomber.

Each has idle, movement, attack, hit reaction and death, with the shot or the
blow timed to its frame. See CLAUDE.md, "Articulated enemies".

---

## Next

### First — play it and tune it

The numbers came from simulated players. Movement feel, gun feel and difficulty
all need people.

### Phase 7 — defenses and the village as a fort

- ~~Somewhere for players to actually hold.~~ **Done** — the fortifications
  were rebuilt for player use: 5 stair flights up from inside the town, a
  continuous walk round the whole wall, and stairs inside every tower up to its
  deck. What is still missing is a *reason* to
  be up there — nothing about combat rewards holding the wall yet.
- Buildable or repairable defenses, if that fits
- Making the gate a real choke point rather than an open arch
- Enforcing `RequiresPower = 1200` on the gates, which currently nothing reads

### Phase 8 — the Goblin King

He is in the game and comes every fifth wave.

- ~~Multiple attacks with visible telegraphs~~ **Done**
- ~~A change at a health threshold~~ **Done**: he gets angry below half
- ~~On-screen boss health bar~~ **Done**
- Still open: a rare loot table, server-wide announcement on an exceptional drop

### Phase 9 — something to keep between runs

The coin shop is built on the lobby island and has a shopkeeper, with COMING SOON across
it: it needs something to sell. Until then coins only hatch pets. Permanent unlocks, starting guns or
cosmetics are the obvious uses. Quests, dailies and zone travel may not survive.

### Phase 10 — polish

Audio throughout, VFX for rare reveals and boss phases, toast notifications,
settings panel, first-join tutorial.

### Phase 11 — monetization

Gamepasses, developer products, `ProcessReceipt` handled safely, cosmetics.

### Phase 12 — full test pass

Join, leave, rejoin, data integrity, multiple players, remote spam, invalid
payloads, shutdown mid-session, mobile layout and touch targets.

---

## Polish backlog

Everything here **works**. It is placeholder quality. None of it is blocking.

### The world

- **NPCs** — only Mad Barnaby, the family in the town event and Fergus Pennywhistle in the
  lobby shop. The market has stalls and wares but nobody tending them.
- Zone 2 exists only as a gate.

### Animation

Your own guns have a firing, reload and draw animation each. Other players still
see the stock hold pose: the arm does not follow the aim, and nothing reloads.

Enemies stay level on slopes, so the wolf's legs can sink into a hillside.
Tilting bodies to match the ground would fix it.

### GUI

Consistent spacing pass, and a panel for Settings, which does not exist. Mobile designed
for but never tested on hardware.

---

## Ideas to add

Wanted, not started, in no fixed order:

- **Real sounds**: guns, hits, eggs opening, the wheel ticking, dark forest music. The user picks or uploads them
- **Blood Moon waves**: now and then the moon turns red, enemies are tougher and coins pay double
- **Moon final boss**: the evil moon comes down and fights on a late wave
- **Bomber enemy**: runs at you and blows up

---

## Known gaps

- **The newest enemies and the battlefield have not been balanced or tested by two real
  players together.**
- **Nothing animates beyond 220 studs**, so the zone looks frozen from the
  village spawn. Deliberate, but it reads as broken.
- **Both zone gates are decorative** — the attribute exists, nothing reads it.
- **Normal is balanced from a bot playing alone, one class at a time.** Easy, Hard and Nightmare are
  estimates from it. Teams and voting have not been tried.
- **Pets were made much weaker on 2 January 2027** and have not been played since.
- **The menus at the sides of the island have not been tapped on a phone.**
- **Mobile is untested on hardware**, and the world is now 9,824 parts with 435 light sources.
- **Only stock sounds**, and only for guns, the hook and cards.

---

## Manual steps (cannot be automated)

- Decide on `Lighting.LightingStyle` — `Soft` today, `Realistic` is sharper but
  heavier
- Enable Studio Access to API Services on any new place
- Upload audio and icons, paste ids into `AssetConfig`
- **Set the server size to 4** on the Creator Dashboard. It is 50
- **Refresh the place backup** at milestones and before anything destructive —
  File → Download a Copy, overwriting `RNGArmory.rbxl`. Not needed after every
  world change: the place is Team Create and Roblox holds the version history.
