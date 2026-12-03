# Modifiers

Status: implemented in `foundation/addons/modifiers`. Checked by headless
tests under Godot 4.7.2 on 2026-11-24, and by the crisis map rules, whose
upgrades and events are built on it.

`ModifierSet` holds changes to named numbers, each tagged with the source it
came from. A game keeps base values in its data and asks the set what a number
is worth now. It depends on the kernel for `Outcome`.

## Changes

A change has a source, a stat, an operation, a value and an optional duration.

| Operation | Meaning |
| --- | --- |
| add | A flat amount added to the base |
| scale | A fraction of the total: 0.2 is "20% more". Scales add together |
| multiply | A factor on the result. Multipliers compound |

- `add` refuses an empty source or stat, a non-finite value, a negative
  multiplier, a negative duration, and anything beyond 512 changes. A refusal
  adds nothing.
- `add_all(source, descriptions)` adds changes written as data. It is all or
  nothing: one unusable description fails the call, names its position, and
  adds none of them.
- `remove_source` removes every change from a source.

## Value

`value_of(stat, base)` is `(base + adds) × (1 + scales) × multipliers`.

- The scale factor never goes below zero, so stacked reductions cannot turn a
  value negative.
- The order changes were added in does not affect the result.
- `set_limit(stat, lowest, highest)` holds the final value between two bounds.
- A non-finite base is returned unchanged.
- `breakdown` returns the base, the three combined amounts, the total and a
  copy of every change that applied, for explaining a number to a player.

## Time

- A change with a duration expires after that many ticks; a duration of zero
  means it lasts until its source is removed.
- `advance(ticks)` moves time on and returns the sources that have nothing
  left as a result. A source with several timed changes is reported only when
  its last one ends.

## Saving

`to_array` returns every change as JSON values, with time remaining.
`restore` replaces the set with saved changes, or returns false and changes
nothing if any of them is unusable. Limits are setup, not progress, and are
not saved.

## Not provided

- Conditions such as "only at night" or "only against bosses".
- Maximum stacks, unique-per-source rules and priorities.
- Formulas other than add, scale and multiply, including overrides.
- Signals when a value changes.
