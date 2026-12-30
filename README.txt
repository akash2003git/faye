================================================================================
FAYE v0.1.0 - Windows D3D12 Compatibility Layer (6 GB RTX 20/30 Edition)
================================================================================

Faye is a lightweight, zero-bloat Windows D3D12 compatibility layer built on
Tequila v0.8.2, tuned for 6 GB VRAM NVIDIA RTX 20/30-series GPUs and 16 GB RAM
Windows PCs at full uncut Xbox Series S 1:1 visual parity (1920x1080 SDR,
720p->1080p DLSS Quality Preset K, Full Textures, 16x AF, 100% Draw/Crowd/
Traffic, Hardware RT ON, Medium Shadows & GI, 30 FPS default).

License: GNU General Public License v3.0 or later (see LICENSE & ATTRIBUTION.md).
No game files, copyrighted assets, or proprietary SDK DLLs are included.

HONEST HARDWARE NOTE:
Faye v0.1.0 was tested exclusively on a 6 GB RTX 3060 Laptop GPU + i7-11800H +
16 GB RAM. 8 GB+ GPUs have NOT been benchmarked yet (base Tequila v0.8.2 may be
equal or faster on 8 GB+ cards). On >6.25 GiB GPUs, Faye automatically disables
its 6 GB local VRAM soft cap.

--------------------------------------------------------------------------------
1. QUICKSTART (FRESH INSTALL)
--------------------------------------------------------------------------------
Prerequisites:
  - Legal Xbox v1.0.2.1 game files (folder containing game_scarlett_master.exe)
  - Windows 10/11 x64, AVX2 CPU, 16 GB+ RAM (Pagefile left on System Managed)
  - NVIDIA RTX GPU with Driver 576.00+ (Resizable BAR ON in BIOS recommended)
  - ~6 GB free disk space for compiled shaders and pipeline cache

Steps:
  1. EXTRACT THE ENTIRE ZIP to a short writable folder like C:\Games\Faye
     (Do NOT run Faye.cmd from inside the zip, and avoid C:\Program Files,
     OneDrive folders, or extracting inside your game files folder.)

  2. DOUBLE-CLICK Faye.cmd.
     If Windows SmartScreen shows "Windows protected your PC", click:
     "More info" -> "Run anyway".

  3. DOWNLOAD OFFICIAL RUNTIMES:
     Open the "Runtimes" tab -> click "Download Required Runtimes".
     This fetches and SHA-256-verifies Microsoft D3D12 Agility SDK 1.620.2
     and NVIDIA DLSS 310.9.16 directly from official sources.

  4. SET GAME FOLDER & CHECK HEALTH:
     Go to "Launch & Settings" -> click "Browse..." -> select your game folder
     containing game_scarlett_master.exe.
     Open the "Health Check" tab and verify all required checks show PASS.

  5. PRECOMPILE SHADERS (ONE-TIME, ~5-15 MINUTES):
     Click "Precompile Shaders" and wait until it finishes completely.
     This builds native\render.pack and precompiles graphics + compute
     pipelines so you do not get heavy shader compilation stutter in-game.

  6. PLAY:
     Click "Play"! All Xbox Series S 1:1 parity settings are built in by
     default.

  Optional 1-time tweak (ReBAR users):
     Open PowerShell as Administrator in the Faye folder and run:
       .\scripts\faye.ps1 nvprofile
     This sets NVIDIA's per-app ReBAR profile flags for tequila.exe
     automatically (no NVIDIA Profile Inspector needed).

--------------------------------------------------------------------------------
2. HOW TO COPY / TRANSFER EXISTING SAVES
--------------------------------------------------------------------------------
Faye v0.1.0 does not have an Import Saves button yet (planned for v0.1.1).
The save folder is created on first launch, so follow this exact order:

  1. Launch the game ONCE through Faye.cmd until you reach the title screen,
     then close the game completely.
  2. Keep a backup copy of your existing saves somewhere safe first.
  3. Press Win + R, type:
       %LOCALAPPDATA%\larp\data\7952987A\saves
     and press Enter.
  4. Copy your existing save files/subfolders into that folder (same format
     as Tequila / VODKA / Prosecco Native). Make sure you do NOT accidentally
     create a nested saves\saves\ folder.
  5. Launch Faye again — your saves will load automatically.

Useful Paths:
  - Saves:    %LOCALAPPDATA%\larp\data\7952987A\saves\
  - Settings: %LOCALAPPDATA%\larp\data\7952987A\settings.ini
  - Caches:   %LOCALAPPDATA%\larp\cache\  and  %LOCALAPPDATA%\larp\dxcache\
  - Logs:     %LOCALAPPDATA%\faye\logs\   (or click "Open Logs" in Faye.cmd)

--------------------------------------------------------------------------------
3. FAQ & COMMON ISSUES
--------------------------------------------------------------------------------
Q: Do I need to add tequila.exe to Windows "High Performance GPU" settings?
A: No. Faye automatically detects and locks onto your discrete NVIDIA RTX GPU
   by adapter LUID, even on Optimus/dual-GPU laptops.

Q: Do I need NVIDIA Profile Inspector or manual NVIDIA Control Panel tweaks?
A: No. Faye automatically requests DLSS Preset K, Reflex Boost, and a 2048 MiB
   driver cache. Only optional tweak: run `.\scripts\faye.ps1 nvprofile` once
   as Administrator to apply NVIDIA ReBAR driver flags automatically.

Q: Faye.cmd flashes and closes immediately.
A: Make sure you extracted the whole zip into a normal folder like C:\Games\Faye
   (not running inside the zip, Program Files, or OneDrive).

Q: Precompile Shaders looks stuck — is it frozen?
A: No. First-time shader pack + full pipeline compilation takes ~5-15 minutes
   depending on your CPU. Wait for it to finish; skipping it causes heavy live
   stutter in-game. Future launches take seconds.

Q: How do I check if Resizable BAR (ReBAR) is ON?
A: Open NVIDIA Control Panel -> Help -> System Information -> look for
   "Resizable BAR: Yes". Faye still runs with ReBAR off, just faster with it ON.

Q: Crashing or heavy stuttering on 16 GB RAM?
A: Make sure Windows Virtual Memory (Pagefile) is set to "System Managed" (or
   32-64 GB on SSD). Never disable the pagefile on 16 GB systems. Close heavy
   browsers/apps in the background.

Q: Image looks blurry / DLSS is not active.
A: Update your NVIDIA driver to 576.00+, open Faye.cmd -> Runtimes -> click
   "Download Required Runtimes", and confirm Health Check shows DLSS: PASS.

Q: How do I reset settings if I changed something and broke it?
A: - In Faye.cmd: click "Reset Defaults" (keeps your Game Folder).
   - In-game (F10): press Space (or gamepad X) to reset one row, F (or Y) to
     reset all settings, or choose Native -> Reset to Faye Defaults.

Q: Do I need Prosecco-Reblur.dll?
A: No, it is completely optional. Default "Vanilla" denoiser is faster and needs
   no extra DLL.

Q: What are the in-game hotkeys and how do I report an issue?
A: - F9:  Toggle performance overlay (Full mode shows live 6 GB VRAM telemetry).
   - F10: Open in-game graphics & Native settings menu.
   - Issues: In Faye.cmd -> Health Check -> click "Copy Sanitized Report"
     (redacts your Windows username) and attach your latest log from Open Logs.

For full benchmarks, CLI flags, and runtime kill-switches, see README.md.
