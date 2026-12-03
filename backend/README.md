# Backend

The first local Rust leaderboard service lives in `rust/`. It runs without
Godot and keeps scores in memory. No game connects to it yet. Cloud saves,
game clients, generator packaging and deployment are still planned;
multiplayer is deferred. Games remain complete without a backend.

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
validation and error codes. `make backend-test` runs in-process HTTP tests
without opening sockets. `make ci` includes the backend checks.

The [handoff](HANDOFF.md) explains the intended game integration. The owner
deferred its production decisions and authorized local service work first;
see [decision 0004](../docs/decisions/0004-local-backend-first.md).
