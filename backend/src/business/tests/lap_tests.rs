use chrono::{DateTime, TimeDelta, Utc};
use uuid::Uuid;

use super::fixtures::{ANDES, COSTA, driver_slug, instant, sample_catalog, submission};
use crate::business::{Lap, LapRejection, LapSubmission};

#[test]
fn accepts_valid_submission() {
    let lap = Lap::validate(
        &submission(1, driver_slug(0), ANDES, 78_532),
        &sample_catalog(),
    )
    .expect("vuelta válida");
    assert_eq!(lap.lap_ms().as_u32(), 78_532);
    assert_eq!(lap.driver_id().as_str(), driver_slug(0));
    assert_eq!(lap.track_id().as_str(), ANDES);
}

#[test]
fn rejects_nil_lap_id() {
    let nil_submission = LapSubmission {
        id: Uuid::nil(),
        ..submission(1, driver_slug(0), ANDES, 78_532)
    };
    assert_eq!(
        Lap::validate(&nil_submission, &sample_catalog()),
        Err(LapRejection::NilLapId)
    );
}

#[test]
fn rejects_driver_id_with_uppercase_or_spaces() {
    assert_eq!(
        Lap::validate(
            &submission(1, "Lucia Ferran", ANDES, 78_532),
            &sample_catalog()
        ),
        Err(LapRejection::InvalidDriverId("Lucia Ferran".to_owned()))
    );
}

#[test]
fn rejects_track_id_with_invalid_characters() {
    assert_eq!(
        Lap::validate(
            &submission(1, driver_slug(0), "valle_andino", 78_532),
            &sample_catalog()
        ),
        Err(LapRejection::InvalidTrackId("valle_andino".to_owned()))
    );
}

#[test]
fn rejects_unknown_driver_from_catalog() {
    assert_eq!(
        Lap::validate(
            &submission(1, "piloto-fantasma", ANDES, 78_532),
            &sample_catalog()
        ),
        Err(LapRejection::UnknownDriver("piloto-fantasma".to_owned()))
    );
}

#[test]
fn rejects_unknown_track_from_catalog() {
    assert_eq!(
        Lap::validate(
            &submission(1, driver_slug(0), "pista-fantasma", 78_532),
            &sample_catalog()
        ),
        Err(LapRejection::UnknownTrack("pista-fantasma".to_owned()))
    );
}

#[test]
fn truncates_recorded_at_to_milliseconds() {
    let precise_submission = LapSubmission {
        recorded_at: instant(0) + TimeDelta::nanoseconds(123_456_789),
        ..submission(1, driver_slug(0), ANDES, 78_532)
    };
    let lap = Lap::validate(&precise_submission, &sample_catalog()).expect("vuelta válida");
    assert_eq!(lap.recorded_at(), instant(0) + TimeDelta::milliseconds(123));
}

#[test]
fn retry_with_more_precise_recorded_at_has_same_content() {
    let original = Lap::validate(
        &submission(1, driver_slug(0), ANDES, 78_532),
        &sample_catalog(),
    )
    .expect("vuelta válida");
    let retry_submission = LapSubmission {
        recorded_at: instant(0) + TimeDelta::nanoseconds(400),
        ..submission(1, driver_slug(0), ANDES, 78_532)
    };
    let retry = Lap::validate(&retry_submission, &sample_catalog()).expect("vuelta válida");
    assert!(original.has_same_content_as(&retry));
}

#[test]
fn different_lap_ms_is_different_content() {
    let catalog = sample_catalog();
    let original = Lap::validate(&submission(1, driver_slug(0), ANDES, 78_532), &catalog)
        .expect("vuelta válida");
    let changed = Lap::validate(&submission(1, driver_slug(0), ANDES, 78_533), &catalog)
        .expect("vuelta válida");
    assert!(!original.has_same_content_as(&changed));
}

#[test]
fn different_track_is_different_content() {
    let catalog = sample_catalog();
    let original = Lap::validate(&submission(1, driver_slug(0), ANDES, 78_532), &catalog)
        .expect("vuelta válida");
    let changed = Lap::validate(&submission(1, driver_slug(0), COSTA, 78_532), &catalog)
        .expect("vuelta válida");
    assert!(!original.has_same_content_as(&changed));
}

#[test]
fn reports_first_violation_in_fixed_order() {
    let catalog = sample_catalog();
    let everything_wrong = LapSubmission {
        id: Uuid::nil(),
        ..submission(1, "MAL", "MAL", 1)
    };
    assert_eq!(
        Lap::validate(&everything_wrong, &catalog),
        Err(LapRejection::NilLapId)
    );
    assert_eq!(
        Lap::validate(&submission(1, "MAL", "MAL", 1), &catalog),
        Err(LapRejection::LapMsBelowMinimum { received: 1 })
    );
    assert_eq!(
        Lap::validate(&submission(1, "MAL", "MAL", 50_000), &catalog),
        Err(LapRejection::InvalidDriverId("MAL".to_owned()))
    );
}

#[test]
fn rejects_recorded_at_before_unix_epoch() {
    let ancient_submission = LapSubmission {
        recorded_at: DateTime::UNIX_EPOCH - TimeDelta::milliseconds(1),
        ..submission(1, driver_slug(0), ANDES, 78_532)
    };
    assert!(matches!(
        Lap::validate(&ancient_submission, &sample_catalog()),
        Err(LapRejection::RecordedAtBeforeEpoch(_))
    ));
}

#[test]
fn normalizes_leap_second_to_the_instant_postgres_stores() {
    let parse = |raw: &str| {
        DateTime::parse_from_rfc3339(raw)
            .expect("fecha de prueba")
            .with_timezone(&Utc)
    };
    let leap_submission = LapSubmission {
        recorded_at: parse("2016-12-31T23:59:60Z"),
        ..submission(1, driver_slug(0), ANDES, 78_532)
    };
    let lap = Lap::validate(&leap_submission, &sample_catalog()).expect("vuelta válida");
    assert_eq!(lap.recorded_at(), parse("2017-01-01T00:00:00Z"));
}
