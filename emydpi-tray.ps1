# EMYDPI notification area (system tray) icon
# Shows the proxy state; the right-click menu starts, stops and tests it, edits the site list and opens the log.
# Needs no administrator rights. Closing the icon does not stop the proxy.

$ErrorActionPreference = 'Stop'
$Dir       = Split-Path -Parent $MyInvocation.MyCommand.Path
$TrayLog   = Join-Path $Dir 'emydpi-tray.log'
$LogFile   = Join-Path $Dir 'emydpi.log'
$StateFile = Join-Path $Dir 'emydpi-strategy.txt'
$ProxyPs1  = Join-Path $Dir 'emydpi-proxy.ps1'
$BatFile   = Join-Path $Dir 'EMYDPI.bat'
$MainPs1   = Join-Path $Dir 'emydpi.ps1'
$SitesFile = Join-Path $Dir 'emydpi-sites.txt'
$SiteRegex = '^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,24}$'
$BuiltIn   = 'discord.com', 'discord.gg', 'discord.media', 'discord.co', 'discord.new', 'discord.gift', 'discord.dev',
             'discordapp.com', 'discordapp.net', 'discordcdn.com', 'roblox.com', 'blox.com', 'wattpad.com'
$TaskName  = 'EMYDPI'
$HostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
$Marker    = '# >>> EMYDPI BASLANGIC'

try {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing, System.Net.Http

    # Single instance
    $created = $false
    $mutex = New-Object Threading.Mutex($true, 'Local\EMYDPI-Tray', [ref]$created)
    if (-not $created) { exit 0 }

    [Windows.Forms.Application]::EnableVisualStyles()
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }

    # ---------------- icons ----------------
    function New-DotIcon([Drawing.Color]$color) {
        $bmp = New-Object Drawing.Bitmap 32, 32
        $g = [Drawing.Graphics]::FromImage($bmp)
        $g.SmoothingMode = 'AntiAlias'
        $g.TextRenderingHint = 'AntiAliasGridFit'
        $g.Clear([Drawing.Color]::Transparent)
        $brush = New-Object Drawing.SolidBrush $color
        $g.FillEllipse($brush, 1, 1, 30, 30)
        $font = New-Object Drawing.Font 'Segoe UI', 17, ([Drawing.FontStyle]::Bold), ([Drawing.GraphicsUnit]::Pixel)
        $fmt = New-Object Drawing.StringFormat
        $fmt.Alignment = 'Center'; $fmt.LineAlignment = 'Center'
        $g.DrawString('E', $font, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF 0, 1, 32, 32), $fmt)
        $g.Dispose(); $brush.Dispose(); $font.Dispose()
        return [Drawing.Icon]::FromHandle($bmp.GetHicon())
    }
    $Icons = @{
        ok   = New-DotIcon ([Drawing.Color]::FromArgb(34, 160, 84))
        bad  = New-DotIcon ([Drawing.Color]::FromArgb(210, 55, 55))
        warn = New-DotIcon ([Drawing.Color]::FromArgb(215, 145, 20))
        off  = New-DotIcon ([Drawing.Color]::FromArgb(120, 120, 120))
    }

    # ---------------- state ----------------
    function Test-Listening {
        try {
            foreach ($ep in [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()) {
                if ($ep.Port -eq 443 -and $ep.Address.ToString() -eq '127.0.0.1') { return $true }
            }
        } catch { }
        return $false
    }

    function Get-HostsInfo {
        $r = @{ Active = $false; Services = @() }
        try {
            $t = [IO.File]::ReadAllText($HostsPath)
            if ($t.Contains($Marker)) {
                $r.Active = $true
                $m = [regex]::Match($t, '# Servisler: ([A-Za-z,]+)')
                if ($m.Success) { $r.Services = @($m.Groups[1].Value -split ',') }
            }
        } catch { }
        return $r
    }

    function Get-Method {
        try { return ((Get-Content $StateFile -TotalCount 1 -ErrorAction Stop) -replace '^v\d+:', '').Trim() } catch { return '' }
    }

    function Get-State {
        $listen = Test-Listening
        $h = Get-HostsInfo
        $method = Get-Method
        $svc = if ($h.Services.Count) { $h.Services -join ' + ' } else { 'Discord + Roblox' }
        if ($listen -and $h.Active) {
            $line = 'Çalışıyor · ' + $svc
            $extra = @(Read-Sites).Count
            if ($extra) { $line += " + $extra site" }
            if ($method) { $line += ' · ' + $method }
            return @{ Key = 'ok'; Icon = 'ok'; Line = $line; Listen = $true; Services = $h.Services }
        }
        if (-not $listen -and $h.Active) {
            return @{ Key = 'bad'; Icon = 'bad'; Line = 'Durdu · ' + $svc + ' açılmaz'; Listen = $false; Services = $h.Services }
        }
        if ($listen) {
            return @{ Key = 'warn'; Icon = 'warn'; Line = 'Proxy açık ama yönlendirme yok · Kur / Onar gerekli'; Listen = $true; Services = @() }
        }
        return @{ Key = 'off'; Icon = 'off'; Line = 'Kurulu değil'; Listen = $false; Services = @() }
    }

    # ---------------- user-defined sites ----------------
    function Read-Sites {
        $list = @()
        try {
            if (Test-Path $SitesFile) {
                foreach ($l in [IO.File]::ReadAllLines($SitesFile)) {
                    $d = $l.Trim().ToLower()
                    if ($d -and -not $d.StartsWith('#') -and $d -match $SiteRegex -and $list -notcontains $d) { $list += $d }
                }
            }
        } catch { }
        return @($list)
    }

    # "https://www.Example.com/page" -> "example.com". Returns an error text when invalid.
    function ConvertTo-Site([string]$text) {
        $d = $text.Trim().ToLower()
        $d = $d -replace '^[a-z][a-z0-9+.-]*://', ''
        $d = ($d -split '[/?#:\s]')[0]
        $d = $d -replace '^\*\.', '' -replace '^www\.', ''
        $d = $d.Trim('.')
        if (-not $d) { return @{ Site = ''; Error = 'Bir site adresi yaz. Örnek: ornek.com' } }
        if ($d -notmatch $SiteRegex) { return @{ Site = ''; Error = "Geçerli bir alan adı değil: $d" } }
        if ($d -match '^(com|net|org|gov|edu|co|gen|web|k12|bel|av|dr|tv|info|biz)\.[a-z]{2}$') {
            return @{ Site = ''; Error = "$d bir site değil, uzantı. Tam site adını yaz." }
        }
        foreach ($b in $BuiltIn) {
            if ($d -eq $b -or $d.EndsWith(".$b")) { return @{ Site = ''; Error = "$d zaten EMYDPI'nin kendi listesinde." } }
        }
        return @{ Site = $d; Error = '' }
    }

    function Get-TaskMode {
        try {
            $t = Get-ScheduledTask -TaskName $TaskName -ErrorAction Stop
            $m = [regex]::Match([string]$t.Actions[0].Arguments, '-Mode (\w+)')
            if ($m.Success) { return $m.Groups[1].Value }
        } catch { }
        return 'auto'
    }

    # Saves the list, refreshes hosts and the DNS rule with administrator rights, then tries each site.
    function Save-Sites([string[]]$sites) {
        $old = $null
        if (Test-Path $SitesFile) { $old = [IO.File]::ReadAllText($SitesFile) }
        $head = '# EMYDPI user-defined sites: one domain per line'
        # Disabled sites are commented-out lines; keep them
        $off = @()
        if ($null -ne $old) {
            $off = @($old -split "`r?`n" | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_.StartsWith('#') } |
                ForEach-Object { $_.TrimStart('#').Trim() } | Where-Object { $_ -match $SiteRegex -and $sites -notcontains $_ } |
                Select-Object -Unique | ForEach-Object { "# $_" })
        }
        [IO.File]::WriteAllLines($SitesFile, [string[]](@($head) + @($sites) + @($off)), (New-Object Text.UTF8Encoding $false))
        $psArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$MainPs1`" -Action install -NoPrompt -NoRestartApps -Mode $(Get-TaskMode)"
        try {
            $p = Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -PassThru -Wait -ArgumentList $psArgs
        } catch {
            # Elevation was declined: restore the file
            if ($null -eq $old) { Remove-Item $SitesFile -Force -ErrorAction SilentlyContinue }
            else { [IO.File]::WriteAllText($SitesFile, $old, (New-Object Text.UTF8Encoding $false)) }
            return @{ Ok = $false; Text = 'Yönetici izni verilmedi, değişiklik uygulanmadı.' }
        }
        if ($p.ExitCode -ne 0) { return @{ Ok = $false; Text = "Kurulum hata verdi (kod $($p.ExitCode)). Arayüzü açıp Kur / Onar dene." } }
        for ($i = 0; $i -lt 30 -and -not (Test-Listening); $i++) { Start-Sleep -Milliseconds 500 }
        if ($sites.Count -eq 0) { return @{ Ok = $true; Text = 'Uygulandı. Ek site kalmadı.' } }

        # Try each site with a real HTTPS request (the certificate is verified, so a block page does not count)
        Start-Sleep -Milliseconds 800
        $client = New-Object Net.Http.HttpClient
        $client.Timeout = [TimeSpan]::FromSeconds(12)
        $client.DefaultRequestHeaders.UserAgent.ParseAdd('Mozilla/5.0 (Windows NT 10.0; Win64; x64) EMYDPI')
        $tasks = @{}
        foreach ($s in $sites) { $tasks[$s] = $client.GetAsync("https://$s/") }
        try { [void][Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($tasks.Values), 14000) } catch { }
        $lines = @(); $fail = 0
        foreach ($s in $sites) {
            if ($tasks[$s].Status -eq 'RanToCompletion') { $lines += "$s  →  açılıyor" }
            else { $lines += "$s  →  bağlanamadı"; $fail++ }
        }
        try { $client.Dispose() } catch { }
        $text = "Uygulandı.`r`n`r`n" + ($lines -join "`r`n")
        if ($fail) { $text += "`r`n`r`nBağlanamayan site IP'den engelli olabilir (bu yöntem onu aşamaz), kapalı olabilir ya da www'suz adresi çalışmıyor olabilir." }
        return @{ Ok = ($fail -eq 0); Text = $text }
    }

    function Show-SitesDialog {
        if ($script:sitesOpen) { return }
        $script:sitesOpen = $true
        try {
            $f = New-Object Windows.Forms.Form
            $f.Text = 'EMYDPI · Ek siteler'
            $f.ClientSize = New-Object Drawing.Size 440, 430
            $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
            $f.StartPosition = 'CenterScreen'; $f.TopMost = $true
            $f.Font = New-Object Drawing.Font 'Segoe UI', 9
            $f.Icon = $Icons.ok

            $l1 = New-Object Windows.Forms.Label
            $l1.SetBounds(14, 12, 412, 34)
            $l1.Text = 'Discord ve Roblox dışında açmak istediğin siteleri ekle. Alt alan adları (ör. cdn.ornek.com) kendiliğinden dahil olur.'

            $tb = New-Object Windows.Forms.TextBox
            $tb.SetBounds(14, 54, 316, 24)
            $bAdd = New-Object Windows.Forms.Button
            $bAdd.SetBounds(338, 52, 88, 27); $bAdd.Text = 'Ekle'

            $lb = New-Object Windows.Forms.ListBox
            $lb.SetBounds(14, 88, 316, 180); $lb.IntegralHeight = $false; $lb.SelectionMode = 'MultiExtended'
            $bDel = New-Object Windows.Forms.Button
            $bDel.SetBounds(338, 88, 88, 27); $bDel.Text = 'Sil'

            $msg = New-Object Windows.Forms.TextBox
            $msg.SetBounds(14, 278, 412, 96); $msg.Multiline = $true; $msg.ReadOnly = $true; $msg.ScrollBars = 'Vertical'
            $msg.BorderStyle = 'None'; $msg.BackColor = $f.BackColor; $msg.TabStop = $false
            $msg.Text = "Değişiklikler Uygula'ya basınca geçerli olur. Uygula yönetici izni ister ve bağlantıyı birkaç saniye keser. Açık tarayıcıyı kapatıp yeniden açman gerekebilir."

            $bApply = New-Object Windows.Forms.Button
            $bApply.SetBounds(236, 388, 92, 30); $bApply.Text = 'Uygula'; $bApply.Enabled = $false
            $bClose = New-Object Windows.Forms.Button
            $bClose.SetBounds(334, 388, 92, 30); $bClose.Text = 'Kapat'

            foreach ($s in (Read-Sites)) { [void]$lb.Items.Add($s) }

            $add = {
                $r = ConvertTo-Site $tb.Text
                if ($r.Error) { $msg.Text = $r.Error; return }
                if ($lb.Items.Contains($r.Site)) { $msg.Text = "$($r.Site) zaten listede."; return }
                [void]$lb.Items.Add($r.Site)
                $tb.Clear(); $bApply.Enabled = $true
                $msg.Text = "$($r.Site) eklendi. Geçerli olması için Uygula'ya bas."
            }
            $bAdd.Add_Click($add)
            $tb.Add_KeyDown({ if ($_.KeyCode -eq 'Enter') { $_.SuppressKeyPress = $true; & $add } })
            $bDel.Add_Click({
                $sel = @($lb.SelectedItems)
                if ($sel.Count -eq 0) { $msg.Text = 'Silmek için listeden bir site seç.'; return }
                foreach ($x in $sel) { $lb.Items.Remove($x) }
                $bApply.Enabled = $true
                $msg.Text = "Silindi. Geçerli olması için Uygula'ya bas."
            })
            $bApply.Add_Click({
                $f.UseWaitCursor = $true; $bApply.Enabled = $false; $bAdd.Enabled = $false; $bDel.Enabled = $false
                $msg.Text = 'Uygulanıyor ve siteler deneniyor...'
                [Windows.Forms.Application]::DoEvents()
                $script:quiet = 2
                $r = Save-Sites (@($lb.Items) | ForEach-Object { [string]$_ })
                $msg.Text = $r.Text
                $lb.Items.Clear(); foreach ($s in (Read-Sites)) { [void]$lb.Items.Add($s) }
                $f.UseWaitCursor = $false; $bAdd.Enabled = $true; $bDel.Enabled = $true
                $script:quiet = 0
            })
            $bClose.Add_Click({ $f.Close() })

            $f.Controls.AddRange(@($l1, $tb, $bAdd, $lb, $bDel, $msg, $bApply, $bClose))
            $f.AcceptButton = $null; $f.CancelButton = $bClose
            [void]$f.ShowDialog()
            $f.Dispose()
        } finally { $script:sitesOpen = $false }
    }

    # ---------------- proxy control (no administrator rights) ----------------
    function Get-ProxyProcs {
        @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
          Where-Object { $_.CommandLine -like '*emydpi-proxy.ps1*' })
    }

    function Stop-ProxyUser {
        try { Stop-ScheduledTask -TaskName $TaskName -ErrorAction Stop } catch { }
        Get-ProxyProcs | ForEach-Object { try { Stop-Process -Id $_.ProcessId -Force } catch { } }
    }

    function Start-ProxyUser {
        Stop-ProxyUser
        $started = $false
        try { Start-ScheduledTask -TaskName $TaskName -ErrorAction Stop; $started = $true } catch { }
        if (-not $started) {
            $svc = @((Get-HostsInfo).Services)
            if ($svc.Count -eq 0) { $svc = @('Discord', 'Roblox') }
            Start-Process (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -WindowStyle Hidden -ArgumentList `
                "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$ProxyPs1`" -Mode auto -Services $($svc -join ',')"
        }
    }

    # ---------------- tray icon ----------------
    $ni = New-Object Windows.Forms.NotifyIcon
    $menu = New-Object Windows.Forms.ContextMenuStrip

    $miStatus = $menu.Items.Add('EMYDPI')
    $miStatus.Enabled = $false
    [void]$menu.Items.Add((New-Object Windows.Forms.ToolStripSeparator))
    $miStart   = $menu.Items.Add('Başlat')
    $miStop    = $menu.Items.Add('Durdur')
    $miRestart = $menu.Items.Add('Yeniden başlat')
    $miTest    = $menu.Items.Add('Bağlantıyı test et')
    $miSites   = $menu.Items.Add('Site ekle / kaldır...')
    [void]$menu.Items.Add((New-Object Windows.Forms.ToolStripSeparator))
    $miGui     = $menu.Items.Add('Arayüzü aç (yönetici izni ister)')
    $miLog     = $menu.Items.Add('Günlüğü aç')
    $miFolder  = $menu.Items.Add('Klasörü aç')
    [void]$menu.Items.Add((New-Object Windows.Forms.ToolStripSeparator))
    $miExit    = $menu.Items.Add('Simgeyi kapat (EMYDPI çalışmaya devam eder)')
    $miGui.Font = New-Object Drawing.Font $miGui.Font, ([Drawing.FontStyle]::Bold)

    $ni.ContextMenuStrip = $menu
    $script:last = $null
    $script:test = $null
    $script:sitesOpen = $false
    $script:quiet = 0     # no second balloon when the user started or stopped the proxy from the menu

    function Show-Tip([string]$text, [string]$kind = 'Info') {
        $ni.ShowBalloonTip(4000, 'EMYDPI', $text, [Windows.Forms.ToolTipIcon]$kind)
    }

    function Update-Ui {
        $s = Get-State
        $ni.Icon = $Icons[$s.Icon]
        $tip = 'EMYDPI · ' + $s.Line
        if ($tip.Length -gt 63) { $tip = $tip.Substring(0, 63) }
        $ni.Text = $tip
        $miStatus.Text = $s.Line
        $installed = $s.Key -ne 'off'
        $miStart.Enabled   = $installed -and -not $s.Listen
        $miStop.Enabled    = $s.Listen
        $miRestart.Enabled = $installed -and $s.Listen
        $miTest.Enabled    = $s.Key -eq 'ok' -and $null -eq $script:test
        if ($null -ne $script:last -and $script:last -ne $s.Key) {
            if ($script:quiet -gt 0) { $script:quiet-- }
            elseif ($s.Key -eq 'bad') { Show-Tip 'Proxy durdu. Discord / Roblox açılmaz. Sağ tık → Başlat.' 'Warning' }
            elseif ($s.Key -eq 'ok')  { Show-Tip $s.Line }
        }
        $script:last = $s.Key
        return $s
    }

    # ---------------- connection test (without blocking the UI) ----------------
    $TestUrls = [ordered]@{
        Discord = 'https://discord.com/api/v9/gateway'
        Roblox  = 'https://clientsettingscdn.roblox.com/v2/client-version/WindowsPlayer'
        Wattpad = 'https://www.wattpad.com/'
    }

    function Start-Test {
        if ($null -ne $script:test) { return }
        $svc = @((Get-HostsInfo).Services | Where-Object { $TestUrls.Contains($_) })
        if ($svc.Count -eq 0) { $svc = @($TestUrls.Keys) }
        $client = New-Object Net.Http.HttpClient
        $client.Timeout = [TimeSpan]::FromSeconds(12)
        $jobs = @()
        foreach ($n in $svc) {
            $jobs += @{ Name = $n; Watch = [Diagnostics.Stopwatch]::StartNew(); Task = $client.GetAsync($TestUrls[$n]); Ms = -1 }
        }
        $script:test = @{ Client = $client; Jobs = $jobs }
        $miTest.Enabled = $false
        Show-Tip 'Bağlantı test ediliyor...'
    }

    function Complete-Test {
        if ($null -eq $script:test) { return }
        foreach ($j in $script:test.Jobs) {
            if ($j.Task.IsCompleted -and $j.Ms -lt 0) { $j.Watch.Stop(); $j.Ms = $j.Watch.ElapsedMilliseconds }
        }
        if (@($script:test.Jobs | Where-Object { -not $_.Task.IsCompleted }).Count) { return }
        $lines = @(); $fail = 0
        foreach ($j in $script:test.Jobs) {
            # Any HTTP response from the server means the block was passed
            if ($j.Task.Status -eq 'RanToCompletion') { $lines += "$($j.Name): açılıyor · $($j.Ms) ms" }
            else { $lines += "$($j.Name): bağlanamadı"; $fail++ }
        }
        try { $script:test.Client.Dispose() } catch { }
        $script:test = $null
        $kind = if ($fail) { 'Warning' } else { 'Info' }
        Show-Tip ($lines -join "`n") $kind
    }

    # ---------------- events ----------------
    $miStart.Add_Click({ $script:quiet = 1; Start-ProxyUser; Show-Tip 'Proxy başlatılıyor...' })
    $miStop.Add_Click({ $script:quiet = 1; Stop-ProxyUser; Show-Tip 'Proxy durduruldu. Discord / Roblox açılmaz.' 'Warning' })
    $miRestart.Add_Click({ $script:quiet = 2; Start-ProxyUser; Show-Tip 'Proxy yeniden başlatılıyor...' })
    $miTest.Add_Click({ Start-Test })
    $miSites.Add_Click({ try { Show-SitesDialog } catch { Show-Tip ('Site penceresi açılamadı: ' + $_.Exception.Message) 'Warning' } })
    $openGui = { if (Test-Path $BatFile) { Start-Process cmd.exe -WindowStyle Hidden -ArgumentList "/c `"`"$BatFile`"`"" } }
    $miGui.Add_Click($openGui)
    $ni.Add_DoubleClick($openGui)
    $miLog.Add_Click({ if (Test-Path $LogFile) { Start-Process notepad.exe -ArgumentList "`"$LogFile`"" } else { Show-Tip 'Henüz günlük yok.' } })
    $miFolder.Add_Click({ Start-Process explorer.exe -ArgumentList "`"$Dir`"" })
    $miExit.Add_Click({ $ni.Visible = $false; [Windows.Forms.Application]::Exit() })
    $menu.Add_Opening({ [void](Update-Ui) })

    $timer = New-Object Windows.Forms.Timer
    $timer.Interval = 2000
    $timer.Add_Tick({
        try { [void](Update-Ui); Complete-Test } catch { }
    })

    [void](Update-Ui)
    $ni.Visible = $true
    $timer.Start()
    [Windows.Forms.Application]::Run()

    $timer.Stop()
    $ni.Visible = $false
    $ni.Dispose()
    $mutex.ReleaseMutex()
}
catch {
    try {
        ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ' + $_.Exception.Message + "`r`n" + $_.ScriptStackTrace) |
            Add-Content -Path $TrayLog -Encoding UTF8
    } catch { }
    exit 1
}
