# Backend wall clock

Status: implemented in `backend/rust/shared/src/clock.rs`. This is a small
shared leaf with an executable example consumer. No authentication module
or live service operation uses the clock yet. Game simulation time continues
to use Godot's separate `SimClock`.

## Interface

`Clock: Send + Sync` supplies `now(&self) -> std::time::SystemTime`.
An application receives a clock through dependency injection; domain rules
can receive the resulting time as an explicit value. Reading time does not
allocate a task, sleep, start a timer or change application state.

`SystemTime` represents wall time, with Rust's Unix epoch as an anchor.
The clock does not format timestamps, convert time zones, serialize values
or truncate them to integer seconds. Resolution and representable range are
those of the supplied `SystemTime` and the target platform.

## Implementations

- `SystemClock` reads `SystemTime::now()` on each call. It has no cached
  time and no configuration. It can be constructed directly or by default.
- `ManualClock::new(at)` starts at an explicit value. `now()` returns the
  stored value unchanged until `set(at)` is called. There is no implicit
  default start time or automatic advancement.
- `set(at)` accepts earlier, equal or later representable values. Dates
  before the Unix epoch are preserved. No monotonicity is imposed.
- Share one manual clock through `Arc` when multiple consumers must observe
  the same source. Updates are synchronized; a read observes a complete
  value. Independent instances do not affect one another.
- Manual clock locking is private and short-lived. Poisoning is treated as
  an unexpected defect and panics; no fallback timestamp or silent reset
  is returned. The API runs no caller-provided code while holding a lock.

## Meaning belongs to the consumer

The clock reports time; it does not decide whether a session is expired,
whether a request is too old or whether a retry is safe. The example uses
`now >= expires_at` to show an exact deadline boundary under injected time;
that illustrative policy does not implement authentication.

Wall time can move backward due to system clock changes. Elapsed-time budgets,
runtime deadlines and scheduling need a monotonic time source separately.
This clock supplies no trusted remote time and is not a proof of a game run
or client timestamp.

## Verification and limits

`make backend-test` includes deterministic checks for fixed reads, preservation
of supplied values, before-epoch time, movement across an expiry boundary
in both directions, independent clocks and observation through a shared
clock across threads. Tests do not sleep or change the host clock.

Run the example from the repository root:

```sh
cargo run --locked --manifest-path backend/rust/Cargo.toml \
  -p blueprints-shared --example clock
```

It reads the real system adapter and exercises a sample expiry consumer
with a manual clock. It opens no network listener and writes no state.

Not provided: timers, sleeps, monotonic measurement, scheduler integration,
duration arithmetic helpers, timestamp wire/storage formats, clock-skew
policy, session logic, or cryptographic/trusted time. There are no new
dependencies and the existing HTTP API and server startup are unchanged.
