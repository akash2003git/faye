# Faye `v0.1.2` — Windows D3D12 Compatibility Layer (6 GB VRAM ReBAR Edition)

**Faye** is a lightweight, zero-bloat Windows D3D12 Compatibility Layer built on **Tequila `v0.8.2`**, engineered specifically for **6 GB VRAM NVIDIA RTX 30-series+ GPUs (with Resizable BAR)** and **16 GB RAM** Windows PCs running `1920×1080` SDR at **full uncut Xbox Series S visual parity** (720p→1080p DLSS Quality Preset K, Full Texture Detail, 16× AF, 100% Draw/Crowd/Traffic, Hardware RT ON, Medium Shadows & GI).

- **Zero launcher bloat:** No Tauri, Node.js, pnpm, or WebView2 runtime — ships a plain native Windows WPF launcher (`Faye.cmd`, `< 15 MB` RAM) and a portable PowerShell CLI (`scripts\faye.ps1`). Launches silently with zero PowerShell or terminal console windows via `scripts\faye-hidden.vbs`.
- **Isolated user data:** Saves, settings, shader caches, and logs live under `%LOCALAPPDATA%\faye\` (data, cache, dxcache, logs), with 1-click import of legacy saves.
- **6 GB VRAM survival without downgrading visuals:** 5-tier WDDM residency priorities, closed-loop `SpillGuard`, `IDXGIAdapter3::SetVideoMemoryReservation`, cold & boot-orphan RT/DS demotion, GPU COPY-queue live `space` compaction with `O(1)` fullest-heap-first local packing, and an automatic `space` local cap (`1,376 MiB` Vanilla / `1,312 MiB` REBLUR on `≤ 6.25 GiB` GPUs).
- **Optional BEER + REBLUR (NRD v4.18.0):** Drop `Prosecco-Reblur.dll` into `native\` and toggle `-Denoiser reblur` for full-resolution traced+Toksvig specular denoising at ~2.5–3.5 FPS cost vs Vanilla (`-87.7%` fewer long frames vs pre-compaction).
- **Reversible by design:** Every Faye subsystem has an explicit `=0` runtime kill-switch.

---

## Honest Hardware & Scope Disclaimer

Faye `v0.1.2` was developed and benchmarked exclusively on:
- **CPU:** Intel Core i7-11800H (8C/16T, AVX2)
- **GPU:** NVIDIA GeForce RTX 3060 Laptop GPU (`5,994 MiB` physical GDDR6, `5,226 MiB` DXGI budget, Resizable BAR **ON**)
- **RAM:** `16 GB` DDR4-3200 + `66 GB` Windows pagefile (Windows 11 x64, `1920×1080` SDR)

> **8 GB+ VRAM GPUs have NOT been benchmarked yet.** If you have an 8 GB, 12 GB, or 16 GB+ GPU, base **Tequila `v0.8.2`** may give equal or better performance until community testing is collected. On `> 6.25 GiB` GPUs, Faye automatically disables the `FAYE_SPACE_LOCAL_CAP_MB` soft cap (`0`).

---

## Verified Benchmarks (Proof of Work)

All runs below were captured on the exact same machine and dense urban test route (indoor start → open-world driving → combat → explosions → indoors; `0` crashes across all sessions). Full raw metrics and session logs are archived in [PROGRESS.md](PROGRESS.md).

| Build & Configuration | Visual Settings | Avg / Median FPS (by Scene Load) | Pacing (p99 / Longs per 10kf) | Peak / Avg VRAM | WDDM Eviction |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Faye `v0.1.1` (30-cap, Vanilla — Session #5, `14.1m` drive+fly via `Faye.cmd`)** | **Full uncut Series S** (`100%` draw/crowd/traffic, Full tex, `16×` AF, RT ON, Reflex Boost) | **`25.73` avg / `25.40` med** *(Light `29.8`, Normal `28.6`, Heavy `25.0`, Extreme `22.6`)* | **`50.4 ms` p99 / `7.3` longs/10kf** | Peak `5,849 MiB` (**`0.0% > 5.85G`**) | **`0 MiB` in `92%` of run** |
| **Faye `v0.1.1` (30-cap, Vanilla — Session 4A)** | **Full uncut Series S** (`100%` draw/crowd/traffic, Full tex, `16×` AF, RT ON) | **`24.94` avg / `23.90` med** *(Light `29.2`, Normal `28.0`, Heavy `24.3`, Extreme `20.1`)* | `62.2 ms` p99 / **`30.0` longs/10kf** | Peak `5,910 MiB` (`5,609` avg, **`0.0% > 5.85G`**) | `0` early → `123–235 MiB` late |
| **Faye `v0.1.1` (60-cap, Vanilla — Session 4D)** | **Full uncut Series S** | **`24.39` avg / `22.85` med** *(Light `29.6`, Normal `29.5`, Heavy `23.1`, Extreme `19.3`)* | `64.0 ms` p99 (`60.8` med) / **`56.8` longs/10kf** | Peak `6,006 MiB` (`5,583` avg, `2.8% > 5.85G`) | `0` early → `224–320 MiB` late |
| **Faye `v0.1.1` (`BEER + REBLUR` — Session 4B)** | **Full uncut Series S** + NRD v4.18.0 (`traced+toksvig`) | **`22.15` avg / `20.70` med** *(Light `27.2`, Normal `24.2`, Heavy `20.6`, Extreme `15.9`)* | `69.4 ms` p99 / **`21.6` longs/10kf** | Peak `6,061 MiB` (`5,697` avg, `10.1% > 5.85G`) | `0` early → `208–336 MiB` late |
| **Native runtime baseline (Tuned Ref — 60-cap + 7 lowered gfx)** | `distant_rt_shadows=off`, `rt_dynamic_shadows=off`, `shadow_particle_shadows=off`, `particle_quality=low`, `volumetrics_quality=low`, `pom_quality=low`, `water_light=off`, `LARP_PC_VRAM_6GB_OPT=0` | `26.44` avg *(56 FPS indoors)* / **`21.50` med** *(Light `36.7`, Normal `29.4`, **Heavy `21.4`**, **Extreme `17.9`**)* | `65.0 ms` p99 (`67.4` med) / **`214.2` longs/10kf** *(29× worse vs Session #5)* | Peak `5,869 MiB` (`5,469` avg) | `0` → `160 MiB` |

At **higher (uncut) visual parity**, Faye `v0.1.1` (Session #5) beat the baseline by **`+3.90` median FPS**, **`+3.6` Heavy**, **`+4.7` Extreme**, and **`-96.6%` fewer long frames** (`7.3` vs `214.2 / 10kf`).

---

## Quickstart / Fresh Installation (`faye-v0.1.2-win64.zip`)

### 1. Prerequisites
- **Legal Xbox `v1.0.2.1` game files** (`game_scarlett_master.exe` + game archives). Faye does not include or distribute game files or proprietary SDK DLLs.
- **Windows 10/11 x64** with an **AVX2** CPU (`x86-64-v3`).
- **NVIDIA RTX 30-series+ GPU** with **Resizable BAR ON** in BIOS and **Driver `576.00+`** (required for DLSS `310.9.16`, Reflex, and native `GPU_UPLOAD`). **RTX 20-series (Turing) and GPUs without Resizable BAR** are not supported out of the box; if you still want to test on a non-ReBAR GPU, add `LARP_PC_RENDER_SHARED=1` in the launcher's **Extra Env Vars** box to opt into the slower staged CPU→VRAM copy fallback (higher RAM/PCIe overhead).
- **16 GB+ RAM** with **Windows Virtual Memory (Pagefile)** left on **System Managed** (or `32–64 GB` on SSD). Do **not** disable the pagefile on 16 GB systems.
- **~6 GB free disk space** (for `native\render.pack`, pipeline cache, and runtimes).

### 2. Step-by-Step Setup (`Faye.cmd`)
1. **Extract the entire zip first** into a short, normal writable folder like `C:\Games\Faye` (do **not** run `Faye.cmd` from inside the `.zip`, and avoid `C:\Program Files`, OneDrive-synced Desktop/Documents folders, or extracting inside your game files folder).
2. **Open the launcher:** Double-click **`Faye.cmd`**. It invokes the hidden shim (`scripts\faye-hidden.vbs`) so **no PowerShell or Windows Terminal console window** appears beside the WPF launcher. If Windows SmartScreen pops up *"Windows protected your PC"*, click **More info → Run anyway** (unsigned open-source script/binary).
3. **Download Official Runtimes:** Open the **Runtimes** tab → click **`Download Required Runtimes`**. This fetches and SHA-256-verifies **Microsoft Direct3D 12 Agility SDK `1.620.2`** and **NVIDIA DLSS `310.9.16`** straight from official Microsoft NuGet and NVIDIA GitHub sources. *(Optional runtimes like DLSS Ray Reconstruction, FSR `2.4.0`, Streamline `2.14.16`, and a Releases link + SHA-256 verifier for `Prosecco-Reblur.dll` are in the same tab.)*
4. **Select Game Folder & Run Health Check:** Open **Launch & Settings** → click **`Browse...`** → pick the folder containing `game_scarlett_master.exe`. Open the **Health Check** tab and make sure every required check says **`PASS`**.
5. **Precompile Shaders (one-time, ~5–15 min):** Click **`Precompile Shaders`**. A dedicated dark-slate WPF **Shader & Pipeline Compilation** window opens with a live purple progress bar, percentage, pipeline count / ETA, current step details, and a scrollable monospace compilation log. You can cancel cleanly at any time — partial progress is saved so the next run resumes where it left off. This builds `native\render.pack` and precompiles both graphics and compute pipelines before your first session so you don't get heavy shader stutter in-game.
6. **Play:** Click **`Play`**! The launcher starts the compatibility layer hidden with **zero console windows or minimized taskbar consoles**. Faye's **Xbox Series S 1:1 Parity** defaults are built right in (no manual config needed). Only edits you make in the launcher or in-game (`F10`) override them.
   - *(Optional, 1-time for ReBAR users)*: Run `.\scripts\faye.ps1 nvprofile` once in an **Administrator** PowerShell to write NVIDIA's per-app ReBAR profile flags for `tequila.exe` automatically.

### 3. Import Saves & Transfer Existing Saves
Faye `v0.1.2` includes a built-in **`Import Saves`** button on the **Launch & Settings** tab:

1. **Back up** your existing saves somewhere safe first.
2. Click **`Import Saves`**:
   - If legacy saves are found at `%LOCALAPPDATA%\larp\data\7952987A\saves`, Faye offers a 1-click migration (**Yes** = import legacy saves, **No** = browse for another folder, **Cancel** = abort).
   - Otherwise a folder picker opens; choose your save folder. If you pick a parent folder containing `7952987A\saves` or `saves` (with no loose files at the root), Faye automatically uses the inner `saves` folder so `saves\saves\` can never happen.
   - The destination `%LOCALAPPDATA%\faye\data\7952987A\saves` is created automatically even before first launch. If it already contains files, they are backed up first to `%LOCALAPPDATA%\faye\data\7952987A\saves.bak-<yyyyMMdd-HHmmss>\`.
   - All files and subfolders are copied recursively, then a confirmation dialog shows the file count, destination, and backup path (if any).
3. Launch Faye and click **`Play`** — imported saves load automatically.

You can still copy saves manually into `%LOCALAPPDATA%\faye\data\7952987A\saves\` while the game is closed.

**Other important folders:**
- **Saves:** `%LOCALAPPDATA%\faye\data\7952987A\saves\`
- **In-game settings:** `%LOCALAPPDATA%\faye\data\7952987A\settings.ini`
- **Shader & pipeline caches:** `%LOCALAPPDATA%\faye\cache\` and `%LOCALAPPDATA%\faye\dxcache\`
- **Faye session logs:** `%LOCALAPPDATA%\faye\logs\` (or click **`Open Logs`** in `Faye.cmd`)
- **Data & Tools row:** **`Import Saves`**, **`Clear Shader Cache`**, **`Open Data Folder`** (`%LOCALAPPDATA%\faye\data`), and **`Open Logs`** (`%LOCALAPPDATA%\faye\logs`).

**`Clear Shader Cache` button:** Checks that `tequila` / `tequila-native` is not running, asks for confirmation, then deletes `%LOCALAPPDATA%\faye\cache`, `%LOCALAPPDATA%\faye\dxcache` (if present), and `<runtime>\native\render.pack`, `render.pack.from`, `render.pipelines`, `render.pipelines.from`, `prepared.txt`. Your saves and settings in `%LOCALAPPDATA%\faye\data` are **never touched**. It refreshes the Health Check / Readiness strip and reports the freed size in MiB.

### 4. Launch via CLI (`scripts\faye.ps1`)
```powershell
# Inspect resolved defaults and caller overrides
.\scripts\faye.ps1 config

# Optional one-time NVIDIA ReBAR driver profile (run in Administrator PowerShell)
.\scripts\faye.ps1 nvprofile

# First-run shader & pipeline precompile
.\scripts\faye.ps1 precompile -GameDir "D:\Games\GameFolder"

# Play with default 30 FPS lock, full Series S parity, Vanilla denoiser
.\scripts\faye.ps1 play -GameDir "D:\Games\GameFolder"

# Play with optional BEER + REBLUR (NRD v4.18.0) or 60 FPS cap
.\scripts\faye.ps1 play -Denoiser reblur
.\scripts\faye.ps1 play -Fps 60

# Follow live logs
.\scripts\faye.ps1 logs -Tail 200 -Follow
```

### 5. Building From Source
Requires Rust (`rustup`, MSVC toolchain) and Windows SDK `10.0.26100.0+` (`dxc.exe`).
```powershell
# Portable x86-64-v3 build + stage into dist\faye\
.\scripts\build-faye.ps1 -Lto thin -Stage

# Build clean redistributable release zip (dist\faye-v0.1.2-win64.zip + dist\SHA256SUMS.txt)
.\scripts\build-faye.ps1 -Lto fat -Stage -Package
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
| Local `space` Dealt Heap Soft Cap (MiB) | `FAYE_SPACE_LOCAL_CAP_MB` | `auto` (`1376`/`1312` on `≤6.25G`, `0` on `8G+`) | `0` (uncapped) |
| Physical `LocalRoom` Headroom Margin (MiB) | `FAYE_SPACE_SPILL_PHYS_MARGIN_MB` | `384` | `0` (legacy DXGI) |
| Texture Heap Size (MiB) | `FAYE_TEXTURE_HEAP_MB` | `auto` (`16`) | `8`, `16`, or `32` |
| PSO Cache Floor | `FAYE_PSO_FLOOR` | `5120` | `0` |
| Cooperative CPU Spin-Yield | `FAYE_HAND_OVER` | `0` (opt-in `1`) | `0` |
| High-Res Timer + `400 µs` Spin Tail | `FAYE_HIGH_RES_TIMER` | `1` | `0` |
| D3D Background Thread EcoQoS | `FAYE_CORE_POLICY` | `1` | `0` |
| Menu FPS Cap | `FAYE_MENU_FPS_CAP` | `30` | `0` |
| BEER Performance + NRD REBLUR | `FAYE_REBLUR` (or `-Denoiser reblur`) | `0` | `0` (zero overhead) |
| REBLUR Hit-Distance / Toksvig / Inline | `LARP_REBLUR_HITDIST` / `TOKSVIG` / `INLINE` | `1` / `1` / `1` | `0` |
| Steady Indirect Light (GI) | `LARP_STEADY_INDIRECT_LIGHT` (or `-SteadyGI`) | `0` | `0` |
| In-Game Overlay Theme | `LARP_OVERLAY_THEME` | `faye` | `sunset`, `obsidian`, `ember`, etc. |
| Warm LIFO Job Futex | `LARP_PC_FUTEX_WARM` | `1` | `0` |
| Low-RAM Compute PSO Retention | `LARP_PC_KEEP_COMPUTE` | `1` | `0` |
| RT Prebuild L2 / 2-Way Decode / Used-Only Binds | `LARP_PC_RT_V2` | `1` | `0` |
| Dynamic BLAS Unpacked IB Cache (32 MiB cap on <=6.5 GiB GPUs) | `LARP_RT_CACHE_IB` (`LARP_RT_CACHE_IB_MIB`) | `1` (`32` MiB) | `0` |
| Frame-Pacing VSync | `LARP_VSYNC` (or `-VSync off`) | `1` | `0` |
| Ignore Under-Budget Startup PDH `strayed` Spikes in `LocalRoom` | `FAYE_STRAYED_UNDER_BUDGET_GUARD` | `1` | `0` |
| `files_card` Preflight Defrag + Urgent-Drop Spare Heap | `LARP_PC_DEFRAG_PACE_OPT` | `1` | `0` |
| In-Place Barrier Coalescing | `LARP_PC_BARRIERS_IN_PLACE` | `1` | `0` |
| Barrier v2 Overlap Fast Path | `LARP_PC_BARRIER_V2` | `1` | `0` |
| Lockless 4 KiB `Uploads::small` Fast Path | `LARP_PC_TRANSFER_OPT` | `1` | `0` |
| Batched `views` Sweep | `LARP_PC_VIEWS_SWEEP_OPT` | `1` | `0` |
| Recorder Descriptor-Table Prefetch | `LARP_PC_PREFETCH_VIEWS` | `1` | `0` |
| `ONE_ROW=64` RT Mirror View Bounds | `LARP_PC_ROWS_END` | `1` | `0` |
| Non-ReBAR Staged Upload Fallback (RTX 20-series / ReBAR Off) | `LARP_PC_RENDER_SHARED` | unset (requires ReBAR) | `1` (opt-in staged CPU→VRAM copy; slower) |

---

## FAQ & Common Issues

**Do I need to add `tequila.exe` to Windows Graphics "High Performance" settings?**
No. Faye's startup preflight automatically detects and locks onto your discrete NVIDIA RTX GPU by adapter LUID — even on Optimus/dual-GPU laptops.

**Do I need NVIDIA Profile Inspector or manual NVIDIA Control Panel tweaks?**
No. Faye automatically applies DLSS Preset `K`, NVIDIA Reflex Boost, and a `2048 MiB` driver shader cache at launch. The only optional 1-time driver tweak is running `.\scripts\faye.ps1 nvprofile` **once as Administrator**, which writes NVIDIA's per-app ReBAR profile flags for `tequila.exe` automatically. (If you skip it, the game still runs fine — you'll just see a harmless `administrator required: -137` warning in the log.)

**`Faye.cmd` flashes and closes, or Windows SmartScreen blocks it.**
- Make sure you **extracted the entire `.zip`** first (do not double-click `Faye.cmd` inside Windows' zip preview).
- Extract to a short writable path like `C:\Games\Faye` (not `C:\Program Files` or a OneDrive-synced folder).
- If SmartScreen warns *"Windows protected your PC"*, click **More info → Run anyway**.

**Precompile Shaders is taking a long time — is it frozen?**
No. On a brand-new install, building `native\render.pack` and compiling all graphics & compute pipelines typically takes **5–15 minutes once** depending on your CPU. The WPF **Shader & Pipeline Compilation** dialog shows live step progress, percentage, pipeline count / ETA, and a streaming monospace log. Let it finish completely — if you cancel or skip straight to Play, the game will compile missing pipelines live during gameplay and stutter heavily. Cancelling saves partial progress; subsequent runs resume and launches start in seconds once complete.

**How do I check if Resizable BAR (ReBAR) is enabled?**
Open **NVIDIA Control Panel → Help → System Information** and look for **Resizable BAR: Yes**. Resizable BAR + Above 4G Decoding in BIOS is required by default for Native `GPU_UPLOAD`. On GPUs without ReBAR (such as stock RTX 20-series), add `LARP_PC_RENDER_SHARED=1` in the launcher's **Extra Env Vars** box to opt into the slower staged CPU→VRAM copy fallback.

**My game crashes or stutters badly on 16 GB RAM.**
Check **Windows Settings → System → About → Advanced system settings → Performance → Virtual Memory** and make sure the pagefile is **System Managed** (or at least `32–64 GB` on an NVMe SSD). Disabling or shrinking the pagefile on 16 GB RAM breaks `space` L0 spill headroom (`FAYE_SPILL_RAM_FLOOR_MB=512`). Also close heavy background browsers/apps before playing.

**The image looks blurry / DLSS isn't turning on.**
That means `dlss\nvngx_dlss.dll` is missing (falling back to engine TAAU) or your NVIDIA driver is older than `576.00`. Update your GPU driver, then open `Faye.cmd` → **Runtimes** → click **`Download Required Runtimes`**, and verify **Health Check** shows `NVIDIA DLSS: PASS`.

**I copied my saves before launching and the folder didn't exist / saves didn't show up.**
Use the **`Import Saves`** button on the **Launch & Settings** tab — it creates `%LOCALAPPDATA%\faye\data\7952987A\saves\` automatically, migrates legacy `%LOCALAPPDATA%\larp` saves in one click, auto-un-nests `7952987A\saves` / `saves` folders, and backs up any existing saves before copying. Make sure the game is closed while importing.

**I changed a bunch of settings and want to go back to Faye defaults.**
- **In the launcher (`Faye.cmd`):** Click **`Reset Defaults`** (resets launcher overrides and optionally backs up + resets in-game `settings.ini` while keeping your Game Folder).
- **In-game (`F10`):** Press **`Space`** (or gamepad **`X`**) to reset one highlighted row, **`F`** (or gamepad **`Y`**) to reset all settings, or select **`Native → Reset to Faye Defaults`**. Only your own modifications are highlighted in purple; everything else is Faye's built-in Xbox Series S 1:1 default.

**Do I need `Prosecco-Reblur.dll`?**
No — it is 100% optional. Faye defaults to **Vanilla** (`-Denoiser vanilla`), which is faster (`+2.8–3.2 FPS`) and needs no extra DLL. Only grab `Prosecco-Reblur.dll` if you want to test NRD v4.18.0 specular denoising (`-Denoiser reblur`).

**What are the in-game hotkeys, and how do I report a bug?**
- **`F9`**: Cycles the Faye performance overlay (`Full` mode shows `FAYE 6GB   Evict · Compact · SG` live VRAM telemetry).
- **`F10`**: Opens the in-game graphics & Native settings menu.
- **Bug reports:** Open `Faye.cmd` → **Health Check** → click **`Copy Sanitized Report`** (automatically redacts your Windows username), and attach your latest log from **`Open Logs`** (`%LOCALAPPDATA%\faye\logs\`).

---

## License & Credits

Faye is licensed under the **GNU General Public License v3.0 or later** — see [LICENSE](LICENSE) and [ATTRIBUTION.md](ATTRIBUTION.md) for full upstream and community credits.
