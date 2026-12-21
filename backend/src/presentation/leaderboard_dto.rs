use serde::{Deserialize, Serialize};
use uuid::Uuid;

use super::timestamps::format_cursor_micros;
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
    pub driver_name: String,
    pub team_name: String,
    pub best_lap_ms: u32,
    pub best_lap_id: Uuid,
    pub lap_count: u32,
    pub points: u8,
}

impl From<&LeaderboardEntry> for LeaderboardEntryResponse {
    fn from(entry: &LeaderboardEntry) -> Self {
        Self {
            position: entry.position,
            driver_id: entry.driver_id.as_str().to_owned(),
            driver_name: entry.driver_name.clone(),
            team_name: entry.team_name.clone(),
            best_lap_ms: entry.best_lap_ms.as_u32(),
            best_lap_id: entry.best_lap_id.as_uuid(),
            lap_count: entry.lap_count,
            points: entry.points,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct LeaderboardResponse {
    pub track_id: String,
    pub changed: bool,
    pub cursor: Option<String>,
    pub entries: Vec<LeaderboardEntryResponse>,
}

impl From<LeaderboardView> for LeaderboardResponse {
    fn from(view: LeaderboardView) -> Self {
        match view {
            LeaderboardView::Unchanged { track_id, cursor } => Self {
                track_id: track_id.as_str().to_owned(),
                changed: false,
                cursor: Some(format_cursor_micros(cursor)),
                entries: Vec::new(),
            },
            LeaderboardView::Changed {
                track_id,
                cursor,
                entries,
            } => Self {
                track_id: track_id.as_str().to_owned(),
                changed: true,
                cursor: cursor.map(format_cursor_micros),
                entries: entries.iter().map(LeaderboardEntryResponse::from).collect(),
            },
        }
    }
}
