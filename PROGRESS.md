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
| **Phase 1 — Session #1 (Live Baseline)** | `c8874c5` → `f068c7b` | **`720p RAGE TAAU` *(DLSS DLL missing!)* · Full · 100% · RT ON** *(explosive police combat, `6,950` avg / `10,885` max draws)* | **200/200** RTX 3060 tests + **14/14** kill-switch + **6/6** Architect `D3D_DEBUG=1` (**0 complaints**) | **12,989** *(15,628 total, 0 crashes, ~11.1m gp)* | **20.47 / 18.60** *(Light: `27.01`, Normal: `22.03`, Heavy: `19.50`, Extreme: `17.52`)* | **`28.40` / `20.82` / `18.04`** | `122.1 ms` avg (`76.0 ms` med) | `20.5–23.5 ms` med | `74.7` *(97 longs)* | `383–479 MiB` *(VRAM `5,856` avg / `6,295` max)* | **HUGE DIAGNOSTIC DISCOVERY (3 Root Causes Exposed)** — Zero crashes & `28.40 FPS` `<5.23G` (`6.5k` draws!), BUT exposed: (1) missing `dist\faye\dlss\nvngx_dlss.dll` (`0xbad00004`) forced blurry console TAAU + `+0.000` mip bias, (2) `limit::ordinary_has` (`OTHERS=2 GiB` physical) refused **2,262/2,262** `space` spills (`0 MiB` spilled -> `space` bloated to `2,066 MiB` local VRAM!), (3) `3,836` PSOs evicted & reloaded (`46.0 s` stutter, up to `839 ms` stall). |
| **Phase 1b + Phase 2** | *Approved* | `720p Quality K (real DLSS!) · Full · 100% · RT ON` | *Pending* | *Planned* | *Target: ~28–30* | *Target: <5.23G steady* | *Target: <=40 ms* | *Planned* | *Target: <15* | *Target: <100 MiB* | *Fixes all 3 Session #1 bottlenecks (stage DLSS DLLs, fix 16 GB RAM `space` spill floor, floor PSO cache at 5120) + Phase 1b audit hardening + Phase 2 `hand_over`/`hiwait`/`corepolicy`/`menucap`.* |
| **Phase 3 (Visuals & REBLUR)** | *Pending* | `720p Quality K · Full · 100% · REBLUR` | *Pending* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned: Prosecco-Gated `BEER + REBLUR` (NRD v4.18.0) + Darner `hair_shadow`/`strands`.* |
| **Phase 4 (Faye Branding)** | *Pending* | `720p Quality K · Full · 100% · REBLUR` | *Pending* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned* | *Planned: FAYE purple/amber overlay branding + live SpillGuard/DXGI telemetry.* |

---

## 2. Honest Engineering Scorecard

### Verified Wins
- **Zero-GUI Native + CLI Scaffold (`44ad212`) & Unbundled Tiger Lake-H Dev Loop (`0189d66`):** Zero Tauri/WebView2/Node overhead; fast `-SkipCli -Stage` native iteration.
- **Live RTX 3060 `TEQUILA_D3D_DEBUG=1` Hardware Test Harness (`b90a469`):** **200/200** RTX 3060 `tequila-pc` + **14/14** kill-switch + **892/892** workspace + **6/6** independent Architect GPU tests pass with **`0` D3D12 Debug Layer complaints**.
- **Phase 1 Session #1 Stability & Below-Budget Speed (`f068c7b`, `faye-20261229-134542-native.log`):**
  - **15,628 total frames (`12,989` gameplay frames, `0` crashes, `0` panics)** through extreme explosive police combat (`6,950` avg / `10,885` max draws/frame).
  - **When VRAM stayed `< 5,226 MiB` (even at `6,539` avg draws!), Faye held `28.40 FPS` (`47.3 ms` p99)** — proving the RTX 3060 GPU has the raw throughput once VRAM stays inside budget!
  - **CPU recording stayed `20.5–23.5 ms` median** (plenty of headroom under `33.33 ms`), **driver background threads = `0.0 ms/s`**, `FAYE_VRAM_RESERVE` engaged cleanly (`2,725 / 2,741 MiB`), and `files_card` held **93.5% density** (`872 MiB` total, `57 MiB` free).

### Caught & Fixed / Queued During Verification (Honest Audit Trail)
- **Phase 0 Bugs P0-1 through P0-4 — ALL FIXED in `0189d66` & `b90a469`.**
- **Phase 1 Audit Hardening Items (`P1-A`, `P1-B`) — Queued for Phase 1b:**
  - `P1-A` (`card.rs`): Guard `dedicated == 0` in `vram_reserve_tick()` before setting `logged_init`/`stopped`.
  - `P1-B` (`textures.rs`): Store `console_va: AtomicU64` on `Tex` so `demote_stale_boot_rtds` catches exact-same-VA overwrites too.
- **Session #1 Live Hardware Discoveries (`S1-1` through `S1-4`) — Queued for Phase 1b (Immediate High-Impact Fixes!):**
  - **Bug S1-1 (Blurriness Root Cause — Missing `dlss\nvngx_dlss.dll`):** `dist\faye\dlss\` was never staged (`DLSS: not to be had (Some(bad00004))`), causing silent fallback to blurry console TAAU + `+0.000` sampler mip bias + `LARP_SHARPENING=off`. *(Fix: auto-stage `dlss\nvngx_dlss.dll` + `nvngx_dlssd.dll` in `build-faye.ps1 -Stage` and set default `LARP_SHARPENING=0.2` to match Tequila 0.8.2 RCAS crispness.)*
  - **Bug S1-2 (VRAM Cliff Root Cause — `2,262` Failed `space` Spills on 16 GB RAM):** `limit::ordinary_has` required `ullAvailPhys >= 2 GiB` (`OTHERS = 2 << 30`). On a 16 GB RAM host with 66 GB pagefile, Windows Standby cache keeps `ullAvailPhys` around `1.2–1.9 GiB`, so `limit::room_for_tiles` rejected **all 2,262/2,262** spill attempts (`0 MiB` spilled!), forcing `space` to bloat to **`2,066 MiB` local VRAM (`2,398 MiB` peak)** and causing `383–479 MiB` WDDM eviction (`28.40 → 18–20 FPS`). *(Fix: `FAYE_SPILL_RAM_FLOOR_MB` lowering physical floor to `512 MiB` when `ullAvailPageFile >= 4 GiB` so `space::Placement` actually spills excess buffer tiles out of 6 GB VRAM!)*
  - **Bug S1-3 (46.0 s PSO Reload Stutter — `3,836` Pipelines Evicted):** Under `VRAM Tight`, `pipelines.rs` evicted `3,836` live PSOs from the cache, causing `151–798 ms` reload freezes mid-combat (`46,012 ms` total wait). *(Fix: floor small-VRAM PSO retention at `5120` via `LARP_PC_RENDER_PIPELINES=5120` like Prosecco-Gated Wave D2.6.)*
  - **Item S1-4 (Observability Gap):** Phase 1 counters (`space.recycled_heaps`, `textures.demoted_rtds`/`stale_boot_rtds`, `views.reaped_slots`) were tracked in atomics but not printed in the periodic `hooks.rs` telemetry lines. *(Fix: append them to periodic log lines so every future session proves exact counts.)*

### Reverted / Rejected Ideas
- **Skipped duplicate J-BOX `steady_areas.rs` / `trim.rs` and `meshtrim.rs` / `tile_balance.rs` re-ports:** Verified Tequila v0.8.2 already carries them; only diff-audited / kill-switch-wired.

---

## 3. Detailed Phase & Session Receipts

### Live Gameplay Session #1 — Faye Phase 1 (`f068c7b`, 2026-12-29)
- **Log:** `C:\Users\Akash Tayade\AppData\Local\faye\logs\faye-20261229-134542-native.log` (`4,003` lines, `15,628` total frames, `12,989` gameplay frames across `133` 5-second windows, `0` crashes, `0` panics)
- **Scenario:** City driving followed by prolonged heavy explosive police firefights (`avg 6,950 draws/frame`, `max 10,885 draws/frame`; 72.6% of frames in Heavy/Extreme `6k–10.8k` draw bands).
- **Upscaler Actual:** **Fallback RAGE Console TAAU** (`0.667` scale, `+0.000` mip bias, `0xbad00004` missing `nvngx_dlss.dll`).
- **FPS by VRAM Band (Smoking Gun Proof):**
  - `< 5.23 GiB`: `710 f` (`5.5%`), **`28.40 FPS` avg**, `47.3 ms` p99 (`6,539` avg draws)
  - `5.23–5.85 GiB`: `8,699 f` (`67.0%`), **`20.82 FPS` avg**, `140.5 ms` p99 (`6,839` avg draws)
  - `> 5.85 GiB`: `3,580 f` (`27.6%`), **`18.04 FPS` avg**, `91.0 ms` p99 (`7,248` avg draws)
- **VRAM Breakdown at Session End (`08:29:01Z`, `5,882 / 5,226 MiB` local, `399 MiB` WDDM evicted):**
  - `space`: **`2,066 MiB`** local (`2,398 MiB` peak, **`0 MiB` spilled, `2,262` spill fallbacks!**)
  - `textures`: `1,800 MiB` (`1,011` textures; `71` depth twins evicted freeing `75 MiB`)
  - `files`: `872 MiB` (`27,953` textures, `57 MiB` free — 93.5% dense; `569 MiB` trimmed under pressure)
  - `structures` (RT BVH): `352 MiB` (`270 MiB` mem + `164 MiB` triangles)
  - `frames`: `120 MiB` local
- **Phase 1 Systems Observed Live:** `FAYE_VRAM_RESERVE` locked `2,725 MiB` on boot; `SpillGuard` fired `8` times (freed `13 MiB` from `space`, `0 MiB` from `files_card` because `files_card` was already tight and `space`'s `2,066 MiB` was active/unspilled due to Bug S1-2).

### Phase 0b & Phase 1 Code/Test Receipts (`0189d66` → `f068c7b`, 2026-12-29)
- **9 atomic commits** verified clean; independent Architect RTX 3060 `TEQUILA_D3D_DEBUG=1` test run: **6/6 PASS in 2.30 s, 0 complaints** (on top of Dev's `892/892` workspace + `200/200` RTX 3060 + `14/14` kill-switch parity runs).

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
