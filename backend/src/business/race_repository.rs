use chrono::{DateTime, Utc};

use super::catalog::{Catalog, TrackId};
use super::lap::{Lap, StoredLap};
use super::race_error::RepositoryError;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum InsertOutcome {
    Inserted(StoredLap),
    AlreadyExists(StoredLap),
}

pub trait RaceRepository: Send + Sync + 'static {
    fn load_catalog(&self) -> impl Future<Output = Result<Catalog, RepositoryError>> + Send;

    fn insert_lap_if_absent(
        &self,
        lap: &Lap,
    ) -> impl Future<Output = Result<InsertOutcome, RepositoryError>> + Send;

    fn current_time(&self) -> impl Future<Output = Result<DateTime<Utc>, RepositoryError>> + Send;

    fn has_laps_received_after(
        &self,
        track_id: &TrackId,
        instant: DateTime<Utc>,
    ) -> impl Future<Output = Result<bool, RepositoryError>> + Send;

    fn laps_for_track(
        &self,
        track_id: &TrackId,
    ) -> impl Future<Output = Result<Vec<StoredLap>, RepositoryError>> + Send;
}
