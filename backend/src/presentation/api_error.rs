use axum::Json;
use axum::extract::rejection::{JsonRejection, QueryRejection};
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};

use super::envelope::{ApiEnvelope, ApiErrorBody};
use crate::business::{LapRejection, RaceError, RepositoryError};

const STORAGE_UNAVAILABLE_MESSAGE: &str =
    "El almacenamiento no está disponible. Intenta de nuevo en unos segundos.";
const INTERNAL_ERROR_MESSAGE: &str = "Error interno del servidor.";

#[derive(Debug)]
pub struct ApiError {
    status: StatusCode,
    code: &'static str,
    message: String,
}

impl ApiError {
    pub fn new(status: StatusCode, code: &'static str, message: impl Into<String>) -> Self {
        Self {
            status,
            code,
            message: message.into(),
        }
    }

    pub fn bad_request(code: &'static str, message: impl Into<String>) -> Self {
        Self::new(StatusCode::BAD_REQUEST, code, message)
    }

    pub fn internal(detail: &str) -> Self {
        tracing::error!(detail, "error interno");
        Self::new(
            StatusCode::INTERNAL_SERVER_ERROR,
            "internal_error",
            INTERNAL_ERROR_MESSAGE,
        )
    }
}

pub fn status_for_rejection(rejection: &LapRejection) -> StatusCode {
    match rejection {
        LapRejection::LapIdConflict(_) => StatusCode::CONFLICT,
        LapRejection::LapMsBelowMinimum { .. }
        | LapRejection::LapMsAboveMaximum { .. }
        | LapRejection::NilLapId
        | LapRejection::InvalidDriverId(_)
        | LapRejection::InvalidTrackId(_)
        | LapRejection::UnknownDriver(_)
        | LapRejection::UnknownTrack(_)
        | LapRejection::RecordedAtBeforeEpoch(_) => StatusCode::UNPROCESSABLE_ENTITY,
    }
}

pub fn code_for_rejection(rejection: &LapRejection) -> &'static str {
    match rejection {
        LapRejection::LapMsBelowMinimum { .. } => "lap_ms_below_minimum",
        LapRejection::LapMsAboveMaximum { .. } => "lap_ms_above_maximum",
        LapRejection::NilLapId => "nil_lap_id",
        LapRejection::InvalidDriverId(_) => "invalid_driver_id",
        LapRejection::InvalidTrackId(_) => "invalid_track_id",
        LapRejection::UnknownDriver(_) => "unknown_driver",
        LapRejection::UnknownTrack(_) => "unknown_track",
        LapRejection::RecordedAtBeforeEpoch(_) => "recorded_at_before_epoch",
        LapRejection::LapIdConflict(_) => "lap_id_conflict",
    }
}

pub fn rejection_body(rejection: &LapRejection) -> ApiErrorBody {
    ApiErrorBody {
        code: code_for_rejection(rejection).to_owned(),
        message: rejection.to_string(),
    }
}

impl From<RaceError> for ApiError {
    fn from(error: RaceError) -> Self {
        match error {
            RaceError::Rejected(rejection) => Self::new(
                status_for_rejection(&rejection),
                code_for_rejection(&rejection),
                rejection.to_string(),
            ),
            RaceError::TrackNotFound(track_id) => Self::new(
                StatusCode::NOT_FOUND,
                "track_not_found",
                format!("circuito no encontrado: {track_id}"),
            ),
            RaceError::Repository(RepositoryError::Unavailable(detail)) => {
                tracing::error!(detail, "almacenamiento no disponible");
                Self::new(
                    StatusCode::SERVICE_UNAVAILABLE,
                    "storage_unavailable",
                    STORAGE_UNAVAILABLE_MESSAGE,
                )
            }
            RaceError::Repository(RepositoryError::CorruptRecord(detail)) => {
                Self::internal(&detail)
            }
        }
    }
}

impl From<JsonRejection> for ApiError {
    fn from(rejection: JsonRejection) -> Self {
        let status = rejection.status();
        if status == StatusCode::UNSUPPORTED_MEDIA_TYPE {
            return Self::new(
                status,
                "unsupported_media_type",
                "El cuerpo debe enviarse con Content-Type: application/json",
            );
        }
        if status == StatusCode::PAYLOAD_TOO_LARGE {
            return Self::new(
                status,
                "payload_too_large",
                "El cuerpo supera el tamaño máximo permitido",
            );
        }
        Self::bad_request("invalid_body", rejection.body_text())
    }
}

impl From<QueryRejection> for ApiError {
    fn from(rejection: QueryRejection) -> Self {
        Self::bad_request("invalid_query", rejection.body_text())
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        let body = ApiEnvelope::<()>::failure(ApiErrorBody {
            code: self.code.to_owned(),
            message: self.message,
        });
        (self.status, Json(body)).into_response()
    }
}
