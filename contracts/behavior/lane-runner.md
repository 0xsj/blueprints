# Lane runner

Status: implemented in `blueprints/lane-runner`. The rules and the scene are
checked by headless tests under Godot 4.7.2. See
[readiness](../../docs/READINESS.md) for what has been run on devices.

The player's runner never stops. The track comes at them in rows, and a
swipe changes lane, jumps or slides to get past what each row holds. Coins
score, a shield forgives one mistake, a magnet draws coins in, and the run
gets faster until something is hit.

## Rules and scene

`rules/` holds the game: `RunnerDefinitions`, `RunnerRun`, `RunnerProgress`
and `RunnerPilot`.
They use no nodes, input, clock or files beyond the definitions file.
`game/` holds the scene, the drawing and the HUD, and asks
the rules for every decision.

## Definitions

Content is read from `data/runner.json` through the data addon and checked
on the way in. An invalid file yields a `definitions_invalid` failure listing
every problem; a missing file yields `definitions_missing`. Nothing is
silently repaired. Every number has a default, so only `chunks` is required.

- `track`: `lanes` (2…5, default 3), `lane_width` and `row_spacing` in
  metres, `start_clear` (metres of empty track a run begins with) and
  `chunk_gap` (empty rows laid between chunks).
- `runner`: `start_speed` and `max_speed` in metres a second (the most must
  not be less than the start), `speed_gain` (metres a second gained for
  every metre run), `lane_seconds`, `jump_seconds` and `slide_seconds`, and
  `jump_height` and `hurdle_height` in metres (a hurdle must be lower than a
  jump).
- `scoring`: points for a `coin` and for a `metre`.
- `pickups`: `shield_seconds` and `magnet_seconds`.
- `upgrades`: up to 20 things to buy, or none. Each has an `id` (no two
  alike), a `name`, a `description`, an `effect` (`shield_seconds`,
  `magnet_seconds`, `coin_points` or `head_start`), an `amount` each level
  adds (default 1) and `costs`, the price of each level in turn (1 to 10 of
  them, each at least 1).
- `chunks`: up to 200 pieces of track. Each has an `id` (no two alike),
  `rows` (up to 40, nearest first), a `weight` (1…100, default 1) and a
  `min_distance` (default 0) before which it is not laid. At least one chunk
  must have `min_distance` 0.
- A row is a string with one letter for each lane, left to right: `.`
  nothing, `#` a block, `-` a hurdle, `=` a beam, `o` a coin, `S` a shield,
  `M` a magnet. A row of the wrong length, with an unknown letter, or with
  a block in every lane is a problem.
- `speed_at(distance)` is the speed after that many metres: the start speed
  plus the gain, never more than the most.

Nothing checks that a chunk can be got through at speed: a hurdle with a
beam straight after it in every lane is accepted. The pilot test below is
what catches a track that cannot be run.

## A run

`RunnerRun.create(definitions, seed, boosts)` starts a run in the middle
lane. `boosts` is what the player's upgrades add (see Progress): seconds to
a shield and to a magnet, points to a coin, and `head_start`, the seconds
of shield the run begins with. Without it the content's numbers stand; a
boost that is not a positive number, or is of no known effect, is ignored.
The track does not depend on the boosts.
`step()` advances it by one tick; there are 60 ticks to a second. The same
seed and the same swipes on the same ticks give the same run.

- Each tick the runner moves on by the speed for the distance run, moves
  across towards its lane (one lane takes `lane_seconds`), and its jump,
  slide, shield and magnet count down.
- `steer(direction)` moves one lane left (negative) or right (positive),
  and fails with `edge` at the side of the track. `jump()` fails with
  `in_the_air` during a jump, and ends a slide. `slide()` in the air comes
  straight down into the slide. All three fail with `over` after the end.
- A jump rises and falls evenly over `jump_seconds`, reaching `jump_height`
  halfway; `height()` is where the feet are.
- The track is laid at least 90 metres ahead: the rows of a chunk, the gap,
  then another chunk, chosen by weight from those whose `min_distance` has
  been reached where it will be laid. A row is dropped 12 metres behind the
  runner. `rows()` lists them nearest first, each with an `index` it keeps,
  the distance it is `at`, and its `cells`.
- As the runner crosses a row, the lane nearest to where it is counts as
  its own. A coin there is picked up; with a magnet, so are the coins in
  every lane. A shield or a magnet there is picked up and lasts its
  seconds from then; one picked up while another is held starts again.
- A block always strikes. A hurdle strikes unless the feet are at least
  `hurdle_height` up. A beam strikes unless the runner is sliding; a jump
  does not clear it.
- A strike with a shield held ends the shield and removes what was struck.
  Without one it ends the run: `is_over`, and `ended_by` is the cell hit.
  Nothing moves afterwards.
- `score()` is the whole metres run times the points for a metre, plus the
  coins times the points for a coin in this run. `shield_length()` and
  `magnet_length()` are how long each lasts in this run.
- `events` records what happened, for the view: `steer`, `jump`, `slide`,
  `coin`, `shield`, `magnet`, `shield_broken`, `shield_ended`,
  `magnet_ended` and `hit`, with the `row` and `lane` where one applies.
- `copy()` is a separate run in the same state that goes the same way.

A run is not saved. It is short, and a run continued in the middle of a
jump would be a trap. The bests are kept by the app, and the coins by the
progress.

## Progress

`RunnerProgress` is what a player keeps between runs: a bank of coins and
the level of each upgrade.

- `deposit(coins)` adds a run's coins, up to a ceiling of a thousand
  million, and returns what was added; a negative number adds nothing.
- `buy(id)` takes the next level's cost from the bank and raises the level.
  It fails with `unknown_upgrade`, with `full` when every level is owned,
  and with `cannot_afford`, and then changes nothing. `level(id)`,
  `most(id)` and `next_cost(id)` (-1 when full) describe an upgrade.
- `boosts()` is what the levels owned add, for `RunnerRun.create`: each
  effect to its upgrades' amounts times their levels.
- `to_dictionary()` and `restore(definitions, data)` save and rebuild it.
  A save with a bank that is not a whole number from nought up, an upgrade
  the content does not have, or a level outside 1 to its most is refused
  with `save_incompatible`; nothing is repaired.

The shipped content sells four: a longer shield and a longer magnet (2
seconds a level, four levels, from 40 coins), richer coins (a point a
level, five levels, from 60) and a head start (3 seconds of shield a
level, three levels, from 80). A shield and a magnet last 6 seconds before
any is bought. These prices were chosen by eye; the pilot's middle run
brings in 36 or 37 coins.

## The pilot

`RunnerPilot` plays a run without a player, for tests, captures and
`make balance`. Every 8 ticks it tries each thing the runner could do on a
copy of the run, three decisions deep, and takes what keeps the runner
going longest, then what collects the most coins, a shield or a magnet;
doing nothing wins a tie. With a `skill` below 1 it skips that share of
its decisions, by a random stream of its own, so the same seed and skill
play the same run.

In the shipped track nothing but coins is laid before 60 metres, so that a
new player meets the first tip before the first obstacle.

The tests require a pilot at full skill to be still running after 90
seconds, more than 1,000 metres down the shipped track, on three seeds:
past the first distance of every chunk.

## Swipes

Swipes are read by the ui addon's `SwipeReader`; see
[its contract](ui.md).

## The scene

- The runner stays where it is and the track is slid towards it. The
  camera sits behind and above, and follows a little over half of the
  runner's way across. It is aimed for a screen 16 wide to 9 high; on a
  wider one it sees as much to either side and less above and below, down
  to 46 degrees, so the road does not shrink to a strip on a long phone.
- The runner's legs and arms swing with the metres run, tuck under a jump,
  and a slide lies it back feet first. Rows are built once, by index, and removed when the
  run drops them; a row more than 2.5 metres behind is not drawn.
- A touch dragged anywhere, a mouse drag, and the arrow keys all steer,
  jump and slide through the scene's `act(swipe)`. Nothing is taken at the
  menu, while paused or after the end.
- The HUD shows the score, the metres and the coins at the top left, and a
  bar for the shield and for the magnet while each lasts.
- A track is drawn behind the menu, still. There is no Continue: leaving a
  run for the menu ends it, and a new track is laid.
- New game and Play again both open a sheet first: the bank, each upgrade
  with its level, what it does and a button for the next level (greyed
  when it costs more than the bank holds, and saying Full when there is no
  more), and Run. Nothing runs behind the sheet. It has a pause button of
  its own and the shell's is put away while it is open. Run lays the track
  again with whatever was just bought, and is when the start of a game is
  reported.
- Buying saves the progress at once, and so does the end of a run, when
  its coins go to the bank. A save that cannot be read is left where it is
  and the player starts with nothing.
- When the run ends the wreck is looked at for 0.7 seconds, then the
  results show the score, how it compares with the best, the metres and
  coins, what is now in the bank, and the track's seed. Play again starts a new run. With Reduce
  motion the results come at once.
- The bests kept are the highest score and the longest run.
- Three tips, in order: swipe across, swipe up, swipe down. Each is done by
  making that swipe, whichever tip is showing.
- Sounds: a rising note for each coin of a streak, a chime for a pickup, a
  thud and a jolt for a shield breaking, an error tone and a larger jolt
  for the end. Bursts mark what was picked up or struck.
- Reduce motion stops the spin of coins, the runner's lean, bob and
  stride, the bursts and the jolts, and the camera follows without easing.
- Everything on the track is made of plain shapes in code
  (`game/runner_figures.gd`); there are no model files yet.
- `debug_run(ticks)` shows a run the pilot has played and goes on playing,
  `debug_fresh()` a run just begun with its tips, `debug_ready()` the sheet
  between runs with coins in the bank, and `debug_finish()` the results, for captures and for the `--show` launch option.

## Not provided

- Models, and scenery beyond trees and lamp posts.
- Characters, missions, daily rewards, and a way to start the progress
  again from nothing.
- Curves, slopes, moving obstacles and more than one kind of track.
- On-screen buttons in place of swipes, and tilt control.
