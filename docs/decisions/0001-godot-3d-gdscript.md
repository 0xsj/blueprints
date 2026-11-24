# 0001: Godot 4.7.2, 3D, GDScript

Date: 2026-11-24. Status: accepted.

## Decision

- Games are built with Godot, in 3D, using the Mobile renderer.
- Game code is GDScript.
- The engine version is pinned to 4.7.2, the latest stable release on this
  date, in `.godot-version` and the registry. Commands refuse other versions
  unless overridden.
- Optional online services are written in Rust.
- The repository is standalone and shares no code with Mobile Foundry, Desktop
  Foundry or Bento.

## Why

The engine, 3D and Rust are the owner's choices. GDScript needs no extra
build step for iOS and Android exports. A pin keeps saved scenes, imports and
test results comparable between machines and over time.

## Consequences

- Upgrading the engine is a deliberate change that reruns every check.
- If online play needs the server to run game rules, those rules will exist
  in Rust as well as GDScript, or move to a shared Rust core. That is deferred
  until an offline blueprint needs it.
