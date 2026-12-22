use serde::{Deserialize, Serialize};
use serde_json::Value;

use super::api_error::{ApiError, code_for_rejection};
use super::lap_dto::LapRequest;
use crate::business::{LapSubmission, LapSyncOutcome};

pub const MAX_LAPS_PER_SYNC_BATCH: usize = 500;

const STATUS_ACCEPTED: &str = "accepted";
const STATUS_DUPLICATE: &str = "duplicate";
const STATUS_REJECTED: &str = "rejected";
const REASON_INVALID_FORMAT: &str = "invalid_format";

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SyncBatchRequest {
    pub laps: Vec<Value>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum BatchSlot {
    Valid,
    Malformed { raw_id: Option<String> },
}

#[derive(Debug)]
pub struct ParsedBatch {
    pub slots: Vec<BatchSlot>,
    pub submissions: Vec<LapSubmission>,
}

#[derive(Debug, Serialize)]
pub struct SyncItemResult {
    pub id: Option<String>,
    pub status: &'static str,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub reason: Option<&'static str>,
}

#[derive(Debug, Serialize)]
pub struct SyncBatchResponse {
    pub results: Vec<SyncItemResult>,
}

pub fn parse_batch_items(items: Vec<Value>) -> ParsedBatch {
    let (slots, maybe_submissions): (Vec<BatchSlot>, Vec<Option<LapSubmission>>) =
        items.into_iter().map(parse_item).unzip();
    ParsedBatch {
        slots,
        submissions: maybe_submissions.into_iter().flatten().collect(),
    }
}

fn parse_item(value: Value) -> (BatchSlot, Option<LapSubmission>) {
    let raw_id = value.get("id").and_then(Value::as_str).map(str::to_owned);
    match serde_json::from_value::<LapRequest>(value) {
        Ok(request) => (BatchSlot::Valid, Some(request.into())),
        Err(_) => (BatchSlot::Malformed { raw_id }, None),
    }
}

pub fn merge_batch_results(
    slots: Vec<BatchSlot>,
    outcomes: Vec<LapSyncOutcome>,
) -> Result<SyncBatchResponse, ApiError> {
    let mut remaining_outcomes = outcomes.into_iter();
    let results = slots
        .into_iter()
        .map(|slot| match slot {
            BatchSlot::Malformed { raw_id } => Ok(SyncItemResult {
                id: raw_id,
                status: STATUS_REJECTED,
                reason: Some(REASON_INVALID_FORMAT),
            }),
            BatchSlot::Valid => remaining_outcomes
                .next()
                .map(outcome_result)
                .ok_or_else(|| {
                    ApiError::internal("el lote devolvió menos resultados que vueltas válidas")
                }),
        })
        .collect::<Result<Vec<_>, _>>()?;
    Ok(SyncBatchResponse { results })
}

fn outcome_result(outcome: LapSyncOutcome) -> SyncItemResult {
    let (lap_id, status, reason) = match outcome {
        LapSyncOutcome::Accepted(lap_id) => (lap_id.as_uuid(), STATUS_ACCEPTED, None),
        LapSyncOutcome::Duplicate(lap_id) => (lap_id.as_uuid(), STATUS_DUPLICATE, None),
        LapSyncOutcome::Rejected { lap_id, rejection } => (
            lap_id,
            STATUS_REJECTED,
            Some(code_for_rejection(&rejection)),
        ),
    };
    SyncItemResult {
        id: Some(lap_id.to_string()),
        status,
        reason,
    }
}
