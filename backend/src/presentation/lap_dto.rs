use axum::http::StatusCode;
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

use super::timestamps::format_utc_millis;
use crate::business::{LapRegistration, LapSubmission, StoredLap};

#[derive(Debug, Clone, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct LapRequest {
    pub id: Uuid,
    pub driver_id: String,
    pub track_id: String,
    pub lap_ms: i64,
    pub recorded_at: DateTime<Utc>,
}

impl From<LapRequest> for LapSubmission {
    fn from(request: LapRequest) -> Self {
        Self {
            id: request.id,
            driver_id: request.driver_id,
            track_id: request.track_id,
            lap_ms: request.lap_ms,
            recorded_at: request.recorded_at,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct LapResponse {
    pub id: Uuid,
    pub driver_id: String,
    pub track_id: String,
    pub lap_ms: u32,
    pub recorded_at: String,
    pub received_at: String,
}

impl From<&StoredLap> for LapResponse {
    fn from(stored: &StoredLap) -> Self {
        Self {
            id: stored.lap.id().as_uuid(),
            driver_id: stored.lap.driver_id().as_str().to_owned(),
            track_id: stored.lap.track_id().as_str().to_owned(),
            lap_ms: stored.lap.lap_ms().as_u32(),
            recorded_at: format_utc_millis(stored.lap.recorded_at()),
            received_at: format_utc_millis(stored.received_at),
        }
    }
}

#[derive(Debug, Serialize)]
pub struct LapRegistrationResponse {
    pub outcome: &'static str,
    pub lap: LapResponse,
}

impl LapRegistrationResponse {
    pub fn from_registration(registration: &LapRegistration) -> (StatusCode, Self) {
        match registration {
            LapRegistration::Created(stored) => (
                StatusCode::CREATED,
                Self {
                    outcome: "created",
                    lap: LapResponse::from(stored),
                },
            ),
            LapRegistration::AlreadyRegistered(stored) => (
                StatusCode::OK,
                Self {
                    outcome: "already_registered",
                    lap: LapResponse::from(stored),
                },
            ),
        }
    }
}
