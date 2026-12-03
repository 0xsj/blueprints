# Block topple

A blueprint for physics puzzles: a table of stacked blocks, a few balls to
throw at them, and levels to clear by knocking every gold block off while
the blue ones stay on. The blocks are moved by the engine's physics; the
rules only keep count. The promised behavior is in
[the contract](../../contracts/behavior/block-topple.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/block-topple
make test PROJECT=blueprints/block-topple
```

On a desktop, hold the left mouse button and drag down to pull back, to one
side to aim to the other, and let go to throw.

## Layout

```text
rules/     the game, with no nodes: definitions, a round, the aim
game/      the scene: the physics world, HUD, input
data/      topple.json, every number and every level
tests/     headless tests for the rules, the scene and the physics
tools/     the search for solutions, the automatic player, and the icon
addons/    links to the foundation addons and the levels kit
```

## Making it your own

- **Levels:** edit `data/topple.json`. A level is a list of blocks, each
  with a `kind`, a `size`, and `at`: the middle of its underside, with the
  top of the table at height 0, its middle at the origin and the thrower
  towards positive z. A block that starts in the air, inside another or
  off the table is reported with its place when the game starts.
- **Solutions:** after adding or changing a level, run
  `godot --headless --path blueprints/block-topple -s res://tools/solve.gd`
  (add `-- --level=N`, counting from 0, for one level). It searches for
  throws that clear each level and prints them to paste in as the level's
  `solution`, with how often they still work when the aim is a little off.
  A test throws every solution and fails if one no longer clears its level
  within par, which is how a level that cannot be three-starred shows up.
- **Kinds of block:** `kinds` in the same file: a `density`, `friction`,
  `bounce`, a `color`, and a `role`: `gold` to be knocked off, `keep` to
  stay on, or neither. The weights are a game's, not the world's: wood is
  8 kg a cubic metre so that a 5 kg ball can move it.
- **The throw:** the ball's size and weight, where it is thrown from, the
  least and most speed, how far up it is thrown and how far to either side
  are under `ball`. Changing any of them changes what every solution does,
  so search for them again.
- **The physics:** the project uses Jolt, set in `project.godot`. The
  table, the blocks and the ball are built in `game/topple_world.gd`,
  which also decides when everything has come to rest.
- **Look:** blocks are plain boxes in their kind's colour, made in
  `_make_piece` in `game/topple_world.gd`; give them your own models there
  and keep the box shapes for the physics. The camera's place is at the
  top of `game/main.gd`.
- **Sound:** the sounds are synthesised placeholders from the feel addon.
  Put recorded audio under the same names in `audio/` to replace them.
- **Identity:** the bundle and package identifiers and the team in
  `export_presets.cfg` are placeholders. The icon is drawn from the shapes
  `tools/icon.gd` arranges; `make icon PROJECT=blueprints/block-topple`
  draws it again.

## Captures

`addons/testing/capture.gd` opens the game and saves a screenshot. For a
picture of the seventh level with a throw being aimed:

```sh
godot --path blueprints/block-topple -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_level --arg=6
```

`debug_throw` with a level throws that level's first solution, so more
`--frames` show blocks in the air; `debug_fresh` shows the first level
with its first tip, `debug_levels` the list of levels and `debug_won` the
sheet for a level cleared. On a device, a debug build opens the same way
with `--show=debug_level:6`.
