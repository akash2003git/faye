# FAYE — Engineering Progress & Proof-of-Work Ledger

> **Hardware Anchor (Every Build, Test & Benchmark):**
> - **CPU:** Intel Core i7-11800H (8C / 16T Tiger Lake-H, non-hybrid, AVX2, `-C target-cpu=tigerlake`)
> - **RAM:** 16 GB DDR4-3200 dual-channel + 66 GB pagefile
> - **GPU:** NVIDIA GeForce RTX 3060 Laptop GPU (Ampere SM 8.6, **5,994 MiB** physical VRAM / **5,226 MiB** Windows DXGI budget, **ReBAR ON**, Driver `621.47`)
> - **OS / Runtime:** Windows 11 Build `26300`, Agility SDK `1.620.2` (`SHA-256: 70A6D47D...3AEAA0`)
> - **Visual Parity Anchor:** `1920x1080` SDR, **Xbox Series S 1:1** (`1280x720 -> 1080p` DLSS Quality Preset `K`, `texture_detail=full`, `100%` draw distance / crowds / traffic, Ray Tracing ON, `16x` static+dynamic AF, zero shadow/GI flicker, **30 FPS target**)

> **Honest Logging Rule:** Every build timing, test receipt, code-review bug caught, kill-switch, live session frame count, win, and regression is recorded verbatim here as proof of work over time (modeled after Prosecco-Gated's honest progression ledger).

---

## 1. Phase-by-Phase Progression Table

| Phase / Milestone | Commit(s) | Fidelity & Mode | Build & Unit Test Receipts | Live Frames | Avg / Med / 1% Low FPS | `>5.23 GiB` / `>5.85 GiB` FPS | Present p99 | CPU Rec | Strayed / Evicted | Honest Engineering Outcome |
| :--- | :--- | :--- | :--- | ---: | :--- | :--- | ---: | ---: | ---: | :--- |
| **Ref: Tequila v0.8.2 Stock** *(prior log)* | `dc9231d5` *(upstream)* | `720p Quality K · Full · 100% · RT ON` | Upstream binary | — | ~28–30 pre-cliff → **14.4 FPS** post-cliff | Evicted at 5.63 GiB | — | `4.4 ms` light | **576 MiB** WDDM evict | **REFERENCE ANCHOR** — Best CPU/shader/visual base, but `LARP_PC_VRAM_6GB_OPT` overshoots `5,226 MiB` DXGI budget and triggers WDDM eviction cliff. |
| **Scaffold (`v0.1.0`)** | `44ad212` | Native + CLI only (Tauri/Node/Linux stripped) | 3,199 files copied cleanly from Tequila v0.8.2 | — | — | — | — | — | — | **BASE LOCKED** — Clean Git history on `main` + `SPEC.md` parity contract. |
| **Phase 0 (Baseline & CLI)** | `77a5890`, `2b97181` | `720p Quality K · Full · 100% · RT ON` | Native `3m54s`, CLI `5m24s` (cold thin LTO, `tigerlake`); **892/892** non-`tequila-pc` tests PASS; ~60 GPU tests failed on Intel UHD iGPU #0 | *Pending first live run* | — | — | — | — | — | **CONDITIONAL PASS (4 review bugs caught)** — Clean `tigerlake` build & `77a5890` test fix, but Architect audit caught: (1) `LARP_UPSCALER_SCALE="quality"` rejected by float parser, (2) phantom `LARP_DLSS_INT8` / `LARP_SHADER_CACHE_MAX_MB` vars, (3) bundled `tequila.exe` would overwrite `-SkipCli` native DLLs, (4) `testgpu.rs` hit iGPU #0 instead of RTX 3060. |
| **Phase 0b (CLI & Test Harness Fixes)** | *Pending* | `720p Quality K · Full · 100% · RT ON` | *Pending* | — | — | — | — | — | — | *In queue — fixes all 4 Phase 0 audit bugs + timestamped session logs + RTX 3060 D3D12 test targeting.* |
| **Phase 1 (6 GB VRAM Survival)** | *Pending* | `720p Quality K · Full · 100% · RT ON` | *Pending* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Target: 0 MiB* | *Approved after Phase 0b: Prosecco-Gated 5-tier WDDM residency + SpillGuard + gone-heap recycling + async COM drops + AMER VRAM reservation + Darner stale RT demotion + J-BOX steady_areas/trim.* |
| **Phase 2 (Zero-Loss GPU/CPU/Pacing)** | *Pending* | `720p Quality K · Full · 100% · RT ON` | *Pending* | *Planned* | *Target: 30.0 lock* | *Planned* | *Target: <=33.3 ms* | *Planned* | *Target: 0 MiB* | *Planned: J-BOX `meshtrim` + `hand_over` + CPU scheduler audit + AMER `hiwait` 400 us pacer + `corepolicy` + `menucap` + Darner `tile_balance`.* |
| **Phase 3 (Series S+ Visuals & REBLUR)** | *Pending* | `720p Quality K · Full · 100% · REBLUR` | *Pending* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Target: 0 MiB* | *Planned: Prosecco-Gated `BEER + REBLUR` (NRD v4.18.0) + Darner `hair_shadow` / `strands` + benchmarked `gi_steady` toggle.* |
| **Phase 4 (Faye Branding & Polish)** | *Pending* | `720p Quality K · Full · 100% · REBLUR` | *Pending* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Target: 0 MiB* | *Planned: FAYE overlay branding (purple/amber) + SpillGuard/DXGI telemetry line.* |

---

## 2. Honest Engineering Scorecard

### Verified Wins
- **Zero-GUI Native + CLI Scaffold (`44ad212`):** Stripped Tauri v2, WebView2, Node.js/pnpm, Linux packaging, and Discord RPC cleanly while retaining full `render.pack` generation (`apps/larp --features native-pack`) and `native/` runtime.
- **Native Tiger Lake-H Toolchain Verified (`2b97181`):** `rustc 1.98.1` compiles natively with `-C target-cpu=tigerlake` + Windows SDK `10.0.26100.0` `dxc.exe` + verified Agility SDK `1.620.2` (`SHA-256` pinned) in `3m54s` (`native/`) and `5m24s` (CLI) cold thin-LTO builds.
- **Clean Non-GPU Test Baseline (`77a5890`):** Removed stale `the_launchers_presets_count_in_full` test (referenced stripped Tauri launcher); **892/892** unit tests across `larp-*`, `tequila-input`, `tequila-overlay`, and `tequila-sound` pass (`0` failures).

### Caught & Queued for Fix During Verification (Honest Audit Trail)
- **Bug P0-1 (`scripts/faye.ps1:80,87`):** Passed strings `'quality'`/`'balanced'` to `LARP_UPSCALER_SCALE`, but `native/crates/tequila-pc/src/settings/mod.rs:179` (`Target::UpscalerScale`) only parses numeric floats `0.33..=1.0` — silently falling back to `settings.ini`. *(Fix in Phase 0b: `'0.6667'` / `'0.58'`.)*
- **Bug P0-2 (`scripts/faye.ps1:90,99`):** Set two phantom env vars (`LARP_DLSS_INT8`, `LARP_SHADER_CACHE_MAX_MB`) that do not exist in Tequila's Rust codebase, and omitted `nvprofile` subcommand (`crates/larp-gpu/src/nvprofile.rs` actually configures the 2048 MiB shader heap + 16 GiB isolated DXCache). *(Fix in Phase 0b.)*
- **Bug P0-3 (`scripts/build-faye.ps1:242` vs `apps/larp/src/native/parts.rs:47`):** Embedding `TEQUILA_NATIVE_DIR` into dev `tequila.exe` causes `tequila.exe` to silently overwrite `native\tequila_native.dll` on launch, breaking `-SkipCli` fast iteration during Phases 1–3! *(Fix in Phase 0b: unbundled `tequila.exe` in `-Lto thin` dev mode; bundled in `-Lto fat` release mode.)*
- **Bug P0-4 (`native/crates/tequila-pc/src/render/testgpu.rs:53`):** `D3D12CreateDevice(None, ...)` selected Optimus adapter #0 (Intel UHD Graphics iGPU), failing ~60 GPU unit tests. *(Fix in Phase 0b: select `DXGI_GPU_PREFERENCE_HIGH_PERFORMANCE` adapter in `#[cfg(test)]` so all D3D12 + `TEQUILA_D3D_DEBUG=1` tests verify directly on the RTX 3060 Laptop GPU.)*

### Reverted / Rejected Ideas
- *(None yet — every reverted or backfired experiment will be documented honestly here with root cause.)*

---

## 3. Detailed Phase Verification Receipts

### Phase 0 — Baseline Build & Minimal CLI (`77a5890`, `2b97181`) — Audited 2026-12-29
- **Commits Verified:**
  - `77a5890` — `fix(native): remove stale Tauri launcher preset test from tequila-pc` (`native/crates/tequila-pc/src/settings/mod.rs`, `-53/+2`) — **CLEAN**.
  - `2b97181` — `feat(scripts): add Faye build-faye.ps1 and minimal faye.ps1 CLI runner` (`scripts/build-faye.ps1`, `scripts/faye.ps1`) — **NEEDS PHASE 0b FIXES** (Bugs P0-1 through P0-4 above).
- **Binary Artifacts Produced:**
  - `target/native/x86_64-pc-windows-msvc/release/tequila_native.dll` (`29.60 MiB`)
  - `target/native/x86_64-pc-windows-msvc/release/tequila-native.exe` (`0.31 MiB`)
  - `target/x86_64-pc-windows-msvc/release/tequila.exe` (`79.53 MiB`)
- **Working Tree Hygiene:** Clean (`ARCHITECT_NOTES.md`, `DEV_HANDOFF.md` kept untracked as instructed).

---

## 4. Safe Runtime Kill-Switches

Every feature added in Faye must expose an independent environment-variable kill-switch for instant A/B testing and bisection:

| Phase | Environment Variable | Default | Effect When Overridden |
| :--- | :--- | :--- | :--- |
| **Phase 0** | `LARP_PC_VRAM_6GB_OPT` | `0` *(until Phase 1)* | `1` re-enables stock Tequila `5,632 MiB` budget inflation |
| **Phase 0** | `LARP_PC_STATIC_ANISO` | `1` | `0` disables `16x` static program sampler anisotropy |
| **Phase 0** | `LARP_CSM_NO_HALFRES` | `1` | `0` allows stock engine half-res CSM sun shadow fallback |
| **Phase 0** | `LARP_RT_STEADY_OBJECTS` | `1` | `0` disables 15% RT reflection visibility hysteresis |
| **Phase 1** | *To be populated upon Phase 1 verification (`LARP_RESIDENCY_PRIORITY`, `LARP_PC_SPILL_TRIM`, `LARP_PC_ADAPTIVE_PACE`, `LARP_PC_FILES_ASYNC_DROP`, `LARP_PC_TEX_ASYNC_DROP`, `LARP_COLD_RTDS_DEMOTE`, `LARP_REAP_ZOMBIE_VIEWS`, `FAYE_VRAM_RESERVE`, `FAYE_STALE_RT_DEMOTE`, `FAYE_TEXTURE_HEAP_MB`, `FAYE_STEADY_AREAS`, `FAYE_RAM_TRIM`)* | — | — |
