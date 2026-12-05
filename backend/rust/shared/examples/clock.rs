//! Runnable clock consumer. This is an illustration, not authentication.

use std::time::{Duration, SystemTime, UNIX_EPOCH};

use blueprints_shared::clock::{Clock, ManualClock, SystemClock};

fn expired(clock: &dyn Clock, expires_at: SystemTime) -> bool {
    clock.now() >= expires_at
}

fn main() {
    println!("System wall time: {:?}", SystemClock.now());

    let start = UNIX_EPOCH + Duration::from_secs(1_000);
    let expires_at = start + Duration::from_secs(30);
    let clock = ManualClock::new(start);
    assert!(!expired(&clock, expires_at));
    clock.set(expires_at);
    assert!(expired(&clock, expires_at));
    clock.set(start);
    assert!(!expired(&clock, expires_at));
    println!("Manual clock crossed an exact expiry boundary and rewound without sleeping.");
}
