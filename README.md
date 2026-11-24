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

The repository skeleton, the `kernel` and `testing` foundation addons, and a
placeholder catalog exist. No blueprint, kit, generator or backend exists yet.
[Readiness](docs/READINESS.md) tracks every piece.

## Layout

```text
blueprints/
  foundation/addons/   addons every blueprint uses
  kits/addons/         addons some blueprints share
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

## Requirements

- Godot 4.7.2, the version in `.godot-version`. Commands refuse another
  version unless `ALLOW_ENGINE_MISMATCH=1` is set.
- Python 3.9 or newer for repository scripts.
- Git LFS before committing any model, texture or audio file.

Set `GODOT=/path/to/godot` if the editor is neither on `PATH` nor at
`/Applications/Godot.app`.

## Commands

```sh
make link     # create or repair addon links in registered projects
make check    # check the registry, links and local tools
make test     # run headless tests for the catalog
make run      # open the catalog in a window
```

Addons have one source directory each. Registered projects reach them through
relative symbolic links in their own `addons/` directory, created by
`make link` from the registry.
