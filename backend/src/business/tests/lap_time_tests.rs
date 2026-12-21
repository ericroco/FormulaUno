use crate::business::{LAP_MS_EXCLUSIVE_MINIMUM, LAP_MS_INCLUSIVE_MAXIMUM, LapMs, LapRejection};

#[test]
fn rejects_lap_ms_equal_to_exclusive_minimum() {
    assert_eq!(
        LapMs::try_new(40_000),
        Err(LapRejection::LapMsBelowMinimum { received: 40_000 })
    );
}

#[test]
fn accepts_lap_ms_one_above_minimum() {
    assert_eq!(LapMs::try_new(40_001).map(LapMs::as_u32), Ok(40_001));
}

#[test]
fn rejects_negative_lap_ms() {
    assert_eq!(
        LapMs::try_new(-5),
        Err(LapRejection::LapMsBelowMinimum { received: -5 })
    );
}

#[test]
fn rejects_lap_ms_above_plausible_maximum() {
    assert_eq!(
        LapMs::try_new(600_001),
        Err(LapRejection::LapMsAboveMaximum { received: 600_001 })
    );
}

#[test]
fn accepts_lap_ms_at_plausible_maximum() {
    assert_eq!(LapMs::try_new(600_000).map(LapMs::as_u32), Ok(600_000));
}

#[test]
fn limits_match_the_assignment() {
    assert_eq!(LAP_MS_EXCLUSIVE_MINIMUM, 40_000);
    assert_eq!(LAP_MS_INCLUSIVE_MAXIMUM, 600_000);
}
