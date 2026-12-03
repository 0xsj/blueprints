# Tower defence

A blueprint for tower defence: a map with one path through it, waves of
enemies that walk it, and towers built beside it to stop them before they
reach the keep. Three kinds of tower, each with upgrades, four kinds of
enemy and five levels. The promised behavior is in
[the contract](../../contracts/behavior/tower-defence.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/tower-defence
make test PROJECT=blueprints/tower-defence
```

On a desktop, click a square of grass to choose it and a button to build.

## Layout

```text
rules/     the game, with no nodes: definitions, a game of one level, the pilot
game/      the scene: map drawing, figures, HUD, taps
data/      defence.json, every tower, enemy, map and wave
tests/     headless tests for the rules and the scene
tools/     the automatic player for `make balance`, and the icon
addons/    links to the foundation addons and the levels kit
```

The list of levels, the stars and the progress kept between levels come
from the `levels` kit, which block topple and crate push share.

## Making it your own

- **Maps:** edit `data/defence.json`. A level's `rows` are letters, at
  most 16 across and 9 down: `.` grass a tower can stand on, `#` path,
  `S` where enemies come in, `E` what they are after, and `x` a rock.
  The path has to be one line from `S` to `E` with no fork, and must not
  run beside itself; a mistake is reported with its place when the game
  starts.
- **Waves:** each level's `waves` is a list of waves, each a list of
  groups: an `enemy`, a `count`, the `gap` in seconds between one and the
  next, a `delay` before the first, and `tough` to multiply their health.
- **Towers:** `towers` in the same file. Each has a name, a description,
  a colour and `levels`: the tower as built and each upgrade after, with
  its `cost`, `range`, `damage`, `cooldown`, and optionally `splash` (how
  far from the target a shot also hurts) and `slow` with `slow_seconds`.
  A new tower needs no code; give it a shape in
  `game/defence_figures.gd`, or it is drawn as a block in its colour.
- **Enemies:** `enemies`: `health`, `speed` in squares a second, `bounty`
  in gold, the `lives` it costs when it gets through, a `size` and a
  colour.
- **Balance:** after changing any of those run
  `make balance BLUEPRINT=tower-defence RUNS=5` and the tests. Two tests
  hold the levels to account: the pilot, which builds by a plain plan,
  must hold every level, and building nothing must lose every level.
- **Targeting:** a tower fires at the enemy in reach that is furthest
  along the path, in `DefenceGame._fire`. Shots land at once; the line
  drawn is for show.
- **Look:** everything is plain shapes made in `game/defence_figures.gd`.
  Return your own models from there. The camera's angle is at the top of
  `game/main.gd`; it stands back by itself to fit each map.
- **Sound:** the sounds are synthesised placeholders from the feel addon.
  Put recorded audio under the same names in `audio/` to replace them.
- **Identity:** the bundle and package identifiers and the team in
  `export_presets.cfg` are placeholders. The icon is drawn from the shapes
  `tools/icon.gd` arranges; `make icon PROJECT=blueprints/tower-defence`
  draws it again.

## Captures

`addons/testing/capture.gd` opens the game and saves a screenshot. For a
picture of the fourth level three quarters of a minute into the pilot
playing it:

```sh
godot --path blueprints/tower-defence -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_level --arg=3
```

`debug_build` with a level shows a square chosen and the towers on offer,
`debug_fresh` the first level with its first tip, `debug_levels` the list
of levels, `debug_won` with a level the sheet for it held, and
`debug_lost` the sheet for the keep fallen. On a device, a debug build
opens the same way with `--show=debug_level:3`.
