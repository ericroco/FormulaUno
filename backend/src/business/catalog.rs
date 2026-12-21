use std::collections::BTreeMap;

use super::race_error::LapRejection;

const MAX_SLUG_LENGTH: usize = 40;

fn is_valid_slug(raw: &str) -> bool {
    !raw.is_empty()
        && raw.len() <= MAX_SLUG_LENGTH
        && raw
            .bytes()
            .all(|byte| byte.is_ascii_lowercase() || byte.is_ascii_digit() || byte == b'-')
}

#[derive(Debug, Clone, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct DriverId(String);

impl DriverId {
    pub fn parse(raw: &str) -> Result<Self, LapRejection> {
        if is_valid_slug(raw) {
            Ok(Self(raw.to_owned()))
        } else {
            Err(LapRejection::InvalidDriverId(raw.to_owned()))
        }
    }

    pub fn as_str(&self) -> &str {
        &self.0
    }
}

#[derive(Debug, Clone, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct TrackId(String);

impl TrackId {
    pub fn parse(raw: &str) -> Result<Self, LapRejection> {
        if is_valid_slug(raw) {
            Ok(Self(raw.to_owned()))
        } else {
            Err(LapRejection::InvalidTrackId(raw.to_owned()))
        }
    }

    pub fn as_str(&self) -> &str {
        &self.0
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Driver {
    pub id: DriverId,
    pub display_name: String,
    pub team_name: String,
    pub car_number: u8,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Track {
    pub id: TrackId,
    pub display_name: String,
}

#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Catalog {
    drivers: BTreeMap<DriverId, Driver>,
    tracks: BTreeMap<TrackId, Track>,
}

impl Catalog {
    pub fn new(drivers: Vec<Driver>, tracks: Vec<Track>) -> Self {
        Self {
            drivers: drivers
                .into_iter()
                .map(|driver| (driver.id.clone(), driver))
                .collect(),
            tracks: tracks
                .into_iter()
                .map(|track| (track.id.clone(), track))
                .collect(),
        }
    }

    pub fn driver(&self, id: &DriverId) -> Option<&Driver> {
        self.drivers.get(id)
    }

    pub fn track(&self, id: &TrackId) -> Option<&Track> {
        self.tracks.get(id)
    }
}
