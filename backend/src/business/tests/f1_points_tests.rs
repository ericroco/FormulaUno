use crate::business::{F1_POINTS_BY_POSITION, points_for_position};

#[test]
fn awards_25_18_15_12_10_8_6_4_2_1_to_top_ten() {
    let awarded: Vec<u8> = (1..=10).map(points_for_position).collect();
    assert_eq!(awarded, vec![25, 18, 15, 12, 10, 8, 6, 4, 2, 1]);
}

#[test]
fn awards_zero_points_from_eleventh_position() {
    assert_eq!(points_for_position(11), 0);
    assert_eq!(points_for_position(20), 0);
}

#[test]
fn awards_zero_points_for_position_zero() {
    assert_eq!(points_for_position(0), 0);
}

#[test]
fn top_ten_points_sum_to_101() {
    let total: u32 = F1_POINTS_BY_POSITION
        .iter()
        .map(|points| u32::from(*points))
        .sum();
    assert_eq!(total, 101);
}
