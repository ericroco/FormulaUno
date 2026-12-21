use std::collections::BTreeMap;

use chrono::{DateTime, Utc};

use super::catalog::{Catalog, DriverId, TrackId};
use super::f1_points::points_for_position;
use super::lap::{LapId, StoredLap};
use super::lap_time::LapMs;
use super::race_repository::TrackActivity;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LeaderboardEntry {
    pub position: u32,
    pub driver_id: DriverId,
    pub driver_name: String,
    pub team_name: String,
    pub best_lap_ms: LapMs,
    pub best_lap_id: LapId,
    pub lap_count: u32,
    pub points: u8,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum LeaderboardView {
    Unchanged {
        track_id: TrackId,
        cursor: DateTime<Utc>,
    },
    Changed {
        track_id: TrackId,
        cursor: Option<DateTime<Utc>>,
        entries: Vec<LeaderboardEntry>,
    },
}

struct DriverBest<'laps> {
    driver_id: &'laps DriverId,
    best: &'laps StoredLap,
    lap_count: u32,
}

fn best_lap_key(stored: &StoredLap) -> (LapMs, DateTime<Utc>, LapId) {
    (stored.lap.lap_ms(), stored.received_at, stored.lap.id())
}

fn standing_key<'laps>(standing: &DriverBest<'laps>) -> (LapMs, DateTime<Utc>, &'laps DriverId) {
    (
        standing.best.lap.lap_ms(),
        standing.best.received_at,
        standing.driver_id,
    )
}

fn best_lap_per_driver(laps: &[StoredLap]) -> Vec<DriverBest<'_>> {
    let grouped = laps.iter().fold(
        BTreeMap::<&DriverId, Vec<&StoredLap>>::new(),
        |mut groups, stored| {
            groups
                .entry(stored.lap.driver_id())
                .or_default()
                .push(stored);
            groups
        },
    );
    grouped
        .into_iter()
        .filter_map(|(driver_id, driver_laps)| {
            let best = driver_laps
                .iter()
                .copied()
                .min_by_key(|stored| best_lap_key(stored))?;
            Some(DriverBest {
                driver_id,
                best,
                lap_count: u32::try_from(driver_laps.len()).unwrap_or(u32::MAX),
            })
        })
        .collect()
}

fn to_entry(
    zero_based_index: usize,
    standing: &DriverBest<'_>,
    catalog: &Catalog,
) -> LeaderboardEntry {
    let position = u32::try_from(zero_based_index + 1).unwrap_or(u32::MAX);
    let driver = catalog.driver(standing.driver_id);
    LeaderboardEntry {
        position,
        driver_id: standing.driver_id.clone(),
        driver_name: driver.map_or_else(
            || standing.driver_id.as_str().to_owned(),
            |found| found.display_name.clone(),
        ),
        team_name: driver.map_or_else(String::new, |found| found.team_name.clone()),
        best_lap_ms: standing.best.lap.lap_ms(),
        best_lap_id: standing.best.lap.id(),
        lap_count: standing.lap_count,
        points: points_for_position(position),
    }
}

pub fn rank_drivers(laps: &[StoredLap], catalog: &Catalog) -> Vec<LeaderboardEntry> {
    let mut standings = best_lap_per_driver(laps);
    standings.sort_by(|left, right| standing_key(left).cmp(&standing_key(right)));
    standings
        .iter()
        .enumerate()
        .map(|(index, standing)| to_entry(index, standing, catalog))
        .collect()
}

pub fn has_changes_since(activity: &TrackActivity, updated_after: Option<DateTime<Utc>>) -> bool {
    match (activity.last_change_at, updated_after) {
        (None, _) | (_, None) => true,
        (Some(last_change_at), Some(cursor)) => last_change_at > cursor,
    }
}
