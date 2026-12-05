# Readiness

Last updated 2026-12-01.

**Ready** means a generated copy builds and runs on iOS and Android outside
this checkout. Seventeen blueprints meet that on a simulator and an emulator, in
the landscape layout they now have; none has been run on a phone.
[The phone pass](PHONE_PASS.md) says how to do that.

## Evidence so far

All under the pinned Godot 4.7.2 on macOS, 2026-11-24, unless stated.

Headless:

- `make test`: 42 tests pass in the catalog and 69 in the placement builder,
  from fresh imports, loaded through linked addons.
- `make lint`: gdtoolkit 4.5.0 formats and lints every script without problems.
- A greedy automatic player finishes a run on seeds 1 to 8, and the same seed
  gives the same run twice.

In a window, by screenshot capture with synthesised touches:

- The placement builder renders its island, buildings and HUD.
- Tapping a hand button selects it, tapping the island shows the preview,
  tapping Build places the building and updates the score and hand.
- Taps on HUD panels did not reach the island.
- The catalog's camera screen reported the ground point under a tap.

Exports of the placement builder:

- Android: a debug APK exported with the prebuilt template (arm64-v8a and
  x86_64). It contains the compiled scripts of the linked `kernel` and
  `camera` addons and `data/placement.json`, and no test files. It has not
  been installed or run.
- iOS: the Xcode project exported, including a simulator slice. See below for
  whether it has been built and run.

On an Android emulator (AVD `Automation_Blueprints`, Android 16, arm64), run
directly with the owner's approval because the shared session lock was held by
a stalled build in another checkout:

- The placement builder's debug APK installed, launched and was still running
  after 25 seconds. The island and HUD rendered, and the score bar sat below
  the camera cutout.
- Godot reported Vulkan 1.3 with the Forward Mobile renderer on the
  emulator's software device (SwiftShader), so this says nothing about speed.
- Tree and building shadows visible on macOS did not appear in the emulator
  screenshot. Not yet investigated.
- With taps sent through the emulator, choosing Cottage, tapping the island
  and tapping Build placed a cottage and scored 2. After the app was force
  stopped and started again, it showed the same island, the cottage, score 2
  and three cottages left in hand.
- The screen stayed blank for 25 to 45 seconds after each launch before the
  first frame. Not yet investigated; a phone may differ.
- With the shell: the menu offered Continue for the saved run, Continue
  showed the game with the pause button beside the score bar, the system back
  button paused and a second press resumed, and after sending the app to the
  background and returning it was paused.
- With feedback added: the build launched, a second cottage was placed
  through emulator taps for a score of 4, the engine log showed no errors and
  the installed package holds the vibrate permission. The emulator cannot
  show whether sounds or vibrations are right.

Saving, on macOS by capture: a run with one cottage was continued by the next
start; with the save file replaced by garbage, a new island started, the
player was told, and the damaged file was kept as `run.corrupt.json`.

Graphics on the Android emulator, from the debug build's own report:

- The emulator's Vulkan device draws on the processor (SwiftShader). It was
  detected, put on the low tier, and ran at 24 frames a second against a cap
  of 30, with the first frame within 20 seconds of launch.
- As an experiment, the same build with the OpenGL Compatibility renderer,
  which the emulator runs on the Mac's graphics chip, reached the 30 cap with
  the first frame within 10 seconds. The project still uses the Mobile
  renderer; this only shows the slowness comes from the emulator's software
  Vulkan, not from the game.
- The emulator reports four processor cores, so it lands on the low tier
  under either renderer.
- With Graphics set to High through the settings screen, the picture was
  drawn at full resolution but still showed no shadows, which do appear on
  macOS with the same renderer. Whether that is the emulator's software
  Vulkan or Android in general needs a real phone to answer.

The visual pass, on macOS and the Android emulator:

- Captures on macOS show the sculpted island, water with foam at the shore,
  models for every building, varied trees, smoke rising from a cottage, and
  model pictures in the hand bar.
- On the emulator with hardware Vulkan the same build showed its first frame
  within 10 seconds and held the low tier's 30 frame cap. Models, water, foam,
  smoke and the hand-bar pictures all drew correctly.
- Not measured: frame rate on Medium or High with the new art, and anything on
  a real phone.

The crisis map:

- On macOS, with synthesised touches: New game, selecting a region and
  cutting a firebreak worked, with the budget falling from 20 to 12, the ring
  drawn on the tile and the region marked as selected. Captures of an
  unattended season show flames, smoke, burned regions and the event feed.
- On the Android emulator with hardware Vulkan: the first frame came within 5
  seconds and it held the low tier's 30 frame cap. After New game, a season
  left alone for about 14 seconds had fires across the board, drawn correctly.
- Not yet tried by a person: whether two ticks a second leaves enough time to
  react on a phone. The pause and speed buttons exist for that.

Why the emulator was slow, and the fix:

- The Android emulator on macOS draws Vulkan on the processor unless told
  otherwise. Started with `ANDROID_EMU_VK_ICD=moltenvk`, the same emulator
  reported the Mac's graphics chip, showed the first frame within 5 seconds,
  held the low tier's 30 frame cap, and held 60 with Graphics set to High at
  full resolution. `infra/testing/start_android_emulator.sh` starts it this
  way.
- Shadows were still absent on High with hardware Vulkan. They appear on
  macOS with the same renderer, so this is specific to Android or to the
  emulator; a real phone is needed to tell which.

Generated copy:

- `make acceptance` generated the placement builder into a temporary directory
  outside the checkout. The copy had no symbolic links and no mention of the
  checkout, passed its 69 tests and lint, and exported a debug Android APK
  containing the addons and no test code.
- A separately generated copy rendered and auto-played in a window.
- The generator's 26 unit tests pass under Node 24.19 with TypeScript 7.0.

Runner behavior, under Godot 4.5.1 with `ALLOW_ENGINE_MISMATCH=1`:

- A deliberately failing test, a test with no checks, and a test with a
  runtime error each made `make test` exit nonzero.
- `make engine-check` refused 4.5.1 without the override.
- `make check` reported a removed addon link, and `make link` restored it.

On an iOS simulator (2026-11-24, through the shared session runner, on a
disposable iPhone 16 with iOS 18.5 that the runner deleted afterwards):

- Both blueprints, from the checkout and as generated copies outside it,
  exported, built with Xcode 26.2, installed, launched and drew their menu
  over the game's scene.
- Godot's official 4.7.2 export template ships its simulator library for
  Intel only, so the simulator app is built for x86_64 and runs under
  Rosetta. That needs a runtime that still runs Intel apps: iOS 18 does; the
  default iPhone 17 Pro on iOS 26.2 was refused as incompatible. Pass
  `--device-type` and `--runtime` to the runner as
  `infra/testing/ios_simulator_smoke.sh` describes.
- Under Rosetta the first frame took between 25 and 75 seconds, and the
  engine fell back to OpenGL ES 3. So this run shows that the games build,
  install and start on iOS. It says nothing about the Mobile renderer, speed
  or shadows on a real iPhone.

Generated copies of both blueprints also ran on the Android emulator through
the session runner, with the first frame within 5 seconds; the runner removed
the acceptance package afterwards.

The board game (2026-11-25):

- On macOS, with synthesised touches: New game, picking a hero, Start, Roll
  and Buy worked; computer players took their turns with dice and pieces
  moving; a game played to its end showed the results; and after a restart
  the menu offered Continue with the saved board. A test checks that each
  face of the die model comes up when the rules roll it.
- A generated copy built, installed and drew its menu over the board on a
  disposable iPhone 16 simulator (iOS 18.5, under Rosetta as above) and on
  the Android emulator, both through the session runner, which removed the
  simulator and the acceptance package afterwards.
- Not yet tried by a person: whether the board reads well at phone size (24
  spaces round a board the height of a phone held sideways are small) and
  whether the computer
  players' pace feels right. Nobody has played a game through by hand.

The aquarium (2026-11-25):

- On macOS, with synthesised touches: New game, adding three creatures from
  the list, feeding and cleaning a neglected tank, opening a tank's
  residents, and tapping an empty spot all worked, and the first goals were
  met and paid. Creatures swam, hungry tanks and sick creatures were marked,
  and dirty water turned green.
- A saved aquarium was continued after its save was set two hours back: the
  panel said 2 h 5 min away, that the first hour counted, and what visitors
  paid, and the save then carried the caught-up aquarium.
- Showing the scene found a fault in the suggested keeper: on one seed it
  kept its coins and never bought a fourth tank. It is fixed and tested on
  four seeds.
- A generated copy built, installed and drew its menu over a stocked
  aquarium on a disposable iPhone 16 simulator (iOS 18.5, under Rosetta as
  above) and on the Android emulator, where the first frame came within 5
  seconds. Both went through the session runner, which removed the simulator
  and the acceptance package afterwards. Nothing was tapped on either.
- The pace seen here was harsh: creatures were hungry about a minute after
  a feed, and an hour away with three guppies paid 12 coins and left them
  all sick. It was reset by simulation the same day; see the contract. A
  fed creature now starts to mind after about four minutes, looking in
  every two to five minutes loses little or nothing, and an hour away pays
  a quarter of an hour's play and leaves creatures hungry, not sick.
  Nobody has played it by hand, before or since.

Landscape (2026-11-25):

- Every blueprint is now laid out for a phone held sideways: 1280 by 720
  units, either way up. The shell's menu sits in a column on the left of a
  wide screen and its settings take two columns. Each game's HUD keeps to
  the left edge and a bar along the bottom, with the camera set to match.
- On macOS, by screenshot: each game's menu and play screen, the board
  game's hero picker, the crisis map's upgrades and region bar, the
  aquarium's shop and tank bar, and the placement preview fit the wide
  screen.
- Generated copies of all five built, installed and drew their menus in
  landscape on the Android emulator (2400 by 1080), with the first frame
  within 5 seconds, through the session runner, which removed the
  acceptance package each time.
- Generated copies of all five also built, installed and drew their menus
  in landscape on disposable iPhone 16 simulators (iOS 18.5, under Rosetta
  as above), through the session runner. The menu kept clear of the
  simulated phone's cutout, which was on the menu's side.
- On macOS, by screenshot: the placement builder's pack choice, and the
  results screens of the board game and the dungeon run, fit the wide
  screen. A dungeon run that was saved in the middle of a fight was
  continued from the menu with the fight as it was left.
- Not checked: any screen with the cutout on the other side. (Play beyond
  the menu was seen on both on 2026-12-01; see "Past the menu".)

Frame meter (2026-11-25):

- Debug builds have a Show frame time setting that puts frames a second,
  the average frame, the worst frame of the last second and the slowest
  frame so far on one line at the top of the screen. Its sums are checked by
  headless tests and it was seen in a window. It has not been read on a
  phone, which is what it is for.

The dungeon run (2026-11-25):

- On macOS, with synthesised touches: New game, choosing a hero in and out
  of the party, Upgrades, Start, pulling a pack by tapping it and using an
  ability all worked. Captures of runs the suggested leader played showed
  packs coming to the party, casts and their bars, an interrupt, a boss
  fight in the second section, and the clock and forces counting.
- A generated copy built, installed and drew its menu over the first room
  on a disposable iPhone 16 simulator (iOS 18.5, under Rosetta as above)
  and on the Android emulator, both through the session runner. Nothing was
  tapped on either.
- Not yet tried by a person: everything about how it plays. Whether half a
  second a tick is the right pace, whether casts can be read and stopped in
  time by a thumb, and whether the levels get hard at the right rate have
  only been tried by the automatic leader. A whole run, its results screen
  and continuing a saved run have not been driven by taps.

Tips for new players (2026-11-25):

- Every game points out what to do the first time: a callout with a ring
  round the thing it is about, done when the player does it or presses OK.
  The list of tips and where the callout sits are checked by headless
  tests.
- On macOS, by screenshot and synthesised touches: the first tip showed in
  each of the five games; in the dungeon run pressing OK, then pulling a
  pack, moved through three tips in turn, and a dismissed tip stayed
  dismissed after the game was closed and opened again.
- Since then each game's tests walk through its tips in order, and the
  dungeon run's turn Show tips off and on.
- Not checked: whether somebody who has never seen a game can learn it from
  them.

Scenes played in tests (2026-11-25):

- Every blueprint's test suite now starts its real scene from the menu and
  plays it through the signals its HUD, camera and shell send, with no
  window and no real time: a whole island in the placement builder, a whole
  season of the crisis map with crews sent by tapping, a whole board game
  against three computer players, ten minutes of keeping an aquarium and
  five minutes away from it, and a whole dungeon run from choosing a party
  to the results. Each also walks through its tips, and the dungeon run
  turns tips off and back on.
- Before this only the rules and the views had tests; the scene scripts and
  HUDs were checked by screenshot alone. Writing these found one error in
  the dungeon scene, a typed list built wrongly, which would have been
  logged every frame had the HUD ever been hidden during play. It is fixed.
- These say the games work, not that they are good: nothing here judges
  pace, balance or how a screen reads, and a signal sent by a test is not a
  thumb on glass.

Optional modules (2026-11-25):

- A generated game can now ask for extras with `init --with`. The first is
  analytics. Every game reports when it is started and finished through
  one call that costs nothing when nobody listens; the module, when
  present, notes those only once the player turns Share play data on.
- `make ci` generated the dungeon run with analytics outside the checkout
  (since the store module, it is the aquarium with both modules)
  and runs its tests there, the whole-run scene tests included, and exports
  it for Android. A copy generated without the option has no trace of the
  module.
- Adding a seventh setting showed that the settings panel had exactly
  filled a phone's height; it now scrolls when there are more than fit.
- Not done: no copy with the module has been run on a simulator, an
  emulator or a phone.

The dungeon run's fights (2026-11-25):

- Fights used to show nothing but figures swaying. Now everyone leans into
  a blow each tick, a figure that is hit flashes, the target's loss floats
  over its head, the dead leave dust, a shield is a dome, a heal is a ring
  of light, and the picture jolts when a cast lands. The scene test checks
  that blows and numbers happen and that reduced motion stops the movement
  but not the numbers.
- Seen in one still capture on macOS: a number over the target and the
  shield round the tank. Nobody has watched it move, so whether it reads as
  a fight or as noise is unjudged.

The crisis map's feel (2026-11-25):

- What the season reports is now shown on the map where it happens: fires
  starting, going out and burning out, towns lost, water drops, firebreaks
  and crews arriving. Seen in captures on macOS, and counted in the view's
  and the scene's tests, which also check that reduced motion shows none of
  it and that a continued season does not replay it.
- The bursts had to be made several times larger than the dungeon's to be
  seen at all from this far off. Whether they read on a phone's screen, and
  whether four-times speed makes them too much, is not known.

The aquarium in Spanish (2026-11-26):

- The aquarium is the fourth game translated, and the largest: 128
  messages. Its lists are built from pieces, each translated; its
  happenings are worded again by the HUD from what the rules hand over.
- Looking at it in Spanish on macOS found two faults with every test
  passing. The tank bar's six buttons were cut off ("Aliment", "Aña",
  "Reform", "Cerra"); they now wrap. And one line of the welcome-back sheet
  was still English, hidden because the label's other line had changed.
  The check now judges a label line by line, has tests of its own, and the
  three games translated earlier pass the stricter check.
- Seen in Spanish: the main screen with a hungry tank, the list of
  creatures, the upgrades and the welcome-back sheet. Not seen: residents,
  moving, the tanks list and the goals list.
- A copy generated with the store also shows a sack of coins and a gold
  sign. The walk in that copy caught them still in English: they were
  worded when the store arrived, before the language was known. They are
  now worded again when the language changes. They were not looked at.
- The dungeon run is the only game still English only.

Starting a language (2026-11-27):

- `make language CODE=fr` writes an empty French file beside the game's
  Spanish and each addon's. The tests now go by the files present, so the
  new language is tested at once, with no list to edit.
- Tried end to end in a crisis map generated outside the checkout: six
  files were started; the tests then failed, naming every word still in
  English; with stand-in translations filled in (the Spanish, relabelled)
  they passed, fit and letters included. No real third language has been
  written.
- A generated project now carries `TRANSLATING.md`: the steps, what each
  failing test means and what to do about it, fonts for other alphabets,
  and what nobody has checked. `make acceptance` starts a language in each
  copy and checks the files.

A pause button that no longer sits on the pickers (2026-11-30):

- At the largest text size the pause button covered part of a hero's
  description in the dungeon run's choice of party and in the board game's
  hero picker ("at the Town Gate" lost two words). Both pickers now carry a
  small pause button of their own in their heading row, and the shell puts
  its corner button away while one is open. A sheet can be given such a
  button (`add_corner_button`), and a shell told to hide its own
  (`pause_button_shown`, `pause()`).
- The board picker's list of heroes is allowed 15 units less so that Start
  still fits under the taller heading at the largest text.
- Seen in window captures on macOS at the standard and the largest size
  for both games; each game's scene test presses the new button. Not seen
  on a simulator, an emulator or a phone.

Past the menu on a simulator and an emulator (2026-12-01):

- Until now nothing beyond a menu had been seen on either, because nothing
  could be tapped on the simulator and taps by position on the emulator
  were fragile. A debug build now opens straight into a state when started
  with `--show=` and one of the `debug_` methods of its scene, the ones the
  desktop captures already used; a release build ignores it.
- An exported Android game takes nothing from the intent that starts it
  (tried: the extras are dropped), so a debug build also reads options from
  `user://launch_options.txt`, which `adb shell run-as` can write. Both
  smoke scripts take `SMOKE_SHOTS`, which starts the game again for each
  state asked for, with `--no-save`, and saves a picture of each; the
  Android one also takes `SMOKE_ARGS` now and removes the file when it ends.
- On the Android emulator (2400 by 1080, hardware Vulkan), every game in
  the middle of play: the island builder with a placement preview; the
  crisis map burning, and again as a dispatch season; the board game's hero
  picker at the largest text and a board in round 6; the aquarium with a
  full tank selected; the dungeon run's choice of party at the largest text
  and a fight with champions. The pickers' own pause buttons sat clear of
  the descriptions, and the champions carried their gold marks.
- On disposable iPhone 16 simulators (iOS 18.5, under Rosetta, OpenGL): the
  same states. Every panel kept clear of the cutout. The board game needed
  a minute, not half of one, before its picture: taken sooner, it showed
  the menu, so a minute is now the script's wait.
- The builds the emulator keeps (`com.example.*`) are now these ones.
- Seen in the pictures and not yet acted on: with a region or a tank
  selected, the bar along the bottom covers the near edge of the crisis
  map's board and the foot of the aquarium's plinths.
- Still not done: touching anything on a simulator, and all of it on a
  phone. [The phone pass](PHONE_PASS.md) says how to use the same option
  there.

The lane runner, a sixth blueprint (2026-12-01):

- An endless runner: three lanes, swipes to change lane, jump and slide,
  coins, a shield, a magnet, and a track laid from chunks written as rows
  of letters in `data/runner.json`. Its rules are stepped 60 times a
  second and are the same for the same seed and swipes. It was built in a
  day and is the youngest thing here by a long way.
- Headless: 322 tests in the project at first, among them the rules, the swipe
  reader, the scene played from the menu to its results by touches, the
  tips, and the walk in Spanish, in a longer made-up language and at the
  largest text.
- An automatic pilot plays it, for tests, captures and `make balance`. At
  full skill it was still running after 90 seconds on three seeds; fifty
  recorded runs at nine decisions in ten are in
  [docs/balance](balance/lane-runner.md).
- On macOS, by screenshot: a run in progress, a run just begun with its
  first tip, and the results.
- On the Android emulator: the checkout's game drew its menu within 5
  seconds and showed a run the pilot was playing and the results. A
  fresh run with its first tip was asked for too, but nobody steers a
  device run, so by the time its picture was taken it had ended. Tree and post shadows seen on macOS did not appear there, as
  with the other games. On the wide screen the road takes the middle third
  and the rest is grass; nothing was done about that. The build is kept
  there as `com.example.lanerunner`, beside the other five.
- A generated copy passed acceptance, and built, installed and drew its
  menu on the same emulator and on a disposable iPhone 16 simulator (iOS
  18.5, under Rosetta), both through the session runner, which removed the
  acceptance package and the simulator. On the simulator the three states
  were also started and stayed running, but their pictures were deleted
  with the copy before anyone looked at them.
- Later the same day coins were given something to buy: a bank kept
  between runs, and four upgrades (a longer shield, a longer magnet,
  richer coins, a head start) on a sheet that opens before every run,
  with Run to start. The prices were chosen by eye and have not been
  played. The runner's legs and arms now swing, tuck under a jump, and a
  slide lies it back. The camera narrows what it sees above and below on
  a wide screen, so the road no longer shrinks to the middle third. Seen
  on the Android emulator after these changes: a run in progress, with
  the road and runner as large as on a 16 to 9 screen, and the sheet with
  all four upgrades showing and nothing cut off. The tests grew to 332.
- Everything on the track is still made of plain shapes in code: no
  models.
- Not tried by a person at all: whether a swipe is read as the one meant,
  whether the pace is right, and whether hurdles and beams can be told
  apart in time. A real swipe has never been made on it: the tests send
  touch events, and the device runs were played by the pilot.

Block topple, a seventh blueprint and the first to use the engine's physics
(2026-12-01):

- A physics puzzle: blocks stacked on a table, balls thrown by pulling
  back and letting go, and twelve levels cleared by knocking every gold
  block off while the blue ones stay on. Fewer balls win more stars, and
  a level cleared opens the next. The blocks are rigid bodies moved by
  Jolt; the rules keep count and move nothing. Built in a day.
- The test runner could not wait: every test ran in one frame, so no test
  could let physics happen. A test may now `await`, and
  `SceneHarness.simulate(seconds)` lets the engine's physics run that long,
  in the same sixtieth-of-a-second steps as play but thirty times as many
  a second. `make balance` waits the same way. That change broke
  `make balance` for every game for a while, a `return` set one level too
  shallow; it was found when the new game's recording hung. No test
  covered that script, so `make ci` now plays two automatic games of
  every blueprint.
- Headless: 329 tests in the project. Besides the rules and the scene
  played by touches, real balls are thrown: every level is woken and left
  for two seconds and must not stir; a miss must come to rest; the ball
  must follow the dots; and each level's written solution must clear it
  within par. Each solution was also thrown eight times over and cleared
  its level every time.
- The physics does not repeat itself to the last digit from one go to the
  next, even in one process, so the solutions are throws with room to
  spare and not exact replays. They were found by `tools/solve.gd`, which
  tries a grid of aims for each ball and keeps the best, and then throws
  the answer five more times with the aim a little off. Five levels held
  five times of five; stone steps held two of five and the pyramid and
  dominoes three, so those want the surest hand.
- Thrown at random, a level is cleared one time in twenty-five
  ([docs/balance](balance/block-topple.md)).
- On macOS, by screenshot: levels with a throw being aimed, blocks in the
  air, the first tip, the list of levels and the sheet for a level cleared.
- On the Android emulator: the checkout's game drew its menu within 5
  seconds; the seventh level's solution was thrown there and cleared it,
  so Jolt runs in the Android build; the list of levels and the wide
  screen's framing were seen. The build is kept there as
  `com.example.blocktopple`, beside the other six.
- A generated copy passed acceptance, and built, installed and drew its
  menu on the same emulator, through the session runner, which removed
  the acceptance package. It did the same on a disposable iPhone 16
  simulator (iOS 18.5, under Rosetta), which the runner then deleted. A
  throw was started on both, but the pictures went with the copy before
  anyone looked at them, so only the menu is known to have drawn there.
- The blocks are plain boxes and the ball a plain sphere, which suits
  them better than plain shapes suited a runner. There is one kind of
  ball and nothing breaks.
- Not tried by a person at all: whether the pull feels right, whether the
  dots are enough to aim by, whether the levels are in order of
  difficulty, and whether any three stars come down to luck. A real drag
  has never been made on it.

Crate push, an eighth blueprint, and the first kit (2026-12-01):

- A grid puzzle: the player steps a square at a time and pushes crates
  onto red marks, across twelve small levels. Ice lets nothing stop on it
  and a hole swallows a crate and becomes floor. Undo goes back to the
  start; fewer moves win more stars. Built in a day.
- Nothing in it is left to chance, so a solver in the rules tries every
  board that can be reached and finds the fewest moves. A test runs it on
  every level on every check: each level's written solution must solve
  it, must be the shortest there is, and its par must be above that. The
  slowest level takes about half a second to search. The levels take 2 to
  25 moves, middle 16 ([docs/balance](balance/crate-push.md)).
- The first kit, `levels`: the stars kept for each level, the list of
  levels and the sheet at a level's end were block topple's, and were
  moved out when this game needed the same. Block topple now uses the
  kit, with its tests moved along; the generator copied the kit into
  both games' generated copies without a change.
- The swipe reader the lane runner had is now in the ui addon, since this
  game reads swipes too.
- The test runner stopped for good, never ending, when a test file did
  not compile: a fault from the change that let tests wait. It now fails
  that file and goes on.
- Headless: 336 tests in the project. Among them every level is played to
  its end through the scene, and the walk in Spanish, in a longer made-up
  language and at the largest text. Block topple has 340 with the kit's.
- On macOS, by screenshot: the first level with its tip, the last level
  part-way through, and the sheet for a level solved.
- On the Android emulator: the checkout's game drew its menu within 5
  seconds, and the last level part-way through, the first with its tip,
  the list of levels and a level solved were all seen on the wide screen
  with nothing cut off. The build is kept there as
  `com.example.cratepush`, beside the other seven; block topple's build
  there was replaced with the one that uses the kit.
- A generated copy passed acceptance, and built, installed and drew its
  menu on the same emulator and on a disposable iPhone 16 simulator (iOS
  18.5, under Rosetta), both through the session runner, which removed
  the acceptance package and the simulator. Only the menu was seen
  there.
- The squares, crates and player are plain shapes. There are no hints,
  and a crate pushed into a corner is for the player to notice.
- Not tried by a person at all: whether the levels are any good or in
  order of difficulty, and whether swipes or the arrow buttons are the
  better way to step. A real swipe has never been made on it.

Tower defence, a ninth blueprint (2026-12-01):

- Enemies walk one path across a map in waves; the player builds towers
  on the grass beside it, raises them and sells them. Three towers (quick
  single shots, slow shots that splash, and one that slows), each with
  two upgrades, four enemies and five levels of six to eight waves. The
  rules are stepped 30 times a second and nothing is left to chance.
  Built in a day, on the `levels` kit, which now has three games on it.
- A pilot plays it by a plain plan, for tests, captures and
  `make balance`. Two tests hold the numbers to account on every check:
  the pilot must hold every level, and building nothing must lose every
  one. The pilot kept 20, 18, 20 and 18 of 20 lives on the first four
  levels and 5 of 15 on the last
  ([docs/balance](balance/tower-defence.md)). The numbers were written
  once and nudged once; the first level was given 20 more gold after the
  pilot lost 5 lives on it.
- Headless: 335 tests in the project, among them the scene played by
  taps through building, raising and selling a tower, a level lost and
  every level held, and the walk in Spanish, in a longer made-up language
  and at the largest text. The tower buttons were a row at first and ran
  off the screen at the largest text; they are a column now.
- On macOS, by screenshot: two levels with the pilot playing and a
  tower's panel showing, and a square chosen with the towers on offer.
- On the Android emulator: the checkout's game drew its menu within 5
  seconds, and the fourth level with the pilot playing, a square chosen
  with the towers on offer, and a level held were seen on the wide
  screen with nothing cut off. The build is kept there as
  `com.example.towerdefence`, beside the other eight.
- A generated copy passed acceptance, and built, installed and drew its
  menu on the same emulator and on a disposable iPhone 16 simulator (iOS
  18.5, under Rosetta), both through the session runner, which removed
  the acceptance package and the simulator. Only the menu was seen
  there.
- Everything is plain shapes. Shots land at once and are drawn as a line;
  there are no projectiles. One path a map.
- Not tried by a person at all: whether the levels are too easy or too
  hard for someone who thinks about where towers go, and whether a tap
  picks the square meant. A real tap has never been made on it.

Arena survivor, a tenth blueprint (2026-12-01):

- An auto-shooter survivor: the player moves about a round arena with a
  stick that appears under the thumb, enemies come without end, and
  weapons fire by themselves. Enemies stopped leave gems, gems gain
  levels, and each level buys one of three things on offer: a weapon or
  a level of one (bolts, circling blades, a pulse; five levels each) or
  a passive (health, speed, reach, healing). Three minutes survived wins.
  The rules are stepped 30 times a second from a seed. Built in a day.
- A pilot plays it, for tests, captures and `make balance`: it backs
  away from what is near and picks up gems, no more. Over fifty recorded
  runs it lasted the time out in 78%, and the shortest fell at 62
  seconds ([docs/balance](balance/arena-survivor.md)). Standing still is
  overrun in about 25 seconds. Tests hold both on every check.
- The numbers were nudged twice: the opening was thinned so that standing
  still lasts 25 seconds, not 12, and enemies were made to toughen a
  little slower after that change cost the pilot half its runs.
- Headless: 326 tests in the project, among them the rules, the stick,
  the scene played by touches through a level gained, a run lost and a
  run won, and the walk in Spanish, in a longer made-up language and at
  the largest text.
- On macOS, by screenshot: a run a hundred seconds in with blades, bolts,
  gems and some forty enemies, and the sheet for a level gained.
- On the Android emulator: the checkout's game drew its menu within 5
  seconds; a run a hundred seconds in, the sheet for a level gained and
  a run just begun were seen on the wide screen with nothing cut off. In
  the run just begun, which nobody was playing, five enemies had been
  stopped nine seconds in, so the weapon fires by itself there. The
  build is kept there as `com.example.arenasurvivor`, beside the other
  nine.
- A generated copy passed acceptance, and built, installed and drew its
  menu on the same emulator and on a disposable iPhone 16 simulator (iOS
  18.5, under Rosetta), both through the session runner, which removed
  the acceptance package and the simulator. Only the menu was seen
  there.
- Enemies walk through one another and bunch into a clump when they
  chase; nothing keeps them apart. Everything is plain shapes. Nothing
  is kept between runs but the bests.
- Not tried by a person at all: whether the stick feels right, whether
  the screen stays smooth with eighty enemies, and whether the choices
  matter. A real thumb has never been on it.

Deck delve, an eleventh blueprint (2026-12-01):

- A deck-builder roguelike: a run of nine stages, six fights, a harder
  fight, two rests and a last fight. In a fight the player spends three
  energy a turn on cards from a hand of five, against one or two enemies
  that show what they will do next. Sixteen cards (damage, block, draw,
  energy, weakening and exposing), seven enemies. A fight won offers
  three cards; a rest gives health back or forgets a card. Built in a
  day.
- The run is saved on coming to each stage and can be continued, which
  the earlier run games here could not. A fight left in the middle is
  begun again with the hand and the enemies it began with, since the
  chances are saved too. That lets a player take a bad fight twice.
- A pilot plays it, for tests, captures and `make balance`. Over two
  hundred recorded runs it won 43%
  ([docs/balance](balance/deck-delve.md)). Nearly every run it lost, it
  lost at the last fight: the stages before it almost never stop a plain
  plan, so the difficulty is all in one place. A test holds its wins
  between one in five and nine in ten.
- Headless: 327 tests in the project, among them the rules of a fight
  and a run, saving and restoring, the scene played by its buttons, and
  the walk in Spanish, in a longer made-up language and at the largest
  text. The first layout, with the hand between two buttons, did not fit
  at the largest text or in the longer language; the hand has the full
  width now and its cards narrow as it grows.
- On macOS, by screenshot: a fight five stages in, the cards on offer,
  and the deck.
- On the Android emulator: the checkout's game drew its menu within 5
  seconds, and a fight five stages in, the cards on offer and the deck
  were seen on the wide screen with nothing cut off. The build is kept
  there as `com.example.deckdelve`, beside the other ten.
- A generated copy passed acceptance, and built, installed and drew its
  menu on the same emulator and on a disposable iPhone 16 simulator (iOS
  18.5, under Rosetta), both through the session runner, which removed
  the acceptance package and the simulator. Only the menu was seen
  there.
- The player and enemies are plain shapes, and the enemies act all at
  once when a turn ends. One row of stages with no choice of path, no
  shops or relics, and nothing kept between runs but the bests.
- Not tried by a person at all: whether a turn has real choices in it,
  whether cards can be read in the hand on a phone, and whether a run is
  the right length.

Circuit racer, a twelfth blueprint (2026-12-01):

- Arcade racing: four closed tracks, three rivals, three laps. The car
  drives itself forward; the player holds the left or right side of the
  screen to steer and both to brake. Finishing in the first three wins
  stars and opens the next track, through the `levels` kit, which now has
  four games on it. Built in a day.
- A car is a place, a heading and a speed, moved by the rules 60 times a
  second; the engine's physics is not used, so a race is the same every
  time and can be tested. A track is a handful of points that a smooth
  line is drawn through, and the road, its kerbs and the trees beside it
  are built from that line.
- The rivals are driven by a driver in the rules that steers at the line
  ahead, brakes for bends and goes round a car in its way. At first cars
  that touched both lost speed and nobody could pass; a faster car sat
  behind a slower one for a whole race. Now only the one behind loses
  speed, and the driver goes round.
- The same driver can drive the player's car, for tests, captures and
  `make balance`. At full pace from the back of the grid it won all four
  tracks, in 41 to 95 seconds
  ([docs/balance](balance/circuit-racer.md)). It makes no mistakes, so
  that says the rivals can be beaten, not that they are easy to beat. A
  test holds it to first or second on every track. A car nobody steers
  finishes none.
- Headless: 330 tests in the project, among them the handling, the laps
  and places, the driver, the scene driven by touches, and the walk in
  Spanish, in a longer made-up language and at the largest text.
- On macOS, by screenshot: a race in progress on the third track, and
  the grid with the countdown and the first tip.
- On the Android emulator: the checkout's game drew its menu within 5
  seconds; a race on the third track with the car driving itself, still
  racing when the picture was taken, the grid with its countdown, and a
  race finished were seen on the wide screen with nothing cut off. At the
  tightest hairpin the kerb on the inside folds over itself; that was
  seen and left. The build is kept there as `com.example.circuitracer`,
  beside the other eleven.
- A generated copy passed acceptance, and built, installed and drew its
  menu on the same emulator and on a disposable iPhone 16 simulator (iOS
  18.5, under Rosetta), both through the session runner, which removed
  the acceptance package and the simulator. Only the menu was seen
  there.
- Steering is all or nothing: a side is held or it is not. The cars
  cannot slide, and there is no engine sound. Everything is plain shapes.
  The kit's sheets say Levels where this game would say tracks.
- Not tried by a person at all: whether holding a side steers finely
  enough, whether the car feels like a car, and whether the rivals are
  too slow or too quick. A real thumb has never been on it.

Merge board, a thirteenth blueprint (2026-12-01):

- A merge game: a board seven by five, two crates that hand out new
  things for energy, and three orders open at a time. Two things alike
  dragged together become the next of their chain; there are two chains
  of eight, the second opening at level 3. Orders pay coins and
  experience; coins buy energy; experience gains levels. The game does
  not end. Built in a day.
- Energy comes back a point every thirty seconds, whether the game is
  open or not: the board is saved with the time it was saved at, and the
  time since is made up on coming back, up to a week. The rules have no
  clock; the scene reads it and tells them how long has gone by. A clock
  set back counts as no time; one set forward gives energy.
- The first numbers were broken, and the pilot showed it: an order paid
  more coins than the energy it had cost would cost to buy back, so the
  game never had to wait, and the pilot reached the last level in ten
  minutes with 980 orders. Orders now pay half as much and energy costs
  twice as much. The pilot is at level 5 after ten minutes and the last
  level after about three and a half hours.
- Over fifty recorded hours of the pilot's play it reached level 7 or 8,
  with 31 to 50 orders handed over
  ([docs/balance](balance/merge-board.md)). A test holds its level after
  ten minutes and after two hours.
- Headless: 318 tests in the project, among them the rules, saving and
  restoring, the scene played by touches, a board saved and continued
  with five minutes away made up, and the walk in Spanish, in a longer
  made-up language and at the largest text. The first layout had the
  status over a corner of the board, where it would have swallowed
  touches; it is a strip along the top now, and the orders were made
  shorter to fit three at the largest text.
- On macOS, by screenshot: a board half an hour into the pilot's play.
- On the Android emulator: the checkout's game drew its menu within 5
  seconds; a board half an hour into the pilot's play, with the tiers
  written on the discs and the time to the next energy counting down,
  and a new board with its first tip were seen on the wide screen with
  nothing cut off. The build is kept there as `com.example.mergeboard`,
  beside the other twelve.
- A generated copy passed acceptance, and built, installed and drew its
  menu on the same emulator and on a disposable iPhone 16 simulator (iOS
  18.5, under Rosetta), both through the session runner, which removed
  the acceptance package and the simulator. Only the menu was seen
  there.
- A thing is a disc in its chain's colour with its tier written on it;
  there are no pictures. The crates are buttons, not things on the
  board. Nothing is said on coming back about what the time away gave.
- Not tried by a person at all: whether dragging feels right, whether
  numbered discs are enough, and whether running out of energy is a rest
  or a wall. A real drag has never been made on it.

Branching tale, a fourteenth blueprint (2026-12-02):

- A narrative choice game: a story read a passage at a time, with two or
  three choices at each. A choice can set a flag or change a number, and
  later choices are offered or not by those. The story shipped, Signal
  fire, has twenty passages and six endings, and the endings a reader has
  found are kept between readings. A reading is saved after every choice.
  Built in a day, story and all.
- An explorer in the rules reads the story every way it can be read: 200
  different states. A test fails if any passage cannot be reached, any
  ending cannot be found, or any reading arrives where every choice is
  shut. None does. The endings take five to ten choices to reach.
- Read by chance five hundred times, the story ended in the dark a third
  of the time, at the wrong light three times in ten, safely a quarter,
  as keeper one time in eleven, away in the skiff one in twenty-five, and
  hand over hand once or twice in the five hundred
  ([docs/balance](balance/branching-tale.md)). That last ending needs a
  stranger helped, his line fetched and the fire well fed, and chance
  almost never does all three.
- Behind the words is a small scene for each passage: a cottage, a shore,
  a headland or a tower, built from plain shapes, with the people of the
  passage standing in it, lit for its mood, and a fire or a lamp that
  burns when the story says so.
- Headless: 313 tests in the project, among them every passage read
  through the scene by the explorer's path, a reading saved and
  continued, and the whole story walked in Spanish, in a longer made-up
  language and at the largest text. The words scroll when they do not
  fit.
- A fault found here was in four other games as well. A list of buttons
  that is built again because one of them was pressed was freeing that
  button in the middle of its own press, which the engine refuses: the
  old buttons would have stayed on the screen beside the new. It was in
  this game's choices, the deck delve's hand of cards, the arena
  survivor's second choice when two levels come at once, the lane
  runner's upgrades and nowhere caught, because those tests sent the
  HUD's signal and never pressed the button. The ui addon now has
  `UiParts.clear` for this, every HUD here uses it, and those tests press
  the buttons. Nobody had pressed one on a device to see it.
- On macOS, by screenshot: the first passage with its tip, and the fire
  lit on the headland.
- On the Android emulator: the checkout's game drew its menu within 5
  seconds; the first passage with its tip, the fire lit on the headland
  and an ending with its title and Read it again were seen on the wide
  screen with nothing cut off. The build is kept there as
  `com.example.branchingtale`, beside the other thirteen. The eight games
  whose buttons were mended, or whose kit was, were built and installed
  there again; nobody pressed anything on them.
- A generated copy passed acceptance, and built, installed and drew its
  menu on the same emulator and on a disposable iPhone 16 simulator (iOS
  18.5, under Rosetta), both through the session runner, which removed
  the acceptance package and the simulator. Only the menu was seen
  there.
- The story and its Spanish were written by the same hand in the same
  day, and no one else has read either.
- Not tried by a person at all: whether the story is any good, whether
  the choices feel like choices, and whether the words read comfortably
  beside the scene on a phone.

Beat lanes, a fifteenth blueprint (2026-12-02):

- A rhythm game: notes come down four lanes to a line and each lane is
  tapped as its note gets there. A tap within a twentieth of a second is
  perfect, within about a ninth good; a run of notes multiplies the
  points; a song wins up to three stars by the share in time, and a star
  opens the next song. Three songs were shipped at first, of 36, 66 and
  80 notes, each about half a minute. Built in a day.
- A song is written in the data as bars of eight characters, and its
  music is made from that chart by arithmetic, so the two cannot drift
  apart. A test checks the music is as long as the song and sounds where
  its notes are.
- The music has never been played with the game. Music is switched off
  across this repository and the song obeys the same switch, so the game
  as it stands is played by eye, with each note struck sounding its own
  pitch. The code that keeps the notes with the music as it is heard,
  and not with the frames, has therefore never run. A rhythm game with
  no music is half of one; this is the largest thing unproved here.
- An automatic player that taps every note exactly wins three stars on
  every song, so every note can be struck. One whose taps wander up to
  80 thousandths of a second and who lets three notes in a hundred go
  wins two stars nine times in ten and never three
  ([docs/balance](balance/beat-lanes.md)).
- Headless: 326 tests in the project, among them a touch in line with
  each pad tapping its lane, at any height and off either side; and the
  whole game walked in Spanish, in a longer made-up language and at the
  largest text.
- On macOS, by screenshot: the first song as its first note comes, and
  the third half played.
- On the Android emulator: the checkout's game drew its menu within 5
  seconds; the first song with its tip, the third song playing itself
  and a song's sheet with its stars were seen on the wide screen with
  nothing cut off. The build is kept there as `com.example.beatlanes`,
  beside the other fourteen. Nobody tapped anything there, and an
  emulator says nothing about touch or sound latency.
- A generated copy passed acceptance, and built, installed and drew its
  menu on the same emulator and on a disposable iPhone 16 simulator (iOS
  18.5, under Rosetta), both through the session runner, which removed
  the acceptance package and the simulator. Only the menu was seen
  there.
- The same day: held notes, a setting for taps that run late, and the
  music run against its own clock.
  - A dash in a chart holds the note before it. A held note is struck
    like any other and then kept down to its end, for a bonus; lifted
    early it is dropped and the run of notes ends. A fourth song, Hold
    on, is made of them: 44 notes, 28 held.
  - Settings has Tap timing, 150 thousandths of a second either way,
    taken off each tap before it is judged. A song whose taps ran 25 or
    more out on average says by how much on its sheet. In a test, taps
    80 late win one star, and three with the setting moved to suit.
  - The code that keeps the notes with the music had never run. It has
    now, on this Mac with the sound sent nowhere: two songs played from
    start to end by where their music had got to, 80 of 80 and 44 of 44
    notes perfect, every held note kept, average lateness nothing. In
    those runs the frames alone would have been more than a second out
    by the end of half a minute, so following the sound is doing work.
    Making a song's music took a third of a second here, once a song;
    on a phone that will be longer, and it happens as the song starts.
    The same on the Android emulator for twelve seconds: in step. Nobody
    has listened to it: music is still switched off.
  - The sheets say Songs and Next song; the levels kit takes the words.
  - 343 tests in the project.
- Nothing allows for sound heard late, as over wireless headphones.
- Not tried by a person at all: whether a tap that felt on time is
  counted, whether two thumbs reach four lanes, and whether it is fun.

The fight rules as a third kit (2026-12-03):

- The relic crawl and the realm walk each had a copy of the same fight:
  the hero's blows, skills and potions, and enemies that wake, come on,
  wind up, shoot and keep out of one another. It is now one kit,
  `fight`, that both use. A game hands it the ground, the hero's numbers
  and the kinds of enemy, and keeps for itself what a kill is worth and
  what a death costs. About five hundred lines came out of the two
  games.
- Each game's own tests were left as they were and pass on the kit: 358
  in the relic crawl and 340 in the realm walk, with thirteen new ones
  for the kit itself on a bare floor with one wall.
- Two things changed for the realm walk in the move, both small: an
  enemy that shoots now wants a clear line, and a shot ends at the sea.
- The automatic players were run again on the kit. The relic crawl's
  two hundred games came out exactly as before, to the last figure; the
  realm walk's hundred differ by a tenth of a minute on average.
- On the Android emulator both games were built and installed again and
  drew a fight. Generated copies of both passed acceptance, and built,
  installed and drew their menus there and on disposable iPhone 16
  simulators (iOS 18.5), through the session runner, which removed what
  it made.
- The full `make ci` was not run for this or for the realm walk before
  it: it was stopped at the owner's word while it was on the
  generated-copy checks, with every project's tests passed and fourteen
  of seventeen copies checked. What ran here instead is each changed
  project's tests, the catalog's, lint and the registry check.

Realm walk, a seventeenth blueprint, and the second kit (2026-12-03):

- An open-world role-playing game seen from behind the hero, asked for
  that day: an island about 250 metres across to walk, with a village,
  four people who give nine quests between them, nine camps of enemies
  and thirteen things to gather. A stick walks the way the camera looks
  and a drag anywhere else looks around. The hero is saved where they
  stand. Built in a day; it is a template for an open world, with one
  small island's worth of things to do.
- The island is made from a seed by arithmetic and drawn in squares of
  32 metres, twenty-five at a time, built as the hero comes to them and
  let go behind. Enemies exist only near the hero. A test walks a
  hundred metres and checks the ground followed. Whether a phone builds
  a square without a hitch has not been seen.
- The quests are data: who gives each, what they say, and steps of four
  kinds. The tracker, a beam of light where the quest leads, the marks
  over people's heads and the journal all follow from that data.
- Played by the automatic player a hundred times, every quest was done
  every time, in eight minutes in the middle case and seventeen at most,
  and it fell once in the hundred ([docs/balance](balance/realm-walk.md)).
  It walks straight to everything and waits for its life to come back,
  so that says the story can be walked, and little about how hard it is.
- Found by that player before any test: an enemy asleep just out of
  waking range of where its quest pointed, so nothing ever happened; and
  a boss it could not beat without potions that walked home and healed
  each time it backed off. Enemies now wake further out, a quest points
  at an enemy that is out when there is one, and the player goes home
  for potions.
- The second kit, `gear`: the tables gear is made from, a thing made by
  chance, a bag that wears, compares and sells, and the sheet that shows
  it, with its own tests and Spanish. It was taken out of the relic
  crawl, which now uses it; that game's 345 tests pass on it. The fight
  rules are in both games and are not yet a kit.
- The round pad under a thumb moved from the relic crawl into the ui
  addon as `ThumbPad`, now that two games use it.
- Headless: 327 tests in the project, with every quest taken and handed
  in in Spanish, in a longer made-up language and at the largest text.
- On macOS, by screenshot: a new hero in the village, and the hills a
  minute into the story.
- Found by a screenshot from the emulator and by no test: what a person
  says was written to a label that was never shown, so the sheet had a
  name and an OK and no words. The tests read the label's text and were
  satisfied. They now read it only if it is on show, and the journal's
  the same.
- On the Android emulator: the checkout's game drew its menu within 5
  seconds; someone speaking, the journal and the hills with a fight on
  them were seen on the wide screen with nothing cut off. The build is
  kept there as `com.example.realmwalk`, beside the other sixteen, and
  the relic crawl was installed again on the kit. Nothing was touched on
  that screen.
- Generated copies of this game and of the relic crawl passed
  acceptance, and built, installed and drew their menus on the same
  emulator and on disposable iPhone 16 simulators (iOS 18.5), through
  the session runner, which removed what it made. Only the menus were
  seen there.
- There is no map. Gold buys nothing. What is out on the island is not
  saved.
- Not tried by a person at all.

Relic crawl, a sixteenth blueprint (2026-12-03):

- A hack and slash action role-playing game, asked for that day: a hero
  seen from above goes down a dungeon of five floors. A stick under the
  left thumb walks; round pads under the right strike, use two skills on
  cooldowns, drink a potion and open the bag. Enemies sleep in their
  rooms until come upon, wind up every blow where it can be seen, and
  leave gold and gear with random stats in three rarities. The hero and
  all they carry are saved. Built in a day.
- The pads are drawn and read by the game itself, because the engine's
  buttons answer only the first finger on the screen and that finger is
  on the stick. A test puts one finger on the stick and a second on
  Attack. No two real fingers have tried it.
- A floor is a chain of rooms laid out by chance. A test lays thirty
  and checks each; the automatic player clears every floor with a hero
  strong enough, so every room can be reached.
- Played by the automatic player from nothing two hundred times, the
  dungeon was always cleared, in about ten minutes with two deaths in
  the middle case and twelve in the worst; four deaths in five were on
  the last floor ([docs/balance](balance/relic-crawl.md)). That player
  never sidesteps a shot, so a person should fare better; the numbers
  were set by it and by nobody else.
- Found by that player before any test: gold could fall where the hero
  could not reach it and a floor could not be left; and a hero walking
  straight at the wall beside a doorway stopped dead. Drops now land
  where the hero can stand, and walking is eased through a doorway only
  just missed.
- The thumb stick moved from the arena survivor into the ui addon, now
  that two games use it.
- Headless: 337 tests in the project, with the whole game walked in
  Spanish, in a longer made-up language and at the largest text.
- On macOS, by screenshot: a floor being fought, and the bag.
- On the Android emulator: the checkout's game drew its menu within 5
  seconds; a new hero with the first tip, a floor being fought and the
  bag were seen on the wide screen with nothing cut off. The build is
  kept there as `com.example.reliccrawl`, beside the other fifteen. The
  arena survivor and beat lanes were installed there again. Nothing was
  touched on that screen.
- A generated copy passed acceptance, and built, installed and drew its
  menu on the same emulator and on a disposable iPhone 16 simulator (iOS
  18.5), both through the session runner, which removed the acceptance
  package and the simulator. Only the menu was seen there.
- Gold buys nothing. There is one hero, with two skills and no classes.
- Not tried by a person at all.

Three loose ends, with every archetype built (2026-12-03):

- Every slider in Settings now says what it is set to, as in "Music:
  60%", and follows the thumb. Before, a slider was a bar with a name.
  This is in the shell, so it is in all fifteen games. Beat lanes' Tap
  timing reads in thousandths of a second with its sign, "+30 ms".
- Beat lanes makes a song's music on another thread, for every open song
  while the list of songs is read. It was made as the song started,
  which took a third of a second here and would take longer on a phone.
  A song whose music is not ready waits for it. Run again with the sound
  sent nowhere: 66 of 66 notes perfect by the music's clock.
- Branching tale's count of endings is a button that lists them: the
  title of each one found, and Not found yet for the rest.
- Headless: every project's tests, which walk each game's settings in
  Spanish, a longer made-up language and the largest text, with the
  sliders' new words fitting.
- On the Android emulator: all fifteen games were built and installed
  again and each drew its menu within 5 seconds; the story's ending with
  the endings button was seen with nothing cut off. No settings screen
  was looked at there.
- Generated copies of branching tale and beat lanes passed acceptance,
  and built, installed and drew their menus on the same emulator and on
  disposable iPhone 16 simulators (iOS 18.5), through the session
  runner, which removed what it made.
- Nobody has moved a slider with a thumb.

Music switched off for now (2026-12-01):

- The owner found the tunes distracting. `Feel.MUSIC_PLAYS` is false, so
  no game plays music; the setting, the moods and `make listen` are as they
  were, and setting it to true brings the music back.

The sounds and tunes as files to listen to (2026-11-30):

- Nobody has heard the seven sounds or the five tunes, and the only copies
  on disk were in a scratch folder a reboot clears. `make listen` now
  writes them all as WAV files into `listen/` (left out of the repository),
  from the same code the games use. A generated project has the same
  command and writes into `.cache/listen/`.
- The files carry the names a game's `audio/` directory expects, so one can
  be edited or replaced and dropped straight in. A test reads them back
  through the code that loads a game's own recordings.
- Run here: twelve files, from a twentieth of a second (`tap`) to fourteen
  seconds (`music_calm`). Not listened to; that is the point of them.

Dungeon runs that differ (2026-11-30):

- The recorded games had shown that a dungeon run did not depend on its
  seed: fifty runs at a key level took the same time. Now each enemy
  outside a boss pack has a chance (`champion_chance`, 0.15 as shipped) of
  being a champion in a given run: half as much health again, a quarter
  more damage, and worth twice its count toward the forces. Which ones
  follows from the seed, so every run lays the dungeon out a little
  differently and the same seed still gives the same run. With no chance in
  the content there are none, and the game is as it was.
- A champion stands taller, wears a gold diamond on its health bar, is
  marked while its pack is still waiting so it can be chosen or avoided,
  and the feed says when one joins a fight. Seen in a window capture on
  macOS; not on a simulator, an emulator or a phone.
- Recorded again over fifty seeds: the automatic leader now takes 60% to
  65% of the limit at key 1 (65% every time before), 78% to 86% at key 5
  and 123% to 132% at key 10. In that first dungeon no run was slower than
  before: the leader stops pulling once the forces are met, and a champion
  gives two enemies' worth for one and a half enemies' health.
- The second dungeon, played the same way outside the recording, goes both
  ways: 62% to 69% of the limit at key 1 against 64.5% every time before,
  and at key 7 it is in time on 25 seeds of 50 where it was on all 50, by
  a margin of two percent. So a key near a player's limit can now be made
  or lost by the dungeon they are dealt. Whether that is welcome, and
  whether 0.15 is the right chance, is for a person playing it.
- A save holds nothing new: the champions are found again from the saved
  seed. A run saved by a build without champions is refused by one with
  them if an enemy in it turns out to be a champion with more forces than
  were counted, as any save that no longer fits the content is.

A shorter road to the phone pass (2026-11-30):

- Everything still waits on a person with a phone, so putting the games on
  one is now a single command: `make phone SERIAL=...` exports and installs
  all five, or those named in `GAMES`, on the Android device named. It
  chooses no device, refuses one that is not connected, and refuses an
  emulator that is not kept for tests. `make phone-remove` takes them off.
- Tried on the test emulator: all five installed, which also leaves the
  emulator with today's builds. Not tried on a phone. The removal was not
  run, since it would have wiped the saved games kept there.
- The phone pass now also asks about text size, music, Spanish, the icons
  and the crisis map by road, none of which existed when it was written.

Music that steps back, and recordings of every kind (2026-11-30):

- While a game is paused its music now plays 10 decibels quieter, and
  comes back when play resumes or the player goes to the menu. Tests
  follow the pause button through to the sound player; nobody has heard
  the change, or judged whether 10 decibels is the right step.
- The last entry left Ogg and MP3 recordings untried. An Ogg file as the
  music and an MP3 as a sound were put in a copy of the aquarium: both
  were taken, in the project and from an exported pack, and the music was
  set to go round.

A game's own sounds and music (2026-11-30):

- The synthesised sounds and tunes were always meant to be replaced, and
  there was no way to do it short of changing the feel addon. Now a file in
  `audio/` beside `project.godot` takes the place of the sound of its name
  (`tap.wav`, `success.ogg`), `music.ogg` is the game's music, and a file
  of any other name is a new sound to cue. No code changes. The generated
  README says so.
- Tested with files written during the test, and tried in a copy of the
  aquarium with two WAV files: they were taken in the project and again
  from an exported pack, where the engine lists `tap.wav.import` in place
  of `tap.wav`. Not tried: a build on a phone with a recording in it. No game ships with an `audio/`
  directory.

What the dispatch season asks of a player (2026-11-30):

- The plain automatic player survived 96% of seasons by air and 50% by
  road, which could have meant the road season was too hard or only that
  the player was too simple. `make balance BLUEPRINT=crisis-map` now also
  plays a careful one: town fires first, then the nearest, a firebreak
  round a threatened town, a crew called back when a town needs it more.
- Over the same fifty seasons the careful player survived every season by
  air and 84% by road. With a region crossed in one tick instead of two
  it survived 94% by road, and with three, 80%. So the road season is the
  harder game and care is what it rewards; the number that sets the
  journey matters less than how the crews are used.
- Nothing was tuned from this. Automatic players buy no upgrades, and
  whether 84% for a player who does not slip is right is still for a
  person to say.

Text size and music on iOS, and a smoke script that had stopped working (2026-11-30):

- The dungeon run was built and started on a disposable iOS 18.5
  simulator with `--text-size=largest`, which the iOS smoke script can now
  pass: `SMOKE_ARGS="--text-size=largest --no-save"`. Its menu came up
  drawn a fifth larger, in landscape, and the app was still running a
  minute later with its music asked for and nothing amiss in its log.
  Nothing can be tapped on a simulator from a script, so the settings
  screen, the picker and a run were not seen there, and nothing was heard.
- The script itself no longer launched anything: every start was refused
  with "Operation not permitted". It had asked the simulator to write the
  app's log into this checkout, and macOS now refuses the simulator that,
  the checkout being under Desktop; it worked on 2026-11-27. The app's
  output now comes back through `simctl` and is written by the script. Run
  three times since, each on its own simulator, which the runner deleted.
- Three simulators named `Automation-…` from earlier sessions are still
  listed, shut down: 736E2DDA-3EBD-410B-98B3-BBB697E53305,
  B81D0BBB-C5F6-4D1C-9F60-6403366449EF and
  488CDD9C-A3F4-4781-B720-B2A11860186A. They were not made by these runs
  and were left alone.

Text size and music on Android (2026-11-30):

- The dungeon run was installed on the test emulator and its settings
  worked by taps. Music and Text size are both there. Pressing Text size
  enlarged the interface at once, the next press still landed, and the
  choice was still in force after the app was stopped and started again.
  The party picker and a run's first screen were seen at the largest
  size: everything fits, health bars sit over their heroes, and the pause
  button overlaps the picker's corner as it does in a window.
- It showed a fault the tests could not: at the largest size the settings
  list had room for a row and a half, and the Text size button slid half
  out of sight as it was pressed. The settings now give up their heading
  when the screen is short, which shows three rows, and the button just
  pressed is scrolled back into view. Seen again on the emulator after
  the change.
- The game ran with its music asked for and logged no error, so making a
  tune on a worker thread does no harm on Android. Whether anything was
  heard is not known: nothing was listened to. Only the dungeon run was
  tried, and not on iOS.

Music (2026-11-30):

- The games were silent between their sound effects. Each now has a short
  tune that repeats: bright for the island builder, tense for the crisis
  map, playful for the board game, calm for the aquarium and dark for the
  dungeon. The settings of each offer a music volume beside the sound
  volume, in Spanish too.
- The tunes are made from arithmetic at start, like the sound effects:
  plucked notes over a bass, 8 to 14 seconds long, each made in about a
  tenth of a second on this Mac and on a worker thread, so the game does
  not wait for it. Tests check that each can be heard, never clips, and
  starts and ends in silence so it comes round without a click.
- In a window with the sound device replaced by a silent one, a tune asked
  for was playing two thirds of a second later. That is all that is known:
  nobody has listened to any of them, so whether they are pleasant, or
  bearable on their fortieth time round, is unjudged. They are meant to be
  replaced. How long one takes to make on a phone is unmeasured.
- The same tune plays on the menu, in play and while paused.

Longer words at the largest text (2026-11-27):

- The last entry left one case unproved: a long language read at the
  largest text. Every game's translation test now walks it, in the made-up
  language two fifths longer than English. Three games held; the board
  game's hero picker and the dungeon's party picker were too tall.
- Their heroes are now in a list that is as tall as its rows and scrolls
  only when there is no room, a part the shared sheet offers. At the
  standard size both pickers look as they did; in Spanish at the largest
  size the last row is reached by scrolling. Both were looked at in a
  window, in Spanish, at both sizes.
- Seen there and left: at the largest size the dungeon's party picker
  reaches the pause button, which sits over its top right corner. It
  covers no words. Nobody has scrolled either list with a finger.

Larger text (2026-11-27):

- The settings of every game offer a text size: Standard, Large and
  Largest. It enlarges the whole interface, buttons with the words, by a
  tenth or a fifth, and leaves the 3D picture as it was. `--text-size=`
  asks for one on the command line, for tests and captures.
- At the largest size the interface has a sixth less room each way, and
  four of the five games did not fit in it. Sheets now keep to the screen
  they are on and shorten their lists; a feed keeps only its latest line
  when the screen is short; the aquarium's bottom bar says what was
  tapped across its top, as the crisis map's does; the dungeon's hero
  cards share the width there is; and two pickers gave up a few units.
- Every game's translation test walks from the menu to the results at the
  largest size, in English and in Spanish, and checks that nothing is cut
  off or off the screen. Four screens were looked at in a window at the
  largest size in Spanish. Nobody has read or pressed it on a phone. A size larger than a fifth would
  need the screens laid out again.

The menus click (2026-11-27):

- The shell's buttons, switches and sliders were silent. Each now plays the
  kit's tap with a light vibration, through the game's own sound and
  haptics settings. Every game's scene test presses Settings and listens
  for it. Nobody has heard it: the tests run with sound off, and no build
  with it has been opened.

The crisis map's dispatch season (2026-11-27):

- A season can now be played by road: crews drive out from a station in
  the first town, take two ticks for each region crossed, fight only once
  they arrive and are no use again until they are home. A new season asks
  which way to play; by air is the game as it was, and the same seed gives
  the same map either way.
- Fifty automatic games of each, by a player that sends every free crew to
  the hottest fire and never cuts a firebreak: 96 in 100 seasons survived
  by air, 50 in 100 by road. The table is in
  [docs/balance](balance/crisis-map.md). Whether that is the right amount
  harder is for somebody who plays it to say.
- Seen in a window on macOS: the choice in English and Spanish, the
  station's ring, the travel time in the region bar. The selected region's
  words now run the width of the bottom bar, which is what let the longer
  sentences fit in a language two fifths longer.
- Not seen: a crew gliding along its road in motion (only stills), and
  none of it on a phone or simulator. Old saves continue by air; that is
  tested with a save stripped of the new fields, not with a file from an
  older build.

The app bundle for Google Play (2026-11-27):

- A generated project has `make export-android-bundle`. It builds a signed
  `.aab` with Gradle from a second Android preset, `Android Bundle`, and
  installs Godot's build template into `android/build` the first time.
- Built in a copy outside the checkout with a throwaway key: about a
  minute with a warm Gradle cache, 51 MB, signed with the key given, with
  both architectures and no test code. `android/build` grew to 1.3 GB.
- `make ci` builds one, for the copy generated with every module, and
  checks its signature and contents; the other copies skip it for the time
  and disk it takes. Each game's tests check that the two Android presets
  agree, so a setting cannot be changed in one and forgotten in the other.
- Not done: no bundle has been uploaded to Google Play or installed from
  one (that needs `bundletool` or the store), and it has not been built on
  a machine whose Gradle cache is empty.

The app icon (2026-11-27):

- Each game's icon is now drawn from its own models by `make icon`, as
  `tools/icon.gd` arranges them: `icon.png` and the two layers of an Android
  adaptive icon. The flat pictures they replace can be drawn again with
  `scripts/make_placeholder_icon.gd`.
- Seen on the Android emulator: all five in the launcher's list, each
  filling its circle, where one picture alone would have sat small inside
  a white one. The exported app carries `mipmap-anydpi-v26/icon.xml` and
  both layers, and `make acceptance` checks that of every copy.
- Each game's tests check the sizes, that `icon.png` has no see-through
  pixel, that the foreground keeps to the middle a launcher shows, and
  that the export settings name the layers.
- Later the same day a single-colour layer was added, the subject's
  outline in white, for Android's themed icons; the exported app carries
  it, but nobody has seen it tinted, since that needs themed icons turned
  on in a launcher.
- Seen on a disposable iOS 18.5 simulator: the dungeon run's and the
  aquarium's icons on the home screen, whole and with rounded corners. The
  iOS smoke run now saves that picture as `home.png`.
- Not seen: the icon on a phone of either kind, or at the small sizes a
  settings list uses. Whether these pictures are what the games should
  be known by is a matter of taste nobody has judged.

Spanish on Android (2026-11-27):

- All five games were exported, installed on the Android test emulator
  (Android 16) with that one app's language set to Spanish, and looked at:
  the menu, and one screen of play or setup each. Every word was Spanish,
  accents drawn, nothing cut off. This is the first time a translation has
  been seen in an exported build: the files are found inside the APK, the
  addons' words are translated too, and Automatic follows the device.
- The crisis map's drawn wind arrow was seen there as well.
- The smoke script can now do this itself: `SMOKE_LOCALE=es-ES` sets the
  language of the app under test and nothing else on the emulator, and
  `SMOKE_TAPS` taps into the game for a second picture.
- Not seen: Spanish on a real phone, or the Language setting being changed
  by hand on a device. The five test apps were put back to the emulator's
  language and left installed.

Spanish on iOS, and a fault it found (2026-11-27):

- The crisis map on an iPhone simulator set to Spanish came up in English.
  Android, with the same files, had been Spanish an hour earlier.
- The cause: the menu is made before the translations are loaded, and is
  worded again only when the engine says the language changed. The
  simulator reported plain `es`, which is what the game then chose, so
  nothing changed and nothing was said. Android reported `es_ES`, which
  differs from `es`, so there it worked by accident. Any device whose
  language has no region would have shown English menus over a Spanish
  game.
- Loading translations now tells every control already made. A test fails
  without it. Seen fixed on the simulator: the crisis map's menu in
  Spanish. Only that game and only its menu were looked at on iOS; the
  simulator cannot be tapped from a script.
- Found by logging, not by guessing: a first fix (declaring the languages
  in the iOS export) changed nothing and was taken out again. Debug builds
  now log one line at start saying what languages the game offers and what
  the device asked for.
- `SMOKE_LOCALE` works for the iOS smoke script too. It sets the language
  of the whole simulator and restarts it, which is why the simulator must
  be a disposable one.

Letters the typeface has (2026-11-27):

- The bundled typeface was asked what it can draw. It has Western European
  letters and Hebrew. It has none for Polish, Czech, Turkish, Romanian,
  Vietnamese, Greek, Russian, Arabic or East Asian languages, and no
  arrows.
- The crisis map's wind arrow was such a character: every capture so far
  showed one lent by macOS, and what a phone would have lent is unknown.
  It is now drawn (`UiArrow`), the same everywhere. Seen on macOS.
- `UiTheme.lacks(text)` names the characters nothing bundled can draw. A
  test in every project fails when a translation file uses one, and each
  game's walk fails when a screen shows one. English and Spanish pass.
- A game adds letters by putting a font in `res://fonts`. Finding fonts
  there is tested against the addon's own font directory; no second font
  is in the repository, so nothing has been drawn through a fallback, and
  the lookup has not run inside an exported build.
- The engine's own font was tried as a fallback for every game and taken
  out again: a fallback makes every line of text taller, which pushed the
  crisis map's and the board game's buttons off the screen. A game that
  adds a font should expect to adjust its layout; the fit test will say
  where.

Room for longer languages (2026-11-27):

- Every game is now walked a third time in a made-up language two fifths
  longer than English, and the walk fails on anything cut off or pushed
  off the screen. German, Portuguese and Russian run about that much
  longer. All five games pass.
- Four games passed untouched, because their buttons already wrap. The
  board game did not: with longer names, what each player holds ("×3",
  "safe") was squeezed to nothing beside the name. The name is now what is
  shortened, with an ellipsis, and the note always shows. Seen in Spanish
  on macOS, where every name is whole; the shortened form has not been
  looked at.
- The long language stretches text; it is not a translation. Nothing here
  says a language written right to left, or in letters the font lacks,
  would work.

A test that sees width (2026-11-27):

- `FitCheck` reports any button or label whose text is cut off, or that
  runs off the screen or out of its panel. Every game's translation walk
  now asks it at each screen it reads, in English and in Spanish. Until
  now this was found only by looking at captures, and three games had
  shipped cut-off Spanish buttons past passing tests.
- It was tried against the past: putting back the cut-off buttons of the
  aquarium, the crisis map and the board game, one at a time, failed each
  game's test with the buttons named. The layout it works out without a
  window was compared with a capture of the dungeon's Spanish setup
  screen: the Start button is at the same pixel in both.
- It found a fault nobody had seen: the second dungeon's Spanish name was
  cut off in the clock panel. The name now wraps. Seen on macOS; the dot
  between the name and the key level is left hanging at the end of the
  first line.
- Making it found another: a HUD that had been freed was still told of
  window size changes, which the engine reports as an error. Nothing in
  the games frees a HUD and then resizes, so no player met it.
- It does not see text drawn by hand (the names over casters), controls
  lying over each other, or a notch, and it sees only the screens a walk
  brings up. Captures are still worth looking at.

The dungeon run in Spanish (2026-11-26):

- The dungeon run is the fifth and last game translated, by the same
  pattern and the same three tests: 134 messages, most of them names from
  its data. Every game is now in English and Spanish.
- Its walk plays one run to its results and gives up a second in the other
  dungeon after buying an upgrade. The names over casters are drawn, not
  held by a control, so the walk collects them itself.
- Seen in Spanish on macOS, with nothing cut off: choosing a run, a boss
  fight at key level 3, the results of a run in time, and a new run with
  its first tip. Not seen: the upgrades, the second dungeon, the results
  of a run given up or out of time, and a hero's button wrapped onto two
  lines.
- The ability buttons no longer cut a long name off; they wrap. No Spanish
  name is long enough to show it.
- The Spanish is an example and has been read by nobody who speaks it.
  Names made of nouns take no article, so a sentence such as "El grupo
  vence a Guardia de la sala." reads like a telegram.

Board heroes in Spanish (2026-11-26):

- The board game is the third game translated, by the same pattern and the
  same three tests. Its happenings name players, places and amounts, so
  the rules now hand those over with each one and the HUD writes the
  sentence again.
- Looking at it in Spanish on macOS found three faults: the power button
  cut off its wait ("Regateo e"), which the English one had been doing too
  ("Haggle in"); the buy button cut off its price; and a player's row lost
  the count of their property when they were also safe. All three are
  fixed, the first two by letting the buttons wrap.
- Seen in Spanish: the hero picker, a game in progress with its happenings,
  and an offer to buy. Not seen: a tapped space's panel and the results.
- The aquarium and the dungeon run are still English only.

The crisis map in Spanish (2026-11-26):

- The crisis map is the second game translated, by the same pattern, with
  the same three tests. Its happenings are sentences the rules write, so
  the HUD writes each again in the player's language.
- Looking at it in Spanish on macOS showed the four action buttons cut off
  mid-word, and showed that in English the water drop's price had been cut
  off all along. The buttons now wrap and their text is a little smaller.
  No test would have found either: the tests read what a control holds,
  not whether it fits.
- Seen in Spanish: the top panel, the happenings, a burning region's bar
  and the floating words. Not seen: the upgrades list and the results.
- Board heroes, the aquarium and the dungeon run are still English only.

The island builder in Spanish (2026-11-26):

- The island builder is the first game translated: everything a player
  reads, in English and Spanish, with a Language setting. Seen on macOS in
  Spanish: the score bar, the hand, the scoring preview and the pack offer,
  with nothing cut off.
- A test plays the same island from the menu to the results in both
  languages and fails on any word left in English; it was checked by
  removing translations on purpose. Others check that every building,
  pack, terrain and tip has a translation and that the file translates
  nothing the game no longer says.
- The exported Android APK carries the game's and the addons' translation
  files, which the acceptance run now checks. That the game shows Spanish
  on a phone has not been seen.
- `tools/` no longer ships inside exported builds; it did, briefly, after
  the balance tool was added.
- The other four games are still English only. Each is the same work: wrap
  the text built in code, write the file, copy the test.

Languages (2026-11-26):

- A game that puts a translation file in `res://locale` gets a Language
  setting and shows the shell, the settings, the tips' OK button, the
  purchase buttons and the best-score lines in that language. The addons
  carry Spanish for their own words as an example. Seen in the catalog's
  shell screen on macOS: Spanish chosen, accents drawn, nothing cut off.
- A test reads every word on the shell's screens in Spanish and fails if
  one has no translation; another fails if an addon's file translates text
  the addon no longer says. Both run in every project.
- None of the five games is translated. Their HUDs build most of their text
  in code, which a translation file alone does not reach; that is a slice
  for each game. Until then no blueprint offers a language, by design.
- The Spanish was written by the same hand as the code and has not been
  read by a Spanish speaker.
- Not checked: that the files reach an exported Android or iOS build, and
  any script the bundled font may lack.

Recorded automatic games (2026-11-26):

- `make balance BLUEPRINT=<id>` plays seeded automatic games by the rules
  alone and prints a table; generated projects have `make balance` too, and
  the acceptance run checks that it prints one. Each blueprint says how its
  game is played in `tools/balance.gd`, and a test holds each to playing
  the same game from the same seed.
- Fifty games of each blueprint are recorded in `docs/balance`, with five
  things they showed written beside them. None was acted on: they are about
  what the games should be, which is for a person.
- The crisis map had no automatic player before this, so its policy is new
  and plain: crews to the hottest fire, water when ready. A better one
  would use firebreaks and upgrades and might read differently.
- The board game is played by four computer players, so its table says
  nothing about how a person fares against three.

Personal bests (2026-11-26):

- The app keeps a player's best at whatever a game says it keeps score of,
  saves it apart from the game's own save, and gives the results screen a
  line to show. Three games use it: the island's highest score, the most
  value saved in a season that was survived, and the richest win on the
  board. The dungeon run already kept its own best run; the aquarium has
  no end to score.
- Tested: the rules of what beats what, saving from one session to the
  next, and each game's results screen, played through with a best to beat
  already in place.
- Not seen: the line on a results screen in a running game. The board
  game's results already list four players, and whether a fifth line still
  fits a short screen is unchecked.
- Whether these are the right things to keep the best of is a design
  question for a person. A lost season and a lost board game are compared
  with nothing, which may read as the game ignoring a good try.

What the feel passes repeated (2026-11-26):

- The jolt of the picture was the same code in three games and is now
  `Feel.jolt`; the far-off burst was in two and is `LookEffects.burst`; the
  count of what a view has shown was in three and is `Tally`. Each has
  tests of its own, and the games' scene tests pass unchanged.
- The bursts on the crisis map and the board were captured again on macOS
  after the change and look as they did. The jolt itself cannot be seen in
  a still; its test steps the camera off its rest and back.
- Floating a word over a point in the world is still four lines in each of
  four games. It was left: the lines differ in where the point comes from,
  and sharing them would make the feel addon depend on the ui addon.
- While removing the old copies, the ends of three scene files were cut off
  by mistake and restored from the session's record. Every scene test
  passes, and the dungeon's results screen, the longest piece restored, is
  played through in its tests; a reading of those three files by their
  owner would still be worth a minute.

Restore purchases (2026-11-26):

- A game whose store has something bought once now shows a Restore
  purchases button below its settings, with no code in the game: the app
  adds it and says what was found. The aquarium has a gold sign, bought
  once, as the first thing to restore. Played through in the aquarium's
  scene tests with a store made for the test: buying, keeping it across a
  new aquarium, finding it again, and losing it when it is not owned.
- Seen on macOS in an aquarium generated with the store: the sign among
  the upgrades with the stand-in's price, the button in the settings, and
  the button saying Nothing new to restore after a press. The first look
  showed the button taking a row of its own and leaving the settings two
  and a half rows on a landscape phone, so it now shares a row with Done on
  a wide screen. A capture that came out tall by accident showed the
  stacked layout too. Not seen: the sign bought through the stand-in's
  panel and marked Yours, which only the tests cover.
- The stand-in can only give back what it sold since the app started, so a
  purchase returning after a reinstall has never been shown. That waits for
  a real shop.

The aquarium's feel (2026-11-26):

- What changes in the room is now shown where it happens: arrivals,
  departures, growing up, illness and recovery, badges, new and rebuilt
  tanks, upgrades, goals, and takings as coins rising from the tanks. Seen
  in captures on macOS, and counted in the view's and the scene's tests,
  which also check that reduced motion shows none of it and that time away
  is not replayed.
- Not judged: whether a coin every four seconds is pleasant or nagging over
  a long sitting, and whether bubbles this size read inside a tank on a
  phone's screen. The splash of an arrival was not picked out in a capture;
  only the tests say it fires.

The board game's feel (2026-11-26):

- What a turn reports is now shown on the board where it happens: landings,
  purchases, upgrades, rent, tax and lap money as flying coins, events,
  shields, powers, forced sales, a player going out and the winner. Seen in
  captures on macOS, and counted in the view's and the scene's tests, which
  also check that reduced motion shows none of it and that a board laid out
  again does not replay it.
- Not judged: whether the coins and bursts read on a phone's screen, and
  whether a turn with several of them at once (rent, a forced sale and a
  player going out) is too much. Nobody has watched a whole game with them.

Purchases and adverts (2026-11-25):

- A game says what it would offer through `GameApp.offers` and gives it only
  when told the player is owed it. The optional `store` module makes good on
  offers through a backend. The one that ships is a stand-in: a button that
  takes no money and a three-second wait for an advert. It works in debug
  builds only, so a release build with it offers nothing.
- The aquarium is the first to use it: doubling what visitors paid while
  away, for an advert, and a sack of coins to buy. Both were seen in a
  generated aquarium on macOS with the stand-in's panel over them, and are
  played through in the scene's tests with a store made for the test.
  Without the module neither shows, which is also tested.
- `make ci` now generates the aquarium with both modules outside the
  checkout, in place of the dungeon run with analytics.
- Not done: any real shop or advert network, which need accounts and their
  makers' plugins; and a look at whether either
  offer is priced or placed well, which is for a person. That a release
  build really offers nothing was tested by switching the stand-in off, not
  by looking at a release build.

Release builds (2026-11-25):

- Every generated project can set its version on both platforms at once,
  export an Android APK signed with a key given in the environment, and
  export an iOS project for Xcode to archive. `RELEASING.md` in the project
  walks through it. The acceptance run does all of this for each blueprint
  with a key it makes and throws away, and checks the signature, the
  version, that the build is not debuggable and that the password is
  written nowhere.
- A release build of the dungeon run, signed that way, was installed on the
  Android emulator through the session runner and drew its menu; the
  package was removed afterwards.
- Not done, because each needs an account or a key that is the owner's: a
  real signing key, an upload to Google Play (the bundle itself can be
  built since 2026-11-27), an archive and upload from Xcode,
  and an install on a phone. The icons are since drawn from the games'
  models (see "The app icon").

Not yet observed: a physical phone of either kind; the Mobile renderer on
iOS; real multi-touch gestures; performance on real hardware.

## Foundation addons

| Addon | Status |
| --- | --- |
| kernel | Implemented, headless tests; the event log feeds four blueprints |
| data | Implemented, headless tests; reads the placement builder's content |
| save | Implemented, headless tests; exercised in a window and on the Android emulator |
| shell | Implemented, headless tests for flow and settings; screens exercised in a window |
| ui | Theme, safe area, HUD parts, the sheet and the coach implemented, headless tests; used by every blueprint, and the parts and the sheet are shown in the catalog |
| feel | Implemented, headless tests; playback and motion seen in a window, never heard or felt |
| look | Implemented, headless tests; presets and tiers seen in a window, low tier seen on the Android emulator |
| modifiers | Implemented, headless tests; drives the crisis map's upgrades and events |
| app | Implemented, headless tests for launch options, the frame meter and tips; all five blueprints run on it; plugins and event reporting are exercised by the analytics module |
| testing | Implemented, headless tests; capture exercised in a window; the scene harness plays every blueprint in its tests |
| camera | Implemented, headless tests for the state; rig exercised in a window |

## Kits

None. A kit is extracted when a second blueprint needs it.

## Modules

| Module | Status |
| --- | --- |
| analytics | Implemented, headless tests in the catalog and in a generated copy of the dungeon run; its settings switch seen in a generated aquarium on macOS. The file it writes has not been looked at on a device, and no service receives anything |
| store | Implemented with a stand-in backend only, headless tests in the catalog and in a generated aquarium; its panel seen on macOS. No real payment or advert has been tried |

## Blueprints

| Blueprint | Archetype | Status |
| --- | --- | --- |
| placement-builder | Place buildings on an island for adjacency score | Ready by the simulator bar: a generated copy built and ran on an iOS simulator and an Android emulator on 2026-11-24. Not yet run on a phone. Landscape since 2026-11-25, seen on both |
| crisis-map | Map strategy with spread and dispatch scenarios | Spread variant ready by the simulator bar, as above. Not yet run on a phone. Dispatch variant built on 2026-11-27 and seen in a window only. Landscape since 2026-11-25, seen on both |
| board-heroes | Property board game with hero powers | Ready by the simulator bar: a generated copy built and ran on an iOS simulator and an Android emulator on 2026-11-25. One player against computer players. Not yet run on a phone or played through by a person. Landscape since 2026-11-25, seen on both |
| aquarium | Care and management sim | Ready by the simulator bar: a generated copy built and ran on an iOS simulator and an Android emulator on 2026-11-25. Not yet run on a phone or played by a person; its pace is untried. Landscape since 2026-11-25, seen on both |
| dungeon-run | Party dungeon run with pulls and a timer | Ready by the simulator bar: a generated copy built and ran on an iOS simulator and an Android emulator on 2026-11-25. Not yet run on a phone or played by a person. Champions, which make runs differ by seed, added 2026-11-30 and seen in a window only |
| lane-runner | Endless runner with lanes, jumps and slides | Ready by the simulator bar: a generated copy built and ran on an iOS simulator and an Android emulator on 2026-12-01. Built that day from plain shapes; never touched by a person, on a phone or off it |
| block-topple | Physics puzzle: throw balls to knock gold blocks off a table | Ready by the simulator bar: a generated copy built and ran on an iOS simulator and an Android emulator on 2026-12-01. Built that day; its blocks are moved by Jolt. Never touched by a person, on a phone or off it |
| crate-push | Grid puzzle: push crates onto marks, with ice and holes | Ready by the simulator bar: a generated copy built and ran on an iOS simulator and an Android emulator on 2026-12-01. Built that day; every level proved by a solver. Never touched by a person, on a phone or off it |
| tower-defence | Tower defence: towers beside a path against waves | Ready by the simulator bar: a generated copy built and ran on an iOS simulator and an Android emulator on 2026-12-01. Built that day; every level held by a pilot and lost by building nothing. Never touched by a person, on a phone or off it |
| arena-survivor | Auto-shooter survivor in a round arena | Ready by the simulator bar: a generated copy built and ran on an iOS simulator and an Android emulator on 2026-12-01. Built that day; a pilot that only backs away lasts the time out in four runs of five. Never touched by a person, on a phone or off it |
| deck-delve | Deck-builder roguelike: card fights, a card after each win | Ready by the simulator bar: a generated copy built and ran on an iOS simulator and an Android emulator on 2026-12-01. Built that day; a pilot wins two runs in five and loses the rest at the last fight. Never touched by a person, on a phone or off it |
| circuit-racer | Arcade racing against three rivals | Ready by the simulator bar: a generated copy built and ran on an iOS simulator and an Android emulator on 2026-12-01. Built that day; a car that drives itself wins every track from the back of the grid. Never driven by a person, on a phone or off it |
| merge-board | Merge game with energy and orders | Ready by the simulator bar: a generated copy built and ran on an iOS simulator and an Android emulator on 2026-12-01. Built that day; a pilot reaches level 7 or 8 in an hour, held up by energy. Never touched by a person, on a phone or off it |
| branching-tale | Narrative choice game with several endings | Ready by the simulator bar: a generated copy built and ran on an iOS simulator and an Android emulator on 2026-12-02. Built that day; every way through the story is read by a test. Never read by anyone but its author |
| beat-lanes | Rhythm game with songs charted in the data | Ready by the simulator bar: a generated copy built and ran on an iOS simulator and an Android emulator on 2026-12-02. Built that day; every note of every song is struck by a test. With the sound sent nowhere the notes kept to the music; it has never been heard by a person, and nobody has played it |
| relic-crawl | Hack and slash action role-playing game | Ready by the simulator bar: a generated copy built and ran on an iOS simulator and an Android emulator on 2026-12-03. Built that day; its numbers were set by an automatic player. Two thumbs have never been on it |
| realm-walk | Open-world role-playing game seen from behind the hero | Ready by the simulator bar: a generated copy built and ran on an iOS simulator and an Android emulator on 2026-12-03. Built that day; an automatic player walks every quest. Nobody has walked it |

## Local backend (2026-12-03)

- An independent Rust HTTP service now runs from `backend/rust`, started
  with `make backend-run`. It holds configured boards in memory, accepts
  results, keeps each test player's best, lists top scores and returns
  player ranks. Higher and lower scoring boards are supported; ties share
  rank and have a stable player ID order.
- `make backend-test` passed on macOS with Cargo 1.100.0: formatting,
  Clippy with warnings denied, two domain tests, one listener-address test
  and thirteen in-process HTTP tests. These cover validation, retries,
  ranking, ties, board isolation, concurrent submissions, configured bounds,
  capacity, query limits, JSON errors and request body limits.
- The binary was started through `make backend-run` with
  `BLUEPRINTS_BACKEND_ADDR=127.0.0.1:0`. It served HTTP on `127.0.0.1:54514`.
  Local curl requests read health and board definitions, submitted Alice's
  42 and Bob's 100, retried Alice with 10 and observed her retained 42 at
  rank 2 in both the top list and player endpoint. The owned process was
  stopped afterward. The sandbox initially refused opening a socket; this
  smoke run used an approved local listener.
- `make ci` now includes the backend checks. The full game/generator CI
  suite was not rerun for this backend-only slice. No GDScript, generator
  or device behavior was changed by this slice.
- Not done: persistent storage, authenticated identity, production score
  validation, retention/deletion policy, game integration and consent UI,
  leaderboard UI, generator packaging, cloud saves or deployment. No game
  contacts the service. No generated-copy or mobile acceptance is claimed
  for the backend. See [decision 0004](decisions/0004-local-backend-first.md)
  and [the behavior contract](../contracts/behavior/backend.md).

## Shared backend foundation (2026-12-03)

- The owner chose shared-foundation-first construction with module
  domain/application/ports/infrastructure/transport conventions, using Bento
  and Mobile Foundry as references without copying their implementation.
  [Backend architecture](../backend/ARCHITECTURE.md) and
  [decision 0005](decisions/0005-backend-foundation-and-module-conventions.md)
  record ownership, construction order and what is not implemented yet.
- `backend/rust` is now a workspace with `shared` and `server` members. The
  binary/library name stays `blueprints-backend`. Cargo.lock retains every
  registry dependency version/checksum and adds only the local shared crate.
  The build output remains `backend/rust/target`. Make's backend checks now
  cover every member; the run command still starts the local server.
- `blueprints-shared` has no external dependencies. Its first slice supplies
  typed failure categories, owner-defined codes, public copy, a restricted
  public projection and private diagnostic causes through Rust's standard
  error chain. The HTTP adapter consumes it while retaining existing wire
  codes and response shapes. No shared custom Result type was introduced.
- `make backend-test` passed on macOS with Cargo 1.100.0: formatting, Clippy
  with warnings denied and all 22 tests. That is the original 16 tests plus
  four shared failure tests and two HTTP projection tests. Private causes
  remain inspectable as typed errors and are absent from public formatting
  and actual HTTP JSON responses.
- After the workspace migration, `make backend-run` served on temporary
  loopback address `127.0.0.1:52457`. Local HTTP checks read health, submitted
  Alice's 42, read it at rank 1 and received the existing 404 JSON envelope
  for a missing board. The owned server was stopped afterward.
- Not done: module extraction, shared HTTP/runtime infrastructure, clocks/IDs,
  durable storage, authentication, production policies or generator integration.
  Leaderboard logic and memory storage are still together in the server.
  No generated starter, mobile acceptance or full game CI is claimed for
  this backend-only slice. [The learning note](../notes/backend-foundation.md)
  explains how the current code fits the chosen conventions.

## Backend wall clock (2026-12-04)

- Added the small `shared::clock` leaf: a `Clock` interface returning
  `SystemTime`, a real `SystemClock` and an explicitly controlled `ManualClock`.
  Manual reads stay fixed until set; the owner may move time forward or
  backward, including before the Unix epoch. Shared clocks synchronize reads
  and updates without runtime dependencies. See [the contract](../contracts/behavior/backend-clock.md).
- `make backend-test` passed on macOS with Cargo 1.100.0: formatting, Clippy
  with warnings denied and all 26 tests. Four new deterministic tests cover
  supplied-value preservation, before-epoch/subsecond time, sample expiry
  boundaries and backward movement, independent clocks and cross-thread
  visibility. No tests sleep or change the host clock.
- Ran `cargo run --locked --manifest-path backend/rust/Cargo.toml -p
  blueprints-shared --example clock` successfully. It reads the real system
  adapter and exercises an injected manual clock at an exact sample expiry
  boundary and after rewind. No network listener or persisted state is used.
- This slice changes no dependency versions, server composition, HTTP behavior
  or game files. It uses the previously selected standard-library-only shared
  crate. The concrete consumer is an executable example; no live session or
  service operation uses this clock yet. See [the learning note](../notes/backend-clock.md).
- Not provided: timestamp wire/storage formats, monotonic measurement,
  timers/scheduling, clock-skew policy, authentication, or trusted client time.
  No server socket, generated-copy, game CI or mobile run is claimed for this slice.

## Shared HTTP failure responses (2026-12-04)

- Extracted the server's HTTP response adapter into the separate
  `blueprints-http` workspace crate. The server now imports it; business
  error conversion remains in the server. Core shared failures and clocks
  still have no external dependencies. See [the contract](../contracts/behavior/backend-http.md)
  and [learning note](../notes/backend-http.md).
- Category/status mapping and explicit transport statuses produce the same
  public error envelope as before. Private diagnostic causes are excluded;
  a developer-selected successful error status now fails immediately as a
  programming defect. No existing route passes such a status.
- `make backend-test` passed on macOS with Cargo 1.100.0: formatting, Clippy
  with warnings denied and all 29 tests. Two existing HTTP projection tests
  moved from the server to the HTTP crate, with three added tests covering
  explicit statuses, escaped public copy and the invalid-status guard.
  All existing local API and clock tests pass.
- Started the owned server using `make backend-run` with loopback port zero,
  yielding `127.0.0.1:49379`. Local HTTP requests observed health, successful
  score submission and player lookup, plus the existing 400 invalid-JSON,
  404 missing-board and 405 method-not-allowed status/code/message envelopes.
  The owned process was stopped afterward.
- Cargo.lock adds only the local HTTP crate and its dependency edges; registry
  versions/checksums are unchanged. No GDScript, generator or device files
  were changed by this slice. No full game CI, generated-copy or mobile run
  is claimed.
- Shared HTTP/runtime milestone 2 is now in progress. Request admission,
  request IDs, logging, authentication and runtime lifecycle remain separate
  work; this slice claims only reusable failure/status/JSON response mapping.

## Bounded JSON admission (2026-12-05)

- Added `read_json<T>` and endpoint-owned `JsonBodyPolicy` to the shared HTTP
  crate. The helper applies an explicit byte limit, uses typed JSON decoding,
  and maps media/size/read/decode failures to the existing public envelopes.
  The server's score endpoint consumes it with its original DTO, 1 KiB bound
  and copy. Path/query decoding and business validation remain with the server.
- Recognized extractor failures are retained through `ApiError::with_cause`
  as private diagnostics. Neither parser input nor dependency text is used
  in public messages. See [the contract](../contracts/behavior/backend-http.md)
  and [learning note](../notes/backend-json.md).
- `make backend-test` passed on macOS with Cargo 1.100.0: formatting, Clippy
  with warnings denied and all 35 tests. Five reader tests cover DTO policy,
  JSON media types, exact size/UTF-8, streamed bodies and private read errors.
  A sixth test checks the real score route's inclusive limit and unchanged
  stored score after an excessive replacement.
- Started an owned local server with port zero, yielding `127.0.0.1:54779`.
  HTTP admitted a 1,024-byte Alice/42 request and refused a 1,025-byte Alice/99
  request with the existing 413 body. Player lookup retained 42. Malformed
  JSON and text/plain requests returned the existing 400/415 envelopes. The
  owned process was stopped afterward.
- Only local dependency edges changed in Cargo.lock: HTTP now uses Serde
  directly and futures-util for streamed-body tests. Those registry packages
  already existed; all versions/checksums are retained. No core shared,
  game or generator behavior changed in this slice. No full game CI,
  generated-copy or mobile run is claimed.
- Shared path/query admission, request IDs, logging and runtime lifecycle
  remain planned. HTTP framing is still server-owned; decoder stream tests
  do not establish arbitrary network-framing guarantees.

## Shared path and query admission (2026-12-05)

- Added `read_path<T>` and `read_query<T>` to the HTTP crate and integrated
  them into score submission, top-list and player lookup handlers. Endpoints
  still own DTOs, defaults, public messages, identifier rules and the inclusive
  1–100 query range. Recognized extractor failures retain private causes.
  See [the contract](../contracts/behavior/backend-http.md) and
  [learning note](../notes/backend-parameters.md).
- Invalid captured values/UTF-8 use the existing 400 `invalid_path` message.
  Missing route metadata and incompatible capture/type configuration use a
  generic 500 `http.path_configuration`. Those cases are server defects;
  they are exercised by an intentionally misconfigured test route, not a
  new feature route. Query decoding still uses the existing 400 envelope.
- `make backend-test` passed on macOS with Cargo 1.100.0: formatting, Clippy
  with warnings denied and all 41 tests. Five new helper tests cover scalar/
  tuple captures, percent decoding, private input/configuration failures,
  query defaults and DTO strictness. One new server regression checks exact
  messages, path-before-query precedence and preserved scores after refusal.
- The owned local server ran at `127.0.0.1:55358`. HTTP accepted Alice's 42,
  listed it with `limit=1` and returned her rank. Both `limit=abc` and
  `limit=101` returned the unchanged query error. Invalid path UTF-8 with
  an invalid query returned the path error first. The server was stopped
  after the check.
- Cargo.lock adds only the existing Tower dependency as a test edge of the
  HTTP crate; no registry versions/checksums changed. No game/generator files
  or core shared APIs changed. No full game CI, generated-copy or mobile run
  is claimed. Request IDs, URL-length policy, logging and runtime lifecycle
  remain planned.

## Server-owned request correlation (2026-12-05)

- Added typed `RequestId`, the fallible `RequestIdSource` and router-level
  correlation middleware to the HTTP crate. The server selects its random
  source at composition. Requests get newly generated 128-bit metadata,
  displayed as 32 lowercase hex characters. Incoming request-ID headers and
  typed metadata are replaced; responses receive that same assigned ID.
  See [the contract](../contracts/behavior/backend-http.md#request-correlation)
  and [learning note](../notes/backend-request-ids.md).
- Normal success, validation-error and route/method-fallback responses carry
  the header and typed response extension. Source failure stops downstream
  handling and returns a public error without a request-ID header or fallback
  ID; underlying source details remain private. This has no authentication
  or idempotency meaning and introduces no request logger.
- `make backend-test` passed on macOS with Cargo 1.100.0: formatting, Clippy
  with warnings denied and all 49 tests. Seven new HTTP tests check formatting,
  per-request assignment, duplicate/non-text inbound headers, metadata,
  fallbacks, downstream replacement, generation failure, concurrent isolation
  and OS-source output shape. One new server regression checks the selected
  middleware; existing API tests now also assert response correlation metadata.
- Local HTTP checks ran on the owned temporary address `127.0.0.1:56992`.
  Health, score submission and player lookup, plus 400 invalid JSON and
  404/405 fallback errors, returned well-formed server-issued IDs with their
  existing JSON bodies. Duplicate client headers were replaced. The owned
  server was stopped after the check.
- Cargo.lock adds getrandom 0.4.3, cfg-if 1.0.5 and r-efi 6.0.0. Existing
  registry versions/checksums are retained. The new dependency belongs to
  the HTTP adapter; core shared failures and clocks remain standard-library-only.
  No game/generator files were changed; no full game CI, generated-copy or
  mobile run is claimed.
- Logging, trusted upstream trace propagation, generic business identifiers,
  runtime deadlines, durable history and authentication remain planned.
  Pre-router protocol failures, interrupted requests and response-body delivery
  completion are outside this correlation middleware's guarantees.

## Tooling

| Piece | Status |
| --- | --- |
| Registry and addon linking | Implemented |
| Generator CLI | `list`, `check` and `init` implemented, with `--with` for optional modules |
| Generated-copy acceptance | Implemented, release path included; device runs when a simulator or emulator is supplied |
| `make ci` | Lint, registry check, generator tests, Rust backend checks, every project's tests, acceptance |
| iOS and Android export presets | In every blueprint, with placeholder identity |
| iOS simulator smoke script | Run for the generated copy of every blueprint; Intel build under Rosetta on iOS 18 |
| Android emulator smoke script | Run for the generated copy of every blueprint on the AVD `Automation_Blueprints`; see evidence |
| Kits | One, `levels`, shared by block-topple, crate-push, tower-defence and circuit-racer |
| Rust backend | Shared failures, clocks, HTTP admission/responses/request correlation and local in-memory leaderboard service tested on macOS; module extraction, game client, persistence and deployment remain planned |
