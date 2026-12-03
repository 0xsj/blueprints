# Crate push

Status: implemented in `blueprints/crate-push`. The rules and the scene are
checked by headless tests under Godot 4.7.2. See
[readiness](../../docs/READINESS.md) for what has been run on devices.

The player steps about a small board a square at a time and pushes crates.
A level is solved when every red mark has a crate on it. Fewer moves win
more stars, and solving a level opens the next.

## Rules and scene

`rules/` holds the game: `PushDefinitions`, `PushBoard` and `PushSolver`.
They use no nodes, input, clock or files beyond the definitions file, and
nothing in them is left to chance. `game/` holds the scene, the drawing and
the HUD, and asks the rules for every decision. Progress between levels,
the list of levels and the sheet at a level's end come from
[the levels kit](levels.md); swipes are read by the ui addon's
`SwipeReader`.

## Definitions

Content is read from `data/push.json` through the data addon and checked on
the way in. An invalid file yields a `definitions_invalid` failure listing
every problem; a missing file yields `definitions_missing`. Nothing is
silently repaired.

- `levels`: up to 200. Each has an `id` (no two alike), a `name`, a `par`
  (1 to 999, the moves three stars allow), `rows` and optionally a
  `solution`.
- `rows` are strings of equal length, at most 12 letters across and 8
  rows down: `#` a wall, `.` floor, `x` a mark, `~` ice, `o` a hole, `_`
  nothing, `p` the player, `c` a crate, `P` the player on a mark and `C` a
  crate on a mark.
- A board must have exactly one player, at least one mark, at least as
  many crates as marks, at most 6 crates and at most 8 holes.
- A `solution` is a string of the letters `U`, `D`, `L` and `R`. It is
  not played when the file is read; a test does that.
- Squares are numbered row by row from the top left.

Nothing checks on loading that a level can be solved. The test below does.

## A board

`PushBoard.create(definitions, index)` begins a go at one level.

- `move(direction)` steps the player one square up, down, left or right.
  It fails with `bad_direction` for anything else, `over` once the level
  is solved, and `blocked` when the way is shut; a failed step is not
  counted.
- Walls, the edge of the board, squares of nothing and open holes stop
  the player.
- Stepping into a crate pushes it one square the same way, if that square
  is floor of any kind with no crate on it, or a hole. Otherwise the step
  is blocked: two crates are never pushed at once.
- A crate pushed onto ice goes on in a straight line until the square
  beyond is not ice or cannot take it; it comes to rest on the first
  square that is not ice, or on the last of the ice.
- A crate that comes to a hole drops in and is gone, and the hole is
  floor from then on.
- The player on ice goes on the same way until the next square would stop
  them or holds a crate. A crate met in a slide is not pushed.
- Each step is one move however far anything slid. `moves` and `pushes`
  count them.
- The level is solved when every mark has a crate on it. A spare crate
  may be anywhere.
- `undo()` takes back the last move and its count, any number of times
  back to the start. It fails with `nothing_to_undo` at the start and
  `over` once solved.
- `stars()` is 0 until solved, 3 within the level's par, 2 for up to half
  as many moves again (rounded up), and otherwise 1.
- `events` reports `moved` (from, to, slid), `pushed` (from, to, fell),
  `undone` and `solved` (moves, stars).
- `PushBoard.advance(level, state, direction)` is the step itself, on a
  bare state. Both `move` and the solver go through it.

## The solver

`PushSolver.solve(level, from, most)` finds the fewest moves that solve a
level from a state, or from its start.

- It succeeds with the moves, as letters, and how many boards it looked
  at. No shorter way exists.
- It fails with `unsolvable` when every board that can be reached has been
  tried, and with `too_many` past `most` boards, 400,000 unless told
  otherwise.
- `PushSolver.play(board, moves)` steps a board through written moves
  until one is refused, and returns how many were taken.

## The scene

- A level lies behind the menu: the first not yet solved.
- New game forgets the stars, after asking when there are any to lose, and
  opens the list of levels. Continue, offered once a level has been
  solved, opens the list as it is.
- A swipe anywhere outside a button steps once that way; so does each of
  the four arrow buttons at the bottom right, and each arrow key. Nothing
  moves while a sheet is up or once the level is solved.
- The top left shows the level, the moves made and the par. Undo, greyed
  when there is nothing to take back, Start again and Levels are at the
  bottom left.
- The camera looks down at an angle and stands back far enough to show
  the whole board, whatever its size and the shape of the screen.
- The player and crates slide to where they went; with reduced motion
  they are put there at once.
- When a level is solved the board is looked at for 0.7 seconds, or not
  at all with reduced motion, and then a sheet says Level solved, with its
  stars and the moves it took, what three stars take when fewer were won,
  and that it was the last level when it was. It offers Next level unless
  it was the last, Try again and Levels.
- Stars are saved when a level is solved with more than it had. A level
  in progress is not saved.
- Tips teach moving, pushing and Undo on the first level, ice on the
  first level with ice and holes on the first with a hole.
- `game_started` is tracked with the level when one begins and
  `game_finished` with the level, the stars and the moves when one is
  solved.

## Verified by tests

- The shipped levels load, each with a solution, and ice and holes are
  each used in at least two.
- Every level's written solution solves it; the solver finds no shorter
  way; and its par is above that.
- Every level is played to its end through the scene by its solution,
  with the crates drawn where the board has them.
- The scene is played from the menu through every level in English and
  Spanish, at the largest text and in a made-up language two fifths
  longer, with everything fitting.

## Not covered

- Nothing has been played by a person: whether the levels are in order of
  difficulty, or any good, is unjudged. The solver measures length, not
  difficulty.
- No hints, and no detection of a board that can no longer be solved: a
  crate pushed into a corner is found out by the player.
- A level in progress is lost when the game is closed.
