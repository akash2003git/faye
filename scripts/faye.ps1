<#
.SYNOPSIS
Faye v0.1.2 CLI runner for Windows D3D12 Native compatibility layer (6 GB VRAM RTX 20/30-series & 16 GB RAM Edition).
.DESCRIPTION
Applies the verified 6 GB VRAM + 16 GB RAM environment defaults (loading saved defaults from `faye.ini`
when present, while preserving caller-set process environment overrides and explicit CLI flags) and
dispatches `play`, `precompile`, `pack`, `nvprofile`, `logs`, or `config` to `tequila.exe`.
.PARAMETER Command
Subcommand to run: `play`, `precompile`, `pack`, `nvprofile`, `logs`, or `config`.
.PARAMETER Profile
Visual/upscaling profile: `series-s` (default: DLSS Quality 720p->1080p) or `balanced` (DLSS Balanced).
.PARAMETER Denoiser
RT denoiser mode: `vanilla` (default — fastest), `reblur` (optional BEER + NRD v4.18.0 REBLUR), `rr`, or `rr-force`.
.PARAMETER VSync
Enable LARP_VSYNC=1 (default: on — prevents 30 FPS tearing; pass off to disable).
.PARAMETER Fps
Target frame rate cap (`30` default; accepts `0` for uncapped or `20..240`).
.PARAMETER TextureHeapMb
Texture heap size override in MiB: `auto` (default, 16 MiB), `8`, `16`, or `32`.
.PARAMETER SteadyGI
Enable `LARP_STEADY_INDIRECT_LIGHT=1` (off by default).
.PARAMETER GameDir
Path to the Xbox v1.0.2.1 game installation (containing `game_scarlett_master.exe`).
Resolved in order: `-GameDir` -> `$env:LARP_GAME_DIR` -> `faye.ini`.
.PARAMETER TargetDir
Cargo output directory containing `tequila.exe` (when running from a source checkout).
.PARAMETER Jobs
Worker thread count for `precompile` / `pack` (0 = tool default).
.PARAMETER Tail
Number of lines to display for `logs` (default 120).
.PARAMETER Follow
Continuously follow the active log file in `logs` mode.
.PARAMETER DryRun
Print the resolved environment and command without executing `tequila.exe`.
.EXAMPLE
.\scripts\faye.ps1 config
.EXAMPLE
.\scripts\faye.ps1 precompile -GameDir "D:\Games\GameFolder"
.EXAMPLE
.\scripts\faye.ps1 play -Profile series-s -Denoiser vanilla -Fps 30
.EXAMPLE
.\scripts\faye.ps1 logs -Tail 200 -Follow
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('play', 'precompile', 'pack', 'nvprofile', 'logs', 'config')]
    [string]$Command = 'config',

    [ValidateSet('series-s', 'balanced')]
    [string]$Profile = 'series-s',

    [ValidateSet('vanilla', 'reblur', 'rr', 'rr-force')]
    [string]$Denoiser = 'vanilla',

    [ValidateSet('on', 'off')]
    [string]$VSync = 'on',

    [ValidateScript({ $_ -eq 0 -or ($_ -ge 20 -and $_ -le 240) })]
    [int]$Fps = 30,

    [ValidateSet('auto', '8', '16', '32')]
    [string]$TextureHeapMb = 'auto',

    [switch]$SteadyGI,

    [string]$GameDir = '',
    [string]$TargetDir = $env:CARGO_TARGET_DIR,
    [int]$Jobs = 0,
    [int]$Tail = 120,
    [switch]$Follow,
    [switch]$DryRun,
    [switch]$Help,

    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$ExtraArgs
)

$ErrorActionPreference = 'Stop'
if ($Help) {
    Get-Help $PSCommandPath -Detailed
    return
}

$RepoRoot = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '..')).FullName
$TargetTriple = 'x86_64-pc-windows-msvc'
if (-not $TargetDir) { $TargetDir = Join-Path $RepoRoot 'target' }
$TargetDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($TargetDir)

# Read optional persisted user settings from faye.ini (CLI flags & caller env vars take precedence).
$IniPath = Join-Path $RepoRoot 'faye.ini'
$ini = @{}
if (Test-Path -LiteralPath $IniPath -PathType Leaf) {
    foreach ($raw in Get-Content -LiteralPath $IniPath -ErrorAction SilentlyContinue) {
        $line = $raw.Trim()
        if (-not $line -or $line.StartsWith('#') -or $line.StartsWith(';') -or $line.StartsWith('[')) { continue }
        $idx = $line.IndexOf('=')
        if ($idx -gt 0) {
            $ini[$line.Substring(0, $idx).Trim()] = $line.Substring($idx + 1).Trim()
        }
    }
}

if (-not $PSBoundParameters.ContainsKey('GameDir') -or -not $GameDir) {
    if ($env:LARP_GAME_DIR) { $GameDir = $env:LARP_GAME_DIR }
    elseif ($ini['GameDir']) { $GameDir = $ini['GameDir'] }
}
if (-not $PSBoundParameters.ContainsKey('Fps') -and $ini['Fps']) {
    $parsedFps = 0
    if ([int]::TryParse($ini['Fps'], [ref]$parsedFps) -and ($parsedFps -eq 0 -or ($parsedFps -ge 20 -and $parsedFps -le 240))) {
        $Fps = $parsedFps
    }
}
if (-not $PSBoundParameters.ContainsKey('Denoiser') -and $ini['Denoiser'] -in @('vanilla', 'reblur', 'rr', 'rr-force')) {
    $Denoiser = $ini['Denoiser']
}
if (-not $PSBoundParameters.ContainsKey('VSync') -and $ini['VSync']) {
    if ($ini['VSync'] -in @('0', 'off', 'false')) {
        $VSync = 'off'
    } elseif ($ini['VSync'] -in @('1', 'on', 'true')) {
        $VSync = 'on'
    }
}
if (-not $PSBoundParameters.ContainsKey('TextureHeapMb') -and $ini['TextureHeapMb'] -in @('auto', '8', '16', '32')) {
    $TextureHeapMb = $ini['TextureHeapMb']
}
if (-not $PSBoundParameters.ContainsKey('SteadyGI') -and $ini['SteadyGI'] -eq '1') {
    $SteadyGI = $true
}

function Resolve-CliExe {
    $candidates = @(
        (Join-Path $RepoRoot 'tequila.exe'),
        (Join-Path $RepoRoot 'dist\faye\tequila.exe'),
        (Join-Path $TargetDir "$TargetTriple\release\tequila.exe"),
        (Join-Path $TargetDir 'release\tequila.exe')
    )
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c -PathType Leaf) { return $c }
    }
    return $null
}

function Resolve-RuntimeRoot {
    if (Test-Path -LiteralPath (Join-Path $RepoRoot 'tequila.exe') -PathType Leaf) { return $RepoRoot }
    $staged = Join-Path $RepoRoot 'dist\faye'
    if (Test-Path -LiteralPath $staged -PathType Container) { return $staged }
    return $RepoRoot
}

$RuntimeRoot = Resolve-RuntimeRoot
$FayeLogDir = Join-Path $env:LOCALAPPDATA 'faye\logs'

# Export ONLY low-level engine / 6 GB VRAM / pacing switches (NOT F10 graphics menu toggles).
# Faye's 1:1 Xbox Series S graphics defaults (1080p SDR, 30 FPS, DLSS Quality K, 0.2 RCAS,
# Reflex Boost, stable mip bias, Full textures, 16x AF, 100% world, Hardware RT, RR off) are
# built directly into Rust so F10 rows remain freely editable unless explicitly overridden.
$fayeEnv = [ordered]@{
    LARP_ENGINE                     = 'native'
    LARP_GAME_DIR                   = $GameDir
    LARP_DATA_DIR                   = (Join-Path $env:LOCALAPPDATA 'faye\data')
    LARP_CACHE_DIR                  = (Join-Path $env:LOCALAPPDATA 'faye\cache')
    # Phase 1: 6 GB VRAM Survival (5-tier WDDM residency, closed-loop SpillGuard, WDDM reservation,
    # cold/boot-orphan RT demotion, zombie view reaper, steady areas, and 16 GB RAM DXCache trim).
    LARP_PC_VRAM_6GB_OPT            = '0'
    LARP_RESIDENCY_PRIORITY         = '1'
    LARP_PC_SPILL_TRIM              = '1'
    LARP_PC_ADAPTIVE_PACE           = '1'
    LARP_COLD_RTDS_DEMOTE           = '1'
    FAYE_STALE_RT_DEMOTE            = '1'
    FAYE_VRAM_RESERVE               = '1'
    LARP_REAP_ZOMBIE_VIEWS          = '1'
    FAYE_STEADY_AREAS               = '1'
    FAYE_RAM_TRIM                   = '1'
    LARP_RAM_TRIM                   = 'driver-cache'
    FAYE_SPILL_RAM_FLOOR_MB         = '512'
    FAYE_SPACE_COMPACT              = '1'
    FAYE_SPACE_SPILL_PHYS_MARGIN_MB = '384'
    FAYE_PSO_FLOOR                  = '5120'
    # Phase 2: Zero-Loss GPU, CPU & Frame-Pacing Headroom.
    FAYE_HAND_OVER                  = '0'
    FAYE_HIGH_RES_TIMER             = '1'
    FAYE_CORE_POLICY                = '1'
    FAYE_MENU_FPS_CAP               = '30'
    LARP_PC_STATIC_ANISO            = '1'
    LARP_CSM_NO_HALFRES             = '1'
    LARP_RT_STEADY_OBJECTS          = '1'
    LARP_VSYNC                      = $(if ($VSync -eq 'on') { '1' } else { '0' })
    # Phase 3: Optical Fidelity & Denoising (opt-in Steady GI + BEER + REBLUR).
    FAYE_REBLUR                     = '0'
    LARP_STEADY_INDIRECT_LIGHT      = $(if ($SteadyGI) { '1' } else { '0' })
}

# Export graphics overrides ONLY when the user explicitly chose a non-default option.
if ($Fps -ne 30) {
    $fayeEnv['LARP_FRAME_RATE'] = $Fps.ToString()
}
if ($Profile -eq 'balanced') {
    $fayeEnv['LARP_UPSCALER_SCALE'] = '0.58'
}
if ($TextureHeapMb -ne 'auto') {
    $fayeEnv['FAYE_TEXTURE_HEAP_MB'] = $TextureHeapMb
}

# Leave FAYE_SPACE_LOCAL_CAP_MB unset (auto) by default so space.rs enforces 1504/1408 MiB on <=6.25 GiB GPUs
# and 0 (uncapped) on 8+ GiB GPUs; honor caller overrides when explicitly set.
$callerLocalCap = [Environment]::GetEnvironmentVariable('FAYE_SPACE_LOCAL_CAP_MB', 'Process')
if (-not [string]::IsNullOrEmpty($callerLocalCap)) {
    $fayeEnv['FAYE_SPACE_LOCAL_CAP_MB'] = $callerLocalCap
}

$dlssDir = Join-Path $RuntimeRoot 'dlss'
if (-not $env:LARP_DLSS_PATH -and (Test-Path -LiteralPath (Join-Path $dlssDir 'nvngx_dlss.dll') -PathType Leaf)) {
    $fayeEnv['LARP_DLSS_PATH'] = $dlssDir
}

switch ($Denoiser) {
    'vanilla' {
        $fayeEnv['FAYE_REBLUR'] = '0'
    }
    'reblur' {
        $fayeEnv['FAYE_REBLUR'] = '1'
        $fayeEnv['LARP_REBLUR_HITDIST'] = '1'
        $fayeEnv['LARP_REBLUR_TOKSVIG'] = '1'
        $reblurDll = Join-Path $RuntimeRoot 'native\Prosecco-Reblur.dll'
        if (-not (Test-Path -LiteralPath $reblurDll -PathType Leaf)) {
            Write-Warning "Prosecco-Reblur.dll not found at '$reblurDll'. Drop Prosecco-Reblur.dll into native\ or run with -Denoiser vanilla."
        }
    }
    'rr' {
        $fayeEnv['LARP_RR'] = 'on'
        $fayeEnv['FAYE_REBLUR'] = '0'
        Write-Host '  Note: LARP_RR=on auto-pauses on <9.5 GiB GPUs under VRAM pressure; use -Denoiser rr-force to override.' -ForegroundColor DarkYellow
    }
    'rr-force' {
        $fayeEnv['LARP_RR'] = 'force'
        $fayeEnv['FAYE_REBLUR'] = '0'
    }
}

# Preserve caller-set process environment overrides (e.g. $env:FAYE_* / $env:LARP_PC_*),
# unless explicitly forced by a CLI flag (-Profile, -Denoiser, -Fps, -TextureHeapMb, -SteadyGI, -GameDir).
$cliForced = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
if ($PSBoundParameters.ContainsKey('GameDir'))       { [void]$cliForced.Add('LARP_GAME_DIR') }
if ($PSBoundParameters.ContainsKey('Profile'))       { [void]$cliForced.Add('LARP_UPSCALER_SCALE') }
if ($PSBoundParameters.ContainsKey('Fps'))           { [void]$cliForced.Add('LARP_FRAME_RATE') }
if ($PSBoundParameters.ContainsKey('TextureHeapMb')) { [void]$cliForced.Add('FAYE_TEXTURE_HEAP_MB') }
if ($PSBoundParameters.ContainsKey('SteadyGI'))      { [void]$cliForced.Add('LARP_STEADY_INDIRECT_LIGHT') }
if ($PSBoundParameters.ContainsKey('VSync'))         { [void]$cliForced.Add('LARP_VSYNC') }
if ($PSBoundParameters.ContainsKey('Denoiser')) {
    foreach ($dk in @('LARP_RR', 'LARP_RR_RAW_TITLE', 'FAYE_REBLUR', 'LARP_REBLUR_HITDIST', 'LARP_REBLUR_TOKSVIG')) {
        [void]$cliForced.Add($dk)
    }
}
$callerOverrides = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
foreach ($k in @($fayeEnv.Keys)) {
    if (-not $cliForced.Contains($k)) {
        $existing = [Environment]::GetEnvironmentVariable($k, 'Process')
        if (-not [string]::IsNullOrEmpty($existing)) {
            $fayeEnv[$k] = $existing
            [void]$callerOverrides.Add($k)
        }
    }
}

function Invoke-WithFayeEnv([string]$ExePath, [string[]]$CliArgs) {
    if ($DryRun) {
        Write-Host "[DryRun] $ExePath $($CliArgs -join ' ')" -ForegroundColor Yellow
        return
    }
    foreach ($dirKey in @('LARP_DATA_DIR', 'LARP_CACHE_DIR')) {
        if ($fayeEnv.Contains($dirKey) -and -not [string]::IsNullOrEmpty($fayeEnv[$dirKey])) {
            New-Item -ItemType Directory -Force -Path $fayeEnv[$dirKey] | Out-Null
        }
    }
    $saved = @{}
    foreach ($k in $fayeEnv.Keys) {
        $saved[$k] = [Environment]::GetEnvironmentVariable($k, 'Process')
        if ([string]::IsNullOrEmpty($fayeEnv[$k])) {
            Remove-Item -LiteralPath "Env:$k" -ErrorAction SilentlyContinue
        } else {
            [Environment]::SetEnvironmentVariable($k, $fayeEnv[$k], 'Process')
        }
    }
    try {
        & $ExePath @CliArgs
        if ($LASTEXITCODE -ne 0) {
            exit $LASTEXITCODE
        }
    } finally {
        foreach ($k in $saved.Keys) {
            if ($null -eq $saved[$k]) {
                Remove-Item -LiteralPath "Env:$k" -ErrorAction SilentlyContinue
            } else {
                [Environment]::SetEnvironmentVariable($k, $saved[$k], 'Process')
            }
        }
    }
}

function Require-GameDir {
    if (-not $GameDir) {
        throw "Game directory not set. Pass -GameDir '<path>', set LARP_GAME_DIR, or save it in faye.ini via Faye.cmd."
    }
    $gameExe = Join-Path $GameDir 'game_scarlett_master.exe'
    if (-not $DryRun -and -not (Test-Path -LiteralPath $gameExe -PathType Leaf)) {
        throw "game_scarlett_master.exe not found at '$gameExe'. Pass -GameDir or configure it in Faye.cmd."
    }
    return $gameExe
}

Write-Host "=== FAYE v0.1.2 | $Command | profile=$Profile | fps=$Fps | denoiser=$Denoiser | vsync=$VSync ===" -ForegroundColor Magenta

switch ($Command) {
    'config' {
        $cliExe = Resolve-CliExe
        $gameState = if (-not $GameDir) { 'NOT SET (pass -GameDir or use Faye.cmd)' } elseif (Test-Path -LiteralPath $GameDir) { 'OK' } else { 'MISSING' }
        Write-Host "  Base Profile: Xbox Series S 1:1 Parity (Faye built-in defaults: 1080p SDR, 30 FPS, DLSS Quality K, 0.2 RCAS, Reflex Boost, Full Textures, 16x AF, 100% World, Hardware RT)" -ForegroundColor Yellow
        Write-Host "  GameDir:      $(if ($GameDir) { $GameDir } else { '<unset>' }) ($gameState)"
        Write-Host "  CLI Bin:      $(if ($cliExe) { $cliExe } else { 'NOT BUILT (run .\scripts\build-faye.ps1)' })"
        Write-Host "`n  Active Runtime Switches & Explicit Overrides:" -ForegroundColor Cyan
        foreach ($k in $fayeEnv.Keys) {
            $tag = if ($callerOverrides.Contains($k)) { '  [caller override]' } else { '' }
            Write-Host ("    {0,-32} = {1}{2}" -f $k, $fayeEnv[$k], $tag)
        }
        if (-not $fayeEnv.Contains('FAYE_SPACE_LOCAL_CAP_MB')) {
            Write-Host ("    {0,-32} = auto (1504/1408 on <=6.25 GiB, 0 on 8+ GiB)" -f 'FAYE_SPACE_LOCAL_CAP_MB')
        }
        if ($cliExe -and -not $DryRun) {
            Write-Host "`n  Runtime Config Check:" -ForegroundColor Cyan
            Invoke-WithFayeEnv $cliExe @('config')
        }
    }

    'play' {
        $cliExe = Resolve-CliExe
        if (-not $cliExe) { throw "tequila.exe not found. Run '.\scripts\build-faye.ps1' first." }
        $gameExe = Require-GameDir
        $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
        $logPath = Join-Path $FayeLogDir "faye-$stamp.log"
        if (-not $DryRun) {
            New-Item -ItemType Directory -Force -Path $FayeLogDir | Out-Null
        }
        $fayeEnv['LARP_LOG_FILE'] = $logPath
        Write-Host "  LogFile:   $logPath" -ForegroundColor DarkGray
        $cliArgs = @('run', $gameExe, '--execute', '--console', 'series-s')
        if ($ExtraArgs) { $cliArgs += $ExtraArgs }
        Invoke-WithFayeEnv $cliExe $cliArgs
    }

    'nvprofile' {
        $cliExe = Resolve-CliExe
        if (-not $cliExe) { throw "tequila.exe not found. Run '.\scripts\build-faye.ps1' first." }
        $cliArgs = @('nvprofile')
        if (-not ($ExtraArgs -and ($ExtraArgs -contains '--dxcache'))) {
            $cliArgs += @('--dxcache', (Join-Path $env:LOCALAPPDATA 'faye\dxcache'))
        }
        if ($ExtraArgs) { $cliArgs += $ExtraArgs }
        Invoke-WithFayeEnv $cliExe $cliArgs
    }

    'precompile' {
        $cliExe = Resolve-CliExe
        if (-not $cliExe) { throw "tequila.exe not found. Run '.\scripts\build-faye.ps1' first." }
        [void](Require-GameDir)
        $cliArgs = @('prepare-shaders', '--native', $GameDir)
        if ($Jobs -gt 0) { $cliArgs += @('--jobs', $Jobs.ToString()) }
        if ($ExtraArgs) { $cliArgs += $ExtraArgs }
        Invoke-WithFayeEnv $cliExe $cliArgs
    }

    'pack' {
        $cliExe = Resolve-CliExe
        if (-not $cliExe) { throw "tequila.exe not found. Run '.\scripts\build-faye.ps1' first." }
        [void](Require-GameDir)
        Write-Host "  Building/updating native render.pack and shader cache for $GameDir..." -ForegroundColor Cyan
        $cliArgs = @('prepare-shaders', '--native', $GameDir)
        if ($Jobs -gt 0) { $cliArgs += @('--jobs', $Jobs.ToString()) }
        if ($ExtraArgs) { $cliArgs += $ExtraArgs }
        Invoke-WithFayeEnv $cliExe $cliArgs
    }

    'logs' {
        $searchRoots = @(
            $FayeLogDir,
            (Join-Path $env:LOCALAPPDATA 'faye\data'),
            $fayeEnv['LARP_DATA_DIR'],
            (Join-Path $RepoRoot 'logs'),
            (Join-Path $env:LOCALAPPDATA 'larp\data'),
            (Join-Path $env:LOCALAPPDATA 'larp\logs'),
            (Join-Path $env:LOCALAPPDATA 'Tequila\logs'),
            (Join-Path $env:LOCALAPPDATA 'Tequila')
        ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique

        $logFile = $searchRoots |
            ForEach-Object { Get-ChildItem -LiteralPath $_ -Filter '*.log' -File -Recurse -Depth 2 -ErrorAction SilentlyContinue } |
            Sort-Object LastWriteTimeUtc -Descending |
            Select-Object -First 1

        if (-not $logFile) {
            Write-Warning "No .log files found under: $($searchRoots -join ', ')"
            return
        }
        Write-Host "  Log: $($logFile.FullName) ($($logFile.LastWriteTime))" -ForegroundColor Yellow
        if ($Follow) {
            Get-Content -LiteralPath $logFile.FullName -Tail $Tail -Wait
        } else {
            Get-Content -LiteralPath $logFile.FullName -Tail $Tail
        }
    }
}
