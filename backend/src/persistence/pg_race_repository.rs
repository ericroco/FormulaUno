use chrono::{DateTime, Utc};
use sqlx::{PgPool, Postgres, Transaction};

use super::error_mapping::to_repository_error;
use super::rows::{DriverRow, LapRow, TrackRow};
use crate::business::{
    Catalog, Driver, InsertOutcome, Lap, LapId, RaceRepository, RepositoryError, StoredLap, Track,
    TrackActivity, TrackId,
};

const SELECT_DRIVERS: &str =
    "SELECT id, display_name, team_name, car_number FROM drivers ORDER BY id";

const SELECT_TRACKS: &str = "SELECT id, display_name FROM tracks ORDER BY id";

const ADVANCE_TRACK_MARKER: &str = "UPDATE tracks \
     SET last_change_at = GREATEST(clock_timestamp(), last_change_at + interval '1 microsecond') \
     WHERE id = $1 \
     RETURNING last_change_at";

const INSERT_LAP: &str = "INSERT INTO laps (id, driver_id, track_id, lap_ms, recorded_at, received_at) \
     VALUES ($1, $2, $3, $4, $5, $6) \
     ON CONFLICT (id) DO NOTHING \
     RETURNING id, driver_id, track_id, lap_ms, recorded_at, received_at";

const SELECT_LAP_BY_ID: &str =
    "SELECT id, driver_id, track_id, lap_ms, recorded_at, received_at FROM laps WHERE id = $1";

const SELECT_TRACK_ACTIVITY: &str = "SELECT last_change_at FROM tracks WHERE id = $1";

const SELECT_LAPS_FOR_TRACK: &str = "SELECT id, driver_id, track_id, lap_ms, recorded_at, received_at FROM laps WHERE track_id = $1";

#[derive(Clone)]
pub struct PgRaceRepository {
    pool: PgPool,
}

impl PgRaceRepository {
    pub fn new(pool: PgPool) -> Self {
        Self { pool }
    }

    async fn advance_track_marker(
        transaction: &mut Transaction<'static, Postgres>,
        track_id: &TrackId,
    ) -> Result<DateTime<Utc>, RepositoryError> {
        sqlx::query_scalar::<_, Option<DateTime<Utc>>>(ADVANCE_TRACK_MARKER)
            .bind(track_id.as_str())
            .fetch_optional(&mut **transaction)
            .await
            .map_err(to_repository_error)?
            .flatten()
            .ok_or_else(|| {
                RepositoryError::CorruptRecord(format!(
                    "el circuito {} no existe en la base",
                    track_id.as_str()
                ))
            })
    }

    async fn insert_returning_row(
        transaction: &mut Transaction<'static, Postgres>,
        lap: &Lap,
        received_at: DateTime<Utc>,
    ) -> Result<Option<LapRow>, RepositoryError> {
        let lap_ms = i32::try_from(lap.lap_ms().as_u32())
            .map_err(|_| RepositoryError::CorruptRecord("lap_ms no entra en INTEGER".to_owned()))?;
        sqlx::query_as::<_, LapRow>(INSERT_LAP)
            .bind(lap.id().as_uuid())
            .bind(lap.driver_id().as_str())
            .bind(lap.track_id().as_str())
            .bind(lap_ms)
            .bind(lap.recorded_at())
            .bind(received_at)
            .fetch_optional(&mut **transaction)
            .await
            .map_err(to_repository_error)
    }

    async fn existing_lap(&self, lap_id: LapId) -> Result<StoredLap, RepositoryError> {
        let row = sqlx::query_as::<_, LapRow>(SELECT_LAP_BY_ID)
            .bind(lap_id.as_uuid())
            .fetch_optional(&self.pool)
            .await
            .map_err(to_repository_error)?
            .ok_or_else(|| {
                RepositoryError::CorruptRecord(format!(
                    "la vuelta {} chocó por id pero no se encontró",
                    lap_id.as_uuid()
                ))
            })?;
        StoredLap::try_from(row)
    }
}

impl RaceRepository for PgRaceRepository {
    async fn load_catalog(&self) -> Result<Catalog, RepositoryError> {
        let driver_rows = sqlx::query_as::<_, DriverRow>(SELECT_DRIVERS)
            .fetch_all(&self.pool)
            .await
            .map_err(to_repository_error)?;
        let track_rows = sqlx::query_as::<_, TrackRow>(SELECT_TRACKS)
            .fetch_all(&self.pool)
            .await
            .map_err(to_repository_error)?;
        let drivers = driver_rows
            .into_iter()
            .map(Driver::try_from)
            .collect::<Result<Vec<_>, _>>()?;
        let tracks = track_rows
            .into_iter()
            .map(Track::try_from)
            .collect::<Result<Vec<_>, _>>()?;
        Ok(Catalog::new(drivers, tracks))
    }

    async fn insert_lap_if_absent(&self, lap: &Lap) -> Result<InsertOutcome, RepositoryError> {
        let mut transaction = self.pool.begin().await.map_err(to_repository_error)?;
        let received_at = Self::advance_track_marker(&mut transaction, lap.track_id()).await?;
        match Self::insert_returning_row(&mut transaction, lap, received_at).await? {
            Some(row) => {
                transaction.commit().await.map_err(to_repository_error)?;
                Ok(InsertOutcome::Inserted(StoredLap::try_from(row)?))
            }
            None => {
                transaction.rollback().await.map_err(to_repository_error)?;
                Ok(InsertOutcome::AlreadyExists(
                    self.existing_lap(lap.id()).await?,
                ))
            }
        }
    }

    async fn track_activity(&self, track_id: &TrackId) -> Result<TrackActivity, RepositoryError> {
        let last_change_at = sqlx::query_scalar::<_, Option<DateTime<Utc>>>(SELECT_TRACK_ACTIVITY)
            .bind(track_id.as_str())
            .fetch_optional(&self.pool)
            .await
            .map_err(to_repository_error)?
            .flatten();
        Ok(TrackActivity { last_change_at })
    }

    async fn laps_for_track(&self, track_id: &TrackId) -> Result<Vec<StoredLap>, RepositoryError> {
        sqlx::query_as::<_, LapRow>(SELECT_LAPS_FOR_TRACK)
            .bind(track_id.as_str())
            .fetch_all(&self.pool)
            .await
            .map_err(to_repository_error)?
            .into_iter()
            .map(StoredLap::try_from)
            .collect()
    }
}
