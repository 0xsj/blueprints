# Starting the backend foundation

Observed on 2026-12-03 with Cargo 1.100.0. This note explains the first shared
slice; promised behavior lives in [the shared contract](../contracts/behavior/backend-shared.md).

## The claim

A reusable backend starts with small shared mechanics and explicit feature
boundaries. A working local feature can consume those mechanics before it
has been fully moved into the final module layout.

The owner chose the organizational conventions of Bento and Mobile Foundry,
with independent implementations. [Decision 0005](../docs/decisions/0005-backend-foundation-and-module-conventions.md)
records that direction. This slice creates a workspace, not a completed
starter framework.

## What is shared first

[Failures](../backend/rust/shared/src/errors.rs) provide a general `Kind`, an
operation-specific code, deliberately public copy and an optional private
cause. The crate has no external dependencies. It knows no leaderboard rules,
HTTP statuses, database types or module catalog.

The distinction matters when a future store cannot connect. A game may need
to display a short message, while a developer needs the actual connection
error. Copying that dependency error into the public message would mix the
two purposes. `public()` exposes only the approved fields; `Error::source()`
retains the typed diagnostic error for an appropriate internal observer.
Formatting also excludes the private cause. Public messages still need to
be chosen deliberately: the type cannot recognize a secret placed in them.

## The Rust mechanics

Use native `Result<T, E>` and `?`. A precise enum still works well for
leaderboard errors. The service maps that enum deliberately to shared
`Failure`; this does not replace every local error type with a generic bag.

`Box<dyn Error + Send + Sync>` owns a cause whose concrete type can vary.
The trait object lets callers inspect the standard source chain and
downcast a recognized cause, while the thread-safety bounds permit use
inside the asynchronous server. The shared crate itself needs no runtime.

`Failure` deliberately does not implement serialization. The
[HTTP adapter](../backend/rust/http/src/errors.rs), extracted on 2026-12-04, selects status and JSON
fields. A database failure's diagnostic representation can therefore evolve
without changing the public response. It does not automatically make a retry
safe; that decision belongs to the operation's contract.

## Where modules fit next

The [existing leaderboard](../backend/rust/server/src/leaderboard.rs) remains
transitional: rules and memory storage are together. In its future module,
the domain will decide what counts as better; application handlers will own
submit/list/rank operations; an application-owned store port will require
atomic compare/update; adapters will implement it. HTTP will call handlers.

An interface is useful because it states this behavior. A `get` followed by
an unconditional `save` would not preserve a best score under concurrency.
Adding folders alone would not fix that. Shared persistence infrastructure
will need actual transaction guarantees and independent adapter tests.

## What was checked

`make backend-test` passed formatting, Clippy and all 22 tests: four shared,
two HTTP public-projection tests and the original sixteen regression tests.
The source-chain tests use concrete I/O errors and prove that private cause
text stays out of public formatting. The HTTP tests exercise actual response
construction, not a separate hand-written model of it.

The reorganized server also answered local socket requests for health,
submission, rank and a missing-board error; it was stopped after the check.
One Cargo.lock and target directory are retained. Make checks every member;
plain `cargo test` at the workspace root selects the default server member,
so use `cargo test --workspace` for the complete Rust suite.

Next reading: [the clock leaf](backend-clock.md), added on 2026-12-04,
[the shared HTTP response slice](backend-http.md), and
[backend architecture](../backend/ARCHITECTURE.md). Further HTTP admission
and configuration/runtime conventions remain planned foundations. No
module, persistence adapter or independently generated backend starter has
been completed by this slice.
