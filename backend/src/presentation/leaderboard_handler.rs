use std::sync::Arc;

use axum::Json;
use axum::extract::rejection::QueryRejection;
use axum::extract::{Query, State};

use super::api_error::ApiError;
use super::envelope::ApiEnvelope;
use super::leaderboard_dto::{LeaderboardParams, LeaderboardResponse};
use super::timestamps::parse_updated_after;
use crate::business::{RaceRepository, RaceService};

pub async fn leaderboard<R: RaceRepository>(
    State(service): State<Arc<RaceService<R>>>,
    params: Result<Query<LeaderboardParams>, QueryRejection>,
) -> Result<Json<ApiEnvelope<LeaderboardResponse>>, ApiError> {
    let Query(params) = params?;
    let track_id = params
        .track_id
        .filter(|raw| !raw.trim().is_empty())
        .ok_or_else(|| ApiError::bad_request("missing_track_id", "falta el parámetro track_id"))?;
    let updated_after = params
        .updated_after
        .as_deref()
        .map(parse_updated_after)
        .transpose()?;
    let view = service.leaderboard(&track_id, updated_after).await?;
    Ok(Json(ApiEnvelope::ok(LeaderboardResponse::from(view))))
}
