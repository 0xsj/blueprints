# Arena survivor

Status: implemented in `blueprints/arena-survivor`. The rules and the scene
are checked by headless tests under Godot 4.7.2. See
[readiness](../../docs/READINESS.md) for what has been run on devices.

The player moves about a round arena while enemies come at them without
end. Their weapons fire by themselves. Enemies stopped leave gems, gems
gain levels, and each level buys one of three things on offer. Lasting
the time out wins the run; running out of health loses it.

## Rules and scene

`rules/` holds the game: `SurvivorDefinitions`, `SurvivorRun` and
`SurvivorPilot`. They use no nodes, input, clock or files beyond the
definitions file, and take their chances from the run's seed alone.
`game/` holds the scene, the drawing and the HUD, and asks
the rules for every decision.

## Definitions

Content is read from `data/survivor.json` through the data addon and
checked on the way in. An invalid file yields a `definitions_invalid`
failure listing every problem; a missing file yields `definitions_missing`.
Nothing is silently repaired. Lengths are metres and times are seconds.

- `run`: `arena_radius`, `seconds` (how long a run has to be survived),
  `most_enemies` (no lot comes in while there are this many),
  `spawn_distance`, `tougher_a_minute` and `offers` (1 to 4, default 3).
- `player`: `health`, `speed`, `radius`, `pickup_range`, `hurt_gap`,
  `xp_first` and `xp_step`, and `first_weapon`, which must be a weapon
  and is the first listed unless named.
- `weapons`: each has an `id`, a `name`, a `description`, a `kind`
  (`bolt`, `blades` or `pulse`), optionally a `color`, and `levels`, 1 to
  8 of them, each with `damage` and optionally `cooldown` (at least
  0.05), `count`, `radius`, `speed` and `pierce`.
- `passives`: each has an `id`, a `name`, a `description`, an `effect`
  (`max_health`, `speed`, `pickup` or `heal`), an `amount` and optionally
  `most` (default 5). No weapon and passive may share an id.
- `enemies`: each has an `id`, a `name`, `health`, `speed`, `damage`,
  and optionally `radius`, `xp` (default 1) and `color`.
- `phases`: up to 40, each beginning later than the one before, with
  `from`, `every`, optionally `count` (default 1) and `enemies`, which
  must all exist.
- `bosses`: each an `enemy` that exists and the second it comes `at`.
- `xp_for(level)` is the experience the next level takes: the first
  amount and the step for every level above the first.
- `phase_at(seconds)` is the latest phase begun.

## A run

`SurvivorRun.create(definitions, seed)` begins a run in the middle of the
arena at full health with the first weapon. `step()` moves it on one tick;
there are 30 a second. The same seed steered the same way on the same
ticks plays out the same.

- `steer(direction)` heads the player that way at their speed times the
  direction's length, held to 1. A direction that is not a number stops
  them. The player cannot leave the arena.
- When the phase in force is due, its count of enemies comes in, each a
  kind picked from its list, at the spawn distance from the player in a
  direction picked by chance, inside the arena. None comes while the
  most allowed are alive. A boss comes at its second whatever.
- An enemy's health is its kind's, times 1 and `tougher_a_minute` for
  every minute gone when it came in. Its speed is its kind's, a tenth
  either way.
- Enemies walk straight at the player and through each other. One that
  touches the player takes its damage from their health, and again every
  `hurt_gap` while it stays. At no health the run is lost.
- A bolt weapon that is ready fires its count of bolts at the nearest
  enemy, fanned out, and waits out its cooldown; with nobody to fire at
  it waits ready. A bolt hurts the first enemy it meets, and goes on
  through as many more as its pierce, never the same one twice. It is
  spent after 1.4 seconds.
- Blades circle the player at their radius and turns a second. An enemy a
  blade touches is hurt, and not again by blades within the cooldown.
- A pulse that is ready hurts every enemy within its radius of the
  player, the enemy's own size counted in, and waits out its cooldown;
  with nobody in reach it waits ready.
- An enemy at no health is gone, counts as stopped, and leaves a gem
  worth its experience. Past 120 gems the oldest is folded into the
  newest.
- Gems within the pickup range are taken. Enough experience gains a
  level, and the rest carries over.
- A level gained puts things on offer and the run stands still:
  `awaiting_choice()` is true and `step()` does nothing. On offer are up
  to `offers` different things picked by chance from the weapons not at
  their last level, each at the level it would reach, and the passives
  not taken their fill. Several levels gained at once are spent one after
  another. With nothing left to offer the level is gained and nothing is
  asked.
- `choose(index)` takes one. It fails with `no_choice` when nothing is on
  offer and `bad_choice` for a number that is not one of them. A weapon
  is then held at that level. A passive adds its amount to the most
  health and to the health, to the speed or the pickup range as a share,
  or gives back that share of the most health.
- The run is won when its seconds are out.
- `events` reports `shot`, `pulsed`, `killed`, `hurt`, `gathered`,
  `level_up`, `offered`, `chosen`, `won` and `lost`.

## The pilot

`SurvivorPilot` plays by a plain plan: it backs away from enemies within
6 metres, most from the nearest; goes to the nearest gem within 9 metres
when nothing is close; keeps off the fence; and of what is on offer takes
health when it is below two fifths, else a weapon, else the first. With
`moves` false it stands still.

## The thumb stick

`ThumbStick`, which is in the ui addon since the relic crawl began to
use one too, is handed a press, movement and release. Its direction is
from where the thumb went down to where it is, at full push once that is
`reach` units (90) away, never more, and nothing within 0.12 of a full
push or while not held.

## The scene

- The arena lies behind the menu with a run that has not begun.
- New game and Play again begin a run. A run cannot be continued.
- A touch anywhere puts the stick there, and dragging from it moves the
  player; letting go stops them. The arrow keys move too.
- The camera looks down at an angle and follows the player.
- The top left shows the level with a bar for the experience towards the
  next, the health as a bar and numbers, the time left and the count
  stopped.
- When a level is gained a sheet headed Level up shows a button for each
  thing on offer, with its name, for a weapon the level it would reach
  and its last, and what it does. Pressing one takes it. Nothing moves
  while the sheet is up, and the pause button is hidden under it.
- When a run is over the arena is looked at for 0.9 seconds, or not at
  all with reduced motion, and then the results say You made it or
  Overrun, how long the run lasted, the level reached and the count
  stopped, how the time compares with the best, and the arena's seed.
- The longest run and the most stopped are kept between runs.
- Things drawn are eased towards where the run has them, since the run
  is stepped less often than the screen is drawn; with reduced motion
  they are put there.
- Tips teach moving and the gems.
- `game_started` is tracked when a run begins and `game_finished` with
  whether it was won, the seconds, the count stopped and the level when
  it ends.

## Verified by tests

- The shipped content loads, with a weapon of every kind.
- The pilot lasts at least three fifths of a run on each of three seeds
  and sees at least one out; standing still is overrun in under half the
  time, and not in the first ten seconds.
- The same seed plays out the same, and another seed another way.
- The scene is played by touches from the menu through a level gained, a
  run lost and a run won, in English and Spanish, at the largest text and
  in a made-up language two fifths longer, with everything fitting.

## Not covered

- Nothing has been played by a person: whether the stick feels right,
  whether three minutes is the right length, and whether the choices
  matter are all unjudged. The pilot only reacts.
- Enemies do not crowd: they walk through one another and bunch into one
  spot when they chase.
- One arena, no obstacles in it, and nothing kept between runs but the
  bests: no coins, characters or unlocks.
- No second stick for aiming; every weapon aims itself.
