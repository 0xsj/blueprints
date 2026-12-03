# Fight

Status: implemented in `kits/addons/fight`, extracted on 2026-12-03 from
the relic crawl and the realm walk, which each had a copy. Checked by
headless tests under Godot 4.7.2, and by both games' own.

`FightField` is a fight between one hero and enemies on ground seen from
above or behind. A game owns one, tells it the ground, the hero's numbers
and the kinds of enemy, puts enemies in, and steps it 30 times a second.
It takes its chances from the generator it is handed and reports what
happens to the event log it is handed.

## What a game gives it

- `hero`: speed, radius, reach, arc, attack_seconds and potion_heals.
- `skills`: each `around` (a reach) or `dash` (a distance), with damage as
  a multiple of the hero's and a cooldown.
- `kinds`: each enemy kind's life, damage, speed, radius, reach, windup
  and rest; `ranged` for one that shoots, with a shot speed; and a
  `volley` for one that also shoots when the hero is out of reach.
- `fighter`: whoever the hero is, answering `stat(id)`, `max_life()` and
  `armour_share()`.
- `ground`: answering `is_open(point, radius)`, `slide(from, step,
  radius)`, `is_clear(from, to)` and `toward(from, to, radius)`.
- Hooks, each optional: `fell(enemy)` when an enemy dies, for the game to
  count it and leave what it leaves; `died()` when the hero does;
  `wakes(enemy, away)` to decide whether one asleep wakes, in place of
  being within `wake_distance`; and `strays(enemy)` to say one has been
  led too far.

## The hero

- `steer(direction)` walks, never faster than a full push. `attack()`
  strikes once and `hold_attack(true)` goes on striking, as often as
  attack_seconds and haste allow. `halt()` stops both.
- A blow turns to the nearest enemy within a little beyond reach and
  lands on every enemy within reach and arc.
- `strike(enemy, times)` does the hero's damage times that, doubled on a
  crit, gives leech, wakes what it lands on, and calls `fell` on a kill.
- `use_skill(index)` fails with `no_skill` or `cooling`. A dash goes the
  way the hero faces as far as the ground allows, strikes what it
  passes, and nothing hurts the hero for a moment after. Cooldown
  shortens a wait by up to three fifths. `skill_wait(index)` is how much
  of the wait is left.
- `drink()` heals a share of full life and fails with `no_potion` or
  `not_hurt`. `potions` is the game's to fill.
- `hurt(damage)` is lessened by armour. At nothing the hero is dead,
  once, and `died` is called.

## Enemies

- `add_enemy(kind, where, life_times, damage_times, is_boss, more)` puts
  one in, asleep, with whatever more the game wants it to carry.
- Awake, it comes for the hero by way of `ground.toward`. In reach it
  winds a blow up for its windup, and the blow lands only if the hero is
  still in reach. One that shoots stops in sight within nine metres,
  aims where the hero stands as it winds up, and backs away from a hero
  too near; a shot ends where the ground does.
- After a blow it rests. Enemies awake keep out of one another.
- One that `strays` goes home faster than it came, whole again, and
  sleeps.
- `in_fight(seconds)` is whether any enemy was awake, or the hero hurt,
  within that long.

## Stepping

`step_hero()` runs the waits down, walks and strikes; `step_enemies()`
has every enemy act, flies the shots and clears the dead. A game calls
both each tick, with whatever is its own between or after.

## Not provided

- More than one hero, or allies.
- Enemies that flank, flee, heal one another or use skills.
- Knock-back, stuns, damage over time, or kinds of damage.
- What a kill is worth, what falls, and what a death costs: those are
  the game's.
