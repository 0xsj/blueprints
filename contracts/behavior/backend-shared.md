# Backend shared foundation

Status: shared failures, consumed by the existing local service, and an
injectable [wall clock](backend-clock.md) with an executable example consumer.
The shared [HTTP failure adapter](backend-http.md) consumes those failures
from a separate transport crate. Module extraction and further shared services
remain planned. The [local API contract](backend.md) records service behavior,
including the HTTP crate's new request correlation header.

## Workspace and ownership

`backend/rust` is a Cargo workspace. `shared` is the `blueprints-shared`
library; `http` is the `blueprints-http` transport adapter; `server` is the
existing `blueprints-backend` library/binary and current local service.
One workspace lockfile and `target/` are retained.
`make backend-test` checks every member; `make backend-run` runs the server.

Shared code contains reusable mechanics, never game rules, a feature's error
catalog, board/player validation, or module wiring. This first shared crate
depends only on Rust's standard library: no serialization, runtime, HTTP,
database, game or server dependencies.

## Failures

Use Rust's native `Result<T, E>` and `?`. A module may use a precise local
error enum. The generic `Failure` is available where an owned boundary needs
a shared vocabulary; callers deliberately map between the two. There is no
custom Result wrapper, exception runtime, or implicit catch-all conversion.

- `Kind` classifies `Invalid`, `NotFound`, `Conflict`, `Unavailable`, and
  `Internal`. Categories do not decide retry policy or grant authorization.
  Extend the vocabulary with a reviewed contract when a concrete use needs it.
- `Failure` has a kind, a static operation-specific code, an explicitly
  public message and an optional owned `Send + Sync` diagnostic error.
- New feature codes belong to their owning module and should be qualified
  by module. Existing local leaderboard/HTTP codes are retained for compatibility.
  The shared crate has no knowledge of those codes.
- `with_cause` retains the concrete diagnostic error, available through
  standard `std::error::Error::source`, including its original error chain.
- `public()` returns only kind, code and message. Public consumers never
  receive the diagnostic cause through this projection.
- `Display` renders code and public message. `Debug` renders public fields
  and whether a cause exists, never its contents. Neither is a substitute
  for authorized diagnostic inspection through `source()`.
- A failure without a diagnostic cause has no error source.
- Construction accepts developer-owned public copy. Do not put external
  exception text, credentials, raw input or dependency details in that copy.
- `Failure` has no serialization implementation. HTTP owns its mapping;
  diagnostics must not be serialized by deriving a response from the failure.
- Unexpected defects retain their diagnostic identity. Panics are not caught
  and reclassified as routine domain or dependency failures.

## Current consumer

The local service maps its leaderboard errors into `Failure`. The shared HTTP adapter
projects code/message into the existing `{"error":{"code","message"}}`
envelope. Kind maps to 400/404/409/503/500; wire-specific 405, 413 and 415 remain
transport decisions. A private source never changes the public JSON response.
The existing routes, ranking rules, defaults and loopback restriction remain
as described in the local API contract.

## Verification and limits

Tests check public classification, typed source access/chaining, absence of
private details in public/Display/Debug projections, failure thread safety and
the real HTTP response projection. The existing leaderboard HTTP suite remains
the regression check during workspace migration.

Not provided yet: shared IDs, configuration/runtime abstractions,
logging/metrics, persistence, events or jobs. These are
separate slices with their own contracts and consumers. The current leaderboard
still lives in the server and awaits extraction into a module with domain,
application, ports, infrastructure and transport layers.

HTTP-specific request IDs now live in the transport crate. They do not add a
generic shared business-ID type or introduce randomness dependencies here.
