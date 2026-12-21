use chrono::TimeDelta;

use super::fixtures::{
    COSTA, VALLE, driver_slug, instant, one_second, service_with_repository, submission,
};
use crate::business::{LeaderboardView, RaceError};

#[tokio::test]
async fn without_cursor_returns_full_classification_and_cursor() {
    let (service, repository) = service_with_repository();
    service
        .register_lap(submission(1, driver_slug(0), VALLE, 80_000))
        .await
        .expect("registro");
    repository.advance_clock(one_second());
    service
        .register_lap(submission(2, driver_slug(1), VALLE, 79_000))
        .await
        .expect("registro");
    let view = service
        .leaderboard(VALLE, None)
        .await
        .expect("clasificación");
    let LeaderboardView::Changed {
        cursor, entries, ..
    } = view
    else {
        panic!("se esperaba Changed");
    };
    assert_eq!(cursor, Some(instant(1)));
    assert_eq!(entries.len(), 2);
    assert_eq!(entries[0].driver_id.as_str(), driver_slug(1));
    assert_eq!(entries[0].points, 25);
    assert_eq!(entries[1].points, 18);
}

#[tokio::test]
async fn cursor_equal_to_last_change_returns_unchanged() {
    let (service, _) = service_with_repository();
    service
        .register_lap(submission(1, driver_slug(0), VALLE, 80_000))
        .await
        .expect("registro");
    let view = service
        .leaderboard(VALLE, Some(instant(0)))
        .await
        .expect("clasificación");
    assert!(matches!(view, LeaderboardView::Unchanged { cursor, .. } if cursor == instant(0)));
}

#[tokio::test]
async fn new_lap_after_cursor_returns_changed() {
    let (service, repository) = service_with_repository();
    service
        .register_lap(submission(1, driver_slug(0), VALLE, 80_000))
        .await
        .expect("registro");
    repository.advance_clock(one_second());
    service
        .register_lap(submission(2, driver_slug(1), VALLE, 81_000))
        .await
        .expect("registro");
    let view = service
        .leaderboard(VALLE, Some(instant(0)))
        .await
        .expect("clasificación");
    assert!(matches!(view, LeaderboardView::Changed { ref entries, .. } if entries.len() == 2));
}

#[tokio::test]
async fn empty_track_with_cursor_returns_changed_with_no_entries() {
    let (service, _) = service_with_repository();
    let view = service
        .leaderboard(VALLE, Some(instant(100)))
        .await
        .expect("clasificación");
    assert!(matches!(
        view,
        LeaderboardView::Changed { cursor: None, ref entries, .. } if entries.is_empty()
    ));
}

#[tokio::test]
async fn track_without_activity_returns_empty_changed_without_reading_laps() {
    let (service, repository) = service_with_repository();
    service
        .leaderboard(VALLE, None)
        .await
        .expect("clasificación");
    assert_eq!(repository.laps_reads(), 0);
}

#[tokio::test]
async fn cursor_never_goes_back_when_manual_clock_moves_backwards() {
    let (service, repository) = service_with_repository();
    repository.advance_clock(TimeDelta::seconds(10));
    service
        .register_lap(submission(1, driver_slug(0), VALLE, 80_000))
        .await
        .expect("registro");
    let first_cursor = instant(10);
    repository.advance_clock(TimeDelta::seconds(-5));
    service
        .register_lap(submission(2, driver_slug(1), VALLE, 81_000))
        .await
        .expect("registro");
    let view = service
        .leaderboard(VALLE, Some(first_cursor))
        .await
        .expect("clasificación");
    let LeaderboardView::Changed {
        cursor: Some(cursor),
        ..
    } = view
    else {
        panic!("se esperaba Changed con cursor");
    };
    assert_eq!(cursor, first_cursor + TimeDelta::microseconds(1));
}

#[tokio::test]
async fn laps_on_other_tracks_do_not_affect_classification() {
    let (service, _) = service_with_repository();
    service
        .register_lap(submission(1, driver_slug(0), VALLE, 80_000))
        .await
        .expect("registro");
    service
        .register_lap(submission(2, driver_slug(1), COSTA, 70_000))
        .await
        .expect("registro");
    let view = service
        .leaderboard(VALLE, None)
        .await
        .expect("clasificación");
    let LeaderboardView::Changed { entries, .. } = view else {
        panic!("se esperaba Changed");
    };
    assert_eq!(entries.len(), 1);
    assert_eq!(entries[0].driver_id.as_str(), driver_slug(0));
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
