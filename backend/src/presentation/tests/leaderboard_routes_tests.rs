use axum::http::StatusCode;

use super::http_test_support::{
    LAP_ID, OTHER_LAP_ID, error_code, get, lap_json, send_json, test_router,
};
use crate::business::tests::fixtures::{VALLE, driver_slug};

#[tokio::test]
async fn leaderboard_returns_400_without_track_id() {
    let (router, _) = test_router();
    let (status, body) = get(&router, "/leaderboard").await;
    assert_eq!(status, StatusCode::BAD_REQUEST);
    assert_eq!(error_code(&body), "missing_track_id");
}

#[tokio::test]
async fn leaderboard_returns_400_for_malformed_updated_after() {
    let (router, _) = test_router();
    let (status, body) = get(
        &router,
        "/leaderboard?track_id=valle-andino&updated_after=ayer",
    )
    .await;
    assert_eq!(status, StatusCode::BAD_REQUEST);
    assert_eq!(error_code(&body), "invalid_updated_after");
}

#[tokio::test]
async fn leaderboard_returns_404_for_unknown_track() {
    let (router, _) = test_router();
    let (status, body) = get(&router, "/leaderboard?track_id=pista-fantasma").await;
    assert_eq!(status, StatusCode::NOT_FOUND);
    assert_eq!(error_code(&body), "track_not_found");
}

#[tokio::test]
async fn leaderboard_returns_positions_and_points() {
    let (router, repository) = test_router();
    send_json(
        &router,
        "POST",
        "/laps",
        lap_json(LAP_ID, driver_slug(0), VALLE, 80_000),
    )
    .await;
    repository.advance_clock(chrono::TimeDelta::seconds(1));
    send_json(
        &router,
        "POST",
        "/laps",
        lap_json(OTHER_LAP_ID, driver_slug(1), VALLE, 79_000),
    )
    .await;
    let (status, body) = get(&router, "/leaderboard?track_id=valle-andino").await;
    assert_eq!(status, StatusCode::OK);
    let data = &body["data"];
    assert_eq!(data["changed"], true);
    assert_eq!(data["entries"][0]["driver_id"], driver_slug(1));
    assert_eq!(data["entries"][0]["position"], 1);
    assert_eq!(data["entries"][0]["points"], 25);
    assert_eq!(data["entries"][0]["best_lap_ms"], 79_000);
    assert_eq!(data["entries"][1]["points"], 18);
}

#[tokio::test]
async fn leaderboard_returns_changed_false_when_cursor_is_current() {
    let (router, _) = test_router();
    send_json(
        &router,
        "POST",
        "/laps",
        lap_json(LAP_ID, driver_slug(0), VALLE, 80_000),
    )
    .await;
    let (_, first) = get(&router, "/leaderboard?track_id=valle-andino").await;
    let cursor = first["data"]["cursor"].as_str().expect("cursor").to_owned();
    let (status, second) = get(
        &router,
        &format!("/leaderboard?track_id=valle-andino&updated_after={cursor}"),
    )
    .await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(second["data"]["changed"], false);
    assert_eq!(second["data"]["cursor"], cursor.as_str());
    assert_eq!(second["data"]["entries"], serde_json::json!([]));
}

#[tokio::test]
async fn leaderboard_cursor_keeps_microseconds() {
    let (router, _) = test_router();
    send_json(
        &router,
        "POST",
        "/laps",
        lap_json(LAP_ID, driver_slug(0), VALLE, 80_000),
    )
    .await;
    let (_, body) = get(&router, "/leaderboard?track_id=valle-andino").await;
    let cursor = body["data"]["cursor"].as_str().expect("cursor");
    let fraction = cursor.split('.').nth(1).expect("parte fraccionaria");
    assert_eq!(fraction, "000000Z");
}

#[tokio::test]
async fn leaderboard_for_empty_track_returns_null_cursor() {
    let (router, _) = test_router();
    let (status, body) = get(&router, "/leaderboard?track_id=valle-andino").await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(body["data"]["changed"], true);
    assert!(body["data"]["cursor"].is_null());
    assert_eq!(body["data"]["entries"], serde_json::json!([]));
}
