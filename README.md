# Faye `v0.1.0` — GTA VI PC Native (6 GB RTX 20/30 Edition)

**Faye** is a lightweight, zero-bloat GTA VI PC Native port built on **Tequila `v0.8.2`**, engineered specifically for **6 GB VRAM NVIDIA RTX 20/30-series GPUs** and **16 GB RAM** Windows PCs running `1920×1080` SDR at **full uncut Xbox Series S visual parity** (720p→1080p DLSS Quality Preset K, Full Texture Detail, 16× AF, 100% Draw/Crowd/Traffic, Hardware RT ON, Medium Shadows & GI).

- **Zero launcher bloat:** No Tauri, Node.js, pnpm, or WebView2 runtime — ships a plain native Windows WPF launcher (`Faye.cmd`, `< 15 MB` RAM) and a portable PowerShell CLI (`scripts\faye.ps1`).
- **6 GB VRAM survival without downgrading visuals:** 5-tier WDDM residency priorities, closed-loop `SpillGuard`, `IDXGIAdapter3::SetVideoMemoryReservation`, cold & boot-orphan RT/DS demotion, GPU COPY-queue live `space` compaction with `O(1)` fullest-heap-first local packing, and an automatic `space` local cap (`1,536 MiB` Vanilla / `1,408 MiB` REBLUR on `≤ 6.25 GiB` GPUs).
- **Optional BEER + REBLUR (NRD v4.18.0):** Drop `Prosecco-Reblur.dll` into `native\` and toggle `-Denoiser reblur` for full-resolution traced+Toksvig specular denoising at ~2.5–3.5 FPS cost vs Vanilla (`-87.7%` fewer long frames vs pre-compaction).
- **Reversible by design:** Every Faye subsystem has an explicit `=0` runtime kill-switch.

---

## Honest Hardware & Scope Disclaimer

Faye `v0.1.0` was developed and benchmarked exclusively on:
- **CPU:** Intel Core i7-11800H (8C/16T, AVX2)
- **GPU:** NVIDIA GeForce RTX 3060 Laptop GPU (`5,994 MiB` physical GDDR6, `5,226 MiB` DXGI budget, Resizable BAR **ON**)
- **RAM:** `16 GB` DDR4-3200 + `66 GB` Windows pagefile (Windows 11 x64, `1920×1080` SDR)

> **8 GB+ VRAM GPUs have NOT been benchmarked yet.** If you have an 8 GB, 12 GB, or 16 GB+ GPU, base **Tequila `v0.8.2`** may give equal or better performance until community testing is collected. On `> 6.25 GiB` GPUs, Faye automatically disables the `FAYE_SPACE_LOCAL_CAP_MB` soft cap (`0`).

---

## Verified Vice City Benchmarks (Proof of Work)

All runs below were captured on the exact same machine and Vice City route (safe house → stash house → driving → gunfights → explosions → indoors; `0` crashes across all sessions). Full raw metrics and session logs are archived in [PROGRESS.md](PROGRESS.md).

| Build & Configuration | Visual Settings | Avg / Median FPS (by Scene Load) | Pacing (p99 / Longs per 10kf) | Peak / Avg VRAM | WDDM Eviction |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Faye `v0.1.0` (30-cap, Vanilla — Session 4A)** | **Full uncut Series S** (`100%` draw/crowd/traffic, Full tex, `16×` AF, RT ON) | **`24.94` avg / `23.90` med** *(Light `29.2`, Normal `28.0`, Heavy `24.3`, Extreme `20.1`)* | `62.2 ms` p99 / **`30.0` longs/10kf** | Peak `5,910 MiB` (`5,609` avg, **`0.0% > 5.85G`**) | `0` early → `123–235 MiB` late |
| **Faye `v0.1.0` (60-cap, Vanilla — Session 4D)** | **Full uncut Series S** | **`24.39` avg / `22.85` med** *(Light `29.6`, Normal `29.5`, Heavy `23.1`, Extreme `19.3`)* | `64.0 ms` p99 (`60.8` med) / **`56.8` longs/10kf** | Peak `6,006 MiB` (`5,583` avg, `2.8% > 5.85G`) | `0` early → `224–320 MiB` late |
| **Faye `v0.1.0` (`BEER + REBLUR` — Session 4B)** | **Full uncut Series S** + NRD v4.18.0 (`traced+toksvig`) | **`22.15` avg / `20.70` med** *(Light `27.2`, Normal `24.2`, Heavy `20.6`, Extreme `15.9`)* | `69.4 ms` p99 / **`21.6` longs/10kf** | Peak `6,061 MiB` (`5,697` avg, `10.1% > 5.85G`) | `0` early → `208–336 MiB` late |
| **Tequila `v0.8.2` (Tuned Ref — 60-cap + 7 lowered gfx)** | `distant_rt_shadows=off`, `rt_dynamic_shadows=off`, `shadow_particle_shadows=off`, `particle_quality=low`, `volumetrics_quality=low`, `pom_quality=low`, `water_light=off`, `LARP_PC_VRAM_6GB_OPT=0` | `26.44` avg *(56 FPS indoors)* / **`21.50` med** *(Light `36.7`, Normal `29.4`, **Heavy `21.4`**, **Extreme `17.9`**)* | `65.0 ms` p99 (`67.4` med) / **`214.2` longs/10kf** *(7.1× worse)* | Peak `5,869 MiB` (`5,469` avg) | `0` → `160 MiB` |

At **higher (uncut) visual parity**, Faye 4A beat Tuned Tequila `v0.8.2` by **`+2.40` median FPS**, **`+2.87` Heavy**, **`+2.15` Extreme**, and **`-86.0%` fewer long frames** (`30.0` vs `214.2 / 10kf`).

---

## Quickstart Guide

### 1. Prerequisites
- **Legal Xbox `v1.0.2.1` game files** (`game_scarlett_master.exe` + game archives). Faye does not include or distribute game files.
- **Windows 10/11 x64** with an **AVX2** CPU (`x86-64-v3`), **16 GB+ RAM** (with a Windows pagefile of at least 32–64 GB recommended on 16 GB systems), and an **NVIDIA RTX 20/30-series GPU** with **Resizable BAR enabled** in BIOS.
- **Proprietary Runtimes (one-click official downloader built into `Faye.cmd`):**
  - Open the **Runtimes** tab in `Faye.cmd` and click **`Download Required Runtimes`** to fetch and SHA-256-verify **Direct3D 12 Agility SDK 1.620.2** and **NVIDIA DLSS 310.9.16** directly from Microsoft NuGet and NVIDIA GitHub (zero manual DLL hunting).
  - Optional runtimes (**DLSS Ray Reconstruction**, **AMD FidelityFX 2.4.0**, **NVIDIA Streamline 2.14.16**, and a link + SHA-256 check for **`Prosecco-Reblur.dll`**) are available in the same tab.

### 2. Launch via Native GUI (`Faye.cmd`)
1. Double-click **`Faye.cmd`**.
2. **Runtimes tab:** Click **`Download Required Runtimes`** if any required runtime is missing.
3. **Launch & Settings tab:** Click **`Browse...`** to select your Xbox `v1.0.2.1` game folder (containing `game_scarlett_master.exe`). Faye's **Xbox Series S 1:1 Parity** defaults are built in — only changes you make in the launcher or in-game (`F10`) override them, and **`Reset Defaults`** (in the launcher or `Space`/`F` in `F10`) restores them cleanly at any time.
4. **Health Check tab:** Verify all required checks are green (or click **`Copy Sanitized Report`** for troubleshooting).
5. On first run, click **`Precompile Shaders`** to build `native\render.pack` and warm PSOs, then click **`Play`**!

### 3. Launch via CLI (`scripts\faye.ps1`)
```powershell
# Inspect resolved defaults and caller overrides
.\scripts\faye.ps1 config

# First-run shader precompile
.\scripts\faye.ps1 precompile -GameDir "D:\Games\GTA6"

# Play with default 30 FPS lock, full Series S parity, Vanilla denoiser
.\scripts\faye.ps1 play -GameDir "D:\Games\GTA6"

# Play with optional BEER + REBLUR (NRD v4.18.0) or 60 FPS cap
.\scripts\faye.ps1 play -Denoiser reblur
.\scripts\faye.ps1 play -Fps 60

# Follow live logs
.\scripts\faye.ps1 logs -Tail 200 -Follow
```

### 4. Building From Source
Requires Rust (`rustup`, MSVC toolchain) and Windows SDK `10.0.26100.0+` (`dxc.exe`).
```powershell
# Portable x86-64-v3 build + stage into dist\faye\
.\scripts\build-faye.ps1 -Lto thin -Stage

# Release fat-LTO build (or pass -Cpu tigerlake for local Tiger Lake tuning)
.\scripts\build-faye.ps1 -Lto fat -Stage
```

---

## Runtime Kill-Switch Table

Every Faye optimization can be disabled or tuned at runtime via environment variables (set in your shell before running `scripts\faye.ps1`, or in the launcher's **Extra Env Vars** field as `KEY=VAL; KEY2=VAL2`):

| Subsystem | Env Variable | Default | Disable / Fallback |
| :--- | :--- | :---: | :--- |
| 5-Tier WDDM Residency Priority | `LARP_RESIDENCY_PRIORITY` | `1` | `0` |
| Closed-Loop `SpillGuard` | `LARP_PC_SPILL_TRIM` | `1` | `0` |
| Lock-Free Frame-Time EMA Pacing | `LARP_PC_ADAPTIVE_PACE` | `1` | `0` |
| WDDM Local VRAM Reservation | `FAYE_VRAM_RESERVE` | `1` | `0` |
| Cold RT/DS Residency Demotion | `LARP_COLD_RTDS_DEMOTE` | `1` | `0` |
| Boot-Orphan RT Demotion | `FAYE_STALE_RT_DEMOTE` | `1` | `0` |
| Zero-Lock Zombie View Reaper | `LARP_REAP_ZOMBIE_VIEWS` | `1` | `0` |
| Steady Areas & RAM DXCache Trim | `FAYE_STEADY_AREAS` / `FAYE_RAM_TRIM` | `1` / `1` | `0` / `0` |
| `space` Spill RAM Floor (MiB) | `FAYE_SPILL_RAM_FLOOR_MB` | `512` | `2048` (upstream) |
| GPU COPY-Queue Live `space` Compaction | `FAYE_SPACE_COMPACT` | `1` | `0` |
| Local `space` Dealt Heap Soft Cap (MiB) | `FAYE_SPACE_LOCAL_CAP_MB` | `auto` (`1536`/`1408` on `≤6.25G`, `0` on `8G+`) | `0` (uncapped) |
| Physical `LocalRoom` Headroom Margin (MiB) | `FAYE_SPACE_SPILL_PHYS_MARGIN_MB` | `384` | `0` (legacy DXGI) |
| Texture Heap Size (MiB) | `FAYE_TEXTURE_HEAP_MB` | `auto` (`16`) | `8`, `16`, or `32` |
| PSO Cache Floor | `FAYE_PSO_FLOOR` | `5120` | `0` |
| Cooperative CPU Spin-Yield | `FAYE_HAND_OVER` | `1` | `0` |
| High-Res Timer + `400 µs` Spin Tail | `FAYE_HIGH_RES_TIMER` | `1` | `0` |
| D3D Background Thread EcoQoS | `FAYE_CORE_POLICY` | `1` | `0` |
| Menu FPS Cap | `FAYE_MENU_FPS_CAP` | `30` | `0` |
| BEER Performance + NRD REBLUR | `FAYE_REBLUR` (or `-Denoiser reblur`) | `0` | `0` (zero overhead) |
| REBLUR Hit-Distance / Toksvig / Inline | `LARP_REBLUR_HITDIST` / `TOKSVIG` / `INLINE` | `1` / `1` / `1` | `0` |
| Steady Indirect Light (GI) | `LARP_STEADY_INDIRECT_LIGHT` (or `-SteadyGI`) | `0` | `0` |
| In-Game Overlay Theme | `LARP_OVERLAY_THEME` | `faye` | `sunset`, `obsidian`, `ember`, etc. |

---

## Troubleshooting & FAQ

- **16 GB RAM Out-of-Memory / Spill Failures:** Ensure Windows Virtual Memory (pagefile) is System-Managed or at least `32–64 GB` on an NVMe SSD. Faye's `FAYE_SPILL_RAM_FLOOR_MB=512` and `FAYE_RAM_TRIM=1` keep 16 GB systems stable, but a disabled or tiny pagefile will still cause OS allocation failures.
- **Resizable BAR (ReBAR) OFF:** Faye's fast local `space` path and live GPU compaction require Resizable BAR enabled in BIOS + NVIDIA driver. Without ReBAR, the renderer falls back to staged CPU→GPU copies with higher overhead.
- **DLSS Falling Back to TAAU:** Make sure `nvngx_dlss.dll` is placed in `dlss\nvngx_dlss.dll` next to `tequila.exe` (or set `$env:LARP_DLSS_PATH`).
- **Toggling Optional Modes:** Try `-Fps 60` for unlocked frame rates, `-Denoiser reblur` for NRD v4.18.0 specular reflections, or `-TextureHeapMb 8` (`FAYE_TEXTURE_HEAP_MB=8`) for lower texture defragmentation traffic.
- **In-Game HUD:** Press **F9** to cycle the Faye performance overlay (Full mode includes the compact `FAYE 6GB   Evict · Compact · SG` telemetry line) and **F10** for the in-game settings menu.

---

## License & Credits

Faye is licensed under the **GNU General Public License v3.0 or later** — see [LICENSE](LICENSE) and [ATTRIBUTION.md](ATTRIBUTION.md) for full upstream and community credits.
