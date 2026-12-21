use serde::{Deserialize, Serialize};
use serde_json::Value;
use uuid::Uuid;

use super::api_error::{ApiError, rejection_body};
use super::envelope::ApiErrorBody;
use super::lap_dto::LapRequest;
use crate::business::{LapSubmission, LapSyncOutcome};

pub const MAX_LAPS_PER_SYNC_BATCH: usize = 200;

const STATUS_ACCEPTED: &str = "accepted";
const STATUS_DUPLICATE: &str = "duplicate";
const STATUS_REJECTED: &str = "rejected";

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SyncBatchRequest {
    pub laps: Vec<Value>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum BatchSlot {
    Valid {
        index: usize,
    },
    Malformed {
        index: usize,
        raw_id: Option<Uuid>,
        message: String,
    },
}

#[derive(Debug)]
pub struct ParsedBatch {
    pub slots: Vec<BatchSlot>,
    pub submissions: Vec<LapSubmission>,
}

#[derive(Debug, Serialize)]
pub struct SyncItemResult {
    pub index: usize,
    pub id: Option<Uuid>,
    pub status: &'static str,
    pub reason: Option<ApiErrorBody>,
}

#[derive(Debug, Serialize)]
pub struct SyncSummary {
    pub accepted: usize,
    pub duplicate: usize,
    pub rejected: usize,
}

#[derive(Debug, Serialize)]
pub struct SyncBatchResponse {
    pub summary: SyncSummary,
    pub results: Vec<SyncItemResult>,
}

pub fn parse_batch_items(items: Vec<Value>) -> ParsedBatch {
    let (slots, maybe_submissions): (Vec<BatchSlot>, Vec<Option<LapSubmission>>) = items
        .into_iter()
        .enumerate()
        .map(|(index, value)| parse_item(index, value))
        .unzip();
    ParsedBatch {
        slots,
        submissions: maybe_submissions.into_iter().flatten().collect(),
    }
}

fn parse_item(index: usize, value: Value) -> (BatchSlot, Option<LapSubmission>) {
    let raw_id = value
        .get("id")
        .and_then(Value::as_str)
        .and_then(|raw| Uuid::parse_str(raw).ok());
    match serde_json::from_value::<LapRequest>(value) {
        Ok(request) => (BatchSlot::Valid { index }, Some(request.into())),
        Err(error) => (
            BatchSlot::Malformed {
                index,
                raw_id,
                message: error.to_string(),
            },
            None,
        ),
    }
}

pub fn merge_batch_results(
    slots: Vec<BatchSlot>,
    outcomes: Vec<LapSyncOutcome>,
) -> Result<SyncBatchResponse, ApiError> {
    let mut remaining_outcomes = outcomes.into_iter();
    let results = slots
        .into_iter()
        .map(|slot| slot_result(slot, &mut remaining_outcomes))
        .collect::<Result<Vec<_>, _>>()?;
    Ok(SyncBatchResponse {
        summary: summarize(&results),
        results,
    })
}

fn slot_result(
    slot: BatchSlot,
    remaining_outcomes: &mut impl Iterator<Item = LapSyncOutcome>,
) -> Result<SyncItemResult, ApiError> {
    match slot {
        BatchSlot::Malformed {
            index,
            raw_id,
            message,
        } => Ok(SyncItemResult {
            index,
            id: raw_id,
            status: STATUS_REJECTED,
            reason: Some(ApiErrorBody {
                code: "invalid_format".to_owned(),
                message,
            }),
        }),
        BatchSlot::Valid { index } => remaining_outcomes
            .next()
            .map(|outcome| outcome_result(index, outcome))
            .ok_or_else(|| {
                ApiError::internal("el lote devolvió menos resultados que vueltas válidas")
            }),
    }
}

fn outcome_result(index: usize, outcome: LapSyncOutcome) -> SyncItemResult {
    match outcome {
        LapSyncOutcome::Accepted(lap_id) => SyncItemResult {
            index,
            id: Some(lap_id.as_uuid()),
            status: STATUS_ACCEPTED,
            reason: None,
        },
        LapSyncOutcome::Duplicate(lap_id) => SyncItemResult {
            index,
            id: Some(lap_id.as_uuid()),
            status: STATUS_DUPLICATE,
            reason: None,
        },
        LapSyncOutcome::Rejected { lap_id, rejection } => SyncItemResult {
            index,
            id: Some(lap_id),
            status: STATUS_REJECTED,
            reason: Some(rejection_body(&rejection)),
        },
    }
}

fn summarize(results: &[SyncItemResult]) -> SyncSummary {
    let count = |status: &str| {
        results
            .iter()
            .filter(|result| result.status == status)
            .count()
    };
    SyncSummary {
        accepted: count(STATUS_ACCEPTED),
        duplicate: count(STATUS_DUPLICATE),
        rejected: count(STATUS_REJECTED),
    }
}
