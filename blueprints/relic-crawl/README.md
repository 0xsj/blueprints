# Relic crawl

A blueprint for hack and slash action role-playing games: a hero seen from
above fights through a dungeon a floor at a time, with a blow, two skills
on cooldowns and a potion under the right thumb and a stick under the
left. Enemies leave gold and gear with random stats; the bag is where it
is compared, worn and sold. The hero, with everything they carry, is kept
between floors and between days. The promised behavior is in
[the contract](../../contracts/behavior/relic-crawl.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/relic-crawl
make test PROJECT=blueprints/relic-crawl
```

On a keyboard the arrow keys walk, Space or J strikes, K and L are the
skills, Q drinks and B opens the bag.

## Layout

```text
rules/     the game, with no nodes: definitions, the hero, a floor's shape, a floor's fight, the automatic player
game/      the scene: the dungeon drawn, the HUD and its round pads, the bag
data/      crawl.json: the hero, skills, enemies, floors, and what things are made from
tests/     headless tests for the rules and the scene
tools/     the automatic player for `make balance`, and the icon
addons/    links to the foundation addons and the gear and fight kits the game uses
```

## Making it your own

- **Everything that is a number or a name is `data/crawl.json`:** the
  hero's life, damage, reach and speed; each skill; each enemy; each
  floor's rooms, packs, boss and danger; the bases gear is made from,
  the affixes it can roll and the rarities.
- **An enemy** is `melee`, `ranged` or `boss`. Every blow is wound up
  for `windup` seconds first, with a ring on the ground where it will
  land, so that it can be stepped away from; make that longer for a
  heavier blow. A boss with a `volley` also shoots when the hero is out
  of reach.
- **A floor** is a chain of `rooms` laid out by chance. The first room
  is empty, each room between gets one of the floor's `packs`, and the
  last has the `boss` and its `guard`. `danger` scales the enemies'
  life, damage, xp and gold, and the level of what they leave, by the
  amounts under `scaling`.
- **Gear:** a thing is a base, which gives its slot and one stat, with
  as many affixes as its rarity allows. That is the gear kit's, shared
  with the realm walk. Add a stat by adding it to `STATS` and
  `STAT_WORDS` there, and to what the hero does with it in
  `rules/crawl_run.gd`.
- **Skills:** two kinds are built, `around` and `dash`, in the fight
  kit. A third kind is a new branch in `FightField.use_skill`. The HUD places a pad for each of
  the first two skills in the data.
- **Is it too hard:** `make balance BLUEPRINT=relic-crawl` takes a new
  hero down the dungeon two hundred times and says where it died.
- **What a fall costs:** nothing but the floor, which is laid afresh.
  `_finish` in `game/main.gd` is where gold or anything else would be
  taken.
- **Sound:** the sounds are synthesised placeholders from the feel addon.
  Put recorded audio under the same names in `audio/`.
- **Identity:** the bundle and package identifiers and the team in
  `export_presets.cfg` are placeholders. The icon is drawn from the shapes
  `tools/icon.gd` arranges; `make icon PROJECT=blueprints/relic-crawl`
  draws it again.

## Captures

`addons/testing/capture.gd` opens the game and saves a screenshot. For a
picture of the third floor being fought:

```sh
godot --path blueprints/relic-crawl -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_fight --arg=2
```

`debug_fresh` shows a new hero with the tips, `debug_bag` the bag with
things to choose between, `debug_cleared` a floor's sheet and `debug_fell`
the sheet after a fall. On a device, a debug build opens the same way with
`--show=debug_fight:2`.
