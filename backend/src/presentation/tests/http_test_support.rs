use axum::Router;
use axum::body::Body;
use axum::http::{Request, StatusCode, header};
use serde_json::{Value, json};
use tower::ServiceExt;

use crate::business::RaceService;
use crate::business::in_memory_race_repository::InMemoryRaceRepository;
use crate::business::tests::fixtures::{instant, sample_catalog};
use crate::presentation::build_router;

pub const LAP_ID: &str = "0f8b6c1e-6a4d-4c2b-9a51-3c1f2d7e9a10";
pub const OTHER_LAP_ID: &str = "0f8b6c1e-6a4d-4c2b-9a51-3c1f2d7e9a11";

pub fn test_router() -> (Router, InMemoryRaceRepository) {
    let repository = InMemoryRaceRepository::with_catalog(sample_catalog(), instant(0));
    (
        build_router(RaceService::new(repository.clone())),
        repository,
    )
}

pub fn lap_value(id: &str, driver: &str, track: &str, lap_ms: i64) -> Value {
    json!({
        "id": id,
        "driver_id": driver,
        "track_id": track,
        "lap_ms": lap_ms,
        "recorded_at": "2026-12-21T18:25:01.123Z"
    })
}

pub fn lap_json(id: &str, driver: &str, track: &str, lap_ms: i64) -> String {
    lap_value(id, driver, track, lap_ms).to_string()
}

pub async fn send_json(
    router: &Router,
    method: &str,
    uri: &str,
    body: String,
) -> (StatusCode, Value) {
    let request = Request::builder()
        .method(method)
        .uri(uri)
        .header(header::CONTENT_TYPE, "application/json")
        .body(Body::from(body))
        .expect("petición de prueba");
    send(router, request).await
}

pub async fn send_without_content_type(
    router: &Router,
    uri: &str,
    body: String,
) -> (StatusCode, Value) {
    let request = Request::builder()
        .method("POST")
        .uri(uri)
        .body(Body::from(body))
        .expect("petición de prueba");
    send(router, request).await
}

pub async fn get(router: &Router, uri: &str) -> (StatusCode, Value) {
    let request = Request::builder()
        .method("GET")
        .uri(uri)
        .body(Body::empty())
        .expect("petición de prueba");
    send(router, request).await
}

async fn send(router: &Router, request: Request<Body>) -> (StatusCode, Value) {
    let response = router
        .clone()
        .oneshot(request)
        .await
        .expect("respuesta del router");
    let status = response.status();
    let bytes = axum::body::to_bytes(response.into_body(), usize::MAX)
        .await
        .expect("cuerpo de la respuesta");
    (
        status,
        serde_json::from_slice(&bytes).unwrap_or(Value::Null),
    )
}

pub fn error_code(body: &Value) -> &str {
    body["error"]["code"].as_str().unwrap_or_default()
}
