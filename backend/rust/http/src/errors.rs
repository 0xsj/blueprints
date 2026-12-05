use axum::{
    Json,
    http::StatusCode,
    response::{IntoResponse, Response},
};
use blueprints_shared::errors::{Failure, Kind};
use serde_json::json;

/// Adapt an application or transport failure to the public JSON error envelope.
///
/// Use `From<Failure>` for category-based status mapping. Keep feature-specific
/// error conversion with the feature; this adapter knows no business error types.
pub struct ApiError {
    status: StatusCode,
    failure: Failure,
}

impl ApiError {
    /// Retain a recognized private cause without changing the public response.
    pub fn with_cause(mut self, cause: impl std::error::Error + Send + Sync + 'static) -> Self {
        self.failure = self.failure.with_cause(cause);
        self
    }

    /// Construct an error with an explicit transport status and approved public copy.
    ///
    /// Dependency/framework diagnostic text must not be used as the public message.
    ///
    /// # Panics
    /// Panics if `status` is not 4xx or 5xx. Status is developer-owned; an error
    /// response with a success or redirect status is a programming defect.
    pub fn new(status: StatusCode, code: &'static str, public_message: impl Into<String>) -> Self {
        assert!(
            status.is_client_error() || status.is_server_error(),
            "an HTTP failure requires a 4xx or 5xx status"
        );
        let kind = match status {
            StatusCode::NOT_FOUND => Kind::NotFound,
            StatusCode::CONFLICT => Kind::Conflict,
            StatusCode::SERVICE_UNAVAILABLE => Kind::Unavailable,
            _ if status.is_client_error() => Kind::Invalid,
            _ => Kind::Internal,
        };
        Self {
            status,
            failure: Failure::new(kind, code, public_message),
        }
    }
}

impl From<Failure> for ApiError {
    fn from(failure: Failure) -> Self {
        let status = match failure.public().kind {
            Kind::Invalid => StatusCode::BAD_REQUEST,
            Kind::NotFound => StatusCode::NOT_FOUND,
            Kind::Conflict => StatusCode::CONFLICT,
            Kind::Unavailable => StatusCode::SERVICE_UNAVAILABLE,
            Kind::Internal => StatusCode::INTERNAL_SERVER_ERROR,
        };
        Self { status, failure }
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        let public = self.failure.public();
        (
            self.status,
            Json(json!({"error": {"code": public.code, "message": public.message}})),
        )
            .into_response()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use axum::body::to_bytes;
    use std::io;

    async fn body(response: Response) -> serde_json::Value {
        assert_eq!(response.headers()["content-type"], "application/json");
        let bytes = to_bytes(response.into_body(), 4096).await.unwrap();
        serde_json::from_slice(&bytes).unwrap()
    }

    #[tokio::test]
    async fn dependency_diagnostics_are_excluded_from_the_http_response() {
        let failure = Failure::new(
            Kind::Unavailable,
            "example.store_unavailable",
            "Try again later.",
        )
        .with_cause(io::Error::other("private dependency diagnostics"));
        let response = ApiError::from(failure).into_response();
        assert_eq!(response.status(), StatusCode::SERVICE_UNAVAILABLE);
        assert_eq!(
            body(response).await,
            json!({"error": {
                "code": "example.store_unavailable",
                "message": "Try again later."
            }})
        );
    }

    #[tokio::test]
    async fn failure_categories_map_to_http_status_without_changing_public_fields() {
        for (kind, status) in [
            (Kind::Invalid, StatusCode::BAD_REQUEST),
            (Kind::NotFound, StatusCode::NOT_FOUND),
            (Kind::Conflict, StatusCode::CONFLICT),
            (Kind::Unavailable, StatusCode::SERVICE_UNAVAILABLE),
            (Kind::Internal, StatusCode::INTERNAL_SERVER_ERROR),
        ] {
            let response = ApiError::from(Failure::new(kind, "example.failure", "Public copy."))
                .into_response();
            assert_eq!(response.status(), status);
            assert_eq!(
                body(response).await,
                json!({"error": {
                    "code": "example.failure", "message": "Public copy."
                }})
            );
        }
    }

    #[tokio::test]
    async fn explicit_transport_statuses_are_preserved() {
        for status in [
            StatusCode::METHOD_NOT_ALLOWED,
            StatusCode::PAYLOAD_TOO_LARGE,
            StatusCode::UNSUPPORTED_MEDIA_TYPE,
        ] {
            let response =
                ApiError::new(status, "example.transport_error", "Public copy.").into_response();
            assert_eq!(response.status(), status);
            assert_eq!(
                body(response).await,
                json!({"error": {
                    "code": "example.transport_error", "message": "Public copy."
                }})
            );
        }
    }

    #[tokio::test]
    async fn public_copy_is_preserved_through_json_escaping() {
        let message = "Public \"copy\"\nEspañol 🐟";
        let response =
            ApiError::new(StatusCode::BAD_REQUEST, "example.invalid", message).into_response();
        assert_eq!(
            body(response).await,
            json!({"error": {
                "code": "example.invalid", "message": message
            }})
        );
    }

    #[test]
    #[should_panic(expected = "an HTTP failure requires a 4xx or 5xx status")]
    fn successful_status_is_a_programming_defect() {
        ApiError::new(StatusCode::OK, "example.failure", "Public copy.");
    }
}
