use chrono::TimeDelta;

use super::fixtures::{driver_slug, instant, sample_catalog, stored};
use crate::business::{TrackActivity, has_changes_since, rank_drivers};

#[test]
fn ranks_drivers_by_best_lap_ascending() {
    let laps = vec![
        stored(1, driver_slug(0), 80_000, 1),
        stored(2, driver_slug(1), 78_000, 2),
        stored(3, driver_slug(2), 79_000, 3),
    ];
    let ranking = rank_drivers(&laps, &sample_catalog());
    let order: Vec<&str> = ranking
        .iter()
        .map(|entry| entry.driver_id.as_str())
        .collect();
    assert_eq!(order, vec![driver_slug(1), driver_slug(2), driver_slug(0)]);
    let positions: Vec<u32> = ranking.iter().map(|entry| entry.position).collect();
    assert_eq!(positions, vec![1, 2, 3]);
}

#[test]
fn uses_only_best_lap_of_each_driver() {
    let laps = vec![
        stored(1, driver_slug(0), 90_000, 1),
        stored(2, driver_slug(0), 80_000, 2),
        stored(3, driver_slug(1), 85_000, 3),
    ];
    let ranking = rank_drivers(&laps, &sample_catalog());
    assert_eq!(ranking.len(), 2);
    assert_eq!(ranking[0].driver_id.as_str(), driver_slug(0));
    assert_eq!(ranking[0].best_lap_ms.as_u32(), 80_000);
    assert_eq!(ranking[0].best_lap_id.as_uuid().as_u128(), 2);
}

#[test]
fn breaks_equal_best_lap_by_earliest_received_at() {
    let laps = vec![
        stored(1, driver_slug(0), 80_000, 5),
        stored(2, driver_slug(1), 80_000, 3),
    ];
    let ranking = rank_drivers(&laps, &sample_catalog());
    assert_eq!(ranking[0].driver_id.as_str(), driver_slug(1));
}

#[test]
fn breaks_full_tie_by_driver_id() {
    let laps = vec![
        stored(1, "tomas-ibarra", 80_000, 3),
        stored(2, "amara-nwosu", 80_000, 3),
    ];
    let ranking = rank_drivers(&laps, &sample_catalog());
    assert_eq!(ranking[0].driver_id.as_str(), "amara-nwosu");
}

#[test]
fn picks_lowest_lap_id_when_same_driver_has_identical_time_and_received_at() {
    let laps = vec![
        stored(9, driver_slug(0), 80_000, 3),
        stored(4, driver_slug(0), 80_000, 3),
    ];
    let ranking = rank_drivers(&laps, &sample_catalog());
    assert_eq!(ranking[0].best_lap_id.as_uuid().as_u128(), 4);
}

#[test]
fn assigns_points_only_to_top_ten_with_twelve_drivers() {
    let laps: Vec<_> = (0..12)
        .map(|index| {
            let offset = i64::try_from(index).expect("índice pequeño");
            stored(
                100 + index as u128,
                driver_slug(index),
                70_000 + offset * 100,
                1,
            )
        })
        .collect();
    let ranking = rank_drivers(&laps, &sample_catalog());
    let points: Vec<u8> = ranking.iter().map(|entry| entry.points).collect();
    assert_eq!(points, vec![25, 18, 15, 12, 10, 8, 6, 4, 2, 1, 0, 0]);
}

#[test]
fn counts_laps_per_driver() {
    let laps = vec![
        stored(1, driver_slug(0), 90_000, 1),
        stored(2, driver_slug(0), 80_000, 2),
        stored(3, driver_slug(0), 85_000, 3),
        stored(4, driver_slug(1), 95_000, 4),
    ];
    let ranking = rank_drivers(&laps, &sample_catalog());
    assert_eq!(ranking[0].lap_count, 3);
    assert_eq!(ranking[1].lap_count, 1);
}

#[test]
fn uses_catalog_names_for_entries() {
    let ranking = rank_drivers(&[stored(1, driver_slug(0), 80_000, 1)], &sample_catalog());
    assert_eq!(ranking[0].driver_name, format!("Piloto {}", driver_slug(0)));
    assert_eq!(ranking[0].team_name, "Equipo 0");
}

#[test]
fn returns_empty_entries_for_track_without_laps() {
    assert!(rank_drivers(&[], &sample_catalog()).is_empty());
}

#[test]
fn has_changes_without_cursor() {
    let activity = TrackActivity {
        last_change_at: Some(instant(5)),
    };
    assert!(has_changes_since(&activity, None));
}

#[test]
fn has_changes_when_track_has_no_activity() {
    let activity = TrackActivity {
        last_change_at: None,
    };
    assert!(has_changes_since(&activity, Some(instant(5))));
}

#[test]
fn has_changes_only_when_last_change_is_strictly_after_cursor() {
    let activity = TrackActivity {
        last_change_at: Some(instant(5)),
    };
    assert!(!has_changes_since(&activity, Some(instant(5))));
    assert!(!has_changes_since(&activity, Some(instant(6))));
    assert!(has_changes_since(
        &activity,
        Some(instant(5) - TimeDelta::microseconds(1))
    ));
}
