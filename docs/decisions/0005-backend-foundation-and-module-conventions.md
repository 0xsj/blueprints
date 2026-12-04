# 0005: Shared backend foundation, then modules

Date: 2026-12-03. Status: accepted.

## Decision

Build a reusable backend starter using the organizational conventions of
Bento and Mobile Foundry, implemented independently. Start with shared
foundation slices; then build feature modules with domain, application
commands/queries, application-owned ports, infrastructure adapters and
versioned transport. Select dependencies at composition.

## Why

The first local leaderboard proves a useful API but couples storage and
logic. Explicit boundaries give future features a consistent example and
allow adapter changes without spreading wire or database concerns into
business rules. This supports a reusable template while retaining a small
working local instance.

## Consequences

- Establish a Rust workspace with shared and server crates. Preserve the
  binary/crate identity, existing API, lockfile and build-output location.
- The first shared slice is a standard-library-only failure vocabulary,
  consumed by the current server. No module is claimed as migrated yet.
- Use native Rust Result and precise module errors; shared failures separate
  public classification from private diagnostic causes.
- Follow [backend architecture](../../backend/ARCHITECTURE.md). Add shared
  services through actual consumers, rather than scaffolding every facility
  the reference projects contain.
- The local defaults and deferred production choices in decision 0004 stand.
  Independent generated acceptance remains necessary for starter readiness.
