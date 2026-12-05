use std::{fmt, sync::Arc};

use axum::{
    Router,
    extract::{Request, State},
    http::HeaderValue,
    middleware::{self, Next},
    response::{IntoResponse, Response},
};
use blueprints_shared::errors::{Failure, Kind};

use crate::ApiError;

pub const REQUEST_ID_HEADER: &str = "x-request-id";

/// Server-issued HTTP correlation metadata, displayed as 32 lowercase hex digits.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub struct RequestId([u8; 16]);

impl RequestId {
    /// Construct a value for a trusted source or fixture. This does not prove uniqueness.
    pub const fn from_bytes(bytes: [u8; 16]) -> Self {
        Self(bytes)
    }
}

impl fmt::Display for RequestId {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        for byte in self.0 {
            write!(formatter, "{byte:02x}")?;
        }
        Ok(())
    }
}

/// A composition-owned source. Request correlation conveys no authentication authority.
pub trait RequestIdSource: Send + Sync {
    fn generate(&self) -> Result<RequestId, Failure>;
}

/// Generate opaque metadata using the operating system's random source.
#[derive(Debug, Default)]
pub struct RandomRequestIds;

impl RequestIdSource for RandomRequestIds {
    fn generate(&self) -> Result<RequestId, Failure> {
        let mut bytes = [0; 16];
        getrandom::fill(&mut bytes).map_err(|cause| {
            Failure::new(
                Kind::Unavailable,
                "http.request_id_unavailable",
                "The request could not be processed.",
            )
            .with_cause(cause)
        })?;
        Ok(RequestId::from_bytes(bytes))
    }
}

/// Wrap the completed router, including its fallbacks, with server-owned correlation.
pub fn with_request_ids(router: Router, source: Arc<dyn RequestIdSource>) -> Router {
    router.layer(middleware::from_fn_with_state(source, assign_request_id))
}

async fn assign_request_id(
    State(source): State<Arc<dyn RequestIdSource>>,
    mut request: Request,
    next: Next,
) -> Response {
    let id = match source.generate() {
        Ok(id) => id,
        Err(failure) => return ApiError::from(failure).into_response(),
    };
    request.headers_mut().remove(REQUEST_ID_HEADER);
    request.extensions_mut().insert(id);
    let mut response = next.run(request).await;
    response.headers_mut().insert(
        REQUEST_ID_HEADER,
        HeaderValue::from_str(&id.to_string()).expect("request IDs are fixed ASCII hex"),
    );
    response.extensions_mut().insert(id);
    response
}
