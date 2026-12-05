pub mod leaderboard;

use std::sync::Arc;

use axum::{
    Json, Router,
    extract::{
        DefaultBodyLimit, Path, Query, State,
        rejection::{JsonRejection, PathRejection, QueryRejection},
    },
    http::StatusCode,
    routing::{get, post},
};
use blueprints_http::ApiError;
use blueprints_shared::errors::Failure;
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

impl From<Error> for ApiError {
    fn from(error: Error) -> Self {
        Self::from(Failure::from(error))
    }
}
