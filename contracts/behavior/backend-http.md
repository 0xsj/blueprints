# Backend HTTP adapters

Status: shared failure responses and bounded JSON admission, implemented by
`blueprints-http` in `backend/rust/http` and consumed by the local server.
Other HTTP/runtime work remains planned. Existing [local API](backend.md)
responses are preserved.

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
business invariants. Path/query decoding remains with the endpoint.
The score endpoint uses this helper with the original 1 KiB limit and copy.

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

Not provided in these slices: shared path/query decoding, request IDs, logging,
authentication, retry headers, timers, runtime configuration, health ownership,
rate limiting or problem-detail schema migration. No game behavior changes.
