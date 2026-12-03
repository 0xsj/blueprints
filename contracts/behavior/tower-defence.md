# Tower defence

Status: implemented in `blueprints/tower-defence`. The rules and the scene
are checked by headless tests under Godot 4.7.2. See
[readiness](../../docs/READINESS.md) for what has been run on devices.

Enemies come in waves down one path across a map. The player builds
towers on the grass beside it, raises them and sells them, to stop the
enemies before they reach the keep. Holding a level with more lives left
wins more stars, and holding it opens the next.

## Rules and scene

`rules/` holds the game: `DefenceDefinitions`, `DefenceGame` and
`DefencePilot`. They use no nodes, input, clock or files beyond the
definitions file, and nothing in them is left to chance. `game/` holds the
scene, the drawing and the HUD, and asks the rules for every decision.
Progress between levels, the list of levels and the sheet at a level's end
come from [the levels kit](levels.md).

## Definitions

Content is read from `data/defence.json` through the data addon and checked
on the way in. An invalid file yields a `definitions_invalid` failure
listing every problem; a missing file yields `definitions_missing`. Nothing
is silently repaired. Lengths are squares of the map and times are seconds.

- `economy`: `refund` (the share of what was spent on a tower that selling
  it gives back, default 0.7), `wave_bonus` (gold for seeing a wave off,
  default 20), and `three_star_lives` and `two_star_lives` (the shares of
  a level's lives that win three stars and two, default 0.8 and 0.4; the
  second must not be more than the first).
- `towers`: each has an `id` (no two alike), a `name`, a `description`,
  optionally a `color`, and `levels`, 1 to 5 of them: the tower as built
  and each upgrade. A level has a `cost`, a `range`, `damage`, a
  `cooldown` of at least 0.05, and optionally `splash` (default 0),
  `slow` (0.05 to 1, default 1, which is no slowing) and `slow_seconds`.
- `enemies`: each has an `id`, a `name`, `health`, `speed`, `bounty`, and
  optionally `lives` (default 1), `size` and `color`.
- `levels`: up to 100. Each has an `id`, a `name`, `rows`, `waves`, and
  optionally `gold` (default 100) and `lives` (default 20).
- `rows` are strings of equal length, at most 16 across and 9 down: `.`
  ground, `#` path, `S` and `E` the path's two ends, `x` blocked.
- A map needs exactly one `S` and one `E`. From `S`, each square of path
  must have exactly one way on that is not the way it came, until `E`:
  a path that stops, forks, loops or runs beside itself is a problem
  reported with its column and row, and so is a path square that is not
  on the way.
- `waves`: up to 60, each a list of 1 to 12 groups. A group has an
  `enemy` (which must exist), a `count` (1 to 200), and optionally a
  `gap` (default 1), a `delay` (default 0) and `tough` (default 1).

## A game

`DefenceGame.create(definitions, index)` begins a level with its gold and
lives, no towers and no wave sent. `step()` moves it on one tick; there are
30 ticks a second. The same building at the same ticks plays out the same.

- `build(square, tower)` builds for the cost of the tower's first level.
  It fails with `over`, `unknown_tower`, `not_ground` (the path, a blocked
  square or off the map), `occupied` or `cannot_afford`. A failed build
  costs nothing.
- `upgrade(square)` raises a tower a level for that level's cost. It fails
  with `over`, `no_tower`, `full` or `cannot_afford`.
- `sell(square)` removes a tower and gives back the refund share of all
  that was spent on it, rounded down. It fails with `over` or `no_tower`.
- `start_wave()` sends the next wave. It fails with `over`,
  `wave_running` until the last enemy of the one before is stopped or
  through, and `no_more_waves`. Nothing comes until a wave is sent, and
  towers may be built at any time.
- In a wave, each group's first enemy comes in after its delay and the
  rest follow a gap apart; groups run side by side.
- An enemy walks the path at its speed. One that reaches the end costs
  its lives and is gone. At no lives the level is lost.
- A tower that is ready fires at the enemy within its range that is
  furthest along the path, and then waits out its cooldown. Range is
  measured from the middle of the tower's square to where the enemy is.
- A shot lands at once and takes its damage from the target's health.
  With a splash, every enemy within that distance of the target is hit as
  well. With a slow, those hit walk at that share of their speed for
  `slow_seconds`; a stronger slow is not weakened by a weaker one while
  it lasts.
- An enemy at no health is gone and pays its bounty.
- Towers fire in the order they were built.
- When the last enemy of a wave is stopped or through, the wave bonus is
  paid. After the last wave, with lives left, the level is won.
- `stars()` is 0 unless won, 3 with at least the three-star share of the
  level's lives left, 2 with at least the two-star share, otherwise 1.
- `events` reports `built`, `upgraded`, `sold`, `wave_started`,
  `spawned`, `shot` (from, to, tower, splash), `killed` (at, gold),
  `leaked` (lives), `wave_cleared`, `won` and `lost`.

## The pilot

`DefencePilot` plays a level by a plain plan: towers where most of the
path is in reach, a little towards where enemies come in, in a fixed order
of kinds; three towers to begin with and three more for every four waves
sent; upgrades, cheapest first, with what is left; and each wave sent as
soon as the last is done. With `builds` false it builds nothing.

## The scene

- A map lies behind the menu: the first level not yet held.
- New game forgets the stars, after asking when there are any to lose, and
  opens the list of levels. Continue, offered once a level has been held,
  opens the list as it is.
- A tap on a square of free grass chooses it: it is marked, a ring shows
  how far the cheapest tower would reach from it, and a column of buttons
  at the bottom right offers each tower with its cost, greyed when there
  is not the gold. Pressing one builds it there.
- A tap on a tower chooses it: the ring shows its reach and a panel shows
  its name and level, Upgrade with its cost (greyed without the gold, and
  Full when there is no more), and Sell with what it gives back.
- A tap on the path, a rock or off the map chooses nothing. A touch that
  moves more than 18 units is not a tap.
- Start wave sends the next wave and is greyed while one is coming and
  after the last. Fast plays at twice the speed until pressed again.
- The top left shows the level, the gold, the lives and the wave.
- Nothing moves while a sheet is up, or on the menu.
- The camera looks down at an angle and stands back far enough to show
  the whole map, whatever its size and the shape of the screen.
- When a level is over the map is looked at for 0.9 seconds, or not at
  all with reduced motion, and then a sheet says Level held, with its
  stars and the lives left, or The keep fell, with the wave it fell to. It
  offers Next level when the level was held and is not the last, Try again
  and Levels.
- Stars are saved when a level is held with more than it had. A level in
  progress is not saved.
- Tips teach choosing a square, building, sending a wave and, after the
  first wave, choosing a tower.
- `game_started` is tracked with the level when one begins and
  `game_finished` with the level, whether it was held, the stars, the
  lives and the wave when one ends.

## Verified by tests

- The shipped content loads: five levels with a path and waves, and every
  tower with an upgrade.
- The pilot holds every shipped level, with two stars at least on the
  first; building nothing loses every one.
- The same play plays out the same.
- The scene is played from the menu through building, raising and selling
  a tower, a wave, a level lost and every level held, in English and
  Spanish, at the largest text and in a made-up language two fifths
  longer, with everything fitting.

## Not covered

- Nothing has been played by a person: whether the levels are too easy or
  too hard for someone thinking about where towers go is unjudged. The
  pilot's plan is plain, and it never waits between waves.
- Shots land at once; there are no projectiles to dodge or outrun.
- One path a map, with no forks, and no flying enemies or enemies that
  fight back.
- No choice of what a tower aims at, and no calling a wave early for more
  gold.
- A level in progress is lost when the game is closed.
