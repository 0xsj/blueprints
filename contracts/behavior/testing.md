# Testing

Status: implemented in `foundation/addons/testing`. Its pass and failure paths
were exercised under Godot 4.5.1 on 2026-11-24; not yet run under the pinned
4.7.2.

## Discovery

The runner loads every file named `test_*.gd` that sits in or below a
directory named `tests`, under `res://addons` and `res://tests`. Linked addon
directories are included. Files are run in path order.

A test file extends `TestCase`. Every method whose name starts with `test_`
runs on a fresh instance.

## Result

- A test fails when any `check`, `check_eq` or `check_near` fails, or when it
  makes no checks at all.
- `check_eq` requires the same type as well as an equal value.
- A file that cannot be loaded, or does not extend `TestCase`, counts as a
  failure.
- The runner exits 0 only when at least one test ran and none failed.
- `make test` also fails the run when the engine log contains an `ERROR:` or
  `SCRIPT ERROR:` line.

## Limits

- GDScript has no exceptions. A runtime error ends that test method early; the
  runner itself only sees the checks made before it. The log check in
  `make test` is what catches these, so run tests through `make test`.
- Tests run without a scene tree. There is no support yet for scenes, frames,
  signals over time, or rendering.
