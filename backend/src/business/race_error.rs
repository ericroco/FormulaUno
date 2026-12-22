use chrono::{DateTime, Utc};
use uuid::Uuid;

use super::lap_time::{LAP_MS_EXCLUSIVE_MINIMUM, LAP_MS_INCLUSIVE_MAXIMUM};

#[derive(Debug, Clone, PartialEq, Eq, thiserror::Error)]
pub enum LapRejection {
    #[error("lap_ms debe ser mayor que {LAP_MS_EXCLUSIVE_MINIMUM} ms (recibido: {received})")]
    LapMsBelowMinimum { received: i64 },
    #[error("lap_ms no puede superar {LAP_MS_INCLUSIVE_MAXIMUM} ms (recibido: {received})")]
    LapMsAboveMaximum { received: i64 },
    #[error("el id de la vuelta no puede ser el UUID nulo")]
    NilLapId,
    #[error("driver_id con formato inválido: {0}")]
    InvalidDriverId(String),
    #[error("track_id con formato inválido: {0}")]
    InvalidTrackId(String),
    #[error("piloto desconocido: {0}")]
    UnknownDriver(String),
    #[error("circuito desconocido: {0}")]
    UnknownTrack(String),
    #[error("recorded_at no puede ser anterior a 1970-01-01T00:00:00Z (recibido: {0})")]
    RecordedAtBeforeEpoch(DateTime<Utc>),
    #[error("ya existe una vuelta con id {0} y contenido distinto")]
    LapIdConflict(Uuid),
}

#[derive(Debug, Clone, PartialEq, Eq, thiserror::Error)]
pub enum RepositoryError {
    #[error("almacenamiento no disponible: {0}")]
    Unavailable(String),
    #[error("registro inconsistente: {0}")]
    CorruptRecord(String),
}

#[derive(Debug, Clone, PartialEq, Eq, thiserror::Error)]
pub enum RaceError {
    #[error(transparent)]
    Rejected(#[from] LapRejection),
    #[error("circuito no encontrado: {0}")]
    TrackNotFound(String),
    #[error(transparent)]
    Repository(#[from] RepositoryError),
}
