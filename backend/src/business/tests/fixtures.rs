use chrono::{DateTime, TimeZone, Utc};
use uuid::Uuid;

use crate::business::in_memory_race_repository::InMemoryRaceRepository;
use crate::business::{
    Catalog, Driver, DriverId, Lap, LapSubmission, RaceService, StoredLap, Track, TrackId,
};

pub const ANDES: &str = "trk-andes";
pub const COSTA: &str = "trk-costa";

const BASE_EPOCH_SECONDS: i64 = 1_798_000_000;

const DRIVER_SLUGS: [&str; 12] = [
    "drv-01", "drv-02", "drv-03", "drv-04", "drv-05", "drv-06", "drv-07", "drv-08", "drv-09",
    "drv-10", "drv-11", "drv-12",
];

pub fn driver_slug(index: usize) -> &'static str {
    DRIVER_SLUGS[index]
}

pub fn sample_catalog() -> Catalog {
    let drivers = DRIVER_SLUGS
        .iter()
        .enumerate()
        .map(|(index, slug)| Driver {
            id: DriverId::parse(slug).expect("slug de piloto de prueba"),
            display_name: format!("Piloto {slug}"),
            team_name: format!("Equipo {}", index / 2),
            car_number: u8::try_from(index + 1).expect("número de auto de prueba"),
        })
        .collect();
    let tracks = [ANDES, COSTA]
        .iter()
        .map(|slug| Track {
            id: TrackId::parse(slug).expect("slug de circuito de prueba"),
            display_name: format!("Circuito {slug}"),
        })
        .collect();
    Catalog::new(drivers, tracks)
}

pub fn instant(seconds: i64) -> DateTime<Utc> {
    Utc.timestamp_opt(BASE_EPOCH_SECONDS + seconds, 0)
        .single()
        .expect("instante de prueba")
}

pub fn lap_uuid(number: u128) -> Uuid {
    Uuid::from_u128(number)
}

pub fn submission(number: u128, driver: &str, track: &str, lap_ms: i64) -> LapSubmission {
    LapSubmission {
        id: lap_uuid(number),
        driver_id: driver.to_owned(),
        track_id: track.to_owned(),
        lap_ms,
        recorded_at: instant(0),
    }
}

pub fn stored(number: u128, driver: &str, lap_ms: i64, received_seconds: i64) -> StoredLap {
    StoredLap {
        received_at: instant(received_seconds),
        ..stored_recorded_at(number, driver, lap_ms, instant(0))
    }
}

pub fn stored_recorded_at(
    number: u128,
    driver: &str,
    lap_ms: i64,
    recorded_at: DateTime<Utc>,
) -> StoredLap {
    let lap = Lap::restore(lap_uuid(number), driver, ANDES, lap_ms, recorded_at)
        .expect("vuelta de prueba válida");
    StoredLap {
        lap,
        received_at: instant(0),
    }
}

pub fn repository() -> InMemoryRaceRepository {
    InMemoryRaceRepository::with_catalog(sample_catalog(), instant(0))
}

pub fn service_with_repository() -> (RaceService<InMemoryRaceRepository>, InMemoryRaceRepository) {
    let repository = repository();
    (RaceService::new(repository.clone()), repository)
}
