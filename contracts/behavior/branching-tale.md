# Branching tale

Status: implemented in `blueprints/branching-tale`. The rules and the scene
are checked by headless tests under Godot 4.7.2. See
[readiness](../../docs/READINESS.md) for what has been run on devices.

A story is read a passage at a time. Each passage offers choices; a choice
can change what the reader is carrying and what they have done, and those
decide which choices are offered later. The story has several endings, and
the endings a reader has found are kept.

## Rules and scene

`rules/` holds the game: `StoryDefinitions`, `StoryRun`, `StoryExplorer`
and `StoryProgress`. They use no nodes, input, clock or files beyond the
definitions file, and nothing in them is left to chance. `game/` holds the
scene, the sets and the panel of words, and asks the rules for every
decision.

## Definitions

Content is read from `data/story.json` through the data addon and checked
on the way in. An invalid file yields a `definitions_invalid` failure
listing every problem; a missing file yields `definitions_missing`. Nothing
is silently repaired.

- `title`, and `start`, which must name a passage.
- `stats`: up to 8. Each has an `id` (no two alike), a `name`, and
  optionally `least` (default 0), `most` (default 9), `start` (default
  the least) and `shown` (default true).
- `passages`: up to 500. Each has an `id` (no two alike) and `text`, and
  optionally a `scene`, a `mood`, a `cast` (a list of names) and an
  `ending` (its title).
- A passage with an ending has no choices. Any other has 1 to 5.
- A choice has `text`, `to` (which must name a passage, written before
  or after), and optionally `if` and `do`.
- A condition in `if` is `flag` (set), `without` (not set), or `stat`
  with `at_least` or `at_most`. An effect in `do` is `set_flag`,
  `clear_flag`, or `stat` with `add`. A stat named must exist.
- A story needs at least one ending and uses at most 24 flags.

Loading does not check that every passage can be reached or that no
reading runs out of choices. The explorer does.

## A reading

`StoryRun.create(definitions)` begins at the start with no flags and every
stat at its start.

- `choices()` is the choices open now, in the order written: those whose
  every condition holds. Each carries its place among all the passage's
  choices.
- `choose(index)` takes a choice by that place: its effects are done in
  order, and the reader is at the passage it leads to. A stat is held
  within its bounds. It fails with `over` at an ending, `no_choice` for a
  place that is not one, and `not_open` for a choice whose conditions do
  not hold.
- `is_over()` is true at a passage with an ending.
- `key()` is the same for two readings that are at the same passage with
  the same flags and stats, and for no others.
- `to_dictionary()` and `restore(definitions, data)` save and load a
  reading. An unknown passage, an unknown flag or a stat out of its
  bounds is refused with `save_incompatible` and every problem listed.
- `events` reports `chose` (from, to, choice) and `ended` (ending).

## The explorer

`StoryExplorer.explore(definitions)` reads the story every way it can be
read, and reports: every passage that can be come to and every one that
cannot; each ending that can be reached, with the fewest choices that
reach it; every passage where, in some reading, no choice is open; and for
each passage reached, the choices that reach it soonest. It fails with
`too_many` past 200,000 different states.

## Progress

`StoryProgress` keeps which endings have been found. `find(ending)` says
whether it was new. Saved and restored, an ending the story no longer has
is dropped.

## The scene

- The reading left off, or the first passage, lies behind the menu.
- New game begins the story again, after asking when a reading is saved;
  the endings found are kept. Continue goes on with the saved reading.
- A panel down the right shows the passage's words, which scroll when
  there are more than fit, and under them a button for each choice open.
  A choice that is not open is not shown at all.
- The top left shows each stat the story says to show, and how many
  endings have been found of how many there are. That count is a button:
  it opens a list of the story's endings in the story's order, with the
  title of each one found and Not found yet for each one not. While the
  list is open the shell's pause button is put away, and the menu closes
  it.
- The scene behind is the passage's: one of the sets, with the reader and
  the passage's cast standing in it, lit for its mood. In a mood that
  lights it, the fire or the lamp there burns. The camera drifts slowly
  from side to side, and not at all with reduced motion.
- At an ending the panel is headed with the ending's title and offers
  Read it again in place of choices. The ending is counted, once.
- The reading is saved after every choice and forgotten at an ending. The
  endings found are saved when one is reached.
- A tip points at the first choice until one is made.
- `game_started` is tracked when the story begins and `game_finished`
  with the ending, the number of choices made and whether it was new.

## Verified by tests

- The shipped story loads: every passage has words and is set somewhere.
- Read every way, the shipped story has no passage that cannot be
  reached, no reading with every choice shut, and every ending reachable
  in four choices or more.
- Every passage is read through the scene by the path the explorer
  gives, with its words, its choices, its scene and its cast shown, and
  every ending found on the way.
- A reading saved, closed and continued goes on from where it was, and
  the endings found outlast it.
- The whole story is read in English and Spanish, at the largest text
  and in a made-up language two fifths longer, with everything fitting.

## Not covered

- Nobody has read it but its author: whether the story is any good,
  whether the choices feel like choices, and whether six endings are
  worth finding are unjudged. The Spanish was written by the same hand
  and has not been read by a native speaker.
- One short story. There are no chapters and no way back to an earlier
  passage. The list of endings gives no hint of how to find the rest.
- The words appear at once; nothing is typed out, spoken or timed.
- The sets are a handful of plain shapes and the people are pegs.
