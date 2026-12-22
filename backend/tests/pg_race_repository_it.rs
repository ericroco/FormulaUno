use chrono::{DateTime, TimeDelta, TimeZone, Utc};
use sqlx::PgPool;
use uuid::Uuid;

use formula_uno_backend::business::{
    InsertOutcome, Lap, LapSubmission, LapSyncOutcome, RaceRepository, RaceService, StoredLap,
    TrackId,
};
use formula_uno_backend::persistence::PgRaceRepository;

const ANDES: &str = "trk-andes";
const COSTA: &str = "trk-costa";
const LUCIA: &str = "drv-01";
const KENJI: &str = "drv-03";

fn recorded_instant() -> DateTime<Utc> {
    Utc.with_ymd_and_hms(2026, 12, 21, 18, 25, 1)
        .single()
        .expect("fecha válida")
        + TimeDelta::milliseconds(123)
}

fn lap(number: u128, driver: &str, track: &str, lap_ms: i64) -> Lap {
    Lap::restore(
        Uuid::from_u128(number),
        driver,
        track,
        lap_ms,
        recorded_instant(),
    )
    .expect("vuelta válida")
}

fn track(slug: &str) -> TrackId {
    TrackId::parse(slug).expect("slug válido")
}

async fn insert(repository: &PgRaceRepository, lap: &Lap) -> InsertOutcome {
    repository
        .insert_lap_if_absent(lap)
        .await
        .expect("inserción sin error de infraestructura")
}

fn inserted(outcome: InsertOutcome) -> StoredLap {
    match outcome {
        InsertOutcome::Inserted(stored) => stored,
        InsertOutcome::AlreadyExists(_) => panic!("se esperaba una vuelta nueva"),
    }
}

async fn lap_count(pool: &PgPool) -> i64 {
    sqlx::query_scalar::<_, i64>("SELECT count(*) FROM laps")
        .fetch_one(pool)
        .await
        .expect("conteo de vueltas")
}

#[sqlx::test]
#[ignore = "necesita PostgreSQL: DATABASE_URL=postgres://...@127.0.0.1:5434/..."]
async fn migrations_seed_twelve_drivers_and_three_tracks(pool: PgPool) {
    let drivers = sqlx::query_scalar::<_, i64>("SELECT count(*) FROM drivers")
        .fetch_one(&pool)
        .await
        .expect("conteo de pilotos");
    let tracks = sqlx::query_scalar::<_, i64>("SELECT count(*) FROM tracks")
        .fetch_one(&pool)
        .await
        .expect("conteo de circuitos");
    assert_eq!((drivers, tracks), (12, 3));
    let catalog = PgRaceRepository::new(pool)
        .load_catalog()
        .await
        .expect("catálogo");
    assert!(catalog.track(&track(COSTA)).is_some());
}

#[sqlx::test]
#[ignore = "necesita PostgreSQL"]
async fn insert_then_reinsert_reports_already_exists_with_original_received_at(pool: PgPool) {
    let repository = PgRaceRepository::new(pool);
    let original = inserted(insert(&repository, &lap(1, LUCIA, ANDES, 78_532)).await);
    match insert(&repository, &lap(1, LUCIA, ANDES, 78_532)).await {
        InsertOutcome::AlreadyExists(existing) => assert_eq!(existing, original),
        InsertOutcome::Inserted(_) => panic!("el reintento no debe insertar"),
    }
}

#[sqlx::test]
#[ignore = "necesita PostgreSQL"]
async fn concurrent_inserts_with_same_id_store_exactly_one_row(pool: PgPool) {
    let repository = PgRaceRepository::new(pool.clone());
    let same_lap = lap(2, LUCIA, ANDES, 80_000);
    let (first, second) = tokio::join!(
        insert(&repository, &same_lap),
        insert(&repository, &same_lap)
    );
    let inserted_count = [&first, &second]
        .iter()
        .filter(|outcome| matches!(outcome, InsertOutcome::Inserted(_)))
        .count();
    assert_eq!(inserted_count, 1);
    assert_eq!(lap_count(&pool).await, 1);
}

#[sqlx::test]
#[ignore = "necesita PostgreSQL"]
async fn detects_only_laps_received_after_the_instant(pool: PgPool) {
    let repository = PgRaceRepository::new(pool);
    let before = repository.current_time().await.expect("hora");
    let stored = inserted(insert(&repository, &lap(3, LUCIA, ANDES, 80_000)).await);
    let has_newer = async |slug: &str, instant| {
        repository
            .has_laps_received_after(&track(slug), instant)
            .await
            .expect("consulta")
    };
    assert!(has_newer(ANDES, before).await);
    assert!(!has_newer(ANDES, stored.received_at).await);
    assert!(!has_newer(COSTA, before).await);
}

#[sqlx::test]
#[ignore = "necesita PostgreSQL"]
async fn resending_the_same_batch_creates_no_duplicates(pool: PgPool) {
    let service = RaceService::new(PgRaceRepository::new(pool.clone()));
    let batch: Vec<_> = [(5, LUCIA), (6, KENJI)]
        .into_iter()
        .map(|(number, driver)| LapSubmission {
            id: Uuid::from_u128(number),
            driver_id: driver.to_owned(),
            track_id: ANDES.to_owned(),
            lap_ms: 80_000,
            recorded_at: recorded_instant(),
        })
        .collect();
    service
        .sync_batch(batch.clone())
        .await
        .expect("primer envío");
    let outcomes = service.sync_batch(batch).await.expect("reenvío");
    assert!(
        outcomes
            .iter()
            .all(|outcome| matches!(outcome, LapSyncOutcome::Duplicate(_)))
    );
    assert_eq!(lap_count(&pool).await, 2);
}

#[sqlx::test]
#[ignore = "necesita PostgreSQL"]
async fn laps_for_track_returns_only_requested_track(pool: PgPool) {
    let repository = PgRaceRepository::new(pool);
    insert(&repository, &lap(7, LUCIA, ANDES, 80_000)).await;
    insert(&repository, &lap(8, KENJI, COSTA, 90_000)).await;
    let laps = repository
        .laps_for_track(&track(COSTA))
        .await
        .expect("vueltas de trk-costa");
    assert_eq!(laps.len(), 1);
    assert_eq!(laps[0].lap.track_id().as_str(), COSTA);
}

#[sqlx::test]
#[ignore = "necesita PostgreSQL"]
async fn stored_recorded_at_roundtrips_at_millisecond_precision(pool: PgPool) {
    let repository = PgRaceRepository::new(pool);
    insert(&repository, &lap(9, LUCIA, ANDES, 80_000)).await;
    let laps = repository
        .laps_for_track(&track(ANDES))
        .await
        .expect("vueltas");
    assert_eq!(laps[0].lap.recorded_at(), recorded_instant());
}
