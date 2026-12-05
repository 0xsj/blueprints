# Backend architecture

Blueprints is building a reusable Rust game-backend starter, in independent
slices. Follow the conventions of explicit ownership, inward dependencies,
expected failures as values and independently verified generation. Bento
and Mobile Foundry are architectural references, with no shared code.

## Current implementation

```text
rust/
  Cargo.toml                 workspace and dependency versions
  Cargo.lock                 one locked resolution
  shared/
    src/errors.rs            reusable failures, no external dependencies
    src/clock.rs             system/manual wall clocks, no external dependencies
    examples/clock.rs        runnable injection/expiry illustration
  http/
    src/errors.rs            shared HTTP failure/status/JSON adapter
    src/request.rs           bounded typed JSON admission with endpoint-owned policy
    src/parameters.rs        typed path/query admission and private rejections
    src/request_id.rs        server-owned correlation and random ID adapter
  server/
    src/main.rs              configuration, composition and serving
    src/lib.rs               current HTTP adapter
    src/leaderboard.rs       current leaderboard logic and memory store
    tests/http.rs            local API regression tests
```

Shared failures, wall time, HTTP error responses, typed JSON/path/query
admission and server-owned request correlation are implemented. The HTTP
crate depends on the core shared crate; the core has
no HTTP dependency. The server consumes both. The clock's current consumer
is an executable example; no live service operation uses it yet. Leaderboard
logic and storage are still together in the server. The module structure
below is the accepted direction; it is not built yet.

## Module conventions

| Location | Owns | May depend on |
| --- | --- | --- |
| `shared` | Generic failure mechanics and later concrete shared services | Standard library and explicitly selected external libraries; no business modules |
| `http` | HTTP response/status projection, typed request admission and request correlation | Core shared primitives and transport/randomness libraries; no server or business modules |
| `modules/<name>/domain` | Values, invariants, pure policies, transitions and domain errors | Own domain and appropriate shared primitives |
| `modules/<name>/app/command` | Named write use cases, access policy and required atomic work | Own domain, application ports and shared primitives |
| `modules/<name>/app/query` | Named read use cases and visibility policy | Own domain, application ports and shared primitives |
| `modules/<name>/app/ports` | Capabilities required by that application | Own domain and shared primitives |
| `modules/<name>/infra/<adapter>` | Memory/database/external implementations and failure classification | Application ports, domain and selected infrastructure libraries |
| `modules/<name>/transport/http/v1` | Wire admission, request/response mapping and public failures | Application handlers, HTTP helpers and required public values |
| `server` and module composition | Concrete dependency selection, route assembly and process ownership | The implementations being assembled |

Transport calls application handlers. Applications ask ports for capabilities.
Adapters implement those ports. The domain contains no Axum, database,
environment, file, network or wall-clock access.

Ports state behavioral guarantees rather than exposing a database transaction
or a map to the application. For a best-score write, for example, compare and
update must be atomic; a preliminary read followed by an unconditional write
would permit a concurrent worse result to replace a better result.

Split commands and queries by use case when building a module. That does not
require separate read/write databases or an event-sourced system. Module
boundaries will be enforced by their crate dependencies and architecture
checks as those modules arrive; no such module checks are claimed today.

## Construction order

The [backend milestones](ROADMAP.md) expand this order around authentication
and leaderboards as the first connected use cases. Authentication method,
durable storage and hosting remain choices for their respective milestones.

1. Shared failure vocabulary, with the current server as its consumer.
2. Shared HTTP response/validation behavior and configuration/runtime handling,
   in bounded slices with actual service consumers.
3. Shared clock and ID interfaces when a feature needs them, with system and
   deterministic test implementations. Persistence mechanics arrive with a
   selected durable adapter and explicit transaction semantics.
4. Extract the existing leaderboard into the module layers above, retaining
   the API and using a memory adapter as the first port implementation.
5. Add further modules, durable adapters and game clients as their behavior
   is agreed. Game clients remain optional and require consent/offline tests.
6. Prove generator packaging through an independent copy's build and run.

Shared events, jobs, capabilities, authentication frameworks and service
discovery are not prerequisites. Add them only for demonstrated use cases.
Hosting and the choice of one service versus one per game remain undecided.
