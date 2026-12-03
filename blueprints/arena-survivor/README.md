# Arena survivor

A blueprint for auto-shooter survivors: one player in a round arena, a
swarm that never stops coming, weapons that fire by themselves, and a
choice of what to improve with every level gained. Move well for three
minutes and the run is won. The promised behavior is in
[the contract](../../contracts/behavior/arena-survivor.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/arena-survivor
make test PROJECT=blueprints/arena-survivor
```

On a desktop the arrow keys move, and so does dragging the mouse with the
left button held.

## Layout

```text
rules/     the game, with no nodes: definitions, the run, the pilot
game/      the scene: arena drawing, figures, HUD, the thumb stick
data/      survivor.json, every weapon, passive, enemy and phase
tests/     headless tests for the rules and the scene
tools/     the automatic player for `make balance`, and the icon
addons/    links to the foundation addons the game uses
```

## Making it your own

- **Weapons:** `weapons` in `data/survivor.json`. Each has a `kind`
  (`bolt` fires at the nearest enemy, `blades` circle the player, `pulse`
  hurts everything close) and `levels`, each with its `damage`,
  `cooldown`, `count`, `radius`, `speed` and `pierce`. A new weapon of one
  of those kinds needs no code. A new kind is added to `KINDS` in
  `rules/survivor_definitions.gd` and given its meaning in
  `SurvivorRun._fire`.
- **Passives:** `passives`: an `effect` (`max_health`, `speed`, `pickup`
  or `heal`), an `amount`, and `most`, how often it can be taken.
- **Enemies and pacing:** `enemies` are a health, a speed, a damage, a
  size and what they are worth. `phases` say when they come: from which
  second, how often, how many at once, and which kinds (list one twice to
  have it twice as often). `bosses` come once each at their second.
  `run.tougher_a_minute` makes everything hardier as the run goes on.
- **Balance:** after changing any of those run
  `make balance BLUEPRINT=arena-survivor RUNS=50` and the tests. The
  pilot, which only backs away and picks up gems, must last most of a run;
  standing still must not.
- **Length and size:** `run.seconds`, `run.arena_radius` and
  `run.most_enemies`. Enemies walk through one another; there is no
  crowding, which keeps a tick cheap.
- **Look:** everything is plain shapes made in `game/survivor_figures.gd`.
  Return your own models from there. The camera's angle and distance are
  at the top of `game/main.gd`.
- **Sound:** the sounds are synthesised placeholders from the feel addon.
  Put recorded audio under the same names in `audio/` to replace them.
- **Identity:** the bundle and package identifiers and the team in
  `export_presets.cfg` are placeholders. The icon is drawn from the shapes
  `tools/icon.gd` arranges; `make icon PROJECT=blueprints/arena-survivor`
  draws it again.

## Captures

`addons/testing/capture.gd` opens the game and saves a screenshot. For a
picture of a run a hundred seconds in, played by the pilot:

```sh
godot --path blueprints/arena-survivor -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_run --arg=100
```

`debug_fresh` shows a run just begun, with its first tip, `debug_choice`
the sheet for a level gained, and `debug_finish` the results: with 1 a run
seen out, with 0 one lost. On a device, a debug build opens the same way
with `--show=debug_run:100`.
