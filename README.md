# Blueprints

Blueprints is a set of starting points for 3D mobile games built with Godot.
Each blueprint is a complete, playable game of one archetype, assembled from
shared addons. A generator will copy a blueprint and the addons it uses into a
new, independent project.

The approach follows Mobile Foundry and Bento: written behavior contracts,
expected failures as values, a catalog that exercises every shared piece, an
explicit registry, and readiness claimed only from a generated game that runs
on its own. No code is shared with those repositories.

## Current state

The foundation addons, a catalog that demonstrates them, the generator, three
kits and seventeen blueprints, `placement-builder`, `crisis-map`,
`board-heroes`, `aquarium`, `dungeon-run`, `lane-runner`, `block-topple`,
`crate-push`, `tower-defence`, `arena-survivor`, `deck-delve`,
`circuit-racer`, `merge-board`, `branching-tale`, `beat-lanes`,
`relic-crawl` and `realm-walk`, exist, all played with
the phone held sideways. Generated copies of all seventeen have built and run on an Android emulator and, in one layout or
another, an iOS simulator; none has run on a phone. A local Rust leaderboard
service now runs independently; no game connects to it yet. See [the backend
guide](backend/README.md).
[Readiness](docs/READINESS.md) tracks every piece and the [roadmap](docs/ROADMAP.md)
lists what comes next.

## Layout

```text
blueprints/
  foundation/addons/   addons every blueprint uses
  kits/addons/         addons some blueprints share
  modules/addons/      optional addons a generated game can ask for
  blueprints/          one complete Godot project per game archetype
  catalog/             Godot project that exercises every addon
  contracts/behavior/  what each addon and blueprint promises
  assets/              source models and audio, exports and manifests
  backend/rust/        optional online services
  cli/                 generator: list, init, check
  infra/               export presets and test drivers
  docs/                readiness and decisions
  notes/               learning notes
  scripts/             repository tooling
  blueprints.starters.json   registry of addons and projects
```

[Architecture](ARCHITECTURE.md) explains the layers and rules.

## Generate a game

```sh
bin/blueprints list
bin/blueprints init island-town --output ~/games
```

The new directory is an independent Godot project with its own README. See
[the CLI guide](cli/README.md) for options.

## Requirements

- Godot 4.7.2, the version in `.godot-version`, with its export templates.
  Commands refuse another version unless `ALLOW_ENGINE_MISMATCH=1` is set.
- Python 3.9 or newer for repository scripts.
- Node 24 or newer for the generator, and pnpm for its development tools.
- gdtoolkit (`uv tool install gdtoolkit`) for `make lint` and `make format`.
- Git LFS, enabled in the clone with `git lfs install --local`, before
  committing any model, texture or audio file.
- For Android exports: JDK 17, Android build-tools 36.1.0, platform 36 and
  NDK 29.0.14206865, with both paths set in Godot's editor settings.

The commands look for Godot at `/Applications/Godot_<version>.app` first, so
the pinned version can sit beside another install, then for `godot` on
`PATH`, then `/Applications/Godot.app`. Set `GODOT=/path/to/godot` to
override.

## Commands

```sh
make link     # create or repair addon links in registered projects
make check    # check the registry, links and local tools
make test     # run headless tests for the catalog
make run      # open the catalog in a window
make test PROJECT=blueprints/placement-builder
make run PROJECT=blueprints/placement-builder
make lint     # check GDScript formatting and lint rules
make format   # rewrite GDScript in the standard format
make ci       # all of the above, the generator's tests and a generated copy
```

Addons have one source directory each. Registered projects reach them through
relative symbolic links in their own `addons/` directory, created by
`make link` from the registry.
