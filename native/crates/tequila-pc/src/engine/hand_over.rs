// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from LarpSandwich Native 0.2.0 by MochaMishu (hustler-pc/src/engine/hand_over.rs)
// via J-BOX (engine/sandwich/hand_over.rs, GPL-3.0-or-later).
//! Flushes finished command lists (`>= 8`) to the GPU feed thread when the next recording job
//! is not yet finished, eliminating 1.4–2.9 ms/frame GPU idle bubbles with zero visual change.
//! Kill-switch: `FAYE_HAND_OVER=0`.

use std::sync::atomic::{AtomicU64, AtomicUsize, Ordering::Relaxed};

/// The engine's loop: give the job its turn (+0x55ACF10), wait for the job's event (+0x1784D0),
/// say what is to be done when its lists are gone, put them into the row (+0x51706A0), and so on.
const LOOP: usize = 0x43C_3D41;
const LOOP_IS: [u8; 54] = [
    0x4C, 0x8D, 0x35, 0x40, 0x81, 0x87, 0x05, 0x4C, 0x89, 0xF1, 0x49, 0x8D, 0x6E, 0xD8, 0xE8, 0xBC, 0x91, 0x1E, 0x01, 0x49, 0x8B, 0x4E, 0xF0, 0xE8, 0x73, 0x47, 0xDB, 0xFB, 0x49, 0x8B, 0x4E, 0xE8, 0x4C, 0x89,
    0x79, 0x18, 0x48, 0x89, 0x69, 0x20, 0xE8, 0x32, 0xC9, 0xDA, 0x00, 0x49, 0x83, 0xC6, 0x30, 0x49, 0xFF, 0xCC, 0x75, 0xD1,
];
/// Its call that gives the turn, with the address of the word in the job's record.
const TURNS: usize = 0x43C_3D4F;
const TURNS_IS: [u8; 5] = [0xE8, 0xBC, 0x91, 0x1E, 0x01];
/// `lock xadd [rcx], 2000000h; cmp; jae` who sleeps is woken.
const TURN: (usize, [u8; 16]) = (0x55A_CF10, [0xB8, 0x00, 0x00, 0x00, 0x02, 0xF0, 0x0F, 0xC1, 0x01, 0x3D, 0x00, 0x00, 0x00, 0x10, 0x0F, 0x83]);
/// Where that word is in the record, and the byte that says that the job is over.
const WORD_AT: usize = 0x28;
const OVER_AT: usize = 0x20;
const CLEARED: (usize, [u8; 4]) = (0x55C_C04D, [0xC6, 0x41, 0x20, 0x00]);
const DONE: (usize, [u8; 4]) = (0x4DE_B5B6, [0xC6, 0x46, 0x20, 0x01]);
/// The wait: `mov edx, -1; jmp WaitForSingleObject`.
const WAIT: (usize, [u8; 8]) = (0x17_84D0, [0xBA, 0xFF, 0xFF, 0xFF, 0xFF, 0x48, 0xFF, 0x25]);
/// How such events are made: `CreateEvent` with nothing but zeroes.
const EVENT: (usize, [u8; 13]) = (0x19E_CD00, [0x31, 0xC9, 0x31, 0xD2, 0x45, 0x31, 0xC0, 0x45, 0x31, 0xC9, 0x48, 0xFF, 0x25]);
/// `(row, out: the number of its signal)`: submits all queued lists in the row.
const GOES: usize = 0x50B_B280;
const GOES_IS: [u8; 28] = [
    0x41, 0x57, 0x41, 0x56, 0x56, 0x57, 0x55, 0x53, 0x48, 0x83, 0xEC, 0x58, 0x8B, 0xA9, 0x3C, 0x50, 0x00, 0x00, 0x8B, 0x81, 0x38, 0x50, 0x00, 0x00, 0x48, 0x89, 0xCE, 0x45,
];
/// Call site inside the list-append function that flushes the row.
const PUTS: (usize, [u8; 21]) = (0x2A_4576, [0x84, 0xC0, 0x74, 0x11, 0x48, 0x8D, 0x0D, 0x17, 0xC9, 0x33, 0x07, 0x48, 0x8D, 0x54, 0x24, 0x30, 0xE8, 0xF5, 0x6C, 0xE1, 0x04]);
/// Graphics queue row ring buffer offsets.
const ROW: usize = 0x75E_0E98;
const FIRST: usize = 0x5038;
const NEXT: usize = 0x503C;
const PLACES: u32 = 0x100;

static BASE: AtomicUsize = AtomicUsize::new(0);
/// Number of early command-list flushes performed since last log line.
static WENT: AtomicU64 = AtomicU64::new(0);

/// Minimum queued command lists worth flushing ahead of an unfinished job.
const WORTH: u32 = 8;

fn waiting(first: u32, next: u32) -> u32 {
    next.wrapping_sub(first) % PLACES
}

fn goes(over: bool, waiting: u32, beside: bool) -> bool {
    !over && waiting >= WORTH && !beside
}

/// Replaces the call that gives a job its turn: flushes finished lists in the row before giving
/// the turn when the next job is not yet done.
extern "system" fn gives_turn(word: usize) {
    let (base, record) = (BASE.load(Relaxed), word - WORD_AT);
    let row = base + ROW;
    // SAFETY: the engine's record of the job and its graphics row, exclusively owned by the render
    // thread between the end of the previous job and giving the next job its turn.
    let (over, n) = unsafe {
        (
            ((record + OVER_AT) as *const u8).read_volatile() != 0,
            waiting(((row + FIRST) as *const u32).read_volatile(), ((row + NEXT) as *const u32).read_volatile()),
        )
    };
    if goes(over, n, crate::render::ends_beside()) {
        let mut signal = 0u64;
        // SAFETY: engine's own row-flush routine called on the render thread in the exact state
        // where it flushes full rows itself.
        unsafe { std::mem::transmute::<usize, extern "system" fn(usize, *mut u64)>(base + GOES)(row, &mut signal) };
        WENT.fetch_add(1, Relaxed);
    }
    // SAFETY: original turn-handover function with its original argument.
    unsafe { std::mem::transmute::<usize, extern "system" fn(usize)>(base + TURN.0)(word) };
}

/// Periodic telemetry line (non-empty only when flushes occurred).
#[allow(dead_code)]
pub(crate) fn line() -> Option<String> {
    let went = WENT.swap(0, Relaxed);
    (went > 0).then(|| format!("hand_over: flushed finished command lists {went} times before next job completed"))
}

/// # Safety
/// The program of the verified `1.0.2.1` build is mapped at `base`, nothing of it runs yet,
/// and recording threads (`threads::activate`) and `split` have been initialized.
pub(super) unsafe fn install(blake3: &str, base: usize) {
    if !super::enabled("FAYE_HAND_OVER") {
        tracing::info!("hand_over: off (FAYE_HAND_OVER=0)");
        return;
    }
    if blake3 != crate::title::BUILD {
        tracing::warn!("hand_over: unknown build; left as it is");
        return;
    }
    if !super::threads::expanded() || super::split::active() {
        tracing::info!("hand_over: skipped (title keeps its own queues or lighting is split)");
        return;
    }
    let all: [(usize, &[u8]); 8] = [
        (LOOP, &LOOP_IS),
        (TURN.0, &TURN.1),
        (CLEARED.0, &CLEARED.1),
        (DONE.0, &DONE.1),
        (WAIT.0, &WAIT.1),
        (EVENT.0, &EVENT.1),
        (GOES, &GOES_IS),
        (PUTS.0, &PUTS.1),
    ];
    // SAFETY: all offsets lie within the mapped verified retail image.
    if let Some((at, _)) = all.iter().find(|(at, is)| unsafe { std::slice::from_raw_parts((base + at) as *const u8, is.len()) } != *is) {
        tracing::warn!("hand_over: unexpected bytes at +{at:#x}; left as it is");
        return;
    }
    BASE.store(base, Relaxed);
    // SAFETY: verified call site matching `TURNS_IS`.
    match unsafe { larp_loader::call_site(base + TURNS, &TURNS_IS, gives_turn as *const () as usize) } {
        Ok(()) => tracing::info!("hand_over: early command-list flush active (WORTH={WORTH}, FAYE_HAND_OVER=1)"),
        Err(error) => tracing::warn!("hand_over: +{TURNS:#x}: {error}; left as it is"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_row_goes_round() {
        assert_eq!([waiting(3, 3), waiting(3, 10), waiting(250, 4), waiting(0, 255)], [0, 7, 10, 255]);
    }

    #[test]
    fn only_a_job_that_is_not_done_lets_the_row_go() {
        assert!(goes(false, 8, false) && goes(false, 31, false));
        assert!(!goes(true, 31, false) && !goes(false, 7, false) && !goes(false, 31, true));
    }

    #[test]
    fn the_call_stands_in_the_loop() {
        assert_eq!(LOOP_IS[TURNS - LOOP..][..5], TURNS_IS);
        let to = i32::from_le_bytes(TURNS_IS[1..].try_into().unwrap()) as isize;
        assert_eq!((TURNS + 5).wrapping_add_signed(to), TURN.0);
    }
}
