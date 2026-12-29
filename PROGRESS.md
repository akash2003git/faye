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
| **Phase 1b + Phase 2 — Session #2 (Live)** | `655729c` → `d18161e` *(7 atomic commits)* | **`720p DLSS Quality K + 0.2 RCAS (-0.585 mip)` · Full · 100% · RT ON** *(heavier combat: `7,711` avg / `13,711` max draws; `31.6%` Extreme!)* | Native `3m25s`; **892/892** workspace + **96/96** RTX 3060 + **9/9** Architect `D3D_DEBUG=1` (**0 complaints**); `nvngx_dlss.dll` staged | **14,097** *(15,328 total, 0 crashes, ~11.5m gp)* | **21.11 / 19.55** *(Light **`28.14`**, Normal **`24.54`**, Heavy **`20.56`**, Extreme **`17.72`**)* | **`27.56` / `20.49` / `0.0% >5.85G`** | **`77.6 ms` avg (`68.1 ms` med)** *(-36.5%!)* | `22.2–26.7 ms` med | **`27.0`** *(38 longs, -63.9%!)* | **`0 MiB` (10m+), `64 MiB` at 11.3k+ draws** *(VRAM `5,463` avg / `5,730` max, -565 MiB!)* | **MAJOR WIN + KEY GPU DISCOVERY (`S2-1`)** — Crisp DLSS Quality K confirmed; `-565 MiB` peak VRAM (`0% >5.85G`, `0 MiB` WDDM eviction for 10m+); `-93.3%` PSO evictions (`3,836→256`); `-64%` long frames; `+1.1 to +2.5 FPS` in every draw band. **Exposed `S2-1`:** `LocalRoom::fits` spilled **`501 MiB` of hot `space` buffers to L0 PCIe RAM** at `4,458 MiB` while `264–531 MiB` of physical GDDR6 sat unused! |
| **Phase 2b + Phase 3 — Session 3A (`-Denoiser vanilla`)** | `a93092d` → `4276656` *(4 atomic commits)* | **`720p DLSS Quality K · Full · 100% · RT ON (Vanilla)`** *(Vice City safe house → stash house → driving → gunfights → explosions → indoors; `7,079` avg / `11,577` max draws)* | Native `4m37s`; **892/892** workspace + **70/70** Dev + **11/11** Architect `D3D_DEBUG=1` (**0 complaints**) | **6,309** *(7,528 total, 0 crashes, ~5.8m gp)* | **20.53 / 15.00** *(split: **`27.21`** `<5.85G` vs **`15.70`** `>5.85G`!)* | **`28.55` / `27.21` (+6.72!) / `15.70`** | `83.7 ms` avg *(**`41.7–56.0 ms`** `<5.85G`)* | `20.2–22.2 ms` med | `41.2` *(26 longs)* | `0 MiB` `<5.85G` → **`570–842 MiB`** late *(VRAM `6,012` avg / `6,396` max)* | **HUGE A/B PROOF (`S2-1` + `S3-1`)** — `<5.85G` jumped **`+6.72 FPS`** (`20.49→27.21`, **`26.3 FPS` & `48.4 ms` p99 at `10,241` draws**, `0` PSO evictions!). Exposed `S3-1`: `space` grabbed `2,280 MiB` early (`~450 MiB` dead `<50%` slack) → `6,396 MiB` cliff once `textures` grew `1,200→1,792 MiB`. |
| **Phase 3 — Session 3B (`-Denoiser reblur`)** | `4276656` *(identical route to 3A)* | **`720p DLSS Quality K · Full · 100% · BEER Perf + NRD v4.18.0 REBLUR (traced+Toksvig)`** *(`7,010` avg / `11,650` max draws)* | Same verified `4276656` build (`Prosecco-Reblur.dll` SHA-256 verified) | **5,887** *(6,928 total, 0 crashes, ~5.5m gp)* | **20.01 / 15.65** *(split: **`27.81`** `<5.85G` vs **`18.11`** `>5.85G`!)* | **`26.24` / `27.81` (`0` REBLUR cost!) / `18.11`** | `90.9 ms` avg *(**`47.8–58.7 ms`** `<5.85G`)* | `22.5 ms` med | `175.0` *(103 longs — 51 during `6.57G` spike)* | `0 MiB` `<5.85G` → **`701–962 MiB`** late *(VRAM `6,188` avg / `6,593` max, `+197 MiB` vs 3A)* | **`BEER + REBLUR` WORKED FIRST TRY (0 skips/errors, `~0 ms` cost `<5.85G`!)** — Full `traced+toksvig` NRD v4.18.0 active every frame (`27.81 FPS` @ `5.3k` draws `<5.85G`, `28.8 FPS` @ `5.92G`). Added `+54 MiB` `textures` + `~110 MiB` NRD -> `6,593 MiB` peak (`79.5% >5.85G`). **Phase 3b (`S3-1` live `space` compaction + `S3-2` local cap) will reclaim `~350–400 MiB` to lock BOTH Vanilla & REBLUR `<5.85G`!** |
| **Phase 3b — Session 4A (`-Denoiser vanilla`)** | `564ccab` → `50ede36` *(5 atomic commits)* | **`720p DLSS Quality K · Full · 100% · RT ON (Vanilla)`** *(same Vice City route: `6,961` avg / `12,160` max draws; `26%` Extreme!)* | Native `2m31s`; **892/892** workspace + **72/72** Dev + **6/6** Architect `D3D_DEBUG=1` (**0 complaints**) | **7,660** *(8,728 total, 0 crashes, ~5.2m gp)* | **`24.94 / 23.90`** *(**Light `29.22`**, **Normal `28.02`**, **Heavy `24.31`**, **Extreme `20.06`**!)* | **`27.03` / `24.70` / `0.0% >5.85G`!** | **`62.2 ms` avg (`61.7` med)** *(-25.7%!)* | `20.7–28.1 ms` med | **`30.0`** *(23 longs)* | **`0` early → `123–203 MiB`** *(peak `235`; VRAM `5,609` avg / `5,910` max, `-486 MiB`!)* | **MASSIVE BREAKTHROUGH — ALL-TIME FAYE RECORDS IN EVERY BAND!** `+4.41` avg / **`+8.90` median FPS** vs 3A; **`0.0%` `>5.85G`** (down from `59%`!); **`0` PSO evictions**; `space` packed to **`93.9%` density** (`608` compacted tiles / `72` `<50%` heaps vs `289` in 3A!); `0` SpillGuard panic trims! |
| **Phase 3b — Session 4B (`-Denoiser reblur`)** | `50ede36` *(identical route to 4A)* | **`720p DLSS Quality K · Full · 100% · BEER Perf + NRD v4.18.0 REBLUR (traced+Toksvig)`** *(`6,713` avg / `13,244` max draws)* | Same verified `50ede36` build (`LOCAL_CAP=1408`) | **6,487** *(7,528 total, 0 crashes, ~5.2m gp)* | **`22.15 / 20.70`** *(Light `27.22`, Normal `24.23`, Heavy `20.57`, Extreme `15.87`)* | `25.49` / `22.50` / `17.28` *(10.1%)* | **`69.4 ms` avg** *(-23.6%!)* | `17.1–23.5 ms` med | **`21.6`** *(14 longs, **-87.7%!**)* | `0` early → `208–304 MiB` *(peak `336`; VRAM `5,697` avg / `6,061` max, `-532 MiB`!)* | **HUGE REBLUR STABILITY WIN (`-87.7%` STUTTERS, `+5.05` MEDIAN FPS vs 3B!)** — `space` packed to **`92.2%` density** (`242` compacted tiles); proves `-Denoiser vanilla` stays the faster default (`+2.79` avg / `+3.20` med FPS), with `-Denoiser reblur` as a clean optional denoiser! |
| **Phase 3b — Session 4C (`FAYE_TEXTURE_HEAP_MB=8` A/B)** | `50ede36` *(same route, 8 MiB override)* | **`720p DLSS Quality K · Full · 100% · RT ON (Vanilla, 8 MiB files heaps)`** *(`7,015` avg / `11,806` max draws; `29.8%` Extreme)* | Same verified `50ede36` build (zero-rebuild env A/B) | **6,891** *(8,128 total, 0 crashes, ~4.8m gp)* | **`24.44 / 23.75`** *(Light `28.62`, Normal `27.27`, Heavy `23.93`, Extreme `19.82`)* | **`27.05` / `24.16` / `0.0% >5.85G`!** | **`59.3 ms` avg (`59.7` med)** *(-2.9 ms!)* | `14.3–28.6 ms` med | **`23.2`** *(16 longs, -22.7%!)* | `0` early → `129–213 MiB` *(peak `233`; VRAM `5,640` avg / `5,911` max!)* | **REPRODUCIBLE `0% >5.85G` PROOF; KEEP `16 MiB` DEFAULT** — Cut `files` defrag copy churn `-40%` (`4,924→2,959 MiB`) & tightened p99 (`59.3 ms`), but identical peak VRAM (`5,911` vs `5,910`), `2x` heap count (`110` vs `46`), and `-0.3` to `-0.7 FPS`/band. Keep `16 MiB` default, `8 MiB` opt-in. |
| **Ref: Tuned Tequila v0.8.2** *(same route, 60 cap + 7 lower gfx)* | `dc9231d5` *(Run 1 `settings.ini`!)* | `720p Quality K · 60 FPS cap · 7 RT/fx lowered · 6GB_OPT=0` | Upstream binary (`tequila-native.log`, `18:08:00`) | **6,348** *(9,928 total, 0 crashes, ~4.4m gp)* | `26.44 / 21.50` *(Light `36.67` uncapped, Normal `29.41`, **Heavy `21.44`**, **Extreme `17.91`**)* | `38.67` *(uncapped)* / `22.81` / `0%` | `65.0 ms` avg (`67.4` med) | `15.8–25.5 ms` med | **`214.2`** *(136 longs!)* | `0` → `160 MiB` *(VRAM `5,469` avg / `5,869` max)* | **FAYE 4A BEATS EVEN *TUNED* 0.8.2 AT HIGHER VISUALS!** Tequila only felt faster indoors due to `frame_rate=60` + 7 lowered RT/volumetrics/particle/POM/water settings. In real play, **Faye 4A (full uncut Series S, 30 cap)** beat it by **`+2.40` med FPS**, **`+2.87` Heavy**, **`+2.15` Extreme**, **`-86%` longs (`7.1x` smoother!)**, **`-115 MiB` less PCIe spill**, and **`23%` faster texture streaming**! Exposed 1 Faye polish item: `O(N)` `take_fullest_local_tile` (`5,274` vs `1,359 ms` `mapping_us` -> fix to `O(1)` buckets in Phase 4!). |
| **Phase 3b — Session 4D (`LARP_FRAME_RATE=60` A/B vs Tuned 0.8.2)** | `50ede36` *(same route, 60 cap, FULL uncut Series S)* | **`720p DLSS Quality K · Full · 100% · RT ON (60 cap, UNCUT gfx)`** *(`7,374` avg / `13,674` max draws; `30.2%` Extreme!)* | Same verified `50ede36` build (zero-rebuild env A/B) | **6,514** *(7,728 total, 0 crashes, ~4.7m gp)* | **`24.39 / 22.85`** *(Light `29.58`, **Normal `29.45`**, **Heavy `23.08`**, **Extreme `19.27`**!)* | `30.37` / `23.95` / `19.00` *(2.8%)* | **`64.0 ms` avg (`60.8` med)** | `16.8–26.2 ms` med | **`56.8`** *(37 longs, **-73.5% vs 0.8.2!**)* | `0` → `224 MiB` *(peak `320`; VRAM `5,583` avg / `6,006` max)* | **CONFIRMED: BEATS TUNED TEQUILA 0.8.2 AT `60` CAP TOO (WITH FULL UNCUT GFX!)** — Beat Tuned 0.8.2 in Normal (`29.45` vs `29.41`), Heavy (`+1.64 FPS`), Extreme (`+1.36 FPS`), med FPS (`+1.35`), med p99 (`-6.6 ms`), and longs (`-73.5%`, `3.8x` smoother) despite heavier combat & all 7 RT/fx ON! Also proves `30` cap (`4A`) keeps laptop GPU cooler (`+1.2 FPS` Heavy, `0% >5.85G`, half the longs). |
| **Phase 4 (`v0.1.0` Public-Ready Release + `4-fix`)** | `269192d` → `d06b260` *(5 atomic commits)* | `720p Quality K · Full · 100% · Vanilla default / REBLUR opt-in · FAYE v0.1.0 overlay · WPF GUI` | Portable `x86-64-v3` build (`8m52s` full, `2m31s` native `4-fix`); **892** workspace + **124** `larp-gpu` overlay + **5** `tequila-overlay` + **60** RTX 3060 `space` + **4/4** Architect `D3D_DEBUG=1` (**0 complaints**); WPF `-ValidateOnly` green in `pwsh` & `powershell.exe` | *Next: Local live test* | *Next* | *Next* | *Next* | *Next* | *Next* | *Next* | **VERIFIED PASS — READY FOR LOCAL LIVE LAUNCHER TEST** — Shipped `S4-0` `O(1)` `local_buckets` + `closing_free_tiles`, clean minimal `FAYE v0.1.0` F9/F10 overlay + `FAYE 6GB` telemetry, plain `<15 MB` WPF launcher (`Faye.cmd`), portable `x86-64-v3` defaults, honest `README.md`, `ATTRIBUTION.md`, and `0` leaked personal paths. Caught & fixed 5 Phase 4 audit bugs (`4-1`..`4-5`) in `d06b260`. |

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

- **Live Session #2 Verified Gains (`d18161e`, `14,097` gameplay frames, `~11.5 min`, `0` crashes, heavier `7,711` avg / `13,711` max draws):**
  - **Visual Parity Restored (`S1-1`):** Real `DLSS` Quality Preset `K` (`0.667`, sampler mip bias `-0.585`, `0.2` RCAS sharpening) confirmed live — noticeably cleaner image vs Session #1's TAAU fallback.
  - **VRAM & WDDM Eviction Crushed (`S1-2`):** Peak VRAM dropped **`-565 MiB`** (`6,295 → 5,730 MiB`), avg dropped **`-393 MiB`** (`5,856 → 5,463 MiB`), `0.0%` frames over `5.85 GiB`, **Windows `moved out` dropped from `383–479 MiB` to `0 MiB` for 10+ straight minutes** (`64 MiB` only during `11.3k–13.7k` draw peaks), driver thread spikes `0.0 ms/s` avg/max, on-frame `space` `at_once` heaps dropped **`-80%`** (`2,662 → 540`), mapping time `-41%` (`6,243 → 3,703 ms`).
  - **PSO Combat Stutter Eliminated (`S1-3`):** Evicted PSOs plunged **`-93.3%`** (`3,836 → 256`), pipeline wait **`-69.4%`** (`46.0 s → 14.1 s`), long frames **`-63.9%`** (`74.7 → 27.0 / 10kf`), Present p99 **`-36.5%`** (`122.1 → 77.6 ms` avg).
  - **FPS Up Across Every Identical Draw Band (despite Extreme `8.5k+` doubling from `15.4% → 31.6%`):** Light `27.01 → 28.14` (`+1.13`), Normal `22.03 → 24.54` (`+2.51`), Heavy `19.50 → 20.56` (`+1.06`), Extreme `17.52 → 17.72` (`+0.20`).
  - **Live Phase 1 Telemetry Confirmed (`S1-4`):** `rtds_residency: 159 demoted, 115 promoted`, `system::trim: 1,566 MiB` DXCache working-set trimmed, `FAYE_VRAM_RESERVE` locked `2,725 MiB`, `corepolicy` active.
- **Phase 2b + Phase 3 Verified Clean (`a93092d` → `4276656`, 0 defects, 0 `render.pack` churn):**
  - Closed Session #2 GPU bottleneck **`S2-1`** (`LocalRoom::fits_for`, `FAYE_SPACE_SPILL_PHYS_MARGIN_MB=256` -> `5,738 MiB` local GDDR6 ceiling while `strayed == 0`, tripping instantly to emergency L0 `SPILL` on overflow or `>= 16 MiB` eviction) and **`S2-2`** (`Space::reserve_pressure` eliminating frame-0 `Tight` churn so `take_recyclable_gone` recycles local heaps in place).
  - Closed Phase 2 audit cleanups **`P2-A`** (`corepolicy.rs` swapped `CreateToolhelp32Snapshot` -> process-local `ntdll!NtGetNextThread`) and **`P2-B`** (`textures.rs` `object_va` bound in `create()` and pruned on `let_go()`/`released()`).
  - Ported Prosecco-Gated **`BEER Performance + REBLUR` (NRD v4.18.0)** with SHA-256-pinned `Prosecco-Reblur.dll`, `traced+toksvig` hit-distance/roughness, Series S `BGRA8` material support, inline Direct list recording (`inline_open` + `Wait::COMPUTE_DONE` + `SetDescriptorHeaps` restore + fence-synchronized `Open::leases`), and zero overhead when off (`-Denoiser vanilla`).
  - Confirmed `engine/hair.rs` already carries the identical 15-byte `0x003B_10A5` bit-28 sun-shadow-on-hair patch (`LARP_HAIR_TILE_SHADOWS=off`) and wired opt-in `-SteadyGI` (`LARP_STEADY_INDIRECT_LIGHT=1`).

- **Live Session 4A & 4B Controlled A/B Breakthrough (`50ede36`, Identical Vice City Route, `0` Crashes / `0` Panics):**
  - **Session 4A (`-Denoiser vanilla`, `7,660` gp f, `avg 6,961` / `max 12,160` draws):** Weighted Avg vaulted **`20.53 → 24.94 FPS` (`+4.41 FPS`, `+21.5%`)**, Median jumped **`15.00 → 23.90 FPS` (`+8.90 FPS`, `+59.3%`!)**, Present p99 dropped **`83.7 → 62.2 ms` (`-25.7%`)**, Peak VRAM dropped **`-486 MiB`** (`6,396 → 5,910 MiB`), **`0.0%` frames over `5.85 GiB`** (down from `59.0%`!), **`0` PSO evictions**, `space` live density jumped **`74.7% → 93.9%`** (`608` compacted tiles / `38 MiB`, `72` `<50%` heaps vs `289` in 3A!), hitting **new all-time Faye records across every draw band** (**Light `29.22`**, **Normal `28.02`**, **Heavy `24.31`**, **Extreme `20.06 FPS`**).
  - **Session 4B (`-Denoiser reblur`, `6,487` gp f, `avg 6,713` / `max 13,244` draws):** Weighted Avg jumped **`20.01 → 22.15 FPS` (`+2.14 FPS`)**, Median jumped **`15.65 → 20.70 FPS` (`+5.05 FPS`, `+32.3%`)**, long frames plunged **`-87.7%`** (`103 → 14`, `21.6 / 10kf`), Peak VRAM dropped **`-532 MiB`** (`6,593 → 6,061 MiB`, `>5.85G` cut `79.5% → 10.1%`), `space` density jumped **`74.8% → 92.2%`** (`242` compacted tiles). Proves `-Denoiser vanilla` is the undisputed speed default (`+2.79` avg / `+3.20` med FPS), with `-Denoiser reblur` as a stutter-free optional denoiser (`~2.5–3.5 FPS` NRD + spill cost).

### Caught & Fixed / Queued During Verification (Honest Audit Trail)
- **Phase 0 Bugs P0-1 through P0-4 — ALL FIXED (`0189d66`, `b90a469`).**
- **Phase 1 Audit Items P1-A & P1-B + Session #1 Bugs S1-1 through S1-4 — ALL FIXED (`655729c` → `fff5738`).**
- **Phase 2 Audit Items P2-A & P2-B + Session #2 Bottlenecks S2-1 & S2-2 — ALL FIXED (`a93092d`, `79c9fb1`).**
- **Honest Notes:**
  - `engine/hand_over.rs:102` safely skips itself when 4-way lighting `split` is active (already keeping GPU idle bubbles at `0.65 ms` on 8C/16T i7-11800H).
  - **Host Disk Note (Session #2 log):** `files: nothing more is kept for the next run: there is little room left on the disk` + `6 pipelines ... took the driver 50 ms or more to rebuild` (C: drive free space warning; unrelated to Faye code).
- **Live Session 3A Discovery (`S3-1` — Honest Regression & Breakthrough Proof):**
  - **Breakthrough Confirmed:** Keeping `space` in local GDDR6 vaulted the `5.23–5.85 GiB` band from **`20.49 → 27.21 FPS` (`+6.72 FPS`!)**, delivering **`26.3 FPS` (`48.4 ms` p99, `0` longs) at `10,241` draws** and **`29.7 FPS` (`41.6 ms` p99)** in city roam — plus **`0` PSO evictions** (`2.3 s` total wait vs `46.0 s` in S1)!
  - **Honest Regression Exposed (`S3-1`):** `FAYE_SPACE_SPILL_PHYS_MARGIN_MB=256` (`5,738 MiB` ceiling) allowed `space` to claim **`2,280 MiB` local** early (while `textures` was only `1,200 MiB`), with **`216–289` dealt heaps `<50%` full (`~450 MiB` of dead fragmentation slack)**. When engine `textures` grew `+592 MiB` (`1,200 → 1,792 MiB`), total VRAM crossed physical `5,994 MiB` (`6,200–6,396 MiB`), causing `570–842 MiB` Windows eviction and collapsing the second half of the run (`59%` of frames) to `15.70 FPS`.
  - **Clear Engineering Fix (`Phase 3b` — Approved Now):** (1) Port Prosecco-Gated's GPU COPY-queue **live `space` compaction** (`FAYE_SPACE_COMPACT=1`, reclaiming `300–400 MiB` of dead dealt-heap slack directly in GDDR6 without spilling hot tiles to PCIe), (2) add **`FAYE_SPACE_LOCAL_CAP_MB`** (`1536` Vanilla / `1408` REBLUR) + **`FAYE_SPACE_SPILL_PHYS_MARGIN_MB=384`** (`5,610 MiB`) so early `space` allocations always reserve headroom for late-arriving `textures` + NRD REBLUR, and (3) honor caller env overrides in `faye.ps1`.
- **Live Session 3B Verification (`4276656`, `-Denoiser reblur`, Identical Route to 3A):**
  - **`BEER Performance + NRD v4.18.0 REBLUR` Worked First Try (`0` errors / `0` skips / `0` crashes):** `V715_BEER_PERFORMANCE armed` (`reflection_quality = high`), `V716_REBLUR active` with `ray_distance=true hit_source="traced" toksvig=true` across frames `950 → 6000+` (`reset=false` continuously!).
  - **Measured Cost of `BEER + REBLUR` vs Vanilla (`3A` vs `3B`):**
    - **GPU FPS Cost `< 5.85 GiB`:** **`~0 FPS`** (`27.81 FPS` @ `5,296` avg draws vs 3A's `27.21 FPS` @ `4,955` avg draws!).
    - **VRAM Delta:** **`+176 MiB` avg / `+197 MiB` peak** (`textures +54 MiB`, NRD private + history `~110 MiB`, plus `space` variance), which pushed 3B to `6,593 MiB` peak (`79.5%` frames `> 5.85 GiB`, `701–962 MiB` evicted) — confirming Phase 3b's **`~350–400 MiB` `space` compaction + `1408/1536 MiB` local cap** is the exact key to unlock `26–30 FPS` for BOTH modes!

- **Phase 3b Audit Bugs Caught & Fixed Before Live Session #4 (`564ccab` → `50ede36`) — ALL FIXED (`50ede36`):**
  - Core COPY-queue compaction (`mapper.rs` `564ccab`), `local_cap` (`032b133`), `faye.ps1` caller overrides (`5582e65`), lock order (`relocate_lock` → `backing`), and **0** `crates/larp-shader`/`crates/larp-pack` churn verified clean.
  - Deep line-by-line review caught **5 real bugs** before live gameplay — all 5 resolved and hardware-tested in `50ede36`:
    - **`3b-1` (CRITICAL — FIXED):** Added `Buffers::extent_of(address)` for exact `root_uav` tail pinning (`> 1 MiB` full coverage, `0` neighbor over-pinning) and wired `mark_gpu_written` on `memory::in_pool()` and card-backed `s.coherent()` buffers in `Buffers::created()`.
    - **`3b-2` (CRITICAL — FIXED):** Added `Space::write_zero_u64()` (`relocate_lock.read()` + `wait_relocation()` + cross-granule loop) and replaced raw `structures.rs:1408` `pointer().write_unaligned(0)`.
    - **`3b-3` (HIGH — FIXED):** Added `Backing::non_closing_free_len()` & `take_non_closing_free_tile()` so `back_with()` and `refill()` never count or steal free tiles from `closing == true` heaps.
    - **`3b-4` (HIGH — FIXED):** Updated `Space::wait_relocation()` to CAS-clear `relocating_until` back to `0` once completed, eliminating redundant per-read/write `GetCompletedValue()` COM calls.
    - **`3b-5` (HIGH — FIXED):** Tracked `has_closing` in `Space::frame()`, excluded `used == 0` heaps from compaction destinations (`allow_empty = false`), backdated compacted-empty (`was_closing`) heaps by `KEPT`/`60 s` for immediate `heaps_go()` VRAM reclamation, and registered unused dealt heaps in `b.empty`.

- **Tequila v0.8.2 Controlled Head-to-Head Discovery (`tequila-native.log`, `18:08:00`):**
  - Confirmed **Faye 4A (`50ede36`, full uncut Series S, `30 FPS` cap)** decisively outperforms even **heavily tuned Tequila v0.8.2 (`frame_rate=60` + 7 lowered RT/shadow/volumetrics/particle/POM/water settings + `LARP_PC_VRAM_6GB_OPT=0`)** across every real gameplay metric: **`+2.40` median FPS** (`23.90` vs `21.50`), **`+2.87` Heavy** (`24.31` vs `21.44`), **`+2.15` Extreme** (`20.06` vs `17.91`), **`-86.0%` long frames** (`30.0` vs `214.2 / 10kf`), **`-5.7 ms` median p99**, **`-115 MiB` less `space` PCIe spill** (`322` vs `437 MiB`), **`93.9%` vs `89.5%` `space` density**, and **`23%` faster texture streaming** (`2.26` vs `2.95 ms`).
  - **Honest Micro-Regression Caught by Comparison (`S4-0`):** Faye 4A spent `5,274 ms` in `space` `mapping_us` vs Tequila's `1,359 ms` (`+3.9 s` CPU over 5 min) due to `O(N)` scans in `non_closing_free_len()` + `take_fullest_local_tile()` inside `back_with()`. Queued trivial `O(1)` `used`-bucket (`[BTreeSet<u32>; 16]`) + `closing_free_tiles` counter optimization for Phase 4!

- **Phase 4 (`v0.1.0`) Audit Bugs Caught & Fixed Before Local Live Test (`269192d` → `d06b260`) — ALL FIXED (`d06b260`):**
  - Core `S4-0` `O(1)` buckets (`269192d`), minimal `FAYE` overlay & 6 GB telemetry (`05ad8e2`), WPF launcher + portable `faye.ps1` (`27da6c1`), portable `x86-64-v3` + repo hygiene (`df8a8c5`, `0` `akash` matches, `0` `render.pack` churn) reviewed line by line.
  - Caught **5 concrete bugs** before local live launcher testing — all 5 resolved and re-verified in `d06b260`:
    - **`4-1` (CRITICAL — FIXED):** `sync_local_bucket` was inside `else` after `set_closing(_, false)` in `return_tile()` & `retire_compacted_tiles()`, stranding non-closing heaps that drained `1 → 0` inside `local_buckets[1]` (corrupting `compact_dst_free_avail` and defeating `allow_empty=false`). Fixed unconditionally + added non-closing full-drain regression test.
    - **`4-2` (CRITICAL — FIXED):** `scripts/faye-launcher.ps1` passed unquoted paths inside `Start-Process -ArgumentList` arrays, failing on paths with spaces (`C:\Users\<First Last>\...`). Added `Quote-Arg` + changed `CmbTexHeap` default from hardcoded `16` to `auto`.
    - **`4-3` (HIGH — FIXED):** F9 & F10 formatted `env!("CARGO_PKG_VERSION")` (`"0.8.2"`), rendering `FAYE v0.8.2` instead of `FAYE v0.1.0`. Added `FAYE_VERSION = "0.1.0"` constant in `theme.rs` while keeping `Cargo.toml` versions intact (`the_panels_have_the_programs_version` green, `0` `render.pack` churn).
    - **`4-4` (HIGH — FIXED):** Replaced overstated `README.md` benchmark claims with exact, verbatim `PROGRESS.md` Session 4A/4D/4B and Tuned Tequila `v0.8.2` figures.
    - **`4-5` (MEDIUM — FIXED):** Fixed upstream credits in `ATTRIBUTION.md` (`FAYE_STEADY_AREAS` + `FAYE_RAM_TRIM` -> J-BOX; `hiwait` -> AMER; `FAYE_TEXTURE_HEAP_MB=8` -> Darner).

### Reverted / Rejected Ideas
- **No duplicate re-ports:** Verified `meshtrim.rs`, `spins.rs`, `hotspots.rs` (byte-identical to J-BOX `v2.3.0`), `jobs.rs`/`joinwake.rs` (newer in Tequila `v0.8.2`), and `tile_balance.rs` (newer in Tequila `v0.8.2`, already clamping `7b2c3c1db2298f44`).

---

## 3. Detailed Phase & Session Receipts

### Phase 4 (`v0.1.0`) Code/Test/Launcher Receipts (`269192d` → `d06b260`, 2026-12-29 — VERIFIED PASS)
- **5 atomic commits verified clean** (`0` files touched under `crates/larp-shader` or `crates/larp-pack`; `git grep -in akash` -> **0 matches**; existing `1.08 GB` `render.pack` intact):
  - `269192d` `Phase 4 (S4-0): O(1) local_buckets fullest-heap-first picker and closing_free_tiles counter in space`
  - `05ad8e2` `Phase 4 (4-2): clean minimal FAYE overlay theme, typographic branding, and compact 6 GB live telemetry`
  - `27da6c1` `Phase 4 (4-3): plain native Windows WPF launcher (Faye.cmd) and portable faye.ps1 CLI`
  - `df8a8c5` `Phase 4 (4-4): portable x86-64-v3 build defaults, repo hygiene, GPL-3.0 attribution, and public v0.1.0 README`
  - `d06b260` `Phase 4-fix: fix space.rs empty-heap bucket sync, launcher path quoting, v0.1.0 overlay version, and README/ATTRIBUTION accuracy` (**PASS**)
- **Independent Architect Re-Verification (RTX 3060 Laptop GPU, `TEQUILA_D3D_DEBUG=1`):**
  - `cargo test --locked -p tequila-pc --lib` (`the_panels_have_the_programs_version` + 3 RTX 3060 `space` compaction/bucket tests with `TEQUILA_D3D_DEBUG=1`) -> **4/4 PASS in 3.60 s, 0 D3D12 Debug Layer complaints** (on top of Dev's `892` workspace + `60` `space` + `12` `mapper` tests).
  - `cargo test --locked -p larp-gpu --lib overlay` (**124/124 PASS**) & `cargo test --locked -p tequila-overlay` (**5/5 PASS**).
  - Verified `dist\faye\scripts\faye-launcher.ps1 -ValidateOnly` in both `pwsh` and `powershell.exe` (`NVIDIA GeForce RTX 3060 Laptop GPU (6 GB) | 16 GB RAM`), `Start-Process` spaced-path invocation, `dist\faye\scripts\faye.ps1 config` caller overrides + `auto` local cap, fresh `x86-64-v3` `dist\faye\tequila.exe` (`69,937,664` B) & `tequila_native.dll` (`31,373,824` B), and untouched `render.pack` (`1,086,859,020` B).

### Live Gameplay Session 4D — Faye Phase 3b `LARP_FRAME_RATE=60` A/B (`50ede36`, `-Denoiser vanilla`, 2026-12-29)
- **Log:** `%LOCALAPPDATA%\faye\logs\faye-20261229-181449-native.log` (`6,514` gameplay frames, `~4.7 min`, `0` crashes, `0` panics, `avg 7,374` / `max 13,674` draws/frame; `30.2%` Extreme — heavier than both 4A and Tequila 0.8.2).
- **Config:** Full uncut Series S visuals + `$env:LARP_FRAME_RATE='60'` (matching Tuned Tequila 0.8.2's `60` cap, while keeping all 7 RT/shadow/volumetrics/particle/POM/water settings ON/medium).
- **Beat Tuned Tequila 0.8.2 Across Every Real Band:** Median `22.85` vs `21.50` (`+1.35 FPS`), Normal `29.45` (`58.2 ms` p99) vs `29.41` (`62.3 ms`), Heavy **`23.08`** vs `21.44` (`+1.64 FPS`), Extreme **`19.27`** vs `17.91` (`+1.36 FPS`), Median p99 **`60.8 ms`** vs `67.4 ms`, Longs **`56.8`** vs `214.2 / 10kf` (`-73.5%`, `3.8x` smoother), `space` spilled `384` vs `437 MiB` (`507` compacted / `31 MiB`), `0` PSO evictions (`504 ms` wait), `shown` `2.57` vs `2.95 ms`.
- **Thermal Takeaway (`4A` 30-cap vs `4D` 60-cap):** Capping at `30 FPS` (`4A`) keeps the 6 GB laptop GPU cooler during Light scenes, yielding `+1.23 FPS` Heavy (`24.31` vs `23.08`), `+0.79 FPS` Extreme (`20.06` vs `19.27`), `0.0%` vs `2.8%` `>5.85G`, and almost half the longs (`30.0` vs `56.8 / 10kf`).

### Live Gameplay Session 4C — Faye Phase 3b `FAYE_TEXTURE_HEAP_MB=8` A/B (`50ede36`, `-Denoiser vanilla`, 2026-12-29)
- **Log:** `%LOCALAPPDATA%\faye\logs\faye-20261229-174645-native.log` (`8,128` total / `6,891` gameplay frames, `~4.8 min`, `0` crashes, `0` panics, `avg 7,015` / `max 11,806` draws/frame; `29.8%` Extreme).
- **Config:** Identical to 4A (`-Denoiser vanilla`, `LOCAL_CAP=1536`, `MARGIN=384`) + `$env:FAYE_TEXTURE_HEAP_MB='8'`.
- **FPS by Draw Band:** Light (`<4k`): `28.62 FPS` (`45.2 ms` p99) · Normal (`4k–6k`): `27.27 FPS` (`50.6 ms` p99) · Heavy (`6k–8.5k`): `23.93 FPS` (`61.2 ms` p99) · Extreme (`8.5k+`): `19.82 FPS` (`69.3 ms` p99).
- **VRAM & Subsystems:** Peak `5,911 MiB` (within **1 MiB** of 4A's `5,910 MiB`!), **`0.0% > 5.85 GiB`**, `files` = `1,174–1,322 MiB` across `94–110` heaps (`62–101` free; `-40%` defrag copy churn: `2,959` vs `4,924 MiB`), `space` = `1,726 MiB` local / `337 MiB` spilled (`0` spill fallbacks, **`585` compacted (`36 MiB`)**, `91.5%` dense), `pipelines` = `256` gone, `longs` = `16` (`23.2 / 10kf`), p99 `59.3 ms`. **Decision:** Keep `16 MiB` default (higher FPS in every band, half as many `ID3D12Heap` objects), keep `FAYE_TEXTURE_HEAP_MB=8` as documented opt-in.

### Live Gameplay Session 4B — Faye Phase 3b (`50ede36`, `-Denoiser reblur`, 2026-12-29)
- **Log:** `%LOCALAPPDATA%\faye\logs\faye-20261229-173439-native.log` (`7,528` total / `6,487` gameplay frames, `~5.2 min`, `0` crashes, `0` panics, `avg 6,713` / `max 13,244` draws/frame — identical Vice City safe house → driving → hideout combat → explosions → getaway route).
- **Config:** DLSS Quality K (`0.667`, `-0.585` mip, `0.2` RCAS), `-Denoiser reblur` (`V715_BEER_PERFORMANCE` + `V716_REBLUR` `traced+toksvig`, `0` skips/errors), `FAYE_SPACE_COMPACT=1`, `FAYE_SPACE_LOCAL_CAP_MB=1408`, `FAYE_SPACE_SPILL_PHYS_MARGIN_MB=384`.
- **FPS by Draw Band:** Light (`<4k`, `24.5%`): **`27.22 FPS`** (`51.1 ms` p99) · Normal (`4k–6k`, `27.9%`): **`24.23 FPS`** (`65.4 ms` p99) · Heavy (`6k–8.5k`, `24.7%`): **`20.57 FPS`** (`69.9 ms` p99) · Extreme (`8.5k+`, `22.9%`): **`15.87 FPS`** (`83.7 ms` p99).
- **FPS by VRAM Band:** `< 5.23 GiB` (`5.8%`): **`25.49 FPS`** · `5.23–5.85 GiB` (`84.1%`): **`22.50 FPS`** (`66.8 ms` p99) · `> 5.85 GiB` (`10.1%`, down from `79.5%` in 3B!): `17.28 FPS`.
- **Subsystem Counters:** `space` = **`1,670 MiB`** local (`2,452` total peak), `439–454 MiB` spilled (`51` fallbacks), `1,658 MiB` live in `1,799 MiB` dealt (**`92.2%` dense**, `115` `<50%` heaps at end, **`242` compacted (`15 MiB`)**, `1,713` went back, `lock_max_us = 0`); `textures` = `1,673 MiB`; `files` = `1,312 MiB` (`1,126` live, `185` free, `0` beside); `pipelines` = `1,280` gone; `SpillGuard` = `4` trims (`0–8 MiB` freed); driver threads `0.0 ms/s`; `longs` = **`14`** (`21.6 / 10kf`, `-87.7%` vs 3B!).

### Live Gameplay Session 4A — Faye Phase 3b (`50ede36`, `-Denoiser vanilla`, 2026-12-29)
- **Log:** `%LOCALAPPDATA%\faye\logs\faye-20261229-172449-native.log` (`8,728` total / `7,660` gameplay frames, `~5.2 min`, `0` crashes, `0` panics, `avg 6,961` / `max 12,160` draws/frame).
- **Config:** DLSS Quality K (`0.667`, `-0.585` mip, `0.2` RCAS), `-Denoiser vanilla`, `FAYE_SPACE_COMPACT=1`, `FAYE_SPACE_LOCAL_CAP_MB=1536`, `FAYE_SPACE_SPILL_PHYS_MARGIN_MB=384`.
- **FPS by Draw Band (All-Time Faye Records):** Light (`<4k`, `13.4%`): **`29.22 FPS`** (`44.5 ms` p99) · Normal (`4k–6k`, `29.2%`): **`28.02 FPS`** (`61.7 ms` p99; `29.8 FPS` / `41.8 ms` p99 at min 4!) · Heavy (`6k–8.5k`, `31.4%`): **`24.31 FPS`** (`61.4 ms` p99) · Extreme (`8.5k+`, `26.0%`): **`20.06 FPS`** (`69.6 ms` p99; `22.1 FPS` / `59.9 ms` p99 / `0` longs at `9,629` draws!).
- **FPS by VRAM Band:** `< 5.23 GiB` (`10.5%`): **`27.03 FPS`** (`57.8 ms` p99) · `5.23–5.85 GiB` (`89.5%`): **`24.70 FPS`** (`62.7 ms` p99) · **`> 5.85 GiB`: `0.0%` (ZERO FRAMES!)** (peak `5,910 MiB`, avg `5,609 MiB`).
- **Subsystem Counters:** `pipelines` = **`0` evicted**; `space` = **`1,715 MiB`** local (`2,374` total peak), `322 MiB` spilled (`3` fallbacks), `1,622 MiB` live in `1,727 MiB` dealt (**`93.9%` dense**, only `72` `<50%` heaps at end vs `289` in 3A!, **`608` compacted (`38 MiB`)**, `1,668` went back, `lock_max_us = 0`); `textures` = `1,608 MiB`; `files` = `1,372 MiB` (`1,214` live, `157` free, `0` beside); `SpillGuard` = **`0` panic trims needed**; driver threads `0.0 ms/s`; `longs` = **`23`** (`30.0 / 10kf`).

### Phase 3b Code/Test Receipts (`564ccab` → `50ede36`, 2026-12-29 — VERIFIED PASS)
- **5 atomic commits verified clean** (`0` files touched under `crates/larp-shader` or `crates/larp-pack`; existing `1.08 GB` `render.pack` intact):
  - `564ccab` `Phase 3b (S3-1): add non-blocking COPY-queue try_copy_and_map and wait_cpu to mapper` (**PASS**)
  - `4c65434` `Phase 3b (S3-1): GPU COPY-queue live space compaction, fullest-heap-first local packing, and GPU-write pinning`
  - `032b133` `Phase 3b (S3-2): add FAYE_SPACE_LOCAL_CAP_MB (1536/1408 MiB) and raise physical margin default to 384 MiB` (**PASS**)
  - `5582e65` `Phase 3b (S3-3): wire Phase 3b defaults and preserve caller env overrides in faye.ps1` (**PASS**)
  - `50ede36` `Phase 3b-fix: resolve all 5 compaction audit bugs (3b-1..3b-5) with RTX 3060 debug tests` (**PASS**)
- **Independent Architect Re-Verification (RTX 3060 Laptop GPU, `TEQUILA_D3D_DEBUG=1`):**
  - `cargo test --locked -p tequila-pc --lib` (6 targeted Phase 3b + audit-fix tests on RTX 3060 `ID3D12Device14`) -> **6/6 PASS in 1.75 s, 0 D3D12 Debug Layer complaints** (on top of Dev's `892/892` workspace + `72/72` RTX 3060 tests + `5/5` prior REBLUR regression pass).
  - Verified fresh `dist\faye\native\tequila_native.dll` (`31,265,280` B, `17:19:16`), untouched `render.pack` (`1,086,859,020` B), SHA-256 verified `Prosecco-Reblur.dll` (`2,761,216` B), `nvngx_dlss.dll` (`58,956,912` B), and `scripts/faye.ps1 config -DryRun` + `[caller override]` preservation.

### Live Gameplay Session 3B — Faye Phase 3 (`4276656`, `-Denoiser reblur`, 2026-12-29)
- **Log:** `%LOCALAPPDATA%\faye\logs\faye-20261229-162734-native.log` (`6,928` total / `5,887` gameplay frames, `~5.5 min`, `0` crashes, `0` panics, `avg 7,010` / `max 11,650` draws/frame — identical Vice City route to 3A).
- **Config:** DLSS Quality K (`0.667`, `-0.585` mip, `0.2` RCAS), **`-Denoiser reblur`** (`V715_BEER_PERFORMANCE` `reflection_quality=high` + `V716_REBLUR` NRD v4.18.0 `traced+toksvig`, `0` skips/errors), `FAYE_SPACE_SPILL_PHYS_MARGIN_MB=256`.
- **FPS by VRAM Band (Clean A/B vs 3A):**
  - `< 5.23 GiB` (`6.3%`, `373 f`, `3,340` draws): **`26.24 FPS`** (`47.8 ms` p99).
  - **`5.23–5.85 GiB` (`14.2%`, `836 f`, `5,296` draws): `27.81 FPS`** (`58.7 ms` p99 — **effectively `0 FPS` REBLUR cost vs 3A's `27.21 FPS`!**).
  - `> 5.85 GiB` (`79.5%`, `4,678 f`, `7,384` draws): **`18.11 FPS`** (`96.5 ms` p99; dipped to `9.7–11.7 FPS` with `51` consecutive long frames during `6,526–6,593 MiB` / `962 MiB` evicted peak).
- **Subsystem Counters:** `space` = `2,049 MiB` local (`2,482` peak, `633` kept on card), `106 MiB` spilled (`0` fallbacks), `1,845 MiB` dealt holding `~1,380 MiB` live (`218–277` heaps `<50%` full = `~470 MiB` dead slack, `0` recycled); `textures` = `1,846 MiB` (`+54 MiB` vs 3A; `179` demoted / `133` promoted); `files` = `1,232 MiB`; `pipelines` = `768` gone (`902 ms` wait); `SpillGuard` = `8` trims (`0–12 MiB` freed); CPU `recording` = `22.5 ms` med.

### Live Gameplay Session 3A — Faye Phase 2b (`4276656`, `-Denoiser vanilla`, 2026-12-29)
- **Log:** `%LOCALAPPDATA%\faye\logs\faye-20261229-161507-native.log` (`7,528` total / `6,309` gameplay frames, `~5.8 min`, `0` crashes, `0` panics, `avg 7,079` / `max 11,577` draws/frame).
- **Config:** DLSS Quality K (`0.667`, `-0.585` mip, `0.2` RCAS), `-Denoiser vanilla`, `FAYE_SPACE_SPILL_PHYS_MARGIN_MB=256`, `NtGetNextThread` `corepolicy`, `menucap=30`.
- **FPS by VRAM Band (Decisive A/B Proof):**
  - `< 5.23 GiB` (`9.1%`, `572 f`, `5,404` draws): **`28.55 FPS`** (`41.7 ms` p99).
  - **`5.23–5.85 GiB` (`31.9%`, `2,013 f`, `4,955` draws): `27.21 FPS` (`+6.72 FPS` vs Session #2!)**, `56.0 ms` p99; hit **`26.3 FPS`, `48.4 ms` p99, `0` longs at `10,241` draws** (`5,507 MiB`, `0 MiB` evicted)!
  - `> 5.85 GiB` (`59.0%`, `3,724 f`, `7,849` draws): **`15.70 FPS`** (`95.4 ms` p99, `570–842 MiB` Windows eviction once `textures` expanded `1,200 → 1,792 MiB`).
- **Subsystem Counters:** `pipelines` = **`0` evicted** (`2,329 ms` total wait); `space` = `1,968 MiB` local (`2,280` peak, `587` kept on card), `122 MiB` spilled (`0` fallbacks), `1,780 MiB` dealt holding `~1,329 MiB` live (`216–289` heaps `<50%` full = `~450 MiB` dead slack, `0` recycled); `textures` = `1,792 MiB` (`186` demoted / `141` promoted); `files` = `1,232 MiB` (`0` beside); `SpillGuard` = `8` trims (`0–8 MiB` freed — no empty heaps left due to fragmentation); CPU `recording` = `20.2–22.2 ms` med.

### Phase 2b & Phase 3 Code/Test Receipts (`a93092d` → `4276656`, 2026-12-29)
- **4 atomic commits verified clean** (0 files touched under `crates/larp-shader` or `crates/larp-pack`; existing `1.08 GB` `render.pack` intact):
  - `a93092d` `Phase 2b (S2-1/S2-2): physical LocalRoom headroom and gone heap recycling on <=8 GiB cards`
  - `79c9fb1` `Phase 2b (P2-A/P2-B): process-local NtGetNextThread in corepolicy and object_va bind/prune in textures`
  - `d9a3863` `Phase 3: port BEER Performance + REBLUR (NRD v4.18.0) with traced hit-distance, Toksvig, and SHA-256 adapter pin`
  - `4276656` `Phase 3: auto-stage SHA-256 verified Prosecco-Reblur.dll and wire -Denoiser reblur + -SteadyGI in faye.ps1`
- **Independent Architect Re-Verification (RTX 3060 Laptop GPU, `TEQUILA_D3D_DEBUG=1`):**
  - Verified `dist\faye\native\Prosecco-Reblur.dll` (`2,761,216` B) exact SHA-256 `8A9FE4EAE4CEC062C4C78E6753F6F9977C1C039C3268B0CB2F380BCEAFB3BB49`, fresh `tequila_native.dll` (`31,226,368` B), untouched `render.pack` (`1,086,859,020` B), `nvngx_dlss.dll` (`58,956,912` B), and clean `-Denoiser reblur -DryRun` / `-SteadyGI -DryRun`.
  - `cargo test --locked -p tequila-pc --lib` (11 targeted Phase 2b+3 tests on RTX 3060 `ID3D12Device14` with `TEQUILA_D3D_DEBUG=1` + live `PROSECCO_TEST_NRD_DLL`) -> **11/11 PASS in 1.14 s, 0 D3D12 Debug Layer complaints** (on top of Dev's `892/892` workspace + `70/70` RTX 3060 tests).

### Live Gameplay Session #2 — Faye Phase 1b + Phase 2 (`d18161e`, 2026-12-29)
- **Log:** `%LOCALAPPDATA%\faye\logs\faye-20261229-152046-native.log` (`15,328` total / `14,097` gameplay frames, `~11.5 min`, `0` crashes, `0` panics, `avg 7,711` / `max 13,711` draws/frame).
- **Upscaler Actual:** Real **NVIDIA DLSS Quality Preset `K`** (`0.667`, sampler mip bias **`-0.585`**, `0.2` RCAS sharpening) — confirmed noticeably cleaner than Session #1.
- **FPS by Draw Band (vs Session #1):** Light (`<4k`): **`28.14`** *(+1.13)* · Normal (`4k–6k`): **`24.54`** *(+2.51)* · Heavy (`6k–8.5k`): **`20.56`** *(+1.06)* · Extreme (`8.5k+`): **`17.72`** *(+0.20, 31.6% of frames vs 15.4% in S1)*.
- **FPS by VRAM Band:** `< 5.23 GiB`: **`27.56 FPS`** (`65.1 ms` p99, `4,330` draws, `8.7%`) · `5.23–5.85 GiB`: **`20.49 FPS`** (`78.5 ms` p99, `7,947` draws, `91.3%`) · `> 5.85 GiB`: **`0.0%` of frames** (`max 5,730 MiB`!).
- **Key Subsystem Counters:** `space` = `1,547 MiB` local + **`501 MiB` explicit L0 spills** (`0` fallbacks, `4,080` ahead / `0` recycled / `540` at-once, `3,703 ms` mapping); `pipelines` = `256` evicted (`14,087 ms` wait); `textures` = `rtds_residency: 159 demoted (0 boot_orphan), 115 promoted`; `views` = `zombie_reaped: 0`; `files` = `848 MiB` in `984 MiB` heaps (`0 MiB` beside card); `system::trim` = `1,566 MiB` trimmed; CPU `recording` = `22.2–26.7 ms` med (100% GPU-bound in Heavy/Extreme combat).
- **Root Cause Exposed (`S2-1`):** `LocalRoom::fits()` spilled `501 MiB` of hot `space` geometry/buffer tiles over PCIe at `4,458 MiB` while `264–531 MiB` of physical GDDR6 went unused (`0` SpillGuard trims, `0 MiB` WDDM eviction for 10+ min).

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
- **Log:** `%LOCALAPPDATA%\faye\logs\faye-20261229-134542-native.log` (`15,628` total / `12,989` gameplay frames, `~11.1 min`, `0` crashes, `0` panics, `avg 6,950` / `max 10,885` draws/frame).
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
| **Phase 2b / 3b** | `FAYE_SPACE_SPILL_PHYS_MARGIN_MB` | `384` *(was `256`)* | `0`: reverts `LocalRoom::fits_for` to legacy DXGI `trim_short` (`4,458 MiB`) spill threshold | `render/space.rs` |
| **Phase 3b** | `FAYE_SPACE_COMPACT` | `1` | `0`: disables GPU COPY-queue live `space` compaction (fullest-first local packing stays active) | `render/space.rs` |
| **Phase 3b** | `FAYE_SPACE_LOCAL_CAP_MB` | `1536` (Vanilla) / `1408` (REBLUR) *(on `<= 6.25 GiB`)* | `0`: uncapped; or any custom MiB value (caller `$env:` override preserved by `faye.ps1`) | `render/space.rs` |
| **Phase 3** | `FAYE_REBLUR` | `0` (`-Denoiser vanilla`) | `1` (or `-Denoiser reblur`): activates `BEER Performance + NRD v4.18.0 REBLUR` (`0` = zero overhead) | `render/beer_perf.rs`, `render/raw/reblur.rs` |
| **Phase 3** | `LARP_REBLUR_HITDIST` | `1` *(when REBLUR on)* | `0`: disables real traced/`rr_hit` per-pixel hit-distance feeding into REBLUR | `render/raw/reblur.rs` |
| **Phase 3** | `LARP_REBLUR_TOKSVIG` | `1` *(when REBLUR on)* | `0`: disables depth-gated Toksvig normal-variance roughness in `reblur_input.hlsl` | `render/raw/reblur.rs` |
| **Phase 3** | `LARP_REBLUR_INLINE` | `1` *(when REBLUR on)* | `0`: falls back from inline Direct list recording to standalone side list | `render/recorder.rs` |
| **Phase 3** | `LARP_STEADY_INDIRECT_LIGHT` | `0` | `1` (or `-SteadyGI`): enables longer GI temporal history (`34fb51b8a0312e82.dxil`) | `render/renewed.rs` |
| **Phase 3** | `LARP_HAIR_TILE_SHADOWS` | `on` | `off`: disables bit-28 sun-shadow-on-hair patch (`0x003B_10A5`, already present in `hair.rs`) | `engine/hair.rs` |
| **Phase 4** | `LARP_OVERLAY_THEME` | `faye` | `sunset`, `obsidian`, `ember`, `paper`, `zinc`, `chalk`, `ink`, or custom `key=#rrggbb` overrides | `overlay/theme.rs` |
