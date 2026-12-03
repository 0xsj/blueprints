# Dungeon run

Status: implemented in `blueprints/dungeon-run`. The rules, the room layout
and the agreement between the content and the models are checked by headless
tests under Godot 4.7.2. The scene was exercised on macOS with synthesised
touches on 2026-11-25: starting from the menu, choosing a party, starting a
run, pulling a pack and using an ability. Device evidence is in
[readiness](../../docs/READINESS.md).

A party of heroes fights through a dungeon against a clock. The player
chooses which packs of enemies to pull and how many at once, which enemy to
attack, when to use each hero's ability, and when to move on. Every boss
must die and enough of the rest; finishing in time moves the player's key
to a higher, harder level. The heroes, enemies, dungeons, affixes and
upgrades are content in `data/dungeon.json`; the rules below are the same
for any content.

## Content

- A hero has a role (tank, healer or damage), health, damage a tick, healing
  a tick, armor (the share of a hit that gets through), cleave (the share of
  its damage every other enemy in the fight takes) and one ability.
- An ability has a kind and a cooldown: a shield (the hero's own damage
  taken is multiplied by its value for its ticks), a heal (every living hero
  regains its value as a share of full health), a burst (the hero's damage
  is multiplied by its value for its ticks) or an interrupt.
- An enemy has health, damage a tick, a count toward the forces and
  optionally a cast: how long it takes, how long between casts, its damage,
  who it lands on, and whether it can be interrupted.
- A dungeon has a time limit, the forces it requires, and sections in
  order. A section has packs; a pack is some enemies and may be a boss.
- An affix applies to every run at or above its level. It has modifiers, a
  kind (bursting or bolster) with a value, or both.
- An upgrade has a cost, the upgrades it needs first, and modifiers.
- A party is one to `party_size` different heroes. No role is required.
- The rules may give a `champion_chance` (none without it), with
  `champion_health` and `champion_damage` (each 1 or more, 1.5 and 1.25
  unless said) and `champion_forces` (a whole number, 2 unless said).
- A dungeon must hold at least the forces it requires. Content with a
  mistake is refused, with every problem listed by location.

## A run

A run is made for a dungeon, a key level, a party, a seed and the upgrades
owned. Health and damage are whole numbers; every amount is rounded to the
nearest when it is worked out.

- Enemy health and damage are multiplied by `1 + level_health_step` and
  `1 + level_damage_step` for each level above the first. Heroes do not
  change with the level.
- Each enemy outside a boss pack is a champion with the content's chance.
  A champion's health is multiplied by `champion_health`, its blows and
  casts by `champion_damage`, and its count toward the forces by
  `champion_forces`. Who is one is drawn from the seed on a stream of its
  own, in the order the content lists the enemies, so the same seed gives
  the same champions whatever happens in the run, and a restored run finds
  them again without their being saved. A boss is never one.
- Each `step()` is one tick. Out of combat every living hero regains `regen`
  of full health. In combat, in order:
  1. Every living hero hits the focus for its damage and every other enemy
     in the fight for its cleave share of that. Every hero with healing
     then mends the living hero missing the largest share of health.
  2. Dead enemies leave the fight and their count is added to the forces.
  3. Every enemy still in the fight hits the first living tank, or without
     one the first living hero, reduced by that hero's armor. It then gets
     on with its cast.
  4. Heroes at no health fall.
  Then cooldowns and lasting abilities lose a tick, so each lasts exactly
  the ticks it says.
- The focus is the enemy chosen with `set_focus` while it is in the fight,
  otherwise the first enemy that joined it.
- A cast starts `every` ticks after the enemy joins the fight or its last
  cast ended, and lands `ticks` later on the whole party, on one living
  hero at random, or on the hero in front. Only the hero in front has armor
  against it. An interrupted cast does nothing and waits `every` ticks again.
- A hero who falls adds `death_penalty` ticks to the clock, and stands up
  with `revive_health` of full health when the fight is won.
- When every hero has fallen, `wipe_penalty` more ticks are added, the
  enemies in the fight recover fully and go back to waiting, and the party
  stands up at full health.
- The clock is the ticks stepped through plus penalties. Running out of
  time does not end the run.
- The run is done as soon as every boss is dead and the forces are met.

## Actions

Each returns an outcome; a refusal changes nothing and says why.

| Action | Effect | Refused when |
| --- | --- | --- |
| `pull(pack)` | Brings a pack's living enemies into the fight, even in the middle of one. The feed reports `pull`, or `pull_champion` when one of them is a champion | unknown pack, it is in another section, it is dead, it is already fighting |
| `set_focus(enemy)` | Chooses who the party attacks | the enemy is not in the fight |
| `use_ability(hero)` | Uses the hero's ability and starts its cooldown; an interrupt stops the focus's cast | unknown or fallen hero, still cooling down, the focus is not casting, the cast cannot be interrupted |
| `advance()` | Walks to the next section, taking `travel_ticks` during which the party recovers | in a fight, this is the last section, a boss here is alive, too few forces are left ahead to finish |
| `give_up()` | Ends the run unfinished | |

After the run is over every action is refused and `step()` does nothing.
There is no going back to an earlier section.

## Numbers that change

Affixes and upgrades change these through the modifiers addon. All start at
1: hero damage, hero health, healing, damage taken, cooldown, regen, enemy
health and enemy damage (for enemies outside boss packs), and boss health
and boss damage (for those inside them).

## Affix kinds

- Bursting: when an enemy outside a boss pack dies, every living hero loses
  the affix's value as a share of full health.
- Bolster: when an enemy outside a boss pack dies, every other such enemy in
  the fight hits harder by the affix's value, each time. It wears off when
  the fight is lost.

## The result

Once the run is over, `result()` gives: whether it was completed; chests,
which is 0 when out of time or given up, 1 within the time limit, 2 within
`two_chest` of it and 3 within `three_chest`; the key change, which is the
chests, or -1 with none; the level, the clock, deaths and forces; and valor,
which is `valor_per_level` times the level, doubled in time, and nothing
for a run given up.

## Progress between runs

`KeystoneProgress` holds the player's key level, valor, upgrades and best
runs.

- `record(result)` moves the key by the key change, between 1 and
  `max_level`, and adds the valor. A run in time at a higher level than the
  dungeon's best, or the same level faster, becomes its best.
- `buy_upgrade(id)` spends valor; it is refused when unknown, already
  owned, needing another first, or too dear. Every later run is created with
  the upgrades owned.

## Reading the run

- `hero(index)`, `pack(index)` and `enemy(id)` return plain values; a pack's
  state is waiting, fighting or cleared. An enemy says whether it is a
  champion and the forces it is worth; a pack's count is what its living
  enemies are worth.
- `feed()` keeps the 40 most recent happenings. `reported` counts every one
  since the run object was made, and `feed_since(reported_before)` returns
  those added since it was that number. None of this is saved.

## The suggested leader

`DungeonLeader.suggest(run, pull_size)` says what a simple leader would do
and `play` does it, for tests, captures and checking balance. In a fight it
interrupts a cast it can stop, heals when someone is below 40% or the party
below 65%, shields a hero below 60%, and uses a burst whenever it is ready.
Out of a fight it waits until everyone is at 85%, pulls every pack while the
forces are short and then only bosses, and walks on when nothing is left to
do. It will fight up to `pull_size` packs at once.

With the shipped content on three seeds and before there were champions,
the starting party led this way, one pack at a time and without upgrades,
finished both dungeons in time up to level 7 and lost nobody below level 9.
With champions the crypt was still in time at level 7 on the four seeds
tried, and over fifty seeds the foundry was in time at level 6 on all but
one and at level 7 on half of them. It could still finish the crypt at
level 11 and the foundry at level 8. With every upgrade it finished them to
levels 16 and 13, in time to level 8. Two packs at once was faster at low
levels and cost lives sooner. A party without a healer could not finish
level 1. That is one fixed way of playing, not a person.

## Saving

- `to_dictionary()` returns the whole run as JSON values, including the
  random stream, so a restored run continues exactly as the original.
  Progress saves the same way.
- `restore()` refuses anything that does not fit the content with
  `save_incompatible` and lists every problem. Nothing is repaired.

## Scene

- Landscape. A tick is half a second of play. The run only moves while it
  is being played: not on the menu, the pause screen or the screen where a
  run is chosen.
- The screen where a run is chosen covers the corner where the pause button
  is, so that button is put away while it is open and the screen has a
  small one of its own beside the party's heading.
- The section the party is in is drawn as one room seen from above its long
  side. The party stands at the left with the hero the enemies attack in
  front; the section's packs wait along the room, a boss in the middle of
  the far end. Walking on builds the next room and the party walks in. The
  camera starts on the party's end of the room; the rest is reached by
  dragging.
- Tapping an enemy that is waiting pulls its pack; the pack comes to the
  party. Tapping an enemy in the fight makes it the target, marked with a
  ring. An enemy that dies shrinks away; a hero who falls lies down until
  the fight is won.
- A champion's figure is 1.3 times the size of its kind.
- Every hero, every enemy that is fighting or hurt, and every champion even
  while its pack waits, has a health bar over it; a boss's is larger, a
  champion's is wider with a gold diamond at its end, and the target's is
  outlined. A caster shows
  its cast above that, filling as it winds up, with its name: yellow when
  it can be interrupted and grey when it cannot.
- A hero with a shield up stands inside a pale dome, and one with a burst
  running on a glow.
- Each tick of a fight, everyone in it leans into a blow, a moment apart. A
  figure that loses health flashes white. The target's loss is shown as a
  number over its head each tick; a hero's is shown only when a blow or a
  heal is at least 6% of its health.
- An enemy that dies leaves a puff of dust, larger for a boss. A heal
  spreads a ring of light from under each hero.
- The picture jolts when a cast lands, and harder when a boss falls or the
  party is beaten.
- A hero's card shows its health in red below 35%, an ability's button
  swells when it comes back, and the clock turns orange for the last 30
  seconds and red once the time is gone.
- Along the bottom is a card for each hero with its health and its
  ability's button, which shows the time left when it is cooling down. An
  interrupt can be pressed only while the target is casting something that
  can be stopped, and stands out when it can.
- The top left shows the time left, which turns red and counts up once the
  limit has passed, the dungeon and key level, the forces, the bosses left,
  deaths with the time they have cost, and the run's affixes. The last three
  happenings are listed beside it, or only the latest at the largest text
  size. The heroes' cards along the bottom share the width the screen has.
- The top right names the section and offers Move on, greyed out while the
  rules would refuse it, and Give up, which asks to be pressed twice.
- Before a run a screen offers the dungeons with the player's best run of
  each, any key level up to the player's own with the affixes it brings, the
  heroes to make a party from, and Upgrades, where valor is spent.
- When a run ends the results screen says whether it was in time, how the
  key moved and the valor earned, and Play again returns to choosing a run.
- Pulling, an ability, a cast beginning and landing, an interrupt, a pack
  or a boss going down, a death and a wipe each have a sound.
- Progress is saved whenever it changes, and a run in progress every five
  seconds and when play stops. On start, Continue returns to the run in
  progress or to choosing the next one; New game starts again from key
  level 1 after asking. Until the player has begun, the menu is shown over
  a room nobody is fighting in.
- Reduced motion puts every figure where it belongs at once and stops the
  blows, flashes, dust, rings of light and jolts. The numbers are still
  shown.
- A new player is shown five tips, each pointing at what it is about and
  done once the player has done it or pressed OK: what a run is for, tap a
  pack to pull it, use an ability, stop a cast (the caster first, then the
  lit button), and Move on once the way is clear. Show tips in Settings
  turns them off, or back on from the start.

## Languages

- The game is in English and Spanish. Its Spanish is `locale/es.po`, which
  is also what makes the settings offer a language; another language is
  another file beside it.
- Everything a player reads is translated: the clock panel, the
  happenings, the room and the way on, the hero cards, the words over
  casters, the screen where a run is chosen, the upgrades, the results,
  the tips, and the names of heroes, roles, abilities, enemies, casts,
  dungeons, rooms, packs, affixes and upgrades.
- The rules word each happening in English. The HUD words it again in the
  player's language; an entry carries a `subject` and a `detail` where its
  text names something, for that purpose.
- A hero's ability button and the dungeon's name in the clock panel wrap
  onto a second line; they are never cut off.
- Text built in code is built again when the language changes, the screen
  where a run is chosen and the upgrades included.

## Not provided yet

- Positions, movement and line of sight: a fight has no geography.
- Resources such as mana, more than one ability a hero, and enemies that
  choose their targets.
- Loot, and affixes that change from week to week.
