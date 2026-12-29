// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from AMER (crates/larp-gpu/src/menucap.rs, Copyright (C) 2026 Moriz Brasco, GPL-3.0-or-later).
//! Adaptive static menu/map FPS cap (`FAYE_MENU_FPS_CAP`, default `30`, `0`/`off` disables).
//!
//! Prevents uncapped GPU power/thermal spikes on static pause menus, world maps, and loading
//! screens without touching active 3D gameplay. Requires `ENTER_HYSTERESIS` (10) consecutive
//! low-draw frames (`< 150` draws) to engage and releases on the very first gameplay frame
//! (`0`-frame exit lag).

use std::sync::{Mutex, OnceLock};
use std::time::{Duration, Instant};

const DEFAULT_MENU_FPS_CAP: u32 = 30;
const MIN_MENU_FPS_CAP: u32 = 15;
const MAX_MENU_FPS_CAP: u32 = 240;
/// Frames with fewer than 150 draws are static UI/menu/map/loading screens.
const MENU_DRAW_THRESHOLD: u64 = 150;
/// Consecutive low-draw frames required before capping engages.
const ENTER_HYSTERESIS: u32 = 10;

fn parse_cap(value: Option<&str>) -> Option<Duration> {
    let fps = match value.map(|v| v.trim().to_ascii_lowercase()).as_deref() {
        None | Some("") | Some("auto") => DEFAULT_MENU_FPS_CAP,
        Some("0" | "off" | "false" | "no") => return None,
        Some(raw) => match raw.parse::<u32>() {
            Ok(0) => return None,
            Ok(n) => n.clamp(MIN_MENU_FPS_CAP, MAX_MENU_FPS_CAP),
            Err(_) => DEFAULT_MENU_FPS_CAP,
        },
    };
    Some(Duration::from_nanos(1_000_000_000 / u64::from(fps)))
}

fn target_interval() -> Option<Duration> {
    static INTERVAL: OnceLock<Option<Duration>> = OnceLock::new();
    *INTERVAL.get_or_init(|| {
        let val = std::env::var("FAYE_MENU_FPS_CAP").ok();
        let interval = parse_cap(val.as_deref());
        if let Some(iv) = interval {
            tracing::info!(
                cap_fps = 1_000_000_000u64 / iv.as_nanos().max(1) as u64,
                "menucap: adaptive static menu/map FPS cap enabled (FAYE_MENU_FPS_CAP)"
            );
        } else {
            tracing::info!("menucap: off (FAYE_MENU_FPS_CAP=0)");
        }
        interval
    })
}

#[derive(Default)]
struct MenuDetector {
    low_streak: u32,
    active: bool,
    last_present: Option<Instant>,
}

impl MenuDetector {
    /// Observes a completed frame's draw count (`frame_draws`); returns `true` when the
    /// adaptive static menu/map cap should engage.
    fn observe(&mut self, frame_draws: u64) -> bool {
        if frame_draws < MENU_DRAW_THRESHOLD {
            self.low_streak = self.low_streak.saturating_add(1);
            if self.low_streak >= ENTER_HYSTERESIS {
                self.active = true;
            }
        } else {
            // Immediate 0-frame exit on the first real 3D gameplay frame.
            self.low_streak = 0;
            self.active = false;
        }
        self.active
    }
}

static STATE: OnceLock<Mutex<MenuDetector>> = OnceLock::new();

/// Called after a frame is presented. Sleeps with `pace::sleep_until` only when a static
/// menu/map/loading state (`< 150` draws for 10+ consecutive frames) completed faster than
/// the configured `FAYE_MENU_FPS_CAP` interval.
pub(super) fn after_present(frame_draws: u64) {
    let Some(interval) = target_interval() else {
        return;
    };
    let now = Instant::now();
    let deadline = {
        let mutex = STATE.get_or_init(|| Mutex::new(MenuDetector::default()));
        let mut st = mutex.lock().unwrap_or_else(|e| e.into_inner());
        let prev = st.last_present;
        let cap_now = st.observe(frame_draws);
        let next = if cap_now {
            prev.and_then(|p| {
                let target = p + interval;
                (target > now).then_some(target)
            })
        } else {
            None
        };
        st.last_present = Some(next.unwrap_or(now));
        next
    };
    if let Some(at) = deadline {
        super::pace::sleep_until(at);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn menu_detector_requires_hysteresis_and_exits_immediately() {
        let mut d = MenuDetector::default();
        for _ in 0..9 {
            assert!(!d.observe(50));
        }
        assert!(d.observe(50));
        // 0-frame exit on first active 3D frame (>= 150 draws).
        assert!(!d.observe(1200));
        // Requires 10 consecutive low-draw frames again to re-enter.
        assert!(!d.observe(20));
    }

    #[test]
    fn menu_cap_env_parsing() {
        assert_eq!(parse_cap(None), Some(Duration::from_nanos(1_000_000_000 / 30)));
        assert_eq!(parse_cap(Some("60")), Some(Duration::from_nanos(1_000_000_000 / 60)));
        assert_eq!(parse_cap(Some("0")), None);
        assert_eq!(parse_cap(Some("off")), None);
        assert_eq!(parse_cap(Some("5")), Some(Duration::from_nanos(1_000_000_000 / 15)));
        assert_eq!(parse_cap(Some("999")), Some(Duration::from_nanos(1_000_000_000 / 240)));
    }
}
