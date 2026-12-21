use axum::http::StatusCode;

use super::http_test_support::{
    LAP_ID, error_code, lap_json, send_json, send_without_content_type, test_router,
};
use crate::business::tests::fixtures::{VALLE, driver_slug};

#[tokio::test]
async fn post_laps_returns_201_for_new_lap() {
    let (router, _) = test_router();
    let (status, body) = send_json(
        &router,
        "POST",
        "/laps",
        lap_json(LAP_ID, driver_slug(0), VALLE, 78_532),
    )
    .await;
    assert_eq!(status, StatusCode::CREATED);
    assert_eq!(body["success"], true);
    assert_eq!(body["data"]["outcome"], "created");
    assert_eq!(body["data"]["lap"]["lap_ms"], 78_532);
    assert_eq!(
        body["data"]["lap"]["recorded_at"],
        "2026-12-21T18:25:01.123Z"
    );
    assert!(body["error"].is_null());
}

#[tokio::test]
async fn post_laps_returns_200_with_existing_lap_on_identical_retry() {
    let (router, _) = test_router();
    let lap = lap_json(LAP_ID, driver_slug(0), VALLE, 78_532);
    send_json(&router, "POST", "/laps", lap.clone()).await;
    let (status, body) = send_json(&router, "POST", "/laps", lap).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(body["data"]["outcome"], "already_registered");
}

#[tokio::test]
async fn post_laps_returns_409_on_same_id_with_different_content() {
    let (router, _) = test_router();
    send_json(
        &router,
        "POST",
        "/laps",
        lap_json(LAP_ID, driver_slug(0), VALLE, 78_532),
    )
    .await;
    let (status, body) = send_json(
        &router,
        "POST",
        "/laps",
        lap_json(LAP_ID, driver_slug(0), VALLE, 79_000),
    )
    .await;
    assert_eq!(status, StatusCode::CONFLICT);
    assert_eq!(error_code(&body), "lap_id_conflict");
}

#[tokio::test]
async fn post_laps_returns_422_when_lap_ms_is_40000() {
    let (router, _) = test_router();
    let (status, body) = send_json(
        &router,
        "POST",
        "/laps",
        lap_json(LAP_ID, driver_slug(0), VALLE, 40_000),
    )
    .await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(error_code(&body), "lap_ms_below_minimum");
}

#[tokio::test]
async fn post_laps_returns_422_for_unknown_driver() {
    let (router, _) = test_router();
    let (status, body) = send_json(
        &router,
        "POST",
        "/laps",
        lap_json(LAP_ID, "piloto-fantasma", VALLE, 78_532),
    )
    .await;
    assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(error_code(&body), "unknown_driver");
}

#[tokio::test]
async fn post_laps_returns_400_for_malformed_uuid() {
    let (router, _) = test_router();
    let (status, body) = send_json(
        &router,
        "POST",
        "/laps",
        lap_json("no-es-uuid", driver_slug(0), VALLE, 78_532),
    )
    .await;
    assert_eq!(status, StatusCode::BAD_REQUEST);
    assert_eq!(error_code(&body), "invalid_body");
}

#[tokio::test]
async fn post_laps_returns_400_for_invalid_json() {
    let (router, _) = test_router();
    let (status, body) = send_json(&router, "POST", "/laps", "{\"id\": ".to_owned()).await;
    assert_eq!(status, StatusCode::BAD_REQUEST);
    assert_eq!(error_code(&body), "invalid_body");
}

#[tokio::test]
async fn post_laps_returns_400_when_field_missing() {
    let (router, _) = test_router();
    let body = format!("{{\"id\":\"{LAP_ID}\",\"driver_id\":\"lucia-ferran\",\"lap_ms\":78532}}");
    let (status, response) = send_json(&router, "POST", "/laps", body).await;
    assert_eq!(status, StatusCode::BAD_REQUEST);
    assert_eq!(error_code(&response), "invalid_body");
}

#[tokio::test]
async fn post_laps_returns_400_for_unknown_field() {
    let (router, _) = test_router();
    let mut lap = super::http_test_support::lap_value(LAP_ID, driver_slug(0), VALLE, 78_532);
    lap["telemetry"] = serde_json::json!({"speed": 300});
    let (status, body) = send_json(&router, "POST", "/laps", lap.to_string()).await;
    assert_eq!(status, StatusCode::BAD_REQUEST);
    assert_eq!(error_code(&body), "invalid_body");
}

#[tokio::test]
async fn post_laps_returns_415_without_json_content_type() {
    let (router, _) = test_router();
    let (status, body) = send_without_content_type(
        &router,
        "/laps",
        lap_json(LAP_ID, driver_slug(0), VALLE, 78_532),
    )
    .await;
    assert_eq!(status, StatusCode::UNSUPPORTED_MEDIA_TYPE);
    assert_eq!(error_code(&body), "unsupported_media_type");
}

#[tokio::test]
async fn post_laps_returns_503_without_leaking_internal_details() {
    let (router, repository) = test_router();
    repository.set_unavailable(true);
    let (status, body) = send_json(
        &router,
        "POST",
        "/laps",
        lap_json(LAP_ID, driver_slug(0), VALLE, 78_532),
    )
    .await;
    assert_eq!(status, StatusCode::SERVICE_UNAVAILABLE);
    assert_eq!(error_code(&body), "storage_unavailable");
    let message = body["error"]["message"].as_str().unwrap_or_default();
    assert!(!message.contains("memoria"));
}
