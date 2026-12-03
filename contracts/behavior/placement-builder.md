# Placement builder

Status: implemented in `blueprints/placement-builder`. The rules are checked
by headless tests under Godot 4.7.2. See [readiness](../../docs/READINESS.md)
for what has been run on devices.

The player places buildings from a hand onto an island. Each placement scores
points from the building itself and from what is near it. Reaching a score
threshold grants a choice of pack, which refills the hand. The run ends when
nothing more can be placed.

## Rules and scene

`rules/` holds the game: `IslandMap`, `PlacementDefinitions`,
`BuildingDefinition` and `PlacementGame`. They use no nodes, input, files
beyond the definitions file, or clock. Save files are written by the scene. `game/` holds the scene, drawing and
HUD, which ask the rules for every decision.

## Island

- A map is a grid of cells, each water, sand, grass, forest or rock. Sizes are
  8…64 per side. Cells outside the map count as water.
- `IslandMap.generate` builds an island from a `SeededRng`. The same stream
  position gives the same island. The outermost ring of cells is always water.
- Generation retries, up to eight times on the same stream, until at least 18%
  of cells are grass.
- `IslandMap.from_rows` reads a map from text rows (`~ . g f r`) and refuses
  empty, ragged or unknown input with `invalid_map`.

## Definitions

Content is read from `data/placement.json` through the data addon and checked
on the way in. An invalid file yields a `definitions_invalid` failure listing
every problem; a missing file yields `definitions_missing`. Nothing is
silently repaired.

- A building has an id, a name, the terrains it may stand on (never water), a
  base score, a radius of 1…6 cells, and bonuses.
- A bonus names a building or a terrain, points per match (which may be
  negative) and an optional limit on how many matches count.
- A pack has an id, a name, contents, an optional minimum level, and whether
  it may be offered. The starting pack must be a listed pack.
- Thresholds: reaching level *n* needs `n × first + growth × n × (n − 1) / 2`
  total score. Map size and thresholds are optional and default to 24 × 24,
  12 and 6.
- Numbers must be whole and inside their documented range.

## Placing

`preview(building, cell)` and `place(building, cell)` apply the same checks,
in this order, and return the first failure:

| Code | When |
| --- | --- |
| `wrong_phase` | A pack choice is pending, or the run is over |
| `unknown_building` | The id is not defined |
| `not_in_hand` | The hand has none of that building |
| `out_of_bounds` | The cell is outside the map |
| `occupied` | A building already stands on the cell |
| `wrong_terrain` | The building may not stand on that terrain |

A refused placement changes nothing. A preview never changes anything.

## Scoring

The score for a placement is the building's base plus each of its bonuses.

- A cell or building is in reach when its straight-line distance, measured
  between cell centres, is at most the radius.
- A building bonus counts already-placed buildings of the named kind in reach.
- A terrain bonus counts cells of the named terrain in reach, not counting the
  building's own cell and not counting cells outside the map.
- A bonus with a limit counts at most that many matches.
- Only the new building scores. Buildings already placed do not gain or lose
  points from later neighbours.
- The result lists each part: its label, points, and the cells that matched.

Scores may be negative, and the total may go down.

## Levels and packs

- After a placement, each threshold the score has reached raises the level by
  one and owes the player one pack choice.
- While a choice is owed, two distinct packs are offered, drawn with the run's
  random stream from packs that may be offered and whose minimum level has
  been reached. If only one is eligible, one is offered. If none is, the
  choice is skipped.
- `choose_pack(index)` adds the pack's contents to the hand. An index that is
  not on offer fails with `invalid_choice`; choosing when nothing is owed
  fails with `wrong_phase`.
- Several levels gained at once give several choices, one after another.

## End of a run

The run is over when no pack choice is owed and either the hand is empty or no
building in the hand can legally stand anywhere. Nothing can be placed
afterwards.

## Saving a run

- `to_dictionary()` returns everything needed to continue a run, as JSON
  values: the island, the random stream, score, level, phase, pending choices,
  hand, offers and placed buildings.
- `restore(definitions, data)` rebuilds the run. A restored run continues
  exactly as the original would have: the same offers, the same scores.
- Restore checks every field against the definitions it is given. Missing or
  out-of-range values, unknown buildings or packs, a building on a cell where
  it cannot stand, two buildings on one cell, and offers that do not match the
  phase are refused with `save_incompatible`. Nothing is repaired or guessed.
- The scene saves after every placement and pack choice, and removes the save
  when the run ends. On start it continues the saved run if there is one.
- A save that cannot be read or restored is left on disk, a new island starts,
  and the player is told the saved island could not be loaded.
- Starting with `-- --no-save` neither loads nor writes a save.

## Scene

- Landscape. The score is in the top left corner, the hand runs along the
  bottom, and the preview of a placement sits above its right end. One
  finger pans, two fingers zoom and turn.
- Choosing a building in the hand, then tapping a cell, shows a preview: a
  translucent model, a ring at the building's radius, tiles on the cells that
  add or remove points, and the score with its parts. Build confirms; Cancel
  clears. A spot that cannot be used shows why and disables Build.
- Taps on HUD panels never reach the island.
- A new run picks its seed from the clock. The results screen shows the seed.
- The highest final score is kept between runs. From the second run on, the
  results screen says under the score either that it is a new best and what
  the best was, or what the best still is.
- The game opens on the shell's menu with an island behind it. Continue is
  offered when the saved run has at least one building. New game plays the
  island on screen if nothing is built on it, and otherwise asks before
  replacing the run with a new island.
- Pausing, settings and the results screen come from the shell. The settings
  are sound volume, music volume, vibration, Reduce motion, Graphics and
  Text size. The music is MusicKit's `bright` tune. Reduce motion also
  stops camera smoothing and screen fades. Graphics is Auto, Low, Medium or
  High and takes effect at once.
- The island is one piece of faceted ground that slopes between cells and
  flattens at each cell's middle, where buildings stand. The sea is at height
  0, with shallows and foam around the shore.
- Buildings, trees and rocks are low-poly models in `art/models`, made by a
  Blender script. A building's model is chosen by its `shape`; a shape with no
  model is shown as a plain block and a warning is logged.
- Trees sway, windmill sails turn, cottages smoke and a placed building raises
  dust. Reduce motion stops all of these and stills the water.
- While a building is selected, faint lines mark the cells.
- The hand bar shows a picture of each building's model.
- A new island is framed on its land, not on the whole map.
- Debug builds print one line about the device's graphics ten seconds after
  starting.
- Choosing a building, previewing a spot, a refused spot, a placement, a
  pack choice and the end of the run each have a sound, and most a vibration.
  A placed building drops into place and its score floats up from it. A
  higher-scoring placement sounds at a higher pitch.
- `-- --seed=N` makes every new island in the session island N.
- A new player is shown three tips, each pointing at what it is about and
  done once the player has done it or pressed OK: choose a building from
  the hand, tap the island to try a spot, and press Build. Show tips in
  Settings turns them off, or back on from the start.

## Languages

- The game is in English and Spanish. Its Spanish is `locale/es.po`, which
  is also what makes the settings offer a language; another language is
  another file beside it.
- Everything a player reads is translated: the score bar, the hand, the
  hints, the scoring preview and its parts, why a spot cannot be used, the
  pack offer, the tips, the results, and the names of buildings, packs and
  terrain.
- The rules word things in English and are not translated; the scene
  translates what it shows. A refusal that names a building and a terrain
  is put together again in the player's language.
- Text built in code is built again when the language changes.
- The game's own name is not translated.

## Not provided

- Undo, several save slots, and choosing a seed.
- Music, recorded sounds, and animation beyond the placement drop.
- Art from an artist: the models are simple shapes built by script. Sounds
  are synthesised placeholders.
- Hints, tutorials, high scores and any online feature.
- Tuned balance: the shipped numbers are a first pass.
