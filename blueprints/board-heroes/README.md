# Board heroes

A blueprint for a property board game: two to four players race round a loop
of spaces buying property and charging rent, each with a hero whose bonus and
power bend the rules. One player plays against computer players. The promised
behavior is in [the contract](../../contracts/behavior/board-heroes.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/board-heroes
make test PROJECT=blueprints/board-heroes
```

On a desktop, a click taps, left drag pans, right drag turns and the wheel
zooms.

## Layout

```text
rules/     the game, with no nodes: content loading and turns
game/      the scene: the board, pieces and dice, HUD, input, pacing
data/      board.json: spaces, districts, heroes, events and the rule numbers
art/       3D models, as glTF files
tests/     headless tests for the rules, the board layout and the models
addons/    links to the foundation addons the game uses
```

## Making it your own

- **Board and theme:** edit `data/board.json`. The spaces, districts, prices,
  rents, heroes, powers, events and every rule number are data; a mistake is
  reported with its location when the game starts. The board is laid out
  from the number of spaces, so a longer or shorter loop needs no code.
- **Heroes:** a hero is a list of standing modifiers and one power of a kind
  the rules know: `modifiers`, `shield`, `collect` or `jump`. A new kind is
  added in `rules/board_game.gd` and to `POWER_KINDS`. A hero's piece is
  `art/models/piece_<hero id>.glb`; without one the plain `piece.glb` is used.
- **Look:** buildings are `stake.glb` and `building_1.glb` to
  `building_3.glb`, and each kind of space has `space_<kind>.glb`. Surfaces
  coloured pure magenta in a model are repainted with the owner's or
  player's colour. The models are built by
  `assets/source/board-heroes/build_models.py`; `make models` rebuilds them.
- **Pacing:** `BOT_PAUSE` in `game/main.gd` is how long a computer player
  waits before each thing it does. The hop and roll times are at the top of
  `game/board_view.gd`.
- **Balance:** change a number, then play a few hundred games with
  `suggest()` and compare how often each hero wins.
- **Saved data:** when you change what a game stores, raise `SAVE_VERSION` in
  `game/main.gd`, register a migration there, and extend `to_dictionary` and
  the save reading in `rules/board_game.gd` together.
- **Identity:** the identifiers and team in `export_presets.cfg` are
  placeholders. The icon is drawn from the models `tools/icon.gd` arranges;
  `make icon PROJECT=blueprints/board-heroes` draws it again.

## Captures

```sh
godot --path blueprints/board-heroes -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_play --arg=45
```

`debug_play` plays that many actions of a four-player game at once and stops
on the player's turn; `debug_offer` stops when the player is offered a
property; `debug_setup` shows the hero picker.
