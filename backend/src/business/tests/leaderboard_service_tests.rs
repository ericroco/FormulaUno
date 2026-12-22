use chrono::TimeDelta;

use super::fixtures::{ANDES, COSTA, driver_slug, instant, service_with_repository, submission};
use crate::business::{RaceError, SYNC_SAFETY_MARGIN};

#[tokio::test]
async fn without_updated_after_returns_full_classification() {
    let (service, _) = service_with_repository();
    for (number, lap_ms) in [(1, 80_000), (2, 79_000)] {
        service
            .register_lap(submission(
                number,
                driver_slug(number as usize),
                ANDES,
                lap_ms,
            ))
            .await
            .expect("registro");
    }
    let view = service
        .leaderboard(ANDES, None)
        .await
        .expect("clasificación");
    assert!(view.changed);
    assert_eq!(view.entries.len(), 2);
    assert_eq!(view.entries[0].driver_id.as_str(), driver_slug(2));
    assert_eq!(view.entries[0].points, 25);
    assert_eq!(view.entries[1].points, 18);
}

#[tokio::test]
async fn server_time_is_five_seconds_before_the_repository_clock() {
    let (service, repository) = service_with_repository();
    repository.advance_clock(TimeDelta::seconds(60));
    let view = service
        .leaderboard(ANDES, None)
        .await
        .expect("clasificación");
    assert_eq!(SYNC_SAFETY_MARGIN, TimeDelta::seconds(5));
    assert_eq!(view.server_time, instant(55));
}

#[tokio::test]
async fn without_newer_laps_returns_unchanged_without_reading_laps() {
    let (service, repository) = service_with_repository();
    service
        .register_lap(submission(1, driver_slug(0), ANDES, 80_000))
        .await
        .expect("registro");
    let view = service
        .leaderboard(ANDES, Some(instant(0)))
        .await
        .expect("clasificación");
    assert!(!view.changed);
    assert!(view.entries.is_empty());
    assert_eq!(repository.laps_reads(), 0);
}

#[tokio::test]
async fn one_newer_lap_returns_the_complete_classification() {
    let (service, repository) = service_with_repository();
    service
        .register_lap(submission(1, driver_slug(0), ANDES, 80_000))
        .await
        .expect("registro");
    repository.advance_clock(TimeDelta::seconds(1));
    service
        .register_lap(submission(2, driver_slug(1), ANDES, 81_000))
        .await
        .expect("registro");
    let view = service
        .leaderboard(ANDES, Some(instant(0)))
        .await
        .expect("clasificación");
    assert!(view.changed);
    assert_eq!(view.entries.len(), 2);
}

#[tokio::test]
async fn laps_on_other_tracks_are_ignored() {
    let (service, _) = service_with_repository();
    service
        .register_lap(submission(1, driver_slug(0), COSTA, 70_000))
        .await
        .expect("registro");
    let full = service
        .leaderboard(ANDES, None)
        .await
        .expect("clasificación");
    assert!(full.entries.is_empty());
    let since = service
        .leaderboard(ANDES, Some(instant(-10)))
        .await
        .expect("clasificación");
    assert!(!since.changed);
}

#[tokio::test]
async fn unknown_track_returns_track_not_found() {
    let (service, _) = service_with_repository();
    assert_eq!(
        service.leaderboard("pista-fantasma", None).await,
        Err(RaceError::TrackNotFound("pista-fantasma".to_owned()))
    );
}

#[tokio::test]
async fn invalid_track_slug_returns_track_not_found() {
    let (service, _) = service_with_repository();
    assert_eq!(
        service.leaderboard("Valle Andino", None).await,
        Err(RaceError::TrackNotFound("Valle Andino".to_owned()))
    );
}
