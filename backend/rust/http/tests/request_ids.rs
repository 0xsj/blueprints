use std::{
    collections::BTreeSet,
    io,
    sync::{
        Arc,
        atomic::{AtomicBool, AtomicU64, Ordering},
    },
};

use axum::{
    Json, Router,
    body::{Body, to_bytes},
    extract::Request,
    http::{HeaderValue, StatusCode},
    response::{IntoResponse, Response},
    routing::get,
};
use blueprints_http::{
    ApiError, REQUEST_ID_HEADER, RandomRequestIds, RequestId, RequestIdSource, with_request_ids,
};
use blueprints_shared::errors::{Failure, Kind};
use serde_json::{Value, json};
use tower::ServiceExt;

#[derive(Default)]
struct Sequence(AtomicU64);

impl RequestIdSource for Sequence {
    fn generate(&self) -> Result<RequestId, Failure> {
        let value = self.0.fetch_add(1, Ordering::Relaxed) + 1;
        Ok(RequestId::from_bytes(u128::from(value).to_be_bytes()))
    }
}

async fn inspect(request: Request) -> Json<Value> {
    let id = request
        .extensions()
        .get::<RequestId>()
        .expect("assigned metadata");
    Json(
        json!({"id": id.to_string(), "inbound_header": request.headers().contains_key(REQUEST_ID_HEADER)}),
    )
}

async fn body(response: Response) -> Value {
    let bytes = to_bytes(response.into_body(), 4096).await.unwrap();
    serde_json::from_slice(&bytes).unwrap()
}

fn header(response: &Response) -> String {
    let value = response.headers()[REQUEST_ID_HEADER].to_str().unwrap();
    assert_eq!(value.len(), 32);
    assert!(
        value
            .bytes()
            .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(&byte))
    );
    assert_eq!(
        response.headers().get_all(REQUEST_ID_HEADER).iter().count(),
        1
    );
    assert_eq!(
        response
            .extensions()
            .get::<RequestId>()
            .unwrap()
            .to_string(),
        value
    );
    value.into()
}

#[test]
fn request_id_has_a_fixed_header_safe_representation() {
    let id = RequestId::from_bytes([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]);
    assert_eq!(id.to_string(), "000102030405060708090a0b0c0d0e0f");
}

#[tokio::test]
async fn assignment_replaces_inbound_headers_and_typed_metadata_for_each_request() {
    let source = Arc::new(Sequence::default());
    let app = with_request_ids(Router::new().route("/", get(inspect)), source.clone());
    for expected in [1_u128, 2] {
        let mut request = Request::builder().uri("/").body(Body::empty()).unwrap();
        request.headers_mut().append(
            REQUEST_ID_HEADER,
            HeaderValue::from_static("client-selected"),
        );
        request
            .headers_mut()
            .append(REQUEST_ID_HEADER, HeaderValue::from_bytes(&[0xff]).unwrap());
        request
            .extensions_mut()
            .insert(RequestId::from_bytes([255; 16]));
        let response = app.clone().oneshot(request).await.unwrap();
        let id = header(&response);
        assert_eq!(
            id,
            RequestId::from_bytes(expected.to_be_bytes()).to_string()
        );
        assert_eq!(
            body(response).await,
            json!({"id": id, "inbound_header": false})
        );
    }
    assert_eq!(source.0.load(Ordering::Relaxed), 2);
}

#[tokio::test]
async fn successful_and_error_responses_including_fallbacks_receive_metadata() {
    let app = with_request_ids(
        Router::new()
            .route("/", get(|| async { Json(json!({"ok": true})) }))
            .route(
                "/invalid",
                get(|| async {
                    ApiError::new(StatusCode::BAD_REQUEST, "example.invalid", "Public copy.")
                }),
            )
            .route(
                "/internal",
                get(|| async {
                    ApiError::new(
                        StatusCode::INTERNAL_SERVER_ERROR,
                        "example.internal",
                        "Public copy.",
                    )
                }),
            ),
        Arc::new(Sequence::default()),
    );
    let mut seen = BTreeSet::new();
    for (method, uri, status) in [
        ("GET", "/", StatusCode::OK),
        ("GET", "/missing", StatusCode::NOT_FOUND),
        ("POST", "/", StatusCode::METHOD_NOT_ALLOWED),
        ("GET", "/invalid", StatusCode::BAD_REQUEST),
        ("GET", "/internal", StatusCode::INTERNAL_SERVER_ERROR),
    ] {
        let request = Request::builder()
            .method(method)
            .uri(uri)
            .body(Body::empty())
            .unwrap();
        let response = app.clone().oneshot(request).await.unwrap();
        assert_eq!(response.status(), status);
        assert!(seen.insert(header(&response)));
    }
}

#[tokio::test]
async fn downstream_response_metadata_cannot_replace_the_assigned_id() {
    let app = with_request_ids(
        Router::new().route(
            "/",
            get(|| async {
                let mut response = Json(json!({"ok": true})).into_response();
                response
                    .headers_mut()
                    .append(REQUEST_ID_HEADER, HeaderValue::from_static("downstream"));
                response
                    .headers_mut()
                    .append(REQUEST_ID_HEADER, HeaderValue::from_static("duplicate"));
                response
                    .extensions_mut()
                    .insert(RequestId::from_bytes([255; 16]));
                response
            }),
        ),
        Arc::new(Sequence::default()),
    );
    let response = app.oneshot(Request::new(Body::empty())).await.unwrap();
    assert_eq!(
        header(&response),
        RequestId::from_bytes(1_u128.to_be_bytes()).to_string()
    );
    assert_eq!(body(response).await, json!({"ok": true}));
}

struct Unavailable;

impl RequestIdSource for Unavailable {
    fn generate(&self) -> Result<RequestId, Failure> {
        Err(Failure::new(
            Kind::Unavailable,
            "http.request_id_unavailable",
            "The request could not be processed.",
        )
        .with_cause(io::Error::other("private random-source diagnostics")))
    }
}

#[tokio::test]
async fn generation_failure_stops_the_handler_without_echoing_an_id_or_diagnostics() {
    let called = Arc::new(AtomicBool::new(false));
    let handler_called = called.clone();
    let app = with_request_ids(
        Router::new().route(
            "/",
            get(move || {
                let called = handler_called.clone();
                async move {
                    called.store(true, Ordering::Relaxed);
                    Json(json!({"ok": true}))
                }
            }),
        ),
        Arc::new(Unavailable),
    );
    let request = Request::builder()
        .header(REQUEST_ID_HEADER, "client-selected")
        .body(Body::empty())
        .unwrap();
    let response = app.oneshot(request).await.unwrap();
    assert_eq!(response.status(), StatusCode::SERVICE_UNAVAILABLE);
    assert!(!called.load(Ordering::Relaxed));
    assert!(!response.headers().contains_key(REQUEST_ID_HEADER));
    assert!(response.extensions().get::<RequestId>().is_none());
    assert_eq!(
        body(response).await,
        json!({"error": {
            "code": "http.request_id_unavailable", "message": "The request could not be processed."
        }})
    );
}

#[tokio::test]
async fn concurrent_requests_keep_their_assigned_metadata_isolated() {
    let app = with_request_ids(
        Router::new().route("/", get(inspect)),
        Arc::new(Sequence::default()),
    );
    let mut tasks = Vec::new();
    for _ in 0..32 {
        let app = app.clone();
        tasks.push(tokio::spawn(async move {
            let response = app.oneshot(Request::new(Body::empty())).await.unwrap();
            let id = header(&response);
            assert_eq!(body(response).await["id"], id);
            id
        }));
    }
    let mut ids = BTreeSet::new();
    for task in tasks {
        assert!(ids.insert(task.await.unwrap()));
    }
    assert_eq!(ids.len(), 32);
}

#[test]
fn operating_system_source_produces_well_formed_metadata() {
    let id = RandomRequestIds.generate().expect("local random source");
    let text = id.to_string();
    assert_eq!(text.len(), 32);
    assert!(
        text.bytes()
            .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(&byte))
    );
}
