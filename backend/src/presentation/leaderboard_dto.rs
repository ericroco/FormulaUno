use serde::{Deserialize, Serialize};

use super::timestamps::format_utc_micros;
use crate::business::{LeaderboardEntry, LeaderboardView};

#[derive(Debug, Deserialize)]
pub struct LeaderboardParams {
    pub track_id: Option<String>,
    pub updated_after: Option<String>,
}

#[derive(Debug, Serialize)]
pub struct LeaderboardEntryResponse {
    pub position: u32,
    pub driver_id: String,
    pub best_lap_ms: u32,
    pub points: u8,
}

impl From<&LeaderboardEntry> for LeaderboardEntryResponse {
    fn from(entry: &LeaderboardEntry) -> Self {
        Self {
            position: entry.position,
            driver_id: entry.driver_id.as_str().to_owned(),
            best_lap_ms: entry.best_lap_ms.as_u32(),
            points: entry.points,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct LeaderboardResponse {
    pub track_id: String,
    pub changed: bool,
    pub server_time: String,
    pub entries: Vec<LeaderboardEntryResponse>,
}

impl From<LeaderboardView> for LeaderboardResponse {
    fn from(view: LeaderboardView) -> Self {
        Self {
            track_id: view.track_id.as_str().to_owned(),
            changed: view.changed,
            server_time: format_utc_micros(view.server_time),
            entries: view
                .entries
                .iter()
                .map(LeaderboardEntryResponse::from)
                .collect(),
        }
    }
}
