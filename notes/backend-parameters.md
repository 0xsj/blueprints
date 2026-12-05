# Shared path and query admission

Observed on 2026-12-05 with Cargo 1.100.0. Behavior lives in
[the HTTP contract](../contracts/behavior/backend-http.md); the shared
implementation is [parameters.rs](../backend/rust/http/src/parameters.rs).

The claim: reusable typed decoding can retain framework details privately
while endpoints own their parameter types, defaults, public copy and semantic
rules. This slice completes the current endpoint's shared parameter admission.

## Two small interfaces

`read_path<T>(&mut parts, public_message)` reads captures installed by the
matched router. It delegates decoding to Axum and returns the endpoint's
chosen scalar, tuple or named type. It is asynchronous because it follows
Axum's request-parts extractor interface; it reads no network or body itself.

`read_query<T>(&uri, public_message)` uses Axum's synchronous URI decoder.
Its owned DTO determines field names, defaults and Serde admission policies.
The generic helper imposes no numeric range. A successful `usize` decode of
999 is still possible; a leaderboard endpoint separately refuses that value
because its contract admits only 1–100.

Percent decoding follows the selected framework: paths are decoded once;
queries use URL-form conventions such as plus-to-space. The helper adds no
independent URL normalizer or blanket percent-encoding restriction.

## Input failures and configuration defects

The earlier server helper turned every path rejection into invalid input.
Inspecting the pinned Axum implementation showed that it distinguishes
bad values/UTF-8 from missing capture metadata, wrong capture counts and
unsupported configured types. The latter are server defects.

The shared helper retains that distinction. Invalid input receives the
existing 400 `invalid_path` and endpoint-approved message. Configuration
failures receive a generic 500 `http.path_configuration`; the original
extractor error remains a private cause. Query decoding failures similarly
retain a private cause and use the existing 400 `invalid_query` envelope.

These changes affect failure ownership, not authorization. A decoded player
ID is still a caller-supplied label in the current local service.

## Composition in the existing server

The [server handlers](../backend/rust/server/src/lib.rs) split a request into
parts and body. They decode the path first. Submission then reconstructs the
request for bounded JSON reading; the top-list handler decodes its query and
checks its own limit. This preserves the existing order of public failures.
No score mutation happens before admission succeeds.

## Verification and limits

`make backend-test` passed formatting, Clippy with warnings denied and all
41 tests. Five new helper tests cover real matched paths, decoding failures,
private configuration responses, query defaults and strict query DTOs. One
new server test checks exact copy/precedence and retained scores after refused
parameters. Existing JSON and leaderboard tests still pass.

A local server on an owned temporary loopback port accepted Alice's 42,
listed it with `limit=1` and returned her rank. `limit=abc` and `limit=101`
returned the existing query response. A path with invalid UTF-8 plus an
invalid query returned the path response first. The server was stopped.

Only an existing Tower test-dependency edge was added. No registry versions
or checksums changed. Request IDs, URL-length limits, logging and runtime
lifecycle remain separate work; this slice adds no identity or persistence.

The subsequent [request correlation slice](backend-request-ids.md) adds
server-issued HTTP metadata. The evidence above records the parameter slice.
