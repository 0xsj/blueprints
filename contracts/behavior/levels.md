# Levels

Status: implemented in `kits/addons/levels`, the first kit, extracted from
block topple on 2026-12-01 when crate push needed the same. Checked by
headless tests under Godot 4.7.2 in the four games that use it: block
topple, crate push, tower defence and circuit racer.

What a game played level by level keeps and shows between levels. It
requires the kernel, data and ui addons.

## LevelProgress

The most stars won on each level.

- `create(ids)` begins with the level ids in the order they are played and
  nothing cleared. The list is copied.
- `stars(id)` is the most stars won on a level, 0 for one never cleared.
  `total_stars()`, `most_stars()` (three a level) and `cleared()` count
  them.
- `is_open(index)`: the first level is open; any other is open once the
  one before it has been cleared. An index off either end is not open.
- `next_index()` is the first level not yet cleared, or the last when all
  are.
- `record(id, stars)` keeps the stars if they are more than the level had
  and says whether they were. More than three count as three; fewer than
  one, or an id not in the list, change nothing.
- `to_dictionary()` and `restore(ids, data)` save and load it. Stars for
  an id no longer in the list are dropped. Anything else that does not
  fit, such as four stars, is refused with `save_incompatible` and every
  problem listed.

## StarRow

A row of three stars drawn as shapes, so that none depends on a typeface
having one. The first `won` are gold and the rest hollow.

## LevelSheet

The list a game is played from. `LevelSheet.new(theme).sheet` is added to
the HUD.

- `open(levels, progress)` shows "Stars: N of M" and a button for every
  level, four to a row, with its number and its stars, or greyed with
  Locked while it is not open. `levels` holds a dictionary for each with
  its `id` and `name`. Opening again shows the progress as it then is.
- `level_pressed(index)` is sent when an open level is pressed, and
  `pause_pressed` when the button in the sheet's corner is: the sheet
  covers the shell's pause button, so it has one of its own.
- `close()`, `is_open()` and `button(index)`.

## LevelEndSheet

The sheet that says how a level went. `LevelEndSheet.new(theme).sheet` is
added to the HUD.

- `open(title, body, stars, can_go_on)` shows the heading, a row of stars
  (none at all for 0), the body, and Next level only when `can_go_on`,
  above Try again and Levels.
- `next_pressed`, `again_pressed` and `levels_pressed` report the buttons.
- `close()`, `is_open()`, `title()`, `text()`, `stars_shown()` and
  `next_button()`.

The kit's own words are translated in its `locale/`.

## Not provided

- Worlds or chapters of levels, and levels opened by a count of stars.
- Scores or times for a level, only stars.
- A picture of each level on its button.

## Wording

`LevelSheet.new(theme, title)` and `LevelEndSheet.new(theme, next, list)`
take the words for the list's heading and for the two buttons, which are
Levels, Next level and Levels unless given. A game that gives its own
translates them itself.
