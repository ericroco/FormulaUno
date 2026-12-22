use axum::Json;
use axum::http::StatusCode;
use serde::Serialize;

use super::api_error::ApiError;
use super::envelope::ApiEnvelope;

#[derive(Debug, Serialize)]
pub struct HealthResponse {
    pub status: &'static str,
}

pub async fn health() -> Json<ApiEnvelope<HealthResponse>> {
    Json(ApiEnvelope::ok(HealthResponse { status: "ok" }))
}

pub async fn method_not_allowed() -> ApiError {
    ApiError::new(
        StatusCode::METHOD_NOT_ALLOWED,
        "method_not_allowed",
        "la ruta existe, pero no admite ese método HTTP",
    )
}

pub async fn route_not_found() -> ApiError {
    ApiError::new(
        StatusCode::NOT_FOUND,
        "route_not_found",
        "la ruta solicitada no existe",
    )
}
