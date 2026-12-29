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
| **Phase 0 (Baseline & CLI)** | `77a5890`, `2b97181` | `720p Quality K · Full · 100% · RT ON` | Native `3m54s`, CLI `5m24s` (cold thin LTO, `tigerlake`); **892/892** non-`tequila-pc` tests PASS; ~60 GPU tests failed on Intel UHD iGPU #0 | — | — | — | — | — | — | **CONDITIONAL PASS (4 audit bugs caught)** — Caught `LARP_UPSCALER_SCALE` string bug, phantom env vars, bundled DLL overwrite trap, and Optimus iGPU #0 test selection. |
| **Phase 0b (CLI & RTX 3060 Test Fixes)** | `0189d66`, `b90a469` | `720p Quality K · Full · 100% · RT ON` | Unbundled dev CLI (`66.38 MiB`); `testgpu.rs` flipped GPU tests to RTX 3060 (`TEQUILA_D3D_DEBUG=1`, **0 complaints**) | — | — | — | — | — | — | **VERIFIED PASS** — All 4 Phase 0 bugs closed cleanly; timestamped `%LOCALAPPDATA%\faye\logs\` archiving + Series S parity guards live. |
| **Phase 1 (6 GB VRAM Survival)** | `c8874c5` → `f068c7b` *(7 atomic commits)* | `720p Quality K · Full · 100% · RT ON` | `build-faye.ps1 -Lto thin -Stage`: `5m54s` (`native 3m50s`, CLI `2m04s`); **892/892** non-`tequila-pc` + **200/200** RTX 3060 `tequila-pc` tests + **14/14** kill-switch parity + **6/6** independent Architect RTX 3060 `TEQUILA_D3D_DEBUG=1` tests (**0 complaints**) | *Ready for live Session #1* | *Pending live run* | *Pending live run* | *Pending* | *Pending* | *Target: 0 MiB* | **VERIFIED PASS (2 minor hardening items queued for Phase 1b)** — Full Prosecco-Gated 5-tier residency + physical-VRAM `SpillGuard` + `gone` heap recycling + `1904 MiB` `SECOND` + `16/8 MiB` file heaps + atomic zombie reaper + AMER WDDM reservation + unified Darner boot-orphan RT demotion. Ready for first live gameplay run or Phase 2. |
| **Phase 2 (Zero-Loss GPU/CPU/Pacing)** | *Approved* | `720p Quality K · Full · 100% · RT ON` | *Pending* | *Planned* | *Target: 30.0 lock* | *Planned* | *Target: <=33.3 ms* | *Planned* | *Target: 0 MiB* | *Approved: 2 Phase 1b hardening fixes + J-BOX `sandwich/hand_over` + AMER `hiwait`/`corepolicy`/`menucap` (deduplicated against Tequila v0.8.2).* |
| **Phase 3 (Series S+ Visuals & REBLUR)** | *Pending* | `720p Quality K · Full · 100% · REBLUR` | *Pending* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Target: 0 MiB* | *Planned: Prosecco-Gated `BEER + REBLUR` (NRD v4.18.0) + Darner `hair_shadow` / `strands` + benchmarked `gi_steady` toggle.* |
| **Phase 4 (Faye Branding & Polish)** | *Pending* | `720p Quality K · Full · 100% · REBLUR` | *Pending* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Target: 0 MiB* | *Planned: FAYE overlay branding (purple/amber) + SpillGuard/DXGI telemetry line.* |

---

## 2. Honest Engineering Scorecard

### Verified Wins
- **Zero-GUI Native + CLI Scaffold (`44ad212`):** Stripped Tauri v2, WebView2, Node.js/pnpm, Linux packaging, and Discord RPC cleanly while retaining full `render.pack` generation (`apps/larp --features native-pack`) and `native/` runtime.
- **Native Tiger Lake-H Toolchain & Unbundled Dev Loop (`2b97181`, `0189d66`):** `rustc 1.98.1` compiles natively with `-C target-cpu=tigerlake` + Windows SDK `10.0.26100.0` `dxc.exe` + SHA-256-pinned Agility SDK `1.620.2`. Dev CLI builds unbundled (`66.38 MiB`) so `-SkipCli -Stage` native rebuilds take effect immediately in `dist\faye\`.
- **Live RTX 3060 `TEQUILA_D3D_DEBUG=1` Hardware Test Harness (`b90a469`):** Fixed Optimus adapter #0 trap via `IDXGIFactory6::EnumAdapterByGpuPreference(HIGH_PERFORMANCE)`; **200/200** RTX 3060 `tequila-pc` tests + **14/14** kill-switch parity tests + **892/892** workspace tests pass with **`0` D3D12 Debug Layer complaints**.
- **Complete Phase 1 6 GB VRAM Survival Stack (`c8874c5` → `f068c7b`):**
  - **5-tier WDDM residency hierarchy** (`MAXIMUM` BVH/arena, `HIGH` committed RT/DS & active `space` heaps, `NORMAL` placed/DLSS, `LOW` streamed `files_card` heaps, `MINIMUM` cold & boot-orphan RT/DS).
  - **Closed-loop physical-VRAM `SpillGuard`** (`base = 5,994 MiB`, `KEPT_SHORT = 1.5 s`, frame-time EMA strain detection, non-blocking `try_lock()` multi-pool trim across `files_card` + `space`, cleanly reconciled with `limit::six_for()` so `SIX_ROOM` never fights `SpillGuard`).
  - **AMER WDDM Local VRAM Reservation (`FAYE_VRAM_RESERVE`):** `SetVideoMemoryReservation` with `16 MiB` safety margin, `32 MiB` hysteresis, 1 s poll (`< 10 GiB` cards).
  - **Zero-churn Heap Recycling & Low-VA Headroom:** `space.rs` preserves Tequila v0.8.2's `1 MiB` dealt heaps + `Reaper` + `Placement` while recycling fence-retired `gone` heaps in-place (30/burst recycled in tests, `0` `CreateHeap` calls) and expanding `SECOND` to `1,904 MiB`; `files_card.rs` recycles graves before `fill()`, drops to `16 MiB` over-budget heaps (optional `8 MiB` via `FAYE_TEXTURE_HEAP_MB`), and avoids `CreateHeap` on `Move::Fragment`.
  - **Zero-Lock Atomic Zombie View Reaper (`views.rs`):** Matches `empty_slots_of`'s exact lock order (`places.making` -> `keeps` shard -> drop -> `turn`/`null` -> `tell_borrowers` outside lock), ~1 ns idle fast path.
  - **Unified Cold + Boot-Orphan RT Demotion (`textures.rs`):** Unified Prosecco-Gated's `600f`/`300f` over-budget cold RT/DS demotion and Darner's `1200f` duplicate boot RT demotion onto one `residency_low` + `2x` repromote hysteresis state machine (zero double-demotion).

### Caught & Fixed / Queued During Verification (Honest Audit Trail)
- **Phase 0 Bugs P0-1 through P0-4 — ALL FIXED in `0189d66` & `b90a469`:**
  - `LARP_UPSCALER_SCALE` fixed to numeric `'0.6667'` / `'0.58'`; phantom `LARP_DLSS_INT8` / `LARP_SHADER_CACHE_MAX_MB` removed; `nvprofile` subcommand + timestamped `%LOCALAPPDATA%\faye\logs\` archiving + Series S parity guards added; unbundled dev CLI (`-BundleNative:$false` in `thin` LTO); Optimus `testgpu.rs` switched to RTX 3060.
- **Phase 1 Minor Hardening Items Caught in Architect Audit (Non-blocking, queued for Phase 1b at start of Phase 2):**
  - **Item P1-A (`render/card.rs:533`):** `vram_reserve_tick()` checks `physical_vram_bytes()` inside `if !st.logged_init` and sets `st.stopped = true` if `0`. If `look()` were ever called before `CARD` init, reservation would stop permanently. *(2-line fix: `if dedicated == 0 { return; }` before setting `logged_init`/`stopped`.)*
  - **Item P1-B (`render/textures.rs:2240`):** `demote_stale_boot_rtds` reconstructs console VAs from `self.targets`, which overwrites the previous object on exact-same-address reuse (`made_at`), so exact-same-VA overwrites get `at = 0` and miss `over(l)` (duplicate frame-sized boot RTs still work via `picture(l)`). *(5-line fix: store `console_va: AtomicU64` directly on `Tex` in `made_at` / `of`.)*

### Reverted / Rejected Ideas
- **Skipped duplicate J-BOX `steady_areas.rs` / `trim.rs` re-ports (`f068c7b`):** Verified Tequila v0.8.2 already carries byte-identical `steady_areas.rs` and newer `system/trim.rs`; wired clean `FAYE_STEADY_AREAS` / `FAYE_RAM_TRIM` kill-switches instead of duplicating code.
- **Skipped duplicate `meshtrim.rs` / `tile_balance.rs` re-ports (Phase 2 pre-check):** Verified Tequila v0.8.2 already ships both files; Phase 2 will diff them against J-BOX/Darner rather than blind-copying.

---

## 3. Detailed Phase Verification Receipts

### Phase 0b & Phase 1 (`0189d66` → `f068c7b`) — Audited & Signed Off 2026-12-29
- **Commits Verified (9 atomic commits, clean working tree):**
  - `0189d66` `fix(scripts): fix upscaler scale, visual parity guards, logging, and unbundled dev CLI`
  - `b90a469` `fix(test): prefer high-performance discrete GPU in testgpu for Optimus laptops`
  - `c8874c5` `feat(render): add lock-free frame-time EMA, 5-tier WDDM residency, SpillGuard, and limit reconciliation`
  - `28de942` `feat(render): add AMER WDDM local VRAM reservation (FAYE_VRAM_RESERVE)`
  - `0bbf494` `feat(render): wire HIGH RT/DS residency, cold RT/DS + boot-orphan demotion, and retained_after_retire`
  - `5f2c847` `feat(render): wire files_card LOW priority, 16/8 MiB over-budget heaps, grave recycling, and SpillGuard trim_empties`
  - `bce75b6` `feat(render): port space.rs gone-heap recycling, 1904 MiB SECOND ladder, and SpillGuard trim_empties`
  - `1b27c82` `feat(render): port zero-lock atomic zombie view reaper watch (LARP_REAP_ZOMBIE_VIEWS)`
  - `f068c7b` `feat(system): wire FAYE_STEADY_AREAS, FAYE_RAM_TRIM, and Phase 1 defaults in faye.ps1`
- **Independent Architect Re-Verification (RTX 3060 Laptop GPU, `TEQUILA_D3D_DEBUG=1`):**
  - `scripts/faye.ps1 config` -> resolved `dist\faye\tequila.exe` (`TEQUILA-BUILD-ID:f068c7b7515a-20261229070502;`, `mimalloc: purge_delay=10 ms`, `game_dir` OK).
  - `scripts/faye.ps1 play -DryRun` -> verified timestamped `%LOCALAPPDATA%\faye\logs\faye-YYYYMMDD-HHMMSS.log` and `--execute --console series-s`.
  - `cargo test --locked -p tequila-pc --lib -- spill_guard_and_kept_short wddm_vram_reservation cold_rtds_and_stale_boot over_budget_heap_cap second_ladder_starts_at_1904 zombie_reaper_zero_lock` -> **6/6 PASS in 2.30s, 0 D3D12 Debug Layer complaints**.
- **Staged Binaries (`dist\faye\`):**
  - `tequila.exe` (`66.38 MiB`, unbundled), `native\tequila_native.dll` (`29.63 MiB`), `native\tequila-native.exe` (`0.32 MiB`), `D3D12\D3D12Core.dll` + `native\D3D12\D3D12Core.dll` (`4.65 MiB`, Agility SDK `1.620.2`).

---

## 4. Safe Runtime Kill-Switches

Every feature added in Faye exposes an independent environment-variable kill-switch for instant A/B testing and bisection:

| Phase | Environment Variable | Default | Effect When Overridden | Module |
| :--- | :--- | :--- | :--- | :--- |
| **Phase 0** | `LARP_PC_VRAM_6GB_OPT` | `0` | `1` re-enables stock Tequila `5,632 MiB` budget inflation *(only active when `LARP_PC_SPILL_TRIM=0`)* | `render/limit.rs` |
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
