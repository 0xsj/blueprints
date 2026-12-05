# Server-owned request correlation

Observed on 2026-12-05 with Cargo 1.100.0. Behavior lives in
[the HTTP contract](../contracts/behavior/backend-http.md#request-correlation);
implementation is [request_id.rs](../backend/rust/http/src/request_id.rs).

The claim: server-issued correlation metadata can identify one HTTP attempt
without trusting a client header, changing business JSON or introducing a
generic business-ID framework before it has a concrete domain consumer.

## The source and value

`RequestId` holds 16 bytes and formats as 32 lowercase hex characters.
`RequestIdSource` is an injected, fallible interface. The server selects
`RandomRequestIds`, which calls getrandom for each request. Tests inject
deterministic sequences or a failing source instead of relying on random
collisions or manipulating the host entropy service.

The official [getrandom fill contract](https://docs.rs/getrandom/0.4.3/getrandom/fn.fill.html)
supplies operating-system randomness and reports read failures. Its `std`
feature permits preserving the concrete diagnostic error through the shared
failure source chain. A failed generation returns before the handler and
uses the ordinary public failure adapter; no zero/counter/client fallback ID
is invented. The generator is synchronous; runtime deadlines and early-boot
random-source blocking are outside this slice's guarantees.

This adapter is confined to the HTTP crate. The core shared crate still has
no external dependencies. Request IDs confer no identity, authority or replay
guarantee. Different HTTP attempts get separately generated metadata, even
when they represent the same logical command or retry. Random generation
provides no absolute collision proof.

## Middleware ownership

The server composes routes, fallbacks and state first, then wraps that router.
After issuing an ID, middleware removes all inbound `X-Request-ID` values
and replaces any typed request extension. A handler or future logger can read
the `RequestId` extension. The same value is set on the response header and
response extension after downstream work returns.

Downstream response headers/extensions cannot substitute a different ID.
Client request headers are never used for generation or reflected as trusted
correlation. Trusted proxy propagation would require a separate policy.

The wrapper covers application responses, including route/method fallbacks
and validation errors. It cannot attach metadata to protocol errors before
routing, a panic or a response that was never returned. Header assignment
does not prove a streaming body was fully delivered or durably logged.

## Evidence

`make backend-test` passed formatting, Clippy with warnings denied and all
49 tests. Seven HTTP tests cover representation, injected per-request IDs,
duplicate/non-text client headers, typed metadata, fallbacks, downstream
replacement, generation failure, concurrent request isolation and the real
OS adapter's output shape. One new server regression checks the actual
composition; all existing server HTTP checks now assert assigned metadata.

An owned local server ran on `127.0.0.1:56992`. Health, score submission,
player lookup, 400 invalid JSON and 404/405 fallback responses each carried a
well-formed generated ID. Duplicate client-selected headers were replaced.
Existing JSON bodies were preserved. The server was stopped after the check.

The lockfile adds getrandom 0.4.3, cfg-if 1.0.5 and r-efi 6.0.0; existing
registry versions/checksums remain unchanged. Future work includes a request
logger that consumes the typed ID, explicit runtime budgets and health/lifecycle
ownership. No logger, record-ID module or authentication was built here.
