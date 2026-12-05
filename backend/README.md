# Backend

The target is a reusable game-backend starter, built shared-foundation first
and then feature modules. [Architecture](ARCHITECTURE.md) defines the domain,
application, ports, adapters and transport conventions. Implementations are
independent of Bento and Mobile Foundry.

[Backend milestones](ROADMAP.md) lay out the shared foundations, authentication,
leaderboards, persistence, game integration and starter generation. Authentication
and leaderboards are the first connected use cases; other modules will follow
as concrete needs are explored.

The first local Rust leaderboard service lives in `rust/`. It runs without
Godot and keeps scores in memory. No game connects to it yet. Cloud saves,
game clients, generator packaging and deployment are still planned;
multiplayer is deferred. Games remain complete without a backend.

The Rust workspace now contains `shared` (standard-library-only failure
mechanics and wall clocks), `http` (responses, typed admission and request correlation) and `server`
(the existing local service). The leaderboard still lives in `server`;
extraction into a layered module is a later slice.
See [shared behavior](../contracts/behavior/backend-shared.md) and the
[learning note](../notes/backend-foundation.md). Further HTTP/runtime and
other infrastructure will be added through concrete consumers.

The [HTTP contract](../contracts/behavior/backend-http.md) and
[HTTP learning note](../notes/backend-http.md) cover the shared response
adapter now used by the server. It maps failures to status and public JSON
without pulling HTTP dependencies into the core shared crate.

The [JSON admission note](../notes/backend-json.md) explains the next slice:
typed body reading with an explicit endpoint-owned byte limit and public copy.
The score endpoint consumes it with its existing fields and 1 KiB limit.

The [parameter admission note](../notes/backend-parameters.md) covers typed
path/query helpers now used by the score routes. Endpoint DTOs, defaults and
the 1–100 leaderboard limit remain feature-owned.

Responses now carry a server-issued `X-Request-ID` for future log correlation.
Inbound IDs are replaced; the value grants no player identity or authorization.
Use `curl -i http://127.0.0.1:8080/health` to see it. The
[request ID note](../notes/backend-request-ids.md) explains the injected source,
failure behavior and test evidence. Request logging itself remains planned.

The [clock contract](../contracts/behavior/backend-clock.md) and
[clock learning note](../notes/backend-clock.md) cover the next small leaf:
system wall time and explicitly controlled test time. Its executable example
demonstrates injection; no service/session behavior has been added with it.

From the repository root, with Rust, rustfmt and Clippy installed:

```sh
make backend-test
make backend-run
```

The service prints its address, normally `http://127.0.0.1:8080`. Stop it
with Ctrl-C. Restarting clears every score. It binds only to loopback and
has no authentication; player IDs are test labels anyone on this local
instance can submit for.

In a second terminal:

```sh
curl http://127.0.0.1:8080/health
curl http://127.0.0.1:8080/v1/boards
curl -X POST http://127.0.0.1:8080/v1/boards/demo-score/scores \
  -H 'Content-Type: application/json' \
  -d '{"player_id":"alice","score":42}'
curl 'http://127.0.0.1:8080/v1/boards/demo-score/scores?limit=10'
curl http://127.0.0.1:8080/v1/boards/demo-score/players/alice
```

The default boards are `demo-score` (higher wins) and `demo-time` (lower
wins). Repeated submissions keep only a player's best. Ties share rank
and are ordered by player ID.

To choose a different port and server-owned board definitions:

```sh
BLUEPRINTS_BACKEND_ADDR=127.0.0.1:8081 \
BLUEPRINTS_BACKEND_BOARDS=backend/boards.example.json make backend-run
```

Paths are relative to the current working directory. Port `0` selects an
available port, which is printed at startup. Configuration is checked before
the listener opens. Build output stays in `backend/rust/target`; `Cargo.lock`
is included and Make uses `--locked` for reproducible resolution.

The [behavior contract](../contracts/behavior/backend.md) documents routes,
validation and error codes. `make backend-test` checks every workspace member,
including shared tests and in-process HTTP tests, without opening sockets.
`make ci` includes the backend checks. Running Cargo directly from `rust/`
defaults to the server; use `cargo test --workspace` to include shared tests.

The [handoff](HANDOFF.md) explains the intended game integration. The owner
deferred its production decisions and authorized local service work first;
see [decision 0004](../docs/decisions/0004-local-backend-first.md) and
[decision 0005](../docs/decisions/0005-backend-foundation-and-module-conventions.md).
