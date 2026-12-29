// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from Prosecco-Gated (native/crates/tequila-pc/src/render/raw/reblur.rs, V716_REBLUR / NRD v4.18.0).
//! Optional REBLUR specular denoiser stage (`Prosecco-Reblur.dll`, NRD v4.18.0).
//! Only the matched opaque reflection resolve is filtered; original lighting remains intact if the
//! adapter DLL, camera, or a resource slot is missing.
//!
//! Kill-switches:
//! - `FAYE_REBLUR=1` (or `PROSECCO_REBLUR=1`): enables REBLUR (default OFF -> zero overhead).
//! - `LARP_REBLUR_HITDIST=0`: disables real per-pixel traced/signed hit-distance feeding.
//! - `LARP_REBLUR_TOKSVIG=0`: disables depth-gated Toksvig normal-variance roughness.
//! - `LARP_REBLUR_INLINE=0`: falls back from inline Direct list recording to `aside_at`.

use super::*;
use crate::render::{beer_perf, clock};
use std::ffi::c_void;
use std::sync::{OnceLock, Weak};
use windows::core::Interface;
use windows_sys::Win32::System::LibraryLoader::{GetProcAddress, LOAD_LIBRARY_SEARCH_SYSTEM32, LoadLibraryExW};

type Ptr = *mut c_void;
type Create = unsafe extern "C" fn(Ptr, u32, u32) -> Ptr;
type Free = unsafe extern "C" fn(Ptr);
type Run = unsafe extern "C" fn(
    Ptr,
    Ptr,
    Ptr,
    Ptr,
    Ptr,
    Ptr,
    Ptr,
    *const f32,
    *const f32,
    f32,
    f32,
    u32,
) -> i32;

struct Api {
    create: Create,
    free: Free,
    run: Run,
}

const PIN: &str = "8a9fe4eae4cec062c4c78e6753f6f9977c1c039c3268b0cb2f380bceafb3bb49";

#[link(name = "crypt32")]
unsafe extern "system" {
    fn CryptHashCertificate2(
        algorithm: *const u16,
        flags: u32,
        reserved: Ptr,
        data: *const u8,
        len: u32,
        out: *mut u8,
        bytes: *mut u32,
    ) -> i32;
}

fn verified(bytes: &[u8]) -> bool {
    if bytes.is_empty() || bytes.len() >= 64 * 1024 * 1024 {
        return false;
    }
    let mut hash = [0u8; 32];
    let mut size = 32;
    // SAFETY: fixed hash provider, bounded input and writable digest.
    let ok = unsafe {
        CryptHashCertificate2(
            windows::core::w!("SHA256").as_ptr(),
            0,
            std::ptr::null_mut(),
            bytes.as_ptr(),
            bytes.len() as u32,
            hash.as_mut_ptr(),
            &mut size,
        )
    };
    ok != 0 && size == 32 && hash.iter().map(|b| format!("{b:02x}")).collect::<String>() == PIN
}

fn resolve_adapter_path() -> Result<(std::path::PathBuf, std::path::PathBuf), String> {
    let exe = std::env::current_exe().map_err(|e| e.to_string())?;
    let dir = exe.parent().ok_or("no executable folder")?.to_path_buf();
    let direct = dir.join("Prosecco-Reblur.dll");
    if direct.exists() {
        return Ok((dir, direct));
    }
    let native_dir = dir.join("native");
    let nested = native_dir.join("Prosecco-Reblur.dll");
    if nested.exists() {
        return Ok((native_dir, nested));
    }
    Ok((dir, direct))
}

fn load() -> Result<Api, String> {
    use std::io::Read;
    use std::os::windows::ffi::OsStrExt;
    use std::os::windows::fs::{MetadataExt, OpenOptionsExt};

    let (dir, dll) = resolve_adapter_path()?;
    let plain = |p: &std::path::Path| {
        std::fs::symlink_metadata(p).is_ok_and(|m| m.file_attributes() & 0x400 == 0)
    };
    if !plain(&dir) || !plain(&dll) {
        return Err("adapter missing or redirected".into());
    }
    // Keep file open without write/delete sharing across verification and load.
    let mut file = std::fs::OpenOptions::new()
        .read(true)
        .share_mode(1)
        .open(&dll)
        .map_err(|e| e.to_string())?;
    let mut bytes = Vec::new();
    (&mut file)
        .take(64 * 1024 * 1024)
        .read_to_end(&mut bytes)
        .map_err(|e| e.to_string())?;
    if !verified(&bytes) {
        return Err("adapter checksum mismatch".into());
    }
    let path: Vec<_> = dll.as_os_str().encode_wide().chain(Some(0)).collect();
    // SAFETY: absolute pinned x64 image, ABI versioned exports, held for process lifetime.
    unsafe {
        let h = LoadLibraryExW(
            path.as_ptr(),
            std::ptr::null_mut(),
            LOAD_LIBRARY_SEARCH_SYSTEM32,
        );
        if h.is_null() {
            return Err(std::io::Error::last_os_error().to_string());
        }
        macro_rules! export {
            ($name:literal,$ty:ty) => {
                std::mem::transmute::<unsafe extern "system" fn() -> isize, $ty>(
                    GetProcAddress(h, concat!($name, "\0").as_ptr())
                        .ok_or("adapter ABI mismatch")?,
                )
            };
        }
        Ok(Api {
            create: export!("ProseccoReblurCreate716", Create),
            free: export!("ProseccoReblurFree716", Free),
            run: export!("ProseccoReblurRun716", Run),
        })
    }
}

static API: OnceLock<Result<Api, String>> = OnceLock::new();
static STATE: AtomicU8 = AtomicU8::new(0);
static FAILURES: AtomicU32 = AtomicU32::new(0);

fn parse_req(val: Option<&str>) -> bool {
    val.is_some_and(|v| matches!(v.trim().to_ascii_lowercase().as_str(), "1" | "on" | "true" | "yes"))
}

fn parse_default_on(val: Option<&str>) -> bool {
    !val.is_some_and(|v| matches!(v.trim().to_ascii_lowercase().as_str(), "0" | "off" | "false" | "no"))
}

pub(in crate::render) fn requested() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| {
        parse_req(std::env::var("FAYE_REBLUR").ok().as_deref())
            || parse_req(std::env::var("PROSECCO_REBLUR").ok().as_deref())
    })
}

/// Enables real per-pixel ray hit-distance capture & feeding for `V716_REBLUR` (`LARP_REBLUR_HITDIST=0` disables).
pub(in crate::render) fn hit_distance_on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| parse_default_on(std::env::var("LARP_REBLUR_HITDIST").ok().as_deref()))
}

/// Enables bounded depth-gated Toksvig normal-variance roughness in `reblur_input.hlsl` (`LARP_REBLUR_TOKSVIG=0` disables).
pub(in crate::render) fn toksvig_on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| parse_default_on(std::env::var("LARP_REBLUR_TOKSVIG").ok().as_deref()))
}

const FLAG_TOKSVIG: u32 = 1;
const FLAG_HIT_TRACED: u32 = 2;
const FLAG_HIT_SIGNED: u32 = 4;
const GROUP_BYTES: u64 = 12;

pub(in crate::render) fn wanted() -> bool {
    requested() && (beer_perf::active() || goes()) && !matches!(STATE.load(Relaxed), 3)
}

fn miss(reason: String) {
    let n = FAILURES.fetch_add(1, Relaxed) + 1;
    let _ = STATE.compare_exchange(1, 2, Relaxed, Relaxed);
    if n.is_power_of_two() {
        tracing::warn!(
            n,
            reason,
            "V716_REBLUR skipped, original reflection output retained"
        );
    }
}

struct Instance {
    ptr: Ptr,
    api: &'static Api,
}

// SAFETY: NRD instance is exclusively accessed under STREAM mutex.
unsafe impl Send for Instance {}

impl Drop for Instance {
    fn drop(&mut self) {
        // SAFETY: state is replaced only after all recorded lists have retired.
        unsafe { (self.api.free)(self.ptr) }
    }
}

struct Stream {
    size: [u32; 2],
    device: ID3D12Device,
    input: Pass,
    output: Pass,
    images: [ID3D12Resource; 5],
    instance: Instance,
    history: Option<(u64, u32, View)>,
    leases: [Weak<()>; 3],
    cursor: usize,
}

// SAFETY: D3D12 objects and Instance are exclusively accessed under STREAM mutex.
unsafe impl Send for Stream {}

static STREAM: Mutex<Option<Stream>> = Mutex::new(None);
const HALF: DXGI_FORMAT = DXGI_FORMAT_R16G16B16A16_FLOAT;
const FORMATS: [DXGI_FORMAT; 5] = [
    HALF,
    DXGI_FORMAT_R10G10B10A2_UNORM,
    DXGI_FORMAT_R32_FLOAT,
    HALF,
    HALF,
];

fn valid_size([w, h]: [u32; 2]) -> bool {
    w >= 16 && h >= 16 && w <= 4096 && h <= 4096 && w * h <= 4096 * 2160
}

fn supported_depth_format(format: i32) -> bool {
    matches!(format, 21 | 41 | 46 | 56)
}

/// Supported `SURFACES` normal+roughness formats: R16G16B16A16_FLOAT (10), R8G8B8A8_UNORM (28),
/// R32G32B32A32_FLOAT (2), and Xbox Series S B8G8R8A8_UNORM (87, hardware-swizzled to RGBA in SRV).
fn supported_material_format(format: i32) -> bool {
    matches!(format, 10 | 28 | 2 | 87)
}

fn reset(last: Option<(u64, u32, View)>, now: u64, depth: u32, v: &View) -> bool {
    let Some((stamp, id, prior)) = last else {
        return true;
    };
    id != depth
        || stamp.checked_add(1) != Some(now)
        || (prior.projection[0][0] - v.projection[0][0]).abs() > 0.01
        || (prior.projection[1][1] - v.projection[1][1]).abs() > 0.01
        || (0..3).any(|i| {
            (prior.eye[i] - v.eye[i]).abs() > 5.0
                || (prior.lens()[8 + i] - v.lens()[8 + i]).abs() > 0.35
        })
}

impl Stream {
    fn new(d: &ID3D12Device, size: [u32; 2], api: &'static Api) -> Result<Self, String> {
        let input = Pass::with_buffers(
            d,
            include_bytes!("../../../shaders/reblur_input.dxil"),
            9,
            5,
            4,
            1,
        )?;
        let output = Pass::with_buffers(
            d,
            include_bytes!("../../../shaders/reblur_output.dxil"),
            4,
            2,
            2,
            1,
        )?;
        let [a, b, c, m, o] = FORMATS.map(|fmt| texture(d, size, fmt));
        let images = [a?, b?, c?, m?, o?];
        // SAFETY: device retained for the session and size checked by record().
        let ptr = unsafe { (api.create)(d.as_raw(), size[0], size[1]) };
        if ptr.is_null() {
            return Err("NRD D3D12 initialization failed".into());
        }
        Ok(Self {
            size,
            device: d.clone(),
            input,
            output,
            images,
            instance: Instance { ptr, api },
            history: None,
            leases: Default::default(),
            cursor: 0,
        })
    }
}

enum HitSource {
    Traced { textures: [ID3D12Resource; 2], size: [u32; 2] },
    Signed { texture: Arc<ID3D12Resource>, format: DXGI_FORMAT, size: [u32; 2] },
}

struct Job<'a> {
    size: [u32; 2],
    now: u64,
    depth: &'a Shown,
    material: &'a Shown,
    output: [&'a Shown; 2],
    camera: View,
    hit: Option<HitSource>,
    counted: Option<u64>,
    zero: u64,
}

fn record(d: &ID3D12Device, open: &mut super::super::recorder::Open, j: &Job) -> Result<(), String> {
    let mut guard = STREAM.try_lock().map_err(|_| "overlapping recorders")?;
    if matches!(STATE.load(Relaxed), 3) {
        return Err("adapter disabled".into());
    }
    if guard
        .as_ref()
        .is_none_or(|s| s.size != j.size || s.device != *d)
    {
        if guard
            .as_ref()
            .is_some_and(|s| s.leases.iter().any(|w| w.strong_count() != 0))
        {
            return Err("old resolution in flight".into());
        }
        *guard = None;
        let api = API.get_or_init(load).as_ref().map_err(|e| {
            STATE.store(3, Relaxed);
            e.clone()
        })?;
        *guard = Some(Stream::new(d, j.size, api).inspect_err(|_| STATE.store(3, Relaxed))?);
    }
    let s = guard.as_mut().unwrap();
    if s.history.is_some_and(|h| j.now <= h.0) {
        return Err("duplicate or out-of-order frame".into());
    }
    if s.leases[s.cursor].strong_count() != 0 {
        return Err("NRD descriptor slot still in flight".into());
    }
    let [a, b] = j.output.map(|t| t.seen());
    let list = &open.list;
    // All side lists run on the graphics queue. Leave async lists untouched.
    if unsafe { list.GetType() } != D3D12_COMMAND_LIST_TYPE_DIRECT {
        return Err("not a direct queue".into());
    }
    let (hit_srv, owner_srv, [x, y], hit_flag, hit_label) = match &j.hit {
        Some(HitSource::Traced { textures, size }) => (
            Some((&textures[0], TRACED[0])),
            Some((&textures[1], TRACED[1])),
            *size,
            FLAG_HIT_TRACED,
            "traced",
        ),
        Some(HitSource::Signed { texture, format, size }) => (
            Some((texture.as_ref(), *format)),
            Some(a),
            *size,
            FLAG_HIT_SIGNED,
            "rr_hit",
        ),
        None => (None, Some(a), [0, 0], 0u32, "none"),
    };
    let inputs = [
        Some(a),
        Some(j.material.seen()),
        Some(j.depth.seen()),
        hit_srv,
        owner_srv,
    ];
    let images = std::array::from_fn::<_, 5, _>(|i| (&s.images[i], FORMATS[i]));
    let read = [Some(images[4]), Some(images[2])];
    let lease = Arc::new(());
    s.leases[s.cursor] = Arc::downgrade(&lease);
    s.cursor = (s.cursor + 1) % s.leases.len();
    open.leases.push(lease);
    if let Some(touch) = open.touch.as_deref_mut()
        && let Some(va) = j.counted
    {
        touch.bytes(va, GROUP_BYTES, false);
    }
    let p = j.camera.projection;
    let [w, h] = j.size;
    let toksvig = toksvig_on();
    let flags = (u32::from(toksvig) * FLAG_TOKSVIG) | hit_flag;
    let words = [
        w,
        h,
        u32::from(a.0 != b.0),
        u32::from(j.counted.is_some()),
        p[2][2].to_bits(),
        p[3][2].to_bits(),
        x,
        y,
        flags,
    ];
    let buf = [j.counted.unwrap_or(j.zero)];
    let groups = j.size.map(|v| v.div_ceil(8));
    // Batch all 4 private scratch transitions into one enhanced barrier before reblur_input
    // (discarding prior frame scratch) and one after.
    let enter: [D3D12_TEXTURE_BARRIER; 4] = std::array::from_fn(|i| D3D12_TEXTURE_BARRIER {
        SyncBefore: D3D12_BARRIER_SYNC_COMPUTE_SHADING,
        SyncAfter: D3D12_BARRIER_SYNC_COMPUTE_SHADING,
        AccessBefore: D3D12_BARRIER_ACCESS_NO_ACCESS,
        AccessAfter: D3D12_BARRIER_ACCESS_UNORDERED_ACCESS,
        LayoutBefore: D3D12_BARRIER_LAYOUT_UNDEFINED,
        LayoutAfter: D3D12_BARRIER_LAYOUT_UNORDERED_ACCESS,
        // SAFETY: textures live in `s.images` and stay alive while lease is held.
        pResource: unsafe { std::mem::transmute_copy(images[i].0) },
        Subresources: D3D12_BARRIER_SUBRESOURCE_RANGE { IndexOrFirstMipLevel: u32::MAX, ..Default::default() },
        Flags: D3D12_TEXTURE_BARRIER_FLAG_DISCARD,
    });
    let enter_group = D3D12_BARRIER_GROUP {
        Type: D3D12_BARRIER_TYPE_TEXTURE,
        NumBarriers: enter.len() as u32,
        Anonymous: D3D12_BARRIER_GROUP_0 { pTextureBarriers: enter.as_ptr() },
    };
    // SAFETY: open direct command list; `enter` lives for the call.
    unsafe { list.Barrier(&[enter_group]) };
    s.input
        .run_with(d, &Batch::new(list), &words, &inputs, &images[..4], &buf, groups);
    let leave: [D3D12_TEXTURE_BARRIER; 4] = std::array::from_fn(|i| D3D12_TEXTURE_BARRIER {
        SyncBefore: D3D12_BARRIER_SYNC_COMPUTE_SHADING,
        SyncAfter: D3D12_BARRIER_SYNC_COMPUTE_SHADING,
        AccessBefore: D3D12_BARRIER_ACCESS_UNORDERED_ACCESS,
        AccessAfter: D3D12_BARRIER_ACCESS_SHADER_RESOURCE,
        LayoutBefore: D3D12_BARRIER_LAYOUT_UNORDERED_ACCESS,
        LayoutAfter: D3D12_BARRIER_LAYOUT_COMMON,
        // SAFETY: textures live in `s.images` and stay alive while lease is held.
        pResource: unsafe { std::mem::transmute_copy(images[i].0) },
        Subresources: D3D12_BARRIER_SUBRESOURCE_RANGE { IndexOrFirstMipLevel: u32::MAX, ..Default::default() },
        Flags: D3D12_TEXTURE_BARRIER_FLAG_NONE,
    });
    let leave_group = D3D12_BARRIER_GROUP {
        Type: D3D12_BARRIER_TYPE_TEXTURE,
        NumBarriers: leave.len() as u32,
        Anonymous: D3D12_BARRIER_GROUP_0 { pTextureBarriers: leave.as_ptr() },
    };
    // SAFETY: open direct command list; `leave` lives for the call.
    unsafe { list.Barrier(&[leave_group]) };
    let [spec, normal, z, mv, out] = s.images.each_ref().map(|t| t.as_raw());
    let jitter = j.camera.jitter;
    let world = j.camera.of_world();
    let clear = reset(s.history, j.now, j.depth.tex.id, &j.camera);
    // SAFETY: matching dimensions and formats, a retained descriptor lease, an open
    // direct list, pinned library and live inputs through the call. Never retry a failed instance.
    if unsafe {
        (s.instance.api.run)(
            s.instance.ptr,
            list.as_raw(),
            spec,
            normal,
            z,
            mv,
            out,
            world.as_ptr().cast(),
            p.as_ptr().cast(),
            -0.5 * jitter[0] * w as f32,
            0.5 * jitter[1] * h as f32,
            u32::from(clear),
        )
    } != 1
    {
        STATE.store(3, Relaxed);
        return Err("NRD rejected this frame, disabled until restart".into());
    }
    written(list, [a.0, b.0], || {
        s.output
            .run_with(d, &Batch::new(list), &words[..4], &read, &[a, b], &buf, groups)
    });
    s.history = Some((j.now, j.depth.tex.id, j.camera));
    if STATE.swap(1, Relaxed) != 1 || j.now.is_multiple_of(600) {
        tracing::info!(
            frame = j.now,
            w,
            h,
            ray_distance = x != 0,
            hit_source = hit_label,
            toksvig,
            reset = clear,
            rr_requested = !beer_perf::active(),
            indirect = j.counted.is_some(),
            "V716_REBLUR active, specular dispatch recorded"
        );
    }
    Ok(())
}

impl Recorder {
    /// Called immediately after the engine opaque resolve, and after a successful raw pass in hybrid.
    pub(in crate::render) unsafe fn reblur(&mut self, pipe: Pipe, counted: Option<u64>) {
        if !wanted() {
            return;
        }
        // SAFETY: caller's contract.
        if let Err(why) = unsafe { self.record_reblur(pipe, counted) } {
            miss(why)
        }
    }

    unsafe fn record_reblur(&mut self, pipe: Pipe, counted: Option<u64>) -> Result<(), String> {
        let r = self.shared();
        let now = r.space.frames();
        // SAFETY: the caller has just recorded the matching title dispatch.
        unsafe {
            let depth = self.shown(pipe, DEPTH, "scene depth")?;
            let material = self.shown(pipe, SURFACES, "reflection normal and roughness")?;
            let first = self
                .shown(pipe, OUTPUTS[0], "opaque reflections")?
                .is(WORDS, "reflection output")?;
            let other = self
                .shown(pipe, OUTPUTS[1], "secondary reflections")?
                .is(WORDS, "reflection output")?;
            let size = first.size();
            if !valid_size(size)
                || [depth.size(), material.size(), other.size()]
                    .iter()
                    .any(|s| *s != size)
                || !supported_depth_format(depth.format.0)
                || !supported_material_format(material.format.0)
                || [first.tex.id, other.tex.id]
                    .iter()
                    .any(|&id| id == depth.tex.id || id == material.tex.id)
                || [&first, &other].iter().any(|t| {
                    let flags = t.tex.resource.GetDesc().Flags;
                    !flags.contains(D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS)
                        || flags.contains(D3D12_RESOURCE_FLAG_DENY_SHADER_RESOURCE)
                })
            {
                return Err(format!(
                    "unsupported opaque resources size={size:?} depth={} material={}",
                    depth.format.0, material.format.0
                ));
            }
            let camera = rr::reblur_view(depth.tex.id, size, now)
                .ok_or("no current camera for matching depth")?;
            if (0..2).any(|i| camera.jitter[i].abs() * size[i] as f32 > 1.0) {
                return Err("out-of-range camera jitter".into());
            }
            let hit = if hit_distance_on() {
                let half_size = half(size);
                let traced = {
                    let frames = held(&FRAMES);
                    frames
                        .traces
                        .iter()
                        .find(|t| t.depth == depth.tex.id && t.frame == now && t.size == size)
                        .or_else(|| frames.traces.iter().find(|t| t.depth == depth.tex.id && t.frame == now && t.size == half_size))
                        .map(|t| HitSource::Traced { textures: t.textures.clone(), size: t.size })
                };
                traced.or_else(|| {
                    super::super::rr_hit::kept(depth.tex.id, now)
                        .map(|(texture, format, size)| HitSource::Signed { texture, format, size })
                })
            } else {
                None
            };
            let job = Job {
                size,
                now,
                depth: &depth,
                material: &material,
                output: [&first, &other],
                camera,
                hit,
                counted: self.groups_at(counted),
                zero: r.nothing.va,
            };
            let read = [material.tex.clone(), depth.tex.clone()];
            let mut write = vec![first.tex.clone()];
            if first.tex.id != other.tex.id {
                write.push(other.tex.clone())
            }
            let mut result = Err("side list unavailable".to_owned());
            self.inline_open(
                &read,
                &write,
                clock::REBLUR,
                "NRD specular pack, filter and merge",
                |open| {
                    result = record(&r.device, open, &job);
                    result.is_ok()
                },
            );
            result
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::render::passes::turn;

    #[test]
    fn v716_reblur_kill_switches_and_checksum() {
        assert!(!parse_req(None));
        assert!(!parse_req(Some("0")));
        assert!(parse_req(Some("1")));
        assert!(parse_req(Some("on")));
        assert!(parse_default_on(None));
        assert!(parse_default_on(Some("1")));
        assert!(!parse_default_on(Some("0")));
        assert!(!parse_default_on(Some("off")));

        assert!(!verified(&[]));
        assert!(!verified(b"MZnot an adapter"));
        assert_eq!(PIN.len(), 64);

        if let Some(path) = std::env::var_os("PROSECCO_TEST_NRD_DLL") {
            assert!(verified(&std::fs::read(&path).unwrap()));
            if let Some(gpu) = crate::render::testgpu::Gpu::get() {
                use std::os::windows::ffi::OsStrExt;
                let wide: Vec<u16> = path.encode_wide().chain(Some(0)).collect();
                unsafe {
                    let h = LoadLibraryExW(wide.as_ptr(), std::ptr::null_mut(), LOAD_LIBRARY_SEARCH_SYSTEM32);
                    assert!(!h.is_null(), "LoadLibraryExW failed: {}", std::io::Error::last_os_error());
                    let create: Create = std::mem::transmute(
                        GetProcAddress(h, c"ProseccoReblurCreate716".as_ptr().cast()).expect("ProseccoReblurCreate716"),
                    );
                    let free: Free = std::mem::transmute(
                        GetProcAddress(h, c"ProseccoReblurFree716".as_ptr().cast()).expect("ProseccoReblurFree716"),
                    );
                    let _run: Run = std::mem::transmute(
                        GetProcAddress(h, c"ProseccoReblurRun716".as_ptr().cast()).expect("ProseccoReblurRun716"),
                    );
                    let ptr = create(gpu.device.as_raw(), 1280, 720);
                    assert!(!ptr.is_null(), "ProseccoReblurCreate716 failed on live D3D12 device");
                    free(ptr);
                }
                let said = gpu.complaints();
                assert!(said.is_empty(), "{}", said.join(" | "));
            }
        }
    }

    #[test]
    fn v716_reblur_guards_allocation_and_slot_retirement() {
        assert!(valid_size([1280, 720]) && valid_size([3840, 2160]));
        assert!(!valid_size([0, 720]) && !valid_size([u32::MAX, u32::MAX]));
        assert!(supported_material_format(10));
        assert!(supported_material_format(28));
        assert!(supported_material_format(2));
        assert!(supported_material_format(87));
        assert!(!supported_material_format(61));
        assert!(supported_depth_format(21) && supported_depth_format(41));
        let token = Arc::new(());
        let weak = Arc::downgrade(&token);
        assert_eq!(weak.strong_count(), 1);
        drop(token);
        assert_eq!(weak.strong_count(), 0);
    }

    #[test]
    fn v716_reblur_runs_full_pipeline_with_series_s_bgra8_material() {
        let Some(path) = std::env::var_os("PROSECCO_TEST_NRD_DLL") else { return };
        let Some(gpu) = crate::render::testgpu::Gpu::get() else { return };
        use std::os::windows::ffi::OsStrExt;
        assert!(verified(&std::fs::read(&path).unwrap()));
        let wide: Vec<u16> = path.encode_wide().chain(Some(0)).collect();
        let api: &'static Api = Box::leak(Box::new(unsafe {
            let h = LoadLibraryExW(wide.as_ptr(), std::ptr::null_mut(), LOAD_LIBRARY_SEARCH_SYSTEM32);
            assert!(!h.is_null(), "LoadLibraryExW failed: {}", std::io::Error::last_os_error());
            Api {
                create: std::mem::transmute(GetProcAddress(h, c"ProseccoReblurCreate716".as_ptr().cast()).expect("Create")),
                free: std::mem::transmute(GetProcAddress(h, c"ProseccoReblurFree716".as_ptr().cast()).expect("Free")),
                run: std::mem::transmute(GetProcAddress(h, c"ProseccoReblurRun716".as_ptr().cast()).expect("Run")),
            }
        }));
        let size = [128u32, 128u32];
        let mut stream = Stream::new(&gpu.device, size, api).expect("Stream::new");
        let tex = |fmt: DXGI_FORMAT, flags: D3D12_RESOURCE_FLAGS| -> ID3D12Resource {
            let dev10: ID3D12Device10 = gpu.device.cast().expect("ID3D12Device10");
            let desc = D3D12_RESOURCE_DESC1 {
                Dimension: D3D12_RESOURCE_DIMENSION_TEXTURE2D,
                Width: size[0].into(),
                Height: size[1],
                DepthOrArraySize: 1,
                MipLevels: 1,
                Format: fmt,
                SampleDesc: DXGI_SAMPLE_DESC { Count: 1, Quality: 0 },
                Flags: flags,
                ..Default::default()
            };
            let props = D3D12_HEAP_PROPERTIES { Type: D3D12_HEAP_TYPE_DEFAULT, ..Default::default() };
            let mut res: Option<ID3D12Resource> = None;
            unsafe {
                dev10.CreateCommittedResource3(&props, D3D12_HEAP_FLAG_NONE, &desc, D3D12_BARRIER_LAYOUT_COMMON, None, None, None, &mut res)
                    .expect("test texture");
            }
            res.expect("test texture")
        };
        let material = tex(DXGI_FORMAT_B8G8R8A8_UNORM, D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET);
        let depth = tex(DXGI_FORMAT_R32_FLOAT, D3D12_RESOURCE_FLAG_NONE);
        let out_a = tex(WORDS, D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS);
        let out_b = tex(WORDS, D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS);
        let zero = crate::render::testgpu::committed(&gpu.device, D3D12_HEAP_TYPE_DEFAULT, 256, D3D12_RESOURCE_FLAG_NONE);
        let hit_tex = tex(TRACED[0], D3D12_RESOURCE_FLAG_NONE);
        let owner_tex = tex(TRACED[1], D3D12_RESOURCE_FLAG_NONE);
        let inputs = [
            Some((&out_a, WORDS)),
            Some((&material, DXGI_FORMAT_B8G8R8A8_UNORM)),
            Some((&depth, DXGI_FORMAT_R32_FLOAT)),
            Some((&hit_tex, TRACED[0])),
            Some((&owner_tex, TRACED[1])),
        ];
        let images = std::array::from_fn::<_, 5, _>(|i| (&stream.images[i], FORMATS[i]));
        let read = [Some(images[4]), Some(images[2])];
        let flags = (u32::from(toksvig_on()) * FLAG_TOKSVIG) | (u32::from(hit_distance_on()) * FLAG_HIT_TRACED);
        let hit_dims = if hit_distance_on() { size } else { [0, 0] };
        let words = [size[0], size[1], 1u32, 0u32, 0f32.to_bits(), 0.1f32.to_bits(), hit_dims[0], hit_dims[1], flags];
        let buf = [unsafe { zero.GetGPUVirtualAddress() }];
        let groups = size.map(|v| v.div_ceil(8));
        let world: [f32; 16] = [1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0];
        let proj: [f32; 16] = [1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.0, 0.0, 0.1, 0.0];
        gpu.run(|list| {
            let enter: [D3D12_TEXTURE_BARRIER; 4] = std::array::from_fn(|i| D3D12_TEXTURE_BARRIER {
                SyncBefore: D3D12_BARRIER_SYNC_COMPUTE_SHADING,
                SyncAfter: D3D12_BARRIER_SYNC_COMPUTE_SHADING,
                AccessBefore: D3D12_BARRIER_ACCESS_NO_ACCESS,
                AccessAfter: D3D12_BARRIER_ACCESS_UNORDERED_ACCESS,
                LayoutBefore: D3D12_BARRIER_LAYOUT_UNDEFINED,
                LayoutAfter: D3D12_BARRIER_LAYOUT_UNORDERED_ACCESS,
                pResource: unsafe { std::mem::transmute_copy(images[i].0) },
                Subresources: D3D12_BARRIER_SUBRESOURCE_RANGE { IndexOrFirstMipLevel: u32::MAX, ..Default::default() },
                Flags: D3D12_TEXTURE_BARRIER_FLAG_DISCARD,
            });
            unsafe {
                list.Barrier(&[D3D12_BARRIER_GROUP {
                    Type: D3D12_BARRIER_TYPE_TEXTURE,
                    NumBarriers: enter.len() as u32,
                    Anonymous: D3D12_BARRIER_GROUP_0 { pTextureBarriers: enter.as_ptr() },
                }]);
            }
            stream.input.run_with(&gpu.device, &Batch::new(list), &words, &inputs, &images[..4], &buf, groups);
            let leave: [D3D12_TEXTURE_BARRIER; 4] = std::array::from_fn(|i| D3D12_TEXTURE_BARRIER {
                SyncBefore: D3D12_BARRIER_SYNC_COMPUTE_SHADING,
                SyncAfter: D3D12_BARRIER_SYNC_COMPUTE_SHADING,
                AccessBefore: D3D12_BARRIER_ACCESS_UNORDERED_ACCESS,
                AccessAfter: D3D12_BARRIER_ACCESS_COMMON,
                LayoutBefore: D3D12_BARRIER_LAYOUT_UNORDERED_ACCESS,
                LayoutAfter: D3D12_BARRIER_LAYOUT_COMMON,
                pResource: unsafe { std::mem::transmute_copy(images[i].0) },
                Subresources: D3D12_BARRIER_SUBRESOURCE_RANGE { IndexOrFirstMipLevel: u32::MAX, ..Default::default() },
                Flags: D3D12_TEXTURE_BARRIER_FLAG_NONE,
            });
            unsafe {
                list.Barrier(&[D3D12_BARRIER_GROUP {
                    Type: D3D12_BARRIER_TYPE_TEXTURE,
                    NumBarriers: leave.len() as u32,
                    Anonymous: D3D12_BARRIER_GROUP_0 { pTextureBarriers: leave.as_ptr() },
                }]);
            }
            let [spec, normal, z, mv, out] = stream.images.each_ref().map(|t| t.as_raw());
            let ok = unsafe {
                (stream.instance.api.run)(
                    stream.instance.ptr,
                    list.as_raw(),
                    spec,
                    normal,
                    z,
                    mv,
                    out,
                    world.as_ptr(),
                    proj.as_ptr(),
                    0.0,
                    0.0,
                    1,
                )
            };
            assert_eq!(ok, 1, "ProseccoReblurRun716 failed with Series S BGRA8 material");
            written(list, [&out_a, &out_b], || {
                stream.output.run_with(&gpu.device, &Batch::new(list), &words[..4], &read, &[(&out_a, WORDS), (&out_b, WORDS)], &buf, groups);
            });
        });
        drop(stream);
        let said = gpu.complaints();
        assert!(said.is_empty(), "{}", said.join(" | "));
    }

    #[test]
    fn wave_d2_reblur_input_applies_toksvig_and_real_hit_distance_on_gpu() {
        let Some(gpu) = crate::render::testgpu::Gpu::get() else { return };
        use crate::render::testgpu::committed;
        let size = [16u32, 16u32];
        let pitch = 256u32;
        let input = Pass::with_buffers(&gpu.device, include_bytes!("../../../shaders/reblur_input.dxil"), 9, 5, 4, 1).expect("reblur_input");
        let tex = |fmt: DXGI_FORMAT, flags: D3D12_RESOURCE_FLAGS| -> ID3D12Resource {
            let dev10: ID3D12Device10 = gpu.device.cast().expect("ID3D12Device10");
            let desc = D3D12_RESOURCE_DESC1 {
                Dimension: D3D12_RESOURCE_DIMENSION_TEXTURE2D,
                Width: size[0].into(),
                Height: size[1],
                DepthOrArraySize: 1,
                MipLevels: 1,
                Format: fmt,
                SampleDesc: DXGI_SAMPLE_DESC { Count: 1, Quality: 0 },
                Flags: flags,
                ..Default::default()
            };
            let props = D3D12_HEAP_PROPERTIES { Type: D3D12_HEAP_TYPE_DEFAULT, ..Default::default() };
            let mut res: Option<ID3D12Resource> = None;
            unsafe {
                dev10.CreateCommittedResource3(&props, D3D12_HEAP_FLAG_NONE, &desc, D3D12_BARRIER_LAYOUT_COMMON, None, None, None, &mut res)
                    .expect("tex");
            }
            res.expect("tex")
        };
        let fill_u32 = |res: &ID3D12Resource, fmt: DXGI_FORMAT, f: &dyn Fn(u32, u32) -> u32| {
            let mut rows = vec![0u8; (pitch * size[1]) as usize];
            for y in 0..size[1] {
                for x in 0..size[0] {
                    let at = (y * pitch + x * 4) as usize;
                    rows[at..at + 4].copy_from_slice(&f(x, y).to_le_bytes());
                }
            }
            let buf = committed(&gpu.device, D3D12_HEAP_TYPE_DEFAULT, rows.len() as u64, D3D12_RESOURCE_FLAG_NONE);
            gpu.write_buffer(&buf, 0, &rows);
            gpu.copy_rows(res, &buf, fmt, size, pitch, true);
        };
        let pack_bgra = |ox: f32, oy: f32, rough: f32| -> u32 {
            let px = (((ox * 0.5 + 0.5).clamp(0.0, 1.0) * 4095.0).round() as u32) & 4095;
            let py = (((oy * 0.5 + 0.5).clamp(0.0, 1.0) * 4095.0).round() as u32) & 4095;
            let pk = px | (py << 12);
            let r = pk & 255;
            let g = (pk >> 8) & 255;
            let b = (pk >> 16) & 255;
            let a = (rough.clamp(0.0, 1.0) * 255.0).round() as u32;
            b | (g << 8) | (r << 16) | (a << 24)
        };
        let words_tex = tex(WORDS, D3D12_RESOURCE_FLAG_NONE);
        let material = tex(DXGI_FORMAT_B8G8R8A8_UNORM, D3D12_RESOURCE_FLAG_NONE);
        let depth = tex(DXGI_FORMAT_R32_FLOAT, D3D12_RESOURCE_FLAG_NONE);
        let hits = tex(TRACED[0], D3D12_RESOURCE_FLAG_NONE);
        let owners = tex(TRACED[1], D3D12_RESOURCE_FLAG_NONE);
        let zero = committed(&gpu.device, D3D12_HEAP_TYPE_DEFAULT, 256, D3D12_RESOURCE_FLAG_NONE);
        fill_u32(&words_tex, WORDS, &|_, _| (24u32 << 27) | 128 | (128 << 9) | (128 << 18));
        fill_u32(&depth, DXGI_FORMAT_R32_FLOAT, &|x, y| {
            if (x, y) == (3, 12) { 0.0005f32.to_bits() } else { 0.01f32.to_bits() }
        });
        fill_u32(&material, DXGI_FORMAT_B8G8R8A8_UNORM, &|x, y| {
            if x < 5 {
                pack_bgra(0.0, 0.0, 0.10)
            } else if x < 11 {
                pack_bgra(if (x + y) % 2 == 0 { 0.22 } else { -0.22 }, 0.0, 0.10)
            } else {
                pack_bgra(if (x + y) % 2 == 0 { 0.35 } else { -0.35 }, 0.0, 0.10)
            }
        });
        fill_u32(&hits, TRACED[0], &|x, y| match (x, y) {
            (3, 3) | (3, 12) => 0,
            (2, 12) => 0xc000u32,
            _ => 0x4000u32,
        });
        fill_u32(&owners, TRACED[1], &|x, y| match (x, y) {
            (3, 3) | (3, 12) => 0xffff_ffff,
            _ => 0x8000_0001,
        });

        let outputs = [
            texture(&gpu.device, size, FORMATS[0]).unwrap(),
            texture(&gpu.device, size, FORMATS[1]).unwrap(),
            texture(&gpu.device, size, FORMATS[2]).unwrap(),
            texture(&gpu.device, size, FORMATS[3]).unwrap(),
        ];
        let inputs = [
            Some((&words_tex, WORDS)),
            Some((&material, DXGI_FORMAT_B8G8R8A8_UNORM)),
            Some((&depth, DXGI_FORMAT_R32_FLOAT)),
            Some((&hits, TRACED[0])),
            Some((&owners, TRACED[1])),
        ];
        let out_seen = std::array::from_fn::<_, 4, _>(|i| (&outputs[i], FORMATS[i]));
        let buf = [unsafe { zero.GetGPUVirtualAddress() }];
        let mut input = input;
        let run_case = |input: &mut Pass, flags: u32| -> (f32, f32, f32, f32, f32, f32, f32, f32) {
            let words = [size[0], size[1], 0u32, 0u32, 0f32.to_bits(), 0.1f32.to_bits(), size[0], size[1], flags];
            gpu.run(|list| {
                for (t, _) in &out_seen {
                    turn(list, t, Is::Home, Is::Written);
                }
                input.run_with(&gpu.device, &Batch::new(list), &words, &inputs, &out_seen, &buf, size.map(|v| v.div_ceil(8)));
                for (t, _) in &out_seen {
                    turn(list, t, Is::Written, Is::Home);
                }
            });
            let read_guide_r = |x: u32, y: u32| -> f32 {
                let rb = committed(&gpu.device, D3D12_HEAP_TYPE_DEFAULT, (pitch * size[1]) as u64, D3D12_RESOURCE_FLAG_NONE);
                gpu.copy_rows(&outputs[1], &rb, FORMATS[1], size, pitch, false);
                let data = gpu.read_buffer(&rb, 0, (pitch * size[1]) as u64);
                let at = (y * pitch + x * 4) as usize;
                let pk = u32::from_le_bytes(data[at..at + 4].try_into().unwrap());
                let b_norm = ((pk >> 20) & 0x3ff) as f32 / 1023.0;
                (b_norm - 0.5).abs() * 2.0
            };
            let read_hit = |x: u32, y: u32| -> f32 {
                let rb = committed(&gpu.device, D3D12_HEAP_TYPE_DEFAULT, (pitch * size[1]) as u64, D3D12_RESOURCE_FLAG_NONE);
                gpu.copy_rows(&outputs[0], &rb, FORMATS[0], size, pitch, false);
                let data = gpu.read_buffer(&rb, 0, (pitch * size[1]) as u64);
                let at = (y * pitch + x * 8 + 6) as usize;
                let h = u16::from_le_bytes([data[at], data[at + 1]]);
                let (e, m) = (i32::from((h >> 10) & 31), f32::from(h & 0x3ff));
                let v = if e == 0 { m * 2f32.powi(-24) } else { (1024.0 + m) * 2f32.powi(e - 25) };
                if h >> 15 != 0 { -v } else { v }
            };
            (
                read_guide_r(2, 5),
                read_guide_r(8, 5),
                read_guide_r(13, 5),
                read_hit(4, 4),
                read_hit(3, 3),
                read_hit(8, 5),
                read_hit(3, 12),
                read_hit(2, 12),
            )
        };
        let (flat_off, bumpy_off, edge_off, hit_traced, hit_hole, hit_bumpy_off, hit_depth_edge_hole, _) =
            run_case(&mut input, FLAG_HIT_TRACED);
        let (flat_on, bumpy_on, edge_on, _, _, hit_bumpy_on, _, _) = run_case(&mut input, FLAG_TOKSVIG | FLAG_HIT_TRACED);
        let (_, _, _, _, _, _, _, hit_signed_neg) = run_case(&mut input, FLAG_HIT_SIGNED);
        assert!((flat_on - flat_off).abs() < 0.005, "flat={flat_off} vs {flat_on}");
        assert!(bumpy_on > bumpy_off + 0.08, "expected Toksvig bump on bumpy wet road: off={bumpy_off} on={bumpy_on}");
        assert!((edge_on - edge_off).abs() < 0.005, "expected geometry edge guard: off={edge_off} on={edge_on}");
        assert!(hit_traced > 0.01 && hit_traced < 0.5, "unexpected traced normalized hit={hit_traced}");
        assert!((hit_hole - hit_traced).abs() < 0.02, "expected hole-fill at (3,3) to match neighbor: hole={hit_hole} traced={hit_traced}");
        assert!(hit_bumpy_on > hit_bumpy_off * 1.15, "expected Toksvig r_guide to shrink range and raise norm hit: off={hit_bumpy_off} on={hit_bumpy_on}");
        assert!((hit_depth_edge_hole - 1.0).abs() < 0.005, "expected depth-edge hole at (3,12) to stay 1.0, got {hit_depth_edge_hole}");
        assert!(hit_signed_neg > 0.01 && hit_signed_neg < 0.5, "expected signed negative SSR hit < 0.5, got {hit_signed_neg}");
        let said = gpu.complaints();
        assert!(said.is_empty(), "{}", said.join(" | "));
    }
}
