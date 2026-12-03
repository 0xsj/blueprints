# Translating a game

This is the guide every generated project gets as `TRANSLATING.md`, with
the commands as they are run here, in the repository of blueprints. See
also [what was learned doing it](../notes/translating.md).

The game is in English and Spanish. The Spanish was written as an example
and has been read by nobody who speaks it: have it checked before shipping.

A language is offered when `locale/` has a file for it. Nothing else lists
the languages: the settings screen, the tests and the exported builds all go
by the files.

## Adding a language

1. Start the files.

   ```sh
   make language PROJECT=blueprints/<name> CODE=fr
   ```

   This writes `locale/fr.po` and an `fr.po` beside each addon's Spanish
   (`addons/*/locale/`), with every message and no translations. Use the
   code of the language, or of the language and region: `fr`, `de`,
   `pt_BR`.

2. Translate each `msgstr`. Keep every `%d`, `%s` and `%+d`, in any
   order the language needs. Leave nothing empty.

3. Run the tests.

   ```sh
   make test PROJECT=blueprints/<name>
   ```

   They play the game in every language it has and say:

   - which words are still in English;
   - which translations lost a placeholder, or translate text the game no
     longer says;
   - which buttons and labels no longer fit: cut off, off the screen or out
     of their panel;
   - which letters the typeface cannot draw.

4. Look at it. `make run PROJECT=blueprints/<name>`, then Settings and Language. On a test device:

   ```sh
   SMOKE_LOCALE=fr-FR ANDROID_SERIAL=emulator-NNNN sh infra/testing/android_emulator_smoke.sh blueprints/<name>
   ```

   The iOS script takes `SMOKE_LOCALE` too. The tests cannot judge whether a
   translation reads well, or see text that is drawn by hand.

## When a test fails

- **Words left in English.** The message is missing from the file, or the
  code builds the text without `tr()`. A name that is the same in every
  language goes in `NAMES` in `tests/test_translation.gd`.
- **Text does not fit.** Shorten the translation, or let the control wrap:
  set `autowrap_mode` on it, not `clip_text`. The tests already hold the
  game to a made-up language two fifths longer than English, so most
  languages fit as it stands.
- **Letters the typeface lacks.** The typeface has Western European letters
  and Hebrew. For Polish, Czech, Turkish, Greek, Russian, Japanese and the
  rest, put a font that has them in a `fonts/` directory at the top of the
  project; it is used for whatever the typeface lacks. A second font makes
  every line of text a little taller, so run the tests again and expect to
  adjust a layout or two.

## Text added later

- Text that is a control's whole text needs only the message in each file.
- Text built in code (`"%s: %d" % ...`) is translated piece by piece with
  `tr()` and built again when the language changes
  (`NOTIFICATION_TRANSLATION_CHANGED`).
- The rules stay in English. They hand the scene the names a sentence is
  about, and the HUD words the sentence again.
- Symbols such as arrows are drawn, not written: the typeface has none.

## What nobody has checked

Languages written right to left, languages with more than two plural forms,
and any language at all on a real phone.
