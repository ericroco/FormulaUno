use std::collections::BTreeMap;
use std::sync::{Arc, Mutex, MutexGuard};

use chrono::{DateTime, TimeDelta, Utc};

use super::catalog::{Catalog, TrackId};
use super::lap::{Lap, LapId, StoredLap};
use super::race_error::RepositoryError;
use super::race_repository::{InsertOutcome, RaceRepository, TrackActivity};

struct InMemoryState {
    catalog: Catalog,
    laps: BTreeMap<LapId, StoredLap>,
    track_markers: BTreeMap<TrackId, DateTime<Utc>>,
    clock: DateTime<Utc>,
    unavailable: bool,
    laps_reads: usize,
}

impl InMemoryState {
    fn next_marker(&mut self, track_id: &TrackId) -> DateTime<Utc> {
        let marker = self.track_markers.get(track_id).map_or(self.clock, |last| {
            self.clock.max(*last + TimeDelta::microseconds(1))
        });
        self.track_markers.insert(track_id.clone(), marker);
        marker
    }
}

#[derive(Clone)]
pub struct InMemoryRaceRepository {
    state: Arc<Mutex<InMemoryState>>,
}

impl InMemoryRaceRepository {
    pub fn with_catalog(catalog: Catalog, start: DateTime<Utc>) -> Self {
        let state = InMemoryState {
            catalog,
            laps: BTreeMap::new(),
            track_markers: BTreeMap::new(),
            clock: start,
            unavailable: false,
            laps_reads: 0,
        };
        Self {
            state: Arc::new(Mutex::new(state)),
        }
    }

    pub fn advance_clock(&self, delta: TimeDelta) {
        if let Ok(mut state) = self.state.lock() {
            state.clock += delta;
        }
    }

    pub fn set_unavailable(&self, unavailable: bool) {
        if let Ok(mut state) = self.state.lock() {
            state.unavailable = unavailable;
        }
    }

    pub fn stored_lap_count(&self) -> usize {
        self.state.lock().map_or(0, |state| state.laps.len())
    }

    pub fn track_marker(&self, track_id: &TrackId) -> Option<DateTime<Utc>> {
        self.state
            .lock()
            .ok()
            .and_then(|state| state.track_markers.get(track_id).copied())
    }

    pub fn laps_reads(&self) -> usize {
        self.state.lock().map_or(0, |state| state.laps_reads)
    }

    fn available_state(&self) -> Result<MutexGuard<'_, InMemoryState>, RepositoryError> {
        let state = self
            .state
            .lock()
            .map_err(|_| RepositoryError::Unavailable("estado en memoria envenenado".to_owned()))?;
        if state.unavailable {
            return Err(RepositoryError::Unavailable(
                "repositorio en memoria marcado como no disponible".to_owned(),
            ));
        }
        Ok(state)
    }
}

impl RaceRepository for InMemoryRaceRepository {
    async fn load_catalog(&self) -> Result<Catalog, RepositoryError> {
        Ok(self.available_state()?.catalog.clone())
    }

    async fn insert_lap_if_absent(&self, lap: &Lap) -> Result<InsertOutcome, RepositoryError> {
        let mut state = self.available_state()?;
        if let Some(existing) = state.laps.get(&lap.id()) {
            return Ok(InsertOutcome::AlreadyExists(existing.clone()));
        }
        let received_at = state.next_marker(lap.track_id());
        let stored = StoredLap {
            lap: lap.clone(),
            received_at,
        };
        state.laps.insert(lap.id(), stored.clone());
        Ok(InsertOutcome::Inserted(stored))
    }

    async fn track_activity(&self, track_id: &TrackId) -> Result<TrackActivity, RepositoryError> {
        let state = self.available_state()?;
        Ok(TrackActivity {
            last_change_at: state.track_markers.get(track_id).copied(),
        })
    }

    async fn laps_for_track(&self, track_id: &TrackId) -> Result<Vec<StoredLap>, RepositoryError> {
        let mut state = self.available_state()?;
        state.laps_reads += 1;
        Ok(state
            .laps
            .values()
            .filter(|stored| stored.lap.track_id() == track_id)
            .cloned()
            .collect())
    }
}
