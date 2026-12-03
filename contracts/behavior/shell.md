# Shell

Status: implemented in `foundation/addons/shell`. The flow and settings are
checked by headless tests under Godot 4.7.2 on 2026-11-24. The screens were
exercised on macOS with synthesised touches. The system back action and backgrounding were observed on
an Android emulator.

The shell is the set of screens around a game: main menu, pause, settings and
results. It depends on the kernel, save and ui addons. It has three parts:
`ShellFlow` decides which screen is showing, `SettingsStore` holds player
settings, and `AppShell` draws the screens and reports what the player asked.

## ShellFlow

There are four screens: menu, playing, paused and results. Settings can be
open over the menu or the pause screen, and a yes-or-no dialog over the menu.

| Move | Allowed from |
| --- | --- |
| play | menu, results |
| pause | playing |
| resume | paused |
| finish | playing |
| to menu | paused, results |
| open settings | menu, paused |
| open dialog | menu |

- A move that is not allowed changes nothing and returns false.
- While settings or the dialog is open, every move except closing it is
  refused.
- Losing focus or going to the background pauses a game in play and does
  nothing otherwise.
- The back action is, in order: close the dialog, close settings, pause when
  playing, resume when paused, go to the menu from results, quit from the
  menu.

## SettingsStore

- A game defines switches, sliders and choices with a label and a default. A
  slider says how its value is shown, as `percent` of its range unless it
  says `milliseconds`, for a value in seconds, written with its sign
  (`SettingsStore.shown_value`). A
  slider has limits; a default outside them is clamped, and limits in the
  wrong order are swapped. A choice has a list of text options; duplicates are
  dropped, an empty list defines nothing, and a default that is not listed
  becomes the first option.
- `define(description)` defines a setting from a dictionary, which is how
  other addons hand a game the settings they understand. It returns false for
  a description it cannot use.
- `set_value` refuses unknown keys and values of the wrong kind, changing
  nothing. Slider values are clamped, and a choice accepts only its listed
  options. `changed` is emitted only when a stored
  value actually changes.
- Settings are saved through a `SaveStore`. Loading ignores keys the game no
  longer defines and values it cannot use. A missing file is not a failure; an
  unreadable one is reported and leaves the defaults in place.

A game should define only settings it acts on.

## AppShell

- It starts on the menu, with the game drawn behind it. On a tall screen the
  title sits at the top and the buttons at the bottom; on a wide one both
  sit in a column on the left. Either way the game shows through. Settings
  take two columns on a wide screen, and scroll when there are still more
  than fit its height.
- On a screen more than 60 units shorter than the game was designed for,
  as the larger text sizes make it, the settings go without their heading
  and the list has that room. A choice that is pressed is scrolled back
  into view once the list has been laid out again, since pressing it may
  have changed the room there is.
- The menu offers New game and Settings, and Continue when the game says a
  game can be continued. With Continue available and a confirmation text set,
  New game first asks, and does nothing if the answer is no.
- During play it shows only a pause button at the top right. A game sets
  `pause_button_shown` to false while a screen of its own covers that
  corner, and true again after; `pause()` does what the button does, for
  the game's own button, and does nothing outside play.
- `show_results(title, body)` ends play and shows the results with Play again
  and Main menu.
- `results_text()` is what the results screen says under its title.
- It reports requests through signals: new game, continue, play again, paused,
  resumed and menu entered. It never starts, saves or ends a game itself.
- Outside play it dims the game and takes all touches, so nothing behind a
  screen can be pressed. It stops taking touches the moment play starts,
  without waiting for the fade to finish.
- With `pause_tree` on, the scene tree is paused whenever the game is not in
  play. The shell itself keeps running.
- The settings screen shows a switch, a slider or, for a choice, one button
  that steps through the options. Over a slider is its label and its
  value, as in "Music: 60%", which follows the slider as it moves. An option is shown by the label the
  setting gives it, or capitalised when it gives none
  (`SettingsStore.option_label`); `define_choice` and a described choice
  both take `labels`.
- Every word on the shell's screens is translated when a translation of it
  is loaded. A change of language changes what is shown without moving or
  remaking any control.
- A changed setting is saved at once when a store was given.
- `set_settings_action(id, label, enabled)` puts a button below the
  settings for something that is done rather than chosen. Calling it again
  with the same id changes what it says or whether it can be pressed, and
  an empty label takes it away. Pressing it emits
  `settings_action_pressed(id)`; the shell does nothing else with it.
  `settings_action(id)` is what the button says, or nothing. On a wide
  screen these buttons share a row with Done, so they take no height from
  the settings; on a tall one they are stacked above it.
- Transitions fade briefly. They are instant when the game defines a
  `reduced_motion` switch and it is on.
- It turns off the engine's quit-on-back so the back action follows the flow.
- Android delivers one press of the back button as two events. A second back
  action within 300 ms of the first is ignored.

## Languages

`Languages` finds the translations a game ships and lets the player choose.

- A game is offered in a language when `res://locale` has a file named for
  its code: `es.po`, `fr.po`. English is the language the text is written
  in and needs no file. `find()` lists the codes, sorted; a directory that
  is not there has none.
- `load_all(codes)` loads the game's file for each of those languages and
  then each addon's own, from `addons/<name>/locale`. An addon's
  translation of a language the game does not offer is never loaded, so a
  game is never half translated. When any file was loaded, every control
  already in the tree is told to word itself again: the engine tells them
  only when the language changes, and a device that starts in the very
  language chosen never changes it.
- `setting(codes)` is a choice ready to define: Automatic, English, then
  each language named in its own words. It is empty when there are no
  codes, so a game in one language shows no such setting.
- `resolve(choice, codes, device)` is the language shown: the one chosen
  when the game has it; with Automatic, the device's language when the game
  has it, whatever its region; otherwise English. `apply` shows it.
- `GameApp` does all of this at start for any game that has the files. A
  game adds a language by adding a file.

## Being heard

The shell makes no sound. Every button it has, every switch in its settings
and every slider when it is let go emits `control_used`, for whoever owns
the sounds. The app addon answers each with the kit's tap and a light
vibration, so a game's menus click without the game doing anything.

## Not provided

- A loading screen, a splash sequence, credits and a quit button.
- Level select, several save slots and player profiles.
- Controller and keyboard navigation between buttons.
- Translations of a game's own text: its HUD, its title, its results. The
  shell's own words come with a Spanish file as an example and no other
  language.
- Languages written right to left, and fonts for scripts the bundled font
  lacks.
- Custom layouts: the pause button's corner and the panel sizes are fixed.
