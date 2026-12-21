use chrono::{DateTime, Utc};

use super::catalog::{Catalog, TrackId};
use super::lap::{Lap, StoredLap};
use super::race_error::RepositoryError;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum InsertOutcome {
    Inserted(StoredLap),
    AlreadyExists(StoredLap),
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct TrackActivity {
    pub last_change_at: Option<DateTime<Utc>>,
}

pub trait RaceRepository: Send + Sync + 'static {
    fn load_catalog(&self) -> impl Future<Output = Result<Catalog, RepositoryError>> + Send;

    fn insert_lap_if_absent(
        &self,
        lap: &Lap,
    ) -> impl Future<Output = Result<InsertOutcome, RepositoryError>> + Send;

    fn track_activity(
        &self,
        track_id: &TrackId,
    ) -> impl Future<Output = Result<TrackActivity, RepositoryError>> + Send;

    fn laps_for_track(
        &self,
        track_id: &TrackId,
    ) -> impl Future<Output = Result<Vec<StoredLap>, RepositoryError>> + Send;
}
