# Phone pass

Everything in [readiness](READINESS.md) so far was seen on a simulator, an
emulator or a desktop window. This is the procedure for the first look on
real phones. It needs a person: nothing here is run by automation, and no
script in this repository will pick a phone for itself.

The steps below have not themselves been tried on a phone. Correct this
page when they are.

## Put a game on a phone

Android, with the phone connected and USB debugging allowed. Name the phone
by its serial from `adb devices`; it is never chosen for you:

```sh
make phone SERIAL=PHONE_SERIAL                      # every game
make phone SERIAL=PHONE_SERIAL GAMES="dungeon-run"  # or only some
```

Each game is exported as a debug build and installed, about half a minute
a game. The builds are signed with the Android debug key and hold arm64 and
x86_64 code. Their packages are the placeholders in `export_presets.cfg`,
such as `com.example.dungeonrun`. Installing again keeps saved games. Take
them off, saved games and all, with:

```sh
make phone-remove SERIAL=PHONE_SERIAL
```

This was tried on the test emulator, where it installed all five; it has
not been tried on a phone, and the removal has not been tried at all.

iPhone: set your development team in place of `REPLACE_TEAM_ID` in the
blueprint's `export_presets.cfg`, export the Xcode project, then build and
run it on the phone from Xcode:

```sh
godot --headless --path blueprints/dungeon-run \
  --export-debug "iOS" /tmp/dungeon-run-ios/app.xcodeproj
open /tmp/dungeon-run-ios/app.xcodeproj
```

On a phone the game uses the Mobile renderer, which the simulator runs never
did, so this is the first time shadows, haze and the real frame rate are
seen on iOS.

## Turn on the frame meter

In a debug build, Settings has Show frame time. It puts one line at the top
of the screen: frames a second, the average frame, the worst frame of the
last second and the slowest frame since it was turned on, in milliseconds.
A steady 60 frames a second is 16.7 ms.

The device log also carries one line beginning `graphics:` ten seconds after
start, naming the quality tier that was chosen for the phone.

## Open straight into a state

A debug build can be told what to show when it starts, which saves playing
to a boss fight to look at one. On an Android phone the options go in a
file in the game's own storage, and stay until it is taken away:

```sh
adb -s PHONE_SERIAL shell run-as com.example.dungeonrun \
  sh -c 'mkdir -p files && echo "--no-save --show=debug_fight:40" > files/launch_options.txt'
# start the game from its icon; when done:
adb -s PHONE_SERIAL shell run-as com.example.dungeonrun rm files/launch_options.txt
```

`--no-save` keeps the saved game on the phone out of it. The states are the
methods named `debug_` in each blueprint's `game/main.gd`, and
`--text-size=largest` and `--language=es` go in the same file. From Xcode,
the same options are arguments passed on launch in the scheme, after a
bare `--`. [The app contract](../contracts/behavior/app.md) has the rest.

## What to look at

Before picking up a phone, the sounds and the music can be heard at a desk:
`make listen` writes all seven sounds and all five tunes as WAV files into
`listen/`. The island builder plays `music_bright`, the crisis map
`music_tense`, the board game `music_playful`, the aquarium `music_calm`
and the dungeon run `music_dark`. Each tune is 8 to 14 seconds and is
played round and round, so listen to one a few times over.

For every game, held sideways both ways round:

- Nothing sits under the notch, the camera cutout or the rounded corners,
  and nothing is cut off at the edges.
- Every button can be pressed with a thumb without hitting its neighbour.
- One finger drags the view, two fingers pinch to zoom and twist to turn,
  and a touch on a panel never moves the view.
- Sounds play, the phone vibrates on the actions that should, and both stop
  when turned off in Settings.
- Leaving the app and coming back keeps the game where it was. Closing it
  and opening it again offers Continue.
- The text can be read at arm's length.
- Settings, Text size: at Large and Largest everything still fits, the
  settings can be scrolled, and the size is kept after the app is closed.
- Music plays, follows its own volume, and steps back while the game is
  paused. Say whether each tune is bearable; they are placeholders.
- With the phone set to Spanish the game is in Spanish, and Settings,
  Language puts it back.
- The icon on the home screen, and on Android with themed icons turned on.

Then, game by game, the questions only a person can answer:

| Game | Play until | Decide |
| --- | --- | --- |
| placement-builder | An island is finished | Whether tapping a cell to preview and Build to confirm feels right, and whether an island is the right length |
| crisis-map | A season by air and one by road, each won or lost | Whether the hexes are easy to hit, whether the fires are too fast or too slow at 1×, and whether by road is the better game or only the harder one |
| board-heroes | A game against three computer players ends | Whether the board reads at this size, and whether the computer players take too long over their turns |
| aquarium | Ten minutes, then an hour away, then back | Whether feeding every few minutes is a pleasure or a chore, and whether what an hour away pays is too little or too much |
| lane-runner | Ten runs | Whether a swipe is read as the one meant, whether a lane change, a jump and a slide come soon enough after the thumb moves, how far in the track first feels fast, and whether hurdles and beams can be told apart in time |
| block-topple | Every level, or until one cannot be cleared | Whether pulling back and letting go throws where the dots said, whether the dots are enough to aim by, whether blocks tumble smoothly or stutter, which levels are out of order for difficulty, and whether three stars is ever a matter of luck |
| crate-push | Every level | Whether swipes or the arrows are the better way to step, whether a step comes soon enough after the thumb, whether ice and holes explain themselves, and which levels are out of order for difficulty |
| tower-defence | Every level, held or lost | Whether a tap picks the square meant, whether the tower buttons and the map get in each other's way, whether waves are too easy or too hard for someone thinking about where towers go, and whether Fast is fast enough |
| arena-survivor | Five runs | Whether the stick under the thumb feels right and the player goes where it points, whether the screen stays smooth with eighty enemies on it, whether three minutes is the right length, and whether what is picked at each level changes how a run goes |
| deck-delve | Three runs | Whether the cards can be read and pressed in the hand, whether a turn has a real choice in it, whether the cards offered change how a run goes, and whether a run is the right length |
| circuit-racer | Every track, twice | Whether holding a side steers finely enough or only lurches, whether braking with both thumbs is found and used, whether the rivals are too slow or too quick, and whether the camera makes anyone queasy |
| merge-board | Twenty minutes, then an hour away, then back | Whether dragging picks up the thing meant and drops it where meant, whether numbers on discs are enough to tell things apart, whether running out of energy feels like a rest or a wall, and whether coming back to more energy is noticed |
| branching-tale | Three endings | Whether the words can be read comfortably beside the scene, whether a long passage is found to scroll, whether the choices feel like choices, and whether there is any wish to go back for another ending |
| beat-lanes | Every song, twice | Whether a tap is counted when it felt on time, what the sheet says the taps ran early or late by on this phone and whether moving Tap timing by that much mends it, whether a held note is kept with a thumb that shifts, whether two thumbs reach four lanes, and, once music is switched on, whether the notes sit on the beat as heard |
| relic-crawl | The dungeon cleared once | Whether the stick and the pads sit under two thumbs at once, whether a blow coming can be seen and stepped away from, whether enemies and drops can be told apart at this size, whether gear is worth opening the bag for, and whether the last floor is a wall |
| realm-walk | The first four quests | Whether walking and looking with two thumbs is comfortable, whether the camera coming round by itself helps or fights, whether the beam and the distance are enough to find the way, whether the ground streams in without a hitch, and whether there is any wish to wander off the quest |
| dungeon-run | A key is pushed as high as it will go | Whether casts can be seen and stopped in time, whether pulling two packs is tempting, and where it gets too hard |

## Write down

For each phone: its model and system version, the tier from the `graphics:`
line, and for each game the usual frames a second and the slowest frame
while playing. Put them in [readiness](READINESS.md) under a heading for the
phone pass, with anything above that was wrong, and tick the roadmap's
physical device slice when one iPhone and one Android phone are done.
