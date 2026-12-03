# Testing

Status: implemented in `foundation/addons/testing`. Its pass path was run under
the pinned Godot 4.7.2 on 2026-11-24; its failure paths were exercised under
4.5.1 the same day.

## Discovery

The runner loads every file named `test_*.gd` that sits in or below a
directory named `tests`, under `res://addons` and `res://tests`. Linked addon
directories are included. Files are run in path order.

A test file extends `TestCase`. Every method whose name starts with `test_`
runs on a fresh instance. Tests start on the first frame, once the scene tree
is running, so a test can put a scene in the tree and find it ready.

A test may wait with `await`, and the next test starts when it is done. A
test that never waits runs in one frame, as all of them did before a game
used the engine's physics.

## Compile check

Before any test, the runner loads every `.gd` file in the project, linked
addons included. A script that does not compile counts as a failure, whether
or not a test uses it.

## Result

- A test fails when any `check`, `check_eq` or `check_near` fails, or when it
  makes no checks at all.
- `check_eq` requires the same type as well as an equal value.
- A file that cannot be loaded, or does not extend `TestCase`, counts as a
  failure.
- The runner exits 0 only when at least one test ran and none failed.
- `make test` also fails the run when the engine log contains an `ERROR:` or
  `SCRIPT ERROR:` line.

## Playing a scene

`SceneHarness` lets a test play a real scene through the signals its HUD,
camera and shell send. Nothing is drawn and no real time passes.

- `open(path, arguments)` instantiates a scene and adds it to the tree, where
  it is ready at once. If the scene has a node named `App` that takes launch
  arguments, it is given `arguments`, which are `--no-save` unless others
  are passed, so a test never reads or writes a player's saves. It returns
  null when there is no scene at the path. `add(scene, arguments)` does the
  same for a scene made in code.
- `play(nodes, seconds)` moves time on by calling each node's `_process`,
  in the order given, a tenth of a second at a time. A part frame counts as
  a whole one. A node the tree has paused is skipped, as the engine would
  skip it. Nodes that are not listed get no time: tweens and timers do not
  run.
- `await simulate(seconds)` lets the engine's own physics run for that much
  of its time and returns when it has. A step is the same sixtieth of a
  second as in play; thirty times as many are taken a second, unless
  another speed is passed, so the wait is short. The ticks a second, the
  time scale and the most steps a frame are put back afterwards.
- `peek(node, member)` reads a member a script keeps to itself.
- `close(scene)` frees the scene and leaves the tree running, and drawn at
  the standard text size, for the next test.

Every blueprint has a `tests/test_scene.gd` that starts from the menu and
plays a whole game this way.

## Captures

`capture.gd` shows a scene in a real window, optionally calls one method on it
and sends touches, then saves the window contents as a PNG.

- It needs a display; it does not work with `--headless`.
- The window is made non-resizable, so a tiling window manager cannot change
  the layout the taps are aimed at.
- `--tap=X,Y` sends a touch press and, two frames later, a release at a
  viewport position. Taps go through the engine's normal input path, so UI
  controls and `_unhandled_input` see them as they would a finger.
- It exits 0 only when the image was written. A missing output path, an
  unloadable scene or a missing method exits 1.
- A capture is evidence that a scene renders and responds on the machine that
  ran it. It is not a device test.
- A capture runs the real game, saving included. Pass the game's `--no-save`
  option unless the capture is about saving, or it will read and write the
  save a person playing on the same machine uses.

## Automatic games

`addons/testing/run_balance.gd` plays many automatic games of a project
and prints what came of them, for judging a change to its numbers.

- The project says how a game is played in `res://tools/balance.gd`: a
  `TITLE`, optionally `NOTES`, and a static `play(seed)` that plays one
  game by the rules alone and returns what to measure, as names to numbers
  or true and false. The same seed must give the same answer. `play` may
  wait with `await`, for a game whose pieces the engine's physics moves.
- `--runs=N` games are played, 20 unless told otherwise and at most 500,
  with seeds counting up from `--first-seed`, 1 unless told otherwise.
- It prints a table in Markdown: for each measure the least, the middle,
  the average and the most, or for true and false how often it was true.
  `--out=PATH` also writes the table to a file.
- It exits 1, with a reason, when the project has no such file, the file
  has no `play`, or a game gives nothing to measure.
- `make ci` plays two games of every blueprint this way, so the script
  itself is run on every check.
- `BalanceStats.summarise` and `BalanceStats.table` do the arithmetic and
  the layout. Measures keep the order they first appear in; text and
  numbers that are not numbers are left out; a measure missing from some
  games is counted over the games that have it.
- It measures what an automatic player does. It cannot say whether a game
  is fun, or how a person would play.

## Translations

`TranslationCheck` helps a game test that it is translated.

- `words(node)` is the text of every visible button and label under a
  node, in tree order, as each control holds it.
- `untranslated(in_source, in_other, names)` compares what `words` gave at
  the same moments in the source language and in another, with the other
  one showing, and returns the words left in the source language. A word
  counts as translated when it differs between the two or when its control
  will translate it as it draws. A label of several lines is judged line
  by line, so one translated line does not hide another. Words with no
  letters (digits, arrows, signs) and those listed as names are let be. A
  different number of words is itself reported.
- `unused(translation, source)` is the messages of a translation that
  appear nowhere in the text they should have come from, capitals aside.
- `broken(translation)` is the messages whose translation is empty or has
  lost a `%d`, `%s` or `%+d`.
- `source_of(directories)` is every script and data file under them as one
  text, tests and translations left out.
- `long_version(language, by)` is a made-up language: every message the
  project and its addons translate for `language`, saying what the source
  says made `by` times as long (1.4 unless told). A short message grows as
  one word and a longer one gains words; placeholders are kept, and text
  with no letters is left alone. `show_long` shows it, under a locale no
  game here offers, and `hide_long` takes it away and shows English.
- Each game's translation test walks the game once more in that language
  and fails on anything `FitCheck` reports, so a screen is known to hold a
  language two fifths longer than English before one is written.
- Each walks it again at the largest text size, in English and in every
  language the game has, and fails the same way. A last walk tries the two together: the longer language at
  the largest size.
- It finds words left in the source language. It cannot tell a good
  translation from a bad one, or a word that no longer fits its button;
  that is `FitCheck`.

## Starting a language

`addons/testing/new_language.gd` starts a translation.

- Given `--code=fr`, it writes `fr.po` beside the game's translation file
  and beside each addon's, with the same messages in the same order, their
  notes kept and every translation empty. `--from=` names the language to
  copy the messages of; without it, the first the game has.
- It never writes over a file that is there, and refuses a code that is not
  letters and underscores, the source language, or the language copied.
- Each game's translation test goes by the files in `locale/`, so the new
  language is tested from then on: every empty translation is listed until
  it is filled.

## The app icon

`addons/testing/make_icon.gd` draws a project's icon from its own models,
and `IconFrame` holds the arithmetic and the checks.

- A project says what its icon shows in `res://tools/icon.gd`: a static
  `subject()` that returns the models, arranged, and optionally `TOP` and
  `BOTTOM` (the colours behind them) and `FROM` (where the camera stands).
- The script writes four pictures beside `project.godot`, or into `--out=`:
  `icon.png`, 1024 by 1024 and with no see-through pixel, for the stores and
  iOS; `icon_foreground.png` and `icon_background.png`, 432 by 432, the two
  layers of an Android adaptive icon; and `icon_monochrome.png`, the
  foreground's outline in white, which Android tints for themed icons.
- The subject is drawn once to be measured and then framed by what was
  drawn, in the middle: 72 parts in 100 of the icon's side, 56 in 100 of
  the foreground's, which keeps it inside the 66 parts in 108 that every
  launcher shows.
- It needs a window, since it draws with the graphics card. It is run by
  hand (`make icon`) and its pictures are kept; `make ci` does not run it.
- `IconFrame.project_problems()` lists what is wrong with the pictures a
  project has and with how `export_presets.cfg` names the layers. Each
  game's `tests/test_icon.gd` expects none, so a picture put there by hand
  is held to the same rules.
- `infra/testing/ios_simulator_smoke.sh` also saves `home.png`, the home
  screen after the app is closed, where the icon can be seen.
- Not provided: the dark and tinted icons iOS allows, and the pictures a
  store listing wants.

## Export settings

`PresetCheck` finds faults in `export_presets.cfg` that no export reports.

- A project has two Android presets: `Android`, which makes APKs, and
  `Android Bundle`, which makes the app bundle Google Play takes.
  `bundle_problems(text)` lists where they disagree: an option one has and
  the other lacks or sets differently, or a different platform or list of
  what goes into the app. Settings under `gradle_build/` are the bundle's
  own and are not compared.
- It also says when either preset is missing, or when the bundle preset
  does not build with Gradle or does not make a bundle.
- Each game's `tests/test_export.gd` expects none for its own file.

## What fits

`FitCheck` helps a game test that what a screen says fits where it is said.

- `settle(node)` lays a scene out at once, at the size the project is
  designed for. A headless test never reaches the frame on which containers
  arrange their children, and never draws, which is when a wrapped button
  learns its height; `settle` does both by hand.
- `problems(node)` is one line for each visible button or label under a
  node that does not fit: its text is cut off (it clips and is wider than
  its box, or it wraps and shows fewer lines than it has), it runs off the
  screen, or it runs out of the panel it is in. Each line names the text
  and gives the sizes.
- What is inside a scrolling list is not judged for running off, only for
  being cut off. A control with the metadata `fit_free` set to true is not
  judged at all, nor anything under it; floating labels have it.
- Each game's translation test calls both at every moment it reads the
  screen's words, in every language, and fails on any line.
- It judges buttons and labels. It does not see text drawn by hand, two
  controls lying over each other, text too small to read, or a notch; and
  it sees only the screens a test brings up.

## Limits

- GDScript has no exceptions. A runtime error ends that test method early; the
  runner itself only sees the checks made before it. The log check in
  `make test` is what catches these, so run tests through `make test`.
- A scene test checks what the scene does, not what it draws: there are no
  assertions on rendered output, real touches or the passing of real time.
  Captures are still checked by eye. `FitCheck` is the exception: it
  measures whether text fits, without drawing it.
