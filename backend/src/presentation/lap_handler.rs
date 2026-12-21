use std::sync::Arc;

use axum::Json;
use axum::extract::State;
use axum::extract::rejection::JsonRejection;
use axum::http::StatusCode;

use super::api_error::ApiError;
use super::envelope::ApiEnvelope;
use super::lap_dto::{LapRegistrationResponse, LapRequest};
use crate::business::{RaceRepository, RaceService};

pub async fn register_lap<R: RaceRepository>(
    State(service): State<Arc<RaceService<R>>>,
    payload: Result<Json<LapRequest>, JsonRejection>,
) -> Result<(StatusCode, Json<ApiEnvelope<LapRegistrationResponse>>), ApiError> {
    let Json(request) = payload?;
    let registration = service.register_lap(request.into()).await?;
    let (status, response) = LapRegistrationResponse::from_registration(&registration);
    Ok((status, Json(ApiEnvelope::ok(response))))
}
