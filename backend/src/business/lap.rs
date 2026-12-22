use chrono::{DateTime, Utc};
use uuid::Uuid;

use super::catalog::{Catalog, DriverId, TrackId};
use super::lap_time::LapMs;
use super::race_error::LapRejection;

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct LapId(Uuid);

impl LapId {
    pub fn try_new(raw: Uuid) -> Result<Self, LapRejection> {
        if raw.is_nil() {
            Err(LapRejection::NilLapId)
        } else {
            Ok(Self(raw))
        }
    }

    pub fn as_uuid(self) -> Uuid {
        self.0
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LapSubmission {
    pub id: Uuid,
    pub driver_id: String,
    pub track_id: String,
    pub lap_ms: i64,
    pub recorded_at: DateTime<Utc>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Lap {
    id: LapId,
    driver_id: DriverId,
    track_id: TrackId,
    lap_ms: LapMs,
    recorded_at: DateTime<Utc>,
}

impl Lap {
    pub fn validate(submission: &LapSubmission, catalog: &Catalog) -> Result<Self, LapRejection> {
        let lap = Self::restore(
            submission.id,
            &submission.driver_id,
            &submission.track_id,
            submission.lap_ms,
            submission.recorded_at,
        )?;
        if catalog.driver(&lap.driver_id).is_none() {
            return Err(LapRejection::UnknownDriver(submission.driver_id.clone()));
        }
        if catalog.track(&lap.track_id).is_none() {
            return Err(LapRejection::UnknownTrack(submission.track_id.clone()));
        }
        Ok(lap)
    }

    pub fn restore(
        id: Uuid,
        driver_id: &str,
        track_id: &str,
        lap_ms: i64,
        recorded_at: DateTime<Utc>,
    ) -> Result<Self, LapRejection> {
        Ok(Self {
            id: LapId::try_new(id)?,
            lap_ms: LapMs::try_new(lap_ms)?,
            driver_id: DriverId::parse(driver_id)?,
            track_id: TrackId::parse(track_id)?,
            recorded_at: normalize_recorded_at(recorded_at)?,
        })
    }

    pub fn has_same_content_as(&self, other: &Lap) -> bool {
        self.driver_id == other.driver_id
            && self.track_id == other.track_id
            && self.lap_ms == other.lap_ms
            && self.recorded_at == other.recorded_at
    }

    pub fn id(&self) -> LapId {
        self.id
    }

    pub fn driver_id(&self) -> &DriverId {
        &self.driver_id
    }

    pub fn track_id(&self) -> &TrackId {
        &self.track_id
    }

    pub fn lap_ms(&self) -> LapMs {
        self.lap_ms
    }

    pub fn recorded_at(&self) -> DateTime<Utc> {
        self.recorded_at
    }
}

fn normalize_recorded_at(recorded_at: DateTime<Utc>) -> Result<DateTime<Utc>, LapRejection> {
    DateTime::from_timestamp_millis(recorded_at.timestamp_millis())
        .filter(|normalized| *normalized >= DateTime::UNIX_EPOCH)
        .ok_or(LapRejection::RecordedAtBeforeEpoch(recorded_at))
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StoredLap {
    pub lap: Lap,
    pub received_at: DateTime<Utc>,
}
