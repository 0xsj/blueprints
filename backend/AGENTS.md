# Backend development

The repository's AGENTS.md and architecture still apply. Use
[backend architecture](ARCHITECTURE.md) for Rust backend boundaries.

- Implement independently. Bento and Mobile Foundry are references for
  conventions; do not copy, import or link their implementations.
- Build shared foundation in reviewed slices before migrating features.
  Add a shared abstraction for a concrete consumer, with its contract and tests.
  Do not pre-create empty modules or service frameworks.
- Modules use `domain`, `app/command`, `app/query`, application-owned `ports`,
  `infra/<adapter>` and `transport/<protocol>/<version>`. Dependencies point
  inward. Domain and application code never import concrete adapters or HTTP.
- Shared code never imports business modules. A module owns its data and
  errors. Do not reach into another module's store or domain implementation.
  Design the caller's narrow interface when a cross-module need becomes real.
- Select concrete implementations at composition. Persistence ports state
  their atomicity, concurrency, absence and failure guarantees explicitly.
- Expected failures are Rust `Result` values. Use precise module errors and
  deliberate mappings to shared failures. Preserve private dependency causes;
  never expose them in public messages or responses. Do not catch all defects
  and relabel them as expected failures.
- New module codes are module-qualified. Preserve existing wire codes unless
  the contract explicitly changes them. Transport validates wire shape and
  maps failures; domain constructors protect business invariants.
- Run `make backend-test` for Rust changes. Run a local socket smoke check
  after changing startup/composition. Keep one `backend/rust/target` per checkout.
- Update behavior contracts, readiness and relevant learning notes for each
  slice. Do not claim a working standalone template until an independently
  generated copy builds and runs.
- Hosting, identity, persistence, privacy and production score validation
  remain deferred. Preserve loopback-only local serving and game independence.
- Do not commit unless asked.
