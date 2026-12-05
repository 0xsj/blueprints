use axum::{
    Json,
    extract::{DefaultBodyLimit, FromRequest, Request},
    http::StatusCode,
};
use serde::de::DeserializeOwned;

use crate::ApiError;

/// Endpoint-owned byte bound and approved public copy for JSON admission.
#[derive(Debug, Clone, Copy)]
pub struct JsonBodyPolicy {
    pub max_bytes: usize,
    pub invalid_message: &'static str,
    pub too_large_message: &'static str,
}

/// Decode an endpoint's DTO while bounding the bytes read, including streamed bodies.
///
/// Fields and Serde policies belong to `T`. Business validation remains with the
/// feature. Framework/body diagnostic errors remain private causes.
pub async fn read_json<T: DeserializeOwned>(
    mut request: Request,
    policy: JsonBodyPolicy,
) -> Result<T, ApiError> {
    DefaultBodyLimit::max(policy.max_bytes).apply(&mut request);
    match Json::<T>::from_request(request, &()).await {
        Ok(Json(value)) => Ok(value),
        Err(error) => {
            let (status, code, message) = match error.status() {
                StatusCode::PAYLOAD_TOO_LARGE => (
                    StatusCode::PAYLOAD_TOO_LARGE,
                    "body_too_large",
                    policy.too_large_message,
                ),
                StatusCode::UNSUPPORTED_MEDIA_TYPE => (
                    StatusCode::UNSUPPORTED_MEDIA_TYPE,
                    "json_required",
                    "Use Content-Type: application/json.",
                ),
                _ => (
                    StatusCode::BAD_REQUEST,
                    "invalid_json",
                    policy.invalid_message,
                ),
            };
            Err(ApiError::new(status, code, message).with_cause(error))
        }
    }
}
