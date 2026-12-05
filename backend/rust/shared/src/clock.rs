//! Injectable wall time. Timers, monotonic budgets and expiry policy belong elsewhere.

use std::{sync::RwLock, time::SystemTime};

/// A wall-time source that can be shared by application consumers.
///
/// Values may move backward. Use a monotonic source for elapsed-time budgets.
/// Pass the sampled value into pure domain rules rather than reading a clock
/// inside those rules.
pub trait Clock: Send + Sync {
    fn now(&self) -> SystemTime;
}

/// Read the operating system's current wall time on every call.
#[derive(Debug, Clone, Copy, Default)]
pub struct SystemClock;

impl Clock for SystemClock {
    fn now(&self) -> SystemTime {
        SystemTime::now()
    }
}

/// A clock controlled explicitly by its owner, useful for deterministic tests.
///
/// Reads do not advance time. Share an instance with `Arc` when consumers
/// should see the same updates; independent instances have independent time.
#[derive(Debug)]
pub struct ManualClock {
    current: RwLock<SystemTime>,
}

impl ManualClock {
    pub fn new(at: SystemTime) -> Self {
        Self {
            current: RwLock::new(at),
        }
    }

    /// Replace wall time, including moving it backward.
    ///
    /// # Panics
    /// Panics if the internal lock is poisoned by an unexpected defect.
    pub fn set(&self, at: SystemTime) {
        *self.current.write().expect("manual clock lock poisoned") = at;
    }
}

impl Clock for ManualClock {
    /// # Panics
    /// Panics if the internal lock is poisoned by an unexpected defect.
    fn now(&self) -> SystemTime {
        *self.current.read().expect("manual clock lock poisoned")
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::{
        sync::Arc,
        thread,
        time::{Duration, UNIX_EPOCH},
    };

    #[test]
    fn manual_reads_preserve_supplied_values_without_implicit_progress() {
        for at in [
            UNIX_EPOCH - Duration::new(42, 123_400),
            UNIX_EPOCH,
            UNIX_EPOCH + Duration::new(42, 123_400),
        ] {
            let clock = ManualClock::new(at);
            assert_eq!(clock.now(), at);
            assert_eq!(clock.now(), at);
        }
    }

    #[test]
    fn injected_consumer_observes_exact_deadline_and_backward_clock_changes() {
        // Illustrative consumer policy, not a session implementation.
        fn expired(clock: &dyn Clock, expires_at: SystemTime) -> bool {
            clock.now() >= expires_at
        }

        let start = UNIX_EPOCH + Duration::from_secs(1_000);
        let expires_at = start + Duration::from_secs(30);
        let clock = ManualClock::new(start);
        assert!(!expired(&clock, expires_at));
        clock.set(expires_at - Duration::from_millis(1));
        assert!(!expired(&clock, expires_at));
        clock.set(expires_at);
        assert!(expired(&clock, expires_at));
        clock.set(expires_at + Duration::from_secs(1));
        assert!(expired(&clock, expires_at));
        clock.set(start);
        assert!(!expired(&clock, expires_at));
    }

    #[test]
    fn shared_clock_observes_an_update_after_the_writer_thread_finishes() {
        let clock = Arc::new(ManualClock::new(UNIX_EPOCH));
        let consumer: Arc<dyn Clock> = clock.clone();
        let writer = clock.clone();
        let later = UNIX_EPOCH + Duration::from_secs(10);
        thread::spawn(move || writer.set(later)).join().unwrap();
        assert_eq!(consumer.now(), later);
        assert_eq!(clock.now(), later);
    }

    #[test]
    fn manual_clock_instances_are_independent() {
        let first = ManualClock::new(UNIX_EPOCH);
        let second = ManualClock::new(UNIX_EPOCH);
        let later = UNIX_EPOCH + Duration::from_secs(10);
        first.set(later);
        assert_eq!(first.now(), later);
        assert_eq!(second.now(), UNIX_EPOCH);
    }
}
