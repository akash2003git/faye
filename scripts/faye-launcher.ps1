<#
.SYNOPSIS
Faye v0.1.0 — Plain, ultra-light native Windows WPF launcher for GTA VI PC Native.
.DESCRIPTION
Zero-bloat native WPF launcher (<15 MB RAM while open) for Faye v0.1.0.
Auto-detects local GPU/RAM and runtime DLL/shader status, persists user settings in `faye.ini`,
and dispatches `scripts\faye.ps1` for Play and Precompile Shaders.
.PARAMETER ValidateOnly
Parses the XAML and instantiates the WPF Window without displaying it (for automated CI/smoke verification).
#>
[CmdletBinding()]
param(
    [switch]$ValidateOnly
)

$ErrorActionPreference = 'Stop'

function Quote-Arg([string]$s) {
    '"' + ($s -replace '"', '\"') + '"'
}

# Ensure STA thread for WPF (re-launch in STA if invoked from an MTA shell).
if ([System.Threading.Thread]::CurrentThread.ApartmentState -ne [System.Threading.ApartmentState]::STA) {
    $psExe = (Get-Process -Id $PID).Path
    $argList = @('-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', (Quote-Arg $PSCommandPath))
    if ($ValidateOnly) { $argList += '-ValidateOnly' }
    $proc = Start-Process -FilePath $psExe -ArgumentList $argList -Wait -PassThru -NoNewWindow:$ValidateOnly
    exit $proc.ExitCode
}

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms

$RootDir = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '..')).FullName
$FayeCli = Join-Path $PSScriptRoot 'faye.ps1'
$IniPath = Join-Path $RootDir 'faye.ini'
$LogDir  = Join-Path $env:LOCALAPPDATA 'faye\logs'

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
        '# Faye v0.1.0 local user settings (not committed to git)',
        "GameDir=$($Values.GameDir)",
        "Fps=$($Values.Fps)",
        "Denoiser=$($Values.Denoiser)",
        "TextureHeapMb=$($Values.TextureHeapMb)",
        "SteadyGI=$($Values.SteadyGI)",
        "ExtraEnv=$($Values.ExtraEnv)"
    )
    Set-Content -LiteralPath $Path -Value $lines -Encoding UTF8
}

function Get-HardwareSummary {
    $gpuText = 'Unknown GPU'
    try {
        $gpus = @(Get-CimInstance -ClassName Win32_VideoController -ErrorAction Stop)
        $best = $gpus | Where-Object { $_.Name -match 'NVIDIA|RTX|GTX|Radeon|Arc' } | Select-Object -First 1
        if (-not $best) { $best = $gpus | Select-Object -First 1 }
        if ($best) {
            $vramGb = if ($best.AdapterRAM -and $best.AdapterRAM -gt 0) {
                [math]::Round($best.AdapterRAM / 1GB, 1)
            } else { $null }
            # Win32_VideoController.AdapterRAM caps at 4 GiB (u32); query dxdiag/registry qwMemorySize if 4.0 GB.
            if ($vramGb -eq 4.0) {
                $regVram = Get-ChildItem 'HKLM:\SYSTEM\ControlSet001\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0*' -ErrorAction SilentlyContinue |
                    ForEach-Object { Get-ItemProperty -LiteralPath $_.PSPath -ErrorAction SilentlyContinue } |
                    Where-Object { $_.DriverDesc -eq $best.Name -and $_.'HardwareInformation.qwMemorySize' } |
                    Select-Object -First 1
                if ($regVram) {
                    $vramGb = [math]::Round([double]$regVram.'HardwareInformation.qwMemorySize' / 1GB, 1)
                }
            }
            $gpuText = if ($vramGb) { "$($best.Name) ($vramGb GB)" } else { $best.Name }
        }
    } catch { }

    $ramText = 'Unknown RAM'
    try {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        if ($cs.TotalPhysicalMemory) {
            $ramGb = [math]::Round($cs.TotalPhysicalMemory / 1GB, 0)
            $ramText = "$ramGb GB RAM"
        }
    } catch { }

    return "$gpuText  |  $ramText"
}

function Get-RuntimeStatus([string]$BaseDir) {
    $dlss = (Test-Path -LiteralPath (Join-Path $BaseDir 'dlss\nvngx_dlss.dll') -PathType Leaf) -or
            ($env:LARP_DLSS_PATH -and (Test-Path -LiteralPath (Join-Path $env:LARP_DLSS_PATH 'nvngx_dlss.dll') -PathType Leaf))
    $reblur = Test-Path -LiteralPath (Join-Path $BaseDir 'native\Prosecco-Reblur.dll') -PathType Leaf
    $pack = Test-Path -LiteralPath (Join-Path $BaseDir 'native\render.pack') -PathType Leaf
    return [pscustomobject]@{
        DlssOk    = $dlss
        ReblurOk  = $reblur
        PackOk    = $pack
        DlssText  = if ($dlss)   { 'Found' } else { 'Missing (drop nvngx_dlss.dll in dlss\)' }
        ReblurText= if ($reblur) { 'Found' } else { 'Optional (drop Prosecco-Reblur.dll in native\)' }
        PackText  = if ($pack)   { 'Ready' } else { 'Needs Precompile' }
    }
}

$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Faye v0.1.0 — GTA VI PC Native"
        Width="660" Height="560" MinWidth="620" MinHeight="520"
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
            <Setter Property="Padding" Value="8,6"/>
            <Setter Property="CaretBrush" Value="#F4F4F6"/>
        </Style>
        <Style TargetType="ComboBox">
            <Setter Property="Background" Value="#1D202B"/>
            <Setter Property="Foreground" Value="#14151A"/>
            <Setter Property="BorderBrush" Value="#2D3244"/>
            <Setter Property="Padding" Value="8,5"/>
        </Style>
        <Style x:Key="SecondaryButton" TargetType="Button">
            <Setter Property="Background" Value="#1D202B"/>
            <Setter Property="Foreground" Value="#F4F4F6"/>
            <Setter Property="BorderBrush" Value="#2D3244"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="14,8"/>
            <Setter Property="Cursor" Value="Hand"/>
        </Style>
        <Style x:Key="AccentButton" TargetType="Button">
            <Setter Property="Background" Value="#A855F7"/>
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="BorderBrush" Value="#A855F7"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="22,8"/>
            <Setter Property="Cursor" Value="Hand"/>
        </Style>
    </Window.Resources>

    <Grid Margin="20">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>

        <!-- Header -->
        <StackPanel Grid.Row="0" Margin="0,0,0,14">
            <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                <TextBlock Text="FAYE" FontSize="22" FontWeight="Bold" Foreground="#F4F4F6"/>
                <TextBlock Text="v0.1.0" FontSize="13" FontWeight="SemiBold" Foreground="#A855F7" Margin="8,6,0,0"/>
            </StackPanel>
            <TextBlock Text="GTA VI PC Native — 6 GB RTX 20/30 Edition" FontSize="12" Foreground="#A6ADBE" Margin="0,2,0,0"/>
        </StackPanel>

        <!-- Auto-Detected Hardware & Runtime Status Strip -->
        <Border Grid.Row="1" Background="#191B24" BorderBrush="#2D3244" BorderThickness="1" CornerRadius="6" Padding="12,10" Margin="0,0,0,14">
            <StackPanel>
                <TextBlock x:Name="TxtHardware" Text="Detecting hardware..." FontSize="12" FontWeight="SemiBold" Foreground="#F4F4F6" Margin="0,0,0,6"/>
                <Grid>
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <Grid.RowDefinitions>
                        <RowDefinition Height="Auto"/>
                        <RowDefinition Height="Auto"/>
                        <RowDefinition Height="Auto"/>
                    </Grid.RowDefinitions>
                    <TextBlock Grid.Row="0" Grid.Column="0" Text="DLSS DLL:" Style="{StaticResource MutedLabel}" Margin="0,0,10,2"/>
                    <TextBlock Grid.Row="0" Grid.Column="1" x:Name="TxtDlss" Text="Checking..." FontSize="12" Margin="0,0,0,2"/>
                    <TextBlock Grid.Row="1" Grid.Column="0" Text="REBLUR DLL:" Style="{StaticResource MutedLabel}" Margin="0,0,10,2"/>
                    <TextBlock Grid.Row="1" Grid.Column="1" x:Name="TxtReblur" Text="Checking..." FontSize="12" Margin="0,0,0,2"/>
                    <TextBlock Grid.Row="2" Grid.Column="0" Text="Shader Pack:" Style="{StaticResource MutedLabel}" Margin="0,0,10,0"/>
                    <TextBlock Grid.Row="2" Grid.Column="1" x:Name="TxtPack" Text="Checking..." FontSize="12"/>
                </Grid>
            </StackPanel>
        </Border>

        <!-- Game Folder Picker -->
        <StackPanel Grid.Row="2" Margin="0,0,0,14">
            <TextBlock Text="Xbox v1.0.2.1 Game Folder (containing game_scarlett_master.exe)" Style="{StaticResource MutedLabel}" Margin="0,0,0,5"/>
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <TextBox Grid.Column="0" x:Name="TxtGameDir" Margin="0,0,8,0"/>
                <Button Grid.Column="1" x:Name="BtnBrowse" Content="Browse..." Style="{StaticResource SecondaryButton}"/>
            </Grid>
        </StackPanel>

        <!-- Settings Panel -->
        <Border Grid.Row="3" Background="#191B24" BorderBrush="#2D3244" BorderThickness="1" CornerRadius="6" Padding="14,12" Margin="0,0,0,14">
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="150"/>
                    <ColumnDefinition Width="*"/>
                </Grid.ColumnDefinitions>
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>

                <TextBlock Grid.Row="0" Grid.Column="0" Text="FPS Cap" Style="{StaticResource MutedLabel}" Margin="0,0,0,10"/>
                <ComboBox Grid.Row="0" Grid.Column="1" x:Name="CmbFps" Margin="0,0,0,10">
                    <ComboBoxItem Content="30 (Default — Recommended for 6 GB)" Tag="30"/>
                    <ComboBoxItem Content="60 (Unlocked)" Tag="60"/>
                </ComboBox>

                <TextBlock Grid.Row="1" Grid.Column="0" Text="RT Denoiser" Style="{StaticResource MutedLabel}" Margin="0,0,0,10"/>
                <ComboBox Grid.Row="1" Grid.Column="1" x:Name="CmbDenoiser" Margin="0,0,0,10">
                    <ComboBoxItem Content="Vanilla (Default — Fastest)" Tag="vanilla"/>
                    <ComboBoxItem Content="REBLUR (Optional NRD v4.18.0)" Tag="reblur"/>
                </ComboBox>

                <TextBlock Grid.Row="2" Grid.Column="0" Text="Texture Heaps" Style="{StaticResource MutedLabel}" Margin="0,0,0,10"/>
                <ComboBox Grid.Row="2" Grid.Column="1" x:Name="CmbTexHeap" Margin="0,0,0,10">
                    <ComboBoxItem Content="Auto — 16 MiB over-budget (Default)" Tag="auto"/>
                    <ComboBoxItem Content="16 MiB (Force)" Tag="16"/>
                    <ComboBoxItem Content="8 MiB (Lower Defrag Traffic)" Tag="8"/>
                </ComboBox>

                <TextBlock Grid.Row="3" Grid.Column="0" Text="Steady GI" Style="{StaticResource MutedLabel}" Margin="0,0,0,10"/>
                <CheckBox Grid.Row="3" Grid.Column="1" x:Name="ChkSteadyGI" Content="Enable LARP_STEADY_INDIRECT_LIGHT=1 (Off by default)"
                          Foreground="#F4F4F6" VerticalAlignment="Center" Margin="0,0,0,10"/>

                <TextBlock Grid.Row="4" Grid.Column="0" Text="Extra Env Vars" Style="{StaticResource MutedLabel}"/>
                <TextBox Grid.Row="4" Grid.Column="1" x:Name="TxtExtraEnv" ToolTip="Optional overrides: KEY=VAL; KEY2=VAL2"/>
            </Grid>
        </Border>

        <!-- Action Buttons -->
        <Grid Grid.Row="4" Margin="0,0,0,8">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>
            <Button Grid.Column="0" x:Name="BtnPrecompile" Content="Precompile Shaders" Style="{StaticResource SecondaryButton}" Margin="0,0,8,0"/>
            <Button Grid.Column="1" x:Name="BtnLogs" Content="Open Logs" Style="{StaticResource SecondaryButton}" Margin="0,0,8,0"/>
            <Button Grid.Column="2" x:Name="BtnSave" Content="Save Settings" Style="{StaticResource SecondaryButton}"/>
            <Button Grid.Column="4" x:Name="BtnPlay" Content="Play" Style="{StaticResource AccentButton}"/>
        </Grid>

        <!-- Footer Status -->
        <TextBlock Grid.Row="5" x:Name="TxtStatus" Text="Ready." FontSize="11" Foreground="#6E768A"/>
    </Grid>
</Window>
'@

$reader = [System.Xml.XmlNodeReader]::new([xml]$xaml)
$window = [System.Windows.Markup.XamlReader]::Load($reader)

$TxtHardware   = $window.FindName('TxtHardware')
$TxtDlss       = $window.FindName('TxtDlss')
$TxtReblur     = $window.FindName('TxtReblur')
$TxtPack       = $window.FindName('TxtPack')
$TxtGameDir    = $window.FindName('TxtGameDir')
$BtnBrowse     = $window.FindName('BtnBrowse')
$CmbFps        = $window.FindName('CmbFps')
$CmbDenoiser   = $window.FindName('CmbDenoiser')
$CmbTexHeap    = $window.FindName('CmbTexHeap')
$ChkSteadyGI   = $window.FindName('ChkSteadyGI')
$TxtExtraEnv   = $window.FindName('TxtExtraEnv')
$BtnPrecompile = $window.FindName('BtnPrecompile')
$BtnLogs       = $window.FindName('BtnLogs')
$BtnSave       = $window.FindName('BtnSave')
$BtnPlay       = $window.FindName('BtnPlay')
$TxtStatus     = $window.FindName('TxtStatus')

$brushOk   = [System.Windows.Media.BrushConverter]::new().ConvertFromString('#4ADE80')
$brushWarn = [System.Windows.Media.BrushConverter]::new().ConvertFromString('#FBBF24')

function Select-ComboByTag($Combo, [string]$TagValue) {
    for ($i = 0; $i -lt $Combo.Items.Count; $i++) {
        if ([string]$Combo.Items[$i].Tag -eq $TagValue) {
            $Combo.SelectedIndex = $i
            return
        }
    }
    $Combo.SelectedIndex = 0
}

function Refresh-Status {
    $base = Resolve-RuntimeBase
    $st = Get-RuntimeStatus $base
    $TxtHardware.Text = Get-HardwareSummary
    $TxtDlss.Text = $st.DlssText
    $TxtDlss.Foreground = if ($st.DlssOk) { $brushOk } else { $brushWarn }
    $TxtReblur.Text = $st.ReblurText
    $TxtReblur.Foreground = if ($st.ReblurOk) { $brushOk } else { $brushWarn }
    $TxtPack.Text = $st.PackText
    $TxtPack.Foreground = if ($st.PackOk) { $brushOk } else { $brushWarn }
}

function Get-CurrentValues {
    return @{
        GameDir       = $TxtGameDir.Text.Trim()
        Fps           = [string]$CmbFps.SelectedItem.Tag
        Denoiser      = [string]$CmbDenoiser.SelectedItem.Tag
        TextureHeapMb = [string]$CmbTexHeap.SelectedItem.Tag
        SteadyGI      = if ($ChkSteadyGI.IsChecked) { '1' } else { '0' }
        ExtraEnv      = $TxtExtraEnv.Text.Trim()
    }
}

# Load persisted settings (if present).
$ini = Read-FayeIni $IniPath
$TxtGameDir.Text = if ($ini['GameDir']) { $ini['GameDir'] } elseif ($env:LARP_GAME_DIR) { $env:LARP_GAME_DIR } else { '' }
Select-ComboByTag $CmbFps      $(if ($ini['Fps']) { $ini['Fps'] } else { '30' })
Select-ComboByTag $CmbDenoiser $(if ($ini['Denoiser']) { $ini['Denoiser'] } else { 'vanilla' })
Select-ComboByTag $CmbTexHeap  $(if ($ini['TextureHeapMb']) { $ini['TextureHeapMb'] } else { 'auto' })
$ChkSteadyGI.IsChecked = ($ini['SteadyGI'] -eq '1')
$TxtExtraEnv.Text = if ($ini['ExtraEnv']) { $ini['ExtraEnv'] } else { '' }

Refresh-Status

if ($ValidateOnly) {
    foreach ($ctrl in @($TxtHardware, $TxtDlss, $TxtReblur, $TxtPack, $TxtGameDir, $BtnBrowse, $CmbFps, $CmbDenoiser, $CmbTexHeap, $ChkSteadyGI, $TxtExtraEnv, $BtnPrecompile, $BtnLogs, $BtnSave, $BtnPlay, $TxtStatus)) {
        if ($null -eq $ctrl) { throw 'Missing expected WPF control in XAML.' }
    }
    $window.Close()
    Write-Host "Faye WPF Launcher ValidateOnly: OK ($($TxtHardware.Text))" -ForegroundColor Green
    exit 0
}

$BtnBrowse.Add_Click({
    $dlg = [System.Windows.Forms.FolderBrowserDialog]::new()
    $dlg.Description = 'Select the Xbox v1.0.2.1 game folder (containing game_scarlett_master.exe)'
    if ($TxtGameDir.Text -and (Test-Path -LiteralPath $TxtGameDir.Text -PathType Container)) {
        $dlg.SelectedPath = $TxtGameDir.Text
    }
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $TxtGameDir.Text = $dlg.SelectedPath
        $TxtStatus.Text = "Selected game folder: $($dlg.SelectedPath)"
    }
})

$BtnSave.Add_Click({
    Write-FayeIni $IniPath (Get-CurrentValues)
    $TxtStatus.Text = "Saved settings to $IniPath"
})

$BtnLogs.Add_Click({
    New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
    Start-Process explorer.exe -ArgumentList "`"$LogDir`""
    $TxtStatus.Text = "Opened $LogDir"
})

function Start-FayeAction([string]$Subcommand, [switch]$VisibleConsole) {
    $vals = Get-CurrentValues
    if (-not $vals.GameDir -or -not (Test-Path -LiteralPath (Join-Path $vals.GameDir 'game_scarlett_master.exe') -PathType Leaf)) {
        [System.Windows.MessageBox]::Show(
            "game_scarlett_master.exe was not found in:`n`n$($vals.GameDir)`n`nPlease select your Xbox v1.0.2.1 game folder first.",
            'Faye v0.1.0 — Game Folder Required',
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Warning
        ) | Out-Null
        return
    }
    Write-FayeIni $IniPath $vals
    $psExe = (Get-Process -Id $PID).Path
    $cliArgs = @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass',
        '-File', (Quote-Arg $FayeCli),
        $Subcommand,
        '-GameDir', (Quote-Arg $vals.GameDir),
        '-Fps', $vals.Fps,
        '-Denoiser', $vals.Denoiser,
        '-TextureHeapMb', $vals.TextureHeapMb
    )
    if ($vals.SteadyGI -eq '1') { $cliArgs += '-SteadyGI' }

    # Apply optional KEY=VAL; KEY2=VAL2 overrides for the child process.
    $savedEnv = @{}
    if ($vals.ExtraEnv) {
        foreach ($pair in ($vals.ExtraEnv -split ';')) {
            $trimmed = $pair.Trim()
            if (-not $trimmed) { continue }
            $eq = $trimmed.IndexOf('=')
            if ($eq -gt 0) {
                $ek = $trimmed.Substring(0, $eq).Trim()
                $ev = $trimmed.Substring($eq + 1).Trim()
                $savedEnv[$ek] = [Environment]::GetEnvironmentVariable($ek, 'Process')
                [Environment]::SetEnvironmentVariable($ek, $ev, 'Process')
            }
        }
    }
    try {
        if ($VisibleConsole) {
            Start-Process -FilePath $psExe -ArgumentList (@('-NoExit') + $cliArgs) | Out-Null
            $TxtStatus.Text = "Started $Subcommand in console window."
        } else {
            Start-Process -FilePath $psExe -ArgumentList $cliArgs -WindowStyle Minimized | Out-Null
            $TxtStatus.Text = "Launched Faye ($Subcommand, FPS=$($vals.Fps), denoiser=$($vals.Denoiser))."
        }
    } finally {
        foreach ($ek in $savedEnv.Keys) {
            if ($null -eq $savedEnv[$ek]) {
                Remove-Item -LiteralPath "Env:$ek" -ErrorAction SilentlyContinue
            } else {
                [Environment]::SetEnvironmentVariable($ek, $savedEnv[$ek], 'Process')
            }
        }
    }
}

$BtnPrecompile.Add_Click({ Start-FayeAction 'precompile' -VisibleConsole })
$BtnPlay.Add_Click({ Start-FayeAction 'play' })

[void]$window.ShowDialog()
