// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from AMER (crates/larp-gpu/src/corepolicy.rs, Copyright (C) 2026 Moriz Brasco, GPL-3.0-or-later).
//! D3D background driver thread EcoQoS isolation (`FAYE_CORE_POLICY`, default `1`).
//!
//! 1. **Background driver isolation**: discovers `"D3D Background Thread*"` threads owned by this
//!    process with exponential backoff (1 s -> 30 s) and applies Win11 EcoQoS +
//!    `THREAD_PRIORITY_BELOW_NORMAL` — without hard affinity pinning on non-hybrid 8C/16T CPUs
//!    (i7-11800H Tiger Lake-H).
//! 2. **Hot frame-thread protection**: `hint_frame_thread()` explicitly clears EcoQoS throttling
//!    on hot frame/pacer threads without overriding `engine/placement.rs`.

use std::collections::HashSet;
use std::ffi::c_void;
use std::sync::{Once, OnceLock};
use std::time::Duration;

use windows_sys::Win32::Foundation::{CloseHandle, HANDLE, INVALID_HANDLE_VALUE};
use windows_sys::Win32::System::LibraryLoader::{GetModuleHandleW, GetProcAddress};
use windows_sys::Win32::System::Threading::{
    GetCurrentProcess, GetCurrentThread, GetThreadId, SetThreadInformation, SetThreadPriority,
    THREAD_POWER_THROTTLING_CURRENT_VERSION, THREAD_POWER_THROTTLING_EXECUTION_SPEED,
    THREAD_POWER_THROTTLING_STATE, THREAD_PRIORITY_BELOW_NORMAL, THREAD_QUERY_LIMITED_INFORMATION,
    THREAD_SET_INFORMATION, THREAD_SET_LIMITED_INFORMATION, ThreadPowerThrottling,
};

const INITIAL_BACKOFF_SECS: u64 = 1;
const MAX_BACKOFF_SECS: u64 = 30;

type NtGetNextThreadFn = unsafe extern "system" fn(
    HANDLE,
    HANDLE,
    u32,
    u32,
    u32,
    *mut HANDLE,
) -> i32;

#[link(name = "kernel32")]
unsafe extern "system" {
    fn LocalFree(hmem: *mut c_void) -> *mut c_void;
}

fn nt_get_next_thread_fn() -> Option<NtGetNextThreadFn> {
    static FN: OnceLock<Option<NtGetNextThreadFn>> = OnceLock::new();
    *FN.get_or_init(|| {
        // SAFETY: ntdll.dll is always loaded in every Win32 process; NtGetNextThread exists since Vista.
        unsafe {
            let ntdll = GetModuleHandleW(windows_sys::w!("ntdll.dll"));
            if ntdll.is_null() {
                return None;
            }
            let p = GetProcAddress(ntdll, b"NtGetNextThread\0".as_ptr());
            p.map(|f| std::mem::transmute::<unsafe extern "system" fn() -> isize, NtGetNextThreadFn>(f))
        }
    })
}

struct OwnedHandle(HANDLE);

impl OwnedHandle {
    fn new(raw: HANDLE) -> Option<Self> {
        if raw.is_null() || raw == INVALID_HANDLE_VALUE { None } else { Some(Self(raw)) }
    }
    fn raw(&self) -> HANDLE {
        self.0
    }
}

impl Drop for OwnedHandle {
    fn drop(&mut self) {
        // SAFETY: valid handle owned exclusively by this guard.
        unsafe { CloseHandle(self.0) };
    }
}

fn parse_enabled(val: Option<&str>) -> bool {
    !val.is_some_and(|v| matches!(v.trim().to_ascii_lowercase().as_str(), "0" | "off" | "false" | "no"))
}

pub(crate) fn enabled() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| parse_enabled(std::env::var("FAYE_CORE_POLICY").ok().as_deref()))
}

fn is_d3d_background_thread(name: &str) -> bool {
    name.starts_with("D3D Background Thread")
}

fn next_backoff_secs(current: u64, found_new: bool) -> u64 {
    if found_new {
        INITIAL_BACKOFF_SECS
    } else {
        current.saturating_mul(2).min(MAX_BACKOFF_SECS)
    }
}

fn thread_description(handle: HANDLE) -> Option<String> {
    type GetDescFn = unsafe extern "system" fn(HANDLE, *mut *mut u16) -> i32;
    static FN: OnceLock<Option<GetDescFn>> = OnceLock::new();
    let get_desc = (*FN.get_or_init(|| {
        // SAFETY: standard kernel32 lookup for Windows 10 1607+ GetThreadDescription.
        unsafe {
            let k32 = GetModuleHandleW(windows_sys::w!("kernel32.dll"));
            if k32.is_null() {
                return None;
            }
            let p = GetProcAddress(k32, b"GetThreadDescription\0".as_ptr());
            p.map(|f| std::mem::transmute::<unsafe extern "system" fn() -> isize, GetDescFn>(f))
        }
    }))?;
    let mut wide: *mut u16 = std::ptr::null_mut();
    // SAFETY: valid thread handle and out-pointer; freed with LocalFree on success.
    let hr = unsafe { get_desc(handle, &mut wide) };
    if hr < 0 || wide.is_null() {
        return None;
    }
    // SAFETY: null-terminated UTF-16 string allocated by Windows LocalAlloc.
    let name = unsafe {
        let mut len = 0usize;
        while *wide.add(len) != 0 && len < 256 {
            len += 1;
        }
        let s = String::from_utf16_lossy(std::slice::from_raw_parts(wide, len));
        LocalFree(wide.cast());
        s
    };
    Some(name)
}

fn set_eco_qos(handle: HANDLE, eco: bool) {
    let state = THREAD_POWER_THROTTLING_STATE {
        Version: THREAD_POWER_THROTTLING_CURRENT_VERSION,
        ControlMask: THREAD_POWER_THROTTLING_EXECUTION_SPEED,
        StateMask: if eco { THREAD_POWER_THROTTLING_EXECUTION_SPEED } else { 0 },
    };
    // SAFETY: valid thread handle and exact-sized THREAD_POWER_THROTTLING_STATE.
    unsafe {
        let _ = SetThreadInformation(
            handle,
            ThreadPowerThrottling,
            (&raw const state).cast::<c_void>(),
            size_of::<THREAD_POWER_THROTTLING_STATE>() as u32,
        );
    }
}

/// Clears EcoQoS throttling on the calling hot frame/pacer thread (no affinity change).
pub(crate) fn hint_frame_thread() {
    if !enabled() {
        return;
    }
    // SAFETY: current thread pseudo-handle.
    unsafe {
        set_eco_qos(GetCurrentThread(), false);
    }
}

fn sweep_once(isolated: &mut HashSet<u32>) -> usize {
    let Some(nt_get_next_thread) = nt_get_next_thread_fn() else {
        return 0;
    };
    let rights = THREAD_QUERY_LIMITED_INFORMATION | THREAD_SET_INFORMATION | THREAD_SET_LIMITED_INFORMATION;
    // SAFETY: current process pseudo-handle.
    let proc = unsafe { GetCurrentProcess() };
    let mut cur: Option<OwnedHandle> = None;
    let mut newly_isolated = 0usize;
    loop {
        let mut next: HANDLE = std::ptr::null_mut();
        let prev = cur.as_ref().map_or(std::ptr::null_mut(), OwnedHandle::raw);
        // SAFETY: process-local thread enumeration via ntdll!NtGetNextThread (no system-wide snapshot lock).
        let status = unsafe { nt_get_next_thread(proc, prev, rights, 0, 0, &mut next) };
        if status < 0 {
            break;
        }
        let Some(th) = OwnedHandle::new(next) else {
            break;
        };
        // SAFETY: valid thread handle returned by NtGetNextThread with THREAD_QUERY_LIMITED_INFORMATION.
        let tid = unsafe { GetThreadId(th.raw()) };
        if tid != 0
            && !isolated.contains(&tid)
            && let Some(name) = thread_description(th.raw())
            && is_d3d_background_thread(&name)
        {
            set_eco_qos(th.raw(), true);
            // SAFETY: valid handle with THREAD_SET_INFORMATION.
            let _ = unsafe { SetThreadPriority(th.raw(), THREAD_PRIORITY_BELOW_NORMAL) };
            isolated.insert(tid);
            newly_isolated += 1;
            tracing::debug!(tid, name, "corepolicy: isolated D3D background thread (EcoQoS + BELOW_NORMAL)");
        }
        cur = Some(th);
    }
    newly_isolated
}

/// Starts the lightweight background sweeper once (no-op if `FAYE_CORE_POLICY=0`).
pub(crate) fn start() {
    static STARTED: Once = Once::new();
    if !enabled() {
        tracing::info!("corepolicy: off (FAYE_CORE_POLICY=0)");
        return;
    }
    STARTED.call_once(|| {
        tracing::info!("corepolicy: D3D background thread EcoQoS isolation active (FAYE_CORE_POLICY=1, NtGetNextThread, no hard affinity pinning)");
        let _ = std::thread::Builder::new().name("faye-corepolicy".into()).spawn(|| {
            let mut isolated = HashSet::new();
            let mut backoff = INITIAL_BACKOFF_SECS;
            loop {
                std::thread::sleep(Duration::from_secs(backoff));
                let found = sweep_once(&mut isolated);
                backoff = next_backoff_secs(backoff, found > 0);
            }
        });
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn thread_matching_backoff_and_kill_switch() {
        assert!(is_d3d_background_thread("D3D Background Thread 0"));
        assert!(is_d3d_background_thread("D3D Background Thread"));
        assert!(!is_d3d_background_thread("RenderThread"));
        assert!(!is_d3d_background_thread("pc-memory"));

        assert_eq!(next_backoff_secs(1, false), 2);
        assert_eq!(next_backoff_secs(16, false), MAX_BACKOFF_SECS);
        assert_eq!(next_backoff_secs(30, true), INITIAL_BACKOFF_SECS);

        assert!(parse_enabled(None));
        assert!(parse_enabled(Some("1")));
        assert!(!parse_enabled(Some("0")));
        assert!(!parse_enabled(Some("off")));
    }

    #[test]
    fn sweep_once_uses_process_local_nt_get_next_thread() {
        assert!(nt_get_next_thread_fn().is_some(), "ntdll!NtGetNextThread must resolve on Windows");
        let mut isolated = HashSet::new();
        let _ = sweep_once(&mut isolated);
    }
}
