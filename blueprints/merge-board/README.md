# Merge board

A blueprint for merge games: a board of things, crates that hand out new
ones for energy, and orders that ask for something made by dragging like
onto like. Energy comes back with time, whether the game is open or not,
and the board is always saved. The promised behavior is in
[the contract](../../contracts/behavior/merge-board.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/merge-board
make test PROJECT=blueprints/merge-board
```

On a desktop, drag with the left mouse button held.

## Layout

```text
rules/     the game, with no nodes: definitions, the game, the pilot
game/      the scene: board and token drawing, HUD, dragging, saving
data/      merge.json, the chains and every number
tests/     headless tests for the rules and the scene
tools/     the automatic player for `make balance`, and the icon
addons/    links to the foundation addons the game uses
```

## Making it your own

- **Chains:** `chains` in `data/merge.json`. A chain is the name of its
  crate, a colour, the level it opens at, and `items`: the name of the
  thing at each tier, the first tier first. Two alike merge into the
  next. A new chain needs no code.
- **Energy:** `energy`: the most held, the seconds one point takes to
  come back, what a new thing costs, and what coins buy. This is the
  game's pace: everything a player makes costs one energy for each
  first-tier thing that went into it.
- **Orders:** `orders`: how many are open, how often one asks for two
  things, the tiers it may ask for at a level, and what it pays in coins
  and experience for each first-tier thing asked for.
- **Levels:** `levels`: the experience the second level takes, how much
  more each one after, and the last level.
- **Balance:** after changing any of those run
  `make balance BLUEPRINT=merge-board RUNS=50` and the tests. Coins that
  buy energy are a loop: if an order pays more coins than the energy it
  cost would cost to buy back, the game never has to wait, which is what
  the first numbers here did. A test holds the pilot's level after ten
  minutes and after two hours.
- **Look:** a thing is a disc in its chain's colour with its tier
  written on it, made by `token` in `game/merge_view.gd`. Return a model
  for each chain and tier from there.
- **Time away:** the game is saved with the time it was saved at, and
  the time since is made up when it is read back, up to a week. A clock
  set back counts as no time.
- **Sound:** the sounds are synthesised placeholders from the feel addon.
  Put recorded audio under the same names in `audio/` to replace them.
- **Identity:** the bundle and package identifiers and the team in
  `export_presets.cfg` are placeholders. The icon is drawn from the shapes
  `tools/icon.gd` arranges; `make icon PROJECT=blueprints/merge-board`
  draws it again.

## Captures

`addons/testing/capture.gd` opens the game and saves a screenshot. For a
picture of a board the pilot has played for half an hour of its time:

```sh
godot --path blueprints/merge-board -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_played --arg=30
```

`debug_fresh` shows a new board with its first tip. On a device, a debug
build opens the same way with `--show=debug_played:30`.
