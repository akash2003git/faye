<#
.SYNOPSIS
Builds Faye v0.1.2 (Windows D3D12 Native — 6 GB VRAM ReBAR Edition) without Tauri, Node, pnpm, or NSIS.
.DESCRIPTION
Builds the native workspace (`native/`: `tequila_native.dll` and `tequila-native.exe`) and the root CLI
(`apps/larp`: `tequila.exe` with `--features native-pack`), targeting portable `x86-64-v3` (AVX2 + FMA)
by default (pass `-Cpu tigerlake` or `-Cpu native` for machine-specific tuning).
.PARAMETER Lto
Link-time optimization mode: `thin` (default, fast iteration) or `fat` (release).
.PARAMETER TargetDir
Cargo output directory. Defaults to `CARGO_TARGET_DIR`, else `<repo>\target`.
Native artifacts are built into `<TargetDir>\native`.
.PARAMETER Cpu
Target CPU passed to `-C target-cpu=...`. Defaults to `x86-64-v3` (portable AVX2 + FMA).
.PARAMETER D3D12Core
Path to Agility SDK `1.620.2` `D3D12Core.dll`. Defaults to `TEQUILA_D3D12CORE`, then auto-discovers
`<repo>\D3D12\D3D12Core.dll` and local sibling ports.
.PARAMETER PipelineList
Optional pre-collected `render.pipelines` list to bundle into `tequila.exe` (`TEQUILA_NATIVE_LIST`).
.PARAMETER SkipCli
Skip building the root CLI (`tequila.exe`). Useful for fast native-only iteration.
.PARAMETER SkipNative
Skip building `native/` (`tequila_native.dll` and `tequila-native.exe`).
.PARAMETER Stage
Copy built binaries, launcher (`Faye.cmd`, `scripts\faye*.ps1`, `scripts\faye-hidden.vbs`), docs (`README.md`, `LICENSE`, `ATTRIBUTION.md`),
`D3D12Core.dll`, and any available DLSS/REBLUR DLLs into `<repo>\dist\faye` (preserving existing `render.pack`).
.PARAMETER Package
Create a clean, redistributable `dist\faye-v<Version>-win64.zip` and `dist\SHA256SUMS.txt` containing ONLY
the 11 redistributable Faye files (excluding proprietary DLLs, shader packs, and local user configs).
.PARAMETER Version
Release version tag used for `-Package` archive naming (defaults to `0.1.2`).
.EXAMPLE
.\scripts\build-faye.ps1 -Lto thin -Stage
.EXAMPLE
.\scripts\build-faye.ps1 -Lto thin -SkipCli -Stage
.EXAMPLE
.\scripts\build-faye.ps1 -SkipNative -SkipCli -Stage -Package
#>
[CmdletBinding()]
param(
    [ValidateSet('thin', 'fat')]
    [string]$Lto = 'thin',
    [string]$TargetDir = $env:CARGO_TARGET_DIR,
    [string]$Cpu = 'x86-64-v3',
    [string]$D3D12Core = $env:TEQUILA_D3D12CORE,
    [string]$PipelineList = $env:TEQUILA_NATIVE_LIST,
    [string]$Version = '0.1.2',
    [switch]$SkipCli,
    [switch]$SkipNative,
    [switch]$BundleNative,
    [switch]$Stage,
    [switch]$Package,
    [switch]$Help
)

$ErrorActionPreference = 'Stop'
if ($Help) {
    Get-Help $PSCommandPath -Detailed
    return
}

$AgilitySha256 = '70A6D47D335B4A15180544C01A35B84474522A369DC582D85FE057313A3AEAA0'
$TargetTriple = 'x86_64-pc-windows-msvc'
$RepoRoot = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '..')).FullName

if (-not $TargetDir) {
    $TargetDir = Join-Path $RepoRoot 'target'
}
$TargetDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($TargetDir)
$NativeTargetDir = Join-Path $TargetDir 'native'
$NativeOutput = Join-Path $NativeTargetDir "$TargetTriple\release"
$CliOutput = Join-Path $TargetDir "$TargetTriple\release"

function Find-Dxc {
    if ($env:DXC) {
        $cmd = Get-Command -Name $env:DXC -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $cmd) { throw "DXC points to '$env:DXC', which could not be found." }
        return $cmd.Source
    }
    $kits = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'
    foreach ($root in @($kits, 'C:\VulkanSDK')) {
        $rel = if ($root -eq $kits) { 'x64\dxc.exe' } else { 'Bin\dxc.exe' }
        $versions = Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue |
            Where-Object Name -Match '^\d+\.\d+(\.\d+){0,2}$' |
            Sort-Object { [version]$_.Name } -Descending
        foreach ($v in $versions) {
            $candidate = Join-Path $v.FullName $rel
            if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
        }
    }
    $cmd = Get-Command -Name dxc.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    throw 'DXC (dxc.exe) could not be found. Install Windows SDK 10.0.26100.0+ or set DXC.'
}

function Find-D3D12Core([string]$Explicit) {
    if ($Explicit) {
        $resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Explicit)
        if (-not (Test-Path -LiteralPath $resolved -PathType Leaf)) {
            throw "D3D12Core.dll not found at '$resolved'."
        }
        return $resolved
    }
    $parent = Split-Path -Parent $RepoRoot
    $candidates = @(
        (Join-Path $RepoRoot 'D3D12\D3D12Core.dll'),
        (Join-Path $parent 'tequila-win64\native\D3D12\D3D12Core.dll'),
        (Join-Path $parent 'tequila-win64\D3D12\D3D12Core.dll'),
        (Join-Path $parent 'Prosecco-Gated-V7-Windows-x64\native\D3D12\D3D12Core.dll')
    )
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c -PathType Leaf) { return $c }
    }
    return $null
}

function Find-DlssDir {
    $parent = Split-Path -Parent $RepoRoot
    $candidates = @(
        (Join-Path $RepoRoot 'dlss'),
        (Join-Path $parent 'tequila-win64\dlss'),
        (Join-Path $parent 'Prosecco-v7.2.2-Windows-x64-r2\dlss'),
        (Join-Path $parent 'Prosecco-Gated-V7-Windows-x64\dlss')
    )
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath (Join-Path $c 'nvngx_dlss.dll') -PathType Leaf) { return $c }
    }
    return $null
}

$ReblurSha256 = '8A9FE4EAE4CEC062C4C78E6753F6F9977C1C039C3268B0CB2F380BCEAFB3BB49'

function Find-ReblurDll {
    $parent = Split-Path -Parent $RepoRoot
    $candidates = @(
        (Join-Path $RepoRoot 'native\Prosecco-Reblur.dll'),
        (Join-Path $parent 'Prosecco-Gated-V7-Windows-x64\native\Prosecco-Reblur.dll'),
        (Join-Path $RepoRoot 'dist\faye\native\Prosecco-Reblur.dll')
    )
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c -PathType Leaf) { return $c }
    }
    return $null
}

function Resolve-TargetCpu([string]$Requested) {
    $cpus = & rustc --print target-cpus --target $TargetTriple 2>$null
    if ($LASTEXITCODE -eq 0 -and ($cpus -match "^\s*$([regex]::Escape($Requested))\b")) {
        return $Requested
    }
    Write-Warning "rustc does not advertise target-cpu '$Requested'; falling back to 'x86-64-v3'."
    return 'x86-64-v3'
}

function Join-RustFlags([string]$Repo, [string[]]$Flags) {
    $user = [Environment]::GetFolderPath('UserProfile')
    $cargo = if ($env:CARGO_HOME) { $env:CARGO_HOME } else { Join-Path $user '.cargo' }
    $rustup = if ($env:RUSTUP_HOME) { $env:RUSTUP_HOME } else { Join-Path $user '.rustup' }
    $remap = @(
        "--remap-path-prefix=$user=~",
        "--remap-path-prefix=$Repo=faye",
        "--remap-path-prefix=$rustup=rustup",
        "--remap-path-prefix=$cargo=cargo"
    )
    (@($Flags) + $remap | Where-Object { $_ }) -join [string][char]0x1F
}

function Invoke-BuildStep([string]$Dir, [hashtable]$EnvVars, [scriptblock]$Command) {
    $saved = @{}
    foreach ($k in $EnvVars.Keys) {
        $saved[$k] = [Environment]::GetEnvironmentVariable($k, 'Process')
        if ($null -eq $EnvVars[$k]) {
            Remove-Item -LiteralPath "Env:$k" -ErrorAction SilentlyContinue
        } else {
            [Environment]::SetEnvironmentVariable($k, $EnvVars[$k], 'Process')
        }
    }
    Push-Location -LiteralPath $Dir
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $Command
        if ($LASTEXITCODE -ne 0) {
            throw "Command in '$Dir' failed with exit code $LASTEXITCODE."
        }
    } finally {
        $ErrorActionPreference = $prevPref
        Pop-Location
        foreach ($k in $saved.Keys) {
            if ($null -eq $saved[$k]) {
                Remove-Item -LiteralPath "Env:$k" -ErrorAction SilentlyContinue
            } else {
                [Environment]::SetEnvironmentVariable($k, $saved[$k], 'Process')
            }
        }
    }
}

$totalSw = [Diagnostics.Stopwatch]::StartNew()
$commit = (& git -C $RepoRoot rev-parse --short=12 HEAD 2>$null)
if ($LASTEXITCODE -ne 0 -or -not $commit) { $commit = '000000000000' } else { $commit = $commit.Trim() }
$buildId = "$commit-" + (Get-Date).ToUniversalTime().ToString('yyyyMMddHHmmss')

$dxc = if (-not ($SkipNative -and $SkipCli)) { Find-Dxc } else { '<skipped>' }
$resolvedCpu = if (-not ($SkipNative -and $SkipCli)) { Resolve-TargetCpu $Cpu } else { $Cpu }
$resolvedD3D12 = Find-D3D12Core $D3D12Core
if ($resolvedD3D12) {
    $hash = (Get-FileHash -LiteralPath $resolvedD3D12 -Algorithm SHA256).Hash
    if ($hash -ne $AgilitySha256) {
        Write-Warning "D3D12Core.dll at '$resolvedD3D12' has SHA-256 $hash (expected Agility SDK 1.620.2: $AgilitySha256)."
    }
} else {
    Write-Warning 'Agility SDK 1.620.2 D3D12Core.dll not found; CLI will build without embedded D3D12Core.dll.'
}

if ($PipelineList) {
    $PipelineList = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($PipelineList)
    if (-not (Test-Path -LiteralPath $PipelineList -PathType Leaf)) {
        throw "PipelineList not found at '$PipelineList'."
    }
} elseif (-not $SkipCli) {
    $vendoredGz = Join-Path $RepoRoot '.github\native-pipelines.gz'
    if (Test-Path -LiteralPath $vendoredGz -PathType Leaf) {
        New-Item -ItemType Directory -Force -Path $TargetDir | Out-Null
        $carried = Join-Path $TargetDir 'native-pipelines.carried'
        $needsExtract = (-not (Test-Path -LiteralPath $carried -PathType Leaf)) -or
            ((Get-Item -LiteralPath $carried).LastWriteTimeUtc -lt (Get-Item -LiteralPath $vendoredGz).LastWriteTimeUtc) -or
            ((Get-Item -LiteralPath $carried).Length -eq 0)
        if ($needsExtract) {
            $tmp = "$carried.$([guid]::NewGuid().ToString('N')).part"
            try {
                $inFs = [System.IO.File]::OpenRead($vendoredGz)
                try {
                    $gz = [System.IO.Compression.GZipStream]::new($inFs, [System.IO.Compression.CompressionMode]::Decompress)
                    try {
                        $outFs = [System.IO.File]::Create($tmp)
                        try {
                            $gz.CopyTo($outFs)
                        } finally {
                            $outFs.Dispose()
                        }
                    } finally {
                        $gz.Dispose()
                    }
                } finally {
                    $inFs.Dispose()
                }
                if (Test-Path -LiteralPath $carried -PathType Leaf) {
                    Remove-Item -LiteralPath $carried -Force
                }
                [System.IO.File]::Move($tmp, $carried)
            } finally {
                Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
            }
        }
        $PipelineList = $carried
    }
}

$encodedFlags = Join-RustFlags $RepoRoot @('-C', "target-cpu=$resolvedCpu")
$plainPaths = @{
    CC_SHELL_ESCAPED_FLAGS = '1'
    CFLAGS                 = "'/d1trimfile:$RepoRoot\'"
}
$cgu = if ($Lto -eq 'fat') { '1' } else { '16' }

$shouldBundleNative = if ($PSBoundParameters.ContainsKey('BundleNative')) {
    [bool]$BundleNative
} else {
    $Lto -eq 'fat'
}

Write-Host "=== FAYE BUILD ($buildId) ===" -ForegroundColor Magenta
Write-Host "  CPU:    $resolvedCpu   LTO: $Lto (CGU=$cgu)   BundleNative: $shouldBundleNative" -ForegroundColor Yellow
Write-Host "  DXC:    $dxc" -ForegroundColor DarkGray
Write-Host "  Target: $TargetDir" -ForegroundColor DarkGray
if ($resolvedD3D12) {
    Write-Host "  D3D12:  $resolvedD3D12" -ForegroundColor DarkGray
}
if ($PipelineList) {
    Write-Host "  List:   $PipelineList" -ForegroundColor DarkGray
}

$nativeElapsed = $null
if (-not $SkipNative) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    Write-Host "`n[1/2] Building native/ (tequila_native.dll + tequila-native.exe)..." -ForegroundColor Cyan
    $nativeEnv = @{
        DXC                                 = $dxc
        RUSTFLAGS                           = $null
        CARGO_ENCODED_RUSTFLAGS             = $encodedFlags
        CARGO_TARGET_DIR                    = $NativeTargetDir
        CARGO_PROFILE_RELEASE_LTO           = $Lto
        CARGO_PROFILE_RELEASE_CODEGEN_UNITS = $cgu
        TEQUILA_BUILD_ID                    = $buildId
    } + $plainPaths

    # Build library and binary sequentially (both share the tequila_native stem).
    Invoke-BuildStep (Join-Path $RepoRoot 'native') $nativeEnv {
        cargo build --release --locked -p tequila-game --lib --target $TargetTriple
    }
    Invoke-BuildStep (Join-Path $RepoRoot 'native') $nativeEnv {
        cargo build --release --locked -p tequila-game --bin tequila-native --target $TargetTriple
    }

    foreach ($artifact in @('tequila_native.dll', 'tequila-native.exe')) {
        $p = Join-Path $NativeOutput $artifact
        if (-not (Test-Path -LiteralPath $p -PathType Leaf)) {
            throw "Expected native artifact missing: '$p'"
        }
    }
    $sw.Stop()
    $nativeElapsed = $sw.Elapsed
    Write-Host "  Native build complete in $($nativeElapsed.ToString('mm\:ss\.ff'))" -ForegroundColor Green
}

$cliElapsed = $null
if (-not $SkipCli) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    Write-Host "`n[2/2] Building root CLI (tequila.exe --features native-pack)..." -ForegroundColor Cyan
    $cliEnv = @{
        DXC                                 = $dxc
        RUSTFLAGS                           = $null
        CARGO_ENCODED_RUSTFLAGS             = $encodedFlags
        CARGO_TARGET_DIR                    = $TargetDir
        CARGO_PROFILE_RELEASE_LTO           = $Lto
        CARGO_PROFILE_RELEASE_CODEGEN_UNITS = $cgu
        TEQUILA_BUILD_ID                    = $buildId
    } + $plainPaths

    if ($shouldBundleNative -and
        (Test-Path -LiteralPath (Join-Path $NativeOutput 'tequila_native.dll') -PathType Leaf) -and
        (Test-Path -LiteralPath (Join-Path $NativeOutput 'tequila-native.exe') -PathType Leaf)) {
        $cliEnv['TEQUILA_NATIVE_DIR'] = $NativeOutput
    } else {
        $cliEnv['TEQUILA_NATIVE_DIR'] = $null
    }
    if ($resolvedD3D12) { $cliEnv['TEQUILA_NATIVE_D3D12'] = $resolvedD3D12 }
    if ($PipelineList) { $cliEnv['TEQUILA_NATIVE_LIST'] = $PipelineList }

    Invoke-BuildStep $RepoRoot $cliEnv {
        cargo build --release --locked -p larp --features native-pack --target $TargetTriple
    }
    $cliExe = Join-Path $CliOutput 'tequila.exe'
    if (-not (Test-Path -LiteralPath $cliExe -PathType Leaf)) {
        throw "Expected CLI artifact missing: '$cliExe'"
    }
    if ($PipelineList) {
        $zCandidates = @(Get-ChildItem -Path (Join-Path $CliOutput 'build\larp-*\out\render.pipelines.z') -File -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTimeUtc -Descending)
        if ($zCandidates.Count -eq 0) {
            throw "Embedded pipeline list verification failed: no render.pipelines.z found under '$CliOutput\build\larp-*\out\'."
        }
        $zFile = $zCandidates[0]
        $zBytes = [System.IO.File]::ReadAllBytes($zFile.FullName)
        if ($zBytes.Length -eq 0) {
            throw "Embedded pipeline list verification failed: '$($zFile.FullName)' is empty."
        }
        $msIn = [System.IO.MemoryStream]::new($zBytes)
        $msOut = [System.IO.MemoryStream]::new()
        try {
            $ds = [System.IO.Compression.DeflateStream]::new($msIn, [System.IO.Compression.CompressionMode]::Decompress)
            try {
                $ds.CopyTo($msOut)
            } finally {
                $ds.Dispose()
            }
            $unpackedLen = $msOut.Length
            $header = [System.Text.Encoding]::ASCII.GetString($msOut.ToArray(), 0, [Math]::Min(8, $unpackedLen))
        } finally {
            $msOut.Dispose()
            $msIn.Dispose()
        }
        $inputLen = (Get-Item -LiteralPath $PipelineList).Length
        if ($header -ne 'VICPSOS1' -or $unpackedLen -lt $inputLen) {
            throw "Embedded pipeline list verification failed: header='$header', unpacked=$unpackedLen < input=$inputLen."
        }
        $exeBytes = [System.IO.File]::ReadAllBytes($cliExe)
        $found = $false
        $firstByte = $zBytes[0]
        $maxStart = $exeBytes.Length - $zBytes.Length
        for ($idx = [Array]::IndexOf($exeBytes, $firstByte, 0); $idx -ge 0 -and $idx -le $maxStart; $idx = [Array]::IndexOf($exeBytes, $firstByte, $idx + 1)) {
            $match = $true
            for ($j = 1; $j -lt $zBytes.Length; $j++) {
                if ($exeBytes[$idx + $j] -ne $zBytes[$j]) { $match = $false; break }
            }
            if ($match) { $found = $true; break }
        }
        if (-not $found) {
            throw "Embedded pipeline list verification failed: render.pipelines.z ($($zBytes.Length) bytes) not found inside '$cliExe'."
        }
        Write-Host "  Verified embedded pipeline list in tequila.exe ($($zBytes.Length) B compressed -> $unpackedLen B VICPSOS1)" -ForegroundColor Green
    }
    $sw.Stop()
    $cliElapsed = $sw.Elapsed
    Write-Host "  CLI build complete in $($cliElapsed.ToString('mm\:ss\.ff'))" -ForegroundColor Green
}

if ($Stage) {
    $stageDir = Join-Path $RepoRoot 'dist\faye'
    $stageNative = Join-Path $stageDir 'native'
    $stageD3D12 = Join-Path $stageNative 'D3D12'
    $stageCliD3D12 = Join-Path $stageDir 'D3D12'
    $stageScripts = Join-Path $stageDir 'scripts'
    New-Item -ItemType Directory -Force -Path $stageD3D12, $stageCliD3D12, $stageScripts | Out-Null
    foreach ($pair in @(
        @((Join-Path $CliOutput 'tequila.exe'), (Join-Path $stageDir 'tequila.exe')),
        @((Join-Path $NativeOutput 'tequila_native.dll'), (Join-Path $stageNative 'tequila_native.dll')),
        @((Join-Path $NativeOutput 'tequila-native.exe'), (Join-Path $stageNative 'tequila-native.exe')),
        @((Join-Path $RepoRoot 'Faye.cmd'), (Join-Path $stageDir 'Faye.cmd')),
        @((Join-Path $RepoRoot 'scripts\faye.ps1'), (Join-Path $stageScripts 'faye.ps1')),
        @((Join-Path $RepoRoot 'scripts\faye-launcher.ps1'), (Join-Path $stageScripts 'faye-launcher.ps1')),
        @((Join-Path $RepoRoot 'scripts\faye-hidden.vbs'), (Join-Path $stageScripts 'faye-hidden.vbs')),
        @((Join-Path $RepoRoot 'README.md'), (Join-Path $stageDir 'README.md')),
        @((Join-Path $RepoRoot 'README.txt'), (Join-Path $stageDir 'README.txt')),
        @((Join-Path $RepoRoot 'LICENSE'), (Join-Path $stageDir 'LICENSE')),
        @((Join-Path $RepoRoot 'ATTRIBUTION.md'), (Join-Path $stageDir 'ATTRIBUTION.md'))
    )) {
        if (Test-Path -LiteralPath $pair[0] -PathType Leaf) {
            Copy-Item -LiteralPath $pair[0] -Destination $pair[1] -Force
        }
    }
    if ($resolvedD3D12) {
        Copy-Item -LiteralPath $resolvedD3D12 -Destination (Join-Path $stageD3D12 'D3D12Core.dll') -Force
        Copy-Item -LiteralPath $resolvedD3D12 -Destination (Join-Path $stageCliD3D12 'D3D12Core.dll') -Force
    }
    $dlssSrc = Find-DlssDir
    if ($dlssSrc) {
        $stageDlss = Join-Path $stageDir 'dlss'
        New-Item -ItemType Directory -Force -Path $stageDlss | Out-Null
        foreach ($dll in @('nvngx_dlss.dll', 'nvngx_dlssd.dll')) {
            $srcFile = Join-Path $dlssSrc $dll
            if (Test-Path -LiteralPath $srcFile -PathType Leaf) {
                Copy-Item -LiteralPath $srcFile -Destination (Join-Path $stageDlss $dll) -Force
            }
        }
        Write-Host "  Staged DLSS DLLs from $dlssSrc -> $stageDlss" -ForegroundColor Green
    } else {
        Write-Warning 'nvngx_dlss.dll not found in <repo>\dlss or sibling ports; DLSS will fall back to TAAU!'
    }
    $reblurSrc = Find-ReblurDll
    if ($reblurSrc) {
        $reblurDst = Join-Path $stageNative 'Prosecco-Reblur.dll'
        $reblurHash = (Get-FileHash -LiteralPath $reblurSrc -Algorithm SHA256).Hash
        if ($reblurHash -ne $ReblurSha256) {
            throw "Prosecco-Reblur.dll at '$reblurSrc' has SHA-256 $reblurHash (expected $ReblurSha256)."
        }
        if ($reblurSrc -ne $reblurDst) {
            Copy-Item -LiteralPath $reblurSrc -Destination $reblurDst -Force
        }
        Write-Host "  Staged Prosecco-Reblur.dll (SHA-256 verified) -> $reblurDst" -ForegroundColor Green
    } else {
        Write-Warning 'Prosecco-Reblur.dll not found; -Denoiser reblur will require Prosecco-Reblur.dll in dist\faye\native\.'
    }
    Write-Host "`nStaged Faye binaries to $stageDir" -ForegroundColor Magenta
}

if ($Package) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $distDir = Join-Path $RepoRoot 'dist'
    $stageDir = Join-Path $distDir 'faye'
    $zipName = "faye-v$Version-win64.zip"
    $zipPath = Join-Path $distDir $zipName
    $sumsPath = Join-Path $distDir 'SHA256SUMS.txt'

    $resolveFirst = {
        param([string[]]$Candidates, [string]$Label)
        foreach ($c in $Candidates) {
            if (Test-Path -LiteralPath $c -PathType Leaf) { return $c }
        }
        throw "Required package file '$Label' not found in: $($Candidates -join ', ')"
    }

    $pkgFiles = @(
        @{ Rel = 'Faye.cmd';                  Src = (& $resolveFirst @((Join-Path $RepoRoot 'Faye.cmd'), (Join-Path $stageDir 'Faye.cmd')) 'Faye.cmd') }
        @{ Rel = 'tequila.exe';               Src = (& $resolveFirst @((Join-Path $stageDir 'tequila.exe'), (Join-Path $CliOutput 'tequila.exe')) 'tequila.exe') }
        @{ Rel = 'native\tequila_native.dll'; Src = (& $resolveFirst @((Join-Path $stageDir 'native\tequila_native.dll'), (Join-Path $NativeOutput 'tequila_native.dll')) 'native\tequila_native.dll') }
        @{ Rel = 'native\tequila-native.exe'; Src = (& $resolveFirst @((Join-Path $stageDir 'native\tequila-native.exe'), (Join-Path $NativeOutput 'tequila-native.exe')) 'native\tequila-native.exe') }
        @{ Rel = 'scripts\faye.ps1';          Src = (& $resolveFirst @((Join-Path $RepoRoot 'scripts\faye.ps1'), (Join-Path $stageDir 'scripts\faye.ps1')) 'scripts\faye.ps1') }
        @{ Rel = 'scripts\faye-launcher.ps1'; Src = (& $resolveFirst @((Join-Path $RepoRoot 'scripts\faye-launcher.ps1'), (Join-Path $stageDir 'scripts\faye-launcher.ps1')) 'scripts\faye-launcher.ps1') }
        @{ Rel = 'scripts\faye-hidden.vbs';   Src = (& $resolveFirst @((Join-Path $RepoRoot 'scripts\faye-hidden.vbs'), (Join-Path $stageDir 'scripts\faye-hidden.vbs')) 'scripts\faye-hidden.vbs') }
        @{ Rel = 'README.md';                 Src = (& $resolveFirst @((Join-Path $RepoRoot 'README.md'), (Join-Path $stageDir 'README.md')) 'README.md') }
        @{ Rel = 'README.txt';                Src = (& $resolveFirst @((Join-Path $RepoRoot 'README.txt'), (Join-Path $stageDir 'README.txt')) 'README.txt') }
        @{ Rel = 'LICENSE';                   Src = (& $resolveFirst @((Join-Path $RepoRoot 'LICENSE'), (Join-Path $stageDir 'LICENSE')) 'LICENSE') }
        @{ Rel = 'ATTRIBUTION.md';            Src = (& $resolveFirst @((Join-Path $RepoRoot 'ATTRIBUTION.md'), (Join-Path $stageDir 'ATTRIBUTION.md')) 'ATTRIBUTION.md') }
    )

    $pkgRoot = Join-Path ([IO.Path]::GetTempPath()) ('faye-pkg-' + [guid]::NewGuid().ToString('N'))
    try {
        New-Item -ItemType Directory -Force -Path $pkgRoot, $distDir | Out-Null
        foreach ($f in $pkgFiles) {
            $dst = Join-Path $pkgRoot $f.Rel
            [IO.Directory]::CreateDirectory((Split-Path -Parent $dst)) | Out-Null
            Copy-Item -LiteralPath $f.Src -Destination $dst -Force
        }
        if (Test-Path -LiteralPath $zipPath -PathType Leaf) {
            Remove-Item -LiteralPath $zipPath -Force
        }
        [System.IO.Compression.ZipFile]::CreateFromDirectory($pkgRoot, $zipPath, [System.IO.Compression.CompressionLevel]::Optimal, $false)

        $zipHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
        $sumLines = @("$zipHash  $zipName")
        foreach ($f in $pkgFiles) {
            $h = (Get-FileHash -LiteralPath $f.Src -Algorithm SHA256).Hash.ToLowerInvariant()
            $sumLines += "$h  $($f.Rel -replace '\\', '/')"
        }
        Set-Content -LiteralPath $sumsPath -Value $sumLines -Encoding Ascii
        $zipMb = [math]::Round((Get-Item -LiteralPath $zipPath).Length / 1MB, 2)
        Write-Host "`nPackaged clean release archive: $zipPath ($zipMb MiB)" -ForegroundColor Green
        Write-Host "  SHA256SUMS: $sumsPath" -ForegroundColor DarkGray
    } finally {
        Remove-Item -LiteralPath $pkgRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

$totalSw.Stop()
Write-Host "`n=== FAYE BUILD COMPLETE ($($totalSw.Elapsed.ToString('mm\:ss\.ff'))) ===" -ForegroundColor Magenta
foreach ($p in @(
    (Join-Path $NativeOutput 'tequila_native.dll'),
    (Join-Path $NativeOutput 'tequila-native.exe'),
    (Join-Path $CliOutput 'tequila.exe')
)) {
    if (Test-Path -LiteralPath $p -PathType Leaf) {
        $item = Get-Item -LiteralPath $p
        $mb = [math]::Round($item.Length / 1MB, 2)
        Write-Host ("  {0,-22} {1,7} MiB  {2}" -f $item.Name, $mb, $item.FullName)
    }
}
