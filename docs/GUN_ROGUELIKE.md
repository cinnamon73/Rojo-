# Gun roguelike — the brief

## The goal in one line

**Fly around a medieval town with a grapple and a gun while waves march on the
castle, getting stronger every wave until it falls.**

Asked for on 22 December 2026. It replaces the eight melee classes completely; the
classes below are new and much smaller.

## The loop

1. **The lobby island.** Everyone starts on an island in the sky. Walk up to a podium to be
   that class, which decides your first gun, a passive and what F does, and change as often
   as you like. Once everyone stands on the dais in front of the portal, a 5 second count
   starts; one step off stops it. Then you are in the town, and 6 seconds later, wave 1.
   You come back here, as the same class, after a run.
2. **A horde** comes out of the forest and through the town by six routes (the front
   gate and four ways through the streets, a hole in the wall, a siege tower) and attacks the **ward**: the wall of light across the castle gate. About 20
   in wave 1, 11 more each wave, up to 150 alive at once. Every fifth wave is
   goblins only, half as big again, and led by the Goblin King.
3. **There is no break.** The next wave comes when this one is dead, or after 45
   seconds if it is not. Wiping one out in time heals the ward 8%.
4. Everything that dies drops a **crystal**. Walking near one takes it, and the
   experience is shared by the whole team.
5. Each level gives everyone **one of three cards**: one more gun, a stronger Mark
   of a gun you own, a power, or an upgrade. Cards sit along the bottom of the screen
   while you keep fighting.
6. The ward reaches zero: the run ends, everything resets, and it is back to the island.

Each enemy asks something different of you:

- **Goblin** shoots. Keep moving.
- **Slime** lobs goo where you are heading. If the ball touches you it hurts and slows you by 45%
  for 2.5 seconds. Hit or miss, it leaves a pool for 5 seconds that slows anyone in it by 35%
  and does no damage. Slows do not add up. Jump the pools.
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

- **Catapult**, from wave 4, comes up the main road, stops in the field and throws goblins
  over the walls until you destroy it.

An enemy chasing you walks round walls and props, so there is cover to use on the
battlefield in front of the gate.

**Damage numbers** are whole numbers. Quick hits on one enemy add up in a single
number: white is a hit, gold a critical, red the kill.

Nothing in a run is saved except coins, pets, kill counts, quests and the best wave.

**First person only.** You see everything you carry; other players see your
character holding the newest gun.

## Difficulty and training

Everyone on the dais votes, 1 to 4. Most votes win, and a tie goes to the easier one.

| | Enemy health | Damage to you | Enemies | Coins | Meant for |
|---|---|---|---|---|---|
| Easy | 0.75x | 0.8x | 0.9x | 0.75x | New players |
| Normal | 1x | 1x | 1x | 1x | The game as it is tuned |
| Hard | 1.5x | 1.65x | 1.05x | 1.5x | 20 levels of training |
| Nightmare | 2x | 3.8x | 1.1x | 2.5x | 35 levels of training |

**Training** (U on the island) makes one class better for good, for coins: health, damage,
criticals, speed, and one of its own. Ten levels each, 1,000 coins for the first and 40,000
for the last.

A run is meant to end with the castle falling; players just respawn. Balance by the wave it
falls on. Normal was tuned on 1 January 2027 with the bot in `tools/testbot`, alone and
untrained. The other three are estimates from it and have not been played.

## What makes runs different

**Pacts.** As waves 2 and 7 begin, everyone is offered three deals for the rest of the
run, on the same cards as a level up:

| Pact | Gives | Costs |
|---|---|---|
| One True Gun | Your best gun hits 3 times as hard and evolves at Mark 2 | It is the only one you can carry |
| Hoarder | Every gun card gives two | No more Marks |
| Glass Cannon | Double damage | Half your health |
| Blood Price | Criticals explode, and 10% more of them | A fifth of your health, and kills never heal you |
| Featherweight | 40% faster, two more air jumps | Half-size magazines |
| Pyromaniac, Frostbound, Stormbound | Every gun has that element, and it is stronger | No other element |

One True Gun and Hoarder are only in the first offer. No pact goes against a spell book
you already carry.

**Every wave varies** a little in size (12% either way), and in how common each enemy is.

Three bot runs with each pact alone ended on waves 10 to 19, against 14 to 18 with none.
Glass Cannon stood out: all three were still going at wave 18 or 19, with the most deaths.
Bots do not mind dying, so watch that one.

Special waves (night raids, treasure goblins and so on) were built and taken out again on
27 December 2026, before anyone played them: Simon did not want them.

## Classes

| Class | Weapons | Passive | F |
|---|---|---|---|
| Scout | One sniper rifle, for good | Fires 30% faster and hits 35% harder. No limit on its Marks or upgrades. Damage a kill did not need hits the next enemy. 50% harder from the air | **Grapple** |
| Sheriff | Up to six pistols | Each makes all fire 8% faster. A magazine's last round always crits. Killing the Wanted is worth damage | **Quick Draw**, 8 s: dash, reload everything, every shot a critical hit for 2 s |
| Gunner | Big guns and machines | 30% bigger magazines. Holding the trigger fills Barrage: 80% more damage, 25% less hurt | **Overdrive**, 16 s: Barrage and magazines full, 50% faster and no ammo for 5 s |
| Warlock | Up to four spell books | Books of one element make each other stronger, and so does one of each | **All-Seeing**, 14 s: reload, then every shot finds an enemy for 5 s |
| Blood Knight | Up to three guns | Never reloads. Shots cost health, never the last point, and kills give it back. The less health, the harder they hit | **Blood Rush**, 18 s: cannot die for 4 s and fires free, but goes down without enough kills |
| Jester | One cursed gun | Each reload turns it into another, sometimes an evolved one. Its Mark and the upgrades stay. Each old gun waiting adds 17% damage | **Last Laugh**, 14 s: every gun waiting fires along for 4 s, and then they are gone |
| Zealot (Robux) | A two-handed sun axe, no guns | A wide cleave, a slam, a backhand, a slam. Swings leap at what you aim at, even in the air, stop a third of the harm, and knock skulls and slime back. Kills heat you up: at full heat you reach further and burn what you hit until it has burned away | **Sunfall**, 15 s: shoot up to the big sun with every enemy marked below, and fall wherever you look, slowly at first and crushingly fast at the end. Nothing to press: a blast 46 studs wide each way and a crater that burns. Nothing can hurt you until just after you land |

What a class can carry is in its `Rules` in `ClassConfig`. Cards for one class only are in
`UpgradeConfig`. 

How strong they should be, as the user set it: Scout, Sheriff and Gunner the same; Warlock, Blood
Knight and Jester a little better; Zealot a little better than those. Judge it for a real player
who moves. The bot alone on Normal lost the castle on wave 13 to 16 with all of them except the
Warlock, who reached 22 and was made weaker after.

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

## Evolutions

Every gun has one evolved form. A gun at Mark 3, plus the one upgrade or power it
needs, puts an evolution card first in the next offer. Cards say what they lead to
along the bottom, so there is something to aim for from the first pick.
`EvolutionConfig` lists all eleven; an evolved gun is its old mesh in new colours.
Marks also favour the gun that already has the most, or eight guns would share them out.

## Charms

Every upgrade you own hangs on one of your guns as a small charm, so you can see your
build. Only you see them. Each gun has five places.

- An upgrade that would evolve a gun hangs on that gun. The rest are shared out evenly,
  and once hung a charm stays where it is.
- With more upgrades than places, the newest ones show.
- A charm grows with each stack, up to 40% bigger, and sparkles once it is full.
- They are made of the guns' own metal, wood and leather, with one glowing piece in the
  upgrade's colour. An earlier bright, blocky set looked like toys next to the guns.

## Lairs and relics

As wave 6 begins, and every fifth wave after until it is won, the Goblin King's camp in
the forest opens for two minutes. A beam of light and a mark on the map show where.

- Only people inside the ring can hurt him, and he never leaves. He has 60% of the
  health he would have on the road, with two warriors and five goblins about him.
- He drops the **King's Crown**: enemies that fall within 35 studs of anyone on the team
  leave double crystals. Touching it gives it to the whole team until the run ends. Yours
  sits on your first gun; friends wear theirs.
- **The horde falters while he is under attack**, by up to 85% with the whole team there
  and in proportion with fewer, and for 20 seconds after. In a simulated solo trip on
  wave 6 the castle came out at 4650 of 6000; without this it fell.
- Still to come: other bosses for the slime pool, the wolf den and the crypt, and trophies.

## Town events

From wave 3 on, every two or three waves, goblins leave the road for **Mad Barnaby's farm**
or for a **family shut in their house**. A beam and the map show where. Save them and
everyone gets a card, and a full heal (the farm) or a castle repair (the family). It is
optional, and the horde falters while you help. Numbers are in `EventConfig`.

## The lobby island

The class court is west of the plaza: Scout's lookout, Sheriff's jail, Gunner's sandbags, the Zealot's sun altar
at the far end, Warlock's books, Blood Knight's crypt and Jester's puppet theatre. What a class does is
written over it once you are close.
Besides the court and the dais: boards for highest wave, most kills and your own stats; a
shooting range with a 30 second challenge, for fun only; stepping stones to a lookout; the
lucky wheel; and the coin shop, where Fergus Pennywhistle (E to talk) sells potions, perks,
trails and auras. What he says is `Merchant` in `LobbyConfig`.

Down the left side: Treasury (M), Bag (B), Pets (P), Training (U). Down the right, level with
them: Gifts (G), Quests (J), Login (K). Under those is the starter bundle (N) for the first half
hour. H tucks it away at the edge.

## Pets and eggs

At the hatchery, right of where you arrive, E at an egg opens it there and then, and P anywhere
on the island shows your pets. The Forest Egg costs 25,000 coins, the Blood Moon Egg 125,000 and
the Sun Egg 400,000, and the odds are on the board over each. Pets are kept for good, copies
take one to level 10, and three come along on a run. They can fall, and do not heal by themselves.

There are 52. Some of them:

| Pet | Does |
|---|---|
| Cinder, Waddles, Nibbles, Buttoncap (Common) | Burns / slows / bites / heals you and friends |
| Hootspark, King Gloop, Sir Oinks (Rare) | Chain lightning / sticky goo / more coins per kill |
| Brrrutus, Boulderdash (Epic) | Freezes a crowd solid / jumps on it |
| Scorch, Ashes (Legendary) | Fire breath / saves your life once a run |
| Lil' Lunatic (Mythic) | Meteors |

Bosses only slow down; they never freeze solid. Everything is in `PetConfig`.

The DPS the menu shows at level 10. Level 1 is about 15% less:

| | Common | Uncommon | Rare | Epic | Legendary | Mythic |
|---|---|---|---|---|---|---|
| Forest | 8-13 | 16-24 | 30-40 | 48-55 | 63 | 73 |
| Blood Moon | 25-32 | 35-43 | 48-57 | 65-72 | 82 | 95 |
| Sun | 44-50 | 55-64 | 68-78 | 82-90 | 99 | 110 |

Nova 75, Sunday 90, Lucky 105, and the owners' own 153. In a run they start at 40% of that, reach
all of it on wave 6 and go on climbing. The user lowered these on 2 January 2027 and may change
them again. Equip Best in the menu takes the three with the most DPS.

## Quests and the daily login

Four daily quests and four weekly ones (J), easy to hard, picked from the lists in `QuestConfig`.
Weeks turn on Monday, 00:00 UTC. All four dailies give a free Blood Moon Egg, all four weeklies a
free Sun Egg. Nothing asks for a friend or for the Zealot, so everyone can finish them.

The daily login (K) is seven separate days: the next one is waiting whenever you come back, and
missing days neither skips nor resets anything.

## Playing together

- **Down, not out.** With a friend standing, a killing blow puts you down for 12
  seconds. A friend within 10 studs for 1.6 seconds gets you up at half health.
  G respawns instead. Enemies ignore anyone down. Alone, you simply die.
- **Team combos**, one player's element and another's hit: SHATTER (kill what a
  friend froze), DETONATE (critical on what a friend set alight), CONDUCT (shock
  what a friend froze). Any class can take part.

## Stats and leaderboards

When the ward falls, everyone's kills, Goblin Kings and pick ups are listed, most
kills first. **L** opens your lasting stats next to the global top 100s: highest wave
on each difficulty, and most kills. The first ten also stand on the boards of the lobby island,
where E changes the difficulty shown. Nightmare is the main one, and its champion has the statue.
The three who have given the most Robux have a stand of their own. Free places on it are kept by
figures in flashy outfits whose signs say "Donate Now to take this spot".

- A wave counts for you only if you were there by wave 3 of that run, so nobody gets
  onto the board by joining a strong team late.
- Scores are sent when a run ends, when you leave and when the server closes. The lists
  are read again every two minutes, and soon after a run.
- Studio keeps separate lists, so testing never reaches the real ones.

## Getting hit

A red arc round the crosshair points at whatever hurt you and turns as you do.

## Controls

**L** opens stats and leaderboards.

| Input | Does |
|---|---|
| F | Your class's ability. For the Scout: hold to grapple, let go to fly on with the speed |
| Shift | Sprint |
| Space | Jump, again in the air for a double jump, on the rope to let go |
| Mouse 1 / Mouse 2 | Fire everything / zoom in with tighter spread |
| E | Talk to the shopkeeper or use an egg on the lobby island |
| P | Pets and eggs, on the lobby island |
| R | Reload every gun. Empty ones reload by themselves |
| T | Automatic fire on or off |
| 1-4 | Pick a class, or take a card |
| G | Respawn instead of waiting, while down |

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
`HealthLate` makes each wave after 9 tougher again, because that is when guns evolve.
Bots that dodge half of what is aimed at them and build on purpose now fall around
wave 18 to 28 alone; ones that pick at random, around 14. Nearly all the damage
players take is goblin gunfire.
`WaveConfig.MaxAlive` is the performance dial.

## Not done

- Other players do not see your arm tilt up and down with your aim.
- Sounds are stock Roblox ones.
- The server does not check walls between shooter and target.
- The later enemies have not been balanced with real players, nor have evolutions,
  revives or team combos. None of these four has been seen in a running session yet.
- The pet numbers of 2 January 2027 have not been played in a run.
- Quests for skulls, wolves shot in the air, levels, elites, classes, eggs, spins, potions and
  reaching a wave have not been seen counting yet.
- The server still holds 50 players. It should be 4, set on the Creator Dashboard.
- Nobody has tried the ready-up on the lobby island with two or more players.

## Beta

- **Controllers**: the D-pad takes cards, pushing the stick all the way sprints.
- **Phones**: automatic fire is on from the start, the stick sprints, the jump button does
  air jumps. Never tried on a real phone.
- **Saves**: a server that crashes holds its players' saves for 5 minutes, not 15, and
  someone rejoining quickly is waited for instead of kicked.
- **How far players get** is on the Creator Dashboard, sent by `InsightService`: the onboarding
  funnel, `RunEnded` and `LeftOnWave`, both by class. Published servers only, a day behind.
- Not known: how hard it is for three or more people. Bots cannot tell us.
