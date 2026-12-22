use axum::http::StatusCode;

use super::http_test_support::{get, send_json, test_router};

#[tokio::test]
async fn health_returns_200() {
    let (router, _) = test_router();
    let (status, body) = get(&router, "/health").await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(body["status"], "ok");
}

#[tokio::test]
async fn error_responses_use_the_common_error_format() {
    let (router, _) = test_router();
    let (_, body) = send_json(&router, "POST", "/laps", "{}".to_owned()).await;
    assert!(body.get("success").is_none());
    assert!(body["error"]["code"].is_string());
    assert!(body["error"]["message"].is_string());
}

#[tokio::test]
async fn unknown_route_returns_404() {
    let (router, _) = test_router();
    let (status, body) = get(&router, "/no-existe").await;
    assert_eq!(status, StatusCode::NOT_FOUND);
    assert_eq!(body["error"]["code"], "route_not_found");
}

#[tokio::test]
async fn wrong_method_returns_405() {
    let (router, _) = test_router();
    let (status, body) = get(&router, "/laps").await;
    assert_eq!(status, StatusCode::METHOD_NOT_ALLOWED);
    assert_eq!(body["error"]["code"], "method_not_allowed");
}
