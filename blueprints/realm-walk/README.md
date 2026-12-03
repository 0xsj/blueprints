# Realm walk

A blueprint for open-world role-playing games seen from behind the hero:
an island to walk, people with quests, camps of enemies that wake as you
come near, things to gather, and gear to find. The stick walks the way the
camera looks; a drag anywhere else looks around. The hero is saved where
they stand. The promised behavior is in
[the contract](../../contracts/behavior/realm-walk.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/realm-walk
make test PROJECT=blueprints/realm-walk
```

On a keyboard the arrow keys walk, Space or J strikes, K and L are the
skills, Q drinks, E speaks or gathers, B opens the bag and Tab the journal.

## Layout

```text
rules/     the game, with no nodes: definitions, the land, the journal, the hero, the island as it is walked, the automatic player
game/      the scene: the island drawn in squares round the hero, the camera, the HUD
data/      realm.json: the hero, enemies, gear, and the island's places, people, camps, nodes and quests
tests/     headless tests for the rules and the scene
tools/     the automatic player for `make balance`, and the icon
addons/    links to the foundation addons and the gear and fight kits the game uses
```

## Making it your own

- **The island** is made from `world.seed` and `world.size` by
  arithmetic in `rules/realm_world.gd`: no heightmap file. Another seed
  is another island, and everything placed on it is checked to be on dry
  land when the data loads. The sea is its edge; there is no water
  inland, which is what lets everything walk in straight lines.
- **A quest** is an entry under `quests`: who gives it, what they say
  giving it and taking it back, the quest it `needs` done first, its
  reward, and its `steps`, each one of `kill` (an enemy, a count),
  `gather` (a material, a count), `talk` (a person) or `visit` (a
  place). The tracker, the beam of light and the journal all follow from
  that.
- **A camp** is a place, a `pack`, optionally a `boss`, a `danger` that
  scales its enemies, and how long it stays empty once cleared. Its
  enemies exist only while the hero is near.
- **Fighting and gear** are as in the relic crawl, from the same two
  kits. This game adds a leash, which sends an enemy home, whole again,
  when it is led too far.
- **Is the story walkable:** `make balance BLUEPRINT=realm-walk` walks
  every quest a hundred times and says how long it took and how often it
  fell. A test does it once on every run.
- **The camera:** how far back it sits, how fast it comes round behind a
  hero who walks, and how long it waits after the player turns it, are
  at the top of `game/main.gd`.
- **How far the ground is drawn:** `CHUNK` and `KEEP` at the top of
  `game/realm_view.gd`. The ground is built in squares as the hero
  comes to them and let go behind.
- **Sound:** the sounds are synthesised placeholders from the feel addon.
  Put recorded audio under the same names in `audio/`.
- **Identity:** the bundle and package identifiers and the team in
  `export_presets.cfg` are placeholders. The icon is drawn from the shapes
  `tools/icon.gd` arranges; `make icon PROJECT=blueprints/realm-walk`
  draws it again.

## Captures

`addons/testing/capture.gd` opens the game and saves a screenshot. For a
picture a minute and a half into the story, walked by the pilot:

```sh
godot --path blueprints/realm-walk -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_walk --arg=9
```

`debug_fresh` shows a new hero with the tips, `debug_talk` someone
speaking, `debug_journal` the journal and `debug_bag` the bag. On a
device, a debug build opens the same way with `--show=debug_walk:9`.
