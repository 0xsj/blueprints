# Backend handoff

Update, 2026-12-03: the owner deferred the production decisions below and
asked for a runnable local service first. See [decision 0004](../docs/decisions/0004-local-backend-first.md)
and [the backend README](README.md) for the current implementation. The
original handoff below remains the integration plan, not a current status
report.

The owner subsequently chose shared-foundation-first construction using
domain/application/ports/adapters conventions. The first shared failure slice
is implemented; module extraction remains planned. See [backend architecture](ARCHITECTURE.md)
and [decision 0005](../docs/decisions/0005-backend-foundation-and-module-conventions.md).

Written on 2026-12-03 for whoever takes on the Rust backend. Nothing in this
directory is built. This page says what the backend is for, what in the
repository it must fit, what is already decided, what is not, and an order
to build it in. Read [AGENTS.md](../AGENTS.md) and
[ARCHITECTURE.md](../ARCHITECTURE.md) first; they bind this work as they
bind everything else here.

## What it is for

The roadmap's line (milestone 6): leaderboards and cloud saves as a
generated, optional service. Online play for the board game is a possible
third use and is **not decided**: the roadmap says it is decided once the
offline version has been played by people. Do not build it.

Three things are fixed and are not yours to reopen:

- **Optional.** No blueprint may need a backend to be a complete game. A
  game with the backend unreachable, switched off or never deployed must
  play exactly as it does today.
- **Standalone.** Do not import, link or copy modules from Mobile Foundry,
  Desktop Foundry or Bento. Reimplementing an idea is fine.
- **Rust**, for the service. The game side stays GDScript.

## What already exists to build on

Nothing server-shaped exists. The seams on the game side do, and the
backend should arrive through them, not beside them.

| Seam | Where | What it gives you |
| --- | --- | --- |
| A player's own bests | `foundation/addons/app/bests.gd`, `GameApp.record` in `game_app.gd`, [app contract](../contracts/behavior/app.md) "Bests" | `bests.beaten(id, value)` is emitted for every first result and every new best. It was added on 2026-11-26 as the part of a leaderboard that needs no server, with this signal left for a service to listen to. `bests.describe(id)` gives the title and whether higher is better |
| Saves | `foundation/addons/save/save_store.gd`, [save contract](../contracts/behavior/save.md) | Named slots holding dictionaries, versioned, with migrations, a backup and a quarantine for corrupt files. `GameApp.write_game` and `read_game` wrap it. A cloud save is a slot's contents sent somewhere |
| Plugins | `foundation/addons/app/app_plugin.gd`, app contract "Plugins" | An addon with an `app_plugin.gd` extending `AppPlugin` is attached to `GameApp` at start, before settings load, with no game code naming it. It can define settings and listen to `tracked`, `setting_changed` and `bests.beaten` |
| Modules | `modules/addons/analytics`, `modules/addons/store`; registry entries with `"layer": "module"` in `blueprints.starters.json`; each blueprint's `options` | How an optional feature is registered, offered by a blueprint, and asked for with `init --with`. Nothing may depend on a module |
| The generator | `cli/src/generate.ts`, [generator contract](../contracts/behavior/generator.md) | Copies a blueprint and its addon closure into an independent project. `--with` adds modules. It does not yet know about anything outside the Godot project |

Two existing modules are the models to copy the shape of:

- **`store`** shows a service seam done the way this repository wants it:
  `StoreBackend` is an abstract class a real service extends,
  `StandInBackend` pretends in debug builds only, and the tests run against
  the stand-in. A leaderboard client wants the same split, so that every
  headless test runs with no network.
- **`analytics`** shows consent: a setting that starts off, nothing noted
  until the player agrees, and a replaceable `sink`. Anything that leaves
  the device needs the same.

Seven blueprints call `bests` today and are the natural first users:
arena-survivor, board-heroes, crisis-map, deck-delve, lane-runner,
merge-board and placement-builder. Find the ids with
`grep -rn "bests.define" blueprints/*/game/main.gd`.

Toolchain on this machine: `cargo 1.100.0`. There is no Rust in the
repository, no `make` target for it, and `make ci` does not run it.

## Not decided: ask the owner before building on any of these

These change the design enough that guessing is expensive. Put the
answers in `docs/decisions/` as the next numbered record (0004 onward),
in the style of the three already there.

1. **Where it runs.** A single binary the game's owner hosts, or a
   managed platform? This decides the data store and how a generated
   project is deployed.
2. **Who a player is.** Anonymous device identity, platform sign-in (Game
   Center, Play Games) or accounts? Cloud saves across two devices need
   more than a device id; a leaderboard does not.
3. **How much cheating matters.** Scores arrive from a client that can be
   edited. Options run from accepting anything in range, through sanity
   bounds per board, to replaying a seeded run on the server. Several
   blueprints have deterministic rules and an automatic pilot, which makes
   replay possible; it is also the most work.
4. **Privacy.** What is stored, for how long, how a player asks for
   deletion, and what the consent wording is. Children may play some of
   these games.
5. **One service or one per game.** Is the backend generated into each
   project (`init --with leaderboard` writes a `backend/` beside the Godot
   project), or one shared service many games point at? The roadmap says
   "generated"; confirm what that means.
6. **Conflict rule for cloud saves.** Newest wins, furthest progress
   wins, or ask the player.

## A build order

Each step is a slice in this repository's sense: it updates a contract in
`contracts/behavior`, adds tests, updates [readiness](../docs/READINESS.md)
honestly, and leaves `make ci` passing. Describe planned behavior as
planned.

1. **Decisions.** Get answers to the questions above and write them down.
   No code.
2. **The game side first, against a stand-in.** A `leaderboard` module
   under `modules/addons/leaderboard`: an `app_plugin.gd` that defines a
   setting, off by default; listens to `bests.beaten`; queues results on
   the device while offline or not agreed to; and hands them to a
   `LeaderboardBackend` it does not know the insides of. Ship a stand-in
   backend that keeps a made-up board in memory, for debug builds and
   tests, as the store does. Register it, add it to the `options` of the
   seven blueprints above and to the catalog's `addons`, which is how a
   module's tests are run, and give it a `locale/es.po`. This is useful by
   itself and fixes the wire format before any server exists.
3. **The service.** A Rust crate in `backend/rust/` implementing what step
   2's backend needs: submit a result, read the top of a board, read a
   player's rank. Its own tests with `cargo test`. Add `make backend-test`
   and call it from `make ci`, behind a check that `cargo` is present so a
   machine without Rust says so plainly instead of failing obscurely.
4. **The real client.** A `LeaderboardBackend` that speaks HTTP to the
   service (`HTTPRequest`; nothing in the repository uses the network
   yet). Test it against the service started on a local port by the test
   run, never against anything on the internet.
5. **The generator.** Teach `init --with leaderboard` whatever step 1
   decided about generated services, with its tests and the generator
   contract updated together, as AGENTS.md requires.
6. **Showing a board.** A sheet in the shell or the module that lists a
   board. Every new screen is walked by the translation and fit tests in
   Spanish, a longer made-up language and the largest text.
7. **Cloud saves**, the same way: stand-in first, then service, then
   client. Start from one blueprint with a small save (deck-delve saves a
   run; branching-tale saves a reading and the endings found).

## Rules that will catch you out

- **Layers.** A module may depend only on foundation. No game, kit or
  foundation file may name a module. If the app addon needs a new seam for
  you, add the seam to the app addon and its contract, generically.
- **Rules have no clock, file or network.** Game rules are `RefCounted`
  with no scene, input, file or clock access. Network code lives in the
  module, never in a blueprint's `rules/`.
- **Check what arrives.** Values from players, files, saves and now the
  network are checked at the boundary. Expected failures are an `Outcome`,
  not an exception or a silent default.
- **Tests fail on engine errors.** The test runner treats any `ERROR:` or
  `SCRIPT ERROR:` line as a failure. A request that fails noisily in a
  headless run fails the build.
- **Headless tests have no real time.** `SceneHarness.play` steps
  `_process` by hand in tenths of a second. Anything that waits on a real
  response must be awaited explicitly in the test, or driven through an
  injected backend.
- **Secrets.** Keys, tokens and passwords are never written into a
  project, a generated project or a test. Read them from the environment
  and say which variable.
- **Privacy.** Do not send the owner's name, email or project details to
  any outside service while building or testing.
- **Devices.** Read the parent `../AGENTS.md`. Device and simulator runs
  go through `herelater/scripts/mobile-session.py`; never use `booted`, a
  preview simulator or a personal phone, and exit code 75 means wait, not
  bypass.
- **Commit only when asked.** This checkout is not committed as a matter
  of course.
- **Music is switched off** (`Feel.MUSIC_PLAYS`) until the owner says
  otherwise. Leave it.

## Working here

```sh
export NVM_DIR="$HOME/.nvm"; . "$NVM_DIR/nvm.sh"; nvm use 24   # the CLI needs Node 24
make format && make lint
make test PROJECT=catalog                   # runs every addon's tests, the modules' among them
make check                                  # after touching the registry or any addons/ directory
make link                                   # after registering an addon
make cli-test                               # after touching cli/
make acceptance BLUEPRINT=aquarium WITH=analytics,store WITH_BUNDLE=1
make ci                                     # everything; about 25 minutes
```

Godot 4.7.2 is pinned, at `/Applications/Godot_4.7.2.app`. Use absolute
paths in the shell on this machine; `cd` is wrapped and misbehaves.
Commands are cut off at two minutes, so run `make ci` in the background
and read its log.

## Done means

- A game generated without the module is byte-for-byte what it is today.
- A game generated with it plays fully with the service down, and says
  nothing alarming about it.
- Nothing leaves the device until the player has agreed, and the setting
  to agree is off by default.
- Every headless test passes with no network.
- The contract says what is promised, and readiness says what was
  actually run and where, including what was never tried.
