pub const F1_POINTS_BY_POSITION: [u8; 10] = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1];

pub fn points_for_position(position: u32) -> u8 {
    position
        .checked_sub(1)
        .and_then(|zero_based| usize::try_from(zero_based).ok())
        .and_then(|index| F1_POINTS_BY_POSITION.get(index).copied())
        .unwrap_or(0)
}
