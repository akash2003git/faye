<#
.SYNOPSIS
Faye v0.1.2 — Plain, ultra-light native Windows WPF launcher for Windows D3D12 Native compatibility layer.
.DESCRIPTION
Zero-bloat native WPF launcher (<15 MB RAM while open) for Faye v0.1.2.
Organizes Launch & Settings, official SHA-256-verified Runtime downloads, and a 9-point
system/runtime Health Check into three clean dark-slate tabs, persists user settings in `faye.ini`,
and dispatches `scripts\faye.ps1` silently for Play and Precompile Shaders.
.PARAMETER ValidateOnly
Parses the XAML and instantiates both the WPF Window and the Shader Compilation Dialog (all named items) without displaying them.
.PARAMETER HealthCheck
Runs the 9-point readiness & diagnostics check in the console and exits cleanly.
#>
[CmdletBinding()]
param(
    [switch]$ValidateOnly,
    [switch]$HealthCheck
)

$ErrorActionPreference = 'Stop'

function Quote-Arg([string]$s) {
    '"' + ($s -replace '"', '\"') + '"'
}

$RootDir = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '..')).FullName
$FayeCli = Join-Path $PSScriptRoot 'faye.ps1'
$IniPath = Join-Path $RootDir 'faye.ini'
$FayeRoot = Join-Path $env:LOCALAPPDATA 'faye'
$FayeDataDir = Join-Path $FayeRoot 'data'
$FayeCacheDir = Join-Path $FayeRoot 'cache'
$FayeDxCacheDir = Join-Path $FayeRoot 'dxcache'
$FayeSavesDir = Join-Path $FayeDataDir '7952987A\saves'
$LogDir  = Join-Path $FayeRoot 'logs'

function Resolve-RuntimeBase {
    $staged = Join-Path $RootDir 'dist\faye'
    if (Test-Path -LiteralPath (Join-Path $staged 'tequila.exe') -PathType Leaf) { return $staged }
    return $RootDir
}

function Read-FayeIni([string]$Path) {
    $map = [ordered]@{}
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $map }
    foreach ($raw in Get-Content -LiteralPath $Path -ErrorAction SilentlyContinue) {
        $line = $raw.Trim()
        if (-not $line -or $line.StartsWith('#') -or $line.StartsWith(';') -or $line.StartsWith('[')) { continue }
        $idx = $line.IndexOf('=')
        if ($idx -gt 0) {
            $k = $line.Substring(0, $idx).Trim()
            $v = $line.Substring($idx + 1).Trim()
            $map[$k] = $v
        }
    }
    return $map
}

function Write-FayeIni([string]$Path, [hashtable]$Values) {
    $lines = @(
        '# Faye v0.1.2 local user settings (not committed to git)',
        "GameDir=$($Values.GameDir)",
        "Fps=$($Values.Fps)",
        "Denoiser=$($Values.Denoiser)",
        "TextureHeapMb=$($Values.TextureHeapMb)",
        "VSync=$($Values.VSync)",
        "SteadyGI=$($Values.SteadyGI)",
        "ExtraEnv=$($Values.ExtraEnv)"
    )
    Set-Content -LiteralPath $Path -Value $lines -Encoding UTF8
}

function Get-FileSha256Upper([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    try {
        return (Get-FileHash -Algorithm SHA256 -LiteralPath $Path -ErrorAction Stop).Hash.ToUpperInvariant()
    } catch {
        return $null
    }
}

# Official upstream runtime catalog (pinned SHA-256 hashes matching scripts/get-runtimes.ps1).
$DlssBase = 'https://github.com/NVIDIA/DLSS/raw/9981c6350dc58c0ce21f024fd65e31e851c31689/lib/Windows_x86_64/rel'
$FsrBase  = 'https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/raw/7539ae8b6568ad29ed78a753404351daf3b5cca7/Kits/FidelityFX/signedbin'

$RuntimeCatalog = @(
    [pscustomobject]@{
        Id            = 'D3D12'
        Name          = 'Direct3D 12 Agility SDK 1.620.2'
        Required      = $true
        StrictHash    = $true
        ManualOnly    = $false
        Note          = 'Installs D3D12Core.dll into D3D12\ and native\D3D12\.'
        ArchiveUrl    = 'https://api.nuget.org/v3-flatcontainer/microsoft.direct3d.d3d12/1.620.2/microsoft.direct3d.d3d12.1.620.2.nupkg'
        ArchiveSha256 = '70489669C2BBEAF318B62D72B0AC3E753D521387BFC848C9763791C4E920BFCC'
        Files         = @(
            @{ RelPath = 'D3D12\D3D12Core.dll';        Entry = 'build/native/bin/x64/D3D12Core.dll'; Sha256 = '70A6D47D335B4A15180544C01A35B84474522A369DC582D85FE057313A3AEAA0' }
            @{ RelPath = 'native\D3D12\D3D12Core.dll'; Entry = 'build/native/bin/x64/D3D12Core.dll'; Sha256 = '70A6D47D335B4A15180544C01A35B84474522A369DC582D85FE057313A3AEAA0' }
        )
    }
    [pscustomobject]@{
        Id            = 'DLSS'
        Name          = 'NVIDIA DLSS 310.9.16'
        Required      = $true
        StrictHash    = $false
        ManualOnly    = $false
        Note          = 'Required for 720p->1080p DLSS Quality Preset K.'
        ArchiveUrl    = $null
        ArchiveSha256 = $null
        Files         = @(
            @{ RelPath = 'dlss\nvngx_dlss.dll'; Url = "$DlssBase/nvngx_dlss.dll"; Sha256 = 'D00B5B0AB29C3CA101B70C3A5ECB3A01B7EF33766A3383A28A18623083E6123E' }
        )
    }
    [pscustomobject]@{
        Id            = 'DLSSRR'
        Name          = 'NVIDIA DLSS Ray Reconstruction 310.9.16'
        Required      = $false
        StrictHash    = $false
        ManualOnly    = $false
        Note          = 'Optional: only needed if you enable -Denoiser rr.'
        ArchiveUrl    = $null
        ArchiveSha256 = $null
        Files         = @(
            @{ RelPath = 'dlss\nvngx_dlssd.dll'; Url = "$DlssBase/nvngx_dlssd.dll"; Sha256 = 'B49435AE346F227FEAFE7BBE937D88277EA0EE7323975EC06488F377FDB46CEE' }
        )
    }
    [pscustomobject]@{
        Id            = 'FSR'
        Name          = 'AMD FidelityFX 2.4.0'
        Required      = $false
        StrictHash    = $true
        ManualOnly    = $false
        Note          = 'Optional FSR upscaler & frame generation fallback.'
        ArchiveUrl    = $null
        ArchiveSha256 = $null
        Files         = @(
            @{ RelPath = 'fsr\amd_fidelityfx_loader_dx12.dll';          Url = "$FsrBase/amd_fidelityfx_loader_dx12.dll";          Sha256 = 'E2191D3C0828BE45EB8AFFD4E3EC0378F2293ADC345B772A7170EDCF3B021ECB' }
            @{ RelPath = 'fsr\amd_fidelityfx_upscaler_dx12.dll';        Url = "$FsrBase/amd_fidelityfx_upscaler_dx12.dll";        Sha256 = 'AAD4FCCCCB29084A655F9A4F9F613BD22C8C03FB4A0F8840148CC6543B4CCACE' }
            @{ RelPath = 'fsr\amd_fidelityfx_framegeneration_dx12.dll'; Url = "$FsrBase/amd_fidelityfx_framegeneration_dx12.dll"; Sha256 = 'E6843252F58B0341A0D80F6A20BC0D840643EE95BC48C22CAC08745344577BB6' }
        )
    }
    [pscustomobject]@{
        Id            = 'Streamline'
        Name          = 'NVIDIA Streamline 2.14.16'
        Required      = $false
        StrictHash    = $true
        ManualOnly    = $false
        Note          = 'Optional Reflex / DLSS-G Streamline interposer DLLs.'
        ArchiveUrl    = 'https://github.com/NVIDIA-RTX/Streamline/releases/download/v2.14.16/streamline-sdk-v2.14.16.zip'
        ArchiveSha256 = '32041E51DB0CAB709A271B72A352281B690C2ABBD669A827809401A5DD23956B'
        Files         = @(
            @{ RelPath = 'streamline\sl.interposer.dll'; Entry = 'bin/x64/sl.interposer.dll'; Sha256 = 'B1D7395AEBD7B9722841D64DCF7433680020B6A8E421F851C16D5BA0C2182EDF' }
            @{ RelPath = 'streamline\sl.common.dll';     Entry = 'bin/x64/sl.common.dll';     Sha256 = '38EEA3B4209AFC455636EA372B5933D65FCC13BECEC6C84D101DCFC4D8648F75' }
            @{ RelPath = 'streamline\sl.dlss_g.dll';     Entry = 'bin/x64/sl.dlss_g.dll';     Sha256 = '3ED9538DF724993BEA8A050195A6A78B9C8C8A566D5B05ADE477AAB3C390E90F' }
            @{ RelPath = 'streamline\sl.reflex.dll';     Entry = 'bin/x64/sl.reflex.dll';     Sha256 = '443577E869352436FF7EC8F4D9C90418D3E95368436CE219261E0F4F07A38122' }
            @{ RelPath = 'streamline\sl.pcl.dll';        Entry = 'bin/x64/sl.pcl.dll';        Sha256 = '5698C38E722318681F215C9FE68E45B9BEDD51378ACC699D8EEE26E961E57770' }
            @{ RelPath = 'streamline\nvngx_dlssg.dll';   Entry = 'bin/x64/nvngx_dlssg.dll';   Sha256 = '8D59D49B36410DD6B62FEF2503A5871D347415BD85D943FA0848563A95DD50C7' }
        )
    }
    [pscustomobject]@{
        Id            = 'Reblur'
        Name          = 'Prosecco-Reblur.dll (NRD v4.18.0)'
        Required      = $false
        StrictHash    = $true
        ManualOnly    = $true
        ReleasesUrl   = 'https://github.com/SanGraphic/Prosecco-Gated/releases'
        Note          = 'Optional (-Denoiser reblur). Drop Prosecco-Reblur.dll into native\.'
        ArchiveUrl    = $null
        ArchiveSha256 = $null
        Files         = @(
            @{ RelPath = 'native\Prosecco-Reblur.dll'; Sha256 = '8A9FE4EAE4CEC062C4C78E6753F6F9977C1C039C3268B0CB2F380BCEAFB3BB49' }
        )
    }
)

function Get-RuntimeEntryStatus($Entry, [string]$BaseDir) {
    $total = $Entry.Files.Count
    $present = 0
    $matched = 0
    foreach ($f in $Entry.Files) {
        $fullPath = Join-Path $BaseDir $f.RelPath
        # Allow LARP_DLSS_PATH fallback for nvngx_dlss*.dll
        if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf) -and $Entry.Id -in @('DLSS', 'DLSSRR') -and $env:LARP_DLSS_PATH) {
            $leaf = Split-Path -Leaf $f.RelPath
            $alt = Join-Path $env:LARP_DLSS_PATH $leaf
            if (Test-Path -LiteralPath $alt -PathType Leaf) { $fullPath = $alt }
        }
        if (Test-Path -LiteralPath $fullPath -PathType Leaf) {
            $present++
            $h = Get-FileSha256Upper $fullPath
            if ($h -and $h -eq $f.Sha256.ToUpperInvariant()) {
                $matched++
            }
        }
    }
    if ($matched -eq $total) {
        return [pscustomobject]@{ State = 'Verified'; Badge = 'Verified'; Detail = "Verified ($matched/$total official SHA-256)"; Ok = $true }
    }
    if ($present -eq $total) {
        if (-not $Entry.StrictHash) {
            return [pscustomobject]@{ State = 'OtherVer'; Badge = 'Installed (Other ver)'; Detail = "Installed (non-pinned DLL version)"; Ok = $true }
        }
        return [pscustomobject]@{ State = 'Mismatch'; Badge = 'Hash Mismatch'; Detail = "SHA-256 mismatch ($matched/$total matched)"; Ok = $false }
    }
    if ($present -gt 0) {
        return [pscustomobject]@{ State = 'Missing'; Badge = 'Incomplete'; Detail = "$present/$total files present"; Ok = $false }
    }
    return [pscustomobject]@{ State = 'Missing'; Badge = 'Missing'; Detail = 'Not installed'; Ok = $false }
}

function Get-HardwareInfo {
    $cpuName = 'Unknown CPU'
    $osText = [System.Environment]::OSVersion.VersionString
    $gpuName = 'Unknown GPU'
    $vramGb = $null
    $ramGb = $null
    $pagefileGb = $null
    $commitGb = $null

    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        if ($os) {
            $osText = "$($os.Caption) (Build $($os.BuildNumber))"
            if ($os.TotalVirtualMemorySize) {
                $commitGb = [math]::Round(($os.TotalVirtualMemorySize * 1KB) / 1GB, 1)
            }
        }
    } catch { }

    try {
        $cpu = Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop | Select-Object -First 1
        if ($cpu -and $cpu.Name) { $cpuName = $cpu.Name.Trim() }
    } catch { }

    try {
        $gpus = @(Get-CimInstance -ClassName Win32_VideoController -ErrorAction Stop)
        $best = $gpus | Where-Object { $_.Name -match 'NVIDIA|RTX|GTX|Radeon|Arc' } | Select-Object -First 1
        if (-not $best) { $best = $gpus | Select-Object -First 1 }
        if ($best) {
            $gpuName = $best.Name
            $vramGb = if ($best.AdapterRAM -and $best.AdapterRAM -gt 0) {
                [math]::Round($best.AdapterRAM / 1GB, 1)
            } else { $null }
            if ($vramGb -eq 4.0) {
                $regVram = Get-ChildItem 'HKLM:\SYSTEM\ControlSet001\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0*' -ErrorAction SilentlyContinue |
                    ForEach-Object { Get-ItemProperty -LiteralPath $_.PSPath -ErrorAction SilentlyContinue } |
                    Where-Object { $_.DriverDesc -eq $best.Name -and $_.'HardwareInformation.qwMemorySize' } |
                    Select-Object -First 1
                if ($regVram) {
                    $vramGb = [math]::Round([double]$regVram.'HardwareInformation.qwMemorySize' / 1GB, 1)
                }
            }
        }
    } catch { }

    try {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        if ($cs.TotalPhysicalMemory) {
            $ramGb = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
        }
    } catch { }

    try {
        $pfs = @(Get-CimInstance -ClassName Win32_PageFileUsage -ErrorAction SilentlyContinue)
        if ($pfs.Count -gt 0) {
            $mb = ($pfs | Measure-Object -Property AllocatedBaseSize -Sum).Sum
            if ($mb -gt 0) { $pagefileGb = [math]::Round($mb / 1024.0, 1) }
        }
        if ($null -eq $pagefileGb -and $commitGb -and $ramGb) {
            $pagefileGb = [math]::Round([math]::Max(0, $commitGb - $ramGb), 1)
        }
    } catch { }

    $gpuSummary = if ($vramGb) { "$gpuName ($vramGb GB)" } else { $gpuName }
    $ramSummary = if ($ramGb) { "$([math]::Round($ramGb, 0)) GB RAM" } else { 'Unknown RAM' }
    return [pscustomobject]@{
        OsText     = $osText
        CpuName    = $cpuName
        GpuName    = $gpuName
        VramGb     = $vramGb
        RamGb      = $ramGb
        PagefileGb = $pagefileGb
        CommitGb   = $commitGb
        Summary    = "$gpuSummary  |  $ramSummary"
    }
}

function Invoke-FayeHealthCheck([string]$BaseDir, [string]$GameDir) {
    $hw = Get-HardwareInfo
    $checks = New-Object System.Collections.ArrayList

    # 1. Windows & CPU
    $is64 = [Environment]::Is64BitOperatingSystem
    $winStatus = if ($is64) { 'PASS' } else { 'FAIL' }
    $winDetail = "$($hw.OsText) · $($hw.CpuName) (x86-64-v3 / AVX2 required)"
    [void]$checks.Add([pscustomobject]@{ Name = 'Windows & CPU'; Status = $winStatus; Required = $true; Detail = $winDetail; Fix = if ($is64) { '' } else { '64-bit Windows 10/11 x64 is required.' } })

    # 2. GPU & VRAM
    $gpuStatus = 'PASS'
    $gpuFix = 'Verify Resizable BAR (ReBAR) is ON in BIOS / NVIDIA Control Panel for fast GPU space compaction.'
    $gpuNote = if ($hw.VramGb) {
        if ($hw.VramGb -le 6.5) { "$($hw.GpuName) ($($hw.VramGb) GB VRAM — 6 GB Faye target)" }
        elseif ($hw.VramGb -ge 7.5) { "$($hw.GpuName) ($($hw.VramGb) GB VRAM — 8 GB+ unbenchmarked; space soft cap auto-disabled)" }
        else { "$($hw.GpuName) ($($hw.VramGb) GB VRAM)" }
    } else {
        $gpuStatus = 'WARN'
        "$($hw.GpuName) (VRAM size unreadable)"
    }
    if ($hw.GpuName -notmatch 'NVIDIA|RTX|GTX') {
        $gpuStatus = 'WARN'
        $gpuFix = 'Faye is tuned for NVIDIA RTX 30-series+ GPUs with Resizable BAR. Non-ReBAR GPUs (e.g. stock RTX 20-series) need LARP_PC_RENDER_SHARED=1 in Extra Env Vars; non-NVIDIA GPUs should use FSR (Runtimes tab) or TAAU.'
    }
    [void]$checks.Add([pscustomobject]@{ Name = 'GPU & VRAM'; Status = $gpuStatus; Required = $true; Detail = $gpuNote; Fix = $gpuFix })

    # 3. System RAM & Pagefile
    $ramStatus = 'PASS'
    $ramFix = ''
    $pfText = if ($null -ne $hw.PagefileGb) { "$($hw.PagefileGb) GB pagefile" } else { 'pagefile unknown' }
    $ramText = if ($null -ne $hw.RamGb) { "$($hw.RamGb) GB physical RAM · $pfText" } else { "RAM unknown · $pfText" }
    if ($null -ne $hw.RamGb -and $hw.RamGb -lt 15.0) {
        $ramStatus = 'WARN'
        $ramFix = '16 GB RAM is strongly recommended.'
    } elseif ($null -ne $hw.RamGb -and $hw.RamGb -le 17.5 -and $null -ne $hw.PagefileGb -and $hw.PagefileGb -lt 24.0) {
        $ramStatus = 'WARN'
        $ramFix = 'On 16 GB RAM, set Windows pagefile to System-Managed or >= 32 GB on an NVMe SSD to prevent spill OOMs.'
    }
    [void]$checks.Add([pscustomobject]@{ Name = 'System RAM & Pagefile'; Status = $ramStatus; Required = $true; Detail = $ramText; Fix = $ramFix })

    # 4. Faye Binaries
    $bins = @('tequila.exe', 'native\tequila_native.dll', 'native\tequila-native.exe')
    $missingBins = @($bins | Where-Object { -not (Test-Path -LiteralPath (Join-Path $BaseDir $_) -PathType Leaf) })
    $binStatus = if ($missingBins.Count -eq 0) { 'PASS' } else { 'FAIL' }
    $binDetail = if ($missingBins.Count -eq 0) { "All 3 binaries present in $BaseDir" } else { "Missing: $($missingBins -join ', ')" }
    $binFix = if ($missingBins.Count -eq 0) { '' } else { 'Rebuild/stage Faye with .\scripts\build-faye.ps1 -Lto thin -Stage.' }
    [void]$checks.Add([pscustomobject]@{ Name = 'Faye Binaries'; Status = $binStatus; Required = $true; Detail = $binDetail; Fix = $binFix })

    # 5. Direct3D 12 Agility SDK 1.620.2
    $d3dEntry = $RuntimeCatalog | Where-Object { $_.Id -eq 'D3D12' } | Select-Object -First 1
    $d3dSt = Get-RuntimeEntryStatus $d3dEntry $BaseDir
    $d3dStatus = if ($d3dSt.State -eq 'Verified') { 'PASS' } else { 'FAIL' }
    $d3dFix = if ($d3dSt.State -eq 'Verified') { '' } else { 'Open the Runtimes tab and click Download Required Runtimes.' }
    [void]$checks.Add([pscustomobject]@{ Name = 'D3D12 Agility SDK 1.620.2'; Status = $d3dStatus; Required = $true; Detail = $d3dSt.Detail; Fix = $d3dFix })

    # 6. NVIDIA DLSS
    $dlssEntry = $RuntimeCatalog | Where-Object { $_.Id -eq 'DLSS' } | Select-Object -First 1
    $dlssSt = Get-RuntimeEntryStatus $dlssEntry $BaseDir
    $dlssStatus = if ($dlssSt.State -eq 'Verified') { 'PASS' } elseif ($dlssSt.State -eq 'OtherVer') { 'WARN' } else { 'FAIL' }
    $dlssFix = if ($dlssSt.State -eq 'Verified') { '' } elseif ($dlssSt.State -eq 'OtherVer') { 'Non-pinned DLSS version detected. Works, or click Reinstall Official in Runtimes tab.' } else { 'Open the Runtimes tab and click Download Required Runtimes.' }
    [void]$checks.Add([pscustomobject]@{ Name = 'NVIDIA DLSS (nvngx_dlss.dll)'; Status = $dlssStatus; Required = $true; Detail = $dlssSt.Detail; Fix = $dlssFix })

    # 7. Optional Runtimes
    $optParts = @()
    foreach ($oid in @('DLSSRR', 'Reblur', 'FSR', 'Streamline')) {
        $e = $RuntimeCatalog | Where-Object { $_.Id -eq $oid } | Select-Object -First 1
        $s = Get-RuntimeEntryStatus $e $BaseDir
        $optParts += "$($oid): $($s.Badge)"
    }
    [void]$checks.Add([pscustomobject]@{ Name = 'Optional Runtimes'; Status = 'OPT'; Required = $false; Detail = ($optParts -join ' · '); Fix = 'Optional — install from the Runtimes tab only if you use REBLUR, RR, FSR, or Streamline.' })

    # 8. Xbox v1.0.2.1 Game Folder
    $gameOk = $GameDir -and (Test-Path -LiteralPath (Join-Path $GameDir 'game_scarlett_master.exe') -PathType Leaf -ErrorAction SilentlyContinue)
    $gameStatus = if ($gameOk) { 'PASS' } else { 'FAIL' }
    $gameDetail = if ($gameOk) { "Found game_scarlett_master.exe in $GameDir" } elseif ($GameDir) { "game_scarlett_master.exe not found in $GameDir" } else { 'Game folder not configured yet' }
    $gameFix = if ($gameOk) { '' } else { 'Select your Xbox v1.0.2.1 folder on the Launch & Settings tab.' }
    [void]$checks.Add([pscustomobject]@{ Name = 'Xbox v1.0.2.1 Game Folder'; Status = $gameStatus; Required = $true; Detail = $gameDetail; Fix = $gameFix })

    # 9. Compiled Shader Pack & Pipelines
    $hasPack = Test-Path -LiteralPath (Join-Path $BaseDir 'native\render.pack') -PathType Leaf
    $hasPipe = Test-Path -LiteralPath (Join-Path $BaseDir 'native\render.pipelines') -PathType Leaf
    $hasPrep = Test-Path -LiteralPath (Join-Path $BaseDir 'native\prepared.txt') -PathType Leaf
    $shaderStatus = if ($hasPack -and $hasPipe) { 'PASS' } elseif ($hasPack) { 'WARN' } else { 'WARN' }
    $shaderDetail = "render.pack=$(if($hasPack){'OK'}else{'Missing'}) · render.pipelines=$(if($hasPipe){'OK'}else{'Missing'}) · prepared.txt=$(if($hasPrep){'OK'}else{'Missing'})"
    $shaderFix = if ($hasPack -and $hasPipe) { '' } else { 'Run Precompile Shaders on the Launch & Settings tab before first play.' }
    [void]$checks.Add([pscustomobject]@{ Name = 'Shader Pack & Pipelines'; Status = $shaderStatus; Required = $false; Detail = $shaderDetail; Fix = $shaderFix })

    $failCount = @($checks | Where-Object { $_.Status -eq 'FAIL' }).Count
    $warnCount = @($checks | Where-Object { $_.Status -eq 'WARN' }).Count
    return [pscustomobject]@{
        Hardware  = $hw
        Checks    = @($checks)
        FailCount = $failCount
        WarnCount = $warnCount
        Summary   = if ($failCount -eq 0) { 'All required checks passed — Ready to play!' } else { "$failCount required check(s) need attention" }
    }
}

function Format-SanitizedHealthReport($Report, [string]$BaseDir) {
    $lines = New-Object System.Collections.ArrayList
    [void]$lines.Add('=== Faye v0.1.2 Health Check Report (Sanitized) ===')
    [void]$lines.Add("Summary : $($Report.Summary)")
    [void]$lines.Add("Hardware: $($Report.Hardware.Summary)")
    [void]$lines.Add('')
    foreach ($c in $Report.Checks) {
        [void]$lines.Add("[$($c.Status.PadRight(4))] $($c.Name): $($c.Detail)")
        if ($c.Fix) {
            [void]$lines.Add("       -> $($c.Fix)")
        }
    }
    $text = ($lines -join "`r`n")
    if ($env:USERPROFILE) {
        $text = $text -replace [regex]::Escape($env:USERPROFILE), '<USER>'
    }
    if ($env:USERNAME) {
        $text = $text -replace [regex]::Escape($env:USERNAME), '<USER>'
    }
    return $text
}

# Console -HealthCheck mode (fast, zero GUI, works in pwsh & powershell.exe)
if ($HealthCheck) {
    $base = Resolve-RuntimeBase
    $ini = Read-FayeIni $IniPath
    $gDir = if ($ini['GameDir']) { $ini['GameDir'] } elseif ($env:LARP_GAME_DIR) { $env:LARP_GAME_DIR } else { '' }
    $rep = Invoke-FayeHealthCheck $base $gDir
    Write-Host (Format-SanitizedHealthReport $rep $base)
    exit 0
}

# Ensure STA thread for WPF (re-launch in STA if invoked from an MTA shell).
if ([System.Threading.Thread]::CurrentThread.ApartmentState -ne [System.Threading.ApartmentState]::STA) {
    $psExe = (Get-Process -Id $PID).Path
    $argList = @('-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', (Quote-Arg $PSCommandPath))
    if ($ValidateOnly) { $argList += '-ValidateOnly' }
    if ($ValidateOnly) {
        $proc = Start-Process -FilePath $psExe -ArgumentList $argList -Wait -PassThru -NoNewWindow
    } else {
        $proc = Start-Process -FilePath $psExe -ArgumentList $argList -Wait -PassThru -WindowStyle Hidden
    }
    exit $proc.ExitCode
}

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.IO.Compression.FileSystem

$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Faye v0.1.2 — Windows D3D12 Native"
        Width="760" Height="690" MinWidth="720" MinHeight="630"
        WindowStartupLocation="CenterScreen"
        ResizeMode="CanMinimize"
        Background="#14151A" Foreground="#F4F4F6"
        FontFamily="Segoe UI">
    <Window.Resources>
        <Style TargetType="TextBlock">
            <Setter Property="Foreground" Value="#F4F4F6"/>
        </Style>
        <Style x:Key="MutedLabel" TargetType="TextBlock">
            <Setter Property="Foreground" Value="#A6ADBE"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="VerticalAlignment" Value="Center"/>
        </Style>
        <Style TargetType="TextBox">
            <Setter Property="Background" Value="#1D202B"/>
            <Setter Property="Foreground" Value="#F4F4F6"/>
            <Setter Property="BorderBrush" Value="#2D3244"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="8,5"/>
            <Setter Property="CaretBrush" Value="#F4F4F6"/>
        </Style>
        <Style TargetType="ComboBox">
            <Setter Property="Background" Value="#1D202B"/>
            <Setter Property="Foreground" Value="#14151A"/>
            <Setter Property="BorderBrush" Value="#2D3244"/>
            <Setter Property="Padding" Value="8,4"/>
        </Style>
        <Style x:Key="SecondaryButton" TargetType="Button">
            <Setter Property="Background" Value="#1D202B"/>
            <Setter Property="Foreground" Value="#F4F4F6"/>
            <Setter Property="BorderBrush" Value="#2D3244"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="12,7"/>
            <Setter Property="Cursor" Value="Hand"/>
        </Style>
        <Style x:Key="SmallButton" TargetType="Button">
            <Setter Property="Background" Value="#1D202B"/>
            <Setter Property="Foreground" Value="#F4F4F6"/>
            <Setter Property="BorderBrush" Value="#2D3244"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="10,4"/>
            <Setter Property="FontSize" Value="11.5"/>
            <Setter Property="Cursor" Value="Hand"/>
        </Style>
        <Style x:Key="AccentButton" TargetType="Button">
            <Setter Property="Background" Value="#A855F7"/>
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="BorderBrush" Value="#A855F7"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="20,7"/>
            <Setter Property="Cursor" Value="Hand"/>
        </Style>
        <Style TargetType="TabControl">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="BorderThickness" Value="0"/>
        </Style>
        <Style TargetType="TabItem">
            <Setter Property="Foreground" Value="#A6ADBE"/>
            <Setter Property="Background" Value="#191B24"/>
            <Setter Property="FontSize" Value="12.5"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="14,7"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="TabItem">
                        <Border x:Name="Bd" Background="{TemplateBinding Background}"
                                BorderBrush="#2D3244" BorderThickness="1,1,1,0"
                                CornerRadius="5,5,0,0" Margin="0,0,4,0" Padding="{TemplateBinding Padding}">
                            <ContentPresenter ContentSource="Header" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsSelected" Value="True">
                                <Setter TargetName="Bd" Property="Background" Value="#1D202B"/>
                                <Setter TargetName="Bd" Property="BorderBrush" Value="#A855F7"/>
                                <Setter Property="Foreground" Value="#F4F4F6"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Grid Margin="18">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>

        <!-- Header -->
        <Grid Grid.Row="0" Margin="0,0,0,10">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>
            <StackPanel Grid.Column="0">
                <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                    <TextBlock Text="FAYE" FontSize="21" FontWeight="Bold" Foreground="#F4F4F6"/>
                    <TextBlock Text="v0.1.2" FontSize="12.5" FontWeight="SemiBold" Foreground="#A855F7" Margin="8,5,0,0"/>
                </StackPanel>
                <TextBlock Text="Windows D3D12 Native — 6 GB VRAM ReBAR Edition" FontSize="11.5" Foreground="#A6ADBE"/>
            </StackPanel>
            <TextBlock Grid.Column="1" x:Name="TxtHardware" Text="Detecting hardware..." FontSize="11.5" Foreground="#A6ADBE" VerticalAlignment="Center"/>
        </Grid>

        <!-- 3-Tab Workspace -->
        <TabControl Grid.Row="1" x:Name="MainTabs">
            <!-- TAB 1: Launch & Settings -->
            <TabItem x:Name="TabLaunch" Header="Launch &amp; Settings">
                <Border Background="#191B24" BorderBrush="#2D3244" BorderThickness="1" CornerRadius="0,6,6,6" Padding="14">
                    <Grid>
                        <Grid.RowDefinitions>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="*"/>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="Auto"/>
                        </Grid.RowDefinitions>

                        <!-- Series S 1:1 Parity Banner -->
                        <Border Grid.Row="0" Background="#14151A" BorderBrush="#2D3244" BorderThickness="1" CornerRadius="5" Padding="10,8" Margin="0,0,0,10">
                            <TextBlock TextWrapping="Wrap" FontSize="11.5" Foreground="#C8CEDE"
                                       Text="Base: Xbox Series S 1:1 Parity (720p-&gt;1080p DLSS Quality K · Full Textures · 16x AF · 100% World · Hardware RT · 30 FPS). Faye defaults are built in — only changes you make below or in F10 override them."/>
                        </Border>

                        <!-- Compact Readiness Strip -->
                        <Border Grid.Row="1" Background="#14151A" BorderBrush="#2D3244" BorderThickness="1" CornerRadius="5" Padding="10,7" Margin="0,0,0,10">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <TextBlock Grid.Column="0" x:Name="TxtReadinessSummary" Text="Checking runtimes..." FontSize="12" VerticalAlignment="Center"/>
                                <Button Grid.Column="1" x:Name="BtnQuickRuntimes" Content="Open Runtimes" Style="{StaticResource SmallButton}" Visibility="Collapsed"/>
                            </Grid>
                        </Border>

                        <!-- Game Folder Picker -->
                        <StackPanel Grid.Row="2" Margin="0,0,0,10">
                            <TextBlock Text="Xbox v1.0.2.1 Game Folder (containing game_scarlett_master.exe)" Style="{StaticResource MutedLabel}" Margin="0,0,0,4"/>
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <TextBox Grid.Column="0" x:Name="TxtGameDir" Margin="0,0,8,0"/>
                                <Button Grid.Column="1" x:Name="BtnBrowse" Content="Browse..." Style="{StaticResource SecondaryButton}"/>
                            </Grid>
                        </StackPanel>

                        <!-- Settings Panel (Highlights ONLY non-default rows) -->
                        <Border Grid.Row="3" Background="#14151A" BorderBrush="#2D3244" BorderThickness="1" CornerRadius="5" Padding="12,10" Margin="0,0,0,12">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="155"/>
                                    <ColumnDefinition Width="*"/>
                                </Grid.ColumnDefinitions>
                                <Grid.RowDefinitions>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="Auto"/>
                                </Grid.RowDefinitions>

                                <TextBlock Grid.Row="0" Grid.Column="0" x:Name="LblFps" Text="FPS Cap" Style="{StaticResource MutedLabel}" Margin="0,0,0,9"/>
                                <ComboBox Grid.Row="0" Grid.Column="1" x:Name="CmbFps" Margin="0,0,0,9">
                                    <ComboBoxItem Content="30 (Faye Default — Recommended for 6 GB)" Tag="30"/>
                                    <ComboBoxItem Content="60 (Unlocked Override)" Tag="60"/>
                                </ComboBox>

                                <TextBlock Grid.Row="1" Grid.Column="0" x:Name="LblDenoiser" Text="RT Denoiser" Style="{StaticResource MutedLabel}" Margin="0,0,0,9"/>
                                <ComboBox Grid.Row="1" Grid.Column="1" x:Name="CmbDenoiser" Margin="0,0,0,9">
                                    <ComboBoxItem Content="Vanilla (Faye Default — Fastest)" Tag="vanilla"/>
                                    <ComboBoxItem Content="REBLUR (Optional NRD v4.18.0)" Tag="reblur"/>
                                </ComboBox>

                                <TextBlock Grid.Row="2" Grid.Column="0" x:Name="LblTexHeap" Text="Texture Heaps" Style="{StaticResource MutedLabel}" Margin="0,0,0,9"/>
                                <ComboBox Grid.Row="2" Grid.Column="1" x:Name="CmbTexHeap" Margin="0,0,0,9">
                                    <ComboBoxItem Content="Auto — 16 MiB over-budget (Faye Default)" Tag="auto"/>
                                    <ComboBoxItem Content="16 MiB (Force)" Tag="16"/>
                                    <ComboBoxItem Content="8 MiB (Lower Defrag Traffic)" Tag="8"/>
                                </ComboBox>

                                <TextBlock Grid.Row="3" Grid.Column="0" x:Name="LblVSync" Text="VSync" Style="{StaticResource MutedLabel}" Margin="0,0,0,9"/>
                                <CheckBox Grid.Row="3" Grid.Column="1" x:Name="ChkVSync"
                                          Foreground="#F4F4F6" VerticalAlignment="Center" Margin="0,0,0,9">
                                    <TextBlock Text="Enable LARP_VSYNC=1 (On by default — prevents 30 FPS tearing)"/>
                                </CheckBox>

                                <TextBlock Grid.Row="4" Grid.Column="0" x:Name="LblSteadyGI" Text="Steady GI" Style="{StaticResource MutedLabel}" Margin="0,0,0,9"/>
                                <CheckBox Grid.Row="4" Grid.Column="1" x:Name="ChkSteadyGI"
                                          Foreground="#F4F4F6" VerticalAlignment="Center" Margin="0,0,0,9">
                                    <TextBlock Text="Enable LARP_STEADY_INDIRECT_LIGHT=1 (Off by default)"/>
                                </CheckBox>

                                <TextBlock Grid.Row="5" Grid.Column="0" x:Name="LblExtraEnv" Text="Extra Env Vars" Style="{StaticResource MutedLabel}"/>
                                <TextBox Grid.Row="5" Grid.Column="1" x:Name="TxtExtraEnv" ToolTip="Optional overrides: KEY=VAL; KEY2=VAL2"/>
                            </Grid>
                        </Border>

                        <!-- Data & Tools Row -->
                        <Grid Grid.Row="4" Margin="0,0,0,8">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="*"/>
                            </Grid.ColumnDefinitions>
                            <Button Grid.Column="0" x:Name="BtnImportSaves" Content="Import Saves" Style="{StaticResource SmallButton}" Margin="0,0,6,0"/>
                            <Button Grid.Column="1" x:Name="BtnClearShaderCache" Content="Clear Shader Cache" Style="{StaticResource SmallButton}" Margin="0,0,6,0"/>
                            <Button Grid.Column="2" x:Name="BtnOpenData" Content="Open Data Folder" Style="{StaticResource SmallButton}" Margin="0,0,6,0"/>
                            <Button Grid.Column="3" x:Name="BtnLogs" Content="Open Logs" Style="{StaticResource SmallButton}"/>
                        </Grid>

                        <!-- Action Bar -->
                        <Grid Grid.Row="5">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Button Grid.Column="0" x:Name="BtnPrecompile" Content="Precompile Shaders" Style="{StaticResource SecondaryButton}" Margin="0,0,8,0"/>
                            <Button Grid.Column="1" x:Name="BtnSave" Content="Save Settings" Style="{StaticResource SecondaryButton}" Margin="0,0,8,0"/>
                            <Button Grid.Column="2" x:Name="BtnResetDefaults" Content="Reset Defaults" Style="{StaticResource SecondaryButton}"/>
                            <Button Grid.Column="4" x:Name="BtnPlay" Content="Play" Style="{StaticResource AccentButton}"/>
                        </Grid>
                    </Grid>
                </Border>
            </TabItem>

            <!-- TAB 2: Runtimes (Official SHA-256 Downloader) -->
            <TabItem x:Name="TabRuntimes" Header="Runtimes">
                <Border Background="#191B24" BorderBrush="#2D3244" BorderThickness="1" CornerRadius="0,6,6,6" Padding="14">
                    <Grid>
                        <Grid.RowDefinitions>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="*"/>
                            <RowDefinition Height="Auto"/>
                        </Grid.RowDefinitions>

                        <Grid Grid.Row="0" Margin="0,0,0,10">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <TextBlock Grid.Column="0" TextWrapping="Wrap" FontSize="11.5" Foreground="#A6ADBE" VerticalAlignment="Center"
                                       Text="Downloads official runtimes from Microsoft NuGet, NVIDIA GitHub, and AMD GPUOpen with strict SHA-256 verification before installing."/>
                            <Button Grid.Column="1" x:Name="BtnRefreshRuntimes" Content="Refresh" Style="{StaticResource SecondaryButton}" Margin="8,0,6,0"/>
                            <Button Grid.Column="2" x:Name="BtnDownloadRequired" Content="Download Required Runtimes" Style="{StaticResource AccentButton}"/>
                        </Grid>

                        <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto">
                            <StackPanel x:Name="PnlRuntimes"/>
                        </ScrollViewer>

                        <TextBlock Grid.Row="2" x:Name="TxtRuntimeProgress" Text="Idle." FontSize="11.5" Foreground="#A6ADBE" Margin="0,8,0,0"/>
                    </Grid>
                </Border>
            </TabItem>

            <!-- TAB 3: Health Check -->
            <TabItem x:Name="TabHealth" Header="Health Check">
                <Border Background="#191B24" BorderBrush="#2D3244" BorderThickness="1" CornerRadius="0,6,6,6" Padding="14">
                    <Grid>
                        <Grid.RowDefinitions>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="*"/>
                        </Grid.RowDefinitions>

                        <Grid Grid.Row="0" Margin="0,0,0,10">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <TextBlock Grid.Column="0" x:Name="TxtHealthSummary" Text="Running diagnostics..." FontSize="13" FontWeight="SemiBold" VerticalAlignment="Center"/>
                            <Button Grid.Column="1" x:Name="BtnRunHealth" Content="Run Health Check" Style="{StaticResource SecondaryButton}" Margin="8,0,6,0"/>
                            <Button Grid.Column="2" x:Name="BtnCopyHealth" Content="Copy Sanitized Report" Style="{StaticResource AccentButton}"/>
                        </Grid>

                        <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto">
                            <StackPanel x:Name="PnlHealth"/>
                        </ScrollViewer>
                    </Grid>
                </Border>
            </TabItem>
        </TabControl>

        <!-- Footer Status -->
        <TextBlock Grid.Row="2" x:Name="TxtStatus" Text="Ready." FontSize="11" Foreground="#6E768A" Margin="0,8,0,0"/>
    </Grid>
</Window>
'@

$compileXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        x:Name="DlgCompile"
        Title="Faye v0.1.2 — Shader &amp; Pipeline Compilation"
        Width="820" Height="560" MinWidth="700" MinHeight="440"
        WindowStartupLocation="CenterOwner"
        ResizeMode="CanResize"
        ShowInTaskbar="False"
        Background="#14151A" Foreground="#F4F4F6"
        FontFamily="Segoe UI">
    <Window.Resources>
        <Style TargetType="TextBlock">
            <Setter Property="Foreground" Value="#F4F4F6"/>
        </Style>
        <Style x:Key="DialogButton" TargetType="Button">
            <Setter Property="Background" Value="#1D202B"/>
            <Setter Property="Foreground" Value="#F4F4F6"/>
            <Setter Property="BorderBrush" Value="#2D3244"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="16,7"/>
            <Setter Property="Cursor" Value="Hand"/>
        </Style>
        <Style x:Key="DialogAccentButton" TargetType="Button">
            <Setter Property="Background" Value="#A855F7"/>
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="BorderBrush" Value="#A855F7"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="16,7"/>
            <Setter Property="Cursor" Value="Hand"/>
        </Style>
        <Style TargetType="ProgressBar">
            <Setter Property="Height" Value="14"/>
            <Setter Property="Foreground" Value="#A855F7"/>
            <Setter Property="Background" Value="#191B24"/>
            <Setter Property="BorderBrush" Value="#2D3244"/>
            <Setter Property="BorderThickness" Value="1"/>
        </Style>
    </Window.Resources>
    <Grid Margin="18">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <TextBlock Grid.Row="0" x:Name="TxtCompileStep" Text="Preparing..." FontSize="14" FontWeight="SemiBold" Foreground="#F4F4F6" Margin="0,0,0,9"/>
        <ProgressBar Grid.Row="1" x:Name="PbarCompile" Minimum="0" Maximum="100" Value="0" IsIndeterminate="True" Margin="0,0,0,7"/>
        <TextBlock Grid.Row="2" x:Name="TxtCompileCount" Text="Preparing..." FontSize="12.5" Foreground="#C8CEDE" Margin="0,0,0,4"/>
        <TextBlock Grid.Row="3" x:Name="TxtCompileDoing" Text="" FontSize="11.5" Foreground="#A6ADBE" TextWrapping="Wrap" Margin="0,0,0,10"/>
        <Border Grid.Row="4" Background="#0F1015" BorderBrush="#2D3244" BorderThickness="1" CornerRadius="5" Padding="2">
            <TextBox x:Name="TxtCompileLog" IsReadOnly="True" FontFamily="Consolas" FontSize="11.5"
                     Background="#0F1015" Foreground="#C8CEDE" BorderThickness="0"
                     VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto"
                     TextWrapping="NoWrap" AcceptsReturn="True" IsUndoEnabled="False"
                     Padding="6,4"/>
        </Border>
        <Grid Grid.Row="5" Margin="0,12,0,0">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>
            <TextBlock Grid.Column="0" x:Name="TxtCompileStatus" Text="Starting compiler..." FontSize="11.5" Foreground="#A6ADBE" VerticalAlignment="Center" TextWrapping="Wrap" Margin="0,0,12,0"/>
            <Button Grid.Column="1" x:Name="BtnCompileCancel" Content="Cancel" Style="{StaticResource DialogAccentButton}" MinWidth="100"/>
        </Grid>
    </Grid>
</Window>
'@

$reader = [System.Xml.XmlNodeReader]::new([xml]$xaml)
$window = [System.Windows.Markup.XamlReader]::Load($reader)

$MainTabs            = $window.FindName('MainTabs')
$TabLaunch           = $window.FindName('TabLaunch')
$TabRuntimes         = $window.FindName('TabRuntimes')
$TabHealth           = $window.FindName('TabHealth')
$TxtHardware         = $window.FindName('TxtHardware')
$TxtReadinessSummary = $window.FindName('TxtReadinessSummary')
$BtnQuickRuntimes    = $window.FindName('BtnQuickRuntimes')
$TxtGameDir          = $window.FindName('TxtGameDir')
$BtnBrowse           = $window.FindName('BtnBrowse')
$LblFps              = $window.FindName('LblFps')
$LblDenoiser         = $window.FindName('LblDenoiser')
$LblTexHeap          = $window.FindName('LblTexHeap')
$LblVSync            = $window.FindName('LblVSync')
$LblSteadyGI         = $window.FindName('LblSteadyGI')
$LblExtraEnv         = $window.FindName('LblExtraEnv')
$CmbFps              = $window.FindName('CmbFps')
$CmbDenoiser         = $window.FindName('CmbDenoiser')
$CmbTexHeap          = $window.FindName('CmbTexHeap')
$ChkVSync            = $window.FindName('ChkVSync')
$ChkSteadyGI         = $window.FindName('ChkSteadyGI')
$TxtExtraEnv         = $window.FindName('TxtExtraEnv')
$BtnPrecompile       = $window.FindName('BtnPrecompile')
$BtnImportSaves      = $window.FindName('BtnImportSaves')
$BtnClearShaderCache = $window.FindName('BtnClearShaderCache')
$BtnOpenData         = $window.FindName('BtnOpenData')
$BtnLogs             = $window.FindName('BtnLogs')
$BtnSave             = $window.FindName('BtnSave')
$BtnResetDefaults    = $window.FindName('BtnResetDefaults')
$BtnPlay             = $window.FindName('BtnPlay')
$BtnRefreshRuntimes  = $window.FindName('BtnRefreshRuntimes')
$BtnDownloadRequired = $window.FindName('BtnDownloadRequired')
$PnlRuntimes         = $window.FindName('PnlRuntimes')
$TxtRuntimeProgress  = $window.FindName('TxtRuntimeProgress')
$TxtHealthSummary    = $window.FindName('TxtHealthSummary')
$BtnRunHealth        = $window.FindName('BtnRunHealth')
$BtnCopyHealth       = $window.FindName('BtnCopyHealth')
$PnlHealth           = $window.FindName('PnlHealth')
$TxtStatus           = $window.FindName('TxtStatus')

$bc           = [System.Windows.Media.BrushConverter]::new()
$brushOk      = $bc.ConvertFromString('#4ADE80')
$brushWarn    = $bc.ConvertFromString('#FBBF24')
$brushFail    = $bc.ConvertFromString('#F87171')
$brushMuted   = $bc.ConvertFromString('#A6ADBE')
$brushAccent  = $bc.ConvertFromString('#A855F7')
$brushRowBg   = $bc.ConvertFromString('#14151A')
$brushBorder  = $bc.ConvertFromString('#2D3244')
$brushText    = $bc.ConvertFromString('#F4F4F6')
$brushSubtle  = $bc.ConvertFromString('#6E768A')

$script:DownloadActive = $false
$script:LastHealthReport = $null
$script:RuntimeButtons = New-Object System.Collections.ArrayList

$script:CompileRunning = $false
$script:CompileFinished = $false
$script:CompileProc = $null
$script:CompileQueue = $null
$script:CompileReaders = @()
$script:CompileTimer = $null
$script:CompileLogLines = New-Object System.Collections.ArrayList
$script:CompileEmbedDir = $null
$script:CompileCancelRequested = $false
$script:CompileCancelRequestedAt = $null
$script:CompileCancelKilled = $false
$script:CompileStateSeen = $false

$script:PlayProc = $null
$script:PlayTimer = $null

function New-FayeCompileDialog {
    $compileReader = [System.Xml.XmlNodeReader]::new([xml]$script:compileXaml)
    $dlg = [System.Windows.Markup.XamlReader]::Load($compileReader)
    $script:CompileDialog = $dlg
    $script:DlgCompileRoot = $dlg.FindName('DlgCompile')
    if ($null -eq $script:DlgCompileRoot) { $script:DlgCompileRoot = $dlg }
    $script:TxtCompileStep = $dlg.FindName('TxtCompileStep')
    $script:PbarCompile = $dlg.FindName('PbarCompile')
    $script:TxtCompileCount = $dlg.FindName('TxtCompileCount')
    $script:TxtCompileDoing = $dlg.FindName('TxtCompileDoing')
    $script:TxtCompileLog = $dlg.FindName('TxtCompileLog')
    $script:TxtCompileStatus = $dlg.FindName('TxtCompileStatus')
    $script:BtnCompileCancel = $dlg.FindName('BtnCompileCancel')

    if ($script:BtnCompileCancel) {
        $script:BtnCompileCancel.Add_Click({
            if ($script:CompileFinished) {
                $script:CompileDialog.Close()
                return
            }
            if (-not $script:CompileRunning -or $script:CompileCancelRequested) { return }
            $ans = [System.Windows.MessageBox]::Show(
                "Cancel shader compilation?`n`nPartial progress is saved so you can resume later.",
                'Faye v0.1.2 — Cancel Compilation',
                [System.Windows.MessageBoxButton]::YesNo,
                [System.Windows.MessageBoxImage]::Question
            )
            if ($ans -eq [System.Windows.MessageBoxResult]::Yes) {
                Request-FayeCompileCancel
            }
        })
    }
    $dlg.Add_Closing({
        param($sender, $e)
        if ($script:CompileRunning -and -not $script:CompileFinished) {
            if (-not $script:CompileCancelRequested) {
                $ans = [System.Windows.MessageBox]::Show(
                    "Cancel shader compilation and close this window?`n`nPartial progress is saved so you can resume later.",
                    'Faye v0.1.2 — Cancel Compilation',
                    [System.Windows.MessageBoxButton]::YesNo,
                    [System.Windows.MessageBoxImage]::Question
                )
                if ($ans -eq [System.Windows.MessageBoxResult]::Yes) {
                    Request-FayeCompileCancel
                }
            }
            $e.Cancel = $true
        }
    })
    return $script:CompileDialog
}

function Select-ComboByTag($Combo, [string]$TagValue) {
    for ($i = 0; $i -lt $Combo.Items.Count; $i++) {
        if ([string]$Combo.Items[$i].Tag -eq $TagValue) {
            $Combo.SelectedIndex = $i
            return
        }
    }
    $Combo.SelectedIndex = 0
}

function Get-CurrentValues {
    return @{
        GameDir       = $TxtGameDir.Text.Trim()
        Fps           = if ($CmbFps.SelectedItem) { [string]$CmbFps.SelectedItem.Tag } else { '30' }
        Denoiser      = if ($CmbDenoiser.SelectedItem) { [string]$CmbDenoiser.SelectedItem.Tag } else { 'vanilla' }
        TextureHeapMb = if ($CmbTexHeap.SelectedItem) { [string]$CmbTexHeap.SelectedItem.Tag } else { 'auto' }
        VSync         = if ($ChkVSync.IsChecked) { '1' } else { '0' }
        SteadyGI      = if ($ChkSteadyGI.IsChecked) { '1' } else { '0' }
        ExtraEnv      = $TxtExtraEnv.Text.Trim()
    }
}

function Update-ModifiedIndicators {
    $vals = Get-CurrentValues
    $pairs = @(
        @($LblFps,      'FPS Cap',       ($vals.Fps -ne '30')),
        @($LblDenoiser, 'RT Denoiser',   ($vals.Denoiser -ne 'vanilla')),
        @($LblTexHeap,  'Texture Heaps', ($vals.TextureHeapMb -ne 'auto')),
        @($LblVSync,    'VSync',         ($vals.VSync -ne '1')),
        @($LblSteadyGI, 'Steady GI',     ($vals.SteadyGI -eq '1')),
        @($LblExtraEnv, 'Extra Env Vars',(-not [string]::IsNullOrWhiteSpace($vals.ExtraEnv)))
    )
    foreach ($p in $pairs) {
        $lbl = $p[0]; $baseText = $p[1]; $isMod = $p[2]
        if ($isMod) {
            $lbl.Text = "$baseText *"
            $lbl.Foreground = $brushAccent
            $lbl.FontWeight = [System.Windows.FontWeights]::SemiBold
        } else {
            $lbl.Text = $baseText
            $lbl.Foreground = $brushMuted
            $lbl.FontWeight = [System.Windows.FontWeights]::Normal
        }
    }
}

function Set-RuntimeButtonsEnabled([bool]$Enabled) {
    $BtnDownloadRequired.IsEnabled = $Enabled
    $BtnRefreshRuntimes.IsEnabled  = $Enabled
    foreach ($b in $script:RuntimeButtons) {
        $b.IsEnabled = $Enabled
    }
}

function Start-RuntimeDownload([object[]]$Entries) {
    if ($script:DownloadActive) { return }
    $baseDir = Resolve-RuntimeBase
    $script:DownloadActive = $true
    Set-RuntimeButtonsEnabled $false
    $TxtRuntimeProgress.Text = "Starting verified download of $($Entries.Count) runtime(s)..."
    $TxtRuntimeProgress.Foreground = $brushAccent

    $ps = [powershell]::Create()
    $scriptBlock = {
        param($TargetEntries, $BaseDir, $UiWindow, $OnProgress, $OnDone)
        $ErrorActionPreference = 'Stop'
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

        $reportProgress = {
            param([string]$msg)
            $UiWindow.Dispatcher.Invoke([Action[string]]$OnProgress, $msg)
        }
        $downloadFile = {
            param([string]$url, [string]$destPart)
            $wc = New-Object System.Net.WebClient
            try {
                $wc.Headers.Add('User-Agent', 'Faye-Launcher/0.1.2')
                $wc.DownloadFile($url, $destPart)
            } finally {
                $wc.Dispose()
            }
        }
        $hashUpper = {
            param([string]$p)
            $sha = [System.Security.Cryptography.SHA256]::Create()
            $fs = [System.IO.File]::OpenRead($p)
            try {
                $bytes = $sha.ComputeHash($fs)
                return ([BitConverter]::ToString($bytes) -replace '-', '').ToUpperInvariant()
            } finally {
                $fs.Dispose()
                $sha.Dispose()
            }
        }

        $errors = New-Object System.Collections.ArrayList
        $installed = New-Object System.Collections.ArrayList
        foreach ($entry in $TargetEntries) {
            if ($entry.ManualOnly) { continue }
            $stage = Join-Path ([IO.Path]::GetTempPath()) ('faye-rt-' + [guid]::NewGuid().ToString('N'))
            $zip = $null
            try {
                New-Item -ItemType Directory -Force -Path $stage | Out-Null
                & $reportProgress "Downloading $($entry.Name)..."
                if ($entry.ArchiveUrl) {
                    $archPart = Join-Path $stage 'archive.part'
                    & $downloadFile $entry.ArchiveUrl $archPart
                    & $reportProgress "Verifying SHA-256 for $($entry.Name) archive..."
                    $archHash = & $hashUpper $archPart
                    if ($archHash -ne $entry.ArchiveSha256.ToUpperInvariant()) {
                        throw "Archive SHA-256 mismatch: got $archHash"
                    }
                    $zip = [System.IO.Compression.ZipFile]::OpenRead($archPart)
                }

                $stagedPairs = @()
                foreach ($f in $entry.Files) {
                    $tmpOut = Join-Path $stage ([guid]::NewGuid().ToString('N') + '.part')
                    if ($zip) {
                        $ze = $zip.GetEntry($f.Entry)
                        if (-not $ze) { throw "Missing archive entry '$($f.Entry)'" }
                        [System.IO.Compression.ZipFileExtensions]::ExtractToFile($ze, $tmpOut, $true)
                    } else {
                        & $reportProgress "Downloading $(Split-Path -Leaf $f.RelPath)..."
                        & $downloadFile $f.Url $tmpOut
                    }
                    $actual = & $hashUpper $tmpOut
                    if ($actual -ne $f.Sha256.ToUpperInvariant()) {
                        throw "$(Split-Path -Leaf $f.RelPath) SHA-256 mismatch: got $actual"
                    }
                    $stagedPairs += ,@($tmpOut, (Join-Path $BaseDir $f.RelPath))
                }

                if ($zip) { $zip.Dispose(); $zip = $null }

                foreach ($pair in $stagedPairs) {
                    $src = $pair[0]; $dst = $pair[1]
                    $dstDir = Split-Path -Parent $dst
                    [System.IO.Directory]::CreateDirectory($dstDir) | Out-Null
                    $dstPart = "$dst.$([guid]::NewGuid().ToString('N')).part"
                    [System.IO.File]::Copy($src, $dstPart, $true)
                    if ([System.IO.File]::Exists($dst)) {
                        [System.IO.File]::Delete($dst)
                    }
                    [System.IO.File]::Move($dstPart, $dst)
                }
                [void]$installed.Add($entry.Name)
            } catch {
                [void]$errors.Add("$($entry.Name): $($_.Exception.Message)")
            } finally {
                if ($zip) { $zip.Dispose() }
                Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
        $summary = if ($errors.Count -eq 0) {
            "Verified & installed: $($installed -join ', ')"
        } else {
            "Error: $($errors -join ' | ')"
        }
        $null = $UiWindow.Dispatcher.BeginInvoke([Action[bool, string]]$OnDone, ($errors.Count -eq 0), $summary)
    }

    $onProgress = [Action[string]]{
        param($msg)
        $TxtRuntimeProgress.Text = $msg
        $TxtStatus.Text = $msg
    }
    $onDone = [Action[bool, string]]{
        param($ok, $summary)
        if ($script:ActiveDownloadPs) {
            try {
                if ($script:ActiveDownloadHandle) {
                    $null = $script:ActiveDownloadPs.EndInvoke($script:ActiveDownloadHandle)
                }
            } catch {
            } finally {
                $script:ActiveDownloadPs.Dispose()
                $script:ActiveDownloadPs = $null
                $script:ActiveDownloadHandle = $null
            }
        }
        $script:DownloadActive = $false
        $TxtRuntimeProgress.Text = $summary
        $TxtRuntimeProgress.Foreground = if ($ok) { $brushOk } else { $brushFail }
        $TxtStatus.Text = $summary
        Refresh-AllViews
        Set-RuntimeButtonsEnabled $true
    }

    [void]$ps.AddScript($scriptBlock)
    [void]$ps.AddArgument($Entries)
    [void]$ps.AddArgument($baseDir)
    [void]$ps.AddArgument($window)
    [void]$ps.AddArgument($onProgress)
    [void]$ps.AddArgument($onDone)
    $script:ActiveDownloadPs = $ps
    $script:ActiveDownloadHandle = $ps.BeginInvoke()
}

function Refresh-RuntimesTab {
    $baseDir = Resolve-RuntimeBase
    $PnlRuntimes.Children.Clear()
    $script:RuntimeButtons.Clear()
    $missingReq = 0

    foreach ($entry in $RuntimeCatalog) {
        $st = Get-RuntimeEntryStatus $entry $baseDir
        if ($entry.Required -and -not $st.Ok) { $missingReq++ }

        $card = New-Object System.Windows.Controls.Border
        $card.Background = $brushRowBg
        $card.BorderBrush = $brushBorder
        $card.BorderThickness = New-Object System.Windows.Thickness(1)
        $card.CornerRadius = New-Object System.Windows.CornerRadius(5)
        $card.Padding = New-Object System.Windows.Thickness(10, 8, 10, 8)
        $card.Margin = New-Object System.Windows.Thickness(0, 0, 0, 7)

        $grid = New-Object System.Windows.Controls.Grid
        $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = [System.Windows.GridLength]::Auto
        $c2 = New-Object System.Windows.Controls.ColumnDefinition; $c2.Width = [System.Windows.GridLength]::Auto
        $grid.ColumnDefinitions.Add($c0); $grid.ColumnDefinitions.Add($c1); $grid.ColumnDefinitions.Add($c2)

        $info = New-Object System.Windows.Controls.StackPanel
        $titleRow = New-Object System.Windows.Controls.StackPanel
        $titleRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal

        $tbName = New-Object System.Windows.Controls.TextBlock
        $tbName.Text = $entry.Name
        $tbName.FontWeight = [System.Windows.FontWeights]::SemiBold
        $tbName.FontSize = 12.5
        $tbName.Foreground = $brushText
        $titleRow.Children.Add($tbName) | Out-Null

        $tbTag = New-Object System.Windows.Controls.TextBlock
        $tbTag.Text = if ($entry.Required) { '  [Required]' } else { '  [Optional]' }
        $tbTag.FontSize = 11
        $tbTag.Foreground = if ($entry.Required) { $brushAccent } else { $brushSubtle }
        $tbTag.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        $titleRow.Children.Add($tbTag) | Out-Null

        $tbNote = New-Object System.Windows.Controls.TextBlock
        $tbNote.Text = "$($entry.Note) ($($st.Detail))"
        $tbNote.FontSize = 11
        $tbNote.Foreground = $brushMuted
        $tbNote.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)

        $info.Children.Add($titleRow) | Out-Null
        $info.Children.Add($tbNote) | Out-Null
        [System.Windows.Controls.Grid]::SetColumn($info, 0)
        $grid.Children.Add($info) | Out-Null

        $tbBadge = New-Object System.Windows.Controls.TextBlock
        $tbBadge.Text = $st.Badge
        $tbBadge.FontSize = 11.5
        $tbBadge.FontWeight = [System.Windows.FontWeights]::SemiBold
        $tbBadge.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        $tbBadge.Margin = New-Object System.Windows.Thickness(10, 0, 10, 0)
        $tbBadge.Foreground = switch ($st.State) {
            'Verified' { $brushOk }
            'OtherVer' { $brushWarn }
            'Mismatch' { $brushFail }
            default    { if ($entry.Required) { $brushFail } else { $brushMuted } }
        }
        [System.Windows.Controls.Grid]::SetColumn($tbBadge, 1)
        $grid.Children.Add($tbBadge) | Out-Null

        $btn = New-Object System.Windows.Controls.Button
        $btn.Style = $window.FindResource('SmallButton')
        $btn.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        $btn.Tag = $entry
        if ($entry.ManualOnly) {
            $btn.Content = 'Open Releases'
            $btn.Add_Click({
                param($sender, $e)
                Start-Process $sender.Tag.ReleasesUrl | Out-Null
            })
        } else {
            $btn.Content = switch ($st.State) {
                'Verified' { 'Re-verify / Reinstall' }
                'OtherVer' { 'Reinstall Official' }
                default    { 'Download' }
            }
            $btn.Add_Click({
                param($sender, $e)
                Start-RuntimeDownload @($sender.Tag)
            })
        }
        $btn.IsEnabled = (-not $script:DownloadActive)
        [void]$script:RuntimeButtons.Add($btn)
        [System.Windows.Controls.Grid]::SetColumn($btn, 2)
        $grid.Children.Add($btn) | Out-Null

        $card.Child = $grid
        $PnlRuntimes.Children.Add($card) | Out-Null
    }

    $BtnDownloadRequired.Content = if ($missingReq -gt 0) { "Download Required Runtimes ($missingReq)" } else { 'All Required Verified' }
}

function Refresh-HealthTab {
    $baseDir = Resolve-RuntimeBase
    $gDir = $TxtGameDir.Text.Trim()
    $rep = Invoke-FayeHealthCheck $baseDir $gDir
    $script:LastHealthReport = $rep

    $TxtHardware.Text = $rep.Hardware.Summary
    $TxtHealthSummary.Text = $rep.Summary
    $TxtHealthSummary.Foreground = if ($rep.FailCount -eq 0) { $brushOk } else { $brushFail }

    if ($rep.FailCount -eq 0) {
        $TxtReadinessSummary.Text = "Ready: All required runtimes & checks passed ($($rep.WarnCount) note(s))."
        $TxtReadinessSummary.Foreground = $brushOk
        $BtnQuickRuntimes.Visibility = [System.Windows.Visibility]::Collapsed
    } else {
        $TxtReadinessSummary.Text = "Attention: $($rep.FailCount) required item(s) missing — see Runtimes / Health Check."
        $TxtReadinessSummary.Foreground = $brushWarn
        $BtnQuickRuntimes.Visibility = [System.Windows.Visibility]::Visible
    }

    $PnlHealth.Children.Clear()
    foreach ($c in $rep.Checks) {
        $row = New-Object System.Windows.Controls.Border
        $row.Background = $brushRowBg
        $row.BorderBrush = $brushBorder
        $row.BorderThickness = New-Object System.Windows.Thickness(1)
        $row.CornerRadius = New-Object System.Windows.CornerRadius(5)
        $row.Padding = New-Object System.Windows.Thickness(10, 7, 10, 7)
        $row.Margin = New-Object System.Windows.Thickness(0, 0, 0, 6)

        $grid = New-Object System.Windows.Controls.Grid
        $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = New-Object System.Windows.GridLength(54)
        $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $grid.ColumnDefinitions.Add($c0); $grid.ColumnDefinitions.Add($c1)

        $badge = New-Object System.Windows.Controls.TextBlock
        $badge.Text = $c.Status
        $badge.FontWeight = [System.Windows.FontWeights]::Bold
        $badge.FontSize = 11.5
        $badge.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        $badge.Foreground = switch ($c.Status) {
            'PASS' { $brushOk }
            'WARN' { $brushWarn }
            'FAIL' { $brushFail }
            default { $brushMuted }
        }
        [System.Windows.Controls.Grid]::SetColumn($badge, 0)
        $grid.Children.Add($badge) | Out-Null

        $sp = New-Object System.Windows.Controls.StackPanel
        $tbTitle = New-Object System.Windows.Controls.TextBlock
        $tbTitle.Text = "$($c.Name) — $($c.Detail)"
        $tbTitle.FontSize = 12
        $tbTitle.TextWrapping = [System.Windows.TextWrapping]::Wrap
        $tbTitle.Foreground = $brushText
        $sp.Children.Add($tbTitle) | Out-Null

        if ($c.Fix) {
            $tbFix = New-Object System.Windows.Controls.TextBlock
            $tbFix.Text = $c.Fix
            $tbFix.FontSize = 11
            $tbFix.TextWrapping = [System.Windows.TextWrapping]::Wrap
            $tbFix.Foreground = $brushMuted
            $tbFix.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
            $sp.Children.Add($tbFix) | Out-Null
        }

        [System.Windows.Controls.Grid]::SetColumn($sp, 1)
        $grid.Children.Add($sp) | Out-Null

        $row.Child = $grid
        $PnlHealth.Children.Add($row) | Out-Null
    }
}

function Refresh-AllViews {
    Update-ModifiedIndicators
    Refresh-RuntimesTab
    Refresh-HealthTab
}

function Join-WinProcessArgs([string[]]$ArgList) {
    $parts = New-Object System.Collections.ArrayList
    foreach ($a in $ArgList) {
        if ($null -eq $a) { [void]$parts.Add('""'); continue }
        $s = [string]$a
        if ($s.Length -eq 0) { [void]$parts.Add('""'); continue }
        if ($s -notmatch '[\s"]') { [void]$parts.Add($s); continue }
        $escaped = $s -replace '(\\*)"', '$1$1\"'
        $escaped = $escaped -replace '(\\+)$', '$1$1'
        [void]$parts.Add('"' + $escaped + '"')
    }
    return ($parts -join ' ')
}

function Get-ExtraEnvMap([string]$ExtraEnv) {
    $map = @{}
    if (-not $ExtraEnv) { return $map }
    foreach ($pair in ($ExtraEnv -split ';')) {
        $trimmed = $pair.Trim()
        if (-not $trimmed) { continue }
        $eq = $trimmed.IndexOf('=')
        if ($eq -gt 0) {
            $map[$trimmed.Substring(0, $eq).Trim()] = $trimmed.Substring($eq + 1).Trim()
        }
    }
    return $map
}

function New-FayeProcessStartInfo([string]$FileName, [string[]]$ArgList, [hashtable]$EnvOverrides, [switch]$NoRedirect) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $FileName
    $psi.Arguments = (Join-WinProcessArgs $ArgList)
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    if ($NoRedirect) {
        $psi.RedirectStandardOutput = $false
        $psi.RedirectStandardError = $false
    } else {
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
    }
    $psi.RedirectStandardInput = $false
    $psi.WorkingDirectory = $RootDir
    if ($EnvOverrides) {
        foreach ($k in $EnvOverrides.Keys) {
            if ($null -eq $EnvOverrides[$k]) {
                if ($psi.EnvironmentVariables.ContainsKey([string]$k)) { $psi.EnvironmentVariables.Remove([string]$k) }
            } else {
                $psi.EnvironmentVariables[[string]$k] = [string]$EnvOverrides[$k]
            }
        }
    }
    return $psi
}

function Start-FayeStreamReader($Reader, $Queue, [int]$MaxQueued = 2000) {
    $rs = [powershell]::Create()
    $sb = {
        param($InReader, $Q, $Cap)
        try {
            while ($true) {
                $line = $InReader.ReadLine()
                if ($null -eq $line) { break }
                [void]$Q.Enqueue($line)
                $dropped = $null
                while ($Q.Count -gt $Cap) {
                    if (-not $Q.TryDequeue([ref]$dropped)) { break }
                }
            }
        } catch { }
    }
    [void]$rs.AddScript($sb)
    [void]$rs.AddArgument($Reader)
    [void]$rs.AddArgument($Queue)
    [void]$rs.AddArgument($MaxQueued)
    $handle = $rs.BeginInvoke()
    return [pscustomobject]@{ PowerShell = $rs; Handle = $handle }
}

function Stop-FayeReaders($Readers) {
    if (-not $Readers) { return }
    foreach ($r in $Readers) {
        if ($null -eq $r) { continue }
        try {
            if ($r.Handle -and $r.Handle.AsyncWaitHandle) {
                [void]$r.Handle.AsyncWaitHandle.WaitOne(1000)
            }
            if ($r.Handle) { $null = $r.PowerShell.EndInvoke($r.Handle) }
        } catch { }
        try { $r.PowerShell.Dispose() } catch { }
    }
}

function Receive-FayeQueuedLines($Queue, $LineList, [int]$MaxLines) {
    if ($null -eq $Queue) { return $false }
    $changed = $false
    $line = $null
    while ($Queue.TryDequeue([ref]$line)) {
        $changed = $true
        [void]$LineList.Add([string]$line)
    }
    while ($LineList.Count -gt $MaxLines) {
        $LineList.RemoveAt(0)
    }
    return $changed
}

function Stop-FayeProcessTree([int]$ProcessId) {
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = 'taskkill.exe'
        $psi.Arguments = "/PID $ProcessId /T /F"
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $p = [System.Diagnostics.Process]::Start($psi)
        if ($p) {
            try { $null = $p.StandardOutput.ReadToEnd() } catch { }
            try { $null = $p.StandardError.ReadToEnd() } catch { }
            [void]$p.WaitForExit(3000)
            $p.Dispose()
        }
    } catch { }
}

function Request-FayeCompileCancel {
    if ($script:CompileFinished -or $script:CompileCancelRequested) { return }
    if (-not $script:CompileProc) { return }
    $script:CompileCancelRequested = $true
    $script:CompileCancelRequestedAt = [DateTime]::UtcNow
    if ($script:CompileEmbedDir) {
        try {
            [System.IO.File]::WriteAllText((Join-Path $script:CompileEmbedDir 'action.txt'), 'quit')
        } catch { }
    }
    $script:BtnCompileCancel.IsEnabled = $false
    $script:BtnCompileCancel.Content = 'Cancelling...'
    $script:TxtCompileStatus.Text = 'Cancelling — asking the compiler to stop cleanly and save partial progress...'
    $script:TxtCompileStatus.Foreground = $brushWarn
}

function Update-FayeCompileDialog {
    if ($script:CompileFinished) { return }
    $logChanged = Receive-FayeQueuedLines $script:CompileQueue $script:CompileLogLines 400
    if ($logChanged) {
        if (-not $script:CompileStateSeen) {
            for ($i = $script:CompileLogLines.Count - 1; $i -ge 0 -and $i -ge ($script:CompileLogLines.Count - 12); $i--) {
                $lineText = [string]$script:CompileLogLines[$i]
                if ($lineText -match 'PROGRESS .*?\(step\s+(\d+)\s+of\s+(\d+)\).*?(\d+)\s*%') {
                    $pct = [int]$Matches[3]
                    $script:TxtCompileStep.Text = "Step $($Matches[1]) of $($Matches[2])"
                    $script:TxtCompileCount.Text = "$pct %"
                    $script:PbarCompile.IsIndeterminate = $false
                    $script:PbarCompile.Value = $pct
                    break
                } elseif ($lineText -match 'PROGRESS .*?(\d+)\s*%') {
                    $pct = [int]$Matches[1]
                    $script:TxtCompileStep.Text = 'Compiling shaders & pipelines'
                    $script:TxtCompileCount.Text = "$pct %"
                    $script:PbarCompile.IsIndeterminate = $false
                    $script:PbarCompile.Value = $pct
                    break
                }
            }
        }
        $script:TxtCompileLog.Text = ($script:CompileLogLines -join "`r`n")
        $script:TxtCompileLog.ScrollToEnd()
    }

    if ($script:CompileEmbedDir) {
        $statePath = Join-Path $script:CompileEmbedDir 'state.json'
        if (Test-Path -LiteralPath $statePath -PathType Leaf) {
            try {
                $raw = [System.IO.File]::ReadAllText($statePath)
                if ($raw) {
                    $st = $raw | ConvertFrom-Json
                    $script:CompileStateSeen = $true
                    if ($null -ne $st.stepLine -and [string]$st.stepLine) { $script:TxtCompileStep.Text = [string]$st.stepLine }
                    if ($null -ne $st.countLine -and [string]$st.countLine) { $script:TxtCompileCount.Text = [string]$st.countLine }
                    if ($null -ne $st.doingLine) { $script:TxtCompileDoing.Text = [string]$st.doingLine }
                    $ind = $false
                    if ($st.indeterminate -eq $true) { $ind = $true }
                    $script:PbarCompile.IsIndeterminate = $ind
                    if (-not $ind) {
                        $pct = 0.0
                        try { $pct = [double]$st.percent } catch { $pct = 0.0 }
                        if ($pct -lt 0) { $pct = 0 } elseif ($pct -gt 100) { $pct = 100 }
                        $script:PbarCompile.Value = $pct
                    }
                }
            } catch { }
        }
    }

    if ($script:CompileCancelRequested -and -not $script:CompileCancelKilled -and $script:CompileProc) {
        if ($script:CompileCancelRequestedAt) {
            $elapsed = ([DateTime]::UtcNow - $script:CompileCancelRequestedAt).TotalSeconds
            if ($elapsed -ge 5.0 -and -not $script:CompileProc.HasExited) {
                $script:CompileCancelKilled = $true
                try { Stop-FayeProcessTree $script:CompileProc.Id } catch { }
            }
        }
    }

    if ($script:CompileProc -and $script:CompileProc.HasExited) {
        if ($script:CompileTimer) {
            try { $script:CompileTimer.Stop() } catch { }
            $script:CompileTimer = $null
        }
        $code = 0
        try { $code = $script:CompileProc.ExitCode } catch { $code = 1 }
        foreach ($r in $script:CompileReaders) {
            try {
                if ($r.Handle -and $r.Handle.AsyncWaitHandle) { [void]$r.Handle.AsyncWaitHandle.WaitOne(300) }
            } catch { }
        }
        if (Receive-FayeQueuedLines $script:CompileQueue $script:CompileLogLines 400) {
            $script:TxtCompileLog.Text = ($script:CompileLogLines -join "`r`n")
            $script:TxtCompileLog.ScrollToEnd()
        }
        Stop-FayeReaders $script:CompileReaders
        $script:CompileReaders = @()
        try { $script:CompileProc.Dispose() } catch { }
        $script:CompileProc = $null
        $script:CompileQueue = $null
        if ($script:CompileEmbedDir) {
            try { Remove-Item -LiteralPath $script:CompileEmbedDir -Recurse -Force -ErrorAction SilentlyContinue } catch { }
            $script:CompileEmbedDir = $null
        }
        $script:CompileRunning = $false
        $script:CompileFinished = $true

        $script:PbarCompile.IsIndeterminate = $false
        if ($script:CompileCancelRequested) {
            $script:TxtCompileStep.Text = 'Cancelled'
            $script:TxtCompileStatus.Text = 'Cancelled — partial shader and pipeline progress was saved.'
            $script:TxtCompileStatus.Foreground = $brushWarn
            $script:TxtCompileDoing.Text = ''
            $script:TxtStatus.Text = 'Shader precompile cancelled — partial progress saved.'
        } elseif ($code -eq 0) {
            $script:PbarCompile.Value = 100
            $script:TxtCompileStep.Text = 'Complete'
            $script:TxtCompileCount.Text = '100%'
            $script:TxtCompileDoing.Text = ''
            $script:TxtCompileStatus.Text = 'Complete — shader pack and pipelines are ready.'
            $script:TxtCompileStatus.Foreground = $brushOk
            $script:TxtStatus.Text = 'Shader & pipeline precompile complete.'
        } else {
            $script:TxtCompileStep.Text = 'Failed'
            $script:TxtCompileStatus.Text = "Failed (exit code $code) — see log above."
            $script:TxtCompileStatus.Foreground = $brushFail
            $script:TxtStatus.Text = "Shader precompile failed (exit code $code)."
        }
        $script:BtnCompileCancel.Content = 'Close'
        $script:BtnCompileCancel.IsEnabled = $true
        try { $script:BtnCompileCancel.Style = $script:CompileDialog.FindResource('DialogButton') } catch { }
        try { Refresh-HealthTab } catch { }
    }
}

function Start-FayePrecompile {
    if ($script:CompileRunning) { return }
    [void](New-FayeCompileDialog)
    $vals = Get-CurrentValues
    if (-not $vals.GameDir -or -not (Test-Path -LiteralPath (Join-Path $vals.GameDir 'game_scarlett_master.exe') -PathType Leaf)) {
        [System.Windows.MessageBox]::Show(
            "game_scarlett_master.exe was not found in:`n`n$($vals.GameDir)`n`nPlease select your Xbox v1.0.2.1 game folder first.",
            'Faye v0.1.2 — Game Folder Required',
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Warning
        ) | Out-Null
        return
    }
    Write-FayeIni $IniPath $vals
    $psExe = (Get-Process -Id $PID).Path
    $cliArgs = @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass',
        '-File', $FayeCli,
        'precompile',
        '-GameDir', $vals.GameDir,
        '-Fps', $vals.Fps,
        '-Denoiser', $vals.Denoiser,
        '-TextureHeapMb', $vals.TextureHeapMb,
        '-VSync', $(if ($vals.VSync -eq '1') { 'on' } else { 'off' })
    )
    if ($vals.SteadyGI -eq '1') { $cliArgs += '-SteadyGI' }

    $embedDir = Join-Path ([System.IO.Path]::GetTempPath()) ('faye-prep-' + [guid]::NewGuid().ToString('N'))
    try {
        New-Item -ItemType Directory -Force -Path $embedDir | Out-Null
    } catch {
        [System.Windows.MessageBox]::Show("Could not create temporary compiler state folder:`n`n$embedDir`n`n$($_.Exception.Message)", 'Faye v0.1.2 — Precompile Failed', [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Error) | Out-Null
        return
    }
    $envMap = Get-ExtraEnvMap $vals.ExtraEnv
    $envMap['TEQUILA_NATIVE_EMBED_DIR'] = $embedDir
    $psi = New-FayeProcessStartInfo $psExe $cliArgs $envMap
    try {
        $proc = [System.Diagnostics.Process]::Start($psi)
    } catch {
        try { Remove-Item -LiteralPath $embedDir -Recurse -Force -ErrorAction SilentlyContinue } catch { }
        [System.Windows.MessageBox]::Show("Could not start the shader compiler:`n`n$($_.Exception.Message)", 'Faye v0.1.2 — Precompile Failed', [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Error) | Out-Null
        $TxtStatus.Text = 'Failed to start shader compiler.'
        return
    }

    $script:CompileEmbedDir = $embedDir
    $script:CompileProc = $proc
    $script:CompileQueue = New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
    $script:CompileLogLines = New-Object System.Collections.ArrayList
    $script:CompileRunning = $true
    $script:CompileFinished = $false
    $script:CompileCancelRequested = $false
    $script:CompileCancelRequestedAt = $null
    $script:CompileCancelKilled = $false
    $script:CompileStateSeen = $false
    $script:CompileReaders = @(
        (Start-FayeStreamReader $proc.StandardOutput $script:CompileQueue 4000),
        (Start-FayeStreamReader $proc.StandardError $script:CompileQueue 4000)
    )

    $script:TxtCompileStep.Text = 'Preparing...'
    $script:PbarCompile.IsIndeterminate = $true
    $script:PbarCompile.Value = 0
    $script:TxtCompileCount.Text = 'Preparing...'
    $script:TxtCompileDoing.Text = ''
    $script:TxtCompileLog.Text = ''
    $script:TxtCompileStatus.Text = 'Starting shader compiler...'
    $script:TxtCompileStatus.Foreground = $brushMuted
    $script:BtnCompileCancel.Content = 'Cancel'
    $script:BtnCompileCancel.IsEnabled = $true
    try { $script:BtnCompileCancel.Style = $script:CompileDialog.FindResource('DialogAccentButton') } catch { }

    if ($script:CompileTimer) { try { $script:CompileTimer.Stop() } catch { } }
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(200)
    $timer.Add_Tick({ Update-FayeCompileDialog })
    $script:CompileTimer = $timer
    $timer.Start()

    $script:CompileDialog.Owner = $window
    $script:CompileDialog.ShowDialog() | Out-Null
}

function Start-FayePlay {
    $runtimeBase = Resolve-RuntimeBase
    $tequilaExe = Join-Path $runtimeBase 'tequila.exe'
    if (-not (Test-Path -LiteralPath $tequilaExe -PathType Leaf)) {
        [System.Windows.MessageBox]::Show(
            "tequila.exe was not found in:`n`n$runtimeBase`n`nBuild or stage Faye first.",
            'Faye v0.1.2 — Runtime Missing',
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Warning
        ) | Out-Null
        $TxtStatus.Text = "Launch aborted: tequila.exe not found in $runtimeBase."
        return
    }
    if ($script:PlayProc -and -not $script:PlayProc.HasExited) {
        [System.Windows.MessageBox]::Show(
            "Faye is already running. Close the game before launching again.",
            'Faye v0.1.2 — Already Running',
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Information
        ) | Out-Null
        return
    }
    $vals = Get-CurrentValues
    if (-not $vals.GameDir -or -not (Test-Path -LiteralPath (Join-Path $vals.GameDir 'game_scarlett_master.exe') -PathType Leaf)) {
        [System.Windows.MessageBox]::Show(
            "game_scarlett_master.exe was not found in:`n`n$($vals.GameDir)`n`nPlease select your Xbox v1.0.2.1 game folder first.",
            'Faye v0.1.2 — Game Folder Required',
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Warning
        ) | Out-Null
        return
    }
    Write-FayeIni $IniPath $vals
    $psExe = (Get-Process -Id $PID).Path
    $cliArgs = @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass',
        '-File', $FayeCli,
        'play',
        '-GameDir', $vals.GameDir,
        '-Fps', $vals.Fps,
        '-Denoiser', $vals.Denoiser,
        '-TextureHeapMb', $vals.TextureHeapMb,
        '-VSync', $(if ($vals.VSync -eq '1') { 'on' } else { 'off' })
    )
    if ($vals.SteadyGI -eq '1') { $cliArgs += '-SteadyGI' }
    $envMap = Get-ExtraEnvMap $vals.ExtraEnv
    $psi = New-FayeProcessStartInfo $psExe $cliArgs $envMap -NoRedirect
    try {
        $proc = [System.Diagnostics.Process]::Start($psi)
    } catch {
        [System.Windows.MessageBox]::Show(
            "Could not start Faye:`n`n$($_.Exception.Message)",
            'Faye v0.1.2 — Launch Failed',
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Error
        ) | Out-Null
        $TxtStatus.Text = "Launch failed: $($_.Exception.Message)"
        return
    }

    if ($script:PlayTimer) { try { $script:PlayTimer.Stop() } catch { } }
    if ($script:PlayProc) {
        try { $script:PlayProc.Dispose() } catch { }
    }
    $script:PlayProc = $proc

    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(250)
    $timer.Add_Tick({
        if ($script:PlayProc -and $script:PlayProc.HasExited) {
            if ($script:PlayTimer) {
                try { $script:PlayTimer.Stop() } catch { }
                $script:PlayTimer = $null
            }
            $code = 0
            try { $code = $script:PlayProc.ExitCode } catch { $code = 1 }
            try { $script:PlayProc.Dispose() } catch { }
            $script:PlayProc = $null
            if ($code -ne 0) {
                [System.Windows.MessageBox]::Show(
                    "Faye exited with code $code.`n`nClick Open Logs in the launcher to inspect the latest session log.",
                    'Faye v0.1.2 — Launch Error',
                    [System.Windows.MessageBoxButton]::OK,
                    [System.Windows.MessageBoxImage]::Error
                ) | Out-Null
                $TxtStatus.Text = "Faye exited with code $code — click Open Logs for details."
            } else {
                $TxtStatus.Text = 'Faye session ended (exit code 0).'
            }
        }
    })
    $script:PlayTimer = $timer
    $timer.Start()
    $TxtStatus.Text = "Launched Faye (play, FPS=$($vals.Fps), denoiser=$($vals.Denoiser), vsync=$(if ($vals.VSync -eq '1') { 'on' } else { 'off' })) — no console window."
}

function Import-FayeSaves {
    $dest = $FayeSavesDir
    $legacy = Join-Path $env:LOCALAPPDATA 'larp\data\7952987A\saves'
    $source = $null
    $legacyCount = 0
    if (Test-Path -LiteralPath $legacy -PathType Container) {
        $legacyCount = @(Get-ChildItem -LiteralPath $legacy -File -Recurse -Force -ErrorAction SilentlyContinue).Count
    }
    if ($legacyCount -gt 0) {
        $ans = [System.Windows.MessageBox]::Show(
            "Legacy saves were found at:`n$legacy`n`nYes = Import these legacy saves`nNo = Choose another folder`nCancel = Abort",
            'Faye v0.1.2 — Import Saves',
            [System.Windows.MessageBoxButton]::YesNoCancel,
            [System.Windows.MessageBoxImage]::Question
        )
        if ($ans -eq [System.Windows.MessageBoxResult]::Cancel) {
            $TxtStatus.Text = 'Import Saves cancelled.'
            return
        }
        if ($ans -eq [System.Windows.MessageBoxResult]::Yes) {
            $source = $legacy
        }
    }
    if (-not $source) {
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = 'Select a save folder (or a folder containing 7952987A\saves or saves)'
        if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
            $TxtStatus.Text = 'Import Saves cancelled.'
            return
        }
        $source = $dlg.SelectedPath
    }

    # Auto-un-nest selected folders that contain 7952987A\saves or saves with no loose root files.
    if ($source -and (Test-Path -LiteralPath $source -PathType Container)) {
        $rootFiles = @(Get-ChildItem -LiteralPath $source -File -Force -ErrorAction SilentlyContinue)
        if ($rootFiles.Count -eq 0) {
            $nestedTitle = Join-Path $source '7952987A\saves'
            $nestedSaves = Join-Path $source 'saves'
            if (Test-Path -LiteralPath $nestedTitle -PathType Container) {
                $source = $nestedTitle
            } elseif (Test-Path -LiteralPath $nestedSaves -PathType Container) {
                $source = $nestedSaves
            }
        }
    }

    if (-not $source -or -not (Test-Path -LiteralPath $source -PathType Container)) {
        [System.Windows.MessageBox]::Show("The selected save folder does not exist:`n`n$source", 'Faye v0.1.2 — Import Saves', [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Warning) | Out-Null
        $TxtStatus.Text = 'Import Saves skipped: folder not found.'
        return
    }
    $sourceFull = [System.IO.Path]::GetFullPath($source).TrimEnd('\', '/')
    $destFull = [System.IO.Path]::GetFullPath($dest).TrimEnd('\', '/')
    if ($sourceFull.Equals($destFull, [System.StringComparison]::OrdinalIgnoreCase)) {
        [System.Windows.MessageBox]::Show(
            "The selected folder is already the Faye saves folder:`n`n$dest",
            'Faye v0.1.2 — Import Saves',
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Warning
        ) | Out-Null
        $TxtStatus.Text = 'Import Saves skipped: source equals destination.'
        return
    }
    $srcFiles = @(Get-ChildItem -LiteralPath $source -File -Recurse -Force -ErrorAction SilentlyContinue)
    if ($srcFiles.Count -eq 0) {
        [System.Windows.MessageBox]::Show(
            "No save files were found in:`n`n$source",
            'Faye v0.1.2 — Import Saves',
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Warning
        ) | Out-Null
        $TxtStatus.Text = 'Import Saves skipped: no files found.'
        return
    }

    try {
        New-Item -ItemType Directory -Force -Path $dest | Out-Null
        $backupPath = ''
        $existing = @(Get-ChildItem -LiteralPath $dest -File -Recurse -Force -ErrorAction SilentlyContinue)
        if ($existing.Count -gt 0) {
            $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
            $destParent = Split-Path -Parent $dest
            $backupDir = Join-Path $destParent ("saves.bak-$stamp")
            $suffix = 1
            while (Test-Path -LiteralPath $backupDir) {
                $backupDir = Join-Path $destParent ("saves.bak-$stamp-$suffix")
                $suffix++
            }
            [System.IO.Directory]::Move($dest, $backupDir)
            $backupPath = $backupDir
            New-Item -ItemType Directory -Force -Path $dest | Out-Null
        }
        foreach ($item in @(Get-ChildItem -LiteralPath $source -Force -ErrorAction Stop)) {
            Copy-Item -LiteralPath $item.FullName -Destination $dest -Recurse -Force -ErrorAction Stop
        }
        $copied = @(Get-ChildItem -LiteralPath $dest -File -Recurse -Force -ErrorAction SilentlyContinue).Count
        $msg = "Imported $copied save file(s).`n`nFrom: $source`nTo:   $dest"
        if ($backupPath) {
            $msg += "`n`nExisting saves were backed up to:`n$backupPath"
        }
        [System.Windows.MessageBox]::Show($msg, 'Faye v0.1.2 — Saves Imported', [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Information) | Out-Null
        $TxtStatus.Text = "Imported $copied save file(s) to $dest"
    } catch {
        [System.Windows.MessageBox]::Show(
            "Import Saves failed:`n`n$($_.Exception.Message)",
            'Faye v0.1.2 — Import Saves',
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Error
        ) | Out-Null
        $TxtStatus.Text = "Import Saves failed: $($_.Exception.Message)"
    }
}

function Clear-FayeShaderCache {
    $running = @(Get-Process -Name 'tequila', 'tequila-native' -ErrorAction SilentlyContinue)
    if ($running.Count -gt 0) {
        [System.Windows.MessageBox]::Show(
            "Faye is currently running. Please close the game before clearing the shader cache.",
            'Faye v0.1.2 — Clear Shader Cache',
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Warning
        ) | Out-Null
        $TxtStatus.Text = 'Clear Shader Cache aborted: Faye is running.'
        return
    }
    $baseDir = Resolve-RuntimeBase
    $nativeDir = Join-Path $baseDir 'native'
    $packNames = @('render.pack', 'render.pack.from', 'render.pipelines', 'render.pipelines.from', 'prepared.txt')
    $deleteTargets = New-Object System.Collections.ArrayList
    [void]$deleteTargets.Add($FayeCacheDir)
    if (Test-Path -LiteralPath $FayeDxCacheDir) { [void]$deleteTargets.Add($FayeDxCacheDir) }
    foreach ($n in $packNames) {
        $p = Join-Path $nativeDir $n
        if (Test-Path -LiteralPath $p) { [void]$deleteTargets.Add($p) }
    }
    $lines = @(
        'Clear Faye shader and pipeline caches?',
        '',
        'This permanently deletes:',
        '  - %LOCALAPPDATA%\faye\cache',
        '  - %LOCALAPPDATA%\faye\dxcache (if present)',
        "  - $nativeDir\render.pack, render.pack.from, render.pipelines, render.pipelines.from, prepared.txt",
        '',
        'Your saves and settings in %LOCALAPPDATA%\faye\data will NOT be touched.',
        '',
        'You will need to run Precompile Shaders again before playing.'
    )
    $ans = [System.Windows.MessageBox]::Show(
        ($lines -join "`n"),
        'Faye v0.1.2 — Clear Shader Cache',
        [System.Windows.MessageBoxButton]::YesNo,
        [System.Windows.MessageBoxImage]::Warning
    )
    if ($ans -ne [System.Windows.MessageBoxResult]::Yes) {
        $TxtStatus.Text = 'Clear Shader Cache cancelled.'
        return
    }
    $freed = [long]0
    foreach ($t in $deleteTargets) {
        if (-not (Test-Path -LiteralPath $t)) { continue }
        try {
            if (Test-Path -LiteralPath $t -PathType Container) {
                $sum = (@(Get-ChildItem -LiteralPath $t -File -Recurse -Force -ErrorAction SilentlyContinue) | Measure-Object -Property Length -Sum).Sum
                if ($sum) { $freed += [long]$sum }
            } else {
                $item = Get-Item -LiteralPath $t -ErrorAction SilentlyContinue
                if ($item) { $freed += [long]$item.Length }
            }
        } catch { }
        Remove-Item -LiteralPath $t -Recurse -Force -ErrorAction SilentlyContinue
    }
    $freedMb = [math]::Round($freed / 1MB, 2)
    Refresh-HealthTab
    $TxtStatus.Text = "Cleared shader cache — freed $freedMb MiB."
    [System.Windows.MessageBox]::Show(
        "Shader cache cleared.`n`nFreed: $freedMb MiB`n`nYour saves and settings were not touched.",
        'Faye v0.1.2 — Clear Shader Cache',
        [System.Windows.MessageBoxButton]::OK,
        [System.Windows.MessageBoxImage]::Information
    ) | Out-Null
}

# Load persisted settings (if present).
$ini = Read-FayeIni $IniPath
$TxtGameDir.Text = if ($ini['GameDir']) { $ini['GameDir'] } elseif ($env:LARP_GAME_DIR) { $env:LARP_GAME_DIR } else { '' }
Select-ComboByTag $CmbFps      $(if ($ini['Fps']) { $ini['Fps'] } else { '30' })
Select-ComboByTag $CmbDenoiser $(if ($ini['Denoiser']) { $ini['Denoiser'] } else { 'vanilla' })
Select-ComboByTag $CmbTexHeap  $(if ($ini['TextureHeapMb']) { $ini['TextureHeapMb'] } else { 'auto' })
$ChkVSync.IsChecked = ($ini['VSync'] -ne '0')
$ChkSteadyGI.IsChecked = ($ini['SteadyGI'] -eq '1')
$TxtExtraEnv.Text = if ($ini['ExtraEnv']) { $ini['ExtraEnv'] } else { '' }

Refresh-AllViews

if ($ValidateOnly) {
    foreach ($ctrl in @(
        $MainTabs, $TabLaunch, $TabRuntimes, $TabHealth,
        $TxtHardware, $TxtReadinessSummary, $BtnQuickRuntimes,
        $TxtGameDir, $BtnBrowse, $CmbFps, $CmbDenoiser, $CmbTexHeap, $ChkVSync, $LblVSync, $ChkSteadyGI, $TxtExtraEnv,
        $BtnPrecompile, $BtnImportSaves, $BtnClearShaderCache, $BtnOpenData, $BtnLogs, $BtnSave, $BtnResetDefaults, $BtnPlay,
        $BtnRefreshRuntimes, $BtnDownloadRequired, $PnlRuntimes, $TxtRuntimeProgress,
        $TxtHealthSummary, $BtnRunHealth, $BtnCopyHealth, $PnlHealth, $TxtStatus
    )) {
        if ($null -eq $ctrl) { throw 'Missing expected WPF control in main launcher XAML.' }
    }
    $dlgCompile = New-FayeCompileDialog
    foreach ($ctrl in @(
        $script:DlgCompileRoot,
        $script:TxtCompileStep, $script:PbarCompile, $script:TxtCompileCount, $script:TxtCompileDoing,
        $script:TxtCompileLog, $script:TxtCompileStatus, $script:BtnCompileCancel
    )) {
        if ($null -eq $ctrl) { throw 'Missing expected WPF control in Shader Compilation Dialog XAML.' }
    }
    try { $dlgCompile.Close() } catch { }
    $window.Close()
    Write-Host "Faye WPF Launcher ValidateOnly: OK (3 tabs, $($PnlRuntimes.Children.Count) runtimes, $($PnlHealth.Children.Count) health checks, shader dialog controls verified | $($TxtHardware.Text))" -ForegroundColor Green
    exit 0
}

# Wire change handlers to update modified indicators live.
$CmbFps.Add_SelectionChanged({ Update-ModifiedIndicators })
$CmbDenoiser.Add_SelectionChanged({ Update-ModifiedIndicators })
$CmbTexHeap.Add_SelectionChanged({ Update-ModifiedIndicators })
$ChkVSync.Add_Checked({ Update-ModifiedIndicators })
$ChkVSync.Add_Unchecked({ Update-ModifiedIndicators })
$ChkSteadyGI.Add_Checked({ Update-ModifiedIndicators })
$ChkSteadyGI.Add_Unchecked({ Update-ModifiedIndicators })
$TxtExtraEnv.Add_TextChanged({ Update-ModifiedIndicators })

$BtnQuickRuntimes.Add_Click({ $MainTabs.SelectedItem = $TabRuntimes })

$BtnBrowse.Add_Click({
    $dlg = [System.Windows.Forms.FolderBrowserDialog]::new()
    $dlg.Description = 'Select the Xbox v1.0.2.1 game folder (containing game_scarlett_master.exe)'
    if ($TxtGameDir.Text -and (Test-Path -LiteralPath $TxtGameDir.Text -PathType Container)) {
        $dlg.SelectedPath = $TxtGameDir.Text
    }
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $TxtGameDir.Text = $dlg.SelectedPath
        $TxtStatus.Text = "Selected game folder: $($dlg.SelectedPath)"
        Refresh-HealthTab
    }
})

$BtnSave.Add_Click({
    Write-FayeIni $IniPath (Get-CurrentValues)
    $TxtStatus.Text = "Saved settings to $IniPath"
    Refresh-HealthTab
})

$BtnResetDefaults.Add_Click({
    $ans = [System.Windows.MessageBox]::Show(
        "Reset launcher settings back to Faye 1:1 Series S defaults (30 FPS, Vanilla denoiser, Auto texture heaps, VSync on, Steady GI off, empty extra env)?`n`nYour Game Folder path will be preserved.",
        'Faye v0.1.2 — Reset Defaults',
        [System.Windows.MessageBoxButton]::YesNo,
        [System.Windows.MessageBoxImage]::Question
    )
    if ($ans -ne [System.Windows.MessageBoxResult]::Yes) { return }

    Select-ComboByTag $CmbFps '30'
    Select-ComboByTag $CmbDenoiser 'vanilla'
    Select-ComboByTag $CmbTexHeap 'auto'
    $ChkVSync.IsChecked = $true
    $ChkSteadyGI.IsChecked = $false
    $TxtExtraEnv.Text = ''
    Write-FayeIni $IniPath (Get-CurrentValues)
    Update-ModifiedIndicators

    # Check if in-game F10 settings.ini exists (including title-ID subfolders such as 7952987A\) and offer to reset it too.
    $baseDir = Resolve-RuntimeBase
    $searchRoots = @(
        $FayeDataDir,
        (Join-Path $baseDir 'data')
    ) | Where-Object { Test-Path -LiteralPath $_ -PathType Container } | Select-Object -Unique
    $candidates = @(
        foreach ($r in $searchRoots) {
            Get-ChildItem -LiteralPath $r -Filter 'settings.ini' -File -Recurse -Depth 2 -ErrorAction SilentlyContinue |
                Select-Object -ExpandProperty FullName
        }
    ) | Select-Object -Unique
    $resetIniNote = ''
    if ($candidates.Count -gt 0) {
        $iniAns = [System.Windows.MessageBox]::Show(
            "Also reset in-game F10 settings.ini back to Faye defaults?`n`nFound:`n$($candidates -join "`n")",
            'Faye v0.1.2 — Reset In-Game F10 Settings?',
            [System.Windows.MessageBoxButton]::YesNo,
            [System.Windows.MessageBoxImage]::Question
        )
        if ($iniAns -eq [System.Windows.MessageBoxResult]::Yes) {
            foreach ($sp in $candidates) {
                $backup = "$sp.bak"
                Copy-Item -LiteralPath $sp -Destination $backup -Force -ErrorAction SilentlyContinue
                Remove-Item -LiteralPath $sp -Force -ErrorAction SilentlyContinue
            }
            $resetIniNote = ' (+ in-game settings.ini reset)'
        }
    }
    $TxtStatus.Text = "Reset to Faye 1:1 Series S defaults$resetIniNote."
})

$BtnLogs.Add_Click({
    New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
    Start-Process explorer.exe -ArgumentList (Quote-Arg $LogDir)
    $TxtStatus.Text = "Opened $LogDir"
})

$BtnOpenData.Add_Click({
    New-Item -ItemType Directory -Force -Path $FayeDataDir | Out-Null
    Start-Process explorer.exe -ArgumentList (Quote-Arg $FayeDataDir)
    $TxtStatus.Text = "Opened $FayeDataDir"
})

$BtnImportSaves.Add_Click({ Import-FayeSaves })
$BtnClearShaderCache.Add_Click({ Clear-FayeShaderCache })

$BtnRefreshRuntimes.Add_Click({
    Refresh-AllViews
    $TxtStatus.Text = 'Refreshed runtime verification status.'
})

$BtnDownloadRequired.Add_Click({
    $baseDir = Resolve-RuntimeBase
    $targets = @($RuntimeCatalog | Where-Object { $_.Required -and (-not (Get-RuntimeEntryStatus $_ $baseDir).Ok) })
    if ($targets.Count -eq 0) {
        $TxtRuntimeProgress.Text = 'All required runtimes are already verified.'
        $TxtRuntimeProgress.Foreground = $brushOk
        return
    }
    Start-RuntimeDownload $targets
})

$BtnRunHealth.Add_Click({
    Refresh-AllViews
    $TxtStatus.Text = "Health Check complete: $($script:LastHealthReport.Summary)"
})

$BtnCopyHealth.Add_Click({
    if (-not $script:LastHealthReport) { Refresh-HealthTab }
    $reportText = Format-SanitizedHealthReport $script:LastHealthReport (Resolve-RuntimeBase)
    [System.Windows.Clipboard]::SetText($reportText)
    $TxtStatus.Text = 'Copied sanitized Health Check report to clipboard.'
})

$window.Add_Closed({
    if ($script:PlayTimer) {
        $script:PlayTimer.Stop()
    }
})

$BtnPrecompile.Add_Click({ Start-FayePrecompile })
$BtnPlay.Add_Click({ Start-FayePlay })

$window.ShowDialog() | Out-Null
