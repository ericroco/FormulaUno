use chrono::{DateTime, TimeDelta, Utc};

use super::catalog::{Catalog, TrackId};
use super::lap::{Lap, LapSubmission};
use super::leaderboard::{LeaderboardView, rank_drivers};
use super::race_error::{LapRejection, RaceError};
use super::race_repository::{InsertOutcome, RaceRepository};
use super::sync_outcome::{LapRegistration, LapSyncOutcome};

pub const SYNC_SAFETY_MARGIN: TimeDelta = TimeDelta::seconds(5);

pub struct RaceService<R> {
    repository: R,
}

impl<R: RaceRepository> RaceService<R> {
    pub fn new(repository: R) -> Self {
        Self { repository }
    }

    pub async fn register_lap(
        &self,
        submission: LapSubmission,
    ) -> Result<LapRegistration, RaceError> {
        let catalog = self.repository.load_catalog().await?;
        let lap = Lap::validate(&submission, &catalog)?;
        self.store_validated_lap(&lap).await
    }

    pub async fn sync_batch(
        &self,
        submissions: Vec<LapSubmission>,
    ) -> Result<Vec<LapSyncOutcome>, RaceError> {
        if submissions.is_empty() {
            return Ok(Vec::new());
        }
        let catalog = self.repository.load_catalog().await?;
        let mut outcomes = Vec::with_capacity(submissions.len());
        for submission in &submissions {
            outcomes.push(self.sync_one(submission, &catalog).await?);
        }
        Ok(outcomes)
    }

    pub async fn leaderboard(
        &self,
        raw_track_id: &str,
        updated_after: Option<DateTime<Utc>>,
    ) -> Result<LeaderboardView, RaceError> {
        let catalog = self.repository.load_catalog().await?;
        let track_id = known_track(raw_track_id, &catalog)?;
        let server_time = self.repository.current_time().await? - SYNC_SAFETY_MARGIN;
        let changed = match updated_after {
            Some(instant) => {
                self.repository
                    .has_laps_received_after(&track_id, instant)
                    .await?
            }
            None => true,
        };
        let entries = if changed {
            rank_drivers(&self.repository.laps_for_track(&track_id).await?)
        } else {
            Vec::new()
        };
        Ok(LeaderboardView {
            track_id,
            changed,
            server_time,
            entries,
        })
    }

    async fn store_validated_lap(&self, lap: &Lap) -> Result<LapRegistration, RaceError> {
        match self.repository.insert_lap_if_absent(lap).await? {
            InsertOutcome::Inserted(stored) => Ok(LapRegistration::Created(stored)),
            InsertOutcome::AlreadyExists(existing) if existing.lap.has_same_content_as(lap) => {
                Ok(LapRegistration::AlreadyRegistered(existing))
            }
            InsertOutcome::AlreadyExists(_) => Err(RaceError::Rejected(
                LapRejection::LapIdConflict(lap.id().as_uuid()),
            )),
        }
    }

    async fn sync_one(
        &self,
        submission: &LapSubmission,
        catalog: &Catalog,
    ) -> Result<LapSyncOutcome, RaceError> {
        let lap = match Lap::validate(submission, catalog) {
            Ok(lap) => lap,
            Err(rejection) => return Ok(rejected(submission, rejection)),
        };
        match self.store_validated_lap(&lap).await {
            Ok(LapRegistration::Created(_)) => Ok(LapSyncOutcome::Accepted(lap.id())),
            Ok(LapRegistration::AlreadyRegistered(_)) => Ok(LapSyncOutcome::Duplicate(lap.id())),
            Err(RaceError::Rejected(rejection)) => Ok(rejected(submission, rejection)),
            Err(infrastructure_error) => Err(infrastructure_error),
        }
    }
}

fn rejected(submission: &LapSubmission, rejection: LapRejection) -> LapSyncOutcome {
    LapSyncOutcome::Rejected {
        lap_id: submission.id,
        rejection,
    }
}

fn known_track(raw_track_id: &str, catalog: &Catalog) -> Result<TrackId, RaceError> {
    TrackId::parse(raw_track_id)
        .ok()
        .filter(|track_id| catalog.track(track_id).is_some())
        .ok_or_else(|| RaceError::TrackNotFound(raw_track_id.to_owned()))
}
