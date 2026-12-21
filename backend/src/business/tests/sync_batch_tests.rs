use super::fixtures::{VALLE, driver_slug, lap_uuid, service_with_repository, submission};
use crate::business::{LapId, LapRejection, LapSyncOutcome, RaceError, RepositoryError};

fn lap_id(number: u128) -> LapId {
    LapId::try_new(lap_uuid(number)).expect("id de prueba")
}

#[tokio::test]
async fn reports_accepted_duplicate_and_rejected_per_item_in_order() {
    let (service, _) = service_with_repository();
    service
        .register_lap(submission(2, driver_slug(1), VALLE, 80_000))
        .await
        .expect("registro previo");
    let outcomes = service
        .sync_batch(vec![
            submission(1, driver_slug(0), VALLE, 78_532),
            submission(2, driver_slug(1), VALLE, 80_000),
            submission(3, driver_slug(2), VALLE, 35_000),
        ])
        .await
        .expect("lote procesado");
    assert_eq!(
        outcomes,
        vec![
            LapSyncOutcome::Accepted(lap_id(1)),
            LapSyncOutcome::Duplicate(lap_id(2)),
            LapSyncOutcome::Rejected {
                lap_id: lap_uuid(3),
                rejection: LapRejection::LapMsBelowMinimum { received: 35_000 },
            },
        ]
    );
}

#[tokio::test]
async fn marks_second_occurrence_of_same_id_in_batch_as_duplicate() {
    let (service, repository) = service_with_repository();
    let outcomes = service
        .sync_batch(vec![
            submission(1, driver_slug(0), VALLE, 78_532),
            submission(1, driver_slug(0), VALLE, 78_532),
        ])
        .await
        .expect("lote procesado");
    assert_eq!(
        outcomes,
        vec![
            LapSyncOutcome::Accepted(lap_id(1)),
            LapSyncOutcome::Duplicate(lap_id(1)),
        ]
    );
    assert_eq!(repository.stored_lap_count(), 1);
}

#[tokio::test]
async fn rejects_conflicting_repeat_with_lap_id_conflict() {
    let (service, _) = service_with_repository();
    let outcomes = service
        .sync_batch(vec![
            submission(1, driver_slug(0), VALLE, 78_532),
            submission(1, driver_slug(0), VALLE, 79_999),
        ])
        .await
        .expect("lote procesado");
    assert_eq!(
        outcomes[1],
        LapSyncOutcome::Rejected {
            lap_id: lap_uuid(1),
            rejection: LapRejection::LapIdConflict(lap_uuid(1)),
        }
    );
}

#[tokio::test]
async fn resync_of_already_accepted_batch_reports_all_duplicates() {
    let (service, _) = service_with_repository();
    let batch = vec![
        submission(1, driver_slug(0), VALLE, 78_532),
        submission(2, driver_slug(1), VALLE, 80_000),
    ];
    service
        .sync_batch(batch.clone())
        .await
        .expect("primer envío");
    let outcomes = service.sync_batch(batch).await.expect("reenvío");
    assert_eq!(
        outcomes,
        vec![
            LapSyncOutcome::Duplicate(lap_id(1)),
            LapSyncOutcome::Duplicate(lap_id(2)),
        ]
    );
}

#[tokio::test]
async fn aborts_with_error_when_repository_unavailable() {
    let (service, repository) = service_with_repository();
    repository.set_unavailable(true);
    let failure = service
        .sync_batch(vec![submission(1, driver_slug(0), VALLE, 78_532)])
        .await;
    assert!(matches!(
        failure,
        Err(RaceError::Repository(RepositoryError::Unavailable(_)))
    ));
}

#[tokio::test]
async fn empty_batch_returns_empty_outcomes() {
    let (service, _) = service_with_repository();
    let outcomes = service.sync_batch(Vec::new()).await.expect("lote vacío");
    assert!(outcomes.is_empty());
}
