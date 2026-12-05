# Local backend

Status: first local Rust leaderboard service. Game integration, durable
storage, accounts, hosting and cloud saves are still planned.

The service now lives in the Rust workspace's `server` member and consumes
[shared failures](backend-shared.md) through the separate
[shared HTTP adapter](backend-http.md). HTTP middleware now adds request
correlation headers; the existing JSON bodies and business behavior remain.
Module extraction remains planned.

## Local scope

`backend/rust` runs independently of Godot. It binds to `127.0.0.1:8080`
by default. `BLUEPRINTS_BACKEND_ADDR` accepts a loopback IP and port (including
port zero); a non-loopback address is refused. The process prints the actual
listening address and stops gracefully on Ctrl-C. All data is held in memory
and disappears on restart. No game sends anything to it yet.

Player IDs are caller-supplied test labels, not authenticated identities.
The service neither proves ownership of a player ID nor verifies a game run.
These choices are local scaffolding, not decisions about production identity,
hosting, privacy or cheating. This service must stay on loopback until those
decisions have an implementation.

## Board configuration

Without configuration there are two empty boards: `demo-score` (higher wins)
and `demo-time` (lower wins). Both accept integers from -1,000,000,000 through
1,000,000,000, matching `Bests.MAX_VALUE`.

`BLUEPRINTS_BACKEND_BOARDS` may name a JSON file containing an array of board
definitions: `id`, `higher_is_better`, `min_score` and `max_score`. The last
two default to the range above. Configuration is read once before binding.
IDs must be unique, ranges ordered and within the global range. An empty
list, more than 128 boards, unknown fields, or invalid configuration fails
startup. Clients cannot create boards or change their scoring rules.

Board and player IDs contain 1–64 ASCII lowercase letters, digits, hyphens
or underscores. Invalid IDs are refused. Boards are independent.

## HTTP API

All responses are JSON. API routes start with `/v1`.

Requests traversing the router receive a fresh server-generated
`X-Request-ID` response header, including successful and error responses.
It is 32 lowercase hex characters representing 128 random bits. Inbound
request-ID headers are removed and replaced by server-owned metadata.
This ID provides correlation only, with no authentication/idempotency meaning.
If generation fails, the handler does not run and the response is 503
`http.request_id_unavailable` without a request-ID header. See the
[HTTP correlation contract](backend-http.md#request-correlation).

| Method and path | Behavior |
| --- | --- |
| `GET /health` | `{"status":"ok"}`; does not change data |
| `GET /v1/boards` | `{"boards":[...]}` with definitions ordered by ID |
| `POST /v1/boards/{board}/scores` | Body `{"player_id":"alice","score":42}`; returns `{"improved":true,"entry":{"player_id":"alice","score":42,"rank":1}}` |
| `GET /v1/boards/{board}/scores?limit=10` | `{"entries":[...]}`; default limit 10, admitted range 1–100 |
| `GET /v1/boards/{board}/players/{player}` | That player's entry, including score and rank |

- Scores must be JSON integers inside the board's inclusive range. Strings,
  floats, missing fields and unknown fields are refused.
- Only a player's best score is retained. Equal and worse submissions succeed
  with `improved: false` and the retained entry; retries cannot lower a best.
- Rank is one plus the number of players with strictly better scores. Ties
  share rank, with gaps afterward (1, 1, 3). Tied entries are ordered by
  player ID, so repeated reads have the same order.
- Each board holds at most 10,000 players. A new player at capacity is refused;
  existing players can still improve. Submissions and reads are synchronized.
- Requests never write files. No request bodies or player IDs are logged.
- Score request bodies are limited to 1 KiB. The top-scores route refuses
  unknown query parameters and malformed query strings. Malformed path
  encodings and invalid IDs are refused.

Score JSON is read through the [shared HTTP helper](backend-http.md), with
the endpoint selecting its DTO, byte limit and public rejection messages.
The 1 KiB bound includes whitespace/UTF-8 bytes and is inclusive. Rejection
occurs before score mutation. Shared helpers also decode the endpoint's path
and query types; public messages, defaults, admitted IDs and query ranges
remain endpoint/feature-owned. Invalid path input is reported before query
or body errors.

## Errors

Errors use `{"error":{"code":"...","message":"..."}}`. Refused requests
do not change scores.

| HTTP status | Codes |
| --- | --- |
| 400 | `invalid_id`, `invalid_json`, `invalid_query`, `invalid_path`, `score_out_of_range` |
| 404 | `board_not_found`, `player_not_found`, `route_not_found` |
| 405 | `method_not_allowed` |
| 413 | `body_too_large` |
| 415 | `json_required` |
| 503 | `board_full`, `http.request_id_unavailable` |

## Verification and limits

`make backend-test` checks formatting, Clippy and the Rust tests. Tests use
isolated state and in-process HTTP requests without network access. A manual
local socket smoke test checks that the binary actually serves HTTP.

Not provided: persistence, authentication, deletion/retention policy, game
client or consent UI, leaderboard UI, generator packaging, cloud saves,
multiplayer, public deployment, or production anti-cheat. No existing game
behavior changes, including when the service is absent.
