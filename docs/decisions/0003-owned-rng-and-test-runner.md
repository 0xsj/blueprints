# 0003: Own random stream and test runner

Date: 2026-11-24. Status: accepted.

## Decision

- Game rules draw randomness from `SeededRng`, a PCG32 implementation in the
  kernel, not from Godot's random functions.
- Tests use a small runner in the `testing` addon, not a third-party
  framework.

## Why

A written-down algorithm can be reproduced exactly by a Rust server and does
not depend on engine internals staying the same between versions. The
implementation matches the PCG reference outputs for seed 42, stream 54.

The runner is about a hundred lines, has no dependency to keep compatible
with the pinned engine, and is copied into generated games with the addons.

## Consequences

- GDScript integers are signed 64-bit. The implementation relies on
  multiplication wrapping and uses an explicit zero-filling right shift.
- Saved stream positions are decimal strings, because JSON numbers cannot
  hold every 64-bit value.
- The runner has no scene, frame or signal support. Revisit adopting GUT or
  gdUnit4 when scene-level tests are needed.
