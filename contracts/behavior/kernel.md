# Kernel

Status: implemented in `foundation/addons/kernel`. Checked by its tests under
Godot 4.5.1 on 2026-11-24; not yet run under the pinned 4.7.2.

The kernel has no dependencies and never touches the scene tree, files, input
or the wall clock.

## Outcome

An `Outcome` is either a success with a value or a failure with a code.

- `Outcome.success(value)` is ok; its code is empty.
- `Outcome.failure(code, message, details)` is a failure; its value is null.
  An empty code becomes `unknown`.
- `value_or(fallback)` returns the fallback for a failure.
- Details are copied on the way in and on the way out. Later changes to the
  caller's dictionary, or to a returned copy, do not change the outcome.

Codes are stable identifiers for callers to branch on. Messages are for
people and may change.

## SeededRng

A `SeededRng` is a PCG32 (XSH-RR, 64-bit state, 32-bit output) stream
implemented in this repository.

- The same seed and stream always produce the same sequence. Seed 42 with
  stream 54 produces the PCG reference outputs recorded in the addon's
  `tests/fixtures/pcg32_vectors.json`.
- Different stream values with the same seed give different sequences.
- `next_u32` returns 0…4294967295. `next_float` returns 0 up to, not
  including, 1.
- `range_int(low, high)` is inclusive at both ends and unbiased. It returns
  `low` when `high` is not greater. A span wider than 4294967296 values is
  narrowed to that many.
- `chance(p)` always draws exactly one value. A probability at or below 0, or
  not finite, is never true; at or above 1 is always true.
- `pick` returns null for an empty array and draws nothing.
- `shuffle` reorders in place and keeps every element exactly once.
- `snapshot` returns the stream position as decimal strings, which survive
  JSON. `restore` resumes exactly from a snapshot. It refuses anything that is
  not a snapshot (wrong types, non-integers, out-of-range values, leading
  zeros, an even increment) and leaves the stream unchanged.

The number of draws an operation makes is part of its behavior: changing it
changes every later value in the stream.

## SimClock

A `SimClock` turns frame time into a count of fixed ticks for its owner to run.

- The default is 30 ticks per second. A rate outside 1…240 uses the default.
- `advance(elapsed)` returns the ticks to run now and adds them to `tick`.
- Zero, negative and non-finite elapsed time does nothing. So does a paused
  clock.
- At most 0.1 s of elapsed time is admitted per call; the rest is discarded.
- `speed` scales admitted time. It is clamped to 0…8; a non-finite speed
  becomes 1.
- At most 16 ticks run per call by default (minimum 1). Ticks owed beyond the
  limit are dropped, not carried over.
- `interpolation` is the fraction of the next tick already accumulated, from
  0 to below 1.
- `reset_baseline` forgets the partial tick, for returning from the
  background.

The clock does not run rules, schedule frames or measure time itself.
