# Sharing HTTP failure responses

Observed on 2026-12-04 with Cargo 1.100.0. Promised behavior lives in
[the HTTP contract](../contracts/behavior/backend-http.md).

The claim: common response mapping belongs in a transport crate that can
depend on core failure types, while those core types remain useful without
an HTTP framework. This slice extracts one existing responsibility, not a
complete HTTP infrastructure layer.

## Why a separate crate

The original server had its own `ApiError`. It selected HTTP status and
projected a shared failure into public JSON. Future module transports will
need the same behavior. Moving it into the core shared crate would make
that crate depend on Axum and serialization, weakening its leaf boundary.

The [new adapter](../backend/rust/http/src/errors.rs) instead lives in
`blueprints-http`. Dependencies point from server to HTTP to core shared.
The core still uses only the standard library. The new crate reuses the
existing dependency versions; no registry packages were added or upgraded.

## Two inputs, one projection

Application failures use `ApiError::from(Failure)`: the shared category maps
to an HTTP status, while the owner-defined code and approved public message
remain intact. Explicit transport failures use `ApiError::new`, preserving
statuses such as method-not-allowed, body-too-large and unsupported-media-type.
Success/informational/redirect statuses are rejected as programming defects;
this constructor receives developer-selected values.

Both paths produce only the existing error envelope. The adapter never
formats a diagnostic cause into the response. JSON serialization handles
escaping of the approved public copy; message selection remains the caller's
responsibility. This does not make arbitrary dependency text safe to expose.

## What stays with the feature

The [server](../backend/rust/server/src/lib.rs) still converts its local
leaderboard errors into shared failures. The generic HTTP crate imports
neither that error enum nor the server. This retains ownership of business
codes and leaves use-case policy outside generic response plumbing.

Rust permits the server's `From<leaderboard::Error>` implementation because
the input type is local to the server crate. The generic `From<Failure>`
implementation belongs to the HTTP crate that owns `ApiError`.

## Evidence and remaining work

`make backend-test` passed formatting, Clippy with warnings denied and all
29 tests. Two existing projection tests moved into the new crate; three
tests were added for explicit transport statuses, public-copy escaping and
rejecting a successful error status. Existing server HTTP tests still pass.

An owned local server served health, score submission and player rank, plus
the existing 400 malformed-JSON, 404 missing-board and 405 wrong-method
responses. It was stopped after the check. No game or generator was changed.

Request decoding, request IDs, logging, authentication and process lifecycle
are future slices. The next useful extension can reuse this response adapter
while extracting bounded request admission, without introducing feature rules
or declaring an entire runtime framework complete.

Update, 2026-12-05: [bounded JSON admission](backend-json.md) is now implemented
and consumed by the score endpoint. Path/query helpers and runtime work remain
planned. The evidence above records the earlier response-only slice.
