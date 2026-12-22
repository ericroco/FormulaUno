use std::sync::Arc;

use axum::Json;
use axum::extract::State;
use axum::extract::rejection::JsonRejection;

use super::api_error::ApiError;
use super::sync_dto::{
    MAX_LAPS_PER_SYNC_BATCH, ParsedBatch, SyncBatchRequest, SyncBatchResponse, merge_batch_results,
    parse_batch_items,
};
use crate::business::{RaceRepository, RaceService};

pub async fn sync_batch<R: RaceRepository>(
    State(service): State<Arc<RaceService<R>>>,
    payload: Result<Json<SyncBatchRequest>, JsonRejection>,
) -> Result<Json<SyncBatchResponse>, ApiError> {
    let Json(request) = payload?;
    if request.laps.is_empty() {
        return Err(ApiError::bad_request(
            "empty_batch",
            "el lote debe traer al menos una vuelta",
        ));
    }
    if request.laps.len() > MAX_LAPS_PER_SYNC_BATCH {
        return Err(ApiError::bad_request(
            "batch_too_large",
            format!("el lote admite como máximo {MAX_LAPS_PER_SYNC_BATCH} vueltas"),
        ));
    }
    let ParsedBatch { slots, submissions } = parse_batch_items(request.laps);
    let outcomes = service.sync_batch(submissions).await?;
    Ok(Json(merge_batch_results(slots, outcomes)?))
}
