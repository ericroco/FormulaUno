use super::fixtures::{COSTA, VALLE, driver_slug, service_with_repository, submission, valle};
use crate::business::{LapRegistration, LapRejection, LapSubmission, RaceError, RepositoryError};

#[tokio::test]
async fn registers_new_lap_as_created() {
    let (service, repository) = service_with_repository();
    let registration = service
        .register_lap(submission(1, driver_slug(0), VALLE, 78_532))
        .await
        .expect("registro válido");
    assert!(matches!(registration, LapRegistration::Created(_)));
    assert_eq!(repository.stored_lap_count(), 1);
}

#[tokio::test]
async fn returns_already_registered_for_same_id_and_same_content() {
    let (service, repository) = service_with_repository();
    let first = service
        .register_lap(submission(1, driver_slug(0), VALLE, 78_532))
        .await
        .expect("primer registro");
    repository.advance_clock(chrono::TimeDelta::seconds(30));
    let retry = service
        .register_lap(submission(1, driver_slug(0), VALLE, 78_532))
        .await
        .expect("reintento idéntico");
    let (LapRegistration::Created(original), LapRegistration::AlreadyRegistered(existing)) =
        (first, retry)
    else {
        panic!("se esperaba Created y luego AlreadyRegistered");
    };
    assert_eq!(existing.received_at, original.received_at);
    assert_eq!(repository.stored_lap_count(), 1);
}

#[tokio::test]
async fn returns_conflict_for_same_id_and_different_lap_ms() {
    let (service, _) = service_with_repository();
    service
        .register_lap(submission(1, driver_slug(0), VALLE, 78_532))
        .await
        .expect("primer registro");
    let conflict = service
        .register_lap(submission(1, driver_slug(0), VALLE, 79_000))
        .await;
    assert_eq!(
        conflict,
        Err(RaceError::Rejected(LapRejection::LapIdConflict(
            submission(1, driver_slug(0), VALLE, 79_000).id
        )))
    );
}

#[tokio::test]
async fn returns_conflict_for_same_id_and_different_driver() {
    let (service, _) = service_with_repository();
    service
        .register_lap(submission(1, driver_slug(0), VALLE, 78_532))
        .await
        .expect("primer registro");
    let conflict = service
        .register_lap(submission(1, driver_slug(1), VALLE, 78_532))
        .await;
    assert!(matches!(
        conflict,
        Err(RaceError::Rejected(LapRejection::LapIdConflict(_)))
    ));
}

#[tokio::test]
async fn rejects_lap_below_minimum_without_touching_repository() {
    let (service, repository) = service_with_repository();
    let rejected = service
        .register_lap(submission(1, driver_slug(0), VALLE, 35_000))
        .await;
    assert_eq!(
        rejected,
        Err(RaceError::Rejected(LapRejection::LapMsBelowMinimum {
            received: 35_000
        }))
    );
    assert_eq!(repository.stored_lap_count(), 0);
    assert_eq!(repository.track_marker(&valle()), None);
}

#[tokio::test]
async fn invalid_content_with_existing_id_returns_validation_error_before_conflict() {
    let (service, _) = service_with_repository();
    service
        .register_lap(submission(1, driver_slug(0), VALLE, 78_532))
        .await
        .expect("primer registro");
    let rejected = service
        .register_lap(submission(1, driver_slug(0), VALLE, 35_000))
        .await;
    assert_eq!(
        rejected,
        Err(RaceError::Rejected(LapRejection::LapMsBelowMinimum {
            received: 35_000
        }))
    );
}

#[tokio::test]
async fn duplicate_and_conflict_do_not_advance_track_marker() {
    let (service, repository) = service_with_repository();
    service
        .register_lap(submission(1, driver_slug(0), VALLE, 78_532))
        .await
        .expect("primer registro");
    let marker_after_first = repository.track_marker(&valle());
    repository.advance_clock(chrono::TimeDelta::seconds(10));
    let _ = service
        .register_lap(submission(1, driver_slug(0), VALLE, 78_532))
        .await;
    let _ = service
        .register_lap(submission(1, driver_slug(0), COSTA, 78_532))
        .await;
    assert_eq!(repository.track_marker(&valle()), marker_after_first);
    assert_eq!(repository.stored_lap_count(), 1);
}

#[tokio::test]
async fn concurrent_registrations_with_same_id_store_exactly_one_lap() {
    let (service, repository) = service_with_repository();
    let lap: LapSubmission = submission(1, driver_slug(0), VALLE, 78_532);
    let (first, second) = tokio::join!(
        service.register_lap(lap.clone()),
        service.register_lap(lap.clone())
    );
    let created = [&first, &second]
        .iter()
        .filter(|result| matches!(result, Ok(LapRegistration::Created(_))))
        .count();
    assert_eq!(created, 1);
    assert_eq!(repository.stored_lap_count(), 1);
}

#[tokio::test]
async fn propagates_repository_unavailable_as_infrastructure_error() {
    let (service, repository) = service_with_repository();
    repository.set_unavailable(true);
    let failure = service
        .register_lap(submission(1, driver_slug(0), VALLE, 78_532))
        .await;
    assert!(matches!(
        failure,
        Err(RaceError::Repository(RepositoryError::Unavailable(_)))
    ));
}
