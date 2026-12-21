use uuid::Uuid;

use super::lap::{LapId, StoredLap};
use super::race_error::LapRejection;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum LapRegistration {
    Created(StoredLap),
    AlreadyRegistered(StoredLap),
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum LapSyncOutcome {
    Accepted(LapId),
    Duplicate(LapId),
    Rejected {
        lap_id: Uuid,
        rejection: LapRejection,
    },
}
