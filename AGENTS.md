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
- Keep game rules in `RefCounted` classes with no scene, input, file or clock
  access. Use `SimClock` for time, `SeededRng` for randomness and `Outcome`
  for expected failures. Never use Godot's global random functions in rules.
- Check values that arrive from players, data files and saves at the boundary.

## Slices

Build in reviewable slices. Each slice updates the behavior contract in
`contracts/behavior`, adds tests inside the addon, and updates
[readiness](docs/READINESS.md). Describe planned behavior as planned.

A blueprint is ready only when a generated copy builds and runs on iOS and
Android outside this checkout. A passing catalog or headless test run is not
that evidence.

## Verification

- Run `make test` after changing GDScript. It needs the pinned Godot version;
  when using `ALLOW_ENGINE_MISMATCH=1`, say which version actually ran.
- Run `make check` after changing the registry or any `addons/` directory.
- Commit the `.uid` files Godot writes beside scripts. Do not commit `.godot/`.
- Do not commit models, textures or audio until Git LFS is installed.
- Do not repeat engine runs for prose-only changes.
