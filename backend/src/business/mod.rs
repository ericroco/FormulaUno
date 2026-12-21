mod catalog;
mod f1_points;
mod lap;
mod lap_time;
mod leaderboard;
mod race_error;
mod race_repository;
mod race_service;
mod sync_outcome;

#[cfg(test)]
pub mod in_memory_race_repository;
#[cfg(test)]
pub(crate) mod tests;

pub use catalog::{Catalog, Driver, DriverId, Track, TrackId};
pub use f1_points::{F1_POINTS_BY_POSITION, points_for_position};
pub use lap::{Lap, LapId, LapSubmission, StoredLap};
pub use lap_time::{LAP_MS_EXCLUSIVE_MINIMUM, LAP_MS_INCLUSIVE_MAXIMUM, LapMs};
pub use leaderboard::{LeaderboardEntry, LeaderboardView, has_changes_since, rank_drivers};
pub use race_error::{LapRejection, RaceError, RepositoryError};
pub use race_repository::{InsertOutcome, RaceRepository, TrackActivity};
pub use race_service::RaceService;
pub use sync_outcome::{LapRegistration, LapSyncOutcome};
