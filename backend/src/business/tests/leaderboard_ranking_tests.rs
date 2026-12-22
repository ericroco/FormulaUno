use super::fixtures::{driver_slug, instant, stored, stored_recorded_at};
use crate::business::rank_drivers;

#[test]
fn ranks_drivers_by_best_lap_ascending() {
    let laps = vec![
        stored(1, driver_slug(0), 80_000, 1),
        stored(2, driver_slug(1), 78_000, 2),
        stored(3, driver_slug(2), 79_000, 3),
    ];
    let ranking = rank_drivers(&laps);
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
    let ranking = rank_drivers(&laps);
    assert_eq!(ranking.len(), 2);
    assert_eq!(ranking[0].driver_id.as_str(), driver_slug(0));
    assert_eq!(ranking[0].best_lap_ms.as_u32(), 80_000);
}

#[test]
fn breaks_equal_time_by_earliest_recorded_at() {
    let laps = vec![
        stored_recorded_at(1, driver_slug(0), 80_000, instant(5)),
        stored_recorded_at(2, driver_slug(1), 80_000, instant(3)),
    ];
    assert_eq!(rank_drivers(&laps)[0].driver_id.as_str(), driver_slug(1));
}

#[test]
fn breaks_full_tie_by_lap_id() {
    let laps = vec![
        stored(9, driver_slug(0), 80_000, 1),
        stored(4, driver_slug(1), 80_000, 1),
    ];
    assert_eq!(rank_drivers(&laps)[0].driver_id.as_str(), driver_slug(1));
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
    let ranking = rank_drivers(&laps);
    let points: Vec<u8> = ranking.iter().map(|entry| entry.points).collect();
    assert_eq!(points, vec![25, 18, 15, 12, 10, 8, 6, 4, 2, 1, 0, 0]);
}

#[test]
fn returns_empty_entries_for_track_without_laps() {
    assert!(rank_drivers(&[]).is_empty());
}
