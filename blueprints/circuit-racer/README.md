# Circuit racer

A blueprint for arcade racing: a closed circuit, three rivals, three laps,
and a car that drives itself forward while the player steers by holding
either side of the screen. Finishing in the first three wins stars and
opens the next track. The promised behavior is in
[the contract](../../contracts/behavior/circuit-racer.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/circuit-racer
make test PROJECT=blueprints/circuit-racer
```

On a desktop the left and right arrow keys steer and the down key brakes;
so does holding the mouse on one side of the window.

## Layout

```text
rules/     the game, with no nodes: definitions, a race, the driver
game/      the scene: track and car drawing, HUD, touches, the camera
data/      race.json, how a car handles, the rivals and every track
tests/     headless tests for the rules and the scene
tools/     the automatic race for `make balance`, and the icon
addons/    links to the foundation addons and the levels kit
```

The list of tracks, the stars and the progress kept between races come
from the `levels` kit.

## Making it your own

- **Tracks:** `tracks` in `data/race.json`. A track is a handful of
  `points`, each `[x, z]` in metres, that a smooth closed line is drawn
  through; the first point is the start line and the cars race in the
  order the points are given. Give it `laps`, a `width` and its `rivals`.
  Nothing checks that a track does not cross or crowd itself: look at a
  new one.
- **Handling:** `car` in the same file: `max_speed`, `acceleration`,
  `braking`, `turn_rate`, `corner_drag` (what steering costs in speed),
  and what grass does. The cars do not use the engine's physics; a car is
  a place, a heading and a speed, moved by `RaceRun._move`, which is where
  to add drifting or a boost.
- **Rivals:** `rivals`: a name, a colour and a `pace`, the share of flat
  out it drives at and of the nerve it takes bends with. They are driven
  by `rules/race_driver.gd`, which steers at the line ahead, brakes for
  bends and goes round a car in its way.
- **Balance:** after changing any of those run
  `make balance BLUEPRINT=circuit-racer RUNS=4` and the tests. A test has
  the player's car driven by the rivals' driver at full pace from the
  back of the grid: it must finish first or second on every track and
  stay on it, which is how a track too tight for the car shows up.
- **Look:** the road is one mesh built from the track's line in
  `game/race_view.gd`, with striped kerbs and trees beside it; cars are
  plain shapes from `car_figure` there. The camera's place behind the car
  is at the top of `game/main.gd`.
- **Sound:** the sounds are synthesised placeholders from the feel addon,
  and there is no engine note. Put recorded audio under the same names in
  `audio/` to replace them.
- **Identity:** the bundle and package identifiers and the team in
  `export_presets.cfg` are placeholders. The icon is drawn from the shapes
  `tools/icon.gd` arranges; `make icon PROJECT=blueprints/circuit-racer`
  draws it again.

## Captures

`addons/testing/capture.gd` opens the game and saves a screenshot. For a
picture of the third track some way into a race, with the player's car
driving itself:

```sh
godot --path blueprints/circuit-racer -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_race --arg=2
```

`debug_fresh` shows the first track's grid with its first tip,
`debug_levels` the list of tracks, and `debug_finish` with a track the
sheet for it raced. On a device, a debug build opens the same way with
`--show=debug_race:2`.
