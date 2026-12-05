use axum::{
    Router,
    body::{Body, to_bytes},
    http::{Request, StatusCode},
};
use blueprints_backend::{
    leaderboard::{BoardDefinition, Leaderboards, MAX_SCORE, demo_boards},
    router,
};
use blueprints_http::{REQUEST_ID_HEADER, RequestId};
use serde_json::{Value, json};
use tower::ServiceExt;

fn app() -> Router {
    router(Leaderboards::new(demo_boards()).unwrap())
}

async fn request(
    app: &Router,
    method: &str,
    uri: &str,
    body: &str,
    json_type: bool,
) -> (StatusCode, Value) {
    let mut request = Request::builder().method(method).uri(uri);
    if json_type {
        request = request.header("content-type", "application/json");
    }
    let response = app
        .clone()
        .oneshot(request.body(Body::from(body.to_owned())).unwrap())
        .await
        .unwrap();
    let status = response.status();
    let request_id = response.headers()[REQUEST_ID_HEADER].to_str().unwrap();
    assert_eq!(request_id.len(), 32);
    assert!(
        request_id
            .bytes()
            .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(&byte))
    );
    assert_eq!(
        response
            .extensions()
            .get::<RequestId>()
            .unwrap()
            .to_string(),
        request_id
    );
    assert_eq!(response.headers()["content-type"], "application/json");
    let bytes = to_bytes(response.into_body(), 128 * 1024).await.unwrap();
    (status, serde_json::from_slice(&bytes).unwrap())
}

async fn get(app: &Router, uri: &str) -> (StatusCode, Value) {
    request(app, "GET", uri, "", false).await
}

async fn submit(app: &Router, board: &str, player: &str, score: i64) -> Value {
    let body = json!({"player_id": player, "score": score}).to_string();
    let (status, response) = request(
        app,
        "POST",
        &format!("/v1/boards/{board}/scores"),
        &body,
        true,
    )
    .await;
    assert_eq!(status, StatusCode::OK, "{response}");
    response
}

#[tokio::test]
async fn response_correlation_is_server_issued_without_changing_the_health_body() {
    let request = Request::builder()
        .uri("/health")
        .header(REQUEST_ID_HEADER, "client-selected")
        .body(Body::empty())
        .unwrap();
    let response = app().oneshot(request).await.unwrap();
    assert_eq!(response.status(), StatusCode::OK);
    let id = response.headers()[REQUEST_ID_HEADER].to_str().unwrap();
    assert_eq!(id.len(), 32);
    assert_ne!(id, "client-selected");
    let bytes = to_bytes(response.into_body(), 4096).await.unwrap();
    assert_eq!(
        serde_json::from_slice::<Value>(&bytes).unwrap(),
        json!({"status": "ok"})
    );
}

#[tokio::test]
async fn health_configuration_and_empty_board_are_available() {
    let app = app();
    assert_eq!(
        get(&app, "/health").await,
        (StatusCode::OK, json!({"status": "ok"}))
    );
    let (status, definitions) = get(&app, "/v1/boards").await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(definitions["boards"][0]["id"], "demo-score");
    assert_eq!(definitions["boards"][1]["higher_is_better"], false);
    assert_eq!(
        get(&app, "/v1/boards/demo-score/scores").await,
        (StatusCode::OK, json!({"entries": []}))
    );
}

#[tokio::test]
async fn higher_board_retains_only_the_best_and_reports_current_rank() {
    let app = app();
    let first = submit(&app, "demo-score", "alice", 20).await;
    assert_eq!(
        first,
        json!({"improved": true, "entry": {"player_id": "alice", "score": 20, "rank": 1}})
    );
    submit(&app, "demo-score", "bob", 30).await;
    for score in [20, 10] {
        assert_eq!(
            submit(&app, "demo-score", "alice", score).await,
            json!({"improved": false, "entry": {"player_id": "alice", "score": 20, "rank": 2}})
        );
    }
    assert_eq!(
        submit(&app, "demo-score", "alice", 40).await["improved"],
        true
    );
    let (_, entry) = get(&app, "/v1/boards/demo-score/players/alice").await;
    assert_eq!(entry, json!({"player_id": "alice", "score": 40, "rank": 1}));
    let (_, top) = get(&app, "/v1/boards/demo-score/scores").await;
    assert_eq!(top["entries"][0], entry);
    assert_eq!(top["entries"][1]["rank"], 2);
}

#[tokio::test]
async fn lower_board_retains_negative_bests_and_is_independent() {
    let app = app();
    submit(&app, "demo-time", "alice", 20).await;
    assert_eq!(
        submit(&app, "demo-time", "alice", 25).await["improved"],
        false
    );
    assert_eq!(
        submit(&app, "demo-time", "alice", -5).await["improved"],
        true
    );
    submit(&app, "demo-time", "bob", 0).await;
    submit(&app, "demo-score", "alice", 100).await;
    let (_, response) = get(&app, "/v1/boards/demo-time/scores").await;
    assert_eq!(
        response["entries"],
        json!([
            {"player_id": "alice", "score": -5, "rank": 1},
            {"player_id": "bob", "score": 0, "rank": 2}
        ])
    );
}

#[tokio::test]
async fn ties_share_rank_have_stable_order_and_leave_rank_gaps() {
    for (board, best, next) in [("demo-score", 100, 50), ("demo-time", 50, 100)] {
        let app = app();
        submit(&app, board, "zed", best).await;
        submit(&app, board, "amy", best).await;
        submit(&app, board, "bob", next).await;
        let (_, response) = get(&app, &format!("/v1/boards/{board}/scores")).await;
        assert_eq!(
            response["entries"],
            json!([
                {"player_id": "amy", "score": best, "rank": 1},
                {"player_id": "zed", "score": best, "rank": 1},
                {"player_id": "bob", "score": next, "rank": 3}
            ])
        );
        let (_, player) = get(&app, &format!("/v1/boards/{board}/players/bob")).await;
        assert_eq!(player["rank"], 3);
    }
}

#[tokio::test]
async fn top_limit_does_not_change_player_rank_or_stored_scores() {
    let app = app();
    for index in 0..12 {
        submit(&app, "demo-score", &format!("p-{index}"), index).await;
    }
    let (_, default) = get(&app, "/v1/boards/demo-score/scores").await;
    assert_eq!(default["entries"].as_array().unwrap().len(), 10);
    let (_, limited) = get(&app, "/v1/boards/demo-score/scores?limit=1").await;
    assert_eq!(limited["entries"].as_array().unwrap().len(), 1);
    assert_eq!(limited["entries"][0]["player_id"], "p-11");
    let (_, player) = get(&app, "/v1/boards/demo-score/players/p-0").await;
    assert_eq!(player["rank"], 12);
    let (_, all) = get(&app, "/v1/boards/demo-score/scores?limit=100").await;
    assert_eq!(all["entries"].as_array().unwrap().len(), 12);
}

#[tokio::test]
async fn concurrent_submissions_do_not_overwrite_a_better_score() {
    let app = app();
    let mut tasks = Vec::new();
    for score in [100, 1, 20, 99, -50, 12] {
        let app = app.clone();
        tasks.push(tokio::spawn(async move {
            submit(&app, "demo-score", "alice", score).await
        }));
    }
    for task in tasks {
        task.await.unwrap();
    }
    let (_, player) = get(&app, "/v1/boards/demo-score/players/alice").await;
    assert_eq!(player["score"], 100);
}

#[tokio::test]
async fn score_boundaries_and_custom_bounds_are_enforced_without_mutation() {
    let app = router(
        Leaderboards::new(vec![BoardDefinition {
            id: "bounded".into(),
            higher_is_better: true,
            min_score: 0,
            max_score: 100,
        }])
        .unwrap(),
    );
    submit(&app, "bounded", "alice", 0).await;
    submit(&app, "bounded", "alice", 100).await;
    for score in [-1, 101, MAX_SCORE + 1, i64::MIN, i64::MAX] {
        let body = json!({"player_id": "alice", "score": score}).to_string();
        let (status, error) = request(&app, "POST", "/v1/boards/bounded/scores", &body, true).await;
        assert_eq!(status, StatusCode::BAD_REQUEST);
        assert_eq!(error["error"]["code"], "score_out_of_range");
    }
    let (_, retained) = get(&app, "/v1/boards/bounded/players/alice").await;
    assert_eq!(retained["score"], 100);

    let app = self::app();
    submit(&app, "demo-score", "low", -MAX_SCORE).await;
    submit(&app, "demo-score", "high", MAX_SCORE).await;
}

#[tokio::test]
async fn malformed_json_and_wrong_field_types_are_refused() {
    let app = app();
    for body in [
        "{",
        "null",
        "[]",
        "{}",
        r#"{"player_id":"alice"}"#,
        r#"{"player_id":1,"score":42}"#,
        r#"{"player_id":"alice","score":"42"}"#,
        r#"{"player_id":"alice","score":42.0}"#,
        r#"{"player_id":"alice","score":9223372036854775808}"#,
        r#"{"player_id":"alice","score":42,"extra":true}"#,
        r#"{"player_id":"alice","score":42,"score":43}"#,
    ] {
        let (status, error) =
            request(&app, "POST", "/v1/boards/demo-score/scores", body, true).await;
        assert_eq!(status, StatusCode::BAD_REQUEST, "{body}");
        assert_eq!(error["error"]["code"], "invalid_json", "{body}");
    }
    assert_eq!(
        get(&app, "/v1/boards/demo-score/scores").await.1,
        json!({"entries": []})
    );
}

#[tokio::test]
async fn identifiers_are_validated_at_the_boundary() {
    let app = app();
    for player in ["", "Alice", "a b", "../alice", "é", &"a".repeat(65)] {
        let body = json!({"player_id": player, "score": 42}).to_string();
        let (status, error) =
            request(&app, "POST", "/v1/boards/demo-score/scores", &body, true).await;
        assert_eq!(status, StatusCode::BAD_REQUEST, "{player}");
        assert_eq!(error["error"]["code"], "invalid_id");
    }
    submit(&app, "demo-score", &"a".repeat(64), 42).await;
    for uri in [
        "/v1/boards/Bad/scores",
        "/v1/boards/demo-score/players/Alice",
    ] {
        let (status, error) = get(&app, uri).await;
        assert_eq!(status, StatusCode::BAD_REQUEST);
        assert_eq!(error["error"]["code"], "invalid_id");
    }
    let (status, error) = get(&app, "/v1/boards/%FF/scores").await;
    assert_eq!(status, StatusCode::BAD_REQUEST);
    assert_eq!(error["error"]["code"], "invalid_path");
}

#[tokio::test]
async fn invalid_limits_and_unknown_query_parameters_are_refused() {
    let app = app();
    for query in [
        "limit=0",
        "limit=101",
        "limit=-1",
        "limit=1.0",
        "limit=abc",
        "limit=",
        "limit=1&limit=2",
        "offset=0",
    ] {
        let (status, error) = get(&app, &format!("/v1/boards/demo-score/scores?{query}")).await;
        assert_eq!(status, StatusCode::BAD_REQUEST, "{query}");
        assert_eq!(error["error"]["code"], "invalid_query");
    }
}

#[tokio::test]
async fn missing_boards_players_routes_and_methods_return_json_errors() {
    let app = app();
    for (method, uri, status, code) in [
        (
            "GET",
            "/v1/boards/unknown/scores",
            StatusCode::NOT_FOUND,
            "board_not_found",
        ),
        (
            "GET",
            "/v1/boards/unknown/players/alice",
            StatusCode::NOT_FOUND,
            "board_not_found",
        ),
        (
            "GET",
            "/v1/boards/demo-score/players/alice",
            StatusCode::NOT_FOUND,
            "player_not_found",
        ),
        ("GET", "/missing", StatusCode::NOT_FOUND, "route_not_found"),
        (
            "DELETE",
            "/v1/boards/demo-score/scores",
            StatusCode::METHOD_NOT_ALLOWED,
            "method_not_allowed",
        ),
    ] {
        let (actual, response) = request(&app, method, uri, "", false).await;
        assert_eq!(actual, status);
        assert_eq!(response["error"]["code"], code);
    }
    let (status, error) = request(
        &app,
        "POST",
        "/v1/boards/unknown/scores",
        r#"{"player_id":"alice","score":42}"#,
        true,
    )
    .await;
    assert_eq!(status, StatusCode::NOT_FOUND);
    assert_eq!(error["error"]["code"], "board_not_found");
}

#[tokio::test]
async fn json_content_type_and_body_limit_are_enforced() {
    let app = app();
    let (status, error) = request(&app, "POST", "/v1/boards/demo-score/scores", "{}", false).await;
    assert_eq!(status, StatusCode::UNSUPPORTED_MEDIA_TYPE);
    assert_eq!(error["error"]["code"], "json_required");
    let body = json!({"player_id": "a".repeat(1024), "score": 42}).to_string();
    let (status, error) = request(&app, "POST", "/v1/boards/demo-score/scores", &body, true).await;
    assert_eq!(status, StatusCode::PAYLOAD_TOO_LARGE);
    assert_eq!(error["error"]["code"], "body_too_large");
}

#[tokio::test]
async fn score_body_limit_is_inclusive_and_refusals_do_not_change_the_best() {
    let app = app();
    let base = r#"{"player_id":"alice","score":42}"#;
    let exact = format!("{base}{}", " ".repeat(1024 - base.len()));
    let (status, _) = request(&app, "POST", "/v1/boards/demo-score/scores", &exact, true).await;
    assert_eq!(status, StatusCode::OK);
    let base = r#"{"player_id":"alice","score":99}"#;
    let excessive = format!("{base}{}", " ".repeat(1025 - base.len()));
    let (status, error) = request(
        &app,
        "POST",
        "/v1/boards/demo-score/scores",
        &excessive,
        true,
    )
    .await;
    assert_eq!(status, StatusCode::PAYLOAD_TOO_LARGE);
    assert_eq!(
        error,
        json!({"error": {
            "code": "body_too_large", "message": "The request body exceeds 1 KiB."
        }})
    );
    assert_eq!(
        get(&app, "/v1/boards/demo-score/players/alice").await.1["score"],
        42
    );
}

#[tokio::test]
async fn parameter_rejections_preserve_precedence_copy_and_stored_scores() {
    let app = app();
    submit(&app, "demo-score", "alice", 42).await;
    let expected_path =
        json!({"error": {"code": "invalid_path", "message": "The path is malformed."}});
    let (status, error) = get(&app, "/v1/boards/%FF/scores?limit=private-value").await;
    assert_eq!(status, StatusCode::BAD_REQUEST);
    assert_eq!(error, expected_path);
    let (status, error) = request(
        &app,
        "POST",
        "/v1/boards/%FF/scores",
        r#"{"player_id":"alice","score":99}"#,
        true,
    )
    .await;
    assert_eq!(status, StatusCode::BAD_REQUEST);
    assert_eq!(error, expected_path);
    let (status, error) = get(&app, "/v1/boards/demo-score/scores?limit=private-value").await;
    assert_eq!(status, StatusCode::BAD_REQUEST);
    assert_eq!(
        error,
        json!({"error": {
            "code": "invalid_query", "message": "The only query parameter is limit, an integer from 1 to 100."
        }})
    );
    assert_eq!(
        get(&app, "/v1/boards/demo-score/players/alice").await.1["score"],
        42
    );
}

#[tokio::test]
async fn configuration_defaults_and_strict_parsing_are_tested() {
    let definition: BoardDefinition =
        serde_json::from_value(json!({"id": "test", "higher_is_better": true})).unwrap();
    assert_eq!(definition.min_score, -MAX_SCORE);
    assert_eq!(definition.max_score, MAX_SCORE);
    assert!(
        serde_json::from_value::<BoardDefinition>(
            json!({"id": "test", "higher_is_better": true, "extra": 1})
        )
        .is_err()
    );
    assert!(
        serde_json::from_value::<BoardDefinition>(
            json!({"id": "test", "higher_is_better": "true"})
        )
        .is_err()
    );
    let definitions: Vec<BoardDefinition> =
        serde_json::from_str(include_str!("../../../boards.example.json")).unwrap();
    assert!(Leaderboards::new(definitions).is_ok());
    let first = app();
    submit(&first, "demo-score", "alice", 42).await;
    let fresh = app();
    assert_eq!(
        get(&fresh, "/v1/boards/demo-score/scores").await.1,
        json!({"entries": []})
    );
}
