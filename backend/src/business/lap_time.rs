use super::race_error::LapRejection;

pub const LAP_MS_EXCLUSIVE_MINIMUM: u32 = 40_000;
pub const LAP_MS_INCLUSIVE_MAXIMUM: u32 = 600_000;

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct LapMs(u32);

impl LapMs {
    pub fn try_new(raw_ms: i64) -> Result<Self, LapRejection> {
        if raw_ms <= i64::from(LAP_MS_EXCLUSIVE_MINIMUM) {
            return Err(LapRejection::LapMsBelowMinimum { received: raw_ms });
        }
        if raw_ms > i64::from(LAP_MS_INCLUSIVE_MAXIMUM) {
            return Err(LapRejection::LapMsAboveMaximum { received: raw_ms });
        }
        u32::try_from(raw_ms)
            .map(Self)
            .map_err(|_| LapRejection::LapMsAboveMaximum { received: raw_ms })
    }

    pub fn as_u32(self) -> u32 {
        self.0
    }
}
