# Lane runner

A blueprint for endless runners: a runner who never stops, three lanes, and
swipes to change lane, jump and slide past what the track brings, faster
and faster until something is hit. The promised behavior is in
[the contract](../../contracts/behavior/lane-runner.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/lane-runner
make test PROJECT=blueprints/lane-runner
```

On a desktop the arrow keys steer, jump and slide, and so does dragging the
mouse with the left button held.

## Layout

```text
rules/     the game, with no nodes: definitions, the run, progress, the pilot
game/      the scene: track drawing, figures, HUD
data/      runner.json, every number and every chunk of track
tests/     headless tests for the rules and the scene
tools/     the automatic player for `make balance`, and the icon
addons/    links to the foundation addons the game uses
```

## Making it your own

- **Track:** edit `data/runner.json`. A chunk is a few rows of track written
  as letters, one for each lane: `.` nothing, `#` a block, `-` a hurdle to
  jump, `=` a beam to slide under, `o` a coin, `S` a shield, `M` a magnet.
  Give a chunk a `min_distance` to keep it for later in a run and a `weight`
  to make it commoner. A mistake is reported with its location when the
  game starts.
- **Pace:** the speeds, the time a lane change, a jump and a slide take,
  and how long pickups last are in the same file. After changing them run
  `make balance BLUEPRINT=lane-runner`, and the tests: one of them fails if
  the pilot can no longer get down the track, which is how a chunk that
  cannot be run at speed shows up.
- **Look:** everything on the track is built from plain shapes in
  `game/runner_figures.gd`. Return your own models from `runner()` and
  `build()` to replace them. The road, the verges, the lamp posts and the
  trees are at the top of `game/runner_view.gd`, and the camera's place at
  the top of `game/main.gd`.
- **Sound:** the sounds are synthesised placeholders from the feel addon.
  Put recorded audio under the same names in `audio/` to replace them.
- **More lanes:** set `track.lanes` and write every row with that many
  letters.
- **Upgrades:** the things coins buy are the `upgrades` in the same file:
  a name, a description, what it adds to and by how much, and the cost of
  each level. A new kind of effect is added to `EFFECTS` in
  `rules/runner_definitions.gd` and given its meaning in
  `RunnerRun.create`.
- **Identity:** the bundle and package identifiers and the team in
  `export_presets.cfg` are placeholders. The icon is drawn from the figures
  `tools/icon.gd` arranges; `make icon PROJECT=blueprints/lane-runner`
  draws it again.

## Captures

`addons/testing/capture.gd` opens the game and saves a screenshot. For a
picture of a run in progress, played by the pilot:

```sh
godot --path blueprints/lane-runner -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_run --arg=1500
```

`debug_fresh` shows a run just begun, with its first tip, `debug_ready` the
sheet where upgrades are bought, and `debug_finish` the results. On a device, a debug build opens the same way with
`--show=debug_run:1500`.
