# Blueprints development

Follow [Architecture](ARCHITECTURE.md). The shared mobile device rules in
[the parent AGENTS.md](../AGENTS.md) apply to every simulator, emulator and
device run from this repository.

## Boundaries

- This repository is standalone. Do not import, link or copy modules from
  Mobile Foundry, Desktop Foundry or Bento. Reimplementing an idea is fine.
- Respect the layer rules: foundation, then kits, then blueprints. Register
  every addon and its `requires` in `blueprints.starters.json`, then run
  `make link`.
- Create a kit only when a second blueprint needs the same code.
- An optional feature is a module under `modules/addons`, registered with
  layer `module` and listed under `options` by each blueprint that offers
  it. It joins a game through an `app_plugin.gd`; no game or foundation
  code may name it.
- Keep game rules in `RefCounted` classes with no scene, input, file or clock
  access. Use `SimClock` for time, `SeededRng` for randomness and `Outcome`
  for expected failures. Never use Godot's global random functions in rules.
- Check values that arrive from players, data files and saves at the boundary.

## Slices

Build in reviewable slices. Each slice updates the behavior contract in
`contracts/behavior`, adds tests inside the addon, and updates
[readiness](docs/READINESS.md). Describe planned behavior as planned.

A change to a blueprint's scene or HUD is covered by its
`tests/test_scene.gd`, which plays the real scene through its own signals
with `SceneHarness`. Add to it for a new screen or control.

A blueprint is ready only when a generated copy builds and runs on iOS and
Android outside this checkout. A passing catalog or headless test run is not
that evidence.

## Verification

- Run `make format`, `make lint` and `make test` after changing GDScript.
  Tests need the pinned Godot version; when using `ALLOW_ENGINE_MISMATCH=1`,
  say which version actually ran.
- Run `make check` after changing the registry or any `addons/` directory.
- Commit the `.uid` files Godot writes beside scripts. Do not commit `.godot/`.
- Models, textures and audio go through Git LFS; `make check` warns when it
  is missing.
- Run `make cli-test` after changing `cli/`, and `make acceptance` after
  changing the generator, a blueprint's files or anything copied into
  generated projects. `make ci` runs everything.
- When a blueprint gains files that a generated project must not contain, or
  identity lines the generator must rewrite, update `cli/src/generate.ts`, its
  tests and [the generator contract](contracts/behavior/generator.md) together.
- Do not repeat engine runs for prose-only changes.
