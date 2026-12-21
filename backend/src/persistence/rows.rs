use chrono::{DateTime, Utc};
use uuid::Uuid;

use crate::business::{
    Driver, DriverId, Lap, LapRejection, RepositoryError, StoredLap, Track, TrackId,
};

#[derive(Debug, sqlx::FromRow)]
pub struct LapRow {
    pub id: Uuid,
    pub driver_id: String,
    pub track_id: String,
    pub lap_ms: i32,
    pub recorded_at: DateTime<Utc>,
    pub received_at: DateTime<Utc>,
}

#[derive(Debug, sqlx::FromRow)]
pub struct DriverRow {
    pub id: String,
    pub display_name: String,
    pub team_name: String,
    pub car_number: i16,
}

#[derive(Debug, sqlx::FromRow)]
pub struct TrackRow {
    pub id: String,
    pub display_name: String,
}

fn corrupt(entity: &str, id: &str, rejection: &LapRejection) -> RepositoryError {
    RepositoryError::CorruptRecord(format!("{entity} {id}: {rejection}"))
}

impl TryFrom<LapRow> for StoredLap {
    type Error = RepositoryError;

    fn try_from(row: LapRow) -> Result<Self, Self::Error> {
        let lap = Lap::restore(
            row.id,
            &row.driver_id,
            &row.track_id,
            i64::from(row.lap_ms),
            row.recorded_at,
        )
        .map_err(|rejection| corrupt("vuelta", &row.id.to_string(), &rejection))?;
        Ok(Self {
            lap,
            received_at: row.received_at,
        })
    }
}

impl TryFrom<DriverRow> for Driver {
    type Error = RepositoryError;

    fn try_from(row: DriverRow) -> Result<Self, Self::Error> {
        let id =
            DriverId::parse(&row.id).map_err(|rejection| corrupt("piloto", &row.id, &rejection))?;
        let car_number = u8::try_from(row.car_number).map_err(|_| {
            RepositoryError::CorruptRecord(format!(
                "piloto {}: número de auto fuera de rango",
                row.id
            ))
        })?;
        Ok(Self {
            id,
            display_name: row.display_name,
            team_name: row.team_name,
            car_number,
        })
    }
}

impl TryFrom<TrackRow> for Track {
    type Error = RepositoryError;

    fn try_from(row: TrackRow) -> Result<Self, Self::Error> {
        let id = TrackId::parse(&row.id)
            .map_err(|rejection| corrupt("circuito", &row.id, &rejection))?;
        Ok(Self {
            id,
            display_name: row.display_name,
        })
    }
}
