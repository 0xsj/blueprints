# Translating

Found while making the shell translatable on 2026-11-26.

- **A control translates its own text.** In Godot a Button or Label whose
  text matches a message in a loaded translation shows the translation, and
  changes when the language does. So most of a screen needs no code: write
  the English in the control and put the same English in the `.po` file.
- **Text put together in code does not.** `"%s: %s" % [label, value]` is a
  new string that matches nothing. Translate the pieces with `tr()` first,
  and build it again when the language changes
  (`NOTIFICATION_TRANSLATION_CHANGED`). The HUDs of the five games are full
  of these, which is why none of them is translated yet.
- **Do not rebuild a panel because the language changed.** The settings
  rows were freed and made again; for a frame the panel was empty and
  shorter, and a second tap meant for the language button landed on Done.
  Change what the controls say and leave them where they are.
- **A game must own the list of languages, not its addons.** An addon that
  knows Spanish would otherwise offer Spanish in a game whose own text is
  English only. So a language is offered when the game has a file for it in
  `res://locale`, and addons' files are loaded only for those languages.
- **`DirAccess.get_files_at` reports an engine error for a directory that
  is not there**, and `make test` counts any engine error as a failure. Ask
  `DirAccess.dir_exists_absolute` first.
- **Words grow.** "Language: Device language" filled its button edge to
  edge in English before any translation was tried; it became "Automatic".
  Leave a third of a button empty in English.
- **Name a language in its own words.** A player looking for Español will
  not find it under "Spanish" in a game showing Japanese.

Found while translating the island builder the same day:

- **Keep the rules in English and translate in the scene.** Rules are not
  nodes and have no `tr()`; more to the point, their messages are also what
  tests and logs read. The scene translates a message when it shows it. A
  message with names in it (`%s cannot stand on %s.`) cannot be looked up
  whole, so the rules also hand over the parts and the scene puts it
  together again.
- **Names in data are messages too.** A building's name comes from a JSON
  file and is shown through `tr()`; the translation file lists it like any
  other text. Lower-case and capitalised forms are separate messages.
- **Test by walking the game twice.** Reading what a control holds does not
  show whether it is translated, because a control translates as it draws.
  Play the same seeded game in English and in the other language, collect
  every word at the same moments, and compare: a word that is identical in
  both and that no control will translate was missed. Removing three
  translations on purpose showed the walk catches what it meets and nothing
  else, so names and tips are also checked one by one.
- **A language on the command line** (`--language=es`) pins it for tests
  and captures. Without it a test that expects English fails on a machine
  set to Spanish, once the game has Spanish.
- **List translations in the export preset.** `locale/*.po` and
  `addons/*/locale/*.po` are named in `include_filter`, and the acceptance
  run checks the APK has them. Whether they would have been exported
  unlisted was not tried.

Found while translating the crisis map:

- **Sentences the rules write have to be written twice.** "Fire has spread
  to Forest 31." comes from the rules whole. The scene makes it again from
  the entry's kind and what it names. Where an entry named something that
  was not in it (an upgrade), the rules now pass that along as well.
- **Look at every translated screen; the tests cannot see width.** Four
  buttons were cut off mid-word in Spanish with every test passing. A
  button whose text can change length should wrap, not clip.
- **Translating finds faults in the original.** The English water-drop
  button had been cutting off its price; nobody noticed until the Spanish
  one was looked at.
- **Plurals need a message each.** "%d crew%s here" cannot be translated;
  "%d crew here" and "%d crews here" can. Languages with more than two
  forms will need more than this.

Found while translating the aquarium:

- **A half-translated label passes for a translated one.** A label of two
  lines differed from its English as a whole when only one line had been
  translated. Compare line by line.
- **Label3D translates its own text too**, so a sign in the scene needs
  nothing when its text is whole, and `tr()` when it is put together.
- **A letter is what has a capital.** Asking whether a character is beyond
  the ASCII range counted arrows and the times sign as words to translate.
- **A rules file can outgrow the lint's length limit by a few lines of
  hand-over.** Give the pieces a local name once and pass that.

Learned since: the games show Spanish in an exported Android build on the
emulator, and the font has Western European letters and Hebrew only (both
2026-11-27, below). Not learned yet: the same on iOS and on a real phone.

Found while translating the dungeon run:

- **Text drawn by hand is invisible to the walk.** The names over casters
  go through `draw_string`, which no control holds; the walk has to ask for
  them, and `tr()` has to be called where they are drawn.
- **A sentence around a name needs the name's gender.** "%s is defeated."
  has no Spanish form that fits every pack, so it became "El grupo vence a
  %s." Choose wordings where the name is not what agrees.
- **A role is not a person.** "healer" beside a hero called Sanadora read
  "Sanadora · sanador"; the roles are now things (tanque, curación, daño).

Found while making a test that sees width (2026-11-27):

- **Width can be tested without a window, with three things done by hand.**
  Containers arrange on a later frame (send each
  `NOTIFICATION_SORT_CHILDREN`); a wrapped label measures its height from a
  stale width (call `update_minimum_size` on everything first, and repeat);
  and a wrapped button learns its height only when drawn (work it out from
  the font and give it as a minimum height). A control placed by anchors
  keeps a height it once needed until an offset is moved and moved back.
- **A headless window is not the project's size.** It was 1280 by 1280.
  Set it before measuring.
- **Check the check against a picture once.** The numbers looked plausible
  three fixes before they were right; a button's position in a capture
  settled it.
- **The screens nobody looked at are where the faults are.** The first run
  over all five games found one fault, on the one dungeon never captured.
- **A made-up longer language tests room before anyone translates.**
  Stretch every message by two fifths and walk the game: four games held
  and one lost a label entirely. It costs one more walk per game.
- **When a row is tight, decide which part gives way.** The board game let
  the note beside a name shrink to nothing so the name never would; the
  note was the only place that fact was shown. Shorten what is said twice.

Found while asking the typeface what it can draw (2026-11-27):

- **A desktop hides missing letters.** macOS lends a glyph from its own
  fonts and the capture looks fine. Ask the font (`Font.has_char`), not the
  picture. The wind arrow had been borrowed since the crisis map was made.
- **`has_char` on a font with fallbacks asks the fallbacks too.** To learn
  what the typeface itself has, ask the file it was loaded from.
- **A fallback font changes line height for all text**, not only for the
  letters it supplies. Adding the engine's font as a fallback moved every
  layout by a few pixels a line.
- **Draw symbols; do not write them.** Arrows, ticks and stars are not in
  most display typefaces.

Found while looking at Spanish on the Android emulator (2026-11-27):

- **One app's language can be set from outside.** `adb shell cmd locale
  set-app-locales PACKAGE --user 0 --locales es-ES` (Android 13 and later)
  changes that app alone; an empty list puts it back. The emulator's own
  language, and every other app, stay as they were.

Found while looking at Spanish on an iOS simulator (2026-11-27):

- **`TranslationServer.set_locale` to the language already set does
  nothing and tells nobody**, and `add_translation` tells nobody either.
  Controls made before the files were loaded stay in the source language
  unless the tree is sent `NOTIFICATION_TRANSLATION_CHANGED` by hand.
- **Devices do not agree on what a language is called.** The Android
  emulator said `es_ES`, the iOS simulator `es`. A test pinned with
  `--language=es` exercises neither path; the fault lived in the gap.
- **Godot's `print` on iOS goes to the system log, not to the app's
  standard output.** `simctl launch --stdout` and `--console-pty` show
  nothing of it; `simctl spawn UDID log stream --predicate ...` does.
- **Log before fixing.** Declaring `CFBundleLocalizations` was a plausible
  cure for a cause that turned out not to exist. One logged line showed the
  device was already saying `es`.
