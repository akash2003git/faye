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

| Phase / Milestone | Commit(s) | Fidelity & Mode | Build & Test Receipts | Live Frames | Avg / Med FPS | `<5.23G` / `5.23–5.85G` / `>5.85G` FPS | Present p99 | CPU Rec | Longs / 10kf | Strayed / Evicted | Honest Engineering Outcome |
| :--- | :--- | :--- | :--- | ---: | :--- | :--- | ---: | ---: | ---: | ---: | :--- |
| **Ref: Tequila v0.8.2 Stock** *(prior log)* | `dc9231d5` *(upstream)* | `720p Quality M/INT8 · Full · 100% · RT ON` | Upstream binary | 29,708 *(~24m)* | 23–28 → **14.4** late | Collapsed at 5.63G | — | `4.4 ms` light | — | **448–576 MiB** | **REFERENCE ANCHOR** — `LARP_PC_VRAM_6GB_OPT` inflated budget to `5,632 MiB`, triggering severe WDDM eviction cliff (`14.4–16.8 FPS`). |
| **Scaffold (`v0.1.0`)** | `44ad212` | Native + CLI only (Tauri/Node/Linux stripped) | 3,199 files copied cleanly from Tequila v0.8.2 | — | — | — | — | — | — | — | **BASE LOCKED** — Clean Git history on `main` + `SPEC.md` parity contract. |
| **Phase 0 + 0b (CLI & Test Harness)** | `77a5890` → `b90a469` | `720p Quality K · Full · 100% · RT ON` | Native `3m54s`, unbundled CLI `66.38 MiB`; **892/892** workspace; RTX 3060 `testgpu` green | — | — | — | — | — | — | — | **VERIFIED PASS** — Caught & fixed 4 Phase 0 bugs (`LARP_UPSCALER_SCALE` float, phantom env vars, unbundled dev CLI, Optimus iGPU test trap). |
| **Phase 1 — Session #1 (Live Baseline)** | `c8874c5` → `f068c7b` | **`720p RAGE TAAU` *(DLSS DLL missing!)* · Full · 100% · RT ON** *(explosive combat, `6,950` avg / `10,885` max draws)* | **200/200** RTX 3060 + **14/14** kill-switch + **6/6** Architect `D3D_DEBUG=1` (**0 complaints**) | **12,989** *(15,628 total, 0 crashes, ~11.1m gp)* | **20.47 / 18.60** *(Light `27.01`, Normal `22.03`, Heavy `19.50`, Extreme `17.52`)* | **`28.40` / `20.82` / `18.04`** | `122.1 ms` avg (`76.0 ms` med) | `20.5–23.5 ms` med | `74.7` *(97 longs)* | `383–479 MiB` *(VRAM `5,856` avg / `6,295` max)* | **HUGE DIAGNOSTIC DISCOVERY (3 Root Causes Exposed)** — Zero crashes & `28.40 FPS` `<5.23G` (`6.5k` draws!), BUT exposed missing `nvngx_dlss.dll` (`0xbad00004` blurry TAAU), `2,262` failed `space` spills (`OTHERS=2 GiB` on 16 GB RAM), and `3,836` evicted PSOs (`46.0 s` reload stutter). |
| **Phase 1b + Phase 2 (Audit Signed Off)** | `655729c` → `d18161e` *(7 atomic commits)* | **`720p Quality K (real DLSS + 0.2 RCAS)` · Full · 100% · RT ON** | Native `3m25s` (`-SkipCli -Stage`); **892/892** workspace + **96/96** RTX 3060 + **8/8** kill-switch + **9/9** Architect `D3D_DEBUG=1` (**0 complaints**); `nvngx_dlss.dll` staged! | *Ready for Live Session #2* | *Pending Session #2* | *Pending Session #2* | *Pending* | *Pending* | *Target: <15* | *Target: <100 MiB* | **VERIFIED PASS (2 minor Phase 2b cleanups queued)** — Fixed all 3 Session #1 root causes (`nvngx_dlss.dll`, `FAYE_SPILL_RAM_FLOOR_MB=512`, `FAYE_PSO_FLOOR=5120` + 60 s drawn PSO protection) + telemetry counters + `hand_over`/`hiwait`/`corepolicy`/`menucap`. Ready for Live Session #2! |
| **Phase 2b + Phase 3 (Visuals & REBLUR)** | *Approved* | `720p Quality K · Full · 100% · REBLUR` | *Pending* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Approved: replace `CreateToolhelp32Snapshot` with `NtGetNextThread` in `corepolicy.rs`, prune `object_va` on `let_go`, port Prosecco-Gated `BEER + REBLUR` (`Prosecco-Reblur.dll` NRD v4.18.0) + Darner `hair_shadow`.* |
| **Phase 4 (Faye Branding)** | *Pending* | `720p Quality K · Full · 100% · REBLUR` | *Pending* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned: FAYE purple/amber overlay branding + live SpillGuard/DXGI telemetry.* |

---

## 2. Honest Engineering Scorecard

### Verified Wins
- **Zero-GUI Native + CLI Scaffold (`44ad212`) & Unbundled Tiger Lake-H Dev Loop (`0189d66`):** Zero Tauri/WebView2/Node overhead; fast `-SkipCli -Stage` native iteration (`3m25s` incremental native builds).
- **Live RTX 3060 `TEQUILA_D3D_DEBUG=1` Hardware Test Harness (`b90a469`):** All Phase 1 & Phase 2 GPU tests verified directly on RTX 3060 with **`0` D3D12 Debug Layer complaints**.
- **Phase 1 Session #1 Stability & Below-Budget Speed (`f068c7b`):** `15,628` total frames (`12,989` gameplay, `0` crashes) through extreme `10,885`-draw combat; **`28.40 FPS`** `< 5.23 GiB` at `6,539` avg draws; CPU recording `20.5–23.5 ms` median; `files_card` `93.5%` dense; `FAYE_VRAM_RESERVE` locked `2,725 MiB`.
- **Phase 1b All 3 Live Session #1 Bottlenecks Closed (`655729c` → `fff5738`):**
  - Auto-staged `dist\faye\dlss\nvngx_dlss.dll` (`58.96 MB`) & `nvngx_dlssd.dll` (`48.34 MB`) + `LARP_DLSS_PATH` + `LARP_SHARPENING=0.2` (eliminating Session #1's `0xbad00004` console-TAAU fallback blur!).
  - Split physical RAM vs commit check in `limit::ordinary_has_for` (`FAYE_SPILL_RAM_FLOOR_MB=512` when pagefile `>= 4 GiB`), unblocking `space` L0 spills on 16 GB RAM hosts.
  - Added `FAYE_PSO_FLOOR=5120` + `DRAWN_STAYS=1800` (60 s drawn PSO protection) in `render/pipelines.rs` to eliminate the `3,836`-PSO combat eviction storm (`46.0 s` stutter).
  - Wired live telemetry counters (`space.recycled`, `textures.rtds_residency`, `views.zombie_reaped`) and closed Phase 1 audit items `P1-A` (`dedicated == 0` guard) and `P1-B` (`Tex::console_va`).
- **Phase 2 Pacing & Thermal Isolation (`0f7007f` → `d18161e`):**
  - Added `FAYE_HIGH_RES_TIMER` (`pace::sleep_until`, `400 us` spin tail), `FAYE_MENU_FPS_CAP=30` (`<150`-draw 10-frame hysteresis / 0-frame exit lag), `FAYE_CORE_POLICY` (D3D background thread EcoQoS + hot frame thread EcoQoS clear), and `FAYE_HAND_OVER` (with safe auto-skip when 4-way lighting `split` is active).

### Caught & Fixed / Queued During Verification (Honest Audit Trail)
- **Phase 0 Bugs P0-1 through P0-4 — ALL FIXED (`0189d66`, `b90a469`).**
- **Phase 1 Audit Items P1-A & P1-B + Session #1 Bugs S1-1 through S1-4 — ALL FIXED (`655729c` → `fff5738`).**
- **Phase 2 Audit Findings (`P2-A`, `P2-B`, `P2-Note`) — Honest Record & Phase 2b Queue:**
  - **Item P2-A (`engine/corepolicy.rs:150`):** Uses `CreateToolhelp32Snapshot(TH32CS_SNAPTHREAD, 0)` every 30 s, which takes a system-wide Windows kernel thread lock (Tequila's `placement.rs` specifically replaced this with `NtGetNextThread` to avoid `140–340 ms` stalls). *(Queued for Phase 2b: swap to process-local `NtGetNextThread`.)*
  - **Item P2-B (`render/textures.rs:1194,1885`):** `object_va` inserts on `made_at` but never removes on `let_go`/`released`, risking stale VA reuse if a freed `object` pointer is reallocated without `made_at`. *(Queued for Phase 2b: 2-line `object_va.remove(&object)` in `let_go`/`released` + copy into `t.console_va` in `of()`.)*
  - **Honest Note (`engine/hand_over.rs:102`):** `hand_over` safely skips itself when `engine::split::active()` is true (which is always true on 8C/16T i7-11800H where 4-way lighting split runs and GPU idle bubbles are already `0.15 ms`). Keeps zero crash risk and still serves as a clean fallback if lighting split is ever disabled.

### Reverted / Rejected Ideas
- **No duplicate re-ports:** Verified `meshtrim.rs`, `spins.rs`, `hotspots.rs` (byte-identical to J-BOX `v2.3.0`), `jobs.rs`/`joinwake.rs` (newer in Tequila `v0.8.2`), and `tile_balance.rs` (newer in Tequila `v0.8.2`, already clamping `7b2c3c1db2298f44`).

---

## 3. Detailed Phase & Session Receipts

### Phase 1b & Phase 2 Code/Test Receipts (`655729c` → `d18161e`, 2026-12-29)
- **7 atomic commits verified clean** (zero `ARCHITECT_NOTES.md`/`DEV_HANDOFF.md`/`PROGRESS.md` pollution):
  - `655729c` `fix(scripts): auto-stage DLSS DLLs (S1-1) and set RCAS sharpening 0.2 + Phase 1b defaults`
  - `3aca9d5` `fix(render): add FAYE_SPILL_RAM_FLOOR_MB (512 MiB) to unblock space L0 spills on 16 GB RAM (S1-2)`
  - `b56e69f` `fix(render): add FAYE_PSO_FLOOR (5120) and 60s drawn PSO protection to eliminate combat PSO thrash (S1-3)`
  - `fff5738` `feat(render): add Phase 1 telemetry counters (S1-4), vram_reserve init guard (P1-A), and Tex console_va (P1-B)`
  - `0f7007f` `feat(engine): port J-BOX hand_over (FAYE_HAND_OVER) and AMER D3D EcoQoS isolation (FAYE_CORE_POLICY)`
  - `c52e781` `feat(render): wire FAYE_HIGH_RES_TIMER (400 us spin tail) and AMER adaptive menu FPS cap (FAYE_MENU_FPS_CAP)`
  - `d18161e` `feat(scripts): wire Phase 2 defaults in faye.ps1`
- **Independent Architect Re-Verification (RTX 3060 Laptop GPU, `TEQUILA_D3D_DEBUG=1`):**
  - `scripts/faye.ps1 config` -> verified `LARP_DLSS_PATH=...\dist\faye\dlss`, `LARP_SHARPENING=0.2`, all Phase 1b + Phase 2 env defaults, and `dist\faye\dlss\nvngx_dlss.dll` (`58,956,912` B) + `nvngx_dlssd.dll` (`48,343,664` B) present on disk.
  - `cargo test --locked -p tequila-pc --lib` (9 targeted Phase 1b+2 tests on RTX 3060 with `TEQUILA_D3D_DEBUG=1`) -> **9/9 PASS in 1.54 s, 0 D3D12 Debug Layer complaints** (on top of Dev's `892/892` workspace + `96/96` RTX 3060 + `8/8` kill-switch parity runs).

### Live Gameplay Session #1 — Faye Phase 1 (`f068c7b`, 2026-12-29)
- **Log:** `C:\Users\Akash Tayade\AppData\Local\faye\logs\faye-20261229-134542-native.log` (`15,628` total / `12,989` gameplay frames, `~11.1 min`, `0` crashes, `0` panics, `avg 6,950` / `max 10,885` draws/frame).
- **Upscaler Actual:** Fallback RAGE TAAU (`0xbad00004` missing `nvngx_dlss.dll`).
- **FPS by VRAM Band:** `< 5.23 GiB`: **`28.40 FPS`** (`47.3 ms` p99, `6,539` draws) · `5.23–5.85 GiB`: `20.82 FPS` · `> 5.85 GiB`: `18.04 FPS`.
- **Key Bottlenecks Exposed:** `space` = `2,066 MiB` local (`2,262` spill fallbacks, `0 MiB` spilled), `pipelines` = `3,836` evicted (`46.0 s` reload wait), missing `nvngx_dlss.dll`.

---

## 4. Safe Runtime Kill-Switches

| Phase | Environment Variable | Default | Effect When Overridden | Module |
| :--- | :--- | :--- | :--- | :--- |
| **Phase 0** | `LARP_PC_VRAM_6GB_OPT` | `0` | `1` re-enables stock Tequila `5,632 MiB` budget inflation *(only when `LARP_PC_SPILL_TRIM=0`)* | `render/limit.rs` |
| **Phase 0** | `LARP_PC_STATIC_ANISO` | `1` | `0` disables `16x` static program sampler anisotropy | `render/samplers.rs` |
| **Phase 0** | `LARP_CSM_NO_HALFRES` | `1` | `0` allows stock engine half-res CSM sun shadow fallback | `engine/csm_tuning.rs` |
| **Phase 0** | `LARP_RT_STEADY_OBJECTS` | `1` | `0` disables 15% RT reflection visibility hysteresis | `engine/steady_reflections.rs` |
| **Phase 1** | `LARP_RESIDENCY_PRIORITY` | `1` | `0` disables all 5-tier WDDM residency hints (`MAXIMUM`/`HIGH`/`LOW`/`MINIMUM`) | `render/card.rs` |
| **Phase 1** | `LARP_PC_SPILL_TRIM` | `1` | `0` disables closed-loop physical-VRAM `SpillGuard` and restores legacy `0 ms` `TRIM_EARLY` + `SIX_ROOM` | `render/card.rs`, `render/limit.rs` |
| **Phase 1** | `FAYE_VRAM_RESERVE` | `1` | `0` disables `IDXGIAdapter3::SetVideoMemoryReservation` (`< 10 GiB` cards) | `render/card.rs` |
| **Phase 1** | `LARP_COLD_RTDS_DEMOTE` | `1` | `0` disables over-budget cold RT/DS `HIGH -> MINIMUM` (`600f`/`300f`) demotion | `render/textures.rs` |
| **Phase 1** | `FAYE_STALE_RT_DEMOTE` | `1` | `0` disables proactive boot-orphan / overwritten-VA RT `MINIMUM` demotion | `render/textures.rs` |
| **Phase 1** | `LARP_PC_ADAPTIVE_PACE` | `1` | `0` restores `32 MiB` over-budget `files_card` heaps and allows `CreateHeap` on `Move::Fragment` | `render/files_card.rs` |
| **Phase 1** | `LARP_PC_FILES_ASYNC_DROP` | `1` | `0` disables `Reaper` async COM drop offload for `files_card` heaps/chunks | `render/files_card.rs` |
| **Phase 1** | `FAYE_TEXTURE_HEAP_MB` | unset (`16` over / `32` under) | `8` \| `16` \| `32`: overrides `files_card` kind-1 heap granularity for A/B testing | `render/files_card.rs` |
| **Phase 1** | `LARP_REAP_ZOMBIE_VIEWS` | `1` | `0` disables zero-lock atomic zombie `Keep::Ours(Arc<Tex>)` view reaper | `render/views.rs` |
| **Phase 1** | `FAYE_STEADY_AREAS` | `1` | `0` disables `steady_areas` script viewpoint hold (alongside `LARP_STEADY_AREAS`) | `engine/steady_areas.rs` |
| **Phase 1** | `FAYE_RAM_TRIM` | `1` | `0` disables `system::trim` working-set DXCache trimmer regardless of `LARP_RAM_TRIM` | `system/trim.rs` |
| **Phase 1b** | `FAYE_SPILL_RAM_FLOOR_MB` | `512` *(when pagefile >= 4 GiB)* | `0` or `2048`: reverts `ordinary_has` physical floor to stock `2 GiB` | `render/limit.rs` |
| **Phase 1b** | `FAYE_PSO_FLOOR` | `5120` | `0`: reverts low-RAM PSO cap to stock `4096` and `STAYS=60` eviction | `render/pipelines.rs` |
| **Phase 2** | `FAYE_HAND_OVER` | `1` | `0`: disables early command-list row flushing *(auto-skips when 4-way lighting split is active)* | `engine/hand_over.rs` |
| **Phase 2** | `FAYE_HIGH_RES_TIMER` | `1` | `0`: disables `CREATE_WAITABLE_TIMER_HIGH_RESOLUTION` (`400 us` spin tail) | `render/pace.rs` |
| **Phase 2** | `FAYE_CORE_POLICY` | `1` | `0`: disables D3D background thread EcoQoS/`BELOW_NORMAL` isolation & frame EcoQoS clear | `engine/corepolicy.rs` |
| **Phase 2** | `FAYE_MENU_FPS_CAP` | `30` | `0` / `off`: disables static `<150`-draw menu/map FPS cap; `15..240` sets custom cap | `render/menucap.rs` |
