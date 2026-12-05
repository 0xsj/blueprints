# The backend clock leaf

Observed on 2026-12-04 with Cargo 1.100.0. Promised behavior lives in
[the clock contract](../contracts/behavior/backend-clock.md); implementation
is [shared/clock.rs](../backend/rust/shared/src/clock.rs).

The claim: injecting a small wall-time interface lets application tests choose
their time explicitly, without changing the host clock or waiting for time to
pass. This is a reusable foundation, not an authentication implementation.

## What the interface owns

`Clock::now()` returns Rust's `SystemTime`. `SystemClock` delegates each read
to the operating system. `ManualClock` retains an explicitly supplied time
until its owner calls `set`. Reads do not advance it. There are no timestamp
strings, network calls, runtime dependencies or duration helpers in this leaf.

The interface uses wall time, which may move backward. Rust documents both
that limitation and platform-dependent resolution in
[SystemTime](https://doc.rust-lang.org/std/time/struct.SystemTime.html).
An application can compare a supplied time with an expiry value, but elapsed
request budgets need a monotonic source separately. A clock interface does
not establish trustworthy client time, session validity or score provenance.

## Why the manual clock uses a lock

Application handlers may share one source through `Arc<dyn Clock>`.
`Clock: Send + Sync` admits that ownership. The manual implementation stores
one `SystemTime` behind a private `RwLock`, copying the value on read and
replacing it on set. No caller code runs under the lock. This preserves a
complete value across threads without making the interface asynchronous.

The [standard RwLock contract](https://doc.rust-lang.org/std/sync/struct.RwLock.html)
allows poisoning after a panic while writing. This implementation treats
poisoning as a defect and panics. It does not manufacture a fallback time,
reset the clock or relabel the problem as an expected business failure.

Tests can set earlier times as well as later ones. That exposes assumptions
about clock movement instead of hiding them behind an automatically
increasing fake. The primitive leaves expiry policy with its consumer.

## Runnable example and evidence

The complete [clock example](../backend/rust/shared/examples/clock.rs) is
Runnable from the repository root:

```sh
cargo run --locked --manifest-path backend/rust/Cargo.toml \
  -p blueprints-shared --example clock
```

It prints a real wall-time sample, then injects manual time into an example
`now >= expires_at` comparison. It reaches the exact boundary and rewinds,
asserting the result at each step without sleeping. It is a sample consumer,
not a production session policy. This command was run successfully.

`make backend-test` passed formatting, Clippy and all 26 tests. Four new tests
cover fixed reads, before-epoch and subsecond values, forward/backward movement
through a sample deadline, independent instances and cross-thread observation.
The server's existing API tests also pass. No new dependencies or lockfile
changes were needed; server startup and HTTP responses were not changed.

No socket smoke run was needed because this slice changes no server composition.
The first actual application consumer will receive the clock at composition;
pure domain policies should receive sampled time as an argument. Timestamp
wire/storage formats, timers, scheduling and live authentication remain future work.
