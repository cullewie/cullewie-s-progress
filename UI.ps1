# cullewie: the app. One window with a sidebar: Kurulum (the setup), Sistem, Ekran, Paketler, Kayıtlar.
# The setup itself is Launcher.ps1 -Ui, started as a hidden process; this window follows its run log
# (C:\ProgramData\Cullewie\Logs: current.txt, steps.log, NN-<step>.log) and never runs a setup step itself.
# The other pages are in Scripts\App (one file each, dot-sourced below).
#   (no switch)          the Kurulum page: All-in, Xbox & Store, Only Store Mode, Vanilla Mode
#   -Page <name>         opens on that page (Sistem, Ekran, Paketler, Kayitlar); the Start menu shortcut opens Sistem
#   -Resume              logon task after the safe-mode restart: runs Launcher -ResumeFullSetup -Ui and follows it
#   -SafeScript <path>   safe mode: runs the safe-mode script FIRST, then shows its progress (a window that fails to
#                        open can never keep the PC in safe mode)
#   -Done                one-time logon task after the last restart: the "Hazır" screen with Digital Vibrance
#   -Snapshot <folder>   renders every page to PNG files and closes; writes nothing (tests)
#   -Auto                starts All-in without the mode screen (IWR.ps1: CULLEWIE_AUTO=all-in)
#   -Vanilla             starts Vanilla Mode without the mode screen (IWR.ps1: CULLEWIE_MODE=vanilla)
#   -Continue            logon task after a Windows Update restart: starts the full setup again in the saved mode
# After the last restart -Done first runs the extra setup another tool left (Launcher -AfterSetup), if there is one.
param([switch]$Resume, [string]$SafeScript = '', [switch]$Done, [string]$Snapshot = '', [switch]$Auto, [switch]$Vanilla, [switch]$Continue,
      [ValidateSet('', 'Kurulum', 'Sistem', 'Ekran', 'Paketler', 'Kayitlar')][string]$Page = '')

$ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$work = Join-Path $env:ProgramData 'Cullewie\Work'
$statusPath = Join-Path $work 'ui-status.txt'
$doneTask = 'cullewie-done'

# safe mode: the script that leaves safe mode runs before anything else in this file
$script:Worker = $null
if ($SafeScript) {
    $safeArgs = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$SafeScript`"")
    $script:Worker = Start-Process -FilePath $ps -ArgumentList $safeArgs -WindowStyle Hidden -PassThru
}

$inv = [Globalization.CultureInfo]::InvariantCulture
$tr = [Globalization.CultureInfo]'tr-TR'

# ---------- run log ----------
function ConvertTo-StepFileName([string]$Step) { $Step -creplace '[^A-Za-z0-9-]', '-' }
# reads a file another process still writes (the transcript of the running step)
function Read-Shared([string]$Path) {
    try {
        $fs = New-Object IO.FileStream($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]'ReadWrite, Delete')
        try { (New-Object IO.StreamReader($fs, $true)).ReadToEnd() } finally { $fs.Close() }
    }
    catch { '' }
}
function Read-Tail([string]$Path, [int]$Max = 400) {
    $lines = @((Read-Shared $Path) -split "`r?`n")
    ($lines | Select-Object -Last $Max) -join "`r`n"
}
# the run in progress: its folder, its steps.log lines, the step running now (file name form), and ui-status.txt
function Get-RunState([string]$Root, [string]$StatusPath) {
    $state = [pscustomobject]@{ Run = $null; Lines = @(); Running = ''; RunningLog = ''; Status = '' }
    if ($StatusPath -and (Test-Path -LiteralPath $StatusPath)) { $state.Status = (Read-Shared $StatusPath).Trim() }
    $pointer = Join-Path $Root 'current.txt'
    if (-not (Test-Path -LiteralPath $pointer)) { return $state }
    $run = (Read-Shared $pointer).Trim()
    if (-not $run -or -not (Test-Path -LiteralPath $run)) { return $state }
    $state.Run = $run
    $state.Lines = @((Read-Shared (Join-Path $run 'steps.log')) -split "`r?`n" | Where-Object { $_ -match "`t" })
    $files = @(Get-ChildItem -LiteralPath $run -Filter '??-*.log' -ErrorAction SilentlyContinue | Sort-Object Name)
    if ($files.Count) {
        $last = $files[-1]
        $name = $last.BaseName.Substring(3)
        $started = @($files | Where-Object { $_.BaseName.Substring(3) -eq $name }).Count
        $finished = @($state.Lines | Where-Object { (ConvertTo-StepFileName (($_ -split "`t")[1])) -eq $name }).Count
        if ($started -gt $finished) { $state.Running = $name }
        $state.RunningLog = $last.FullName
    }
    $state
}
# the steps a mode goes through, in order: Key = the step name in steps.log, Label = what the window shows
function Get-ExpectedSteps([string]$Mode, [string]$Apps, [string]$Gpu, [switch]$After) {
    if ($Mode -eq 'vanilla') { return @([pscustomobject]@{ Key = 'Back to Windows defaults (vanilla)'; Label = 'Windows varsayılanlarına dönüş' }) }
    $list = [ordered]@{}
    $list['Windows Update'] = 'Windows güncellemeleri'
    if ($Gpu) { $list['DDU (driver cleanup)'] = 'Hazırlık: sürücü temizliği' }
    $list['Defender Optimize'] = 'Hazırlık: Defender'
    $list['Restart (safe mode)'] = 'Yeniden başlatma (güvenli mod)'
    if ($Gpu) { $list['DDU'] = 'DDU: eski sürücü temizliği' }
    $list['Defender (safe mode)'] = 'Defender (güvenli mod)'
    $list['Restart (after safe mode)'] = 'Yeniden başlatma'
    $list['Internet'] = 'İnternet bağlantısı'
    if ($Gpu -eq 'nvidia') { $list['NVIDIA Driver'] = 'NVIDIA sürücüsü'; $list['NVIDIA Settings (profile, P0, refresh rate)'] = 'NVIDIA ayarları' }
    elseif ($Gpu -eq 'amd') { $list['AMD Driver'] = 'AMD sürücüsü'; $list['AMD Settings (Adrenalin, refresh rate)'] = 'AMD ayarları' }
    else { $list['Highest Refresh Rate'] = 'En yüksek yenileme hızı' }
    $list['Power Plan On'] = 'Güç planı'
    $list['Timer Resolution On'] = 'Timer Resolution'
    $list['Windows Tweaks (apps, widgets, Copilot, settings)'] = 'Windows ayarları'
    if ($Apps -in 'store', 'xbox') { $list['Microsoft Store / Xbox apps'] = 'Store / Xbox uygulamaları' }
    $list['Display: full-screen scaling and vibrance'] = 'Ölçekleme: monitör'
    $list['Services Off'] = 'Hizmetler'
    $list['Restart (final)'] = 'Son yeniden başlatma'
    # an extra setup script runs after the last restart; its own rows (##step lines) follow this one
    if ($After) { $list['Extra setup'] = 'Ek kurulum' }
    foreach ($k in $list.Keys) { [pscustomobject]@{ Key = $k; Label = $list[$k] } }
}
# every step name the window knows, in Turkish (the log keeps the English ones)
function Get-StepLabel([string]$Key) {
    if (-not $script:StepLabels) {
        $script:StepLabels = @{ 'Restart (updates)' = 'Yeniden başlatma (güncellemeler)'; 'Services Off (after the apps)' = 'Hizmetler (uygulamalardan sonra)'
                                'Ready' = 'Hazır'; 'start' = 'Başladı'; 'resume' = 'Devam etti' }
        foreach ($e in @(Get-ExpectedSteps 'full' 'xbox' 'nvidia' -After) + @(Get-ExpectedSteps 'full' 'off' 'amd') + @(Get-ExpectedSteps 'full' 'off' '') + @(Get-ExpectedSteps 'vanilla' 'off' '')) {
            $script:StepLabels[$e.Key] = $e.Label
        }
    }
    if ($script:StepLabels.ContainsKey($Key)) { $script:StepLabels[$Key] } else { $Key }
}
# one row per expected step (Wait / Run / Pass / Fail), then every other step the log names
function Get-StepRows([object[]]$Expected, [string[]]$Lines, [string]$Running) {
    $results = [ordered]@{}
    foreach ($l in $Lines) {
        $f = $l -split "`t"
        if ($f.Count -lt 3 -or $f[1] -in 'start', 'resume') { continue }
        $results[$f[1]] = if ($f[2] -eq 'FAIL') { 'Fail' } else { 'Pass' }
    }
    foreach ($e in $Expected) {
        $state = if ($results.Contains($e.Key)) { $results[$e.Key] } elseif ($Running -and (ConvertTo-StepFileName $e.Key) -eq $Running) { 'Run' } else { 'Wait' }
        [pscustomobject]@{ Label = $e.Label; State = $state; Key = $e.Key }
    }
    $known = @($Expected | ForEach-Object Key)
    foreach ($k in $results.Keys) { if ($known -notcontains $k) { [pscustomobject]@{ Label = (Get-StepLabel $k); State = $results[$k]; Key = $k } } }
}
# the Launcher's messages are English (the console keeps them); the window shows the known ones in Turkish
function ConvertTo-TurkishStatus([string]$Text) {
    if ($Text -match 'waiting for a restart') { return 'Windows, güncellemeleri bitirmek için yeniden başlatma bekliyor. Bilgisayarı bir kez normal şekilde yeniden başlat, sonra kurulumu yeniden çalıştır.' }
    if ($Text -match 'No internet connection') { return 'İnternet bağlantısı yok (5 dakika beklendi). Bağlantıyı kontrol edip kurulumu yeniden çalıştır.' }
    if ($Text -match 'safe boot') { return 'Güvenli mod açılamadı, kurulum durdu. Hiçbir şey değiştirilmedi.' }
    if ($Text -match 'NVIDIA model name') { return 'Ekran kartının modeli kaydedilemedi, kurulum durdu.' }
    if ($Text -match '^DDU did not complete') { return 'DDU sürücü temizliğini bitiremedi; NVIDIA kurulumu durduruldu.' }
    if ($Text -match '^(.+) did not complete\. Full setup stopped') { return "'$(Get-StepLabel $Matches[1])' adımı tamamlanamadı, kurulum durdu. Ayrıntılar kayıtta." }
    $Text
}
$modeNames = @{ 'full-off' = 'All-in'; 'full-store' = 'Only Store Mode'; 'full-xbox' = 'Xbox & Store'; 'vanilla' = 'Vanilla Mode'; 'guided' = 'Yalnız sürücü'; 'live' = 'Canlı kurulum' }
$script:LogRoot = Join-Path $env:ProgramData 'Cullewie\Logs'
# one run folder (Logs\yyyyMMdd-HHmmss-<mode>): when, which mode, how it ended
#   Kind: ok (finished), fail (finished with failed steps / stopped), run (the current run, not finished), part (left unfinished)
function Get-RunSummary([string]$Dir) {
    $leaf = Split-Path $Dir -Leaf
    $m = [regex]::Match($leaf, '^(\d{8}-\d{6})-(.+)$')
    if (-not $m.Success) { return $null }
    $start = [datetime]::MinValue
    if (-not [datetime]::TryParseExact($m.Groups[1].Value, 'yyyyMMdd-HHmmss', $inv, 'None', [ref]$start)) { return $null }
    $lines = @((Read-Shared (Join-Path $Dir 'steps.log')) -split "`r?`n" | Where-Object { $_ -match "`t" })
    $names = @($lines | ForEach-Object { ($_ -split "`t")[1] })
    $fails = @($lines | Where-Object { ($_ -split "`t")[2] -eq 'FAIL' })
    $steps = @($lines | Where-Object { ($_ -split "`t")[2] -in 'PASS', 'FAIL' })
    $modeKey = $m.Groups[2].Value
    $current = ''
    try { $current = (Read-Shared (Join-Path $script:LogRoot 'current.txt')).Trim() } catch { }
    $finished = ($names -contains 'Ready') -or ($modeKey -eq 'vanilla' -and ($names -contains 'Back to Windows defaults (vanilla)'))
    $stopped = [bool]($names | Where-Object { $_ -like 'Setup stopped*' })
    $kind, $text = if ($stopped) { 'fail', 'durdu' }
                   elseif ($finished -and $fails.Count) { 'fail', "$($fails.Count) adım hata verdi" }
                   elseif ($finished) { 'ok', 'tamamlandı' }
                   elseif ($current -eq $Dir) { 'run', 'sürüyor' }
                   else { 'part', 'yarım kaldı' }
    [pscustomobject]@{ Dir = $Dir; Start = $start; ModeKey = $modeKey; Mode = $(if ($modeNames.ContainsKey($modeKey)) { $modeNames[$modeKey] } else { $modeKey })
                       Lines = $lines; Steps = $steps.Count; Fails = $fails.Count; Kind = $kind; Result = $text }
}
function Get-Runs {
    if (-not (Test-Path -LiteralPath $script:LogRoot)) { return @() }
    @(Get-ChildItem -LiteralPath $script:LogRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending |
        ForEach-Object { Get-RunSummary $_.FullName } | Where-Object { $_ })
}
function Format-When([datetime]$When) { $When.ToString('d MMMM yyyy, HH:mm', $tr) }

# ---------- brand (optional) ----------
# Another tool that starts this toolkit may leave C:\ProgramData\Cullewie\Work\brand.json (a folder only administrators
# write): a title, a font, and a logo made of SVG path shapes on a square viewBox; the sizes follow Get-BrandLayout. Only data, never code. Anything
# missing or invalid means no brand: the window keeps its own look.
function Read-Brand([string]$Path) {
    try {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
        $j = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        $conv = New-Object Windows.Media.BrushConverter
        $title = [string]$j.title; $font = [string]$j.font
        if (-not $title -or $title.Length -gt 60 -or -not $font -or $font.Length -gt 60) { return $null }
        $weight = if ($j.fontWeight) { [string]$j.fontWeight } else { 'SemiBold' }
        if (-not [Windows.FontWeights].GetProperty($weight)) { return $null }
        $view = if ($j.viewBox) { [double]$j.viewBox } else { 96 }
        if ($view -le 0) { return $null }
        $iconBg = [string]$j.iconBackground
        [void]$conv.ConvertFrom($iconBg)
        $parts = @(foreach ($p in @($j.logo)) {
            [void][Windows.Media.Geometry]::Parse([string]$p.path)
            if ([string]$p.fill -ne 'background') { [void]$conv.ConvertFrom([string]$p.fill) }
            [pscustomobject]@{ Path = [string]$p.path; Fill = [string]$p.fill }
        })
        if ($parts.Count -lt 1 -or $parts.Count -gt 10) { return $null }
        [pscustomobject]@{ Title = $title; Font = $font; FontWeight = $weight; ViewBox = $view; IconBackground = $iconBg; Logo = $parts }
    }
    catch { $null }
}
# where the brand goes in a title bar $BarHeight high: its logo in a rounded square like the taskbar icon, then its title.
# One ratio, the golden ratio phi, from the bar down:
#  square   = bar / phi, centred in the bar (the same margin on every side); corner radius = square * 96/512 and the logo
#             at 3/4 of the square with a 1/8 margin (the favicon proportions)
#  caps     = square / phi; font size = caps / the font's own CapsHeight; the cap band (cap tops to baseline) centred
#  gap      = bar / phi^3 between the square and the title
function Get-BrandLayout($Brand, [double]$BarHeight) {
    $phi = (1 + [math]::Sqrt(5)) / 2
    $tile = $BarHeight / $phi
    $margin = ($BarHeight - $tile) / 2
    $capHeight = $tile / $phi
    $weight = [Windows.FontWeights].GetProperty($Brand.FontWeight).GetValue($null)
    $face = New-Object Windows.Media.Typeface((New-Object Windows.Media.FontFamily $Brand.Font), [Windows.FontStyles]::Normal, $weight, [Windows.FontStretches]::Normal)
    $glyphs = $null
    if (-not $face.TryGetGlyphTypeface([ref]$glyphs)) { throw "Font not installed: $($Brand.Font)" }
    [pscustomobject]@{ Tile = $tile; TileLeft = $margin; TileTop = $margin; Radius = $tile * 96 / 512
                       Scale = $tile * 0.75 / $Brand.ViewBox; LogoLeft = $margin + $tile / 8; LogoTop = $margin + $tile / 8
                       CapHeight = $capHeight; FontSize = $capHeight / $glyphs.CapsHeight; Weight = $weight
                       BaselineY = $BarHeight / 2 + $capHeight / 2; TextLeft = $margin + $tile + $BarHeight / [math]::Pow($phi, 3) }
}
function Get-Gpu {
    try {
        $ids = @(Get-CimInstance Win32_VideoController -ErrorAction Stop | ForEach-Object { [string]$_.PNPDeviceID })
        if ($ids -match 'VEN_10DE') { return 'nvidia' }
        if ($ids -match 'VEN_1002') { return 'amd' }
    }
    catch { }
    ''
}

# ---------- window ----------
try {
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
# its own taskbar button, not one grouped under PowerShell (set before the window exists)
try {
    Add-Type -Namespace Cullewie -Name Shell -MemberDefinition @'
[DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);
[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);
'@
    [void][Cullewie.Shell]::SetCurrentProcessExplicitAppUserModelID('Cullewie.Progress')
}
catch { }

# the pages: each file adds its XAML to $script:PageXaml and its functions (Initialize-<page> wires it once the window
# exists, Enter-<page> runs every time it is opened)
$script:PageXaml = [ordered]@{}
$script:Pages = @('Kurulum', 'Sistem', 'Ekran', 'Paketler', 'Kayitlar')
# the release folder (inside a page's functions $PSScriptRoot is Scripts\App, the file they were written in)
$script:AppRoot = $PSScriptRoot
foreach ($p in 'Sistem', 'Ekran', 'Paketler', 'Kayitlar') { . (Join-Path $PSScriptRoot "Scripts\App\$p.ps1") }

$xaml = @'
<!-- Glass, drawn by the window itself (Windows' own transparency is turned off by Tweaks.ps1): a dark backdrop with
     soft glows, translucent surfaces with a light rim, pill buttons, one accent #78C6F0. The title bar stays 46 high
     (Get-BrandLayout draws a brand into it). -->
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="cullewie's progress" Width="1060" Height="680" WindowStartupLocation="CenterScreen"
        WindowStyle="None" ResizeMode="CanMinimize" Background="#0E0F11"
        FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="13" Foreground="#ECEEF0"
        UseLayoutRounding="True" TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <LinearGradientBrush x:Key="GlassFill" StartPoint="0,0" EndPoint="0,1">
      <GradientStop Color="#1CFFFFFF" Offset="0"/><GradientStop Color="#09FFFFFF" Offset="1"/>
    </LinearGradientBrush>
    <LinearGradientBrush x:Key="GlassRim" StartPoint="0,0" EndPoint="0,1">
      <GradientStop Color="#4DFFFFFF" Offset="0"/><GradientStop Color="#14FFFFFF" Offset="0.45"/><GradientStop Color="#1FFFFFFF" Offset="1"/>
    </LinearGradientBrush>
    <LinearGradientBrush x:Key="GlassPicked" StartPoint="0,0" EndPoint="0,1">
      <GradientStop Color="#3378C6F0" Offset="0"/><GradientStop Color="#0D78C6F0" Offset="1"/>
    </LinearGradientBrush>
    <LinearGradientBrush x:Key="YellowPill" StartPoint="0,0" EndPoint="0,1">
      <GradientStop Color="#B6E0F7" Offset="0"/><GradientStop Color="#78C6F0" Offset="0.55"/><GradientStop Color="#60BDED" Offset="1"/>
    </LinearGradientBrush>
    <LinearGradientBrush x:Key="LiquidFill" StartPoint="0,0" EndPoint="1,0">
      <GradientStop Color="#0878C6F0" Offset="0"/><GradientStop Color="#2E78C6F0" Offset="1"/>
    </LinearGradientBrush>
    <LinearGradientBrush x:Key="Frame" StartPoint="0,0" EndPoint="0,1">
      <GradientStop Color="#5B6B80" Offset="0"/><GradientStop Color="#9A8F7C" Offset="0.55"/>
      <GradientStop Color="#433A30" Offset="0.56"/><GradientStop Color="#25211C" Offset="1"/>
    </LinearGradientBrush>

    <Style x:Key="Primary" TargetType="Button">
      <Setter Property="Foreground" Value="#17181A"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="FontSize" Value="13.5"/>
      <Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="b" Background="{StaticResource YellowPill}" CornerRadius="19" Padding="24,9" BorderBrush="#66FFFFFF" BorderThickness="0,1,0,0">
          <Border.Effect><DropShadowEffect Color="#78C6F0" BlurRadius="18" ShadowDepth="0" Opacity="0.28"/></Border.Effect>
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#9ED6F4"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Background" Value="#53B7EB"/></Trigger>
          <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#ECEEF0"/><Setter TargetName="b" Property="BorderThickness" Value="1.5"/></Trigger>
          <Trigger Property="IsEnabled" Value="False">
            <Setter TargetName="b" Property="Background" Value="#1FFFFFFF"/><Setter TargetName="b" Property="Effect" Value="{x:Null}"/><Setter Property="Foreground" Value="#6E747B"/>
          </Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Ghost" TargetType="Button">
      <Setter Property="Foreground" Value="#C4C9CE"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="b" Background="Transparent" CornerRadius="19" Padding="16,8" BorderBrush="Transparent" BorderThickness="1">
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True">
            <Setter TargetName="b" Property="Background" Value="{StaticResource GlassFill}"/><Setter TargetName="b" Property="BorderBrush" Value="{StaticResource GlassRim}"/>
            <Setter Property="Foreground" Value="#ECEEF0"/>
          </Trigger>
          <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="{StaticResource GlassRim}"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <!-- a quieter pill with a rim, for a page's own actions -->
    <Style x:Key="Soft" TargetType="Button">
      <Setter Property="Foreground" Value="#E3E6E9"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="b" Background="{StaticResource GlassFill}" CornerRadius="17" Padding="15,7" BorderBrush="{StaticResource GlassRim}" BorderThickness="1">
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#26FFFFFF"/><Setter Property="Foreground" Value="#F2F3F4"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Background" Value="#14FFFFFF"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Flat" TargetType="Button">
      <Setter Property="Foreground" Value="#80868D"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="b" Background="Transparent" Width="40" Height="30" CornerRadius="15"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
        <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#1FFFFFFF"/><Setter Property="Foreground" Value="#ECEEF0"/></Trigger></ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <!-- the sidebar: an icon (its Tag, 18 x 18 path data) and a name; the open page is a glass pill with a yellow mark -->
    <Style x:Key="Nav" TargetType="RadioButton">
      <Setter Property="GroupName" Value="nav"/><Setter Property="Cursor" Value="Hand"/><Setter Property="Foreground" Value="#9AA0A6"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/><Setter Property="Margin" Value="0,0,0,4"/><Setter Property="FontSize" Value="13.5"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RadioButton">
        <Grid>
          <Border x:Name="b" CornerRadius="13" Background="Transparent" BorderBrush="Transparent" BorderThickness="1" Padding="13,10">
            <StackPanel Orientation="Horizontal">
              <Path x:Name="ic" Data="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}" Stroke="{TemplateBinding Foreground}" StrokeThickness="1.6"
                    StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Width="18" Height="18" VerticalAlignment="Center"/>
              <ContentPresenter Margin="13,0,0,0" VerticalAlignment="Center"/>
            </StackPanel>
          </Border>
          <Border x:Name="mark" Width="3" Height="18" CornerRadius="1.5" Background="#78C6F0" HorizontalAlignment="Left" Margin="-1,0,0,0" Visibility="Collapsed">
            <Border.Effect><DropShadowEffect Color="#78C6F0" BlurRadius="8" ShadowDepth="0" Opacity="0.8"/></Border.Effect>
          </Border>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#12FFFFFF"/><Setter Property="Foreground" Value="#E3E6E9"/></Trigger>
          <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#59FFFFFF"/></Trigger>
          <Trigger Property="IsChecked" Value="True">
            <Setter TargetName="b" Property="Background" Value="{StaticResource GlassFill}"/><Setter TargetName="b" Property="BorderBrush" Value="{StaticResource GlassRim}"/>
            <Setter Property="Foreground" Value="#F2F3F4"/><Setter TargetName="ic" Property="Stroke" Value="#78C6F0"/><Setter TargetName="mark" Property="Visibility" Value="Visible"/>
          </Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <!-- a setup mode: a glass card with its own radio mark, the whole card is the target -->
    <Style x:Key="Card" TargetType="RadioButton">
      <Setter Property="Cursor" Value="Hand"/><Setter Property="Foreground" Value="#ECEEF0"/><Setter Property="GroupName" Value="mode"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RadioButton">
        <Border x:Name="b" Background="{StaticResource GlassFill}" BorderBrush="{StaticResource GlassRim}" BorderThickness="1" CornerRadius="16" Padding="18,16,16,16" Margin="6">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
            <ContentPresenter/>
            <Grid Grid.Column="1" Width="18" Height="18" VerticalAlignment="Top" Margin="14,1,0,0">
              <Ellipse x:Name="ring" Stroke="#59FFFFFF" StrokeThickness="1.5"/>
              <Ellipse x:Name="dot" Width="7" Height="7" Fill="#17181A" Visibility="Collapsed"/>
            </Grid>
          </Grid>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#21FFFFFF"/></Trigger>
          <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#8CFFFFFF"/></Trigger>
          <Trigger Property="IsChecked" Value="True">
            <Setter TargetName="b" Property="BorderBrush" Value="#78C6F0"/><Setter TargetName="b" Property="Background" Value="{StaticResource GlassPicked}"/>
            <Setter TargetName="ring" Property="Fill" Value="#78C6F0"/><Setter TargetName="ring" Property="Stroke" Value="#78C6F0"/>
            <Setter TargetName="dot" Property="Visibility" Value="Visible"/>
          </Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <!-- the display page's scaling modes: each option is a small picture of the screen -->
    <Style x:Key="Tile" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#9AA0A6"/><Setter Property="Cursor" Value="Hand"/><Setter Property="Margin" Value="4"/><Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RadioButton">
        <Border x:Name="b" CornerRadius="16" Padding="8,12,8,10" Background="{StaticResource GlassFill}" BorderBrush="{StaticResource GlassRim}" BorderThickness="1">
          <ContentPresenter/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#21FFFFFF"/></Trigger>
          <Trigger Property="IsChecked" Value="True">
            <Setter TargetName="b" Property="BorderBrush" Value="#78C6F0"/><Setter TargetName="b" Property="Background" Value="{StaticResource GlassPicked}"/>
            <Setter Property="Foreground" Value="#F2F3F4"/>
          </Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <!-- two named options: a segmented control, not a switch -->
    <Style x:Key="Seg" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#9AA0A6"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FontSize" Value="12.5"/><Setter Property="MinWidth" Value="66"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RadioButton">
        <Border x:Name="b" CornerRadius="14" Padding="14,6" Background="Transparent">
          <ContentPresenter HorizontalAlignment="Center"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#ECEEF0"/></Trigger>
          <Trigger Property="IsChecked" Value="True">
            <Setter TargetName="b" Property="Background" Value="{StaticResource YellowPill}"/><Setter Property="Foreground" Value="#17181A"/><Setter Property="FontWeight" Value="SemiBold"/>
          </Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.35"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Toggle" TargetType="ToggleButton">
      <Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ToggleButton">
        <Grid Width="40" Height="22">
          <Border x:Name="t" CornerRadius="11" Background="#26FFFFFF" BorderBrush="{StaticResource GlassRim}" BorderThickness="1"/>
          <Ellipse x:Name="k" Width="16" Height="16" Fill="#C9CED3" HorizontalAlignment="Left" Margin="3,0,0,0">
            <Ellipse.RenderTransform><TranslateTransform X="0"/></Ellipse.RenderTransform>
          </Ellipse>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="IsChecked" Value="True">
            <Setter TargetName="t" Property="Background" Value="#78C6F0"/><Setter TargetName="t" Property="BorderBrush" Value="#78C6F0"/>
            <Setter TargetName="k" Property="Fill" Value="#17181A"/><Setter TargetName="k" Property="Margin" Value="21,0,0,0"/>
          </Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.35"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Glass" TargetType="Border">
      <Setter Property="Background" Value="{StaticResource GlassFill}"/><Setter Property="BorderBrush" Value="{StaticResource GlassRim}"/>
      <Setter Property="BorderThickness" Value="1"/><Setter Property="CornerRadius" Value="16"/>
    </Style>
    <Style x:Key="PageTitle" TargetType="TextBlock">
      <Setter Property="FontSize" Value="24"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="FontFamily" Value="Segoe UI Variable Display, Segoe UI"/>
    </Style>
    <Style x:Key="PageSub" TargetType="TextBlock">
      <Setter Property="FontSize" Value="13.5"/><Setter Property="Foreground" Value="#9AA0A6"/><Setter Property="Margin" Value="0,4,0,0"/><Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
    <Style x:Key="CardTitle" TargetType="TextBlock">
      <Setter Property="FontSize" Value="15"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Margin" Value="0,0,0,6"/>
    </Style>
    <Style x:Key="CardText" TargetType="TextBlock">
      <Setter Property="FontSize" Value="12.5"/><Setter Property="Foreground" Value="#A0A6AD"/><Setter Property="TextWrapping" Value="Wrap"/><Setter Property="LineHeight" Value="18"/>
    </Style>
    <Style x:Key="Section" TargetType="TextBlock">
      <Setter Property="FontSize" Value="11"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Foreground" Value="#8A9097"/>
    </Style>
    <Style x:Key="Hint" TargetType="TextBlock">
      <Setter Property="FontSize" Value="12"/><Setter Property="Foreground" Value="#858B92"/><Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
    <Style x:Key="Mono" TargetType="TextBlock">
      <Setter Property="FontFamily" Value="Cascadia Mono, Consolas"/><Setter Property="FontSize" Value="12"/><Setter Property="Foreground" Value="#B4BAC0"/>
    </Style>
    <Style x:Key="Step" TargetType="RepeatButton">
      <Setter Property="Foreground" Value="#9AA0A6"/><Setter Property="Cursor" Value="Hand"/><Setter Property="Focusable" Value="False"/><Setter Property="FontSize" Value="15"/>
      <Setter Property="Delay" Value="350"/><Setter Property="Interval" Value="45"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RepeatButton">
        <Border x:Name="b" Width="26" Height="26" CornerRadius="13" Background="Transparent">
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" Margin="0,-2,0,0"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#24FFFFFF"/><Setter Property="Foreground" Value="#F2F3F4"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Background" Value="#78C6F0"/><Setter Property="Foreground" Value="#17181A"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <!-- the vibrance row is the slider: the filled part up to the value, a 2 px line at the value -->
    <Style x:Key="RowFill" TargetType="RepeatButton">
      <Setter Property="Focusable" Value="False"/><Setter Property="IsTabStop" Value="False"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RepeatButton">
        <Border Background="{TemplateBinding Background}"/>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="RowSlider" TargetType="Slider">
      <Setter Property="Cursor" Value="SizeWE"/><Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Slider">
        <Track x:Name="PART_Track">
          <Track.DecreaseRepeatButton><RepeatButton Command="Slider.DecreaseLarge" Style="{StaticResource RowFill}" Background="{StaticResource LiquidFill}"/></Track.DecreaseRepeatButton>
          <Track.IncreaseRepeatButton><RepeatButton Command="Slider.IncreaseLarge" Style="{StaticResource RowFill}" Background="Transparent"/></Track.IncreaseRepeatButton>
          <Track.Thumb>
            <Thumb Width="2"><Thumb.Template><ControlTemplate TargetType="Thumb">
              <Rectangle Fill="#78C6F0"><Rectangle.Effect><DropShadowEffect Color="#78C6F0" BlurRadius="10" ShadowDepth="0" Opacity="0.8"/></Rectangle.Effect></Rectangle>
            </ControlTemplate></Thumb.Template></Thumb>
          </Track.Thumb>
        </Track>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <!-- the setup's progress: a glass card the liquid fills, its front a moving wave (WAVEFILL / WAVELINE are drawn in
         code, and moved from code: a storyboard started by the template itself ends the whole process) -->
    <Style x:Key="Liquid" TargetType="ProgressBar">
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ProgressBar">
        <Grid>
          <Border x:Name="PART_Track" CornerRadius="18" Background="{StaticResource GlassFill}" BorderBrush="{StaticResource GlassRim}" BorderThickness="1"/>
          <Grid x:Name="PART_Indicator" HorizontalAlignment="Left">
            <Rectangle Margin="0,0,6,0">
              <Rectangle.Fill><LinearGradientBrush StartPoint="0,0" EndPoint="1,0"><GradientStop Color="#0578C6F0" Offset="0"/><GradientStop Color="#3378C6F0" Offset="1"/></LinearGradientBrush></Rectangle.Fill>
            </Rectangle>
            <Canvas Width="12" HorizontalAlignment="Right" Margin="0,0,-6,0" ClipToBounds="True">
              <Canvas x:Name="Wave">
                <Path Data="WAVEFILL" Fill="#3378C6F0"/>
                <Path Data="WAVELINE" Stroke="#78C6F0" StrokeThickness="2">
                  <Path.Effect><DropShadowEffect Color="#78C6F0" BlurRadius="10" ShadowDepth="0" Opacity="0.85"/></Path.Effect>
                </Path>
              </Canvas>
            </Canvas>
          </Grid>
        </Grid>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <!-- a thin bar: the sidebar's setup badge, the display page's steps -->
    <Style x:Key="Thin" TargetType="ProgressBar">
      <Setter Property="Height" Value="3"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ProgressBar">
        <Grid>
          <Border x:Name="PART_Track" CornerRadius="1.5" Background="#26FFFFFF"/>
          <Border x:Name="PART_Indicator" CornerRadius="1.5" Background="#78C6F0" HorizontalAlignment="Left"/>
        </Grid>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Disclosure" TargetType="Expander">
      <Setter Property="Foreground" Value="#A0A6AD"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Expander">
        <DockPanel>
          <ToggleButton DockPanel.Dock="Top" HorizontalAlignment="Left" Cursor="Hand" FocusVisualStyle="{x:Null}" Foreground="{TemplateBinding Foreground}"
                        Content="{TemplateBinding Header}" IsChecked="{Binding IsExpanded, RelativeSource={RelativeSource TemplatedParent}, Mode=TwoWay}">
            <ToggleButton.Template><ControlTemplate TargetType="ToggleButton">
              <Border x:Name="b" Background="Transparent" CornerRadius="14" Padding="8,4,12,4" Margin="-8,0,0,0">
                <StackPanel Orientation="Horizontal">
                  <Path x:Name="chev" Data="M 0,0 L 4,4 L 0,8" Stroke="{TemplateBinding Foreground}" StrokeThickness="1.5" StrokeStartLineCap="Round" StrokeEndLineCap="Round"
                        Width="8" Height="8" VerticalAlignment="Center" Margin="2,1,8,0" RenderTransformOrigin="0.3,0.5">
                    <Path.RenderTransform><RotateTransform Angle="0"/></Path.RenderTransform>
                  </Path>
                  <ContentPresenter VerticalAlignment="Center"/>
                </StackPanel>
              </Border>
              <ControlTemplate.Triggers>
                <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#14FFFFFF"/><Setter Property="Foreground" Value="#ECEEF0"/></Trigger>
                <Trigger Property="IsChecked" Value="True"><Setter TargetName="chev" Property="RenderTransform"><Setter.Value><RotateTransform Angle="90"/></Setter.Value></Setter></Trigger>
              </ControlTemplate.Triggers>
            </ControlTemplate></ToggleButton.Template>
          </ToggleButton>
          <ContentPresenter x:Name="body" Visibility="Collapsed"/>
        </DockPanel>
        <ControlTemplate.Triggers><Trigger Property="IsExpanded" Value="True"><Setter TargetName="body" Property="Visibility" Value="Visible"/></Trigger></ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <!-- a list the logs page picks from: plain rows, the picked one a glass pill -->
    <Style x:Key="PickList" TargetType="ListBox">
      <Setter Property="Background" Value="Transparent"/><Setter Property="BorderThickness" Value="0"/><Setter Property="Foreground" Value="#ECEEF0"/>
      <Setter Property="ScrollViewer.HorizontalScrollBarVisibility" Value="Disabled"/><Setter Property="FocusVisualStyle" Value="{x:Null}"/>
    </Style>
    <Style TargetType="ListBoxItem">
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/><Setter Property="Cursor" Value="Hand"/><Setter Property="Margin" Value="0,0,0,3"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem">
        <Border x:Name="b" CornerRadius="12" Padding="12,8" Background="Transparent" BorderBrush="Transparent" BorderThickness="1">
          <ContentPresenter/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#12FFFFFF"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="b" Property="Background" Value="{StaticResource GlassFill}"/><Setter TargetName="b" Property="BorderBrush" Value="{StaticResource GlassRim}"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar">
        <Track x:Name="PART_Track" IsDirectionReversed="True">
          <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border Background="#33FFFFFF" CornerRadius="3" Margin="2"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
        </Track>
      </ControlTemplate></Setter.Value></Setter>
      <Style.Triggers>
        <Trigger Property="Orientation" Value="Vertical"><Setter Property="Width" Value="10"/></Trigger>
        <Trigger Property="Orientation" Value="Horizontal">
          <Setter Property="Height" Value="10"/>
          <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar">
            <Track x:Name="PART_Track">
              <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border Background="#33FFFFFF" CornerRadius="3" Margin="2"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
            </Track>
          </ControlTemplate></Setter.Value></Setter>
        </Trigger>
      </Style.Triggers>
    </Style>
  </Window.Resources>

  <Grid Background="#0E0F11" ClipToBounds="True">
    <Grid.RowDefinitions><RowDefinition Height="46"/><RowDefinition/></Grid.RowDefinitions>

    <!-- what the glass sits on: soft glows -->
    <Canvas Grid.RowSpan="2" IsHitTestVisible="False">
      <Ellipse Width="820" Height="600" Canvas.Left="-320" Canvas.Top="-320">
        <Ellipse.Fill><RadialGradientBrush><GradientStop Color="#3878C6F0" Offset="0"/><GradientStop Color="#1478C6F0" Offset="0.45"/><GradientStop Color="#0078C6F0" Offset="1"/></RadialGradientBrush></Ellipse.Fill>
      </Ellipse>
      <Ellipse Width="900" Height="680" Canvas.Left="560" Canvas.Top="260">
        <Ellipse.Fill><RadialGradientBrush><GradientStop Color="#383C7BD6" Offset="0"/><GradientStop Color="#123C7BD6" Offset="0.5"/><GradientStop Color="#003C7BD6" Offset="1"/></RadialGradientBrush></Ellipse.Fill>
      </Ellipse>
      <Ellipse Width="560" Height="460" Canvas.Left="300" Canvas.Top="380">
        <Ellipse.Fill><RadialGradientBrush><GradientStop Color="#1CB4508C" Offset="0"/><GradientStop Color="#00B4508C" Offset="1"/></RadialGradientBrush></Ellipse.Fill>
      </Ellipse>
    </Canvas>

    <Border x:Name="TitleBar" Background="Transparent">
      <Grid>
        <DockPanel LastChildFill="False">
          <StackPanel x:Name="TitleLeft" Orientation="Horizontal" VerticalAlignment="Center" Margin="22,0,0,0" DockPanel.Dock="Left">
            <Border x:Name="TitleMark" Width="9" Height="9" CornerRadius="2" Background="#78C6F0" Margin="0,0,11,0"/>
            <TextBlock x:Name="TitleText" Text="cullewie's progress" FontSize="13.5" FontWeight="SemiBold" VerticalAlignment="Center"/>
          </StackPanel>
          <StackPanel Orientation="Horizontal" DockPanel.Dock="Right" VerticalAlignment="Center" Margin="0,0,8,0">
            <Button x:Name="MinBtn" Style="{StaticResource Flat}" Content="—"/>
            <Button x:Name="CloseBtn" Style="{StaticResource Flat}" Content="✕"/>
          </StackPanel>
        </DockPanel>
        <!-- a brand (brand.json) is drawn here instead of TitleLeft, at computed positions -->
        <Canvas x:Name="BrandCanvas" IsHitTestVisible="False" Visibility="Collapsed"/>
      </Grid>
    </Border>

    <Grid Grid.Row="1">
      <Grid.ColumnDefinitions><ColumnDefinition Width="214"/><ColumnDefinition/></Grid.ColumnDefinitions>

      <!-- the sidebar -->
      <DockPanel Margin="14,4,8,18">
        <StackPanel DockPanel.Dock="Bottom">
          <Border x:Name="SetupBadge" Style="{StaticResource Glass}" CornerRadius="14" Padding="13,10,13,11" Cursor="Hand" Visibility="Collapsed" Margin="0,0,0,10">
            <StackPanel>
              <DockPanel>
                <TextBlock x:Name="SetupBadgePct" DockPanel.Dock="Right" Text="%0" FontFamily="Cascadia Mono, Consolas" FontSize="11.5" Foreground="#78C6F0"/>
                <TextBlock x:Name="SetupBadgeText" Text="Kurulum sürüyor" FontSize="12" Foreground="#E3E6E9"/>
              </DockPanel>
              <ProgressBar x:Name="SetupBadgeBar" Style="{StaticResource Thin}" Minimum="0" Maximum="100" Value="0" Margin="0,8,0,0"/>
            </StackPanel>
          </Border>
          <TextBlock x:Name="VersionText" Text="" FontSize="11" Foreground="#5E646B" Margin="14,0,0,0"/>
        </StackPanel>
        <StackPanel>
          <RadioButton x:Name="NavKurulum" Style="{StaticResource Nav}" Content="Kurulum" Tag="M 9,2.5 V 11 M 5.5,7.8 L 9,11.3 L 12.5,7.8 M 3,12.5 V 15.5 H 15 V 12.5"/>
          <RadioButton x:Name="NavSistem" Style="{StaticResource Nav}" Content="Sistem" Tag="M 2.5,3 H 15.5 V 12 H 2.5 Z M 6.5,15.5 H 11.5 M 9,12 V 15.5"/>
          <RadioButton x:Name="NavEkran" Style="{StaticResource Nav}" Content="Ekran" Tag="M 5.5,9 A 3.5,3.5 0 1 0 12.5,9 A 3.5,3.5 0 1 0 5.5,9 Z M 9,1.5 V 3 M 9,15 V 16.5 M 1.5,9 H 3 M 15,9 H 16.5 M 3.7,3.7 L 4.8,4.8 M 13.2,13.2 L 14.3,14.3 M 3.7,14.3 L 4.8,13.2 M 13.2,4.8 L 14.3,3.7"/>
          <RadioButton x:Name="NavPaketler" Style="{StaticResource Nav}" Content="Paketler" Tag="M 9,1.8 L 15.5,5.3 V 12.7 L 9,16.2 L 2.5,12.7 V 5.3 Z M 2.5,5.3 L 9,8.8 L 15.5,5.3 M 9,8.8 V 16.2"/>
          <RadioButton x:Name="NavKayitlar" Style="{StaticResource Nav}" Content="Kayıtlar" Tag="M 4,2 H 11 L 14.5,5.5 V 16 H 4 Z M 11,2 V 5.5 H 14.5 M 6.5,9 H 12 M 6.5,12 H 12"/>
        </StackPanel>
      </DockPanel>

      <Grid Grid.Column="1">
        <!-- page: Kurulum -->
        <Grid x:Name="PageKurulum" Margin="8,0,26,18">
          <!-- mode -->
          <Grid x:Name="ModeScreen">
            <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
            <StackPanel Margin="2,4,0,10">
              <TextBlock Text="Kurulum" Style="{StaticResource PageTitle}"/>
              <TextBlock Text="Windows 11'i oyun için hazırlar. Birini seç ve Başlat'a bas; gerisi kendiliğinden ilerler." Style="{StaticResource PageSub}"/>
              <TextBlock x:Name="LastRunNote" FontSize="12" Foreground="#7A8087" Margin="0,6,0,0" Visibility="Collapsed"/>
            </StackPanel>
            <UniformGrid Grid.Row="1" Rows="2" Columns="2" Margin="-6,0,-6,8">
              <RadioButton x:Name="ModeAllIn" Style="{StaticResource Card}" IsChecked="True">
                <StackPanel>
                  <TextBlock Text="All-in" Style="{StaticResource CardTitle}"/>
                  <TextBlock Style="{StaticResource CardText}" Text="Sürücüyü DDU ile temizleyip en güncel NVIDIA / AMD sürücüsünü kurar, ekranı ve Windows'u oyun için ayarlar. Microsoft Store ve winget kaldırılır. Windows Update ve Xbox çalışmaz."/>
                </StackPanel>
              </RadioButton>
              <RadioButton x:Name="ModeXbox" Style="{StaticResource Card}">
                <StackPanel>
                  <TextBlock Text="Xbox &amp; Store" Style="{StaticResource CardTitle}"/>
                  <TextBlock Style="{StaticResource CardText}" Text="All-in ile aynı; Microsoft Store, Xbox uygulaması ve Game Pass çalışmaya devam eder. Windows Update yalnızca güvenlik güncellemelerini alır."/>
                </StackPanel>
              </RadioButton>
              <RadioButton x:Name="ModeStore" Style="{StaticResource Card}">
                <StackPanel>
                  <TextBlock Text="Only Store Mode" Style="{StaticResource CardTitle}"/>
                  <TextBlock Style="{StaticResource CardText}" Text="All-in ile aynı; yalnızca Microsoft Store çalışmaya devam eder. Xbox kapalı kalır."/>
                </StackPanel>
              </RadioButton>
              <RadioButton x:Name="ModeVanilla" Style="{StaticResource Card}">
                <StackPanel>
                  <TextBlock Text="Vanilla Mode" Style="{StaticResource CardTitle}"/>
                  <TextBlock Style="{StaticResource CardText}" Text="Yapılan Windows değişikliklerini geri alır: hizmetler, ayarlar, görünüm ve kaldırılan uygulamalar. Ekran kartı sürücüsü kalır."/>
                </StackPanel>
              </RadioButton>
            </UniformGrid>
            <!-- StartBtn comes first so it keeps its width; the note fills what is left and wraps -->
            <Border Grid.Row="2" Style="{StaticResource Glass}" CornerRadius="20" Padding="20,10,10,10">
              <DockPanel LastChildFill="True">
                <Button x:Name="StartBtn" DockPanel.Dock="Right" VerticalAlignment="Center" Margin="20,0,0,0" Style="{StaticResource Primary}" Content="Başlat"/>
                <TextBlock x:Name="ModeNote" VerticalAlignment="Center" TextWrapping="Wrap" FontSize="12.5" Foreground="#B4B9BE"
                           Text="Önce bekleyen Windows güncellemeleri kurulur (gerekirse ek yeniden başlatma). Sonra bilgisayar 3 kez yeniden başlar. Her açılışta bu pencere kaldığı yerden devam eder."/>
              </DockPanel>
            </Border>
          </Grid>

          <!-- progress -->
          <Grid x:Name="ProgressScreen" Visibility="Collapsed">
            <Grid.RowDefinitions><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
            <Grid Margin="0,4,0,14">
              <Grid.ColumnDefinitions><ColumnDefinition Width="280"/><ColumnDefinition Width="18"/><ColumnDefinition/></Grid.ColumnDefinitions>
              <Border Style="{StaticResource Glass}" Padding="16,14,8,6">
                <DockPanel>
                  <DockPanel DockPanel.Dock="Top" Margin="0,0,10,12">
                    <TextBlock x:Name="StepCount" DockPanel.Dock="Right" Text="" FontSize="11" FontFamily="Cascadia Mono, Consolas" Foreground="#8A9097"/>
                    <TextBlock Text="ADIMLAR" Style="{StaticResource Section}"/>
                  </DockPanel>
                  <ScrollViewer VerticalScrollBarVisibility="Auto" Padding="0,0,6,0"><StackPanel x:Name="Steps"/></ScrollViewer>
                </DockPanel>
              </Border>
              <DockPanel Grid.Column="2">
                <StackPanel DockPanel.Dock="Top">
                  <!-- the card is the progress bar; its texts sit on the liquid -->
                  <Grid Height="142">
                    <ProgressBar x:Name="Bar" Style="{StaticResource Liquid}" Minimum="0" Maximum="100" Value="0"/>
                    <DockPanel Margin="24,0,26,0" IsHitTestVisible="False">
                      <TextBlock x:Name="Percent" DockPanel.Dock="Right" Text="%0" FontSize="44" FontWeight="SemiBold" FontFamily="Segoe UI Variable Display, Segoe UI" VerticalAlignment="Center" Margin="16,0,0,0"/>
                      <StackPanel VerticalAlignment="Center">
                        <TextBlock x:Name="ModeTitle" Text="" FontSize="11.5" Foreground="#78C6F0" FontWeight="SemiBold"/>
                        <TextBlock x:Name="Current" Text="Başlatılıyor…" FontSize="21" FontWeight="SemiBold" Margin="0,4,0,6" TextTrimming="CharacterEllipsis"/>
                        <TextBlock x:Name="RestartInfo" FontSize="12" Foreground="#A9AFB5" TextWrapping="Wrap" Text=""/>
                      </StackPanel>
                    </DockPanel>
                  </Grid>
                  <Border x:Name="Banner" Background="#2EE05A4F" BorderBrush="#73E05A4F" BorderThickness="1" CornerRadius="16" Padding="14,10,8,10" Margin="0,12,0,0" Visibility="Collapsed">
                    <DockPanel>
                      <Path DockPanel.Dock="Left" Data="M 3,3 L 11,11 M 11,3 L 3,11" Stroke="#FF7A6E" StrokeThickness="1.8" StrokeStartLineCap="Round" StrokeEndLineCap="Round"
                            Width="14" Height="14" VerticalAlignment="Top" Margin="0,2,10,0"/>
                      <Button x:Name="OpenLogBtn" DockPanel.Dock="Right" Style="{StaticResource Ghost}" Content="Kayıtlarda aç" Foreground="#ECEEF0" VerticalAlignment="Center" Margin="10,0,0,0"/>
                      <TextBlock x:Name="BannerText" Text="" FontSize="12.5" TextWrapping="Wrap" VerticalAlignment="Center" Foreground="#F4DAD7"/>
                    </DockPanel>
                  </Border>
                </StackPanel>
                <Expander x:Name="Details" Style="{StaticResource Disclosure}" Header="Ayrıntılar" IsExpanded="True" Margin="0,14,0,0" FontSize="12.5">
                  <Border Background="#59000000" BorderBrush="#1AFFFFFF" BorderThickness="1" CornerRadius="14" Margin="0,8,0,0" Padding="14,10">
                    <TextBox x:Name="Log" Background="Transparent" BorderThickness="0" Foreground="#B4BAC0" FontFamily="Cascadia Mono, Consolas" FontSize="12"
                             IsReadOnly="True" TextWrapping="NoWrap" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" CaretBrush="Transparent">
                    <TextBox.Resources><SolidColorBrush x:Key="{x:Static SystemColors.ControlBrushKey}" Color="Transparent"/></TextBox.Resources>
                  </TextBox>
                  </Border>
                </Expander>
              </DockPanel>
            </Grid>
            <Border Grid.Row="1" Style="{StaticResource Glass}" CornerRadius="20" Padding="18,8,8,8" MinHeight="40">
              <DockPanel LastChildFill="True">
                <Button x:Name="RestartBtn" DockPanel.Dock="Right" Style="{StaticResource Primary}" Content="Şimdi yeniden başlat" Visibility="Collapsed" Margin="16,0,0,0"/>
                <TextBlock x:Name="LogPath" VerticalAlignment="Center" FontSize="11.5" FontFamily="Cascadia Mono, Consolas" Foreground="#7A8087" Text="" TextTrimming="CharacterEllipsis"/>
              </DockPanel>
            </Border>
          </Grid>

          <!-- done: the last question -->
          <Grid x:Name="DoneScreen" Visibility="Collapsed">
            <Border Style="{StaticResource Glass}" CornerRadius="24" VerticalAlignment="Center" HorizontalAlignment="Center" Width="500" Padding="20,26,20,22" Margin="0,0,0,24">
              <StackPanel>
                <Grid Width="54" Height="54" HorizontalAlignment="Center">
                  <Ellipse Fill="{StaticResource GlassPicked}" Stroke="#78C6F0" StrokeThickness="1.5">
                    <Ellipse.Effect><DropShadowEffect Color="#78C6F0" BlurRadius="22" ShadowDepth="0" Opacity="0.35"/></Ellipse.Effect>
                  </Ellipse>
                  <Path Data="M 2,9 L 7,14 L 16,3.5" Stroke="#78C6F0" StrokeThickness="2.2" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"
                        Width="18" Height="18" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Grid>
                <TextBlock Text="Hazır" FontSize="26" FontWeight="SemiBold" HorizontalAlignment="Center" Margin="0,14,0,4"/>
                <TextBlock x:Name="DoneSub" Text="Kurulum bitti. Son bir ayar kaldı: ekran renklerinin canlılığı." FontSize="13.5" Foreground="#A0A6AD" HorizontalAlignment="Center" TextWrapping="Wrap" TextAlignment="Center"/>
                <StackPanel x:Name="VibrancePanel" Margin="0,24,0,0">
                  <Border Height="42" CornerRadius="21" Background="{StaticResource GlassFill}" BorderBrush="{StaticResource GlassRim}" BorderThickness="1">
                    <Grid x:Name="VibranceRow">
                      <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                      <Grid>
                        <Slider x:Name="Vibrance" Style="{StaticResource RowSlider}" Minimum="50" Maximum="100" Value="50" IsSnapToTickEnabled="True" TickFrequency="1" SmallChange="1" LargeChange="10"/>
                        <TextBlock x:Name="VibranceLabel" Text="Dijital canlılık" Margin="18,0,0,0" VerticalAlignment="Center" Foreground="#E3E6E9" IsHitTestVisible="False"/>
                      </Grid>
                      <Border Grid.Column="1" BorderBrush="#1FFFFFFF" BorderThickness="1,0,0,0" Padding="4,0,8,0">
                        <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                          <RepeatButton x:Name="VibMinus" Style="{StaticResource Step}" Content="−"/>
                          <TextBlock x:Name="VibranceValue" Text="%50" Width="52" TextAlignment="Center" VerticalAlignment="Center" FontFamily="Cascadia Mono, Consolas" FontSize="12.5"/>
                          <RepeatButton x:Name="VibPlus" Style="{StaticResource Step}" Content="+"/>
                        </StackPanel>
                      </Border>
                    </Grid>
                  </Border>
                  <TextBlock x:Name="VibranceHint" Text="50 = sürücünün varsayılanı · 100 = en canlı" FontSize="11.5" Foreground="#7A8087" Margin="18,8,0,0"/>
                </StackPanel>
                <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" Margin="0,22,0,0">
                  <Button x:Name="SkipBtn" Style="{StaticResource Ghost}" Content="Atla, dokunma" Margin="0,0,8,0"/>
                  <Button x:Name="ApplyBtn" Style="{StaticResource Primary}" Content="Uygula"/>
                </StackPanel>
                <TextBlock x:Name="DoneNote" Text="" FontSize="12.5" Foreground="#A0A6AD" HorizontalAlignment="Center" Margin="0,12,0,0" TextWrapping="Wrap" TextAlignment="Center"/>
              </StackPanel>
            </Border>
          </Grid>
        </Grid>

<!--PAGES-->
      </Grid>

      <!-- a short note after an action, over every page -->
      <Border x:Name="Toast" Grid.ColumnSpan="2" VerticalAlignment="Bottom" HorizontalAlignment="Center" Margin="214,0,0,84"
              CornerRadius="17" Background="#F2232529" BorderBrush="{StaticResource GlassRim}" BorderThickness="1" Padding="14,7,16,7" Visibility="Collapsed" IsHitTestVisible="False">
        <StackPanel Orientation="Horizontal">
          <Path x:Name="ToastIcon" Data="M 2,7.5 L 5.5,11 L 12,3.5" Stroke="#78C6F0" StrokeThickness="1.8" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Width="14" Height="14" VerticalAlignment="Center"/>
          <TextBlock x:Name="ToastText" Margin="8,0,0,0" VerticalAlignment="Center"/>
        </StackPanel>
      </Border>
    </Grid>
  </Grid>
</Window>
'@

# the liquid's front: a wave 36 high, repeated far enough for the card (it moves up one wave and starts again)
$waveLine = 'M 6,0'
for ($y = 0; $y -lt 504; $y += 36) { $waveLine += [string]::Format($inv, ' Q 11,{0} 6,{1} Q 1,{2} 6,{3}', $y + 9, $y + 18, $y + 27, $y + 36) }
$xaml = $xaml.Replace('WAVEFILL', 'M 0,0 L ' + $waveLine.Substring(2) + ' L 0,504 Z').Replace('WAVELINE', $waveLine)
$xaml = $xaml.Replace('<!--PAGES-->', ($script:PageXaml.Values -join "`n"))
$win = [Windows.Markup.XamlReader]::Parse($xaml)
# every named element, by its name (names inside templates are not found and are left out)
$ui = @{}
foreach ($m in [regex]::Matches($xaml, 'x:Name="([A-Za-z][A-Za-z0-9_]*)"')) {
    $n = $m.Groups[1].Value
    if (-not $ui.ContainsKey($n)) { $el = $win.FindName($n); if ($el) { $ui[$n] = $el } }
}

# ---------- shared ----------
$conv = [Windows.Media.BrushConverter]::new()
function Br([string]$c) { [Windows.Media.Brush]$conv.ConvertFrom($c) }
function Th([double]$l, [double]$t, [double]$r, [double]$b) { New-Object Windows.Thickness $l, $t, $r, $b }
$brush = @{ Wait = Br '#6E747B'; Run = Br '#F2F3F4'; Pass = Br '#E3E6E9'; Fail = Br '#E05A4F'; Text = Br '#ECEEF0'; Dim = Br '#9AA0A6' }
# step labels: waiting dim, running bright, done quieter than running, failed red
$rowBrush = @{ Wait = Br '#6E747B'; Run = Br '#F2F3F4'; Pass = Br '#A9AFB5'; Fail = Br '#E05A4F' }
$script:yellow = Br '#78C6F0'; $script:red = Br '#E05A4F'
$yellow = $script:yellow
$mono = New-Object Windows.Media.FontFamily 'Cascadia Mono, Consolas'
# runs $Do once, a moment later: a page shows "Okunuyor…" first, then reads (the window would stay blank otherwise)
function Invoke-Later([scriptblock]$Do, [int]$Ms = 40) {
    $t = New-Object Windows.Threading.DispatcherTimer
    $t.Interval = [TimeSpan]::FromMilliseconds($Ms); $t.Tag = $Do
    $t.Add_Tick({ param($s, $e) $s.Stop(); try { & $s.Tag } catch { } })
    $t.Start()
}
# the mark in front of a step: an empty ring (waiting), a turning arc (running), a check (done), a cross (failed)
function New-StepIcon([string]$State) {
    $p = New-Object Windows.Shapes.Path
    $p.StrokeThickness = 1.8; $p.StrokeStartLineCap = 'Round'; $p.StrokeEndLineCap = 'Round'; $p.Width = 14; $p.Height = 14
    switch ($State) {
        { $_ -in 'Pass', 'done' } { $p.Data = [Windows.Media.Geometry]::Parse('M 2,7.5 L 5.5,11 L 12,3.5'); $p.Stroke = $yellow }
        { $_ -in 'Fail', 'fail' } { $p.Data = [Windows.Media.Geometry]::Parse('M 3,3 L 11,11 M 11,3 L 3,11'); $p.Stroke = $script:red }
        { $_ -in 'Run', 'active' } {
            $p.Data = [Windows.Media.Geometry]::Parse('M 7,1.5 A 5.5,5.5 0 1 1 1.5,7'); $p.Stroke = $yellow
            $rt = New-Object Windows.Media.RotateTransform 0, 7, 7; $p.RenderTransform = $rt
            $a = New-Object Windows.Media.Animation.DoubleAnimation 0.0, 360.0, ([Windows.Duration][TimeSpan]::FromSeconds(0.9))
            $a.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
            $rt.BeginAnimation([Windows.Media.RotateTransform]::AngleProperty, $a)
        }
        { $_ -in 'Info' } { $p.Data = New-Object Windows.Media.EllipseGeometry (New-Object Windows.Point 7.0, 7.0), 2.0, 2.0; $p.Fill = Br '#8A9097'; $p.StrokeThickness = 0 }
        default { $p.Data = New-Object Windows.Media.EllipseGeometry (New-Object Windows.Point 7.0, 7.0), 5.5, 5.5; $p.Stroke = Br '#4A5057'; $p.StrokeThickness = 1.5 }
    }
    $p
}
# a small status pill: ok (green), warn (yellow), fail (red), run (yellow, brighter), info / part (grey)
function New-Chip([string]$Text, [string]$Kind = 'info') {
    $colors = @{ ok = @('#1F6FD08A', '#8FE0A8'); warn = @('#2478C6F0', '#B1DCF1'); run = @('#3378C6F0', '#B6E0F7'); fail = @('#29E05A4F', '#FF8F84'); info = @('#14FFFFFF', '#B4B9BE'); part = @('#14FFFFFF', '#B4B9BE') }
    $c = if ($colors.ContainsKey($Kind)) { $colors[$Kind] } else { $colors.info }
    $b = New-Object Windows.Controls.Border
    $b.CornerRadius = New-Object Windows.CornerRadius 10; $b.Padding = Th 9 2 9 3; $b.Background = Br $c[0]; $b.VerticalAlignment = 'Center'
    $t = New-Object Windows.Controls.TextBlock; $t.Text = $Text; $t.FontSize = 11.5; $t.Foreground = Br $c[1]
    $b.Child = $t
    $b
}
function Show-Toast([string]$Text, [switch]$Bad) {
    $ui.ToastText.Text = $Text
    $ui.ToastIcon.Data = [Windows.Media.Geometry]::Parse($(if ($Bad) { 'M 3,3 L 11,11 M 11,3 L 3,11' } else { 'M 2,7.5 L 5.5,11 L 12,3.5' }))
    $ui.ToastIcon.Stroke = if ($Bad) { $script:red } else { $yellow }
    $ui.Toast.Visibility = 'Visible'
    $a = New-Object Windows.Media.Animation.DoubleAnimation 0.0, 1.0, ([Windows.Duration][TimeSpan]::FromMilliseconds(180))
    $ui.Toast.BeginAnimation([Windows.UIElement]::OpacityProperty, $a)
    if ($script:ToastTimer) { $script:ToastTimer.Stop() }
    $script:ToastTimer = New-Object Windows.Threading.DispatcherTimer; $script:ToastTimer.Interval = [TimeSpan]::FromMilliseconds(3000)
    $script:ToastTimer.Add_Tick({ $script:ToastTimer.Stop(); $ui.Toast.Visibility = 'Collapsed' }); $script:ToastTimer.Start()
}
# a running setup owns the PC: the pages that change something wait for it
function Test-SetupBusy { [bool]($script:Worker -and -not $script:Worker.HasExited) }
function Open-Folder([string]$Path) { if ($Path -and (Test-Path -LiteralPath $Path)) { Start-Process explorer.exe "`"$Path`"" } }

# ---------- pages ----------
$script:Entered = @{}
function Show-Page([string]$Name) {
    if ($script:Pages -notcontains $Name) { $Name = 'Kurulum' }
    foreach ($p in $script:Pages) { $ui["Page$p"].Visibility = if ($p -eq $Name) { 'Visible' } else { 'Collapsed' } }
    $script:CurrentPage = $Name
    if (-not $ui["Nav$Name"].IsChecked) { $script:Navigating = $true; $ui["Nav$Name"].IsChecked = $true; $script:Navigating = $false }
    $first = -not $script:Entered.ContainsKey($Name); $script:Entered[$Name] = $true
    $enter = Get-Command "Enter-$Name" -ErrorAction SilentlyContinue
    if ($enter) { try { & $enter -First:$first } catch { } }
}
foreach ($p in $script:Pages) {
    $ui["Nav$p"].Tag = [Windows.Media.Geometry]::Parse([string]$ui["Nav$p"].Tag)
    $ui["Nav$p"].Add_Checked({ param($s, $e) if (-not $script:Navigating) { Show-Page ($s.Name.Substring(3)) } })
}

# ---------- window frame ----------
# the liquid and the vibrance fill stay inside their rounded cards
$ui.Bar.Add_SizeChanged({ param($s, $e) $s.Clip = New-Object Windows.Media.RectangleGeometry (New-Object Windows.Rect 0, 0, $s.ActualWidth, $s.ActualHeight), 18, 18 })
$ui.VibranceRow.Add_SizeChanged({ param($s, $e) $s.Clip = New-Object Windows.Media.RectangleGeometry (New-Object Windows.Rect 0, 0, $s.ActualWidth, $s.ActualHeight), 20, 20 })
# the wave moves up one wave and starts again, for as long as the window is open
try {
    [void]$ui.Bar.ApplyTemplate()
    $waveMove = New-Object Windows.Media.TranslateTransform
    $ui.Bar.Template.FindName('Wave', $ui.Bar).RenderTransform = $waveMove
    $waveAnim = New-Object Windows.Media.Animation.DoubleAnimation 0.0, -36.0, ([Windows.Duration][TimeSpan]::FromSeconds(1.6))
    $waveAnim.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
    $waveMove.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, $waveAnim)
}
catch { }
# dark title area and rounded corners (Windows 11)
$win.Add_SourceInitialized({
    try {
        $h = (New-Object Windows.Interop.WindowInteropHelper $win).Handle
        $v = 1; [void][Cullewie.Shell]::DwmSetWindowAttribute($h, 20, [ref]$v, 4)
        $v = 2; [void][Cullewie.Shell]::DwmSetWindowAttribute($h, 33, [ref]$v, 4)
    }
    catch { }
})

$brandFile = Join-Path $work 'brand.json'
$script:Brand = Read-Brand $brandFile
# the icon (title bar, taskbar, Alt+Tab), drawn here, no file needed: the yellow square on anthracite, or the brand's logo
# on its background square (favicon proportions: logo 3/4 of the square, 1/8 margin, corner radius 96/512)
function New-AppIcon([int]$Size) {
    $iconVisual = New-Object Windows.Media.DrawingVisual
    $dc = $iconVisual.RenderOpen()
    $k = $Size / 64.0
    if ($script:Brand) {
        $iconBg = Br $script:Brand.IconBackground
        $dc.DrawRoundedRectangle($iconBg, $null, (New-Object Windows.Rect 0, 0, $Size, $Size), ($Size * 96 / 512), ($Size * 96 / 512))
        foreach ($part in $script:Brand.Logo) {
            $geo = [Windows.Media.Geometry]::Parse($part.Path).Clone()
            $tg = New-Object Windows.Media.TransformGroup
            $tg.Children.Add((New-Object Windows.Media.ScaleTransform ($Size * 0.75 / $script:Brand.ViewBox), ($Size * 0.75 / $script:Brand.ViewBox)))
            $tg.Children.Add((New-Object Windows.Media.TranslateTransform ($Size / 8), ($Size / 8)))
            $geo.Transform = $tg
            $dc.DrawGeometry($(if ($part.Fill -eq 'background') { $iconBg } else { Br $part.Fill }), $null, $geo)
        }
    }
    else {
        $dc.DrawRoundedRectangle((Br '#2F3337'), $null, (New-Object Windows.Rect 0, 0, $Size, $Size), (14 * $k), (14 * $k))
        $dc.DrawRoundedRectangle($yellow, $null, (New-Object Windows.Rect (16 * $k), (16 * $k), (32 * $k), (32 * $k)), (7 * $k), (7 * $k))
    }
    $dc.Close()
    $bmp = New-Object Windows.Media.Imaging.RenderTargetBitmap($Size, $Size, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
    $bmp.Render($iconVisual)
    $bmp
}
try { $win.Icon = New-AppIcon 64 } catch { }
# the progress also shows on the taskbar button: green while it runs, red when a step fails
$win.TaskbarItemInfo = New-Object Windows.Shell.TaskbarItemInfo
# the brand in the title bar, drawn at the positions Get-BrandLayout computes (the title as shapes from its exact baseline)
function Set-Brand($Brand) {
    $L = Get-BrandLayout $Brand 46
    $tileBrush = Br $Brand.IconBackground
    $square = New-Object Windows.Shapes.Rectangle
    $square.Width = $L.Tile; $square.Height = $L.Tile; $square.RadiusX = $L.Radius; $square.RadiusY = $L.Radius; $square.Fill = $tileBrush
    [Windows.Controls.Canvas]::SetLeft($square, $L.TileLeft); [Windows.Controls.Canvas]::SetTop($square, $L.TileTop)
    [void]$ui.BrandCanvas.Children.Add($square)
    foreach ($part in $Brand.Logo) {
        $shape = New-Object Windows.Shapes.Path
        $shape.Data = [Windows.Media.Geometry]::Parse($part.Path)
        $shape.Fill = if ($part.Fill -eq 'background') { $tileBrush } else { Br $part.Fill }
        $tg = New-Object Windows.Media.TransformGroup
        $tg.Children.Add((New-Object Windows.Media.ScaleTransform $L.Scale, $L.Scale))
        $tg.Children.Add((New-Object Windows.Media.TranslateTransform $L.LogoLeft, $L.LogoTop))
        $shape.RenderTransform = $tg
        [void]$ui.BrandCanvas.Children.Add($shape)
    }
    $face = New-Object Windows.Media.Typeface((New-Object Windows.Media.FontFamily $Brand.Font), [Windows.FontStyles]::Normal, $L.Weight, [Windows.FontStretches]::Normal)
    $ft = New-Object Windows.Media.FormattedText($Brand.Title, [Globalization.CultureInfo]::CurrentUICulture, [Windows.FlowDirection]::LeftToRight, $face, $L.FontSize, $brush.Text)
    $text = New-Object Windows.Shapes.Path
    $text.Data = $ft.BuildGeometry((New-Object Windows.Point $L.TextLeft, ($L.BaselineY - $ft.Baseline)))
    $text.Fill = $brush.Text
    [void]$ui.BrandCanvas.Children.Add($text)
    $ui.TitleLeft.Visibility = 'Collapsed'; $ui.BrandCanvas.Visibility = 'Visible'
    $win.Title = $Brand.Title
}
if ($script:Brand) { try { Set-Brand $script:Brand } catch { $ui.TitleLeft.Visibility = 'Visible'; $ui.BrandCanvas.Visibility = 'Collapsed' } }
# the release this window runs from (Releases\<id>), shown under the sidebar
$releaseLeaf = Split-Path $PSScriptRoot -Leaf
$script:InRelease = (Split-Path (Split-Path $PSScriptRoot -Parent) -Leaf) -eq 'Releases'
$ui.VersionText.Text = if ($script:InRelease) { "Sürüm $releaseLeaf" } else { 'Geliştirme kopyası' }

# the Start menu entry (cullewie), always for this release: it opens the Sistem page and asks for administrator rights
# (the toolkit's folder is readable only by administrators). Only from an installed release, never from a test copy
function Install-AppShortcut {
    if (-not $script:InRelease -or $Snapshot) { return }
    try {
        $iconDir = Join-Path $env:ProgramFiles 'cullewie'
        New-Item -ItemType Directory -Force -Path $iconDir | Out-Null
        $ico = Join-Path $iconDir 'cullewie.ico'
        # an .ico holding one 256 px PNG (Windows reads PNG frames in .ico files)
        $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
        $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create((New-AppIcon 256)))
        $ms = New-Object IO.MemoryStream; $enc.Save($ms); $png = $ms.ToArray()
        $head = New-Object byte[] 22
        $head[2] = 1; $head[4] = 1; $head[10] = 1; $head[12] = 32
        [BitConverter]::GetBytes([int]$png.Length).CopyTo($head, 14); [BitConverter]::GetBytes([int]22).CopyTo($head, 18)
        [IO.File]::WriteAllBytes($ico, [byte[]]($head + $png))
        $lnk = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\cullewie.lnk'
        $shell = New-Object -ComObject WScript.Shell
        $s = $shell.CreateShortcut($lnk)
        $s.TargetPath = $ps
        $s.Arguments = "-NoLogo -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`" -Page Sistem"
        $s.IconLocation = "$ico,0"; $s.Description = 'cullewie'; $s.WindowStyle = 7
        $s.Save()
        # "Run as administrator" (the shell link's SLDF_RUNAS_USER flag)
        $bytes = [IO.File]::ReadAllBytes($lnk); $bytes[0x15] = $bytes[0x15] -bor 0x20; [IO.File]::WriteAllBytes($lnk, $bytes)
    }
    catch { }
}

# ---------- page: Kurulum ----------
$script:Mode = 'full'; $script:Apps = 'off'; $script:Gpu = Get-Gpu
# an extra setup script waits for the end (another tool left it): its row shows from the start
$afterFile = Join-Path $work 'after-setup.ps1'
$script:AfterExpected = Test-Path -LiteralPath $afterFile
$script:AfterSetupRun = $false
$script:Expected = @(); $script:StartedAt = [datetime]::MinValue; $script:LastLogLen = -1; $script:Finished = $false

function Show-Screen([string]$Name) { foreach ($s in 'ModeScreen', 'ProgressScreen', 'DoneScreen') { $ui[$s].Visibility = if ($s -eq $Name) { 'Visible' } else { 'Collapsed' } } }
# the rows stay and only what changed is redrawn (the list is read again every 0.8 s; a rebuilt row would restart its arc)
$script:RowCache = New-Object Collections.ArrayList
function Set-Rows($Rows) {
    $Rows = @($Rows)
    $same = $script:RowCache.Count -eq $Rows.Count
    if ($same) { for ($i = 0; $i -lt $Rows.Count; $i++) { if ($script:RowCache[$i].Label -ne $Rows[$i].Label) { $same = $false; break } } }
    if (-not $same) {
        $ui.Steps.Children.Clear(); $script:RowCache.Clear()
        foreach ($r in $Rows) {
            $dp = New-Object Windows.Controls.DockPanel; $dp.Margin = Th 0 0 0 11
            $h = New-Object Windows.Controls.Grid; $h.Width = 26; $h.HorizontalAlignment = 'Left'; $h.VerticalAlignment = 'Center'
            $l = New-Object Windows.Controls.TextBlock; $l.Text = $r.Label; $l.TextTrimming = 'CharacterEllipsis'; $l.VerticalAlignment = 'Center'; $l.ToolTip = $r.Label
            [Windows.Controls.DockPanel]::SetDock($h, 'Left')
            [void]$dp.Children.Add($h); [void]$dp.Children.Add($l); [void]$ui.Steps.Children.Add($dp)
            [void]$script:RowCache.Add(@{ Label = $r.Label; State = ''; Host = $h; Text = $l; Row = $dp })
        }
    }
    $ui.StepCount.Text = "$(@($Rows | Where-Object { $_.State -in 'Pass', 'Fail' }).Count) / $($Rows.Count)"
    for ($i = 0; $i -lt $Rows.Count; $i++) {
        $c = $script:RowCache[$i]; $st = $Rows[$i].State
        if ($c.State -eq $st) { continue }
        $c.State = $st
        $c.Host.Children.Clear(); [void]$c.Host.Children.Add((New-StepIcon $st))
        $c.Text.Foreground = $rowBrush[$st]
        $c.Text.FontWeight = if ($st -eq 'Run') { [Windows.FontWeights]::SemiBold } else { [Windows.FontWeights]::Normal }
        if ($st -eq 'Run') { $c.Row.BringIntoView() }
    }
}
# the liquid rises smoothly to the new value; the sidebar's badge and the taskbar button follow it
function Set-Progress([int]$Pct) {
    $a = New-Object Windows.Media.Animation.DoubleAnimation ([double]$Pct), ([Windows.Duration][TimeSpan]::FromMilliseconds(600))
    $a.EasingFunction = New-Object Windows.Media.Animation.CubicEase
    $ui.Bar.BeginAnimation([Windows.Controls.Primitives.RangeBase]::ValueProperty, $a)
    $ui.Percent.Text = "%$Pct"
    $ui.SetupBadgeBar.Value = $Pct; $ui.SetupBadgePct.Text = "%$Pct"
    $win.TaskbarItemInfo.ProgressValue = $Pct / 100
}
function Show-Banner([string]$Text) { $ui.BannerText.Text = $Text; $ui.Banner.Visibility = 'Visible'; $win.TaskbarItemInfo.ProgressState = 'Error' }
# the run name (folder suffix) tells the mode and the Store/Xbox level after a restart
function Set-ModeFromRun([string]$Run) {
    $leaf = Split-Path $Run -Leaf
    if ($leaf -match '-vanilla$') { $script:Mode = 'vanilla'; $script:Apps = 'off' }
    elseif ($leaf -match '-full-(off|store|xbox)$') { $script:Mode = 'full'; $script:Apps = $Matches[1] }
    $script:Expected = @(Get-ExpectedSteps $script:Mode $script:Apps $script:Gpu -After:$script:AfterExpected)
    $ui.ModeTitle.Text = $modeNames["$($script:Mode)$(if ($script:Mode -eq 'full') { '-' + $script:Apps })"]
}
function Update-Progress {
    $state = Get-RunState -Root $script:LogRoot -StatusPath $statusPath
    $workerDone = (-not $script:Worker) -or $script:Worker.HasExited
    $run = $state.Run
    if ($run -and $script:StartedAt -ne [datetime]::MinValue -and (Get-Item -LiteralPath $run).CreationTime -lt $script:StartedAt.AddSeconds(-5)) { $run = $null }
    $ui.SetupBadge.Visibility = if ($workerDone) { 'Collapsed' } else { 'Visible' }
    if (-not $run) {
        if ($workerDone -and $script:Worker) {
            $ui.Current.Text = 'Kurulum başlamadı'
            Show-Banner $(if ($state.Status) { ConvertTo-TurkishStatus $state.Status } else { 'Kurulum hiç başlamadı. Pencereyi kapatıp yeniden dene.' })
            $script:Timer.Stop()
        }
        return
    }
    $script:CurrentRun = $run
    if (-not $script:Expected.Count) { Set-ModeFromRun $run }
    $ui.LogPath.Text = 'Kayıt: ' + $run
    $rows = @(Get-StepRows -Expected $script:Expected -Lines $state.Lines -Running $state.Running)
    Set-Rows $rows
    $done = @($rows | Where-Object { $_.State -in 'Pass', 'Fail' }).Count
    $pct = if ($rows.Count) { [int](100 * $done / $rows.Count) } else { 0 }
    if ($pct -ne $script:LastPct) { $script:LastPct = $pct; Set-Progress $pct }
    if ($win.TaskbarItemInfo.ProgressState -ne 'Error') { $win.TaskbarItemInfo.ProgressState = 'Normal' }
    $running = $rows | Where-Object State -eq 'Run' | Select-Object -First 1
    if ($running) { $ui.Current.Text = $running.Label; $ui.SetupBadgeText.Text = $running.Label }
    # an update restart is extra (only when Windows has updates waiting); the 3 counted are the setup's own
    $restarts = @($state.Lines | Where-Object { $n = ($_ -split "`t")[1]; $n -like 'Restart*' -and $n -ne 'Restart (updates)' }).Count
    if ($script:Mode -eq 'full') { $ui.RestartInfo.Text = "Yeniden başlatma $restarts / 3 · bilgisayar açılınca bu pencere kendiliğinden açılır." }
    $fails = @($rows | Where-Object State -eq 'Fail')
    if ($fails.Count) { Show-Banner ("Hata veren adım: " + (($fails | ForEach-Object Label) -join ', ') + '. Kurulum devam edebiliyorsa devam ediyor; ayrıntılar kayıtta.') }
    if ($state.RunningLog) {
        $len = (Get-Item -LiteralPath $state.RunningLog -ErrorAction SilentlyContinue).Length
        if ($len -ne $script:LastLogLen) {
            $script:LastLogLen = $len
            $ui.Log.Text = Read-Tail $state.RunningLog 400
            $ui.Log.CaretIndex = $ui.Log.Text.Length; $ui.Log.ScrollToEnd()
        }
    }
    $last = if (@($state.Lines).Count) { (@($state.Lines)[-1] -split "`t")[1] } else { '' }
    if ($last -like 'Restart*') { $ui.Current.Text = if ($last -eq 'Restart (final)') { 'Bitti · bilgisayar yeniden başlıyor…' } else { 'Bilgisayar yeniden başlıyor…' } }
    if ($workerDone -and $script:Worker -and -not $script:Finished) {
        $script:Finished = $true
        # the extra setup after the last restart is over: the Done screen (vibrance, cleanup, restart) comes now
        if ($script:AfterSetupRun) { $script:Timer.Stop(); try { Write-TestStep 'Ready' 'INFO' } catch { }; Show-Done; return }
        if ($script:Mode -eq 'vanilla' -and -not $fails.Count -and $last -notlike 'Setup stopped*') {
            $ui.Current.Text = 'Kurulum bitti'; Set-Progress 100
            $ui.RestartInfo.Text = 'Bilgisayar 30 saniye içinde kendiliğinden yeniden başlar. Uygulamalar oturum açınca kurulur.'
            $ui.RestartBtn.Visibility = 'Visible'
        }
        elseif ($last -notlike 'Restart*') {
            $ui.Current.Text = 'Kurulum durdu'
            Show-Banner $(if ($state.Status) { ConvertTo-TurkishStatus $state.Status } else { 'Kurulum bir hatayla durdu. Ayrıntılar kayıtta.' })
        }
    }
}
function Start-Worker([string[]]$Arguments) {
    $launcher = Join-Path $PSScriptRoot 'Launcher.ps1'
    Remove-Item -LiteralPath $statusPath -Force -ErrorAction SilentlyContinue
    $script:Worker = Start-Process -FilePath $ps -ArgumentList (@('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$launcher`"") + $Arguments) -WindowStyle Hidden -PassThru
}
function Show-Done {
    $script:DoneShown = $true
    Show-Page 'Kurulum'; Show-Screen 'DoneScreen'
    $ui.SetupBadge.Visibility = 'Collapsed'
    $win.TaskbarItemInfo.ProgressState = 'None'
    if ($script:Gpu -eq 'amd') {
        $ui.VibranceLabel.Text = 'Renk doygunluğu'; $ui.Vibrance.Minimum = 100; $ui.Vibrance.Maximum = 200; $ui.Vibrance.Value = 100
        $ui.VibranceHint.Text = '100 = sürücünün varsayılanı · 200 = en canlı'
    }
    elseif ($script:Gpu -ne 'nvidia') {
        $ui.VibrancePanel.Visibility = 'Collapsed'; $ui.SkipBtn.Visibility = 'Collapsed'; $ui.ApplyBtn.Content = 'Kapat'
        $ui.DoneSub.Text = 'Kurulum bitti. Bilgisayar kullanıma hazır.'
    }
    $ui.VibranceValue.Text = '%' + [int]$ui.Vibrance.Value
    Install-AppShortcut
}
# the mode screen tells when the last setup ran
function Enter-Kurulum([switch]$First) {
    if (-not $First -or $ui.ModeScreen.Visibility -ne 'Visible') { return }
    $last = @(Get-Runs) | Select-Object -First 1
    if ($last) {
        $ui.LastRunNote.Text = "Son kurulum: $(Format-When $last.Start) · $($last.Mode) · $($last.Result)"
        $ui.LastRunNote.Visibility = 'Visible'
    }
}

$ui.ModeVanilla.Add_Checked({ $ui.ModeNote.Text = 'Bitince bilgisayar bir kez kendiliğinden yeniden başlar; uygulamalar oturum açınca kurulur.' })
foreach ($rb in 'ModeAllIn', 'ModeXbox', 'ModeStore') { $ui[$rb].Add_Checked({ $ui.ModeNote.Text = 'Önce bekleyen Windows güncellemeleri kurulur (gerekirse ek yeniden başlatma). Sonra bilgisayar 3 kez yeniden başlar. Her açılışta bu pencere kaldığı yerden devam eder.' }) }
$ui.StartBtn.Add_Click({
    if ($ui.ModeVanilla.IsChecked) { $script:Mode = 'vanilla'; $script:Apps = 'off' }
    else { $script:Mode = 'full'; $script:Apps = if ($ui.ModeXbox.IsChecked) { 'xbox' } elseif ($ui.ModeStore.IsChecked) { 'store' } else { 'off' } }
    $script:Expected = @(Get-ExpectedSteps $script:Mode $script:Apps $script:Gpu -After:$script:AfterExpected)
    $ui.ModeTitle.Text = $modeNames["$($script:Mode)$(if ($script:Mode -eq 'full') { '-' + $script:Apps })"]
    Set-Rows @(Get-StepRows -Expected $script:Expected -Lines @() -Running '')
    $ui.RestartInfo.Text = if ($script:Mode -eq 'full') { 'Yeniden başlatma 0 / 3 · bilgisayar açılınca bu pencere kendiliğinden açılır.' } else { '' }
    Show-Screen 'ProgressScreen'
    $script:StartedAt = Get-Date
    Start-Worker @('-Mode', $script:Mode, '-Apps', $script:Apps, '-Ui')
    $ui.SetupBadge.Visibility = 'Visible'
    $script:Timer.Start()
})
# the failed run, opened on the Kayıtlar page
$ui.OpenLogBtn.Add_Click({ $script:OpenRun = $script:CurrentRun; Show-Page 'Kayitlar' })
$ui.SetupBadge.Add_MouseLeftButtonUp({ Show-Page 'Kurulum' })
$ui.RestartBtn.Add_Click({ shutdown -r -t 5 })
$ui.Vibrance.Add_ValueChanged({ $ui.VibranceValue.Text = '%' + [int]$ui.Vibrance.Value })
$ui.VibMinus.Add_Click({ $ui.Vibrance.Value = [math]::Max($ui.Vibrance.Minimum, $ui.Vibrance.Value - 1) })
$ui.VibPlus.Add_Click({ $ui.Vibrance.Value = [math]::Min($ui.Vibrance.Maximum, $ui.Vibrance.Value + 1) })
# the whole row drags (not only its 2 px line); the wheel and the arrow keys move it one step
function Set-VibranceFromMouse($e) {
    $s = $ui.Vibrance; $w = $s.ActualWidth
    if ($w -le 0) { return }
    $t = [math]::Max(0.0, [math]::Min(1.0, $e.GetPosition($s).X / $w))
    $s.Value = [math]::Round([double]$s.Minimum + $t * ([double]$s.Maximum - [double]$s.Minimum))
}
$ui.Vibrance.Add_PreviewMouseLeftButtonDown({ param($s, $e) [void]$s.Focus(); [void]$s.CaptureMouse(); Set-VibranceFromMouse $e; $e.Handled = $true })
$ui.Vibrance.Add_PreviewMouseMove({ param($s, $e) if ($s.IsMouseCaptured) { Set-VibranceFromMouse $e } })
$ui.Vibrance.Add_PreviewMouseLeftButtonUp({ param($s, $e) if ($s.IsMouseCaptured) { $s.ReleaseMouseCapture() } })
$ui.Vibrance.Add_PreviewMouseWheel({ param($s, $e) $s.Value = [math]::Max([double]$s.Minimum, [math]::Min([double]$s.Maximum, $s.Value + [math]::Sign($e.Delta))); $e.Handled = $true })
# the end: disk cleanup once, then Cleanup.ps1 restarts Windows itself (closing this window does not stop it)
function Start-Cleanup([string]$Before = '') {
    if ($script:CleanupStarted) { return }
    $script:CleanupStarted = $true
    # the brand was for this run only
    Remove-Item -LiteralPath $brandFile -Force -ErrorAction SilentlyContinue
    $ui.ApplyBtn.IsEnabled = $false; $ui.SkipBtn.IsEnabled = $false
    $ui.DoneNote.Foreground = $brush.Dim; $ui.DoneNote.Text = ($Before + 'Disk temizleniyor… Birkaç dakika sürebilir, bitince bilgisayar yeniden başlar.').Trim()
    $script:CleanupResult = Join-Path $env:TEMP ('cullewie-cleanup-' + [guid]::NewGuid().ToString('N') + '.txt')
    $cleanup = Join-Path $PSScriptRoot 'Scripts\Windows\Cleanup.ps1'
    $script:Cleaner = Start-Process -FilePath $ps -ArgumentList @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$cleanup`"", '-ResultPath', "`"$($script:CleanupResult)`"", '-Restart') -WindowStyle Hidden -PassThru
    $script:CleanupBefore = $Before
    $script:CleanupTimer.Start()
}
$script:CleanupTimer = New-Object Windows.Threading.DispatcherTimer
$script:CleanupTimer.Interval = [TimeSpan]::FromMilliseconds(500)
$script:CleanupTimer.Add_Tick({
    if (-not $script:Cleaner.HasExited) { return }
    $script:CleanupTimer.Stop()
    $freed = 0L
    try { $freed = [int64](((Get-Content -LiteralPath $script:CleanupResult -Raw) -replace '^freed=', '').Trim()) } catch { }
    $text = if ($freed -ge 1GB) { ([double]$freed / 1GB).ToString('0.0', $tr) + ' GB' } else { [string][int][math]::Round([math]::Max(0, $freed) / 1MB) + ' MB' }
    $ui.DoneNote.Foreground = $brush.Pass
    $ui.DoneNote.Text = ($script:CleanupBefore + "Disk temizlendi: $text yer açıldı. Bilgisayar 10 saniye içinde yeniden başlıyor.").Trim()
})
# closing the window on the Done screen is the same as skipping (never for -Snapshot: it once restarted the PC from a test)
$win.Add_Closing({ if (-not $Snapshot -and $script:DoneShown) { Start-Cleanup } })
$ui.SkipBtn.Add_Click({ Start-Cleanup 'Renk ayarına dokunulmadı. ' })
$ui.ApplyBtn.Add_Click({
    if ($ui.VibrancePanel.Visibility -ne 'Visible') { Start-Cleanup; return }
    $ui.ApplyBtn.IsEnabled = $false; $ui.SkipBtn.IsEnabled = $false
    $ui.DoneNote.Foreground = $brush.Dim; $ui.DoneNote.Text = 'Uygulanıyor…'
    $display = Join-Path $PSScriptRoot 'Scripts\GPU\Display-Options.ps1'
    $script:Applier = Start-Process -FilePath $ps -ArgumentList @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$display`"", '-Scaling', 'no', '-Level', [string][int]$ui.Vibrance.Value) -WindowStyle Hidden -PassThru
    $script:ApplyTimer.Start()
})
$script:ApplyTimer = New-Object Windows.Threading.DispatcherTimer
$script:ApplyTimer.Interval = [TimeSpan]::FromMilliseconds(500)
$script:ApplyTimer.Add_Tick({
    if (-not $script:Applier.HasExited) { return }
    $script:ApplyTimer.Stop()
    if ($script:Applier.ExitCode -eq 0) { Start-Cleanup "$($ui.VibranceLabel.Text) $($ui.VibranceValue.Text) olarak ayarlandı. " }
    else { $ui.DoneNote.Foreground = $brush.Fail; $ui.DoneNote.Text = "Ayarlanamadı (çıkış kodu $($script:Applier.ExitCode)). Ekran sayfasından ayarlayabilirsin."; $ui.ApplyBtn.IsEnabled = $true }
})
$ui.CloseBtn.Add_Click({ $win.Close() })
$ui.MinBtn.Add_Click({ $win.WindowState = 'Minimized' })
$ui.TitleBar.Add_MouseLeftButtonDown({ $win.DragMove() })
# at sign-in other windows (a terminal, the desktop) open on top of it: bring it to the front once
$win.Add_ContentRendered({ $win.Topmost = $true; $win.Activate(); $win.Topmost = $false })
$script:Timer = New-Object Windows.Threading.DispatcherTimer
$script:Timer.Interval = [TimeSpan]::FromMilliseconds(800)
$script:Timer.Add_Tick({ try { Update-Progress } catch { } })

# the other pages wire their controls now that the window exists
foreach ($p in 'Sistem', 'Ekran', 'Paketler', 'Kayitlar') { try { & "Initialize-$p" } catch { } }

if ($Snapshot) {
    New-Item -ItemType Directory -Force -Path $Snapshot | Out-Null
    $script:SnapshotMode = $true
    $win.WindowStartupLocation = 'Manual'; $win.Left = -4000; $win.Top = 0; $win.ShowActivated = $false
    $win.Show()
    function Save-Shot([string]$Name) {
        $win.UpdateLayout()
        $win.Dispatcher.Invoke([Action]{ }, [Windows.Threading.DispatcherPriority]::Background)
        $bmp = New-Object Windows.Media.Imaging.RenderTargetBitmap([int]$win.ActualWidth, [int]$win.ActualHeight, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
        $bmp.Render($win)
        $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bmp))
        $fs = [IO.File]::Create((Join-Path $Snapshot $Name)); $enc.Save($fs); $fs.Close()
    }
    $script:Entered['Kurulum'] = $true; Show-Page 'Kurulum'; Enter-Kurulum -First
    Save-Shot '01-kurulum.png'
    $script:Gpu = 'nvidia'; $script:Expected = @(Get-ExpectedSteps 'full' 'off' 'nvidia'); $ui.ModeTitle.Text = 'All-in'
    $t = "`t"; $demo = @("x${t}DDU (driver cleanup)${t}PASS", "x${t}Defender Optimize${t}PASS", "x${t}Restart (safe mode)${t}INFO", "x${t}DDU${t}FAIL")
    Set-Rows @(Get-StepRows -Expected $script:Expected -Lines $demo -Running 'Defender--safe-mode-')
    $ui.Current.Text = 'Defender (güvenli mod)'; $ui.Bar.Value = 25; $ui.Percent.Text = '%25'
    $ui.SetupBadge.Visibility = 'Visible'; $ui.SetupBadgeText.Text = 'Defender (güvenli mod)'; $ui.SetupBadgeBar.Value = 25; $ui.SetupBadgePct.Text = '%25'
    $ui.RestartInfo.Text = 'Yeniden başlatma 1 / 3 · bilgisayar açılınca bu pencere kendiliğinden açılır.'
    Show-Banner 'Hata veren adım: DDU: eski sürücü temizliği. Kurulum devam edebiliyorsa devam ediyor; ayrıntılar kayıtta.'
    $ui.Log.Text = "Defender settings applied`r`n"; $ui.LogPath.Text = 'Kayıt: C:\ProgramData\Cullewie\Logs\20261123-120000-full-off'
    Show-Screen 'ProgressScreen'; Save-Shot '02-ilerleme.png'
    $script:DoneShown = $false
    $ui.SetupBadge.Visibility = 'Collapsed'
    Show-Screen 'DoneScreen'; Save-Shot '03-hazir.png'
    foreach ($p in 'Sistem', 'Ekran', 'Paketler', 'Kayitlar') {
        $script:Entered[$p] = $true
        Show-Page $p
        try { & "Show-${p}Snapshot" } catch { $_ | Out-File (Join-Path $Snapshot "$p-hata.txt") }
    }
    $win.Close()
    return
}

if ($Done) {
    # one time only: remove the task first, record this boot for the test log, then ask the last question
    Unregister-ScheduledTask -TaskName $doneTask -Confirm:$false -ErrorAction SilentlyContinue
    try { . (Join-Path $PSScriptRoot 'Scripts\TestLog.ps1'); Save-BootEvents } catch { }
    Show-Page 'Kurulum'
    if (Test-Path -LiteralPath $afterFile) {
        # extra setup first, shown like the other steps; Update-Progress opens the Done screen when it ends
        $script:AfterSetupRun = $true; $script:AfterExpected = $true
        Start-Worker @('-AfterSetup', '-Ui')
        Show-Screen 'ProgressScreen'
        $ui.Current.Text = 'Ek kurulum…'
        $script:Timer.Start()
    }
    else {
        try { Write-TestStep 'Ready' 'INFO' } catch { }
        Show-Done
    }
}
elseif ($Auto -or $Vanilla -or $Continue) {
    # started by another tool (All-in), with CULLEWIE_MODE=vanilla, or after a Windows Update restart (the mode saved
    # before it: apps.flag store / xbox, no file = All-in; the Launcher removes its logon task itself): no mode screen,
    # the same start as pressing Başlat
    Show-Page 'Kurulum'
    if ($Vanilla) { $ui.ModeVanilla.IsChecked = $true }
    elseif ($Continue) {
        $flag = Join-Path $work 'apps.flag'
        $saved = if (Test-Path -LiteralPath $flag) { ([string](Get-Content -LiteralPath $flag -Raw)).Trim().ToLowerInvariant() } else { 'off' }
        $ui[$(switch ($saved) { 'xbox' { 'ModeXbox' } 'store' { 'ModeStore' } default { 'ModeAllIn' } })].IsChecked = $true
    }
    else { $ui.ModeAllIn.IsChecked = $true }
    $win.Add_ContentRendered({ $ui.StartBtn.RaiseEvent((New-Object Windows.RoutedEventArgs([Windows.Controls.Primitives.ButtonBase]::ClickEvent))) })
}
elseif ($Resume -or $SafeScript) {
    Show-Page 'Kurulum'
    if ($Resume) { Start-Worker @('-ResumeFullSetup', '-Ui') }
    Show-Screen 'ProgressScreen'
    $ui.Current.Text = 'Devam ediliyor…'
    $ui.SetupBadge.Visibility = 'Visible'
    $script:Timer.Start()
}
else {
    Show-Page $(if ($Page) { $Page } else { 'Kurulum' })
    Install-AppShortcut
}
[void]$win.ShowDialog()
}
catch {
    # no window (for example in safe mode): the work still runs to the end
    if ($Snapshot) { $_ | Out-String | Out-File (Join-Path $Snapshot 'hata.txt') -Encoding utf8 }
    if ($script:Worker) { try { $script:Worker.WaitForExit() } catch { } }
}
