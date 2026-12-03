# Kits

Addons shared by some blueprints, in `addons/<id>`.

| Kit | Shared by | What it holds |
| --- | --- | --- |
| [levels](../contracts/behavior/levels.md) | block-topple, crate-push, tower-defence, circuit-racer | Stars kept for each level, the list of levels, and the sheet at a level's end |

A kit is extracted from a blueprint when a second blueprint needs the same
code. Candidates seen so far: placement, moving agents, economy, roster, turn
order and AI opponents, combat, procedural generation, offline catch-up.
