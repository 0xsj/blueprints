# Crisis map

A blueprint for map-control strategy: hold back a fire season across a board
of regions with crews, firebreaks, water drops and upgrades. The promised
behavior is in [the contract](../../contracts/behavior/crisis-map.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/crisis-map
make test PROJECT=blueprints/crisis-map
```

On a desktop, a click taps, left drag pans, right drag turns and the wheel
zooms.

## Layout

```text
rules/     the simulation, with no nodes: hex map, scenario content, the season
game/      the scene: the board, HUD, input, time
data/      crisis.json: terrain, upgrades, events and every simulation number
art/       3D models, as glTF files
tests/     headless tests for the rules
addons/    links to the foundation addons the game uses
```

## Making it your own

- **Scenario:** edit `data/crisis.json`. Terrain, upgrades, events, the map
  size, the season length, when fires start and every simulation number are
  data; a mistake is reported with its location when the game starts.
- **Theme:** the rules are about something that starts in places, grows,
  spreads to neighbours and is fought with limited units. Rename the terrain,
  events and actions and swap the models to make it a flood, an outbreak or an
  invasion; the simulation does not need to change.
- **Look:** each terrain's model is `art/models/<terrain id>.glb`, with
  `burned.glb` for burned ground and `crew.glb` for a crew. Tile colours come
  from the content file. The lighting preset is chosen in `game/main.gd`.
- **Saved data:** when you change what a season stores, raise `SAVE_VERSION`
  in `game/main.gd`, register a migration there, and extend `to_dictionary`
  and the save reading in `rules/crisis_game.gd` together.
- **How crews travel:** a season is by air or by road, chosen at its start.
  `crew_travel` in `data/crisis.json` is the ticks a crew takes to cross a
  region by road; the travelling itself is `rules/crew_roads.gd`. To ship
  only one kind, call `start_season` with the kind you want in
  `_on_new_game_requested` in `game/main.gd` and drop the question.
- **Identity:** the identifiers and team in `export_presets.cfg` are
  placeholders. The icon is drawn from the models `tools/icon.gd` arranges;
  `make icon PROJECT=blueprints/crisis-map` draws it again.

## Captures

```sh
godot --path blueprints/crisis-map -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_unattended --arg=30
```

`debug_unattended` runs a season with nobody fighting the fires;
`debug_autoplay` sends crews to the hottest ones.
