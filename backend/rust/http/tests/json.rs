use std::io;

use axum::{
    body::{Body, to_bytes},
    extract::Request,
    http::StatusCode,
    response::IntoResponse,
};
use blueprints_http::{JsonBodyPolicy, read_json};
use futures_util::stream;
use serde::Deserialize;
use serde_json::{Value, json};

const POLICY: JsonBodyPolicy = JsonBodyPolicy {
    max_bytes: 64,
    invalid_message: "Provide a name and a whole score.",
    too_large_message: "The request body exceeds 64 bytes.",
};

#[derive(Debug, Deserialize, PartialEq)]
#[serde(deny_unknown_fields)]
struct Input {
    name: String,
    score: i64,
}

fn request(body: Body, content_type: Option<&str>) -> Request {
    let mut request = Request::builder();
    if let Some(value) = content_type {
        request = request.header("content-type", value);
    }
    request.body(body).unwrap()
}

async fn assert_rejected(request: Request, status: StatusCode, code: &str, message: &str) {
    let response = match read_json::<Input>(request, POLICY).await {
        Ok(value) => panic!("unexpectedly admitted {value:?}"),
        Err(error) => error.into_response(),
    };
    assert_eq!(response.status(), status);
    assert_eq!(response.headers()["content-type"], "application/json");
    let bytes = to_bytes(response.into_body(), 4096).await.unwrap();
    let body: Value = serde_json::from_slice(&bytes).unwrap();
    assert_eq!(body, json!({"error": {"code": code, "message": message}}));
}

async fn admitted(request: Request) -> Input {
    match read_json(request, POLICY).await {
        Ok(value) => value,
        Err(_) => panic!("expected typed JSON admission"),
    }
}

#[tokio::test]
async fn selected_dto_owns_fields_and_strictness_without_echoing_input() {
    assert_eq!(
        admitted(request(
            Body::from(r#"{"name":"alice","score":7}"#),
            Some("application/json")
        ))
        .await,
        Input {
            name: "alice".into(),
            score: 7
        }
    );
    for body in [
        "",
        "{",
        "null",
        "[]",
        "{}",
        r#"{"name":"private-input","score":"7"}"#,
        r#"{"name":"alice","score":7.0}"#,
        r#"{"name":"alice","score":7,"extra":true}"#,
        r#"{"name":"alice","score":7,"score":8}"#,
        r#"{"name":"alice","score":7} false"#,
    ] {
        assert_rejected(
            request(Body::from(body), Some("application/json")),
            StatusCode::BAD_REQUEST,
            "invalid_json",
            POLICY.invalid_message,
        )
        .await;
    }
}

#[tokio::test]
async fn media_type_admission_matches_json_semantics() {
    for media in [
        "application/json",
        "application/json; charset=utf-8",
        "application/example+json",
    ] {
        assert_eq!(
            admitted(request(
                Body::from(r#"{"name":"alice","score":7}"#),
                Some(media)
            ))
            .await
            .score,
            7
        );
    }
    for media in [
        None,
        Some("text/plain"),
        Some("application/xml"),
        Some("invalid"),
    ] {
        assert_rejected(
            request(Body::from("private malformed input"), media),
            StatusCode::UNSUPPORTED_MEDIA_TYPE,
            "json_required",
            "Use Content-Type: application/json.",
        )
        .await;
    }
}

#[tokio::test]
async fn exact_byte_limit_accepts_whitespace_and_counts_utf8_bytes() {
    let base = r#"{"name":"é","score":7}"#;
    let exact = format!("{base}{}", " ".repeat(POLICY.max_bytes - base.len()));
    assert_eq!(exact.len(), POLICY.max_bytes);
    assert_eq!(
        admitted(request(Body::from(exact.clone()), Some("application/json")))
            .await
            .name,
        "é"
    );
    assert_rejected(
        request(Body::from(format!("{exact} ")), Some("application/json")),
        StatusCode::PAYLOAD_TOO_LARGE,
        "body_too_large",
        POLICY.too_large_message,
    )
    .await;
}

#[tokio::test]
async fn streamed_bodies_are_bounded_without_trusting_content_length() {
    let body = Body::from_stream(stream::iter([
        Ok::<_, io::Error>(r#"{"name":"alice","#),
        Ok(r#""score":7}"#),
    ]));
    assert_eq!(
        admitted(request(body, Some("application/json")))
            .await
            .score,
        7
    );
    for content_length in [None, Some("1")] {
        let body = Body::from_stream(stream::iter([
            Ok::<_, io::Error>(r#"{"name":"alice","score":7}"#.to_owned()),
            Ok(" ".repeat(POLICY.max_bytes)),
        ]));
        let mut request = request(body, Some("application/json"));
        if let Some(value) = content_length {
            request
                .headers_mut()
                .insert("content-length", value.parse().unwrap());
        }
        assert_rejected(
            request,
            StatusCode::PAYLOAD_TOO_LARGE,
            "body_too_large",
            POLICY.too_large_message,
        )
        .await;
    }
}

#[tokio::test]
async fn body_read_failure_keeps_dependency_details_out_of_the_response() {
    let body = Body::from_stream(stream::iter([Err::<String, _>(io::Error::other(
        "private transport diagnostics",
    ))]));
    assert_rejected(
        request(body, Some("application/json")),
        StatusCode::BAD_REQUEST,
        "invalid_json",
        POLICY.invalid_message,
    )
    .await;
}
