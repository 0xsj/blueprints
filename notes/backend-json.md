# Bounded JSON admission

Observed on 2026-12-05 with Cargo 1.100.0. Behavior is specified in the
[shared HTTP contract](../contracts/behavior/backend-http.md). The implementation
is [http/request.rs](../backend/rust/http/src/request.rs).

The claim: a reusable HTTP layer can own bounded JSON reading and rejection
mapping while each endpoint owns its DTO, limit and approved public copy.

## The small interface

`read_json<T>(request, policy)` returns a native `Result<T, ApiError>`.
`JsonBodyPolicy` supplies a byte limit and the messages for invalid JSON and
an excessive body. The generic DTO uses `DeserializeOwned`, meaning the
decoded value owns its data and does not borrow the consumed request buffer.

The [score endpoint](../backend/rust/server/src/lib.rs) selects its existing
request fields and 1 KiB limit. It keeps `deny_unknown_fields` on the DTO and
its existing validation message. The shared reader knows no player or score
fields and imports no server module. Board bounds and scoring rules stay
with the feature after typed decoding.

## Reading and classifying failures

The helper applies an explicit per-request `DefaultBodyLimit` and invokes
Axum's existing typed JSON extractor. This retains established media-type
and parser semantics, with byte collection bounded across body chunks.
Exactly the configured bytes can be decoded; one more byte is refused.
Whitespace and multi-byte UTF-8 count toward the byte limit.

The helper does not use Content-Length as proof of size. Tests provide
streamed chunks with no header and with an understated header. These test
decoder behavior directly; the network server still owns HTTP framing.

Recognized extractor failures map to the shared public envelope: 415 for
unsupported media, 413 for an excessive body and 400 for other read/decode
failures. Endpoint copy is used for the latter two. Parser messages, supplied
input and body-transport diagnostic text are never copied into the response.

`ApiError::with_cause` retains the concrete rejection as a private source in
the underlying shared Failure. It preserves the status and public copy.
No request logging, retries or business mutation happens inside the reader.

## Verification

`make backend-test` passed formatting, Clippy with warnings denied and all
35 tests. Five new reader tests cover strict DTO admission, supported JSON
media types, exact size/UTF-8, streamed chunks and body-read failure privacy.
One new server regression admits a 1,024-byte score request, refuses a
1,025-byte replacement and proves the earlier score was retained.

A local socket check through `make backend-run` observed the same boundaries:
the exact-sized request stored Alice's 42; the excessive request with 99
returned the original 413 message; lookup still returned 42. Malformed JSON
and text/plain requests returned the existing 400 and 415 envelopes. The
owned instance was stopped after the check.

The HTTP crate adds direct Serde use and a test-only futures-util stream
helper, both already in the lockfile. No registry package versions or
checksums changed; the core shared crate remains standard-library-only.

Request IDs, shared path/query decoding, runtime lifecycle and authentication
remain future work. This slice establishes one reusable reader and one real
consumer while preserving the current score API.

The subsequent [parameter admission slice](backend-parameters.md) extracts
typed path/query decoding. The evidence above records the JSON slice.
