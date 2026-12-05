use axum::{
    extract::{FromRequestParts, Path, Query},
    http::{StatusCode, Uri, request::Parts},
};
use serde::de::DeserializeOwned;

use crate::ApiError;

/// Decode an endpoint's matched path captures without consuming the request body.
///
/// The endpoint owns the type and public invalid-input copy. Domain identifier
/// rules belong to the feature. Routing/type configuration failures are internal.
pub async fn read_path<T: DeserializeOwned + Send>(
    parts: &mut Parts,
    invalid_message: &'static str,
) -> Result<T, ApiError> {
    Path::<T>::from_request_parts(parts, &())
        .await
        .map(|Path(value)| value)
        .map_err(|error| {
            if error.status().is_server_error() {
                ApiError::new(
                    StatusCode::INTERNAL_SERVER_ERROR,
                    "http.path_configuration",
                    "The request could not be processed.",
                )
                .with_cause(error)
            } else {
                ApiError::new(StatusCode::BAD_REQUEST, "invalid_path", invalid_message)
                    .with_cause(error)
            }
        })
}

/// Decode an endpoint's query DTO using its Serde policies and approved public copy.
///
/// Defaults, admitted fields and semantic ranges remain endpoint/feature decisions.
pub fn read_query<T: DeserializeOwned>(
    uri: &Uri,
    invalid_message: &'static str,
) -> Result<T, ApiError> {
    Query::<T>::try_from_uri(uri)
        .map(|Query(value)| value)
        .map_err(|error| {
            ApiError::new(StatusCode::BAD_REQUEST, "invalid_query", invalid_message)
                .with_cause(error)
        })
}
