// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from Prosecco-Gated (native/crates/tequila-pc/src/render/beer_perf.rs, V715_BEER_PERFORMANCE).
//! BEER Performance: full-resolution reflection targets with no enlargement, while the engine
//! keeps its own filters, history, and screen-space hits (Ray Reconstruction stays OFF).
//!
//! Activated when `FAYE_REBLUR=1` or `PROSECCO_BEER_PERFORMANCE=1` (default OFF).

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::OnceLock;

use super::{light, raw_title, upscaler};

static ACTIVE: AtomicBool = AtomicBool::new(false);

fn env_on(name: &str) -> bool {
    std::env::var(name).is_ok_and(|v| matches!(v.trim().to_ascii_lowercase().as_str(), "1" | "on" | "true" | "yes"))
}

pub(super) fn requested() -> bool {
    static YES: OnceLock<bool> = OnceLock::new();
    *YES.get_or_init(|| env_on("FAYE_REBLUR") || env_on("PROSECCO_BEER_PERFORMANCE"))
}

pub(super) fn active() -> bool {
    ACTIVE.load(Ordering::Acquire)
}

pub(crate) fn holds(key: &str) -> Option<f64> {
    (active() && key == "reflection_quality").then_some(2.0)
}

/// # Safety
/// Same mapped, stopped title contract as `raw_title::change`.
pub(super) unsafe fn install(base: usize) -> Result<(), String> {
    if !light::rays() || upscaler::wish() != upscaler::Who::Dlss {
        tracing::warn!("V715_BEER_PERFORMANCE refused reason=missing_rt_or_dlss");
        return Ok(());
    }
    // SAFETY: caller guarantees mapped, stopped title image.
    match unsafe { raw_title::performance(base) } {
        Ok(()) => {
            ACTIVE.store(true, Ordering::Release);
            tracing::info!("V715_BEER_PERFORMANCE armed quality=high targets=full filters=game history=game ssr=game rr=off");
            Ok(())
        }
        Err(raw_title::Refused::AsItWas(reason)) => {
            tracing::warn!("V715_BEER_PERFORMANCE refused reason={reason}");
            Ok(())
        }
        Err(raw_title::Refused::InPart(reason)) => Err(format!("Incomplete reflection setup: {reason}")),
    }
}
