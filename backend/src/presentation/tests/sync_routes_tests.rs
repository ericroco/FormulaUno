use axum::http::StatusCode;
use serde_json::{Value, json};

use super::http_test_support::{
    LAP_ID, OTHER_LAP_ID, error_code, lap_json, lap_value, send_json, test_router,
};
use crate::business::tests::fixtures::{VALLE, driver_slug};

fn batch(laps: Vec<Value>) -> String {
    json!({ "laps": laps }).to_string()
}

#[tokio::test]
async fn sync_batch_returns_200_with_mixed_item_results() {
    let (router, _) = test_router();
    send_json(
        &router,
        "POST",
        "/laps",
        lap_json(OTHER_LAP_ID, driver_slug(1), VALLE, 80_000),
    )
    .await;
    let body = batch(vec![
        lap_value(LAP_ID, driver_slug(0), VALLE, 78_532),
        lap_value(OTHER_LAP_ID, driver_slug(1), VALLE, 80_000),
        lap_value(
            "2f8b6c1e-6a4d-4c2b-9a51-3c1f2d7e9a12",
            driver_slug(2),
            VALLE,
            35_000,
        ),
    ]);
    let (status, response) = send_json(&router, "POST", "/sync/batch", body).await;
    assert_eq!(status, StatusCode::OK);
    let data = &response["data"];
    assert_eq!(
        data["summary"],
        json!({"accepted": 1, "duplicate": 1, "rejected": 1})
    );
    assert_eq!(data["results"][0]["status"], "accepted");
    assert_eq!(data["results"][1]["status"], "duplicate");
    assert_eq!(data["results"][2]["status"], "rejected");
    assert_eq!(data["results"][2]["reason"]["code"], "lap_ms_below_minimum");
    assert_eq!(data["results"][2]["index"], 2);
}

#[tokio::test]
async fn sync_batch_rejects_malformed_item_as_invalid_format_without_failing_others() {
    let (router, repository) = test_router();
    let body = batch(vec![
        json!({"id": "no-es-uuid", "driver_id": "x", "track_id": "y", "lap_ms": 1, "recorded_at": "z"}),
        lap_value(LAP_ID, driver_slug(0), VALLE, 78_532),
    ]);
    let (status, response) = send_json(&router, "POST", "/sync/batch", body).await;
    assert_eq!(status, StatusCode::OK);
    let results = &response["data"]["results"];
    assert_eq!(results[0]["status"], "rejected");
    assert_eq!(results[0]["reason"]["code"], "invalid_format");
    assert!(results[0]["id"].is_null());
    assert_eq!(results[1]["status"], "accepted");
    assert_eq!(results[1]["id"], LAP_ID);
    assert_eq!(repository.stored_lap_count(), 1);
}

#[tokio::test]
async fn sync_batch_with_empty_list_returns_empty_results() {
    let (router, _) = test_router();
    let (status, response) = send_json(&router, "POST", "/sync/batch", batch(Vec::new())).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(response["data"]["results"], json!([]));
}

#[tokio::test]
async fn sync_batch_returns_400_when_exceeding_200_items() {
    let (router, _) = test_router();
    let laps = (0..201)
        .map(|index| {
            lap_value(
                &format!("00000000-0000-0000-0000-{index:012}"),
                driver_slug(0),
                VALLE,
                78_532,
            )
        })
        .collect();
    let (status, response) = send_json(&router, "POST", "/sync/batch", batch(laps)).await;
    assert_eq!(status, StatusCode::BAD_REQUEST);
    assert_eq!(error_code(&response), "batch_too_large");
}

#[tokio::test]
async fn sync_batch_returns_413_when_body_exceeds_limit() {
    let (router, _) = test_router();
    let oversized_driver = "a".repeat(300 * 1024);
    let body = batch(vec![lap_value(LAP_ID, &oversized_driver, VALLE, 78_532)]);
    let (status, response) = send_json(&router, "POST", "/sync/batch", body).await;
    assert_eq!(status, StatusCode::PAYLOAD_TOO_LARGE);
    assert_eq!(error_code(&response), "payload_too_large");
}

#[tokio::test]
async fn sync_batch_returns_503_when_storage_unavailable() {
    let (router, repository) = test_router();
    repository.set_unavailable(true);
    let body = batch(vec![lap_value(LAP_ID, driver_slug(0), VALLE, 78_532)]);
    let (status, response) = send_json(&router, "POST", "/sync/batch", body).await;
    assert_eq!(status, StatusCode::SERVICE_UNAVAILABLE);
    assert_eq!(error_code(&response), "storage_unavailable");
}

#[tokio::test]
async fn sync_batch_rejects_ancient_recorded_at_without_failing_others() {
    let (router, _) = test_router();
    let valid: Value =
        serde_json::from_str(&lap_json(LAP_ID, driver_slug(0), VALLE, 78_532)).expect("json");
    let mut ancient = valid.clone();
    ancient["id"] = json!("0f8b6c1e-6a4d-4c2b-9a51-3c1f2d7e9aff");
    ancient["recorded_at"] = json!("-5000-01-01T00:00:00Z");
    let (status, body) =
        send_json(&router, "POST", "/sync/batch", batch(vec![ancient, valid])).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(
        body["data"]["results"][0]["reason"]["code"],
        "recorded_at_before_epoch"
    );
    assert_eq!(body["data"]["results"][1]["status"], "accepted");
}
