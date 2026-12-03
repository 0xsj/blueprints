# App

Status: implemented in `foundation/addons/app`. Launch options and the frame
meter are checked by headless tests under Godot 4.7.2 on 2026-11-25.
`GameApp` is exercised by every blueprint: settings, starting a game, saving
and continuing were captured on macOS, and the frame meter was seen in a
window.

The app addon is the wiring every game repeats around its own rules. It
depends on the kernel, save, ui, shell, feel and look addons, and exists so
that a game's scene script holds only what is particular to that game.

## LaunchOptions

Read from the arguments given after a bare `--` when the game is started.

- `--no-save` turns saving off: nothing is loaded and nothing is written,
  settings included.
- `--seed=N` fixes the seed, for a whole number of up to nine digits. A seed
  that is negative, fractional, too long or not a number is ignored. When
  several are given, the last one counts.
- `--frame-time` starts a debug build with the frame meter showing.
- `--language=CODE` shows the game in that language for the whole run,
  whatever the device or the settings say, as far as the game is
  translated; a language the game does not have gives English. It is for
  tests and captures.
- `--text-size=standard`, `large` or `largest` draws the interface at that
  size for the whole run, whatever the settings say. Any other word is
  ignored.
- `--show=debug_fight` or `--show=debug_fight:40` opens a debug build
  straight into a state the game's scene can show, by calling that method
  of the scene, with the whole number when one follows the colon. Only a
  method whose name starts with `debug_` can be asked for, and a number
  that is negative, fractional or longer than nine digits makes the whole
  option ignored. Each blueprint's `game/main.gd` has such methods (a game
  in the middle, its picker, its results), which its captures also use.
- Arguments it does not know are ignored, so a game or a test tool can have
  options of its own.
- A debug build also reads options from `user://launch_options.txt`, one to
  a line or with spaces between, after those of the command line. A phone
  has no command line, and an exported Android game takes nothing from the
  intent that starts it, so this is how a game on a device is given
  options: the file is put in the app's storage (`adb shell run-as PACKAGE`
  for a debug build) and taken away afterwards. A file longer than 2,000
  bytes is not read. A release build never looks for the file.
- `seed_for(requested, fallback)` returns the requested seed when it is zero
  or more, otherwise the fixed seed, otherwise the fallback.
- `clock_seed()` is a seed from the clock, 0 to 999999.

## GameApp

A node added to the game's scene. `start(shell, feel, lighting, save_version,
title)` does the following once; later calls do nothing:

- reads the launch options, from `launch_arguments` when a test has set it
  to a list of arguments and otherwise from the command line;
- when `--show` was given on the command line or in the file, and the build
  is a debug one, calls that method of its parent, the game's scene, five
  frames later, once the scene has set itself up. `show_requested(scene)`
  is the call itself and says whether it was made: not in a release build,
  not when nothing was asked for, and not when the scene has no such
  method, which prints one line saying so. A test that sets
  `launch_arguments` calls it itself;
- creates the save store at the game's save version;
- defines the standard settings: sound volume, vibration, Reduce motion,
  Graphics and Text size, with a music volume after the sound volume when
  `music` was set to one of MusicKit's moods, after any the game defined first with `define_setting`, and
  Show tips when the game has defined any tips. A debug
  build also gets Show frame time, which is off unless `--frame-time` was
  given; a release build does not have it;
- gives the shell its title (the project's name when none is passed) and the
  settings, and loads saved settings unless saving is off;
- applies every setting, and from then on each change: sound and vibration
  through the feel node, Graphics through the quality tiers and the lighting
  rig;
- asks the feel node for the game's music when `music` was set, which
  then plays on the menu, in play and, more quietly, while paused: it
  steps back when the shell pauses and comes forward when play resumes or
  the player leaves for the menu;
- emits `setting_changed` for every setting at start and on each change, so
  the game can do what only it knows how to do;
- in debug builds, prints one line about the device's graphics after ten
  seconds.

Saving the game's own data:

- `write_game(slot, data)` saves a dictionary. With saving off it succeeds
  and writes nothing.
- `read_game(slot)` returns the saved dictionary, migrated to the current
  version. It fails with `save_missing` when there is nothing saved or saving
  is off, and with the save store's own failure when the save cannot be read.
- `erase_game(slot)` removes the save, and succeeds without doing anything
  when saving is off.
- `stop_saving()` turns saving off for the rest of the session.

`new_seed(requested)` returns the seed for a new game, from the request, the
launch options or the clock, in that order.

## Tips

What a new player is told once.

- `Tips.define(id, text)` adds a tip after those already defined. An empty
  id or text, an id already used, or a sixty-fifth tip is refused.
- `pending()` lists the tips not yet done, in the order they were defined.
  `complete(id)` marks one done and says whether that changed anything;
  `reset()` makes them all pending again.
- `to_array()` gives the ids that are done, for saving, and `restore` takes
  them back. Ids it does not know are ignored, so a game can add and remove
  tips between versions.

`GameApp` owns a `Tips` as `tips`; a game defines its tips before `start`.

- `attach_coach(coach, target_of)` has them shown by a `UiCoach` from the ui
  addon. Every frame, the first pending tip for which `target_of(id)`
  returns a point on the screen is pointed out there; any other return
  means that tip does not apply now. So tips are told in order, each only
  when what it is about is on the screen.
- A tip is done when the game calls `complete_tip(id)`, which it does when
  the player has done what the tip was about, whether or not it was showing,
  or when the player presses OK on it. Done tips are saved at once, unless
  saving is off, and stay done the next time the game starts.
- No tip shows over the menu, the pause screen or the results, or while
  Show tips is off. Turning Show tips back on makes every tip pending again.
- With Reduce motion on, the coach's ring does not pulse.

## Reporting what happens

- `track(event, details)` emits `tracked` with a name and a few plain
  values, and does nothing else. The game goes on the same whether or not
  anything is listening. An empty name is ignored.
- `GameApp` itself reports `app_started` at the end of `start` and
  `tip_done`, with the tip's id, when a tip is completed. A game reports
  `game_started` when the player begins one and `game_finished` when it
  ends.

## Offers

What a game would give a player for watching an advert or for paying.
`GameApp` owns an `Offers` as `offers`; a game defines its offers before
`start`. The game says what is offered and gives it; whether anything can be
taken is up to an `OfferProvider`, which an optional module supplies.

- `define(id, title, kind)` adds an offer. The kinds are `REWARD`, given for
  an advert watched; `REPEAT`, paid for and able to be paid for again; and
  `ONCE`, paid for once and kept. An empty id or title, an id already used,
  or a thirty-third offer is refused. A new offer is a change.
- With no provider nothing is available, every label is empty, nothing is
  owned, and `take` and `restore` return false and call nothing. A game is
  whole without one.
- `available(id)` is whether the offer can be taken now: there is a
  provider that says so, no other offer is being taken, and it is not
  something bought once and already owned. `label(id)` is what its button
  should say, in the provider's words.
- `take(id, done)` starts it and returns true, or returns false when it is
  not available. `done` is then called once with whether the player is owed
  what was offered; the game gives it then and only then. A provider that
  answers twice is heard once.
- `owned(id)` is whether something bought once is the player's. The game
  asks whenever `changed` is emitted and makes itself agree, so that
  something bought now, kept from before or found again all arrive the same
  way.
- `restorable()` is whether there is a provider and something bought once.
- `restore(done)` asks the provider to find what was bought before, and
  returns true. `done` is then called once with how many things were found
  that the player did not have here. It returns false and calls nothing
  with no provider, while an offer is being taken, or while an earlier
  search is still going. A provider that answers twice is heard once.
- While `restorable()` is true, `GameApp` shows a Restore purchases button
  below the settings. Pressing it, or calling `restore_purchases()`, starts
  the search: the button cannot be pressed and says it is looking, then
  says Purchases restored or Nothing new to restore for three seconds. The
  end of a search is reported as `purchases_restored` with how many were
  found. A game with no store, or with nothing bought once, has no such
  button.
- `changed` is emitted whenever what can be taken or what is owned may have
  changed. `taken(id, kind)` is emitted when the player is owed an offer,
  and `GameApp` reports it as `offer_taken` with the offer's id and kind.

## Bests

`GameApp.bests` remembers the best result a player has had at each thing a
game keeps score of. It knows nothing of other players.

- `define(id, title, higher_is_better)` adds something to keep the best of;
  pass false for a time or a count of mistakes. An empty id or title, an id
  already used, or a thirty-third is refused. Define before `start`, which
  loads what was saved; `load_bests()` does the same later.
- `GameApp.record(id, value)` hands in a result and returns what came of
  it: `known`, false for something nobody defined and then nothing else;
  `value`, kept within plus and minus a thousand million; `new_best`, true
  for the first result and for one that beats the best; `first`; and
  `previous`, the best before this one. Equalling the best does not beat
  it.
- A new best is saved at once in a slot of its own, apart from the game's
  save, so starting a new game does not forget it. With saving off nothing
  is loaded or written.
- A best that is beaten is reported as `new_best` with what it was a best
  at and the result. A first result is not reported: it beat nothing.
  `bests.beaten(id, value)` is emitted for both, for something that would
  send results elsewhere.
- `Bests.line(result)` is a line for a results screen: "New best! It was
  N", or "Your best is N". It is empty for a first result and for
  something unknown.
- `best(id, otherwise)`, `has(id)`, `ids()` and `describe(id)` read what is
  held. `clear()` forgets every best and keeps what is defined.
- A saved best for something no longer defined, or one that is not a whole
  number, is left out when loading.

## Plugins

Something optional joins a game by being in its addons directory.

- At `start`, before settings are loaded, `GameApp` looks in every directory
  under `res://addons` for a file named `app_plugin.gd`. Each one that
  extends `AppPlugin` is made a child of the app and its `attach(app)` is
  called, in the order of the directories' names. A file of that name that
  is something else is ignored.
- A plugin may define settings of its own and listen to `tracked` and
  `setting_changed`. No line of the game's own code names it, so taking the
  addon's directory away takes the plugin out.
- `plugin_paths()` lists the plugin files found.

## FrameMeter

For reading performance off a real phone, where no profiler is to hand.

- `add(delta)` takes in one frame's length. After about a second of frames
  it publishes that stretch's frames a second, average frame and worst
  frame, in milliseconds, and starts the next stretch.
- `slowest_ms` is the slowest frame since the meter was made or reset.
- A frame of more than a second is taken as a stall, such as the app being
  in the background, and left out, as is anything that is not a positive,
  finite length.
- With Show frame time on, `GameApp` shows the meter's numbers on one line
  at the top of the screen, over the menu and the pause screen too:
  frames a second, average, worst of the last second, and slowest since it
  was turned on.

## Not provided

- The game's own flow: what a new game is, when to save, and what Continue
  means remain the game's decisions.
- Loading screens. Analytics, and anything that can make good on an offer,
  are optional modules.
- More than one save store or user profile.
