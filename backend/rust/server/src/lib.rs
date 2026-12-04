pub mod leaderboard;

use std::sync::Arc;

use axum::{
    Json, Router,
    extract::{
        DefaultBodyLimit, Path, Query, State,
        rejection::{JsonRejection, PathRejection, QueryRejection},
    },
    http::StatusCode,
    response::{IntoResponse, Response},
    routing::{get, post},
};
use blueprints_shared::errors::{Failure, Kind};
use serde::Deserialize;
use serde_json::json;
use tokio::sync::RwLock;

use leaderboard::{Error, Leaderboards};

type SharedBoards = Arc<RwLock<Leaderboards>>;

/// Each router owns independent state. Handlers never hold a lock across I/O.
pub fn router(boards: Leaderboards) -> Router {
    Router::new()
        .route("/health", get(health))
        .route("/v1/boards", get(definitions))
        .route("/v1/boards/{board}/scores", post(submit).get(top))
        .route("/v1/boards/{board}/players/{player}", get(player))
        .fallback(async || {
            ApiError::new(
                StatusCode::NOT_FOUND,
                "route_not_found",
                "The route does not exist.",
            )
        })
        .method_not_allowed_fallback(async || {
            ApiError::new(
                StatusCode::METHOD_NOT_ALLOWED,
                "method_not_allowed",
                "The method is not supported on this route.",
            )
        })
        .layer(DefaultBodyLimit::max(1024))
        .with_state(Arc::new(RwLock::new(boards)))
}

async fn health() -> Json<serde_json::Value> {
    Json(json!({"status": "ok"}))
}

async fn definitions(State(boards): State<SharedBoards>) -> Json<serde_json::Value> {
    Json(json!({"boards": boards.read().await.definitions()}))
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct ScoreRequest {
    player_id: String,
    score: i64,
}

async fn submit(
    State(boards): State<SharedBoards>,
    path: Result<Path<String>, PathRejection>,
    body: Result<Json<ScoreRequest>, JsonRejection>,
) -> Result<Json<leaderboard::Submission>, ApiError> {
    let Path(board) = path.map_err(invalid_path)?;
    let Json(request) = body.map_err(|error| {
        let (status, code, message) = match error.status() {
            StatusCode::PAYLOAD_TOO_LARGE => (
                StatusCode::PAYLOAD_TOO_LARGE,
                "body_too_large",
                "The request body exceeds 1 KiB.",
            ),
            StatusCode::UNSUPPORTED_MEDIA_TYPE => (
                StatusCode::UNSUPPORTED_MEDIA_TYPE,
                "json_required",
                "Use Content-Type: application/json.",
            ),
            _ => (
                StatusCode::BAD_REQUEST,
                "invalid_json",
                "Provide only player_id (string) and score (integer) as JSON.",
            ),
        };
        ApiError::new(status, code, message)
    })?;
    Ok(Json(boards.write().await.submit(
        &board,
        &request.player_id,
        request.score,
    )?))
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct TopQuery {
    #[serde(default = "default_limit")]
    limit: usize,
}

fn default_limit() -> usize {
    10
}

async fn top(
    State(boards): State<SharedBoards>,
    path: Result<Path<String>, PathRejection>,
    query: Result<Query<TopQuery>, QueryRejection>,
) -> Result<Json<serde_json::Value>, ApiError> {
    let Path(board) = path.map_err(invalid_path)?;
    let Query(query) = query.map_err(|_| invalid_query())?;
    if !(1..=100).contains(&query.limit) {
        return Err(invalid_query());
    }
    let entries = boards.read().await.top(&board, query.limit)?;
    Ok(Json(json!({"entries": entries})))
}

async fn player(
    State(boards): State<SharedBoards>,
    path: Result<Path<(String, String)>, PathRejection>,
) -> Result<Json<leaderboard::Entry>, ApiError> {
    let Path((board, player)) = path.map_err(invalid_path)?;
    Ok(Json(boards.read().await.player(&board, &player)?))
}

fn invalid_path(_: PathRejection) -> ApiError {
    ApiError::new(
        StatusCode::BAD_REQUEST,
        "invalid_path",
        "The path is malformed.",
    )
}

fn invalid_query() -> ApiError {
    ApiError::new(
        StatusCode::BAD_REQUEST,
        "invalid_query",
        "The only query parameter is limit, an integer from 1 to 100.",
    )
}

struct ApiError {
    status: StatusCode,
    failure: Failure,
}

impl ApiError {
    fn new(status: StatusCode, code: &'static str, message: impl Into<String>) -> Self {
        let kind = match status {
            StatusCode::BAD_REQUEST
            | StatusCode::METHOD_NOT_ALLOWED
            | StatusCode::PAYLOAD_TOO_LARGE
            | StatusCode::UNSUPPORTED_MEDIA_TYPE => Kind::Invalid,
            StatusCode::NOT_FOUND => Kind::NotFound,
            StatusCode::CONFLICT => Kind::Conflict,
            StatusCode::SERVICE_UNAVAILABLE => Kind::Unavailable,
            _ => Kind::Internal,
        };
        Self {
            status,
            failure: Failure::new(kind, code, message),
        }
    }
}

impl From<Error> for ApiError {
    fn from(error: Error) -> Self {
        Self::from(Failure::from(error))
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
        let bytes = to_bytes(response.into_body(), 4096).await.unwrap();
        let body: serde_json::Value = serde_json::from_slice(&bytes).unwrap();
        assert_eq!(
            body,
            json!({"error": {
                "code": "example.store_unavailable",
                "message": "Try again later."
            }})
        );
    }

    #[tokio::test]
    async fn failure_categories_map_to_http_status_without_changing_the_code() {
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
            let bytes = to_bytes(response.into_body(), 4096).await.unwrap();
            let body: serde_json::Value = serde_json::from_slice(&bytes).unwrap();
            assert_eq!(body["error"]["code"], "example.failure");
        }
    }
}
