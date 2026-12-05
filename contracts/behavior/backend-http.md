# Backend HTTP adapters

Status: shared failure responses, bounded JSON and typed path/query admission, implemented by
`blueprints-http` in `backend/rust/http` and consumed by the local server.
Other HTTP/runtime work remains planned. Existing [local API](backend.md)
responses are preserved.

Request correlation adds `X-Request-ID` headers and typed middleware metadata;
existing JSON bodies, codes and successful-path statuses are unchanged.

## Ownership

`blueprints-http` depends on `blueprints-shared`, Axum and JSON serialization.
It does not depend on the server or any business module. The core shared
crate retains its standard-library-only dependency boundary.

`ApiError` adapts shared `Failure` into an Axum response. A feature owns its
error codes and public messages and maps its own errors into `Failure`.
The HTTP crate owns category/status mapping and public response projection.
It has no leaderboard codes, rules, storage or endpoint knowledge.

## Bounded JSON requests

`read_json<T>(request, policy)` consumes an Axum request and returns
`Result<T, ApiError>`, with `T: DeserializeOwned`. `JsonBodyPolicy` explicitly
supplies `max_bytes`, `invalid_message` and `too_large_message`. The endpoint
owns those limits and approved public messages; there is no implicit shared
limit. Zero admits no body bytes and therefore cannot admit valid JSON.

The helper applies that request's byte limit and delegates media admission
and typed decoding to Axum's JSON extractor. It admits `application/json`
and JSON suffix types such as `application/example+json`, with parameters.
Missing/unsupported media type returns 415 `json_required` and the existing
`Use Content-Type: application/json.` message. Media admission occurs before
reading or decoding the body.

Bodies of exactly `max_bytes` are eligible for decoding; larger bodies return
413 `body_too_large` with the policy's public copy. Limits count received bytes,
including whitespace and multi-byte UTF-8; they do not rely on Content-Length.
The same bound applies across streamed chunks, including absent or misleading
length headers. A decoded value still needs to match the selected DTO.
This is decoder-level admission; HTTP framing is still handled by the server.

Malformed JSON, trailing non-whitespace, DTO/type mismatch and non-size body
read failures return 400 `invalid_json` with the endpoint's approved message.
Underlying extractor errors are retained as private causes, never used as
public text. `ApiError::with_cause` supports this attachment while preserving
the selected status/code/message.

The helper imposes no object schema or domain rules. DTOs own fields and
Serde policies such as `deny_unknown_fields`; domain constructors still own
business invariants. Path/query types and semantic rules remain with the endpoint.
The score endpoint uses this helper with the original 1 KiB limit and copy.

## Typed path and query parameters

`read_path<T>(&mut parts, invalid_message)` asynchronously decodes the matched
route's path captures using Axum, returning `Result<T, ApiError>`. `T` is an
endpoint-selected owned, sendable Serde type, including a scalar, tuple or
named DTO. The caller supplies the public invalid-input message.

Invalid captured UTF-8 or a value that does not fit the selected field type
returns 400 `invalid_path` with that message. Percent decoding follows Axum's
path semantics. The helper does not define admitted business IDs or normalize
them; those rules remain with the feature.

Missing route metadata or an incompatible capture/type configuration returns
500 `http.path_configuration`, with `The request could not be processed.`.
These are server configuration defects; raw extractor detail remains private.
Paths that do not match a route still use the router's 404 fallback.

`read_query<T>(&uri, invalid_message)` decodes a URI query synchronously using
Axum's query decoder. It returns the selected owned DTO, or 400 `invalid_query`
with caller-approved copy. Missing fields, defaults, unknown-field admission,
duplicates and field types follow the DTO's Serde policy. URL form decoding
follows Axum; this helper adds no blanket percent-encoding restriction.

Both helpers retain recognized extractor errors as private diagnostic causes.
Neither consumes a body, validates domain access, imposes a query-value range,
adds a URL-length policy nor changes state. The endpoint chooses decoding
order. The local server decodes paths before query/body; its query DTO still
owns the default of 10 and its handler enforces the inclusive 1–100 range.

## Request correlation

`with_request_ids(router, source)` wraps a fully composed Axum router. The
source implements `RequestIdSource: Send + Sync`, with a fallible
`generate() -> Result<RequestId, Failure>`. It is selected at composition,
not from client input. The server selects `RandomRequestIds` by default.

`RequestId` contains 128 opaque bits and displays as exactly 32 lowercase
hexadecimal characters. `from_bytes` supports trusted injected sources and
fixtures. This is HTTP correlation metadata, not a record identifier,
credential, idempotency key, player identity or authorization claim.

The default source uses getrandom's operating-system random source for each
request. Random IDs provide no mathematical collision guarantee. The core
shared crate remains standard-library-only; randomness belongs to this HTTP
adapter and adds no generic business-ID framework.

After successful generation, middleware removes every inbound `X-Request-ID`
header, replaces any existing typed request-ID extension, and invokes the
handler. The assigned typed `RequestId` is available in request extensions.
It overwrites response request-ID headers/extensions with that same value,
including for normal 404/405 fallbacks and responses from the shared error
adapters. No inbound request ID is trusted, forwarded or echoed.

Generation failure returns the source's shared failure response before
calling downstream handlers. The default source uses 503
`http.request_id_unavailable` with `The request could not be processed.` and
retains a private diagnostic cause. This response has no request-ID header
because no ID was issued; client values and fallback IDs are never substituted.

This covers requests/responses traversing the composed router. HTTP framing
failures before routing, panics, interrupted requests and response-body
completion are outside this middleware's guarantees. It adds no logger,
trace-context propagation, retry policy or durable request history.

## From application failures

`ApiError::from(failure)` selects status from the shared category:

| Kind | HTTP status |
| --- | --- |
| `Invalid` | 400 |
| `NotFound` | 404 |
| `Conflict` | 409 |
| `Unavailable` | 503 |
| `Internal` | 500 |

It retains the failure until response construction, projecting only its public
code and message. A private diagnostic cause is never formatted into the body.

## From transport failures

`ApiError::new(status, code, public_message)` accepts an explicit 4xx or 5xx
status. This lets transport distinguish errors such as 405 (method), 413 (body
limit) and 415 (media type). Code and public copy are selected by the caller;
raw framework rejections or request values are not automatically exposed.

For this constructor, 404 maps internally to `NotFound`, 409 to `Conflict`,
503 to `Unavailable`, other 4xx to `Invalid`, and other 5xx to `Internal`.
This classification grants no authority and defines no retry policy.
Authentication categories will be designed with the actual Identity module.

Passing a success, informational or redirect status is a programming defect
and panics immediately. The constructor receives developer-selected status
values, not unvalidated client input.

## Wire response

Responses have `Content-Type: application/json` and exactly this envelope:

```json
{"error":{"code":"example.failure","message":"Public copy."}}
```

The HTTP status is the selected status. Shared kind, diagnostic causes,
stack traces and framework details are absent. JSON escaping preserves
developer-approved public copy, including quotes, newlines and Unicode.

## Current consumer and verification

The existing server imports `ApiError` rather than defining a response
adapter locally. Its conversion from leaderboard errors stays in the server,
so this shared crate never imports business errors. Existing route fallbacks,
JSON/path/query errors and board failures use the same codes/messages/statuses.

Tests exercise actual Axum responses: category/status mapping, explicit
transport statuses, exact public JSON projection, private-cause exclusion,
escaping and rejection of a successful error status. The existing server
HTTP tests remain the API regression check. `make backend-test` covers the
new workspace member.

Parameter tests run real matched routes to check scalar/tuple captures,
percent decoding, invalid UTF-8 and typed values, as well as internal route
configuration failures. Query tests check DTO defaults, field policy and
private decoding errors. Server regression tests check unchanged messages,
decoding precedence, limits and stored scores after refusal.

Not provided in these slices: URL-length limits, logging,
authentication, retry headers, timers, runtime configuration, health ownership,
rate limiting or problem-detail schema migration. No game behavior changes.
