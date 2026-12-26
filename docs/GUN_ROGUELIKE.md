# Gun roguelike — the brief

## The goal in one line

**Fly around a medieval town with a grapple and a gun while waves march on the
castle, getting stronger every wave until it falls.**

Asked for on 22 December 2026. It replaces the eight melee classes completely; the
four classes below are new and much smaller.

## The loop

1. **Everyone picks a class**, which decides their first gun, a passive and what F
   does. Anyone who has not picked after 40 seconds gets their last one. 6 seconds
   later, wave 1.
2. **A horde** comes out of the forest, through the south gate, up the streets
   and attacks the **ward**: the wall of light across the castle gate. About 40
   in wave 1, 14 more each wave, up to 150 alive at once. Every fifth wave is
   goblins only, half as big again, and led by the Goblin King.
3. **There is no break.** The next wave comes when this one is dead, or after 45
   seconds if it is not. Wiping one out in time heals the ward 8%.
4. Everything that dies drops a **crystal**. Walking near one takes it, and the
   experience is shared by the whole team.
5. Each level gives everyone **one of three cards**: one more gun, a stronger Mark
   of a gun you own, a power, or an upgrade. Cards sit along the bottom of the screen
   while you keep fighting.
6. The ward reaches zero: the run ends, everything resets, a new run starts.

Each enemy asks something different of you:

- **Goblin** shoots. Keep moving.
- **Slime** lobs goo where you are heading, and it slows you. Change direction.
- **Skeleton** throws a skull that hunts you. Shoot it: one bullet breaks it.
- **Wolf** crouches, then leaps from up to 36 studs away. Change direction, or
  shoot it in the air and it crashes down stunned.
- **Goblin Warrior**, from wave 4, fires six-round SMG bursts. Keep moving, or use cover.
- **Bone Warlock**, from wave 6, throws three hunting skulls, raises **Bonelings** that
  run in and club you, and teleports when hurt. Kill him first: they all fall apart
  with him.
- **Goblin King**, every fifth wave, never leaves the road. Step out of the red circles,
  jump over the shockwave from his slam. Below half health he gets angry and calls
  Goblin Warriors.

An enemy chasing you walks round walls and props, so there is cover to use on the
battlefield in front of the gate.

**Damage numbers** are whole numbers. Quick hits on one enemy add up in a single
number: white is a hit, gold a critical, red the kill.

Nothing in a run is saved except coins, kill counts and the best wave.

**First person only.** You see everything you carry; other players see your
character holding the newest gun.

## Classes

| Class | Starts with | Passive | F |
|---|---|---|---|
| Scout | Sidearm | 15% faster and one more air jump. Every 1% of extra speed is 1% more damage | **Grapple** |
| Sheriff | Hangman (revolver) | Every pistol carried makes all guns fire 15% faster | **Quick Draw**, 6 s: dash, refill every magazine, every shot is a critical hit for 2 s |
| Gunner | Hornet SMG | 30% bigger magazines. Every 4 rounds held, over all guns, is 1% more damage | **Overdrive**, 16 s: refill every magazine, then 50% faster and no ammo used for 5 s |
| Warlock | Tome of Seekers | Every spell book and every power carried is 10% more damage | **All-Seeing**, 14 s: refill every magazine, then every shot from every gun finds an enemy for 5 s |

Any class can carry any gun. A class only makes some cards turn up more often
(`Favours` in `ClassConfig`), as do guns and elements you already carry.

## Elements and spell books

- From wave 2, about half of the ordinary gun cards come with an element. It
  belongs to that copy of the gun.
- **Fire** burns for 40% of each hit. **Frost** slows by 40%. **Shock** has a 30%
  chance to jump to two more enemies for half damage.
- Six upgrades improve them, offered only once you carry that element.
- **Spell books take a gun slot** and are guns in every other way: Marks, ammo,
  and every upgrade works on them. Each is a gun built round a book:

| Book | Looks like | Fires | Reload |
|---|---|---|---|
| Embers | Flamethrower; the burnt cover is a mouth | A cone of fire | Fuel tank swapped, book chews |
| Winter | Cannon; the book is the breech and faces you | A fan of ice | Cover opens like a vault door, ice shard rammed in |
| Storms | Coil rifle; the book stands in the top | Lightning from the sky | Book thrown up, flips, drops back in |
| Seekers | Revolver; the cylinder is a wheel of pages | Darts that find a target | Wheel jumps out and spins, the eye watches |

## Guns and powers

- **You hold every gun you take, up to 8, and they all fire at once** where you aim,
  each at its own rate with its own ammo. Taking the same gun again gives you two.
- Every gun has its own firing, reload and draw animation.
- **Powers fire by themselves** when charged, at enemies you could see:

| Power | On screen | Does |
|---|---|---|
| Fireball | Open hand, left | Homes in on an enemy and explodes |
| Chain Lightning | Open hand, right | Jumps between four enemies |
| Mortar Arm | Arm from the top left | Lobs grenades into the thickest crowd |
| Saw Arm | Arm from the top right | Throws a blade that cuts there and back |

- A power goes up to Mark 6, and throws one more at Marks 3 and 5.
- The reference is the game Vampire Hunters.

## Controls

| Input | Does |
|---|---|
| F | Your class's ability. For the Scout: hold to grapple, let go to fly on with the speed |
| Shift | Sprint |
| Space | Jump, again in the air for a double jump, on the rope to let go |
| Mouse 1 / Mouse 2 | Fire everything / zoom in with tighter spread |
| R | Reload every gun. Empty ones reload by themselves |
| T | Automatic fire on or off |
| 1-3 | Pick a class, or take a card |

## Rules the movement must keep

- Steering never takes away speed above your run speed. The ground bleeds it
  slowly, the air barely at all, and jumping as you land keeps it.
- The hook gets you there. It must arrive within about a second and never orbit.
- Letting go keeps everything you gained.
- Players and enemies do not collide, so nothing stops you dead.
- Speed is always eased, never stepped, and the same at 30 and 144 frames a second.
- Kerbs, stairs and small drops are walked, not fallen off, and the camera glides
  over them.

## Where the numbers are

`ClassConfig`, `ElementConfig`, `GunConfig`, `PowerConfig`, `UpgradeConfig`, `WaveConfig`, and `Movement` / `Grapple` in
`GameConfig`. Balance came from simulated players, who are weaker than real
ones: Simon alone reached wave 31 where they managed 18, so late waves were made
tougher. With one bot, the first three classes start losing the ward around wave 16.
Expect to retune it.
`WaveConfig.MaxAlive` is the performance dial.

## Not done

- Other players do not see your arm tilt up and down with your aim.
- Sounds are stock Roblox ones.
- The server does not check walls between shooter and target.
- The later enemies have not been balanced with real players.
- Nothing spends coins.
