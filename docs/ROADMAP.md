# Roadmap

Last updated 2026-12-01. [Readiness](READINESS.md) records what is actually
built and observed; this page is the plan.

## The goal

You can run one command, get an independent Godot project for a chosen
archetype, and start making your game in it. That project already has menus,
settings, saving, audio, a touch camera, tests, and working iOS and Android
exports, and it does not depend on this repository.

Milestones 1 to 4 reach that goal for one blueprint. Milestone 5 proves the
shared parts are general. Milestones 6 and 7 widen the set.

Sizes are relative: S is one sitting, M is a few, L is many.

## Done

- Repository skeleton, registry and addon linking.
- Foundation addons: `kernel`, `testing`, `camera`.
- `placement-builder` playable in the checkout, with rules tests.
- Debug Android APK and iOS Xcode project export.
- Foundation addons `data`, `save`, `shell`, `feel`, `look` and the first
  part of `ui`, adopted by the placement builder.
- Generator `list`, `check` and `init`, and generated-copy acceptance without
  device runs (milestone 2, first three slices).

## Milestone 1: run on real targets

Nothing has run on a phone or simulator yet, so every later claim rests on
this.

| Slice | Size | Done when |
| --- | --- | --- |
| iOS simulator run | S | Done: both blueprints and their generated copies launch in a disposable iOS 18.5 simulator (Intel build under Rosetta) |
| Android emulator run | S | Done for the checkout, at 60 frames a second once the emulator uses hardware Vulkan; shadows are still missing there, and the generated copy has not run there yet |
| Physical device pass | M | Pinch, twist and tap behave on one iPhone and one Android phone; frame time is recorded on each. Prepared: [the procedure](PHONE_PASS.md) and a frame meter in debug builds. It needs a person and two phones |
| Quality tiers | M | Built in the `look` addon and switchable at run time; the values still need checking against the device pass |

## Milestone 2: the generator

"Ready" means a generated copy works outside this checkout, so nothing can be
ready until this exists.

| Slice | Size | Done when |
| --- | --- | --- |
| `list` and `check` | S | Done |
| `init` | M | Done. The copy has the blueprint's icon, drawn from its models, and `make icon` to draw its own |
| Generated-copy acceptance | M | Done for tests, lint and Android export; the smoke runs on both platforms wait on milestone 1 |
| First ready blueprint | S | The acceptance passes for `placement-builder` and readiness says so |

## Milestone 3: the foundation every game needs

Each addon gets a contract, tests, a catalog screen, and is adopted by
`placement-builder` in the same slice.

| Slice | Size | Done when |
| --- | --- | --- |
| `save` | M | Done |
| `shell` | M | Done; backgrounding and the back action were seen on the Android emulator, not yet on a phone |
| `ui` | M | Done: theme, safe areas, HUD parts and a sheet for choices and lists, used by every blueprint. A text size setting, up to a fifth larger, since 2026-11-27 |
| `feel` | M | Done with synthesised placeholder sounds, and placeholder music since 2026-11-30; nobody has yet heard or felt it on a device |
| `look` | M | Done; the tier guess is untested on real phones |
| `data` | S | Done |

## Milestone 4: one blueprint at shipping quality

| Slice | Size | Done when |
| --- | --- | --- |
| Asset pipeline | M | Done: a Blender script builds eleven models, exported as glTF, with manifests; the blueprint uses them |
| Visual pass | M | Done: sculpted terrain, water, sky and haze, swaying trees, smoke, a typeface and model pictures in the interface |
| Game feel pass | M | Placement, scoring and pack choices have animation, sound and haptics. The dungeon run had its own on 2026-11-25: blows, hit flashes, damage numbers, dust, a shield dome, a heal ring and a jolt of the picture. The crisis map had its own the same day: sparks, an alarm ring, steam, ash, falling water, crews dropping in, scorching ground and a jolt for a lost town. The board game had its own on 2026-11-26: coins flying for rent, tax and lap money, dust for landings, purchases and sales, sparkles for upgrades and events, a shield dome, a power ring, ash and a jolt for a player going out, and confetti for the winner. The aquarium had its own the same day: arrivals splashing in, bubbles for creatures leaving, falling ill, recovering and growing up, badges that swell, tanks dropping onto their plinths, and coins rising from the tanks as takings come in. Every blueprint has now had one; none has been judged on a phone |
| First-run experience | S | Built for all five games on 2026-11-25: tips that point at what to tap, told once and in order. Whether a new player can in fact learn each game from them waits on a person who has not seen it |
| Balance pass | S | Thresholds and bonuses tuned against recorded automatic and human runs. The automatic half exists since 2026-11-26: `make balance` plays seeded games of any blueprint and prints a table, and fifty games of each are recorded in [docs/balance](balance/README.md) with what they showed. Nothing has been tuned from them, and there are no human runs |
| Release builds | M | The path is built into every generated project and proved with a throwaway key: versioning, a signed Android release that ran on the emulator, an iOS release project, and a releasing guide. Still to do, and needing your accounts and keys: a real signing key, an upload to Google Play (the app bundle is built by `make export-android-bundle` since 2026-11-27), an archive from Xcode, and an install on phones. Icons were drawn from each game's models on 2026-11-27 |

## Milestone 5: a second blueprint

`crisis-map` exercises what the first does not: a running simulation clock,
scenario data and upgrade trees.

| Slice | Size | Done when |
| --- | --- | --- |
| Crisis-map rules | M | Done: hex map, scenario content, fire simulation, saving, 34 tests |
| Crisis-map scene | L | Done: hex board with models, flames and smoke, region actions, speed controls, upgrades, saving, on the shared shell, feel and look addons |
| `modifiers` | M | Done as a foundation addon, used by crisis-map's upgrades and events. Placement-builder's adjacency bonuses are counts of neighbours, not changes to a number, so they stay as they are |
| Shared wiring | S | Done: what both scene scripts repeated (launch options, standard settings, saving, camera framing) is now the `app` addon and a camera helper |
| First kits | M | Still none. With five games to compare, what they repeated was pulled out on 2026-11-25, and all of it was needed by games of any kind, so it went into the foundation: the event feed (kernel), repainting a model's tinted surfaces (look), and HUD parts and the sheet (ui). The hex map stays in the crisis map until a second game wants one. The feel passes repeated three more things, pulled out the same way on 2026-11-26: the jolt of the picture (feel), a burst that can be seen from far off (look), and the count of what a view has shown (kernel) |
| Second ready blueprint | M | Done: generated copies of both blueprints built and ran on an iOS simulator and an Android emulator. A phone run is still to come |
| Board-heroes rules | M | Done: board content, turns, rent, upgrades, forced sales, four power kinds, a computer player, saving; 88 tests in the project; balanced over 1,200 simulated games |
| Board-heroes scene | L | Done: a 3D board laid out from the content, pieces and dice that move, a hero picker, turn HUD, computer seats and saving, on the shared addons |

## Milestone 6: optional modules

The backend has its own [construction milestones](../backend/ROADMAP.md),
starting with shared foundations and then authentication and leaderboards.
Further game services will be selected through concrete use cases.

| Slice | Size | Done when |
| --- | --- | --- |
| Registry options | M | Done: a blueprint lists the modules it offers, and `init --with` takes those and refuses any other |
| Product hooks | M | Analytics done as the first module: off until the player agrees, a file on the device as its only sink, no vendor code. Purchases and rewarded adverts were added on 2026-11-25 as the `store` module, on a seam in the app addon, with a stand-in that works in debug builds only and the aquarium as its first user. A Restore purchases button, shown in the settings of any game that sells something once, followed on 2026-11-26. A real shop and advert network are yours to wrap: they need accounts and their makers' plugins |
| Rust backend | L | Local leaderboard service and the first shared failure foundation built on 2026-12-03. Construction proceeds shared-first, then domain/application/ports/adapters modules; the leaderboard has not yet been extracted. Run with `make backend-run`; see [backend architecture](../backend/ARCHITECTURE.md). Game integration, cloud saves, generated services and production decisions remain planned. The service will join games through the existing `GameApp.bests` signal and optional plugins |

## Milestone 7: the remaining blueprints

`board-heroes`, `aquarium` and `dungeon-run`, each following the path of
milestone 5: rules and scene, kits extracted as they are shared, then
generated-copy acceptance. `board-heroes` and `aquarium` are done by the
simulator bar, and so is `dungeon-run`. All five archetypes now exist.

Every blueprint is played in landscape, a change made on 2026-11-25 after
the first four had been built portrait. All five have since run in
landscape on the iOS simulator and the Android emulator. Still owed from
that change: a look at each on a phone with a notch, held both ways round.

What comes next is no longer another blueprint. In rough order of what it
unblocks: [the phone pass](PHONE_PASS.md) (milestone 1) with a person
playing each game, since every balance and pace question is waiting on
that; then milestone 4's
remaining slices for whichever game is picked to ship first; then kits,
now that five games can show what they really share.

The aquarium's pace was reset by simulation on 2026-11-25, after it had
only been tried by a keeper acting every second: creatures now want feeding
every few minutes, not every minute, and time away pays a quarter of what
play would. Whether that is the game wanted is still for a person to decide
by playing. Online play for the board game is decided once its
offline version has been played by people.

## Milestone 8: more archetypes

Decided on 2026-12-01: the set grows past the first five, one archetype at
a time, in this order. Each follows the path of milestone 5, and each is
the chance to find out what the shared addons still lack.

| Archetype | Status |
| --- | --- |
| Endless runner (`lane-runner`) | Rules, scene, tests, Spanish and an automatic pilot built on 2026-12-01, with figures made of plain shapes; a bank, four upgrades and moving limbs followed the same day. See readiness for what has run where. Still to come: models, and a person playing it |
| Physics puzzle (`block-topple`) | Rules, scene, twelve levels, tests, Spanish and a search for solutions built on 2026-12-01, with blocks moved by the engine's physics (Jolt). See readiness for what has run where. Still to come: a person playing it, levels put in order by someone who has, and more than one kind of ball |
| Level-based grid puzzle (`crate-push`) | Rules, a solver, twelve levels, scene, tests and Spanish built on 2026-12-01, and with it the first kit, `levels`, shared with block topple. See readiness for what has run where. Still to come: a person playing it, harder levels, hints |
| Tower defence (`tower-defence`) | Rules, a pilot, five levels, three towers with upgrades, four enemies, scene, tests and Spanish built on 2026-12-01, on the `levels` kit. See readiness for what has run where. Still to come: a person playing it, projectiles that travel, more than one path |
| Twin-stick or auto-shooter survivor (`arena-survivor`) | An auto-shooter: rules, a pilot, three weapons of five levels, four passives, four enemies, scene, tests and Spanish built on 2026-12-01. See readiness for what has run where. Still to come: a person playing it, enemies that crowd, something kept between runs, a second stick for aiming |
| Deck-builder roguelike (`deck-delve`) | Rules, a pilot, sixteen cards, seven enemies, a run of nine stages that can be saved and continued, scene, tests and Spanish built on 2026-12-01. See readiness for what has run where. Still to come: a person playing it, a choice of path, enemies acting one by one, something kept between runs |
| Racing (`circuit-racer`) | Rules, a driver for the rivals, four tracks, scene, tests and Spanish built on 2026-12-01, on the `levels` kit, with handling of its own and not the engine's physics. See readiness for what has run where. Still to come: a person driving it, sliding, an engine note, finer steering than all or nothing |
| Merge game (`merge-board`) | Rules, a pilot, two chains of eight, energy that comes back with time away, orders, levels, scene, tests and Spanish built on 2026-12-01. See readiness for what has run where. Still to come: a person playing it, pictures for the things, crates on the board, something said on coming back |
| Narrative choice game (`branching-tale`) | Rules, an explorer that reads the story every way, a story of twenty passages and six endings, scene, tests and Spanish built on 2026-12-02. See readiness for what has run where. A list of the endings found followed on 2026-12-03. Still to come: a reader who is not its author, a longer story |
| Rhythm game (`beat-lanes`) | Rules, three songs charted in the data, music made from the chart, scene, tests and Spanish built on 2026-12-02. See readiness for what has run where. Held notes, a tap timing setting and a silent run of the music against its own clock followed the same day. Still to come: the music heard by a person, allowance for sound heard late |
| Open-world role-playing game, seen from behind the character (`realm-walk`) | Rules, a pilot, an island streamed in squares, nine quests from four people, nine camps, gathering, scene, tests and Spanish built on 2026-12-03, and with it the second kit, `gear`, shared with the relic crawl. See readiness for what has run where. The fight rules it shared with the relic crawl became the third kit, `fight`, the same day. Still to come: a person playing it, a map, more than one island's worth of things to do |
| Hack and slash action role-playing game, seen from above (`relic-crawl`) | Rules, a pilot, five floors laid out by chance, five enemies, gear with random stats, a bag, a hero saved between floors, scene, tests and Spanish built on 2026-12-03. See readiness for what has run where. Still to come: a person playing it, a use for gold, classes and more skills, floors with more than a chain of rooms |

What the runner already showed: a game steered by swipes needs no camera
addon, and its swipe reader lives in the game until a second one wants it.

## Ongoing

- `make ci` runs lint, the registry check, the generator's tests, Rust backend
  checks, every project's tests and the generated-copy acceptance. Keep it complete.
- Every blueprint's tests include `tests/test_scene.gd`, which plays the
  real scene from the menu to the end of a game. A change to a scene or a
  HUD is not done until that still passes, and a new screen or control gets
  a test there.
- [The procedure for moving to a new Godot version](UPGRADING_GODOT.md) is
  written and untried. Correct it the first time it is used.
- [Learning notes](../notes/README.md) were written by subject on
  2026-11-25, after most of the work. Add to them as things are learned,
  while they are still fresh.
