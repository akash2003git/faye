//! The card this renderer draws with (`docs/PC_RENDER.md`, "The card"): which one, what it has to be able to do, its device.
//!
//! A console has one chip, and the game was built for it. A PC has any card or several, so what the game takes for granted is asked here, once and
//! before anything is made: a card that is not enough is named together with all it lacks.
use std::collections::BTreeMap;
use std::ffi::c_void;
use std::sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering::Relaxed};
use std::sync::{Mutex, OnceLock, PoisonError};
use std::time::{Duration, Instant};

use windows::Win32::Graphics::Direct3D::D3D_FEATURE_LEVEL_12_0;
use windows::Win32::Graphics::Direct3D12::*;
use windows::Win32::Graphics::Dxgi::*;
use windows::core::{Interface, PCSTR};

use super::{crash, cvv, driver_profile, sampler_places};
use crate::d3d::err;

use cvv::probe::{cards, check, in_turn, listed, name_of, named};
pub(super) use cvv::probe::{ADAPTER_LUID, luid};

// Darner 667a533 and f45d664 (GPL-3.0-or-later).
/// AMD's cards by their kind: what their driver is spared goes by that ([`radeon`]).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum Radeon {
    /// The RX 6000 cards, and those inside a processor of that time.
    Rdna2,
    /// The RX 7000 cards for sure.
    Rdna3,
    /// Every other.
    Later,
}

impl Radeon {
    /// By a card's maker and number.
    fn of(vendor: u32, device: u32) -> Option<Radeon> {
        (vendor == 0x1002).then_some(match device {
            0x744c | 0x747e | 0x73f0 | 0x7480 | 0x7483 | 0x7499 | 0x749f => Radeon::Rdna3,
            0x73a0..=0x73ff | 0x7420..=0x743f | 0x163f | 0x1435 | 0x1681 | 0x164e | 0x13c0 | 0x1506 => Radeon::Rdna2,
            _ => Radeon::Later,
        })
    }
}

#[cfg(test)]
thread_local! {
    /// What [`radeon`] says on this thread (tests).
    pub(super) static TEST_RADEON: std::cell::Cell<Option<Radeon>> = const { std::cell::Cell::new(None) };
}

/// Which of AMD's cards the renderer's is, if it is one. (Nobody's until there is one.)
pub(super) fn radeon() -> Option<Radeon> {
    #[cfg(test)]
    if let Some(kind) = TEST_RADEON.get() {
        return Some(kind);
    }
    get().and_then(|card| card.radeon)
}

/// Until a card is chosen, leave the player's setting alone.
pub(super) fn traces() -> bool {
    get().is_none_or(|card| card.traces)
}

pub(super) fn rays_of(device: &ID3D12Device) -> i32 {
    let mut options = D3D12_FEATURE_DATA_D3D12_OPTIONS5::default();
    // SAFETY: a plain query into our own structure.
    unsafe { device.CheckFeatureSupport(D3D12_FEATURE_D3D12_OPTIONS5, (&raw mut options).cast(), size_of_val(&options) as u32) }
        .map_or(0, |()| options.RaytracingTier.0)
}

/// The card's device and the queue for graphics, once [`make`] has made them, and the bytes of memory it has.
pub(super) struct Card {
    pub(super) device: ID3D12Device,
    pub(super) graphics: ID3D12CommandQueue,
    pub(super) memory: u64,
    /// Who made it (PCI's number).
    pub(super) vendor: u32,
    radeon: Option<Radeon>,
    traces: bool,
    /// (Kept, so that the samplers keep their places.)
    _samplers: Vec<ID3D12RootSignature>,
}

static CARD: OnceLock<Card> = OnceLock::new();

pub(super) fn get() -> Option<&'static Card> {
    CARD.get()
}

/// What this process has of the card's own memory, and how much it may have: what Windows gives it (beyond that, some of it is put
/// away elsewhere), a little more on a card of 6 GB, or less if the player says so ([`super::limit`]).
pub(super) fn memory_used() -> Option<[u64; 2]> {
    memory_of(DXGI_MEMORY_SEGMENT_GROUP_LOCAL).map(limited)
}

fn limited([used, room]: [u64; 2]) -> [u64; 2] {
    [used, super::limit::of(room)]
}

static IS_SHORT: AtomicBool = AtomicBool::new(false);
/// Cached bytes by which local VRAM usage exceeds the DXGI budget (`used.saturating_sub(room)`).
static OVER_BUDGET: AtomicU64 = AtomicU64::new(0);
/// Cached latest local VRAM usage (bytes) from DXGI local-memory queries.
static LAST_USED: AtomicU64 = AtomicU64::new(0);
/// What was in use and to be had when a frame ended last (0 to be had: nobody knows, or memory was refused a short time ago).
static SEEN: [AtomicU64; 2] = [const { AtomicU64::new(0) }; 2];

/// Updates cached over-budget pressure from a fresh DXGI local-memory query.
pub(super) fn note_memory(used: u64, room: u64) {
    LAST_USED.store(used, Relaxed);
    OVER_BUDGET.store(used.saturating_sub(room), Relaxed);
}

/// Cached bytes over the local DXGI budget (`0` while within budget).
#[allow(dead_code)]
pub(super) fn over_budget_bytes() -> u64 {
    OVER_BUDGET.load(Relaxed)
}

/// Dedicated physical VRAM of the active GPU (`0` before card init).
pub(super) fn physical_vram_bytes() -> u64 {
    CARD.get().map_or(0, |c| c.memory)
}

/// Cached bytes by which local VRAM usage exceeds physical GPU memory (`0` while within physical VRAM).
#[allow(dead_code)]
pub(super) fn physical_overflow_bytes() -> u64 {
    let phys = physical_vram_bytes();
    if phys == 0 {
        return 0;
    }
    LAST_USED.load(Relaxed).saturating_sub(phys)
}

/// The same, without a question to the driver.
pub(super) fn seen() -> [u64; 2] {
    SEEN.each_ref().map(|n| n.load(Relaxed))
}

// Nerr / beef-71 ab44cbd (GPL-3.0-or-later). Reserve extra headroom for caches only.
// IS_SHORT also governs live effects (including RR), whose quality policy must not change.
static TRIM_EARLY: AtomicBool = AtomicBool::new(false);

pub(super) fn adaptive_trim() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| super::dlss_inputs::says("LARP_PC_VRAM_ADAPTIVE"))
}

// Sample the active generator on the frame thread. The upload worker must not load a vendor
// API or poll game state while holding the texture books.
static FG_RESERVE: AtomicBool = AtomicBool::new(false);

pub(super) fn fg_reserve() -> bool {
    FG_RESERVE.load(Relaxed)
}

pub(super) fn trim_short(was: bool, used: u64, room: u64, fg: bool, adaptive: bool) -> bool {
    let margin = super::limit::margin(room, fg);
    let hysteresis = if adaptive && was { 256 << 20 } else { 0 };
    room.saturating_sub(used) < margin + hysteresis
}

/// Until when it counts as short whatever Windows says, for memory was refused ([`again`]).
static REFUSED: Mutex<Option<Instant>> = Mutex::new(None);

/// Only frame-end polling shares a sample. Allocations and diagnostics still ask DXGI directly.
#[derive(Default)]
struct LookCache {
    sample: Mutex<Option<(Instant, u64, u64)>>,
    invalid: AtomicBool,
}

static LOOK_CACHE: LookCache = LookCache { sample: Mutex::new(None), invalid: AtomicBool::new(false) };

impl LookCache {
    /// Returns `(sample, fresh)` where `fresh` is `true` only when DXGI was queried anew (not a cached repeat).
    fn poll_fresh(&self, now: Instant, enabled: bool, query: impl FnOnce() -> Option<[u64; 2]>) -> (Option<[u64; 2]>, bool) {
        if !enabled {
            return (query(), true);
        }
        let mut sample = self.sample.lock().unwrap_or_else(PoisonError::into_inner);
        // Clear before querying so a refusal racing DXGI still forces another poll next frame.
        if !self.invalid.swap(false, Relaxed)
            && let Some((at, used, budget)) = *sample
            && now.duration_since(at) < Duration::from_millis(50)
        {
            return (Some([used, budget]), false);
        }
        let memory = query();
        *sample = memory.map(|[used, budget]| (now, used, budget));
        (memory, memory.is_some())
    }

    #[cfg(test)]
    fn poll(&self, now: Instant, enabled: bool, query: impl FnOnce() -> Option<[u64; 2]>) -> Option<[u64; 2]> {
        self.poll_fresh(now, enabled, query).0
    }

    fn invalidate(&self) {
        // An allocator holding its own lock must never wait for a driver query.
        self.invalid.store(true, Relaxed);
    }
}

/// Prosecco-Gated Wave D2.7.4 live self-adjusting closed-loop `SpillGuard`:
/// - Never fires in steady-state `room .. physical_vram` (`5,226–5,994 MiB` on RTX 3060 6 GB).
/// - Dynamically scales threshold to `physical_vram.max(room + 512 MiB) + backoff_bytes`.
/// - Uses lock-free live frame-time EMA (`frames::is_strained_for`) to stay quiet when FPS is locked and act fast
///   (`~300 ms`) when FPS is actually strained above physical VRAM, keeping `1` warm spare per kind unless in severe
///   physical overcommit (`>= physical + 256 MiB`).
/// - Closed-loop feedback: if a trim freed `0 B` or VRAM bounced back without improving FPS, exponentially backs off
///   cooldown (`3 s -> 6 s -> 12 s -> 24 s`) and raises threshold `+128 MiB` (up to `+512 MiB`); if a trim freed
///   `>= 8 MiB` and actually relieved VRAM or improved FPS, stays snappy (`3 s`) and relaxes threshold back down.
/// - Kill-switch: `LARP_PC_SPILL_TRIM=0`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct TrimPlan {
    trim_number: u64,
    min_age: Duration,
    keep_spare_per_kind: usize,
    /// When strained above physical VRAM (`> phys`, `0` extra margin), also non-blockingly sweep empty
    /// placed texture heaps and excess empty `space` dealt heaps (keeping `keep_spare_space` warm spares).
    multi_pool: bool,
    keep_spare_space: usize,
}

struct SpillGuard {
    over_streak: u32,
    calm_streak: u32,
    cooldown: u32,
    cooldown_polls: u32,
    backoff_bytes: u64,
    trims: u64,
    /// Snapshot of the last trim awaiting closed-loop effectiveness evaluation when cooldown finishes.
    last_trim: Option<(u64, u32, u64)>,
}

impl SpillGuard {
    const STREAK_STRAINED: u32 = 6;   // ~300 ms sustained when FPS is dropping
    const STREAK_HEALTHY: u32 = 16;   // ~800 ms sustained when FPS is locked
    const CALM_RELAX_POLLS: u32 = 30; // ~1.5 s sustained <= physical VRAM to step down backoff
    const COOLDOWN_BASE: u32 = 60;    // ~3.0 s at 50 ms fresh polls
    const COOLDOWN_MAX: u32 = 480;    // ~24.0 s max backoff when trims are ineffective
    const BACKOFF_STEP: u64 = 128 << 20;
    const BACKOFF_MAX: u64 = 512 << 20;
    const SEVERE_MARGIN: u64 = 256 << 20;
    const MIN_EFFECTIVE_BYTES: u64 = 8 << 20;

    const fn new() -> Self {
        Self {
            over_streak: 0,
            calm_streak: 0,
            cooldown: 0,
            cooldown_polls: Self::COOLDOWN_BASE,
            backoff_bytes: 0,
            trims: 0,
            last_trim: None,
        }
    }

    fn base_threshold(room: u64, physical: u64) -> u64 {
        physical.max(room.saturating_add(512 << 20))
    }

    fn observe(&mut self, fresh: bool, used: u64, room: u64, physical: u64, ema_us: u32, target_us: u32) -> Option<TrimPlan> {
        if !fresh || room == 0 {
            return None;
        }
        // Clean relief below DXGI budget: immediately reset pressure state and backoff.
        if used <= room {
            self.over_streak = 0;
            self.calm_streak = 0;
            self.backoff_bytes = 0;
            self.cooldown_polls = Self::COOLDOWN_BASE;
            self.last_trim = None;
            if self.cooldown > 0 {
                self.cooldown -= 1;
            }
            return None;
        }
        let base = Self::base_threshold(room, physical);
        if self.cooldown > 0 {
            self.cooldown -= 1;
            if self.cooldown == 0
                && let Some((prev_used, prev_ema, freed_bytes)) = self.last_trim.take()
            {
                let vram_relieved = used <= base || used.saturating_add(Self::MIN_EFFECTIVE_BYTES) < prev_used;
                let fps_improved = prev_ema > 0 && ema_us > 0 && ema_us.saturating_add(1_000) < prev_ema;
                if freed_bytes >= Self::MIN_EFFECTIVE_BYTES && (vram_relieved || fps_improved) {
                    self.cooldown_polls = (self.cooldown_polls / 2).max(Self::COOLDOWN_BASE);
                    self.backoff_bytes = self.backoff_bytes.saturating_sub(Self::BACKOFF_STEP);
                } else {
                    self.cooldown_polls = (self.cooldown_polls.saturating_mul(2)).min(Self::COOLDOWN_MAX);
                    self.backoff_bytes = (self.backoff_bytes + Self::BACKOFF_STEP).min(Self::BACKOFF_MAX);
                }
            }
            if used <= base {
                self.over_streak = 0;
                self.calm_streak = self.calm_streak.saturating_add(1);
                if self.calm_streak >= Self::CALM_RELAX_POLLS
                    && (self.backoff_bytes > 0 || self.cooldown_polls > Self::COOLDOWN_BASE)
                {
                    self.backoff_bytes = self.backoff_bytes.saturating_sub(Self::BACKOFF_STEP);
                    self.cooldown_polls = (self.cooldown_polls / 2).max(Self::COOLDOWN_BASE);
                    self.calm_streak = 0;
                }
            } else {
                self.calm_streak = 0;
            }
            return None;
        }

        if used <= base {
            self.over_streak = 0;
            if self.backoff_bytes > 0 || self.cooldown_polls > Self::COOLDOWN_BASE {
                self.calm_streak = self.calm_streak.saturating_add(1);
                if self.calm_streak >= Self::CALM_RELAX_POLLS {
                    self.backoff_bytes = self.backoff_bytes.saturating_sub(Self::BACKOFF_STEP);
                    self.cooldown_polls = (self.cooldown_polls / 2).max(Self::COOLDOWN_BASE);
                    self.calm_streak = 0;
                }
            } else {
                self.calm_streak = 0;
            }
            return None;
        }

        self.calm_streak = 0;
        let threshold = base.saturating_add(self.backoff_bytes);
        if used <= threshold {
            self.over_streak = 0;
            return None;
        }

        let strained = super::frames::is_strained_for(ema_us, target_us);
        let need_streak = if strained { Self::STREAK_STRAINED } else { Self::STREAK_HEALTHY };
        self.over_streak = self.over_streak.saturating_add(1);
        if self.over_streak < need_streak {
            return None;
        }

        self.over_streak = 0;
        self.trims = self.trims.saturating_add(1);
        SPILL_GUARD_TRIMS.fetch_add(1, Relaxed);
        let multi_pool = strained;
        let severe = strained && used >= base.saturating_add(Self::SEVERE_MARGIN);
        let (min_age, keep_spare_per_kind, keep_spare_space) = if severe {
            (Duration::from_millis(200), 0, 1)
        } else {
            (Duration::from_millis(500), 1, 2)
        };
        Some(TrimPlan { trim_number: self.trims, min_age, keep_spare_per_kind, multi_pool, keep_spare_space })
    }

    fn record_result(&mut self, used: u64, ema_us: u32, freed_bytes: u64) {
        if freed_bytes == 0 {
            self.cooldown_polls = (self.cooldown_polls.saturating_mul(2)).min(Self::COOLDOWN_MAX);
            self.backoff_bytes = (self.backoff_bytes + Self::BACKOFF_STEP).min(Self::BACKOFF_MAX);
            self.cooldown = self.cooldown_polls;
            self.last_trim = None;
        } else {
            self.cooldown = self.cooldown_polls;
            self.last_trim = Some((used, ema_us, freed_bytes));
        }
    }
}

static SPILL_GUARD: Mutex<SpillGuard> = Mutex::new(SpillGuard::new());
static SPILL_GUARD_TRIMS: AtomicU64 = AtomicU64::new(0);

/// Total number of closed-loop `SpillGuard` trim passes executed this session.
pub(super) fn spill_guard_trims() -> u64 {
    SPILL_GUARD_TRIMS.load(Relaxed)
}

pub(super) fn spill_trim_on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| super::dlss_inputs::says("LARP_PC_SPILL_TRIM"))
}

pub(super) fn invalidate_look_cache() {
    LOOK_CACHE.invalidate();
}

/// Dispatches SpillGuard trims across VRAM pools (files_card + multi-pool space empties).
fn run_spill_trim(plan: TrimPlan) -> (u32, u64, u64, u64, bool) {
    let (files_heaps, files_bytes) = super::files_card::trim_empties(plan.min_age, plan.keep_spare_per_kind);
    let used_multi_pool = plan.multi_pool || files_bytes == 0;
    let (extra_heaps, extra_bytes) = if used_multi_pool {
        super::hooks::trim_renderer_empties(plan.min_age, plan.keep_spare_space)
    } else {
        (0, 0)
    };
    (
        files_heaps.saturating_add(extra_heaps),
        files_bytes.saturating_add(extra_bytes),
        files_bytes,
        extra_bytes,
        used_multi_pool,
    )
}

/// A frame ended: whether the card's memory is short is looked at anew.
pub(super) fn look() {
    static CACHE: OnceLock<bool> = OnceLock::new();
    let cache = *CACHE.get_or_init(|| super::dlss_inputs::says("LARP_PC_CARD_POLL_CACHE"));
    // Apply changes to the player's limit and run the pressure and RR policies every frame, even on a cache hit.
    let (raw, fresh) = LOOK_CACHE.poll_fresh(Instant::now(), cache, || memory_of(DXGI_MEMORY_SEGMENT_GROUP_LOCAL));
    let memory = raw.map(limited);
    let refused = REFUSED.lock().unwrap_or_else(PoisonError::into_inner).is_some_and(|until| Instant::now() < until);
    let short = refused || memory.is_some_and(|[used, room]| trim_short(false, used, room, false, false));
    static RAISE: OnceLock<bool> = OnceLock::new();
    let fg = *RAISE.get_or_init(|| super::dlss_inputs::says("LARP_PC_FG_VRAM_RESERVE"))
        && super::generate::wanted().is_ok_and(|count| count != 0);
    FG_RESERVE.store(fg, Relaxed);
    let early = memory.is_some_and(|[used, room]| trim_short(TRIM_EARLY.load(Relaxed), used, room, fg, adaptive_trim()));
    TRIM_EARLY.store(early, Relaxed);
    IS_SHORT.store(short, Relaxed);
    let [used, room] = memory.filter(|_| !refused).unwrap_or_default();
    SEEN[0].store(used, Relaxed);
    SEEN[1].store(room, Relaxed);
    if let Some([used, room]) = memory {
        note_memory(used, room);
        if spill_trim_on() && fresh {
            let physical = physical_vram_bytes();
            let ema_us = super::frames::ema_frame_us();
            let target_us = super::frames::target_frame_us();
            let plan = SPILL_GUARD
                .lock()
                .unwrap_or_else(PoisonError::into_inner)
                .observe(fresh, used, room, physical, ema_us, target_us);
            if let Some(plan) = plan {
                let (freed_heaps, freed_bytes, files_bytes, extra_bytes, used_multi_pool) = run_spill_trim(plan);
                let (next_cooldown, next_backoff_mib) = {
                    let mut guard = SPILL_GUARD.lock().unwrap_or_else(PoisonError::into_inner);
                    guard.record_result(used, ema_us, freed_bytes);
                    (guard.cooldown_polls, guard.backoff_bytes >> 20)
                };
                if freed_bytes > 0 {
                    invalidate_look_cache();
                }
                if plan.trim_number <= 8 || plan.trim_number.is_power_of_two() {
                    tracing::info!(
                        trims = plan.trim_number,
                        used_mib = used >> 20,
                        room_mib = room >> 20,
                        phys_mib = physical >> 20,
                        ema_ms = ema_us as f32 / 1000.0,
                        freed_heaps,
                        freed_mib = freed_bytes >> 20,
                        files_mib = files_bytes >> 20,
                        extra_mib = extra_bytes >> 20,
                        multi_pool = used_multi_pool,
                        keep_spare = plan.keep_spare_per_kind,
                        cooldown_polls = next_cooldown,
                        backoff_mib = next_backoff_mib,
                        "PC renderer: adaptive spill guard evaluated over-physical VRAM"
                    );
                }
            }
        }
    }
    super::rr::has_room(memory.map_or(0, |[_, room]| room), short);
    vram_reserve_tick();
}

/// AMER WDDM local VRAM reservation (`FAYE_VRAM_RESERVE`, default `1` on `< 10 GiB` cards):
/// calls `IDXGIAdapter3::SetVideoMemoryReservation` with a 16 MiB safety margin below
/// `AvailableForReservation`, 32 MiB hysteresis, and 1 s cadence so background Windows apps
/// cannot shrink the local DXGI budget mid-session.
const VRAM_RESERVE_AUTO_UNDER: u64 = 10 << 30;
const VRAM_RESERVE_INTERVAL: Duration = Duration::from_secs(1);
const VRAM_RESERVE_SAFETY_MARGIN: u64 = 16 << 20;
const VRAM_RESERVE_HYSTERESIS: u64 = 32 << 20;
const VRAM_RESERVE_MAX_REFUSALS: u32 = 5;

fn vram_reserve_on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| {
        !std::env::var("FAYE_VRAM_RESERVE")
            .is_ok_and(|v| matches!(v.trim().to_ascii_lowercase().as_str(), "0" | "off" | "false" | "no"))
    })
}

fn vram_reserve_enabled(on: bool, dedicated: u64) -> bool {
    on && dedicated > 0 && dedicated < VRAM_RESERVE_AUTO_UNDER
}

fn vram_reserve_target(system_budget: u64, available_for_reservation: u64) -> u64 {
    let safe_available = if available_for_reservation > VRAM_RESERVE_SAFETY_MARGIN {
        available_for_reservation - VRAM_RESERVE_SAFETY_MARGIN
    } else {
        available_for_reservation
    };
    system_budget.min(safe_available)
}

fn vram_reserve_should_update(
    held: Option<u64>,
    current_reservation: u64,
    available_for_reservation: u64,
    target: u64,
) -> bool {
    if target == 0 {
        return false;
    }
    let Some(prev) = held else {
        return true;
    };
    target.abs_diff(prev) >= VRAM_RESERVE_HYSTERESIS
        || current_reservation.saturating_add(VRAM_RESERVE_HYSTERESIS) <= target
        || (available_for_reservation < prev && target < prev)
}

struct VramReserveState {
    last_check: Option<Instant>,
    logged_init: bool,
    held: Option<u64>,
    refusals: u32,
    stopped: bool,
}

static VRAM_RESERVE: Mutex<VramReserveState> = Mutex::new(VramReserveState {
    last_check: None,
    logged_init: false,
    held: None,
    refusals: 0,
    stopped: false,
});

static VRAM_RESERVED_BYTES: AtomicU64 = AtomicU64::new(0);

#[allow(dead_code)]
pub(super) fn vram_reserved_bytes() -> u64 {
    VRAM_RESERVED_BYTES.load(Relaxed)
}

fn vram_reserve_tick() {
    let Ok(mut st) = VRAM_RESERVE.try_lock() else {
        return;
    };
    if st.stopped {
        return;
    }
    if st.last_check.is_some_and(|at| at.elapsed() < VRAM_RESERVE_INTERVAL) {
        return;
    }
    st.last_check = Some(Instant::now());

    if !st.logged_init {
        let dedicated = physical_vram_bytes();
        // Card not initialized yet: wait for next 1 s tick instead of permanently stopping.
        if dedicated == 0 {
            return;
        }
        st.logged_init = true;
        let enabled = vram_reserve_enabled(vram_reserve_on(), dedicated);
        tracing::info!(
            enabled,
            dedicated_mib = dedicated >> 20,
            "PC renderer: WDDM local VRAM reservation (FAYE_VRAM_RESERVE)"
        );
        if !enabled {
            st.stopped = true;
            return;
        }
    }

    let Some(adapter) = adapter3() else {
        st.stopped = true;
        return;
    };
    let mut info = DXGI_QUERY_VIDEO_MEMORY_INFO::default();
    // SAFETY: plain DXGI query on the cached live adapter.
    if unsafe { adapter.QueryVideoMemoryInfo(0, DXGI_MEMORY_SEGMENT_GROUP_LOCAL, &mut info) }.is_err() {
        st.stopped = true;
        return;
    }
    let target = vram_reserve_target(info.Budget, info.AvailableForReservation);
    if !vram_reserve_should_update(st.held, info.CurrentReservation, info.AvailableForReservation, target) {
        return;
    }

    // SAFETY: plain DXGI reservation call on the cached live adapter.
    match unsafe { adapter.SetVideoMemoryReservation(0, DXGI_MEMORY_SEGMENT_GROUP_LOCAL, target) } {
        Ok(()) => {
            let prev_held_mib = st.held.unwrap_or(0) >> 20;
            st.held = Some(target);
            st.refusals = 0;
            VRAM_RESERVED_BYTES.store(target, Relaxed);
            tracing::info!(
                asked_mib = target >> 20,
                available_mib = info.AvailableForReservation >> 20,
                budget_mib = info.Budget >> 20,
                prev_held_mib,
                prev_current_mib = info.CurrentReservation >> 20,
                "PC renderer: updated WDDM local VRAM reservation"
            );
        }
        Err(err) => {
            st.refusals += 1;
            tracing::warn!(
                refusal = st.refusals,
                max_refusals = VRAM_RESERVE_MAX_REFUSALS,
                asked_mib = target >> 20,
                available_mib = info.AvailableForReservation >> 20,
                budget_mib = info.Budget >> 20,
                error = %err,
                "PC renderer: WDDM refused local VRAM reservation"
            );
            if st.refusals >= VRAM_RESERVE_MAX_REFUSALS {
                tracing::warn!(
                    "PC renderer: stopping WDDM local VRAM reservation after {} consecutive refusals",
                    VRAM_RESERVE_MAX_REFUSALS
                );
                st.stopped = true;
            }
        }
    }
}

/// Makes something that takes memory of the card's. If there is none to be had, `give` gives back what nobody uses, all others give back theirs in the
/// next frames, and it is tried once more. From Tequila's `crates/larp-gpu/src/cardmem/commit.rs` (GPL-3.0-or-later); `LARP_COMMIT_GIVE_BACK=0`: once is
/// enough.
pub(super) fn again<T>(mut make: impl FnMut() -> windows::core::Result<T>, give: impl FnOnce()) -> windows::core::Result<T> {
    static ON: OnceLock<bool> = OnceLock::new();
    static SAID: AtomicUsize = AtomicUsize::new(0);
    // (No memory; the same of Windows; no more that Windows could promise.)
    const NONE: [u32; 3] = [0x8007_000e, 0x8007_0008, 0x8007_05af];
    let first = make();
    let Err(why) = &first else { return first };
    let on = || *ON.get_or_init(|| !std::env::var("LARP_COMMIT_GIVE_BACK").is_ok_and(|v| matches!(v.trim().to_ascii_lowercase().as_str(), "0" | "off" | "false" | "no")));
    if !NONE.contains(&(why.code().0 as u32)) {
        return first;
    }
    invalidate_look_cache();
    if !on() {
        return first;
    }
    *REFUSED.lock().unwrap_or_else(PoisonError::into_inner) = Some(Instant::now() + KEPT);
    IS_SHORT.store(true, Relaxed);
    give();
    let second = make().inspect_err(|_| invalidate_look_cache());
    if SAID.fetch_add(1, Relaxed) < 8 {
        let memory = memory().map_or(String::new(), |memory| format!("; {}", memory_line(memory)));
        tracing::warn!("PC renderer: memory was refused ({why}); tried once more: {}{memory}", if second.is_ok() { "there" } else { "refused again" });
    }
    second
}

/// Whether the card's memory is short: what is only kept for the next one who might want it goes back at once then.
pub(super) fn short() -> bool {
    IS_SHORT.load(Relaxed)
}

/// What is kept for so long with nothing in it is not wanted any more.
const KEPT: Duration = Duration::from_secs(5);
/// Under short VRAM pressure with `SpillGuard` active, keep empty heaps for 1.5 s (45 frames at 30 FPS)
/// instead of releasing at 0 ms and triggering immediate `CreateHeap` churn on the next frame.
const KEPT_SHORT: Duration = Duration::from_millis(1500);

fn is_done_with_for(elapsed: Duration, is_short: bool, trim_early: bool, spill_trim: bool) -> bool {
    if spill_trim {
        let ttl = if is_short || trim_early { KEPT_SHORT } else { KEPT };
        elapsed >= ttl
    } else {
        is_short || trim_early || elapsed >= KEPT
    }
}

/// Whether memory nothing has been in since then goes back to the card. (By the clock and not by frames alone: those are longest when there is not
/// enough memory.)
pub(super) fn is_done_with(since: Instant) -> bool {
    is_done_with_for(since.elapsed(), short(), TRIM_EARLY.load(Relaxed), spill_trim_on())
}

/// Enables explicit D3D12 residency priorities (`MAXIMUM` BVH/arena, `HIGH` RT/DS & active heaps, `LOW` streamed
/// `files_card` world texture heaps, `MINIMUM` cold/orphan RT/DS; `LARP_RESIDENCY_PRIORITY=0` disables all hints).
pub(super) fn residency_priority_on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| {
        !std::env::var("LARP_RESIDENCY_PRIORITY")
            .is_ok_and(|v| matches!(v.trim().to_ascii_lowercase().as_str(), "0" | "off" | "false" | "no"))
    })
}

/// This memory of the card's is to stay there when there is not enough for everybody. Windows puts away what counts least, and what it put away lies
/// in ordinary memory then, which the card reads fifty times slower, long after there is room again. By itself it holds textures that are drawn to
/// above all the rest; what a frame cannot do without comes to them or above them (`above`), and the textures of the files are the first to go.
pub(super) fn stays(device: &ID3D12Device, heap: &ID3D12Heap, above: bool) {
    if !residency_priority_on() {
        return;
    }
    let how = if above { D3D12_RESIDENCY_PRIORITY_MAXIMUM } else { D3D12_RESIDENCY_PRIORITY_HIGH };
    // SAFETY: a live heap; both lists live for the call. (If it fails the heap counts as others do.)
    let _ = unsafe { device.cast::<ID3D12Device1>().and_then(|d| d.SetResidencyPriority(1, &heap.cast().ok(), &how)) };
}

/// Marks a standalone committed D3D12 resource (e.g. every-frame RT/DS render targets) `HIGH` (or `MAXIMUM`)
/// residency priority so WDDM never evicts active render targets before `LOW`-priority streamed world textures.
/// Only call on committed resources (D3D12 forbids `SetResidencyPriority` on placed/reserved resources).
#[allow(dead_code)]
pub(super) fn stays_resource(device: &ID3D12Device, resource: &ID3D12Resource, above: bool) {
    if !residency_priority_on() {
        return;
    }
    let how = if above { D3D12_RESIDENCY_PRIORITY_MAXIMUM } else { D3D12_RESIDENCY_PRIORITY_HIGH };
    // SAFETY: a live committed resource cast to `ID3D12Pageable`.
    let _ = unsafe { device.cast::<ID3D12Device1>().and_then(|d| d.SetResidencyPriority(1, &resource.cast().ok(), &how)) };
}

/// Demotes an idle standalone committed D3D12 resource (e.g. cold/orphan RT/DS targets) to
/// `D3D12_RESIDENCY_PRIORITY_MINIMUM` so WDDM pages idle targets out to shared RAM first — even ahead of
/// `LOW`-priority streamed `files_card` world textures.
/// Only call on committed resources (D3D12 forbids `SetResidencyPriority` on placed/reserved resources).
#[allow(dead_code)]
pub(super) fn minimum_priority_resource(device: &ID3D12Device, resource: &ID3D12Resource) {
    if !residency_priority_on() {
        return;
    }
    let how = D3D12_RESIDENCY_PRIORITY_MINIMUM;
    // SAFETY: a live committed resource cast to `ID3D12Pageable`.
    let _ = unsafe { device.cast::<ID3D12Device1>().and_then(|d| d.SetResidencyPriority(1, &resource.cast().ok(), &how)) };
}

/// Marks a streamed world-texture heap `LOW` residency priority so transient `> 5,226 MiB` spikes deterministically
/// spill cold world textures before touching `HIGH` RT/DS targets, `HIGH` shader/buffer heaps, or `NORMAL` DLSS/PSOs.
#[allow(dead_code)]
pub(super) fn low_priority(device: &ID3D12Device, heap: &ID3D12Heap) {
    if !residency_priority_on() {
        return;
    }
    let how = D3D12_RESIDENCY_PRIORITY_LOW;
    // SAFETY: a live heap cast to `ID3D12Pageable`.
    let _ = unsafe { device.cast::<ID3D12Device1>().and_then(|d| d.SetResidencyPriority(1, &heap.cast().ok(), &how)) };
}

/// The bytes in the card's memory, how many there is room for, and how many lie beside it: ordinary memory the card reads, slowly. Some are there on
/// purpose, and what was put away for want of room comes on top.
pub(super) fn memory() -> Option<[u64; 3]> {
    let ([used, room], [beside, _]) = (memory_used()?, memory_of(DXGI_MEMORY_SEGMENT_GROUP_NON_LOCAL)?);
    Some([used, room, beside])
}

/// What Windows gives this process and what it has, of the card's own memory and of the PC's beside it. (Its own word: what the player says of
/// it, and what a card of 6 GB counts as, [`super::limit`], is a wish of ours, and no lack of memory.)
pub(super) fn groups() -> Option<[[u64; 2]; 2]> {
    let of = |kind| memory_of(kind).map(|[used, room]| [room, used]);
    Some([of(DXGI_MEMORY_SEGMENT_GROUP_LOCAL)?, of(DXGI_MEMORY_SEGMENT_GROUP_NON_LOCAL)?])
}

/// The same in a few words, for the log.
pub(super) fn memory_line([used, room, beside]: [u64; 3]) -> String {
    let strayed = super::strayed::bytes();
    let moved = if strayed < super::strayed::WORTH_A_WORD { String::new() } else { format!(" ({} MiB of the card's moved out by Windows)", strayed >> 20) };
    format!("{} of {} MiB on the card, {} beside it{moved}", used >> 20, room >> 20, beside >> 20)
}

/// How the card is while the game stands still: its device's end with the exact code, if it is gone, else its memory. This asks the driver, and one that
/// hangs may not answer: whatever else there is to say of such a game is said before. (VK #42, #3966, v0.9.2, GPL-3.0-or-later.)
pub(super) fn standing() -> String {
    // SAFETY: a plain query.
    let gone = get().and_then(|card| unsafe { card.device.GetDeviceRemovedReason() }.err());
    state(gone, memory_used)
}

fn state(gone: Option<windows::core::Error>, memory: impl FnOnce() -> Option<[u64; 2]>) -> String {
    if let Some(why) = gone {
        // (Last, in the form the launcher reads: [`crash::ended`].)
        return format!("the card's device is gone: {}; dxgi_removal_reason={:#010x}", why.message(), why.code().0);
    }
    memory().map_or("the card does not say what memory it has".into(), |[used, room]| format!("the card's device is there and has {} of {} MiB", used >> 20, room >> 20))
}

fn adapter3() -> Option<&'static IDXGIAdapter3> {
    static ADAPTER: OnceLock<Option<IDXGIAdapter3>> = OnceLock::new();
    let device = &get()?.device;
    // SAFETY: plain creations and questions.
    ADAPTER
        .get_or_init(|| unsafe {
            let factory: IDXGIFactory4 = CreateDXGIFactory2(DXGI_CREATE_FACTORY_FLAGS(0)).ok()?;
            factory.EnumAdapterByLuid(device.GetAdapterLuid()).ok()
        })
        .as_ref()
}

/// What this process has of one kind of memory, and what Windows gives it.
fn memory_of(kind: DXGI_MEMORY_SEGMENT_GROUP) -> Option<[u64; 2]> {
    let adapter = adapter3()?;
    let mut said = DXGI_QUERY_VIDEO_MEMORY_INFO::default();
    // SAFETY: as above.
    unsafe { adapter.QueryVideoMemoryInfo(0, kind, &mut said) }.ok()?;
    Some([said.CurrentUsage, said.Budget])
}

/// The card the player chose, by its number among [`listed`]; nought: none.
static CHOSEN: AtomicUsize = AtomicUsize::new(0);
pub(super) fn choose(which: Option<usize>) {
    CHOSEN.store(which.unwrap_or(0), Relaxed);
}


pub(super) fn names() -> Vec<String> {
    let all = cards().map(|cards| named(&cards)).unwrap_or_default();
    listed(&all).into_iter().map(|i| all[i].0.clone()).collect()
}

/// What is to watch over the device has to be there before it: the debug layer (`LARP_D3D12_DEBUG`) and the record of what the card was at when
/// it stopped (`LARP_D3D12_DRED`, [`crash`]). Both cost speed.
fn watched() {
    // SAFETY: plain calls, before there is a device.
    unsafe {
        if std::env::var_os("LARP_D3D12_DEBUG").is_some() {
            let mut layer: Option<ID3D12Debug> = None;
            match D3D12GetDebugInterface(&mut layer) {
                Ok(()) => layer.iter().for_each(|l| l.EnableDebugLayer()),
                Err(e) => tracing::warn!(error = %e, "PC renderer: there is no debug layer of Direct3D on this PC (LARP_D3D12_DEBUG)"),
            }
        }
        if crash::watched() {
            let mut record: Option<ID3D12DeviceRemovedExtendedDataSettings> = None;
            match D3D12GetDebugInterface(&mut record) {
                Ok(()) => record.iter().for_each(|r| {
                    if crash::crumbs() {
                        r.SetAutoBreadcrumbsEnablement(D3D12_DRED_ENABLEMENT_FORCED_ON);
                    }
                    r.SetPageFaultEnablement(D3D12_DRED_ENABLEMENT_FORCED_ON);
                }),
                Err(e) => tracing::warn!(error = %e, "PC renderer: there is no record of what the card does (LARP_D3D12_DRED)"),
            }
        }
    }
}

/// A message of the debug layer's without its numbers: one says the same of many objects.
fn kind(text: &str) -> String {
    let number = |word: &str| word.starts_with("0x") || word.bytes().all(|c| c.is_ascii_digit());
    text.split(|c: char| !c.is_ascii_alphanumeric()).filter(|word| !number(word)).collect::<Vec<_>>().join(" ")
}

/// What the debug layer says goes into the log: what it says of many objects for the first two of them, and so many different things at the most.
fn hear(device: &ID3D12Device) {
    const TIMES: usize = 2;
    const KINDS: usize = 500;
    unsafe extern "system" fn said(_: D3D12_MESSAGE_CATEGORY, severity: D3D12_MESSAGE_SEVERITY, id: D3D12_MESSAGE_ID, text: PCSTR, _: *mut c_void) {
        static HEARD: Mutex<BTreeMap<(i32, String), usize>> = Mutex::new(BTreeMap::new());
        if severity.0 > D3D12_MESSAGE_SEVERITY_WARNING.0 {
            return;
        }
        // SAFETY: the layer's text, there until this returns.
        let text = unsafe { text.to_string() }.unwrap_or_default();
        let mut heard = HEARD.lock().unwrap_or_else(PoisonError::into_inner);
        let kinds = heard.len();
        let times = heard.entry((id.0, kind(&text))).or_default();
        *times += 1;
        if *times <= TIMES && kinds < KINDS {
            drop(heard);
            // (It also has something to say while a thread goes, which can write no log any more.)
            let _ = std::panic::catch_unwind(|| tracing::warn!("PC renderer: Direct3D's debug layer ({}): {text}", id.0));
        }
    }
    if std::env::var_os("LARP_D3D12_DEBUG").is_some()
        && let Ok(messages) = device.cast::<ID3D12InfoQueue1>()
    {
        let mut kept = 0;
        // SAFETY: a function that is always there.
        let heard = unsafe { messages.RegisterMessageCallback(Some(said), D3D12_MESSAGE_CALLBACK_FLAG_NONE, std::ptr::null_mut(), &mut kept) };
        tracing::info!("PC renderer: Direct3D's debug layer watches{}", if heard.is_ok() { "; what it says stands here" } else { "" });
    }
}

/// `D3D12_ERROR_INVALID_REDIST`: the runtime that the program names is not where it says.
const NO_RUNTIME: i32 = 0x887E_0003_u32 as i32;

fn device_of(card: &IDXGIAdapter1) -> Result<ID3D12Device, String> {
    let mut device: Option<ID3D12Device> = None;
    // SAFETY: a plain creation.
    unsafe { D3D12CreateDevice(card, D3D_FEATURE_LEVEL_12_0, &mut device) }.map_err(|e| {
        let why = err("no Direct3D 12 device")(e.clone());
        // (The program names the runtime it wants: `system::program`.)
        if e.code().0 == NO_RUNTIME { format!("{why} (the folder D3D12 with Microsoft's D3D12Core.dll belongs beside the program)") } else { why }
    })?;
    device.ok_or_else(|| "no Direct3D 12 device".into())
}

/// Makes the device of the first card that can do all it takes. An error says what each card lacks. Call once.
pub(super) fn make() -> Result<(), String> {
    watched();
    cvv::probe::ask_windows();
    let mut refused = Vec::new();
    let which = Some(CHOSEN.load(Relaxed)).filter(|&n| n > 0);
    for (card, said) in in_turn(which)? {
        let name = name_of(&said);
        let id = luid(said.AdapterLuid);
        let nvidia = said.VendorId == driver_profile::NVIDIA;
        if nvidia || super::unlock::xemfg_wanted() {
            static ONCE: std::sync::Once = std::sync::Once::new();
            ONCE.call_once(super::unlock::before_the_device);
        }
        if nvidia {
            driver_profile::ask_for_room();
        }
        let device = match device_of(&card) {
            Ok(device) => device,
            Err(why) => {
                refused.push(format!("{name}: {why}"));
                continue;
            }
        };
        let (can, upload) = match check(&device, &said, cvv::requested()) {
            Ok(found) => found,
            Err(why) => {
                let reason = format!("{name} (LUID {id:016x}) {why}");
                tracing::warn!("PC renderer: {reason}");
                refused.push(reason);
                continue;
            }
        };
        super::guard::for_card(said.VendorId, said.DeviceId);
        super::driver::leaves_programs(&device, said.VendorId);
        tracing::info!("PC renderer: {name} (LUID {id:016x}) uses {}", upload.description());
        cvv::select(upload, &device);
        hear(&device);
        super::ledger::start(&device);
        // (What the game's heaps are made of is opened from here on, before the game has it.)
        crate::system::pieces::open_with(&device)?;
        // (Before anything else is made with the device.)
        let samplers = sampler_places::take(&device)?;
        // SAFETY: plain creations and queries.
        let (graphics, driver) = unsafe {
            let graphics: ID3D12CommandQueue = device
                .CreateCommandQueue(&D3D12_COMMAND_QUEUE_DESC { Type: D3D12_COMMAND_LIST_TYPE_DIRECT, ..Default::default() })
                .map_err(err("the queue for graphics"))?;
            (graphics, card.CheckInterfaceSupport(&IDXGIDevice::IID).unwrap_or(0) as u64)
        };
        super::theirs::for_card(said.VendorId, &name, driver);
        let version: Vec<_> = (0..4).rev().map(|i| (driver >> (16 * i) & 0xffff).to_string()).collect();
        tracing::info!("PC renderer: the card: {name}, LUID {id:016x}, {} MiB, driver {}; {can:x?}", said.DedicatedVideoMemory >> 20, version.join("."));
        let radeon = Radeon::of(said.VendorId, said.DeviceId);
        if let Some(kind) = radeon {
            tracing::info!("PC renderer: AMD {kind:?} ({:#06x}), using safe ray structure builds", said.DeviceId);
        }
        let _ = CARD.set(Card { device, graphics, memory: said.DedicatedVideoMemory as u64, vendor: said.VendorId, radeon, traces: can.traces(), _samplers: samplers });
        return Ok(());
    }
    Err(if refused.is_empty() { "this PC has no graphics card".into() } else { refused.join("; ") })
}

#[cfg(test)]
mod tests {
    use super::*;
    use cvv::probe::{order, tests::adapter};

    #[test]
    fn a_device_that_is_gone_is_told_of_with_its_exact_code() {
        for (code, says) in [(DXGI_ERROR_DEVICE_HUNG, "0x887a0006"), (DXGI_ERROR_DEVICE_RESET, "0x887a0007"), (DXGI_ERROR_DRIVER_INTERNAL_ERROR, "0x887a0020")] {
            let line = state(Some(code.into()), || panic!("a device that is gone is not asked for its memory"));
            assert!(line.starts_with("the card's device is gone: ") && line.ends_with(&format!("; dxgi_removal_reason={says}")), "{line}");
        }
        let there = state(None, || Some([5886 << 20, 6971 << 20]));
        assert!(there.contains("5886 of 6971 MiB") && !there.contains("dxgi_removal_reason"), "{there}");
        assert!(!state(None, || None).contains("dxgi_removal_reason"));
    }

    #[test]
    fn automatic_selection_prefers_discrete_cards_then_more_vram() {
        const GIB: usize = 1 << 30;
        let rtx = adapter("NVIDIA GeForce RTX 3080", 0x10de, 10 * GIB, 16 * GIB, 1);
        let b580 = adapter("Intel(R) Arc(TM) B580 Graphics", 0x8086, 12 * GIB, 32 * GIB, 2);
        let a380 = adapter("Intel Arc A380", 0x8086, 6 * GIB, 32 * GIB, 3);
        let rx = adapter("AMD Radeon RX 6600", 0x1002, 8 * GIB, 16 * GIB, 4);
        for gib in [2, 4] {
            let igpu = adapter("Intel(R) Arc(TM) Graphics", 0x8086, gib * GIB, 8 * GIB, 5);
            assert_eq!(order(&[igpu, rtx], None, None).unwrap(), [1, 0]);
            assert_eq!(order(&[igpu, b580], None, None).unwrap(), [1, 0]);
            assert_eq!(order(&[igpu, rx, rtx, b580, a380], None, None).unwrap(), [3, 2, 1, 4, 0]);
        }
        // A large UMA reservation can exceed a discrete card's own memory.
        for (vendor, name) in [
            (0x1002, "AMD Radeon(TM) Graphics"), (0x1002, "AMD Radeon 780M Graphics"),
            (0x8086, "Intel(R) Arc(TM) Graphics"), (0x8086, "Intel UHD Graphics"), (0x8086, "Intel Iris Xe Graphics"),
        ] {
            let apu = adapter(name, vendor, 8 * GIB, 8 * GIB, 6);
            assert_eq!(order(&[apu, a380], None, None).unwrap(), [1, 0], "{name}");
        }
        let unnamed = adapter("Intel Graphics", 0x8086, 4 * GIB, 16 * GIB, 7);
        let discrete = adapter("NVIDIA", 0x10de, 4 * GIB, 16 * GIB, 8);
        assert_eq!(order(&[unnamed, discrete], None, None).unwrap(), [1, 0]);
        assert_eq!(order(&[rtx, rtx, discrete], None, None).unwrap(), [0, 1, 2]);
    }

    #[test]
    fn explicit_adapter_numbers_and_pinned_luids_bypass_automatic_ranking() {
        let cards = [
            adapter("Radeon RX 6600", 0x1002, 8 << 30, 0, 1),
            adapter("Intel Arc Graphics", 0x8086, 4 << 30, 8 << 30, 2),
            adapter("RTX 3080", 0x10de, 10 << 30, 0, 3),
        ];
        let which = cvv::probe::options("adapter = #1", None, Some("#2")).adapter;
        assert_eq!(order(&cards, None, None).unwrap(), [2, 0, 1]);
        assert_eq!(order(&cards, which, None).unwrap(), [1, 0, 2]);
        assert_eq!(order(&cards, which, Some(1)).unwrap(), [0]);
        assert_eq!(order(&cards, None, Some(2)).unwrap(), [1]);
        assert!(order(&cards, which, Some(4)).is_err());
    }

    #[test]
    fn amds_cards_are_told_apart() {
        let of = |device| Radeon::of(0x1002, device);
        assert_eq!([0x73df, 0x73ff, 0x73ef].map(of), [Some(Radeon::Rdna2); 3]);
        assert_eq!([0x744c, 0x73f0].map(of), [Some(Radeon::Rdna3); 2]);
        assert_eq!([0x7550, 0x7590, 0x15bf].map(of), [Some(Radeon::Later); 3]);
        assert_eq!(Radeon::of(0x10de, 0x73df), None);
    }

    #[test]
    fn a_limit_above_what_windows_gives_changes_nothing() {
        // The launcher's 8000 MB on a card of 8 GB, of which Windows gave 7073 MiB. (Any limit another test sets meanwhile is above that as well.)
        let given = [5857 << 20, 7073 << 20];
        super::super::limit::set_most(Some(8000));
        let had = limited(given);
        super::super::limit::set_most(None);
        assert_eq!([had, limited(given)], [given; 2]);
    }

    #[test]
    fn frame_generation_and_hysteresis_only_raise_the_cache_margin() {
        let short = |free, fg, was, adaptive| trim_short(was, 7 << 30, (7u64 << 30) + (free << 20), fg, adaptive);
        assert!(!short(768u64, false, false, true));
        assert!(short(768, true, false, true));
        assert!(!short(1024, true, false, true));
        assert!(short(1024, true, true, true));
        assert!(!short(1280, true, true, true));
        assert!(!short(768, false, true, false));
        assert!(trim_short(false, u64::MAX, 1, false, true));
    }

    #[test]
    fn frame_polls_reuse_a_sample_for_fifty_ms_without_extending_its_lifetime() {
        let cache = LookCache::default();
        let start = Instant::now();
        let at = |ms| start + Duration::from_millis(ms);
        assert_eq!(cache.poll(at(0), true, || Some([1, 8])), Some([1, 8]));
        assert_eq!(cache.poll(at(49), true, || panic!("queried early")), Some([1, 8]));
        assert_eq!(cache.poll(at(50), true, || Some([2, 9])), Some([2, 9]));
        assert_eq!(cache.poll(at(101), true, || None), None);
        assert_eq!(cache.poll(at(102), true, || Some([3, 7])), Some([3, 7]));
    }

    #[test]
    fn a_refusal_invalidates_even_an_in_flight_frame_poll() {
        let cache = LookCache::default();
        let now = Instant::now();
        assert_eq!(cache.poll(now, true, || Some([1, 8])), Some([1, 8]));
        cache.invalidate();
        let second = cache.poll(now, true, || {
            cache.invalidate();
            Some([2, 8])
        });
        assert_eq!(second, Some([2, 8]));
        assert_eq!(cache.poll(now, true, || Some([3, 8])), Some([3, 8]));
        assert_eq!(cache.poll(now, true, || panic!("already refreshed")), Some([3, 8]));
    }

    #[test]
    fn frame_poll_rollback_queries_every_frame() {
        let cache = LookCache::default();
        let now = Instant::now();
        let enabled = super::super::dlss_inputs::unless_off(Some("0"));
        for used in 1..=3 {
            assert_eq!(cache.poll(now, enabled, || Some([used, 8])), Some([used, 8]));
        }
    }

    #[test]
    fn memory_that_is_refused_is_asked_for_once_more() {
        use windows::Win32::Foundation::{E_INVALIDARG, E_OUTOFMEMORY};
        let tries = |errors: &[windows::core::HRESULT]| {
            let (mut n, mut gave) = (0, 0);
            let made = again(|| { n += 1; errors.get(n - 1).map_or(Ok(n), |e| Err((*e).into())) }, || gave += 1);
            (made.ok(), n, gave)
        };
        assert_eq!(tries(&[]), (Some(1), 1, 0));
        assert_eq!(tries(&[E_INVALIDARG]), (None, 1, 0));
        assert_eq!(tries(&[E_OUTOFMEMORY]), (Some(2), 2, 1));
        assert!(short());
        assert_eq!(tries(&[E_OUTOFMEMORY, E_OUTOFMEMORY]), (None, 2, 1));
        *REFUSED.lock().unwrap() = None;
        look();
    }

    #[test]
    fn a_player_chooses_among_real_cards() {
        let of = |all: &[(&str, u64)]| listed(&all.iter().map(|&(name, gib)| (name.to_owned(), gib << 30)).collect::<Vec<_>>());
        assert_eq!(of(&[("large", 16), ("in the processor", 0), ("small", 8), ("large", 16)]), [0, 2]);
        assert_eq!(of(&[("in the processor", 0)]), [0]);
        assert!(of(&[]).is_empty());
    }

    #[test]
    fn what_is_said_of_many_objects_is_one_kind() {
        let said = |object, slot| kind(&format!("ID3D12Device::CreateView: Resource (0x{object:016X}:'window {object:#x}') in slot {slot} is no 2D texture"));
        assert_eq!(said(0x255_B8B8_5D10_u64, 7), said(0x9, 341_573));
        assert_ne!(said(9, 7), kind("ID3D12Device::CreateView: Resource (0x9:'window 0x9') in slot 7 is no 3D texture"));
    }

    #[test]
    fn a_device_redirected_to_another_luid_is_refused() {
        let Some(gpu) = crate::render::testgpu::Gpu::get() else { return };
        // SAFETY: a plain query on the test device.
        let mut id = unsafe { gpu.device.GetAdapterLuid() };
        id.HighPart ^= 1;
        let desc = DXGI_ADAPTER_DESC1 { AdapterLuid: id, ..Default::default() };
        let why = check(&gpu.device, &desc, false).err().expect("wrong adapter");
        assert!(why.contains(&format!("selected LUID {:016x}", luid(id))));
    }

    #[test]
    fn spill_guard_and_kept_short_reconcile_cleanly() {
        const MIB: u64 = 1 << 20;
        let room = 5226 * MIB;
        let phys = 5994 * MIB;
        let target = 33_333u32;
        let locked_ema = 33_400u32;
        let strained_ema = 39_000u32;

        // 1. KEPT_SHORT (1.5 s) protects warm spares when SpillGuard is active; legacy 0 ms release when disabled.
        assert!(!is_done_with_for(Duration::from_millis(500), true, true, true));
        assert!(is_done_with_for(Duration::from_millis(1500), true, false, true));
        assert!(is_done_with_for(Duration::from_millis(1500), false, true, true));
        assert!(!is_done_with_for(Duration::from_millis(1500), false, false, true));
        assert!(is_done_with_for(Duration::from_millis(0), true, false, false));
        assert!(is_done_with_for(Duration::from_millis(0), false, true, false));

        let mut g = SpillGuard::new();
        let cache = LookCache::default();
        let now = Instant::now();
        let (m0, f0) = cache.poll_fresh(now, true, || Some([6050 * MIB, room]));
        assert_eq!((m0, f0), (Some([6050 * MIB, room]), true));
        let (m1, f1) = cache.poll_fresh(now + Duration::from_millis(16), true, || Some([9999 * MIB, room]));
        assert_eq!((m1, f1), (Some([6050 * MIB, room]), false));
        cache.invalidate();
        let (m2, f2) = cache.poll_fresh(now + Duration::from_millis(16), true, || Some([6100 * MIB, room]));
        assert_eq!((m2, f2), (Some([6100 * MIB, room]), true));

        // 2. Steady-state 5,226–5,994 MiB (over DXGI room, within physical VRAM): NEVER fires even if strained.
        for _ in 0..40 {
            assert_eq!(g.observe(true, 5900 * MIB, room, phys, strained_ema, target), None);
        }
        assert_eq!(g.trims, 0);

        // 3. Strained just above physical VRAM (6020 MiB) immediately sets multi_pool=true with 1 warm spare.
        for _ in 0..(SpillGuard::STREAK_STRAINED - 1) {
            assert_eq!(g.observe(true, 6020 * MIB, room, phys, strained_ema, target), None);
        }
        let p1 = g.observe(true, 6020 * MIB, room, phys, strained_ema, target).expect("trim 1");
        assert_eq!((p1.trim_number, p1.keep_spare_per_kind, p1.multi_pool, p1.keep_spare_space), (1, 1, true, 2));
        g.record_result(6020 * MIB, strained_ema, 0);
        assert_eq!(g.cooldown_polls, SpillGuard::COOLDOWN_BASE * 2);
        assert_eq!(g.backoff_bytes, SpillGuard::BACKOFF_STEP);

        // 4. Severe physical overcommit (>= phys + 256 MiB) while strained -> keep_spare=0, space_spare=1.
        for _ in 0..g.cooldown_polls {
            assert_eq!(g.observe(true, 6100 * MIB, room, phys, strained_ema, target), None);
        }
        for _ in 0..(SpillGuard::STREAK_STRAINED - 1) {
            assert_eq!(g.observe(true, 6300 * MIB, room, phys, strained_ema, target), None);
        }
        let p2 = g.observe(true, 6300 * MIB, room, phys, strained_ema, target).expect("trim 2");
        assert_eq!((p2.trim_number, p2.keep_spare_per_kind, p2.multi_pool, p2.keep_spare_space), (2, 0, true, 1));
        g.record_result(6300 * MIB, strained_ema, 16 * MIB);
        for _ in 0..g.cooldown_polls {
            assert_eq!(g.observe(true, 6280 * MIB, room, phys, 35_000, target), None);
        }
        assert_eq!((g.cooldown_polls, g.backoff_bytes), (SpillGuard::COOLDOWN_BASE, 0));

        // 5. Healthy locked 30 FPS above physical VRAM requires longer streak (16) and stays single-pool.
        for _ in 0..(SpillGuard::STREAK_HEALTHY - 1) {
            assert_eq!(g.observe(true, 6300 * MIB, room, phys, locked_ema, target), None);
        }
        let p3 = g.observe(true, 6300 * MIB, room, phys, locked_ema, target).expect("trim 3");
        assert_eq!((p3.trim_number, p3.keep_spare_per_kind, p3.multi_pool), (3, 1, false));

        // 6. Sustained calm <= physical VRAM relaxes backoff; dropping below DXGI room resets immediately.
        g.record_result(6300 * MIB, locked_ema, 0);
        for _ in 0..SpillGuard::CALM_RELAX_POLLS {
            assert_eq!(g.observe(true, 5700 * MIB, room, phys, locked_ema, target), None);
        }
        assert_eq!((g.backoff_bytes, g.cooldown_polls), (0, SpillGuard::COOLDOWN_BASE));
        g.backoff_bytes = SpillGuard::BACKOFF_MAX;
        g.cooldown_polls = SpillGuard::COOLDOWN_MAX;
        assert_eq!(g.observe(true, 5000 * MIB, room, phys, locked_ema, target), None);
        assert_eq!((g.backoff_bytes, g.cooldown_polls), (0, SpillGuard::COOLDOWN_BASE));

        assert!(!super::super::frames::is_strained_for(33_400, 33_333));
        assert!(super::super::frames::is_strained_for(36_000, 33_333));
    }

    #[test]
    fn wddm_vram_reservation_target_hysteresis_and_gate() {
        const MIB: u64 = 1 << 20;
        const GIB: u64 = 1 << 30;
        // Enabled on < 10 GiB cards (6 GB RTX 3060 = 5994 MiB), disabled on >= 10 GiB or when off.
        assert!(vram_reserve_enabled(true, 5994 * MIB));
        assert!(vram_reserve_enabled(true, 8 * GIB));
        assert!(!vram_reserve_enabled(true, 10 * GIB));
        assert!(!vram_reserve_enabled(true, 12 * GIB));
        assert!(!vram_reserve_enabled(true, 0));
        assert!(!vram_reserve_enabled(false, 5994 * MIB));

        // Clamps to min(system_budget, available_for_reservation - 16 MiB).
        assert_eq!(vram_reserve_target(5226 * MIB, 5400 * MIB), 5226 * MIB);
        assert_eq!(vram_reserve_target(5226 * MIB, 4800 * MIB), 4800 * MIB - VRAM_RESERVE_SAFETY_MARGIN);
        assert_eq!(vram_reserve_target(5226 * MIB, 12 * MIB), 12 * MIB);

        // First call updates; < 32 MiB jitter does not; >= 32 MiB or WDDM drop does.
        assert!(!vram_reserve_should_update(None, 0, 0, 0));
        assert!(vram_reserve_should_update(None, 0, 5400 * MIB, 5226 * MIB));
        assert!(!vram_reserve_should_update(Some(5226 * MIB), 5226 * MIB, 5400 * MIB, 5210 * MIB));
        assert!(vram_reserve_should_update(Some(5226 * MIB), 5226 * MIB, 5400 * MIB, 5258 * MIB));
        assert!(vram_reserve_should_update(Some(5226 * MIB), 5194 * MIB, 5400 * MIB, 5226 * MIB));
        assert!(vram_reserve_should_update(Some(5226 * MIB), 5226 * MIB, 5200 * MIB, 5184 * MIB));
    }

    #[test]
    fn the_card_the_tests_draw_with_is_enough() {
        use cvv::probe::Can;
        if crate::render::testgpu::Gpu::get().is_none() {
            return;
        }
        let all = cards().unwrap();
        let enough = all.iter().any(|(card, _)| device_of(card).is_ok_and(|device| Can::of(&device, cvv::has(&device)).lacks().is_empty()));
        assert!(enough, "{:?}", all.iter().map(|(card, _)| device_of(card).map(|d| Can::of(&d, cvv::has(&d)))).collect::<Vec<_>>());
    }
}
