use chrono::{DateTime, TimeDelta, TimeZone, Utc};
use sqlx::PgPool;
use uuid::Uuid;

use formula_uno_backend::business::{
    InsertOutcome, Lap, LeaderboardView, RaceRepository, RaceService, StoredLap, TrackId,
};
use formula_uno_backend::persistence::PgRaceRepository;

const VALLE: &str = "valle-andino";
const COSTA: &str = "costa-azul";
const LUCIA: &str = "lucia-ferran";
const KENJI: &str = "kenji-morioka";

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

async fn track_marker(pool: &PgPool, slug: &str) -> Option<DateTime<Utc>> {
    sqlx::query_scalar::<_, Option<DateTime<Utc>>>(
        "SELECT last_change_at FROM tracks WHERE id = $1",
    )
    .bind(slug)
    .fetch_one(pool)
    .await
    .expect("circuito sembrado")
}

async fn lap_count(pool: &PgPool) -> i64 {
    sqlx::query_scalar::<_, i64>("SELECT count(*) FROM laps")
        .fetch_one(pool)
        .await
        .expect("conteo de vueltas")
}

#[sqlx::test]
#[ignore = "necesita PostgreSQL: DATABASE_URL=postgres://...@127.0.0.1:5433/..."]
async fn migrations_seed_twelve_drivers_and_four_tracks(pool: PgPool) {
    let drivers = sqlx::query_scalar::<_, i64>("SELECT count(*) FROM drivers")
        .fetch_one(&pool)
        .await
        .expect("conteo de pilotos");
    let tracks = sqlx::query_scalar::<_, i64>("SELECT count(*) FROM tracks")
        .fetch_one(&pool)
        .await
        .expect("conteo de circuitos");
    assert_eq!((drivers, tracks), (12, 4));
    let catalog = PgRaceRepository::new(pool)
        .load_catalog()
        .await
        .expect("catálogo");
    assert!(catalog.track(&track("desierto-rojo")).is_some());
}

#[sqlx::test]
#[ignore = "necesita PostgreSQL"]
async fn insert_then_reinsert_reports_already_exists_with_original_received_at(pool: PgPool) {
    let repository = PgRaceRepository::new(pool);
    let original = inserted(insert(&repository, &lap(1, LUCIA, VALLE, 78_532)).await);
    match insert(&repository, &lap(1, LUCIA, VALLE, 78_532)).await {
        InsertOutcome::AlreadyExists(existing) => assert_eq!(existing, original),
        InsertOutcome::Inserted(_) => panic!("el reintento no debe insertar"),
    }
}

#[sqlx::test]
#[ignore = "necesita PostgreSQL"]
async fn concurrent_inserts_with_same_id_store_exactly_one_row(pool: PgPool) {
    let repository = PgRaceRepository::new(pool.clone());
    let same_lap = lap(2, LUCIA, VALLE, 80_000);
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
async fn insert_after_future_last_change_gets_strictly_greater_received_at(pool: PgPool) {
    let future_marker = sqlx::query_scalar::<_, DateTime<Utc>>(
        "UPDATE tracks SET last_change_at = now() + interval '1 hour' WHERE id = $1 RETURNING last_change_at",
    )
    .bind(VALLE)
    .fetch_one(&pool)
    .await
    .expect("marca futura");
    let repository = PgRaceRepository::new(pool);
    let stored = inserted(insert(&repository, &lap(3, LUCIA, VALLE, 80_000)).await);
    assert!(stored.received_at > future_marker);
}

#[sqlx::test]
#[ignore = "necesita PostgreSQL"]
async fn duplicate_insert_does_not_advance_track_last_change(pool: PgPool) {
    let repository = PgRaceRepository::new(pool.clone());
    insert(&repository, &lap(4, LUCIA, VALLE, 80_000)).await;
    let marker_after_first = track_marker(&pool, VALLE).await;
    insert(&repository, &lap(4, LUCIA, VALLE, 80_000)).await;
    assert_eq!(track_marker(&pool, VALLE).await, marker_after_first);
}

#[sqlx::test]
#[ignore = "necesita PostgreSQL"]
async fn lap_committed_after_cursor_read_is_detected_by_next_query(pool: PgPool) {
    let service = RaceService::new(PgRaceRepository::new(pool.clone()));
    service
        .register_lap(formula_uno_backend::business::LapSubmission {
            id: Uuid::from_u128(5),
            driver_id: LUCIA.to_owned(),
            track_id: VALLE.to_owned(),
            lap_ms: 80_000,
            recorded_at: recorded_instant(),
        })
        .await
        .expect("primera vuelta");
    let mut open_transaction = pool.begin().await.expect("transacción");
    let pending_marker = sqlx::query_scalar::<_, DateTime<Utc>>(
        "UPDATE tracks SET last_change_at = GREATEST(clock_timestamp(), last_change_at + interval '1 microsecond') WHERE id = $1 RETURNING last_change_at",
    )
    .bind(VALLE)
    .fetch_one(&mut *open_transaction)
    .await
    .expect("marca pendiente");
    sqlx::query("INSERT INTO laps (id, driver_id, track_id, lap_ms, recorded_at, received_at) VALUES ($1, $2, $3, $4, $5, $6)")
        .bind(Uuid::from_u128(6))
        .bind(KENJI)
        .bind(VALLE)
        .bind(79_000_i32)
        .bind(recorded_instant())
        .bind(pending_marker)
        .execute(&mut *open_transaction)
        .await
        .expect("inserción pendiente");
    let cursor = match service
        .leaderboard(VALLE, None)
        .await
        .expect("clasificación")
    {
        LeaderboardView::Changed {
            cursor: Some(cursor),
            entries,
            ..
        } => {
            assert_eq!(entries.len(), 1);
            cursor
        }
        other => panic!("vista inesperada: {other:?}"),
    };
    open_transaction.commit().await.expect("commit");
    match service
        .leaderboard(VALLE, Some(cursor))
        .await
        .expect("clasificación")
    {
        LeaderboardView::Changed { entries, .. } => assert_eq!(entries.len(), 2),
        LeaderboardView::Unchanged { .. } => {
            panic!("la vuelta confirmada después del cursor se perdió")
        }
    }
}

#[sqlx::test]
#[ignore = "necesita PostgreSQL"]
async fn laps_for_track_returns_only_requested_track(pool: PgPool) {
    let repository = PgRaceRepository::new(pool);
    insert(&repository, &lap(7, LUCIA, VALLE, 80_000)).await;
    insert(&repository, &lap(8, KENJI, COSTA, 90_000)).await;
    let laps = repository
        .laps_for_track(&track(COSTA))
        .await
        .expect("vueltas de costa-azul");
    assert_eq!(laps.len(), 1);
    assert_eq!(laps[0].lap.track_id().as_str(), COSTA);
}

#[sqlx::test]
#[ignore = "necesita PostgreSQL"]
async fn stored_recorded_at_roundtrips_at_millisecond_precision(pool: PgPool) {
    let repository = PgRaceRepository::new(pool);
    insert(&repository, &lap(9, LUCIA, VALLE, 80_000)).await;
    let laps = repository
        .laps_for_track(&track(VALLE))
        .await
        .expect("vueltas");
    assert_eq!(laps[0].lap.recorded_at(), recorded_instant());
}
