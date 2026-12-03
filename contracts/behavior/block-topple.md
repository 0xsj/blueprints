# Block topple

Status: implemented in `blueprints/block-topple`. The rules, the scene and
the physics are checked by headless tests under Godot 4.7.2. See
[readiness](../../docs/READINESS.md) for what has been run on devices.

Blocks stand stacked on a table. The player throws balls at them, a few to
a level, to knock every gold block off the table without a blue one going
with it. Fewer balls win more stars, and clearing a level opens the next.

## Rules, scene and physics

`rules/` holds the game: `ToppleDefinitions`, `ToppleRound` and
`ToppleAim`. They use no nodes, input, clock or files
beyond the definitions file, and they move nothing.

The blocks are moved by the engine's physics (Jolt), in
`game/topple_world.gd`. The world reports what it sees, a block over the
edge or everything at rest, and the round decides what that means. The
physics does not repeat itself to the last digit from one go to the next,
so nothing in the rules depends on it doing so.

## Definitions

Content is read from `data/topple.json` through the data addon and checked
on the way in. An invalid file yields a `definitions_invalid` failure
listing every problem; a missing file yields `definitions_missing`. Nothing
is silently repaired.

Lengths are metres. The top of the table is at height 0 and its middle at
the origin; the thrower stands off its near side, towards positive z.

- `table`: `width` across the screen and `depth` away from the thrower (2
  to 40 each), and `fall_line`, the height below which a block has fallen
  (default -1).
- `ball`: `radius`, `mass`, `from` (where it is thrown from), `least_speed`
  and `most_speed` in metres a second (the most must not be less than the
  least), `lift_degrees` above level and `most_turn_degrees` to either
  side.
- `kinds`: each has an `id` (no two alike), a `density` in kilograms a
  cubic metre, and optionally `friction` and `bounce` (0 to 1), a `color`
  and a `role`: `gold`, `keep` or `plain` (the default).
- `levels`: up to 200. Each has an `id` (no two alike), a `name`, `balls`
  (1 to 9), `par` (1 to `balls`), `pieces` (1 to 80) and optionally a
  `solution`.
- A piece has a `kind`, a `size` of three sides (0.1 to 10 each), `at`,
  the middle of its underside, and optionally a `turn` in degrees about
  the upright. It is kept by its middle.
- A level with no gold block is a problem. So is a piece that starts below
  the table top, not wholly on the table, inside another piece, or resting
  on neither the table nor another piece. Pieces that are turned are not
  checked against the others.
- A `solution` is a list of throws, each `[turn, power]`, no more of them
  than the level has balls.

## The aim

An aim is a turn, from -1 for as far left as a ball goes to 1 for as far
right, and a power from 0 to 1.

- `ToppleAim.from_drag(drag, reach)` reads a drag of the thumb as a sling
  is pulled: down for power, a full pull being `reach` long, and to one
  side to throw to the other. A pull shorter than 0.12 of a full one is
  not a throw. Both are held to their ranges.
- `ToppleAim.velocity(definitions, turn, power)` is the velocity of the
  ball: its speed from the least to the most by the power, lifted by
  `lift_degrees` and turned by the turn's share of `most_turn_degrees`.
- `ToppleAim.path(from, velocity, gravity, step, count)` is where a ball
  that meets nothing is at each of `count` moments `step` seconds apart.

## A round

`ToppleRound.create(definitions, index)` begins a go at one level, with
the level's balls and every gold block standing. A round is `AIMING`,
`MOVING`, `WON` or `LOST`.

- `throw(turn, power)` takes a ball, makes the round `MOVING` and returns
  the ball's velocity. It fails with `over`, `moving` while the last throw
  is being played out, `no_balls`, or `bad_aim` for a turn outside -1 to 1,
  a power outside 0 to 1, or either not a number. A failed throw costs no
  ball.
- `piece_fell(piece)` notes that a block went over the edge. A block falls
  once; a block the level does not have, and anything after the round is
  over, is ignored.
- `came_to_rest()` decides a `MOVING` round: lost with reason `keep_fell`
  if a blue block has fallen, else won if no gold is left, else lost with
  reason `no_balls` if no ball is left, else `AIMING` again. A round is
  decided only here, so a blue block that goes over with the last gold one
  still loses.
- `stars()` is 0 unless the round is won, 3 when it was won within the
  level's par of balls, 2 with one ball more, and otherwise 1.
- `events` reports `thrown` (with the ball's number, turn and power),
  `fell` (with the piece and its role), `won` (with stars and balls) and
  `lost` (with the reason).

## Progress

The stars won on each level, the list of levels and the sheet at a level's
end come from [the levels kit](levels.md).

## The world

`ToppleWorld` builds the table, a level's blocks and the ball as physics
bodies.

- `build(level)` stands the blocks where the level says, asleep, so a
  level looks the same however long it is looked at before a throw.
- `throw(velocity)` throws a ball from `ball.from`.
- `piece_fell(piece)` is sent once for each block whose middle goes below
  the fall line.
- `came_to_rest` is sent after a throw once every block still on the table
  and the ball have been at rest for half a second, or nine seconds after
  the throw whatever is still moving. The ball is then taken away.
- `struck(speed)` is sent when the ball hits something.
- A mass is the kind's density times the block's volume.

## The scene

- A level stands on the table behind the menu: the first not yet cleared.
- New game forgets the stars, after asking when there are any to lose, and
  opens the list of levels. Continue, offered once a level has been
  cleared, opens the list as it is.
- The list shows every level with its number and stars. A level that is
  not open is greyed, says Locked and does not start.
- Dragging down anywhere outside a button pulls back: a line of dots shows
  where the ball would go, and letting go throws it. Letting go after too
  short a pull throws nothing. No ball can be thrown while the last is
  being played out or while a sheet is up.
- The top left shows the level, the balls left and the gold left. Start
  again begins the level afresh and Levels opens the list.
- When a round is over the table is looked at for 0.8 seconds, or not at
  all with reduced motion, and then a sheet says how it went: Level cleared
  with its stars and the balls it took, and what three stars take when
  fewer were won; Out of balls; or A blue block fell. It offers Next level
  when the level was cleared and is not the last, Try again and Levels.
- Stars are saved when a level is cleared with more than it had. A level
  in progress is not saved.
- Tips teach the throw, the gold and, on the first level that has one, the
  blue blocks.
- `game_started` is tracked with the level when one begins and
  `game_finished` with the level, whether it was won, the stars and the
  balls when one ends.
- On a screen wider than 16:9 the camera sees as much to either side as on
  16:9, by seeing less above and below.

## Verified by tests

- The shipped levels load, each with gold, a par within its balls and a
  solution.
- Every shipped level stands by itself: woken and left for two seconds, no
  block moves 3 cm and none falls.
- Every level's solution, thrown with the real physics, clears it within
  par.
- A ball that misses comes to rest with nothing moved; a ball follows the
  path the dots show until it meets something; a block off the table is
  reported once.
- The scene is played from the menu through the list, a level won, lost
  each way and the last level, in English and Spanish, at the largest text
  and in a made-up language two fifths longer, with everything fitting.

## Not covered

- Nothing has been played by a person on a phone: whether the pull feels
  right, whether the dots are enough to aim by, and whether the levels are
  in order of difficulty are all unjudged.
- The solutions were found on one machine. Jolt promises the same result
  only for the same build of the engine on the same kind of processor, so
  a solution may fail on another; the test would say so.
- There is one kind of ball. Blocks do not break.
