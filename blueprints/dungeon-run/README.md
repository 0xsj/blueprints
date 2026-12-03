# Dungeon run

A blueprint for a timed party dungeon: lead a tank, a healer and damage
dealers through packs of enemies and bosses, stop dangerous casts, and beat
the clock to push a key to harder levels. It is played with the phone held
sideways. The promised behavior is in
[the contract](../../contracts/behavior/dungeon-run.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/dungeon-run
make test PROJECT=blueprints/dungeon-run
```

On a desktop, a click taps, left drag pans, right drag turns and the wheel
zooms.

## Layout

```text
rules/     the game, with no nodes: content loading, a run, a suggested
           leader, and progress between runs
game/      the scene: the room and its figures, HUD, input, pacing
data/      dungeon.json: heroes, enemies, dungeons, affixes, upgrades, numbers
art/       3D models, as glTF files
tests/     headless tests for the rules, the view and the models, with their
           own small content
addons/    links to the foundation addons the game uses
```

## Making it your own

- **Theme:** edit `data/dungeon.json`. Nothing in the rules is about
  crypts: rename the heroes, enemies and dungeons to make it a heist, a
  spaceship boarding or a monster hunt.
- **Dungeons:** a dungeon is sections of packs. More forces than required
  gives the player packs to skip; a boss in a section bars the way on. Each
  section is drawn as one room, laid out from its packs, so a longer or
  shorter one needs no code.
- **Figures:** a hero or an enemy is drawn with `art/models/<id>.glb`, or
  the plain `hero.glb` or `enemy.glb` without one. Surfaces coloured pure
  magenta in a model are repainted with its colour from the data. The
  models are built by `assets/source/dungeon-run/build_models.py`;
  `make models` rebuilds them.
- **Rooms:** a dungeon's floor and wall colours are its entry in `LOOKS` in
  `game/dungeon_view.gd`; one with no entry gets `DEFAULT_LOOK`.
- **Heroes:** an ability is one of the kinds the rules know: `shield`,
  `heal`, `burst` or `interrupt`. A new kind is added in `use_ability` in
  `rules/dungeon_run.gd` and to `ABILITY_KINDS`.
- **Difficulty:** `level_health_step` and `level_damage_step` set how fast
  keys get harder, and each affix's `from_level` when it arrives. A new
  kind of affix is added where enemies die or strike in
  `rules/dungeon_run.gd` and to `AFFIX_KINDS`.
- **Champions:** `champion_chance` in the rules is how likely each enemy
  outside a boss pack is to be a champion in a run, and `champion_health`,
  `champion_damage` and `champion_forces` what that makes it. They are what
  makes one run of a dungeon differ from the next; leave the chance out, or
  set it to 0, for a dungeon that is the same every time.
- **Pace:** `TICK_RATE` in `game/main.gd` is how many ticks pass in a second.
- **Balance:** change a number, then have `DungeonLeader.finish` play every
  level and see where runs stop being in time and where they stop being
  finished. The tests in `tests/test_dungeon_leader.gd` hold the shipped
  content to that shape.
- **Saved data:** when you change what is stored, raise `SAVE_VERSION` in
  `game/main.gd`, register a migration there, and extend `to_dictionary` and
  the save reading in `rules/dungeon_run.gd` and
  `rules/keystone_progress.gd` together.
- **Identity:** the identifiers and team in `export_presets.cfg` are
  placeholders. The icon is drawn from the models `tools/icon.gd` arranges;
  `make icon PROJECT=blueprints/dungeon-run` draws it again.

## Captures

```sh
godot --path blueprints/dungeon-run -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_fight --arg=60
```

`debug_fight` shows a level 3 run the suggested leader has played for that
many ticks; `debug_fresh` is a run that has just begun; `debug_setup` is the
screen where a run is chosen.
