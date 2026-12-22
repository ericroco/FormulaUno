use std::collections::BTreeMap;

use chrono::{DateTime, Utc};

use super::catalog::{DriverId, TrackId};
use super::f1_points::points_for_position;
use super::lap::{LapId, StoredLap};
use super::lap_time::LapMs;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LeaderboardEntry {
    pub position: u32,
    pub driver_id: DriverId,
    pub best_lap_ms: LapMs,
    pub points: u8,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LeaderboardView {
    pub track_id: TrackId,
    pub changed: bool,
    pub server_time: DateTime<Utc>,
    pub entries: Vec<LeaderboardEntry>,
}

fn lap_order(stored: &StoredLap) -> (LapMs, DateTime<Utc>, LapId) {
    (
        stored.lap.lap_ms(),
        stored.lap.recorded_at(),
        stored.lap.id(),
    )
}

fn best_lap_per_driver(laps: &[StoredLap]) -> Vec<&StoredLap> {
    laps.iter()
        .fold(BTreeMap::new(), |mut best_laps, stored| {
            best_laps
                .entry(stored.lap.driver_id())
                .and_modify(|best: &mut &StoredLap| {
                    if lap_order(stored) < lap_order(best) {
                        *best = stored;
                    }
                })
                .or_insert(stored);
            best_laps
        })
        .into_values()
        .collect()
}

pub fn rank_drivers(laps: &[StoredLap]) -> Vec<LeaderboardEntry> {
    let mut best_laps = best_lap_per_driver(laps);
    best_laps.sort_by_key(|stored| lap_order(stored));
    (1..)
        .zip(best_laps)
        .map(|(position, stored)| LeaderboardEntry {
            position,
            driver_id: stored.lap.driver_id().clone(),
            best_lap_ms: stored.lap.lap_ms(),
            points: points_for_position(position),
        })
        .collect()
}
