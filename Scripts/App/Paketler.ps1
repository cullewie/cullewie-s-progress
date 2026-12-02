# The app's Paketler page (dot-sourced by UI.ps1): the apps cullewie-s-apps installs, with their installed and newest
# versions, installed or updated one by one.
# Install.ps1 comes from cullewie-s-apps exactly as its one-line command takes it: the commit and SHA-256 pinned in that
# repo's IWR.ps1 (main). The verified copy is kept in C:\ProgramData\Cullewie\Work (administrators only) with its hash,
# so the list still opens without a connection. Every run of it is a hidden child process that writes a file this page
# reads (the window never waits on a download):
#   -List / -Check  JSON: installed versions / and the newest on each vendor's page
#   -Only <names>   the install, line by line (its own transcript goes to C:\ProgramData\Cullewie\Apps, see Kayıtlar)

$script:PageXaml['Paketler'] = @'
        <Grid x:Name="PagePaketler" Margin="8,0,26,18" Visibility="Collapsed">
          <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
          <DockPanel Margin="2,4,0,14">
            <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
              <Button x:Name="PkCheck" Style="{StaticResource Soft}" Content="Güncellemeleri denetle" Margin="0,0,8,0"/>
              <Button x:Name="PkAll" Style="{StaticResource Primary}" Content="Hepsini kur" IsEnabled="False"/>
            </StackPanel>
            <StackPanel>
              <TextBlock Text="Paketler" Style="{StaticResource PageTitle}"/>
              <TextBlock x:Name="PkSub" Text="cullewie's apps'in kurduğu uygulamalar. Hepsi üreticinin sunucusundan, imzası denetlenerek iner." Style="{StaticResource PageSub}"/>
            </StackPanel>
          </DockPanel>
          <Grid Grid.Row="1">
            <TextBlock x:Name="PkStatus" Text="Paket listesi alınıyor…" Foreground="#7A8087" Margin="2,0,0,0" TextWrapping="Wrap"/>
            <ScrollViewer VerticalScrollBarVisibility="Auto" Margin="0,0,-14,0" Padding="0,0,14,0"><StackPanel x:Name="PkList"/></ScrollViewer>
          </Grid>
          <Border x:Name="PkActivity" Grid.Row="2" Style="{StaticResource Glass}" CornerRadius="18" Padding="16,11,10,12" Margin="0,8,0,0" Visibility="Collapsed">
            <DockPanel>
              <DockPanel DockPanel.Dock="Top" Margin="0,0,0,8">
                <Button x:Name="PkOpenLog" DockPanel.Dock="Right" Style="{StaticResource Ghost}" Content="Kayıtlarda aç" Padding="0" VerticalAlignment="Center"/>
                <Grid x:Name="PkActIcon" Width="24" VerticalAlignment="Center" HorizontalAlignment="Left"/>
                <TextBlock x:Name="PkActText" Text="" FontSize="13" FontWeight="SemiBold" VerticalAlignment="Center"/>
              </DockPanel>
              <Border Background="#59000000" BorderBrush="#1AFFFFFF" BorderThickness="1" CornerRadius="12" Padding="12,8" Height="104">
                <TextBox x:Name="PkLog" Background="Transparent" BorderThickness="0" Foreground="#B4BAC0" FontFamily="Cascadia Mono, Consolas" FontSize="12"
                         IsReadOnly="True" TextWrapping="NoWrap" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" CaretBrush="Transparent">
                    <TextBox.Resources><SolidColorBrush x:Key="{x:Static SystemColors.ControlBrushKey}" Color="Transparent"/></TextBox.Resources>
                  </TextBox>
              </Border>
            </DockPanel>
          </Border>
        </Grid>
'@

$PkAppsIwr = 'https://github.com/cullewie/cullewie-s-apps/raw/refs/heads/main/IWR.ps1'
$script:PkAbout = @{ 'Chrome' = 'Tarayıcı'; 'TeamSpeak' = 'Sesli sohbet · TeamSpeak 6'; 'Steam' = 'Oyun kütüphanesi'; 'Spotify' = 'Müzik'
                     'FACEIT AC' = 'FACEIT hile koruması'; 'DDU' = 'Ekran kartı sürücüsü temizleyici'; 'AMD chipset' = 'AMD yonga seti sürücüsü' }
$script:PkApps = @(); $script:PkState = @{}; $script:PkJob = $null; $script:PkChecked = $false

# the list: verifies (and when needed downloads) Install.ps1, runs it with -List / -Check, writes JSON to __OUT__
$PkFetchCode = @'
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$out = '__OUT__'; $mode = '__MODE__'
$work = Join-Path $env:ProgramData 'Cullewie\Work'
$file = Join-Path $work 'apps-install.ps1'; $pin = Join-Path $work 'apps-install.sha256'
$res = [ordered]@{ ok = $false; error = ''; offline = ''; apps = @() }
try {
    try {
        $iwr = (Invoke-WebRequest -Uri '__IWR__' -UseBasicParsing -TimeoutSec 30).Content
        if ($iwr -is [byte[]]) { $iwr = [Text.Encoding]::UTF8.GetString($iwr) }
        $commit = [regex]::Match($iwr, "PayloadCommit = '([0-9a-f]{40})'").Groups[1].Value
        $sha = [regex]::Match($iwr, "InstallSha256 = '([0-9a-f]{64})'").Groups[1].Value.ToUpperInvariant()
        if (-not $commit -or -not $sha) { throw 'cullewie-s-apps sürüm bilgisi okunamadı.' }
        $have = if (Test-Path -LiteralPath $file) { (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash } else { '' }
        if ($have -ne $sha) {
            New-Item -ItemType Directory -Force -Path $work | Out-Null
            $tmp = "$file.new"
            Invoke-WebRequest -Uri "https://raw.githubusercontent.com/cullewie/cullewie-s-apps/$commit/Install.ps1" -UseBasicParsing -OutFile $tmp -TimeoutSec 60
            if ((Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash -ne $sha) { Remove-Item -LiteralPath $tmp -Force; throw 'Install.ps1 beklenen SHA-256 ile tutmadı; çalıştırılmadı.' }
            Move-Item -LiteralPath $tmp -Destination $file -Force
        }
        Set-Content -LiteralPath $pin -Value $sha -Encoding ASCII
    }
    catch {
        # no connection: the copy verified last time still gives the list
        $kept = (Test-Path -LiteralPath $file) -and (Test-Path -LiteralPath $pin) -and ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -eq (Get-Content -LiteralPath $pin -Raw).Trim())
        if (-not $kept) { throw "Install.ps1 alınamadı ve doğrulanmış bir kopyası yok: $($_.Exception.Message)" }
        $res.offline = $_.Exception.Message
    }
    # read from the file, before running it: an Install.ps1 without -List / -Check / -Only ignores them and installs everything
    $params = @([Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$null).ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
    if (@('List', 'Check', 'Only' | Where-Object { $params -notcontains $_ }).Count) { throw 'Bu Install.ps1 paket listesi vermiyor (eski sürüm); çalıştırılmadı.' }
    $switch = @{}; $switch[$mode] = $true
    $json = (& $file @switch | Out-String).Trim()
    if (-not $json.StartsWith('[')) { throw 'Install.ps1 paket listesi vermedi.' }
    # through the pipeline: the array ConvertFrom-Json returns would be written back as {"value": [...], "Count": n}
    $res.apps = @(ConvertFrom-Json $json | ForEach-Object { $_ })
    $res.ok = $true
}
catch { $res.error = $_.Exception.Message }
[IO.File]::WriteAllText($out, (ConvertTo-Json -InputObject $res -Depth 5), (New-Object Text.UTF8Encoding $false))
'@
# the install: the verified copy only, every line it prints appended to __OUT__ as it comes
$PkInstallCode = @'
$out = '__OUT__'
$utf8 = New-Object Text.UTF8Encoding $false
$work = Join-Path $env:ProgramData 'Cullewie\Work'
$file = Join-Path $work 'apps-install.ps1'; $pin = Join-Path $work 'apps-install.sha256'
$ok = (Test-Path -LiteralPath $file) -and (Test-Path -LiteralPath $pin) -and ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -eq (Get-Content -LiteralPath $pin -Raw).Trim())
if (-not $ok) { [IO.File]::AppendAllText($out, "Install.ps1 doğrulanamadı; çalıştırılmadı.`r`n", $utf8); exit 3 }
# without -Only an older Install.ps1 would install every app, not the ones asked for
$params = @([Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$null).ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
if ($params -notcontains 'Only') { [IO.File]::AppendAllText($out, "Bu Install.ps1 tek uygulama kuramıyor (eski sürüm); çalıştırılmadı.`r`n", $utf8); exit 3 }
& $file -Only @(__NAMES__) *>&1 | ForEach-Object { [IO.File]::AppendAllText($out, ([string]$_) + "`r`n", $utf8) }
exit $LASTEXITCODE
'@

function Start-PkChild([string]$Code) {
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($Code))
    Start-Process -FilePath $ps -ArgumentList @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $enc) -WindowStyle Hidden -PassThru
}
function Start-PkList([string]$Mode = 'List') {
    if ($script:PkJob) { return }
    $out = Join-Path $env:TEMP ('cullewie-pk-' + [guid]::NewGuid().ToString('N') + '.json')
    $code = $PkFetchCode.Replace('__OUT__', $out).Replace('__MODE__', $Mode).Replace('__IWR__', $PkAppsIwr)
    $script:PkJob = @{ Kind = 'list'; Mode = $Mode; Out = $out; Proc = (Start-PkChild $code) }
    if (-not $script:PkApps.Count) { $ui.PkStatus.Text = 'Paket listesi alınıyor…'; $ui.PkStatus.Visibility = 'Visible' }
    $ui.PkCheck.Content = if ($Mode -eq 'Check') { 'Denetleniyor…' } else { 'Güncellemeleri denetle' }
    Update-PkButtons
    $script:PkTimer.Start()
}
function Start-PkInstall([string[]]$Names) {
    if ($script:PkJob -or -not $Names.Count -or (Test-SetupBusy)) { return }
    $out = Join-Path $env:TEMP ('cullewie-pk-' + [guid]::NewGuid().ToString('N') + '.txt')
    [IO.File]::WriteAllText($out, '')
    $list = ($Names | ForEach-Object { "'" + $_.Replace("'", "''") + "'" }) -join ','
    $code = $PkInstallCode.Replace('__OUT__', $out).Replace('__NAMES__', $list)
    foreach ($n in $Names) { $script:PkState[$n] = 'queued' }
    $script:PkJob = @{ Kind = 'install'; Names = $Names; Out = $out; Proc = (Start-PkChild $code); Len = -1 }
    $ui.PkActivity.Visibility = 'Visible'; $ui.PkLog.Text = ''
    Set-PkActivity 'Run' $(if ($Names.Count -eq 1) { "$($Names[0]) hazırlanıyor…" } else { "$($Names.Count) uygulama hazırlanıyor…" })
    Show-PkApps
    $script:PkTimer.Start()
}
function Set-PkActivity([string]$State, [string]$Text) {
    $ui.PkActIcon.Children.Clear(); [void]$ui.PkActIcon.Children.Add((New-StepIcon $State))
    $ui.PkActText.Text = $Text
}
# the install's lines move each row: "X indiriliyor...", "X kuruluyor...", "##step<TAB>X - <result><TAB>PASS|FAIL"
function Read-PkProgress([string]$Text) {
    foreach ($line in ($Text -split "`r?`n")) {
        if ($line -match '^##step\t(.+?) - (.+)\t(PASS|FAIL)') { $script:PkState[$Matches[1]] = if ($Matches[3] -eq 'FAIL') { 'fail' } else { 'done' }; continue }
        if ($line -match '^(.+) indiriliyor\.\.\.$') { $script:PkState[$Matches[1]] = 'downloading'; Set-PkActivity 'Run' "$($Matches[1]) indiriliyor…"; continue }
        if ($line -match '^(.+) kuruluyor\.\.\.$') { $script:PkState[$Matches[1]] = 'installing'; Set-PkActivity 'Run' "$($Matches[1]) kuruluyor…" }
    }
}
function Update-PkJob {
    $j = $script:PkJob
    if (-not $j) { $script:PkTimer.Stop(); return }
    if ($j.Kind -eq 'install') {
        $len = (Get-Item -LiteralPath $j.Out -ErrorAction SilentlyContinue).Length
        if ($len -ne $j.Len) {
            $j.Len = $len
            $text = Read-Shared $j.Out
            # the ##step lines are for the setup window; the box shows what a person reads
            $ui.PkLog.Text = (($text -split "`r?`n") | Where-Object { $_ -notmatch '^##step' }) -join "`r`n"
            $ui.PkLog.ScrollToEnd()
            Read-PkProgress $text
            Show-PkApps
        }
        if (-not $j.Proc.HasExited) { return }
        $script:PkTimer.Stop(); $script:PkJob = $null
        $text = Read-Shared $j.Out
        Read-PkProgress $text
        $failed = @($j.Names | Where-Object { $script:PkState[$_] -eq 'fail' })
        $code = $j.Proc.ExitCode
        if ($failed.Count -or $code -ne 0) { Set-PkActivity 'Fail' $(if ($failed.Count) { "Hata: $($failed -join ', ')" } else { "Kurulum $code koduyla bitti" }); Show-Toast 'Bazı uygulamalar kurulamadı' -Bad }
        else { Set-PkActivity 'Pass' 'Bitti'; Show-Toast $(if ($j.Names.Count -eq 1) { "$($j.Names[0]) hazır" } else { 'Uygulamalar hazır' }) }
        if ($text -match 'yeniden başlat') { $ui.PkActText.Text += ' · bilgisayarı yeniden başlatman gerekiyor' }
        Remove-Item -LiteralPath $j.Out -Force -ErrorAction SilentlyContinue
        # read the versions again (the rows keep their result until then)
        Start-PkList $(if ($script:PkChecked) { 'Check' } else { 'List' })
        return
    }
    if (-not $j.Proc.HasExited) { return }
    $script:PkTimer.Stop(); $script:PkJob = $null
    $ui.PkCheck.Content = 'Güncellemeleri denetle'
    $res = $null
    try { $res = Get-Content -LiteralPath $j.Out -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
    Remove-Item -LiteralPath $j.Out -Force -ErrorAction SilentlyContinue
    if (-not $res -or -not $res.ok) {
        $why = if ($res -and $res.error) { $res.error } else { 'Yanıt alınamadı.' }
        if ($script:PkApps.Count) { Show-Toast "Denetlenemedi: $why" -Bad }
        else { $ui.PkStatus.Text = "Paket listesi alınamadı: $why"; $ui.PkStatus.Visibility = 'Visible' }
        Update-PkButtons
        return
    }
    if ($j.Mode -eq 'Check') { $script:PkChecked = $true }
    $script:PkApps = @($res.apps)
    # a row keeps the result of its install until the list shows the new version
    foreach ($k in @($script:PkState.Keys)) { if ($script:PkState[$k] -in 'done', 'queued', 'downloading', 'installing') { $script:PkState.Remove($k) } }
    $ui.PkSub.Text = if ($res.offline) { 'Bağlantı yok: son doğrulanan listeden gösteriliyor. Kurmak ve denetlemek için bağlantı gerekir.' }
                     else { "cullewie's apps'in kurduğu uygulamalar. Hepsi üreticinin sunucusundan, imzası denetlenerek iner." }
    Show-PkApps
    if ($j.Mode -eq 'Check') {
        $n = @($script:PkApps | Where-Object { $_.Newer }).Count
        Show-Toast $(if ($n) { "$n güncelleme var" } else { 'Hepsi güncel' })
    }
}
# what needs doing: the missing apps and, after a check, the newer versions
function Get-PkTodo { @($script:PkApps | Where-Object { -not $_.Installed -or $_.Newer } | ForEach-Object { $_.Name }) }
function Update-PkButtons {
    $busy = [bool]$script:PkJob -or (Test-SetupBusy)
    $todo = @(Get-PkTodo)
    $ui.PkCheck.IsEnabled = -not $busy
    $ui.PkAll.IsEnabled = (-not $busy) -and $todo.Count -gt 0
    $missing = @($script:PkApps | Where-Object { -not $_.Installed }).Count
    $ui.PkAll.Content = if ($todo.Count -eq 0) { 'Hepsi kurulu' } elseif ($missing -eq $todo.Count) { "Eksikleri kur ($($todo.Count))" } else { "Hepsini güncelle ($($todo.Count))" }
}
function New-PkRow($App) {
    $name = [string]$App.Name; $st = $script:PkState[$name]
    $b = New-Object Windows.Controls.Border
    $b.Style = $win.FindResource('Glass'); $b.CornerRadius = New-Object Windows.CornerRadius 16; $b.Padding = Th 12 10 12 10; $b.Margin = Th 0 0 0 8
    $g = New-Object Windows.Controls.Grid
    # fixed columns so every row lines up: letter, name, versions, state, button
    foreach ($w in 46, -1, 190, 140, 104) {
        $cd = New-Object Windows.Controls.ColumnDefinition
        $cd.Width = if ($w -eq -1) { New-Object Windows.GridLength 1, 'Star' } else { New-Object Windows.GridLength $w }
        $g.ColumnDefinitions.Add($cd)
    }
    # the app's first letter on a glass square
    $av = New-Object Windows.Controls.Border
    $av.Width = 34; $av.Height = 34; $av.CornerRadius = New-Object Windows.CornerRadius 10; $av.Background = $win.FindResource('GlassPicked'); $av.BorderBrush = Br '#4078C6F0'; $av.BorderThickness = Th 1 1 1 1
    $al = New-Object Windows.Controls.TextBlock; $al.Text = $name.Substring(0, 1); $al.FontSize = 15; $al.FontWeight = 'SemiBold'; $al.Foreground = $yellow
    $al.HorizontalAlignment = 'Center'; $al.VerticalAlignment = 'Center'
    $av.Child = $al; $av.HorizontalAlignment = 'Left'
    $info = New-Object Windows.Controls.StackPanel; $info.VerticalAlignment = 'Center'
    [Windows.Controls.Grid]::SetColumn($info, 1)
    $n = New-Object Windows.Controls.TextBlock; $n.Text = $name; $n.FontSize = 14; $n.FontWeight = 'SemiBold'
    $d = New-Object Windows.Controls.TextBlock; $d.FontSize = 12; $d.Foreground = Br '#858B92'; $d.Margin = Th 0 2 0 0; $d.TextTrimming = 'CharacterEllipsis'
    $d.Text = (@($script:PkAbout[$name], $(if ($App.Signer) { "imza: $($App.Signer)" })) | Where-Object { $_ }) -join ' · '; $d.ToolTip = $d.Text
    [void]$info.Children.Add($n); [void]$info.Children.Add($d)
    # the versions: installed, and the newer one under it
    $ver = New-Object Windows.Controls.StackPanel; $ver.VerticalAlignment = 'Center'; $ver.Margin = Th 10 0 10 0
    [Windows.Controls.Grid]::SetColumn($ver, 2)
    $v1 = New-Object Windows.Controls.TextBlock; $v1.Style = $win.FindResource('Mono'); $v1.TextTrimming = 'CharacterEllipsis'
    $v1.Text = if ($App.Installed) { [string]$App.Installed } else { '—' }; $v1.ToolTip = $v1.Text
    [void]$ver.Children.Add($v1)
    if ($App.Newer -and $App.Newest) {
        $v2 = New-Object Windows.Controls.TextBlock; $v2.Style = $win.FindResource('Mono'); $v2.Foreground = $yellow; $v2.Margin = Th 0 2 0 0
        $v2.Text = "→ $($App.Newest)"; $v2.TextTrimming = 'CharacterEllipsis'; $v2.ToolTip = [string]$App.Newest
        [void]$ver.Children.Add($v2)
    }
    $kind, $label = switch ($st) {
        'queued' { 'info', 'Sırada' }
        'downloading' { 'run', 'İndiriliyor…' }
        'installing' { 'run', 'Kuruluyor…' }
        'done' { 'ok', 'Bitti' }
        'fail' { 'fail', 'Hata' }
        default {
            if (-not $App.Installed) { 'warn', 'Kurulu değil' }
            elseif ($App.Newer) { 'warn', 'Güncelleme var' }
            elseif ($App.Error) { 'info', 'Denetlenemedi' }
            elseif (-not $App.Updates) { 'info', 'Kendini günceller' }
            elseif ($App.Newest) { 'ok', 'Güncel' }
            else { 'ok', 'Kurulu' }
        }
    }
    $chip = New-Chip $label $kind; $chip.HorizontalAlignment = 'Left'; $chip.Margin = Th 0 0 12 0
    if ($App.Error -and -not $st) { $chip.ToolTip = [string]$App.Error }
    [Windows.Controls.Grid]::SetColumn($chip, 3)
    [void]$g.Children.Add($av); [void]$g.Children.Add($info); [void]$g.Children.Add($ver); [void]$g.Children.Add($chip)
    if (-not $st -and (-not $App.Installed -or $App.Newer)) {
        $btn = New-Object Windows.Controls.Button
        $btn.Style = $win.FindResource('Soft'); $btn.Content = if ($App.Installed) { 'Güncelle' } else { 'Kur' }; $btn.Tag = $name
        $btn.HorizontalAlignment = 'Right'; $btn.VerticalAlignment = 'Center'
        $btn.IsEnabled = -not $script:PkJob -and -not (Test-SetupBusy)
        $btn.Add_Click({ param($s, $e) Start-PkInstall @([string]$s.Tag) })
        [Windows.Controls.Grid]::SetColumn($btn, 4)
        [void]$g.Children.Add($btn)
    }
    $b.Child = $g
    $b
}
function Show-PkApps {
    $ui.PkList.Children.Clear()
    foreach ($a in $script:PkApps) { [void]$ui.PkList.Children.Add((New-PkRow $a)) }
    $ui.PkStatus.Visibility = if ($script:PkApps.Count) { 'Collapsed' } else { 'Visible' }
    Update-PkButtons
}

function Initialize-Paketler {
    $script:PkTimer = New-Object Windows.Threading.DispatcherTimer
    $script:PkTimer.Interval = [TimeSpan]::FromMilliseconds(400)
    $script:PkTimer.Add_Tick({ try { Update-PkJob } catch { } })
    $ui.PkCheck.Add_Click({ Start-PkList 'Check' })
    $ui.PkAll.Add_Click({ Start-PkInstall @(Get-PkTodo) })
    $ui.PkOpenLog.Add_Click({ $script:OpenRun = 'apps'; Show-Page 'Kayitlar' })
}
function Enter-Paketler([switch]$First) {
    if ($First) { Start-PkList 'List' } else { Update-PkButtons }
}
# made-up rows and an install in progress; nothing is downloaded
function Show-PaketlerSnapshot {
    $script:PkApps = @(
        [pscustomobject]@{ Name = 'Chrome'; Installed = '158.0.8127.91'; Updates = $false; Signer = 'Google LLC'; Newest = $null; Newer = $false; Error = $null }
        [pscustomobject]@{ Name = 'TeamSpeak'; Installed = '6.0.0-beta5.1'; Updates = $true; Signer = 'TeamSpeak Systems GmbH'; Newest = '6.0.0-beta6'; Newer = $true; Error = $null }
        [pscustomobject]@{ Name = 'Steam'; Installed = '2.10.91.91'; Updates = $false; Signer = 'Valve Corp.'; Newest = $null; Newer = $false; Error = $null }
        [pscustomobject]@{ Name = 'Spotify'; Installed = $null; Updates = $false; Signer = 'Spotify AB'; Newest = $null; Newer = $false; Error = $null }
        [pscustomobject]@{ Name = 'FACEIT AC'; Installed = '2.1'; Updates = $false; Signer = 'ESL FACEIT Group Ltd.'; Newest = $null; Newer = $false; Error = $null }
        [pscustomobject]@{ Name = 'DDU'; Installed = '18.1.6.3'; Updates = $true; Signer = 'Wagnardsoft'; Newest = '18.1.6.3'; Newer = $false; Error = $null }
        [pscustomobject]@{ Name = 'AMD chipset'; Installed = '8.09.28.1124'; Updates = $true; Signer = 'Advanced Micro Devices'; Newest = '8.09.28.1124'; Newer = $false; Error = $null }
    )
    $script:PkChecked = $true
    Show-PkApps
    Save-Shot '07-paketler.png'
    $script:PkState['Spotify'] = 'installing'; $script:PkState['TeamSpeak'] = 'queued'
    $ui.PkActivity.Visibility = 'Visible'; Set-PkActivity 'Run' 'Spotify kuruluyor…'
    $ui.PkLog.Text = "Spotify indiriliyor...`r`nSpotify kuruluyor..."
    Show-PkApps
    Save-Shot '08-paketler-kurulum.png'
    $script:PkState = @{}; $ui.PkActivity.Visibility = 'Collapsed'
}
