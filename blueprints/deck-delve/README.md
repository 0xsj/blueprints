# Deck delve

A blueprint for deck-builder roguelikes: a run of card fights against
enemies that show what they will do next, a card added to the deck after
each win, a rest now and then, and a last fight at the end. Health is
carried from fight to fight, and a run lost is begun again from nothing.
The promised behavior is in
[the contract](../../contracts/behavior/deck-delve.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/deck-delve
make test PROJECT=blueprints/deck-delve
```

## Layout

```text
rules/     the game, with no nodes: definitions, a fight, the run, the pilot
game/      the scene: the stage and its figures, HUD, card faces
data/      deck.json, every card, enemy, encounter and stage
tests/     headless tests for the rules and the scene
tools/     the automatic player for `make balance`, and the icon
addons/    links to the foundation addons the game uses
```

## Making it your own

- **Cards:** `cards` in `data/deck.json`. A card has a `cost`, a
  `rarity` (`starter`, `common`, the default, or `rare`), a `description`
  and `effects`, done in order: `damage` (with `times` for several hits
  and `all` for every enemy), `block`, `draw`, `energy`, `weak` and
  `expose` (turns, on the enemy aimed at or `all`). `exhaust` makes a card
  usable once a fight. The description is what the player reads; nothing
  checks it against the effects. A new kind of effect is added to
  `CARD_EFFECTS` in `rules/deck_definitions.gd` and given its meaning in
  `DeckBattle._apply`.
- **Enemies:** `enemies`: a `health` and `moves`, gone through in order
  and round again: `attack` (with `times`), `block`, `weaken` and
  `expose`. `encounters` put one to three of them together, in a `tier`:
  `fight`, `elite` or `boss`.
- **The run:** `stages` is the run, in order: `fight`, `elite`, `rest` or
  `boss`. `run.grow_a_stage` makes enemies hardier and harder-hitting the
  further in they are met. `starter_deck` is what a run begins with.
- **Balance:** after changing any of those run
  `make balance BLUEPRINT=deck-delve RUNS=200` and the tests. A test holds
  the pilot's wins between one run in five and nine in ten over thirty
  seeds, so a change that makes the game a walkover or a wall shows up.
- **Look:** the player and the enemies are plain shapes made by
  `player_figure` and `enemy_figure` in `game/deck_view.gd`; return your
  own models from those. A card's face is `game/card_face.gd`.
- **Sound:** the sounds are synthesised placeholders from the feel addon.
  Put recorded audio under the same names in `audio/` to replace them.
- **Identity:** the bundle and package identifiers and the team in
  `export_presets.cfg` are placeholders. The icon is drawn from the shapes
  `tools/icon.gd` arranges; `make icon PROJECT=blueprints/deck-delve`
  draws it again.

## Captures

`addons/testing/capture.gd` opens the game and saves a screenshot. For a
picture of the fifth stage, a turn into its fight, played up to by the
pilot:

```sh
godot --path blueprints/deck-delve -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_stage --arg=4
```

`debug_fresh` shows a run just begun, with its first tip, `debug_reward`
the cards on offer after a fight, `debug_rest` a rest, `debug_deck` the
deck, and `debug_finish` the results. On a device, a debug build opens the
same way with `--show=debug_stage:4`.
