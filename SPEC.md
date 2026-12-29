# FAYE — Engineering Specification (`v0.1.0`)

> **Mascot & Codename:** **Faye** (Faye Valentine — *Cowboy Bebop*; purple/amber/noir accent palette for CLI & in-game overlay).
> **Base:** Tequila `v0.8.2` (`dc9231d5`) — **PC Native (`native/`) + CLI (`apps/larp`) only**. All Tauri/WebView2/Node GUI launcher, Linux, and Discord RPC bloat has been stripped.
> **License:** `GPL-3.0-or-later` (preserving full upstream attribution in `ATTRIBUTION.md`).

---

## 1. Mission & Target Hardware

Faye is a single-machine, zero-bloat GTA VI PC Native port engineered exclusively for one hardware profile:

| Component | Exact Specification |
| :--- | :--- |
| **CPU** | Intel Core i7-11800H (8C / 16T Tiger Lake-H, non-hybrid, AVX2, `has_mwaitx=false`) |
| **System RAM** | 16 GB DDR4-3200 dual-channel + 66 GB Windows pagefile |
| **GPU** | NVIDIA GeForce RTX 3060 Laptop GPU (Ampere SM 8.6, DXR 1.1, Mesh Shaders Tier 1, SM 6.6) |
| **VRAM** | **5,994 MiB** physical / **5,226 MiB** Windows DXGI budget, **Resizable BAR ON** (`D3D12_HEAP_TYPE_GPU_UPLOAD`) |
| **Driver & OS** | NVIDIA `621.47` (`32.0.16.2147`), Windows 11 Build `26300`, Agility SDK `1.620.2` |
| **Display** | `1920x1080` 144 Hz SDR |
| **Game Source** | `C:\Users\Akash Tayade\Games\GTA6\GTA6.Xbox.v1.0.2.1-CYBERLEEK` (Xbox `1.0.2.1`) |

### Primary Goal
Achieve a **locked 30 FPS (`<= 33.33 ms` P95 frame time)** with **true Xbox Series S visual parity** across free roam, fast city driving, and 5-star combat — with **zero WDDM VRAM eviction cliffs** and **zero shader/PSO stutter**.

---

## 2. Non-Negotiable Visual Parity Contract

Every optimization merged into Faye MUST preserve these defaults (**zero visual loss**):

1. **Resolution & Upscaling:** `1280x720` internal -> `1920x1080` output via **NVIDIA DLSS Quality (Preset K)** (`dlssPreset = K`, `dlssInt8 = off`, Frame Generation `off` by default).
2. **Textures:** `texture_detail = full`, `16x` Anisotropic Filtering (dynamic + static samplers), clean DLSS mip bias (`soft`/`stable`, **never** `"off"`).
3. **World & Population:** `100%` draw distance, `100%` crowd density, `100%` traffic density.
4. **Lighting & RT:** Ray Tracing **ON** (RTGI + RT reflections), Series S `medium` shadows & GI floor, **zero shadow/GI/reflection flickering**.

### Forbidden Traps (Do NOT Introduce or Enable by Default)
- **NEVER** lower `directional_shadow_quality`, `local_shadow_quality`, or `shadow_soft_shadows` below Series S defaults (causes building shadow flickering).
- **NEVER** lower `global_illumination_quality` or `lighting_quality` below Series S `medium` (causes surface-wide GI flickering everywhere except roads).
- **NEVER** set `mipBias = "off"` (returns `+0.000` and strips RAGE's `-1.585` TAAU mip bias, turning textures blurry).
- **NEVER** enable `vrs_enabled = on` (destabilizes shadow edges and reflections).
- **NEVER** enable `long_noise` (64-frame blue-noise cycle) when DLSS Ray Reconstruction is OFF (breaks the engine's 8-frame denoiser).
- **NEVER** enable dynamic crowd/traffic/LOD throttling (e.g., AMER's `sceneguard.rs`).
- **NEVER** let `LARP_PC_VRAM_6GB_OPT` blindly inflate perceived budget to `5,632 MiB` without 5-tier WDDM residency + `SpillGuard` (causes `576 MiB+` WDDM eviction and `14 FPS` cliff).

---

## 3. Reference Ports (Local Source Trees for Cherry-Picking)

All reference ports are already cloned and freshly pulled under `C:\Users\Akash Tayade\source\repos\top-ports\`:

- **Prosecco-Gated (`Wave D2.7.4`, `31b92da`):** `C:\Users\Akash Tayade\source\repos\top-ports\Prosecco-Gated`
- **J-BOX (`v2.3.0`, `9dbae81`):** `C:\Users\Akash Tayade\source\repos\top-ports\J-BOX`
- **Darner (`v2026.12.28.01`, `738fa445`):** `C:\Users\Akash Tayade\source\repos\top-ports\Darner`
- **AMER (`v6.1.4`, `f38fa03`):** `C:\Users\Akash Tayade\source\repos\top-ports\amer`
- **Tequila upstream (`v0.8.2`, `dc9231d5`):** `C:\Users\Akash Tayade\source\repos\top-ports\tequila`

---

## 4. Phased Implementation Plan

Work strictly **phase by phase**. Keep each logical feature in its own clean Git commit. After finishing each phase, **pause and report to the Verification Agent** (build output, `cargo test` results, exact diff summary, and any merge notes) before proceeding to the next phase.

### Phase 0 — Clean Baseline Build & Minimal CLI Harness
1. Verify toolchain (`rust-toolchain.toml` `1.98.1`, `dxc.exe`, MSVC) and confirm `native/` (`tequila-game` lib + `tequila-native` bin) and root CLI (`larp --features native-pack`) compile cleanly.
2. Create `scripts/build-faye.ps1`:
   - Builds `native/` (`tequila_native.dll`, `tequila-native.exe`) and root CLI (`apps/larp` with `--features native-pack`) with `-C target-cpu=tigerlake` (fallback `x86-64-v3`).
   - Supports `-Lto thin` (fast dev iteration) and `-Lto fat` (release).
   - Zero Tauri / Node / pnpm / NSIS dependencies.
3. Create `scripts/faye.ps1` (minimal CLI runner):
   - Subcommands: `play`, `precompile`, `pack`, `logs`, `config`.
   - Applies the RTX 3060 6 GB + i7-11800H environment defaults (`DLSS Preset K`, `dlssInt8=off`, `FG=off`, `LARP_PC_STATIC_ANISO=1`, `LARP_CSM_NO_HALFRES=1`, `LARP_RT_STEADY_OBJECTS=1`, `2048 MiB` shader cache hint).
   - Supports `-Profile series-s | balanced` and `-Denoiser vanilla | reblur | rr`.

### Phase 1 — 6 GB VRAM Survival (Eliminate the `5,226 MiB` WDDM Eviction Cliff)
Port and integrate these verified 6 GB VRAM systems cleanly into `native/crates/tequila-pc/src/`:

1. **From Prosecco-Gated (`native/crates/tequila-pc/src/render/`):**
   - `card.rs`: **5-tier WDDM residency hierarchy** (`stays`, `stays_resource`, `minimum_priority_resource`, `low_priority`) + closed-loop physical-VRAM **`SpillGuard`** (`base_threshold = physical.max(room + 512 MiB)`, `MIN_EFFECTIVE_BYTES = 8 MiB`, exponential backoff, `KEPT_SHORT = 1.5 s`).
   - `textures.rs`: Wire `stays_resource` (`HIGH` active RT/DS), cold RT/DS `HIGH -> MINIMUM` demotion (`600f` steady / `300f` over-physical, `2x` repromote hysteresis), and `pc-texture-drop` async COM drop worker.
   - `files_card.rs`: Wire `low_priority` on streamed heaps, `HEAP_BIG_OVER` (`16 MiB` over-budget granularity), grave-recycling before `fill()`, `make_existing()` defrag, and `pc-files-drop` async COM drop worker.
   - `space.rs`: Port **`gone` heap in-place recycling** + **`1,904 MiB` low-VA `SECOND`** expansion while **preserving Tequila v0.8.2's `1 MiB` dealt heaps + `Reaper` + `Placement`**.
   - `views.rs`: Port zero-lock atomic `retained_after_retire` zombie reaper watch.
   - `frames.rs` & `pace.rs`: Wire lock-free frame-time EMA (`is_strained_for(ema_us, target_us)`) to `SpillGuard`.
   - `limit.rs`: **Reconcile `SIX_ROOM` / `TRIM_EARLY`** so it never fights `SpillGuard` or blindly overshoots `5,226 MiB` DXGI budget without `SpillGuard` + `strayed.rs` PDH monitoring active.
2. **From AMER (`crates/larp-gpu/src/cardmem.rs`):**
   - `SetVideoMemoryReservation` (`16 MiB` safety margin below `AvailableForReservation`, `32 MiB` hysteresis, 1 s poll) so Windows background apps cannot shrink the `5,226 MiB` DXGI budget mid-session.
3. **From Darner (`native/crates/darner-pc/src/render/stale.rs` + `files_card.rs`):**
   - Leaked/duplicate boot RT demotion (`250–500 MiB` orphaned RTs -> `MINIMUM` residency) + opt-in `8 MiB` texture heap granularity (`FAYE_TEXTURE_HEAP_MB=8`).
4. **From J-BOX (`native/crates/tequila-pc/src/`):**
   - `engine/steady_areas.rs`: Eliminates `45–60 MiB / 0.4 s` background vehicle streaming pulses.
   - `system/trim.rs`: 16 GB RAM working-set trimmer for NVIDIA DXCache (pauses 60 s after shader compiles).

### Phase 2 — Zero-Loss GPU, CPU & Frame-Pacing Headroom (Lock 30 FPS)
1. **From J-BOX (`native/crates/tequila-pc/src/`):**
   - `render/meshtrim.rs`: NVIDIA DXIL mesh-shader output trimming (raises Ampere SM mesh-group occupancy with zero visual loss).
   - `engine/sandwich/hand_over.rs`: Flushes finished command lists (`>=8`) early to eliminate `1.4–2.9 ms/frame` GPU idle bubbles.
   - Audit `engine/{futex,jobs,joinwake,spins,hotspots}.rs` vs Tequila v0.8.2 and port any missing zero-loss CPU scheduler/lock-contention wins.
2. **From AMER (`crates/larp-gpu/src/`):**
   - `hiwait.rs`: Thread-local `CREATE_WAITABLE_TIMER_HIGH_RESOLUTION` (`400 us` spin tail) for rock-solid `33.33 ms` 30 FPS frame pacing.
   - `corepolicy.rs`: Demotes `"D3D Background Thread*"` to `BELOW_NORMAL` + Win11 EcoQoS while clearing EcoQoS on hot frame/pacer threads (no hard affinity pinning on non-hybrid 8C/16T).
   - `menucap.rs`: Adaptive static menu/map FPS cap (`<150` draws, 10-frame enter hysteresis, 0-frame exit lag) to keep laptop thermals cool.
3. **From Darner (`crates/darner-shader/src/emit/tile_balance.rs`):**
   - Clamp `CS_ShadowTileBalanceRTCost` (`7b2c3c1db2298f44`) loop upper bound to `min(hi, 11)` to prevent runaway 65k-iteration GPU stalls.

### Phase 3 — Series S+ Visual Cleanliness & `BEER + REBLUR`
1. **From Prosecco-Gated (`native/crates/tequila-pc/src/render/raw/reblur.rs` + `native/reblur/`):**
   - Port `BEER + REBLUR` (`Prosecco-Reblur.dll` / NRD v4.18.0) so RT reflections are cleanly denoised at ~200–400 MiB lower VRAM than DLSS Ray Reconstruction.
2. **From Darner (`native/crates/darner-pc/src/` & `shaders/replace/`):**
   - `engine/hair_shadow.rs` + `render/hair.rs` / `strands.rs`: Crisp 1-px DLSS hair strands + sun shadows on hair.
   - Optional toggle for `gi_steady.hlsli` (benchmark against `33.33 ms` budget before enabling by default).

### Phase 4 — Faye Branding & Polish
- Update in-game overlay title/header in `native/crates/tequila-overlay/` to **FAYE** (purple/amber Cowboy Bebop accent, version `0.1.0`) and add compact telemetry line for `SpillGuard` state + DXGI budget/eviction status.
- Keep `settings.ini` and CLI flags minimal and self-documenting.

---

## 5. Verification & Acceptance Criteria (Checked by Verification Agent)

Every phase is verified against:
1. **Build & Tests:** `cargo test` passes across modified crates; `scripts/build-faye.ps1 -Lto thin` produces working `tequila_native.dll`, `tequila-native.exe`, and CLI binary.
2. **VRAM Discipline (Gameplay Log):** Resident local VRAM stays stable without crossing the WDDM cliff (`strayed` / shared eviction `~0 MiB`, no `14 FPS` collapse over 15+ min city driving + combat).
3. **Frame Pacing (Gameplay Log):** `>= 29–30 FPS` average across Light/Normal/Heavy scenes, `<= 33.33 ms` steady pacing, zero `1–5 s` live PSO compile freezes.
4. **Visual Parity (User Confirmation):** 720p→1080p DLSS Quality K, full textures, 100% crowds/traffic/draw distance, RT ON, zero shadow/GI/reflection flicker.
