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
    GetCurrentProcessId, GetCurrentThread, OpenThread, SetThreadInformation, SetThreadPriority,
    THREAD_POWER_THROTTLING_CURRENT_VERSION, THREAD_POWER_THROTTLING_EXECUTION_SPEED,
    THREAD_POWER_THROTTLING_STATE, THREAD_PRIORITY_BELOW_NORMAL, THREAD_QUERY_LIMITED_INFORMATION,
    THREAD_SET_INFORMATION, THREAD_SET_LIMITED_INFORMATION, ThreadPowerThrottling,
};

const TH32CS_SNAPTHREAD: u32 = 0x0000_0004;
const INITIAL_BACKOFF_SECS: u64 = 1;
const MAX_BACKOFF_SECS: u64 = 30;

#[repr(C)]
#[allow(non_snake_case)]
struct THREADENTRY32 {
    dwSize: u32,
    cntUsage: u32,
    th32ThreadID: u32,
    th32OwnerProcessID: u32,
    tpBasePri: i32,
    tpDeltaPri: i32,
    dwFlags: u32,
}

#[link(name = "kernel32")]
unsafe extern "system" {
    fn CreateToolhelp32Snapshot(flags: u32, process_id: u32) -> HANDLE;
    fn Thread32First(snapshot: HANDLE, entry: *mut THREADENTRY32) -> i32;
    fn Thread32Next(snapshot: HANDLE, entry: *mut THREADENTRY32) -> i32;
    fn LocalFree(hmem: *mut c_void) -> *mut c_void;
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

fn sweep_once(pid: u32, isolated: &mut HashSet<u32>) -> usize {
    // SAFETY: process-wide thread snapshot handle wrapped in RAII guard.
    let Some(snap) = OwnedHandle::new(unsafe { CreateToolhelp32Snapshot(TH32CS_SNAPTHREAD, 0) }) else {
        return 0;
    };
    let mut entry = THREADENTRY32 {
        dwSize: size_of::<THREADENTRY32>() as u32,
        cntUsage: 0,
        th32ThreadID: 0,
        th32OwnerProcessID: 0,
        tpBasePri: 0,
        tpDeltaPri: 0,
        dwFlags: 0,
    };
    let mut newly_isolated = 0usize;
    // SAFETY: initialized dwSize and valid snapshot handle.
    if unsafe { Thread32First(snap.raw(), &mut entry) } != 0 {
        loop {
            if entry.th32OwnerProcessID == pid && !isolated.contains(&entry.th32ThreadID) {
                let rights = THREAD_QUERY_LIMITED_INFORMATION | THREAD_SET_INFORMATION | THREAD_SET_LIMITED_INFORMATION;
                // SAFETY: thread belongs to our own process.
                if let Some(th) = OwnedHandle::new(unsafe { OpenThread(rights, 0, entry.th32ThreadID) })
                    && let Some(name) = thread_description(th.raw())
                    && is_d3d_background_thread(&name)
                {
                    set_eco_qos(th.raw(), true);
                    // SAFETY: valid handle with THREAD_SET_INFORMATION.
                    let _ = unsafe { SetThreadPriority(th.raw(), THREAD_PRIORITY_BELOW_NORMAL) };
                    isolated.insert(entry.th32ThreadID);
                    newly_isolated += 1;
                    tracing::debug!(tid = entry.th32ThreadID, name, "corepolicy: isolated D3D background thread (EcoQoS + BELOW_NORMAL)");
                }
            }
            // SAFETY: advancing valid snapshot.
            if unsafe { Thread32Next(snap.raw(), &mut entry) } == 0 {
                break;
            }
        }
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
        tracing::info!("corepolicy: D3D background thread EcoQoS isolation active (FAYE_CORE_POLICY=1, no hard affinity pinning)");
        let _ = std::thread::Builder::new().name("faye-corepolicy".into()).spawn(|| {
            // SAFETY: pure process ID query.
            let pid = unsafe { GetCurrentProcessId() };
            let mut isolated = HashSet::new();
            let mut backoff = INITIAL_BACKOFF_SECS;
            loop {
                std::thread::sleep(Duration::from_secs(backoff));
                let found = sweep_once(pid, &mut isolated);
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
}
