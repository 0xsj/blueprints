# Crate push

A blueprint for level-based grid puzzles: a small board, a player who
steps a square at a time, and crates to push onto red marks, over ice that
will not let anything stop and across holes that swallow a crate. Nothing
is left to chance, so a solver proves every level and sets its par. The
promised behavior is in
[the contract](../../contracts/behavior/crate-push.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/crate-push
make test PROJECT=blueprints/crate-push
```

On a desktop the arrow keys step, and so does dragging the mouse with the
left button held.

## Layout

```text
rules/     the game, with no nodes: definitions, the board, the solver
game/      the scene: board drawing, figures, HUD
data/      push.json, every level
tests/     headless tests for the rules and the scene
tools/     the solver for every level, the automatic player, and the icon
addons/    links to the foundation addons and the levels kit
```

The list of levels, the stars and the progress kept between levels come
from the `levels` kit, which block topple shares.

## Making it your own

- **Levels:** edit `data/push.json`. A level is rows of letters, at most
  12 across and 8 down: `#` a wall, `.` floor, `x` a mark, `~` ice, `o` a
  hole, `_` nothing at all, `p` the player, `c` a crate, and `P` and `C`
  for the player or a crate standing on a mark. A board needs one player
  and a crate for every mark; a mistake is reported with its place when
  the game starts.
- **Solutions and par:** after adding or changing a level, run
  `godot --headless --path blueprints/crate-push -s res://tools/solve.gd`.
  It prints the fewest moves that solve each level, to paste in as the
  level's `solution`, and a `par` a fifth above that. A test fails if a
  level cannot be solved, if its written solution is not the shortest, or
  if its par is not above that. The search tries every board that can be
  reached, so it is quick for a few crates in a small room and gives up
  past 400,000 boards.
- **New kinds of square:** add the kind to `Tile` and its letter to
  `SYMBOLS` in `rules/push_definitions.gd`, give it its meaning in
  `PushBoard.advance`, which the game and the solver both go through, and
  its shape in `game/push_figures.gd`.
- **Stars:** three for solving within par, two for up to half as many
  moves again, one otherwise; in `PushBoard.stars`.
- **Look:** the squares, the crate and the player are plain shapes made
  in `game/push_figures.gd`. Return your own models from there. The
  camera's angle is at the top of `game/main.gd`; it stands back by
  itself to fit each board.
- **Sound:** the sounds are synthesised placeholders from the feel addon.
  Put recorded audio under the same names in `audio/` to replace them.
- **Identity:** the bundle and package identifiers and the team in
  `export_presets.cfg` are placeholders. The icon is drawn from the shapes
  `tools/icon.gd` arranges; `make icon PROJECT=blueprints/crate-push`
  draws it again.

## Captures

`addons/testing/capture.gd` opens the game and saves a screenshot. For a
picture of the last level part of the way through its solution:

```sh
godot --path blueprints/crate-push -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_level --arg=11
```

`debug_fresh` shows the first level with its first tip, `debug_levels`
the list of levels and `debug_won` with a level the sheet for it solved.
On a device, a debug build opens the same way with `--show=debug_level:11`.
