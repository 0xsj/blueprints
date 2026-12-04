//! Expected failures at owned boundaries, using Rust's native `Result`.

use std::{error::Error, fmt};

/// General classification. The operation's code carries the specific meaning.
/// Neither category nor code alone establishes a safe retry policy.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Kind {
    Invalid,
    NotFound,
    Conflict,
    Unavailable,
    Internal,
}

/// A deliberately limited view for public adapters. Diagnostic causes are absent.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct PublicFailure<'a> {
    pub kind: Kind,
    pub code: &'static str,
    pub message: &'a str,
}

/// An expected failure with public copy separate from its optional private cause.
///
/// The caller owns the code and public message. Never put a raw dependency
/// error or arbitrary input into that message. This type is not serializable;
/// an external adapter projects only the fields of [`Self::public`].
pub struct Failure {
    kind: Kind,
    code: &'static str,
    message: String,
    cause: Option<Box<dyn Error + Send + Sync + 'static>>,
}

impl Failure {
    pub fn new(kind: Kind, code: &'static str, public_message: impl Into<String>) -> Self {
        Self {
            kind,
            code,
            message: public_message.into(),
            cause: None,
        }
    }

    /// Retain the recognized dependency error without changing public fields.
    pub fn with_cause(mut self, cause: impl Error + Send + Sync + 'static) -> Self {
        self.cause = Some(Box::new(cause));
        self
    }

    pub fn public(&self) -> PublicFailure<'_> {
        PublicFailure {
            kind: self.kind,
            code: self.code,
            message: &self.message,
        }
    }
}

impl fmt::Display for Failure {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(formatter, "{}: {}", self.code, self.message)
    }
}

impl fmt::Debug for Failure {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter
            .debug_struct("Failure")
            .field("public", &self.public())
            .field("has_cause", &self.cause.is_some())
            .finish()
    }
}

impl Error for Failure {
    fn source(&self) -> Option<&(dyn Error + 'static)> {
        self.cause.as_deref().map(|cause| cause as &dyn Error)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io;

    #[test]
    fn public_projection_exposes_classification_and_operation_code_without_a_source() {
        let failure = Failure::new(
            Kind::Conflict,
            "example.version_conflict",
            "Reload and try again.",
        );
        assert_eq!(
            failure.public(),
            PublicFailure {
                kind: Kind::Conflict,
                code: "example.version_conflict",
                message: "Reload and try again.",
            }
        );
        assert!(failure.source().is_none());
    }

    #[test]
    fn diagnostic_cause_is_typed_but_absent_from_public_formatting() {
        const PRIVATE: &str = "private dependency address and diagnostics";
        let failure = Failure::new(
            Kind::Unavailable,
            "example.store_unavailable",
            "Try again later.",
        )
        .with_cause(io::Error::new(io::ErrorKind::ConnectionRefused, PRIVATE));
        let cause = failure
            .source()
            .unwrap()
            .downcast_ref::<io::Error>()
            .unwrap();
        assert_eq!(cause.kind(), io::ErrorKind::ConnectionRefused);
        assert_eq!(cause.to_string(), PRIVATE);
        for text in [
            format!("{failure}"),
            format!("{failure:?}"),
            format!("{:?}", failure.public()),
        ] {
            assert!(!text.contains(PRIVATE));
            assert!(text.contains("example.store_unavailable"));
            assert!(text.contains("Try again later."));
        }
    }

    #[test]
    fn native_result_propagation_retains_the_original_error_chain() {
        fn inner() -> Result<(), Failure> {
            Err(
                Failure::new(Kind::Unavailable, "example.read_failed", "Reading failed.")
                    .with_cause(io::Error::from(io::ErrorKind::TimedOut)),
            )
        }
        fn outer() -> Result<(), Failure> {
            inner()?;
            Ok(())
        }
        let failure = Failure::new(
            Kind::Unavailable,
            "example.operation_failed",
            "Operation failed.",
        )
        .with_cause(outer().unwrap_err());
        let cause = failure.source().unwrap();
        assert_eq!(
            cause.downcast_ref::<Failure>().unwrap().public().code,
            "example.read_failed"
        );
        assert_eq!(
            cause
                .source()
                .unwrap()
                .downcast_ref::<io::Error>()
                .unwrap()
                .kind(),
            io::ErrorKind::TimedOut
        );
    }

    #[test]
    fn failures_can_cross_thread_boundaries() {
        fn assert_send_sync<T: Send + Sync>() {}
        assert_send_sync::<Failure>();
    }
}
