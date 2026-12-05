use axum::{
    Json, Router,
    body::{Body, to_bytes},
    extract::Request,
    http::StatusCode,
    response::{IntoResponse, Response},
    routing::get,
};
use blueprints_http::{ApiError, read_path, read_query};
use serde::Deserialize;
use serde_json::{Value, json};
use tower::ServiceExt;

const INVALID_PATH: &str = "The path is not valid.";
const INVALID_QUERY: &str = "Use the admitted search parameters.";

async fn response_json(response: Response) -> (StatusCode, Value) {
    let status = response.status();
    assert_eq!(response.headers()["content-type"], "application/json");
    let bytes = to_bytes(response.into_body(), 4096).await.unwrap();
    (status, serde_json::from_slice(&bytes).unwrap())
}

async fn call(app: &Router, uri: &str) -> (StatusCode, Value) {
    let response = app
        .clone()
        .oneshot(Request::builder().uri(uri).body(Body::empty()).unwrap())
        .await
        .unwrap();
    response_json(response).await
}

async fn name(request: Request) -> Result<Json<Value>, ApiError> {
    let (mut parts, _) = request.into_parts();
    let value: String = read_path(&mut parts, INVALID_PATH).await?;
    Ok(Json(json!({"name": value})))
}

async fn pair(request: Request) -> Result<Json<Value>, ApiError> {
    let (mut parts, _) = request.into_parts();
    let (name, number): (String, u32) = read_path(&mut parts, INVALID_PATH).await?;
    Ok(Json(json!({"name": name, "number": number})))
}

#[tokio::test]
async fn matched_paths_decode_scalars_tuples_and_percent_encoding_once() {
    let app = Router::new()
        .route("/names/{name}", get(name))
        .route("/pairs/{name}/{number}", get(pair));
    assert_eq!(
        call(&app, "/names/hello%20world").await,
        (StatusCode::OK, json!({"name": "hello world"}))
    );
    assert_eq!(
        call(&app, "/names/%252F").await,
        (StatusCode::OK, json!({"name": "%2F"}))
    );
    assert_eq!(
        call(&app, "/pairs/%C3%A9/7").await,
        (StatusCode::OK, json!({"name": "é", "number": 7}))
    );
}

#[tokio::test]
async fn invalid_utf8_and_typed_path_values_return_approved_copy() {
    let app = Router::new()
        .route("/names/{name}", get(name))
        .route("/pairs/{name}/{number}", get(pair));
    for uri in ["/names/%FF", "/pairs/alice/private-not-a-number"] {
        assert_eq!(
            call(&app, uri).await,
            (
                StatusCode::BAD_REQUEST,
                json!({"error": {
                    "code": "invalid_path", "message": INVALID_PATH
                }})
            )
        );
    }
}

#[tokio::test]
async fn path_configuration_errors_are_internal_with_private_details() {
    // Two captures cannot be decoded into the scalar type selected by this handler.
    let app = Router::new().route("/misconfigured/{first}/{second}", get(name));
    let expected = (
        StatusCode::INTERNAL_SERVER_ERROR,
        json!({"error": {
            "code": "http.path_configuration", "message": "The request could not be processed."
        }}),
    );
    assert_eq!(
        call(&app, "/misconfigured/private-a/private-b").await,
        expected
    );
    let (mut parts, _) = Request::new(Body::empty()).into_parts();
    let error = match read_path::<String>(&mut parts, INVALID_PATH).await {
        Ok(_) => panic!("expected missing route metadata to be internal"),
        Err(error) => error,
    };
    assert_eq!(response_json(error.into_response()).await, expected);
}

#[derive(Debug, Deserialize, PartialEq)]
#[serde(deny_unknown_fields)]
struct Search {
    #[serde(default)]
    term: String,
    #[serde(default = "default_count")]
    count: usize,
}

fn default_count() -> usize {
    3
}

#[tokio::test]
async fn query_dto_owns_defaults_fields_and_value_ranges() {
    for (uri, expected) in [
        (
            "/search",
            Search {
                term: "".into(),
                count: 3,
            },
        ),
        (
            "/search?term=hello+world&count=7",
            Search {
                term: "hello world".into(),
                count: 7,
            },
        ),
        (
            "/search?term=%C3%A9%20%25&count=999",
            Search {
                term: "é %".into(),
                count: 999,
            },
        ),
    ] {
        let value: Search = match read_query(&uri.parse().unwrap(), INVALID_QUERY) {
            Ok(value) => value,
            Err(_) => panic!("expected valid query: {uri}"),
        };
        assert_eq!(value, expected);
    }
}

#[tokio::test]
async fn strict_query_decode_failures_do_not_expose_values_or_parser_text() {
    for query in [
        "count=private-value",
        "count=-1",
        "count=1.0",
        "count=",
        "count=1&count=2",
        "unknown=private-value",
    ] {
        let uri = format!("/search?{query}").parse().unwrap();
        let error = match read_query::<Search>(&uri, INVALID_QUERY) {
            Ok(value) => panic!("unexpectedly admitted {value:?}"),
            Err(error) => error,
        };
        assert_eq!(
            response_json(error.into_response()).await,
            (
                StatusCode::BAD_REQUEST,
                json!({"error": {
                    "code": "invalid_query", "message": INVALID_QUERY
                }})
            )
        );
    }
}
