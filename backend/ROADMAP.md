# Backend milestones

Updated 2026-12-05. The first connected use cases are authentication and
leaderboards. The target is a reusable game-backend starter that can support
further modules. This is the construction plan; [readiness](../docs/READINESS.md)
records actual verification and [architecture](ARCHITECTURE.md) owns boundaries.

Every implementation milestone is delivered in smaller slices. Each slice
has an updated behavior contract, meaningful tests, learning notes and honest
readiness evidence. Keep a working local instance throughout. Planned shared
facilities are added with a concrete consumer, not as empty packages.

| Milestone | Status | Outcome |
| --- | --- | --- |
| 0. Local baseline | Done | Runnable in-memory leaderboard and Cargo workspace with regression tests |
| 1. Shared leaf foundations | In progress | Shared errors and system/manual wall clocks implemented; IDs and secret handling remain planned |
| 2. Shared HTTP and runtime | In progress | Shared responses, typed admission and server-owned request IDs in use; logging and runtime work remain planned |
| 3. First layered module | Planned | Existing leaderboard migrated into domain/application/ports/adapters/transport |
| 4. Authentication and sessions | Planned | A real first sign-in path and a trusted current player |
| 5. Authenticated leaderboards | Planned | Scores belong to the authenticated player; board access and scoring policies are explicit |
| 6. Durable local profile | Planned | Authentication state and scores survive restart through a selected persistence adapter |
| 7. Optional Godot integration | Planned | A game signs in, submits results and displays a board, while remaining fully playable offline |
| 8. Independent starter generation | Planned | A generated backend/game selection builds and runs outside this checkout |
| 9. Deployment readiness | Planned | Hosting and operational policies are selected and verified for an actual deployment |

## 0. Local baseline

The current server runs on loopback, supports configured higher/lower boards,
submission, top lists and player ranks. The workspace has shared and server
crates. Player labels are caller-supplied fixtures; authentication is absent.
Scores disappear on restart. This is local API evidence, not template or
production readiness.

## 1. Shared leaf foundations

Shared failures and an injectable system/manual wall clock are implemented.
The clock has a runnable example consumer; live session use is still planned.
Introduce identifiers when an operation needs generated identity and secret
values where credentials need controlled exposure and redacted formatting.
Keep primitives independent of features and HTTP. Select established crypto
implementations in adapters when needed; do not invent cryptographic schemes.

Done when the selected primitives have real consumers, documented behavior
and deterministic tests. This milestone does not require every potential
shared facility to exist before progressing.

## 2. Shared HTTP and runtime

Shared error projection is implemented in `blueprints-http`, consumed by the
current server, with no new registry dependencies. Core failures and clocks
remain independent of HTTP. See [the HTTP contract](../contracts/behavior/backend-http.md).

Bounded typed JSON admission is also implemented. The score endpoint owns its
1 KiB policy and request fields; the shared helper handles media/read/decode
failures. Exact byte limits, streamed bodies and public error copy are tested.

Typed path/query admission is implemented through shared helpers. Endpoints
retain DTOs, public copy, defaults and semantic limits. Invalid path input
and server capture/type misconfiguration have distinct public classifications.

Server-owned request IDs are implemented as HTTP metadata with an injected,
fallible source. The server selects an operating-system random adapter.
Inbound IDs are replaced, and headers/typed metadata are tested across
success, error and fallback responses. This does not complete generic shared
business identifiers, authentication or logging.

Next add safe diagnostic logging and versioned transport conventions. Establish
validated configuration, health/readiness, owned request/connection lifetime,
timeouts and graceful shutdown. Keep HTTP decisions outside business code.
Shared facilities may be separate crates when that protects a useful boundary.

Done when the existing server uses them and tests cover malformed requests,
private diagnostic exclusion, startup failure and owned shutdown. Preserve
the existing API deliberately or document/test a contract change.

## 3. First layered module

Extract the existing leaderboard as the reference module:
`domain`, `app/command`, `app/query`, `app/ports`, `infra/memory`, and
`transport/http/v1`. Select its implementations at composition. Its storage
port must require atomic best-score updates, deterministic ranking and
explicit absence/failure semantics.

Done when existing API tests pass through real application handlers, rules
run without HTTP/storage, port tests cover concurrency, and architecture
checks prevent forbidden imports. Future modules follow this working example.

## 4. Authentication and sessions

Build Identity around named use cases, domain rules and consumer-owned ports.
Choose the first sign-in method when this milestone begins; platform sign-in,
anonymous upgrade and self-managed credentials are not silently interchangeable.
Implement the selected login path, current-player lookup, session expiry,
renewal and revocation/sign-out as appropriate to that method. Registration
and recovery follow the chosen method's actual needs.

Transport resolves trusted identity. Applications enforce use-case access.
A caller-supplied player ID or a test stand-in never establishes authentication.
Keep the memory profile available for local development and deterministic tests.

Done when the real selected authentication adapter works locally and tests
cover denied access, expiry, renewal/replay semantics and revoked sessions.
No team/workspace account system is implied by individual player identity.

## 5. Authenticated leaderboards

Bind submission ownership to the authenticated player. Define which boards
are readable, eligible to submit to and writable by configuration/administration.
Preserve best-score and tie behavior. Review score bounds and abuse policy;
authentication alone does not prove a score was earned. Map Identity through
a narrow interface rather than importing its store or internal domain.

Done when forged player labels cannot submit for another player, access
denials are tested, concurrent updates preserve bests and the revised wire
contract is explicit. Strong anti-cheat remains a separate product decision.

## 6. Durable local profile

Choose the first durable adapter at this milestone; hosting remains independent
of that selection. Add storage mechanics, module-owned schemas/migrations,
bounded connection ownership and typed dependency failures with actual use.
Retain an easy memory mode. State atomic writes, uniqueness, uncertain outcomes
and safe retry behavior per operation; reuse the same port conformance cases
for memory and durable adapters.

Done when restart, concurrent writes, rollback and unavailable storage are
tested with isolated local resources. Durable sessions/scores must not be
claimed from in-memory tests or compiler checks.

## 7. Optional Godot integration

Build optional plugins through existing app seams. Start with injected
stand-ins and network-free headless tests, then exercise the actual local
API. Provide the selected sign-in/session flow, consent before transmission,
score submission, board display and understandable offline/failure states.
Choose credential storage and pending-score/retry behavior explicitly.

Done when a complete game remains playable without service or consent,
stale authentication cannot submit as a different player, the UI passes
translation/fit checks and local HTTP integration is observed. Device checks
follow the repository's owned mobile test workflow.

## 8. Independent starter generation

Decide how backend selection and ownership fit the generator before changing
packaging. Copy the selected source closure, lockfile, configuration examples,
contracts and owned checks. Generated projects must contain no source links,
private state or secrets and require no access to this checkout.

Done when independently generated copies pass build/tests and local process
acceptance, including the selected durable profile. Generated game readiness
also requires the repository's separate iOS/Android acceptance evidence.

## 9. Deployment readiness

Choose hosting, service ownership across games and public routing when there
is a deployment to prepare. Set production authentication/provider configuration,
privacy/retention/deletion policies, rate limits and score-abuse expectations.
Verify secrets handling, TLS, health/readiness, shutdown, monitoring and
backup/restore appropriate to the selected infrastructure.

Done when the selected deployment is exercised and its limitations are
documented. Earlier local milestones do not imply public deployment readiness.

## Further exploration

Candidate modules include player profiles, achievements, cloud saves,
progression, inventory, seasonal competitions, friends and notifications.
Select one concrete use case at a time. Cloud saves require an explicit
conflict rule; rewards/economies require server ownership and safe retries.

Add events, jobs, cross-module capability plumbing or live notifications when
a selected feature demonstrates the need. Multiplayer and authoritative
real-time simulation remain a separate research track, currently deferred.
Exploration can proceed once useful boundaries exist; it need not wait for
public deployment or cause every candidate module to be scaffolded now.
