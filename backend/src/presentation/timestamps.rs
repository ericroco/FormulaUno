use chrono::{DateTime, SecondsFormat, Utc};

use super::api_error::ApiError;

pub fn format_utc_millis(instant: DateTime<Utc>) -> String {
    instant.to_rfc3339_opts(SecondsFormat::Millis, true)
}

pub fn format_cursor_micros(instant: DateTime<Utc>) -> String {
    instant.to_rfc3339_opts(SecondsFormat::Micros, true)
}

pub fn parse_updated_after(raw: &str) -> Result<DateTime<Utc>, ApiError> {
    DateTime::parse_from_rfc3339(raw)
        .map(|parsed| parsed.with_timezone(&Utc))
        .map_err(|_| {
            ApiError::bad_request(
                "invalid_updated_after",
                "updated_after debe ser una fecha RFC 3339, por ejemplo 2026-12-21T18:40:12.456123Z",
            )
        })
}
