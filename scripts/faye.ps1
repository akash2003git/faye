<#
.SYNOPSIS
Faye CLI runner for GTA VI PC Native (i7-11800H + RTX 3060 Laptop 6 GB, 1080p SDR, 30 FPS Series S parity).
.DESCRIPTION
Applies the verified RTX 3060 6 GB + i7-11800H environment defaults and dispatches `play`, `precompile`,
`pack`, `logs`, or `config` to the built `tequila.exe` CLI.
.PARAMETER Command
Subcommand to run: `play`, `precompile`, `pack`, `logs`, or `config`.
.PARAMETER Profile
Visual/upscaling profile: `series-s` (default: DLSS Quality 720p->1080p) or `balanced` (DLSS Balanced).
.PARAMETER Denoiser
RT denoiser mode: `vanilla` (default), `reblur` (Phase 3 BEER + REBLUR), or `rr` (DLSS Ray Reconstruction).
.PARAMETER GameDir
Path to the Xbox 1.0.2.1 game installation. Defaults to `LARP_GAME_DIR`, else
`C:\Users\Akash Tayade\Games\GTA6\GTA6.Xbox.v1.0.2.1-CYBERLEEK`.
.PARAMETER TargetDir
Cargo output directory containing `tequila.exe`. Defaults to `CARGO_TARGET_DIR`, else `<repo>\target`.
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
.\scripts\faye.ps1 precompile
.EXAMPLE
.\scripts\faye.ps1 play -Profile series-s -Denoiser vanilla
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

    [switch]$SteadyGI,

    [string]$GameDir = $env:LARP_GAME_DIR,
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
$DefaultGameDir = 'C:\Users\Akash Tayade\Games\GTA6\GTA6.Xbox.v1.0.2.1-CYBERLEEK'

if (-not $GameDir) { $GameDir = $DefaultGameDir }
if (-not $TargetDir) { $TargetDir = Join-Path $RepoRoot 'target' }
$TargetDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($TargetDir)

function Resolve-CliExe {
    $candidates = @(
        (Join-Path $RepoRoot 'dist\faye\tequila.exe'),
        (Join-Path $TargetDir "$TargetTriple\release\tequila.exe"),
        (Join-Path $TargetDir 'release\tequila.exe')
    )
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c -PathType Leaf) { return $c }
    }
    return $null
}

# Build the RTX 3060 6 GB + i7-11800H baseline environment (SPEC.md Visual Parity Contract).
# LARP_UPSCALER_SCALE expects a numeric scale factor in [0.33, 1.0] (not text preset names):
# 0.6667 = DLSS Quality (1280x720 -> 1920x1080), 0.58 = DLSS Balanced.
$upscalerScale = if ($Profile -eq 'balanced') { '0.58' } else { '0.6667' }

$FayeLogDir = Join-Path $env:LOCALAPPDATA 'faye\logs'

$fayeEnv = [ordered]@{
    LARP_ENGINE            = 'native'
    LARP_GAME_DIR          = $GameDir
    LARP_RESOLUTION        = '1920x1080'
    LARP_HDR               = 'off'
    LARP_FRAME_RATE        = '30'
    LARP_UPSCALER          = 'dlss'
    LARP_UPSCALER_SCALE    = $upscalerScale
    LARP_DLSS_PRESET       = 'k'
    LARP_FSR4_INT8         = 'off'
    LARP_FRAME_GENERATION   = 'off'
    LARP_SHARPENING         = '0.2'
    LARP_REFLEX             = 'boost'
    LARP_MIP_BIAS          = 'stable'
    LARP_TEXTURE_DETAIL    = 'full'
    LARP_ANISO             = '16'
    LARP_ANISO_ALL         = '1'
    # Visual Parity guards (prevent stale settings.ini values from degrading Series S parity).
    LARP_DRAW_SCALE         = '100%'
    LARP_CROWD_DENSITY      = '100%'
    LARP_TRAFFIC_DENSITY    = '100%'
    LARP_RAY_TRACING        = 'hardware'
    # Phase 1: 6 GB VRAM Survival (5-tier WDDM residency, closed-loop SpillGuard, WDDM reservation,
    # cold/boot-orphan RT demotion, zombie view reaper, steady areas, and 16 GB RAM DXCache trim).
    LARP_PC_VRAM_6GB_OPT    = '0'
    LARP_RESIDENCY_PRIORITY = '1'
    LARP_PC_SPILL_TRIM      = '1'
    LARP_PC_ADAPTIVE_PACE   = '1'
    LARP_COLD_RTDS_DEMOTE   = '1'
    FAYE_STALE_RT_DEMOTE    = '1'
    FAYE_VRAM_RESERVE       = '1'
    LARP_REAP_ZOMBIE_VIEWS  = '1'
    FAYE_STEADY_AREAS       = '1'
    FAYE_RAM_TRIM           = '1'
    LARP_RAM_TRIM           = 'driver-cache'
    FAYE_SPILL_RAM_FLOOR_MB = '512'
    FAYE_SPACE_COMPACT      = '1'
    FAYE_SPACE_SPILL_PHYS_MARGIN_MB = '384'
    FAYE_SPACE_LOCAL_CAP_MB = $(if ($Denoiser -eq 'reblur') { '1408' } else { '1536' })
    FAYE_PSO_FLOOR          = '5120'
    # Phase 2: Zero-Loss GPU, CPU & Frame-Pacing Headroom (30 FPS lock).
    FAYE_HAND_OVER          = '1'
    FAYE_HIGH_RES_TIMER     = '1'
    FAYE_CORE_POLICY        = '1'
    FAYE_MENU_FPS_CAP       = '30'
    LARP_PC_STATIC_ANISO    = '1'
    LARP_CSM_NO_HALFRES     = '1'
    LARP_RT_STEADY_OBJECTS  = '1'
    # Phase 3: Optical Fidelity & Denoising (opt-in Steady GI + BEER + REBLUR).
    LARP_STEADY_INDIRECT_LIGHT = $(if ($SteadyGI) { '1' } else { '0' })
}

$dlssDir = Join-Path $RepoRoot 'dist\faye\dlss'
if (-not $env:LARP_DLSS_PATH -and (Test-Path -LiteralPath (Join-Path $dlssDir 'nvngx_dlss.dll') -PathType Leaf)) {
    $fayeEnv['LARP_DLSS_PATH'] = $dlssDir
}

switch ($Denoiser) {
    'vanilla' {
        $fayeEnv['LARP_RR'] = 'off'
        $fayeEnv['LARP_RR_RAW_TITLE'] = '0'
        $fayeEnv['FAYE_REBLUR'] = '0'
    }
    'reblur' {
        $fayeEnv['LARP_RR'] = 'off'
        $fayeEnv['LARP_RR_RAW_TITLE'] = '0'
        $fayeEnv['FAYE_REBLUR'] = '1'
        $fayeEnv['LARP_REBLUR_HITDIST'] = '1'
        $fayeEnv['LARP_REBLUR_TOKSVIG'] = '1'
        $reblurDll = Join-Path $RepoRoot 'dist\faye\native\Prosecco-Reblur.dll'
        if (-not (Test-Path -LiteralPath $reblurDll -PathType Leaf)) {
            Write-Warning "Prosecco-Reblur.dll not found at '$reblurDll'. Run '.\scripts\build-faye.ps1 -Lto thin -SkipCli -Stage' to stage it."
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
# unless explicitly forced by a CLI flag (-Profile, -Denoiser, -SteadyGI, -GameDir).
$cliForced = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
if ($PSBoundParameters.ContainsKey('GameDir')) { [void]$cliForced.Add('LARP_GAME_DIR') }
if ($PSBoundParameters.ContainsKey('Profile')) { [void]$cliForced.Add('LARP_UPSCALER_SCALE') }
if ($PSBoundParameters.ContainsKey('SteadyGI')) { [void]$cliForced.Add('LARP_STEADY_INDIRECT_LIGHT') }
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
    $saved = @{}
    foreach ($k in $fayeEnv.Keys) {
        $saved[$k] = [Environment]::GetEnvironmentVariable($k, 'Process')
        [Environment]::SetEnvironmentVariable($k, $fayeEnv[$k], 'Process')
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

Write-Host "=== FAYE v0.1.0 | $Command | profile=$Profile | denoiser=$Denoiser ===" -ForegroundColor Magenta

switch ($Command) {
    'config' {
        $cliExe = Resolve-CliExe
        Write-Host "  Hardware:  i7-11800H (8C/16T) | RTX 3060 Laptop 6 GB (ReBAR ON) | 16 GB RAM | 1080p SDR" -ForegroundColor Yellow
        Write-Host "  GameDir:   $GameDir ($(if (Test-Path -LiteralPath $GameDir) { 'OK' } else { 'MISSING' }))"
        Write-Host "  CLI Bin:   $(if ($cliExe) { $cliExe } else { 'NOT BUILT (run .\scripts\build-faye.ps1)' })"
        Write-Host "`n  Active Environment Defaults:" -ForegroundColor Cyan
        foreach ($k in $fayeEnv.Keys) {
            $tag = if ($callerOverrides.Contains($k)) { '  [caller override]' } else { '' }
            Write-Host ("    {0,-32} = {1}{2}" -f $k, $fayeEnv[$k], $tag)
        }
        if ($cliExe -and -not $DryRun) {
            Write-Host "`n  Runtime Config Check:" -ForegroundColor Cyan
            Invoke-WithFayeEnv $cliExe @('config')
        }
    }

    'play' {
        $cliExe = Resolve-CliExe
        if (-not $cliExe) { throw "tequila.exe not found. Run '.\scripts\build-faye.ps1' first." }
        $gameExe = Join-Path $GameDir 'game_scarlett_master.exe'
        if (-not $DryRun -and -not (Test-Path -LiteralPath $gameExe -PathType Leaf)) {
            throw "Game executable not found at '$gameExe'. Pass -GameDir or set LARP_GAME_DIR."
        }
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
        if ($ExtraArgs) { $cliArgs += $ExtraArgs }
        Invoke-WithFayeEnv $cliExe $cliArgs
    }

    'precompile' {
        $cliExe = Resolve-CliExe
        if (-not $cliExe) { throw "tequila.exe not found. Run '.\scripts\build-faye.ps1' first." }
        $cliArgs = @('prepare-shaders', '--native', $GameDir)
        if ($Jobs -gt 0) { $cliArgs += @('--jobs', $Jobs.ToString()) }
        if ($ExtraArgs) { $cliArgs += $ExtraArgs }
        Invoke-WithFayeEnv $cliExe $cliArgs
    }

    'pack' {
        $cliExe = Resolve-CliExe
        if (-not $cliExe) { throw "tequila.exe not found. Run '.\scripts\build-faye.ps1' first." }
        Write-Host "  Building/updating native render.pack and shader cache for $GameDir..." -ForegroundColor Cyan
        $cliArgs = @('prepare-shaders', '--native', $GameDir)
        if ($Jobs -gt 0) { $cliArgs += @('--jobs', $Jobs.ToString()) }
        if ($ExtraArgs) { $cliArgs += $ExtraArgs }
        Invoke-WithFayeEnv $cliExe $cliArgs
    }

    'logs' {
        $searchRoots = @(
            $FayeLogDir,
            $env:LARP_DATA_DIR,
            (Join-Path $RepoRoot 'logs'),
            (Join-Path $env:LOCALAPPDATA 'larp\data'),
            (Join-Path $env:LOCALAPPDATA 'larp\logs'),
            (Join-Path $env:LOCALAPPDATA 'Tequila\logs'),
            (Join-Path $env:LOCALAPPDATA 'Tequila')
        ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }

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
