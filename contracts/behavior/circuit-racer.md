# Circuit racer

Status: implemented in `blueprints/circuit-racer`. The rules and the scene
are checked by headless tests under Godot 4.7.2. See
[readiness](../../docs/READINESS.md) for what has been run on devices.

The player races three rivals round a closed track for a number of laps.
The car drives itself forward; the player steers and brakes. Finishing in
the first three wins stars, and winning any opens the next track.

## Rules and scene

`rules/` holds the game: `RaceDefinitions`, `RaceRun` and `RaceDriver`.
They use no nodes, input, clock or files beyond the definitions file, they
do not use the engine's physics, and nothing in them is left to chance.
`game/` holds the scene, the drawing and the HUD, and asks the rules for
every decision. Progress between races, the list of tracks and the sheet
at a race's end come from [the levels kit](levels.md).

## Definitions

Content is read from `data/race.json` through the data addon and checked
on the way in. An invalid file yields a `definitions_invalid` failure
listing every problem; a missing file yields `definitions_missing`. Nothing
is silently repaired. Lengths are metres, times seconds, angles radians.

- `car`: `max_speed`, `acceleration`, `braking`, `turn_rate`,
  `corner_drag`, `grass_speed` (a share of flat out), `grass_drag`,
  `radius` and `countdown`. Each has a default.
- `rivals`: each has an `id` (no two alike), a `name`, a `pace` (0.2 to
  1.5) and optionally a `color`.
- `tracks`: up to 100. Each has an `id`, a `name`, `points`, and
  optionally `laps` (default 3), `width` (default 10), `time_limit`
  (default 240) and up to 7 `rivals`, which must exist.
- `points` are 3 to 60 pairs `[x, z]`, none within 2 metres of the one
  before. A smooth closed line is drawn through them in order, with a
  point about every 2 metres; that line is the middle of the track and
  its first point is the start.

Nothing checks that a track does not cross itself or run too close to
itself.

## A race

`RaceRun.create(definitions, index)` puts the cars on the grid behind the
start, the rivals in the order the track lists them and the player last.
`step()` moves it on one tick; there are 60 a second. The same steering on
the same ticks drives the same race.

- Nothing moves for the countdown. Then every car gathers speed by
  itself, at the acceleration, up to flat out times its pace.
- `steer(amount)` turns the player's car, -1 hard left to 1 hard right,
  at `turn_rate`; less below 6 metres a second, and not at all standing
  still. Steering takes `corner_drag` off the speed at full lock. What is
  not a number is straight ahead.
- `brake(on)` takes `braking` off the speed, down to a stop.
- A car further from the middle of the track than half its width is off
  it, and is slowed to `grass_speed` of flat out.
- A car's place on the track is the point of the line nearest it, looked
  for 8 points either way of where it was. A car that leaves the line
  further than that has to come back to it to go on.
- Crossing the start forwards counts a lap; backwards takes one away. The
  run from the grid to the line is not a lap. A car has finished when it
  has completed the track's laps, and then brakes.
- Cars that overlap are pushed apart, and the one behind loses a little
  speed.
- `place_of(car)`: cars that have finished come first, in the order they
  finished, then the rest by how far round they are.
- The race is over when the player finishes; or when every rival
  finished 12 seconds ago; or at the track's time limit.
- `stars()` is 0 until the race is over and for a player who did not
  finish; otherwise 3 for first, 2 for second, 1 for third and 0 below.
- `events` reports `go`, `lap` (car, lap, seconds), `finished` (car,
  place), `bumped` and `over` (place, seconds).

## The driver

`RaceDriver.drive(definitions, track, car, others)` says how a car should
steer and whether to brake. It steers at a point of the line ahead,
further ahead the faster it goes. It brakes when it is going faster than
`turn_rate` allows for the sharpest bend in the next second or so, times
its pace. With a car close ahead and nearly in line, it aims to one side
of it. The rivals are driven by it, and `drive_itself(true)` has it drive
the player's car as well.

## The scene

- A grid stands behind the menu: the first track not yet placed on.
- New game forgets the stars, after asking when there are any to lose, and
  opens the list of tracks. Continue, offered once a race has been placed
  in, opens the list as it is.
- A touch held on the left half of the screen steers left and on the
  right half right; one on each side at once brakes and steers straight.
  The left and right keys steer and the down key brakes.
- The camera rides behind the player's car and comes round after it.
- The top left shows the track, the lap, the place and the time. The
  countdown shows large in the middle, then Go! for a second. An arrow low
  at each side marks where to hold, and brightens while that side steers.
- When the race is over the track is looked at for 1.2 seconds, or not at
  all with reduced motion, and then a sheet says First, Second, Third or
  Fourth place with the stars, the time and the best lap, or Not
  finished. It offers Next level when stars were won and the track is not
  the last, Try again and Levels.
- Stars are saved when a race wins more than the track had. A race in
  progress is not saved.
- Tips teach steering and the brake.
- `game_started` is tracked with the track when a race begins and
  `game_finished` with the track, whether it was finished, the place, the
  stars and the seconds when it ends.

## Verified by tests

- The shipped tracks load, each a lap of 300 metres or more with three
  rivals.
- With the player's car driven by the driver at full pace from the back
  of the grid, every track is finished first or second, with under a
  second off the track, and every rival within a lap. A car nobody steers
  finishes none.
- The same steering drives the same race.
- The scene is played by touches from the menu through the countdown,
  steering and braking, and each way a race ends, in English and Spanish,
  at the largest text and in a made-up language two fifths longer, with
  everything fitting.

## Not covered

- Nothing has been driven by a person: whether holding a side steers
  finely enough, whether the car feels like a car, and whether the rivals
  are too slow or too quick for a thumb are unjudged. The driver makes no
  mistakes, so beating the rivals with it says little.
- The cars cannot slide: a car goes where it points. There is no drift,
  boost, or damage.
- Nothing stops a car driving across the grass but the grass.
- No engine sound.
- The kit's sheets say Levels and Next level, where this game would say
  tracks.
