# EMYDPI v2.7.3 - Discord, Roblox, Steam, Epic ve Wattpad için yerel DPI/DNS atlatma
# https://github.com/yigitislamoglu/EMYDPI  (MIT)
# 1) hosts     : seçilen servislerin alan adları -> 127.0.0.1
# 2) DNS kuralı: sadece bu servislerin DNS sorguları EMYDPI'ye gelir, cevap şifreli DNS'ten (önce Cloudflare) verilir
# 3) sistem DNS: yalnızca kullanıcı Ayarlar bölümünden seçerse Cloudflare kullanır
# 4) proxy     : 127.0.0.1:443'te dinler, ClientHello'yu operatörün okuyamayacağı şekilde gönderir
# 5) özel alan adı: -CustomDomains listesi hosts + DNS kuralı (EMYDPI:ozel) + proxy'ye eklenir; yalnız HTTPS/443

param(
    [ValidateSet('install', 'uninstall', 'start', 'stop', 'status', 'statusjson', 'test', 'log', 'clearlog', 'fixdiscord', 'cfdns', 'resetdns')]
    [string]$Action = 'status',
    # auto: hattına uyan yöntemi kendisi bulur. Diğerleri tek yöntemi zorlar.
    [ValidateSet('auto', 'splitsni', 'split2', 'tlsrec', 'tlsrecmid', 'tlsrec2', 'oob2', 'oob', 'oobmid', 'oobdis', 'disoob', 'disoobsni', 'splitdis', 'oobtls', 'disordersni', 'disordertls', 'disorder', 'recfrag', 'multi', 'frag')]
    [string]$Mode = 'auto',
    # Virgülle ayrılmış: Discord,Roblox,Steam,Epic,Wattpad. Boş bırakılırsa mevcut kurulum (yoksa Discord ve Roblox) kullanılır.
    [string]$Services = '',
    # Virgül/satır/boşlukla ayrılmış özel alan adları (ör. example.com). Hiç verilmezse kayıtlı liste korunur; boş metin bilerek verilirse temizler.
    [string]$CustomDomains,
    # Yeni siteler otomatik taranır. Kayıtlı bir siteyi tekrar taramak için alan adını ver.
    [string]$RefreshCdn,
    # Kayıtlı olanlar dahil her siteyi bir kez tara.
    [switch]$RefreshAllCdn,
    # Aşağıdakiler boş bırakılırsa mevcut kurulumun ayarı korunur.
    # Şifreli DNS tercihi. Seçilen sunucu cevap vermezse diğerleri yine denenir.
    [ValidateSet('', 'auto', 'cloudflare', 'google', 'adguard', 'quad9')]
    [string]$Dns = '',
    # Discord güncelleme köprüsü
    [ValidateSet('', 'on', 'off')]
    [string]$Bridge = '',
    # Bildirim alanı simgesi
    [ValidateSet('', 'on', 'off')]
    [string]$Tray = '',
    # normal: tüm bağlantılar, problems: yalnızca sorunlar
    [ValidateSet('', 'normal', 'problems')]
    [string]$LogLevel = '',
    # İşlemden sonra Discord'u yeniden başlatma
    [switch]$NoAppRestart,
    # Çakışan program bulunursa soru sorma
    [switch]$NoPrompt,
    # Çakışan programları sormadan durdur (arayüz onay aldıktan sonra kullanır)
    [switch]$StopConflicts,
    # Önceki sürümlerle komut satırı uyumluluğu. Kurulum zaten sistem DNS ayarını korur.
    [switch]$SkipSystemDns
)

# Çıkış kodları: 0 tamam, 1 beklenmeyen hata, 2 hosts engellendi, 3 desteklenmeyen Windows, 4 port dolu,
#                5 internet yok, 6 engel aşılamadı, 7 proxy başlamadı
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch { }
$Dir        = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProxyPs1   = Join-Path $Dir 'emydpi-proxy.ps1'
$ProxyCs    = Join-Path $Dir 'emydpi-proxy.cs'
$ProxyExe   = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$ServiceName = 'EMYDPIProxy'
$ServiceDir  = Join-Path $env:ProgramFiles 'EMYDPI'
$ServiceExe  = Join-Path $ServiceDir 'emy-service.exe'
$ServiceData = Join-Path $ServiceDir 'Data'
$ServiceConf = Join-Path $ServiceDir 'service.conf'
$TrayTask    = 'EMYDPI Tray'
$DataDir     = if (Test-Path -LiteralPath $ServiceExe) { $ServiceData } else { $Dir }
$LogFile    = Join-Path $DataDir 'emydpi.log'
$StateFile  = Join-Path $DataDir 'emydpi-strategy.txt'
$DnsCache   = Join-Path $DataDir 'emydpi-dns.txt'
$DnsBackup  = Join-Path $Dir 'emydpi-sysdns.json'
$ReportFile = Join-Path $Dir 'emydpi-rapor.txt'
$TaskName   = 'EMYDPI'
. (Join-Path $Dir 'emydpi-service-install.ps1')
$DnsIp      = '127.53.53.53'      # yerel DNS adresi (127.0.0.1:53 kullanan programlarla çakışmasın diye)
$UpdateBridgePort = 44380
$UpdateBridgeUrl  = "http://127.0.0.1:$UpdateBridgePort/"
$HostsPath  = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
$HostsEnc   = [Text.Encoding]::GetEncoding(28591)   # baytları olduğu gibi korur
$Begin = '# >>> EMYDPI BASLANGIC (otomatik - elle duzenlemeyin)'
$End   = '# <<< EMYDPI BITIS'

function Ok([string]$t)   { Write-Host "[+] $t" -ForegroundColor Green }
function Info([string]$t) { Write-Host "[i] $t" -ForegroundColor Yellow }
function Bad([string]$t)  { Write-Host "[!] $t" -ForegroundColor Red }
function Step([string]$t) { Write-Host "# $t" -ForegroundColor Cyan }

$ServiceDomains = [ordered]@{
    Discord = @(
        'discord.com', 'www.discord.com', 'canary.discord.com', 'ptb.discord.com',
        'status.discord.com', 'support.discord.com', 'updates.discord.com', 'click.discord.com',
        'discord.gg', 'gateway.discord.gg', 'remote-auth-gateway.discord.gg',
        'discord.media', 'latency.discord.media',
        'discord.co', 'discord.new', 'discord.gift', 'discord.dev',
        'discordapp.com', 'www.discordapp.com', 'cdn.discordapp.com',
        'dl.discordapp.net', 'dl2.discordapp.net', 'stable.dl2.discordapp.net',
        'canary.dl2.discordapp.net', 'ptb.dl2.discordapp.net',
        'media.discordapp.net', 'router.discordapp.net',
        'images-ext-1.discordapp.net', 'images-ext-2.discordapp.net',
        'discordcdn.com'
        # Resim/dosya yükleme sunucusu (storage.googleapis.com) engelli değil: doğrudan gider, daha hızlı
    )
    # HTTPS içerikleri. Oyun sunucularının UDP bağlantıları değişmez.
    Roblox = @('roblox.com', 'ro.blox.com', 'rbxcdn.com', 'setup.rbxcdn.com', 'images.rbxcdn.com',
        'js.rbxcdn.com', 'css.rbxcdn.com', 'tr.rbxcdn.com', 'static.rbxcdn.com') +
        @(0..7 | ForEach-Object { "t$_.rbxcdn.com" }) + (@(
        'www', 'web', 'cdn.foundation', 'apis', 'apis.rcs', 'auth', 'users', 'accountsettings', 'accountinformation',
        'avatar', 'badges', 'catalog', 'chat', 'clientsettings', 'clientsettingscdn', 'contacts',
        'develop', 'economy', 'ecsv2', 'ephemeralcounters.api', 'friends', 'gamejoin', 'games',
        'groups', 'inventory', 'itemconfiguration', 'locale', 'notifications', 'premiumfeatures',
        'presence', 'privatemessages', 'realtime', 'realtime-signalr', 'thumbnails', 'trades',
        'translations', 'twostepverification', 'assetdelivery', 'assetgame', 'data', 'search',
        'followings', 'publish', 'metrics', 'lms', 'client-telemetry',
        'abtesting', 'adconfiguration', 'billing', 'setup', 'create', 'devforum', 'en.help',
        'voice', 'captcha', 'usermoderation', 'gamepersistence', 'share', 'talent', 'corp', 'blog',
        'pulsar', 'silver', 'contentstore', 'chatmoderation', 'groupsmoderation', 'textfilter',
        'gameinternationalization', 'engagementpayouts', 'economycreatorstats', 'midas', 'edge', 'events'
    ) | ForEach-Object { "$_.roblox.com" })
    Steam = @(
        'store.steampowered.com', 'www.steampowered.com', 'steampowered.com', 'api.steampowered.com',
        'login.steampowered.com', 'help.steampowered.com', 'checkout.steampowered.com', 'client-download.steampowered.com',
        'steamcommunity.com', 'www.steamcommunity.com', 'steamstatic.com', 'cdn.akamai.steamstatic.com',
        'store.akamai.steamstatic.com', 'community.akamai.steamstatic.com', 'community.cloudflare.steamstatic.com',
        'cdn.cloudflare.steamstatic.com', 'steamcdn-a.akamaihd.net', 'steamcommunity-a.akamaihd.net',
        'steamuserimages-a.akamaihd.net', 'steamstore-a.akamaihd.net', 'steamgames.com', 'steam-chat.com'
    )
    Epic = @(
        'epicgames.com', 'www.epicgames.com', 'store.epicgames.com', 'launcher.epicgames.com',
        'accounts.epicgames.com', 'auth.epicgames.com', 'download.epicgames.com', 'cdn1.epicgames.com',
        'cdn.epicgames.com', 'epicgamescdn.com', 'epicgames.dev', 'cdn2.unrealengine.com',
        'epicgames-download1.akamaized.net',
        'api.epicgames.dev', 'account-public-service-prod03.ol.epicgames.com',
        'datarouter.ol.epicgames.com', 'distro-gateway-prod.ol.epicgames.com',
        'content-download-egs.distro.on.epicgames.com', 'launcher-public-service-prod06.ol.epicgames.com',
        'catalog-public-service-prod06.ol.epicgames.com', 'entitlement-public-service-prod08.ol.epicgames.com',
        'launcher.store.epicgames.com', 'store-site-backend-static.ak.epicgames.com',
        'download2.epicgames.com', 'download3.epicgames.com', 'download4.epicgames.com'
    )
    Wattpad = @('wattpad.com', 'www.wattpad.com', 'api.wattpad.com', 'img.wattpad.com', 'a.wattpad.com', 'assets.wattpad.com', 'static.wattpad.com', 'covers.wattpad.com')
}
# DNS kuralı: bu adlar ve tüm alt alan adları
$ServiceZones = @{
    Discord = @('discord.com', 'discord.gg', 'discord.media', 'discord.co', 'discord.new', 'discord.gift',
                'discord.dev', 'discordapp.com', 'discordapp.net', 'discordcdn.com')
    Roblox  = @('roblox.com', 'ro.blox.com', 'rbxcdn.com')
    Steam   = @('steampowered.com', 'steamcommunity.com', 'steamstatic.com', 'steamcontent.com',
                'steamgames.com', 'steam-chat.com', 'steamdeck.com')
    Epic    = @('epicgames.com', 'epicgames.dev', 'epicgamescdn.com', 'epicgames-download1.akamaized.net', 'cdn2.unrealengine.com')
    Wattpad = @('wattpad.com')
}
$AllServices = @($ServiceDomains.Keys)

# ---------------- özel alan adları ----------------
# Virgül/satır/noktalı virgül/boşlukla ayrılmış listeyi doğrular; kanonik (küçük harf, punycode) adları sırayla döndürür.
function ConvertTo-CustomDomainList([string]$Raw) {
    if ([string]::IsNullOrWhiteSpace($Raw)) { return @() }
    $idn = New-Object Globalization.IdnMapping
    $seen = New-Object 'System.Collections.Generic.HashSet[string]'
    $out = New-Object 'System.Collections.Generic.List[string]'
    $lines = $Raw -split "`r?`n"
    for ($li = 0; $li -lt $lines.Count; $li++) {
        $parts = $lines[$li] -split '[\s,;]+'
        foreach ($part in $parts) {
            $rawPart = $part.Trim()
            if (-not $rawPart) { continue }
            $bad = ''
            if ($rawPart -match '://') { $bad = 'adres şeması (http:// gibi) kullanılamaz' }
            elseif ($rawPart -match '[/\\?#@]') { $bad = 'yol, sorgu veya özel karakter içeremez' }
            elseif ($rawPart -match ':') { $bad = 'port veya IPv6 adresi içeremez' }
            elseif ($rawPart -match '\*') { $bad = 'wildcard (*) kullanılamaz' }
            $d = $rawPart.ToLowerInvariant().TrimEnd('.')
            if (-not $bad -and -not $d) { $bad = 'boş' }
            if (-not $bad) {
                try { $d = $idn.GetAscii($d).ToLowerInvariant() } catch { $bad = 'geçersiz uluslararası karakter' }
            }
            if (-not $bad) {
                $labels = @($d -split '\.')
                if ($d.Length -gt 253) { $bad = '253 karakterden uzun' }
                elseif (@($labels | Where-Object { -not $_ }).Count) { $bad = 'boş etiket (..)' }
                elseif (@($labels | Where-Object { $_.Length -gt 63 }).Count) { $bad = 'etiket 63 karakterden uzun' }
                elseif ($labels.Count -lt 2) { $bad = 'en az iki etiketli olmalı (ör. example.com)' }
                elseif ($d -notmatch '^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$') { $bad = 'geçersiz karakter veya etiket başı/sonu tire' }
                else {
                    $ip = $null
                    $tld = $labels[$labels.Count - 1]
                    if ([Net.IPAddress]::TryParse($d, [ref]$ip)) { $bad = 'IP adresi olamaz' }
                    elseif ($tld -notmatch '[a-z]') { $bad = 'üst düzey alan adı en az bir harf içermeli' }
                }
            }
            if ($bad) { throw "Geçersiz özel alan adı '$rawPart' (satır $($li + 1)): $bad." }
            if ($seen.Add($d)) { $out.Add($d) }
        }
    }
    return $out.ToArray()
}

function Get-CustomDomains([string]$Raw) {
    return @(ConvertTo-CustomDomainList $Raw)
}

function Get-StoredCustomDomains {
    if (-not ($ServiceConf -and (Test-Path -LiteralPath $ServiceConf))) { return @() }
    $line = Get-Content -LiteralPath $ServiceConf -ErrorAction SilentlyContinue | Where-Object { $_ -like 'custom=*' } | Select-Object -First 1
    if (-not $line) { return @() }
    return @(ConvertTo-CustomDomainList ($line.Substring(7)))
}

# Otomatik kaynaklar "site|sunucu" çiftleridir. Aynı sunucu birkaç siteye bağlı olabilir.
function Resolve-CdnLinks([string[]]$Sites, [string[]]$Previous, [string]$Saved, [string]$RefreshSite, [switch]$RefreshAll) {
    # Her sitenin kayıtlarını ayrı tut. Aynı CDN farklı sitelerde kullanılabilir.
    $bySite = @{}
    foreach ($site in $Sites) { $bySite[$site] = [Collections.Generic.List[string]]::new() }
    foreach ($pair in ($Saved -split ',')) {
        $owner = ($pair -split '\|', 2)[0]
        if ($owner -and $bySite.ContainsKey($owner)) { $bySite[$owner].Add($pair) }
    }
    $pending = @($Sites | Where-Object { $RefreshAll -or $Previous -notcontains $_ -or $_ -eq $RefreshSite })
    if ($pending.Count) { Step "Otomatik CDN taraması · $($pending.Count) site" }
    # Her satırın hatası kendi sonucuyla sınırlı. Proxy tarama boyunca çalışır.
    $completed = 0
    for ($i = 0; $i -lt $pending.Count; $i += 4) {
        $jobs = [ordered]@{}
        for ($j = $i; $j -lt [Math]::Min($i + 4, $pending.Count); $j++) {
            $site = $pending[$j]
            try { $jobs[$site] = [EmyProxy]::FindResourcesAsync($site) }
            catch { $jobs[$site] = $null }
        }
        foreach ($site in $jobs.Keys) {
            $completed++
            $progress = "$completed/$($pending.Count) · $site"
            try {
                if (-not $jobs[$site]) { throw 'Tarama başlatılamadı.' }
                $found = @($jobs[$site].GetAwaiter().GetResult() | Where-Object { $_ -and $_ -ne $site -and $_ -ne "www.$site" } | Sort-Object -Unique)
                if ($found.Count) {
                    $bySite[$site].Clear()
                    foreach ($name in $found) { $bySite[$site].Add("$site|$name") }
                    Ok "$progress · $($found.Count) kaynak bulundu."
                } else {
                    Info "$progress · Yeni kaynak yok. Kayıtlı adres sayısı $($bySite[$site].Count)."
                }
            } catch {
                Info "$progress · CDN taraması tamamlanamadı. Kayıtlı adres sayısı $($bySite[$site].Count)."
            }
        }
    }
    $links = foreach ($site in $Sites) { $bySite[$site] }
    return ($links -join ',')
}

# ---------------- DNS kuralı (NRPT) ----------------
function Get-DnsRules { @(Get-DnsClientNrptRule -ErrorAction SilentlyContinue | Where-Object { $_.Comment -eq 'EMYDPI' }) }

function Remove-DnsRules {
    Get-DnsRules | ForEach-Object { try { Remove-DnsClientNrptRule -Name $_.Name -Force -ErrorAction Stop } catch { } }
}

function Set-DnsRules([string[]]$svc, [string[]]$custom = @(), [string[]]$exact = @()) {
    Remove-DnsRules
    $ns = @()
    if ($svc -and $svc.Count) {
        $ns = @($svc | ForEach-Object { $ServiceZones[$_] } | ForEach-Object { $_; ".$_" })
        Add-DnsClientNrptRule -Namespace $ns -NameServers $DnsIp -Comment 'EMYDPI' -DisplayName ('EMYDPI:' + ($svc -join ',')) | Out-Null
    }
    $cns = @($custom | Where-Object { $_ -and $ns -notcontains $_ } | ForEach-Object { $_; ".$_" })
    $cns += @($exact | Where-Object { $_ -and $ns -notcontains $_ -and $cns -notcontains $_ })
    if ($cns.Count) {
        Add-DnsClientNrptRule -Namespace $cns -NameServers $DnsIp -Comment 'EMYDPI' -DisplayName 'EMYDPI:ozel' | Out-Null
    }
}

# Kural gerçekten çalışıyor mu? hosts'ta olmayan bir alt alan adı sorulur.
function Test-DnsRules([string[]]$svc, [string[]]$custom = @()) {
    $zones = @()
    if ($svc -and $svc.Count -and $ServiceZones[$svc[0]]) { $zones += $ServiceZones[$svc[0]][0] }
    if ($custom -and $custom.Count) { $zones += $custom[0] }
    foreach ($zone in $zones) {
        $name = 'emydpi-' + (Get-Random -Maximum 999999) + '.' + $zone
        for ($i = 0; $i -lt 6; $i++) {
            try { if (([Net.Dns]::GetHostAddresses($name) | ForEach-Object { "$_" }) -contains '127.0.0.1') { return $true } } catch { }
            Start-Sleep -Milliseconds 500
            Clear-DnsClientCache -ErrorAction SilentlyContinue
        }
    }
    return $false
}

# ---------------- sistem DNS (Cloudflare 1.1.1.1 + şifreli DoH) ----------------
function Get-ActiveAdapters {
    @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object {
        $_.Status -eq 'Up' -and
        ($_.HardwareInterface -eq $true -or $_.InterfaceDescription -match 'Wi-Fi|Wireless|Ethernet|Realtek|Intel|Killer') -and
        $_.Name -notmatch 'Loopback|vEthernet|WSL|Hyper-V|TAP|TUN|VPN|WARP|ZeroTier|Tailscale'
    })
}

function SystemDns-IsCloudflare {
    $adapters = @(Get-ActiveAdapters)
    if ($adapters.Count -eq 0) { return $false }
    foreach ($a in $adapters) {
        $v4 = @(Get-DnsClientServerAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
                ForEach-Object { $_.ServerAddresses })
        if ($v4 -contains '1.1.1.1') { return $true }
    }
    return $false
}

function Enable-CloudflareDoh {
    if (-not (Get-Command Add-DnsClientDohServerAddress -ErrorAction SilentlyContinue)) { return $false }
    $ok = $false
    foreach ($ip in @('1.1.1.1', '1.0.0.1', '2606:4700:4700::1111', '2606:4700:4700::1001')) {
        try {
            $ex = Get-DnsClientDohServerAddress -ServerAddress $ip -ErrorAction SilentlyContinue
            if ($ex) {
                Set-DnsClientDohServerAddress -ServerAddress $ip -DohTemplate 'https://cloudflare-dns.com/dns-query' -AllowFallbackToUdp $true -AutoUpgrade $true -ErrorAction Stop | Out-Null
            } else {
                Add-DnsClientDohServerAddress -ServerAddress $ip -DohTemplate 'https://cloudflare-dns.com/dns-query' -AllowFallbackToUdp $true -AutoUpgrade $true -ErrorAction Stop | Out-Null
            }
            $ok = $true
        } catch { }
    }
    return $ok
}

function Restore-SystemDns {
    if (Test-Path $DnsBackup) {
        try {
            $items = @(Get-Content $DnsBackup -Raw -Encoding UTF8 | ConvertFrom-Json)
            foreach ($it in $items) {
                $id = [int]$it.ifIndex
                $v4 = @($it.v4 | Where-Object { $_ })
                $v6 = @($it.v6 | Where-Object { $_ })
                if ($v4.Count -gt 0) { Set-DnsClientServerAddress -InterfaceIndex $id -ServerAddresses $v4 -ErrorAction SilentlyContinue }
                else { Set-DnsClientServerAddress -InterfaceIndex $id -ResetServerAddresses -ErrorAction SilentlyContinue }
                if ($v6.Count -gt 0) { Set-DnsClientServerAddress -InterfaceIndex $id -ServerAddresses $v6 -ErrorAction SilentlyContinue }
            }
        } catch { }
        Remove-Item $DnsBackup -Force -ErrorAction SilentlyContinue
    } else {
        foreach ($a in @(Get-ActiveAdapters)) {
            $v4 = @(Get-DnsClientServerAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
                    ForEach-Object { $_.ServerAddresses })
            if ($v4 -contains '1.1.1.1') {
                Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ResetServerAddresses -ErrorAction SilentlyContinue
            }
        }
    }
    Clear-DnsClientCache -ErrorAction SilentlyContinue
}

function Set-CloudflareSystemDns {
    $adapters = @(Get-ActiveAdapters)
    if ($adapters.Count -eq 0) {
        Info 'Aktif ağ bağdaştırıcısı bulunamadı; sistem DNS değiştirilmedi.'
        return $false
    }
    if (-not (Test-Path $DnsBackup)) {
        $bak = @()
        foreach ($a in $adapters) {
            $v4 = @(Get-DnsClientServerAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
                    ForEach-Object { $_.ServerAddresses })
            $v6 = @(Get-DnsClientServerAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv6 -ErrorAction SilentlyContinue |
                    ForEach-Object { $_.ServerAddresses })
            $bak += [pscustomobject]@{ ifIndex = $a.ifIndex; name = $a.Name; v4 = $v4; v6 = $v6 }
        }
        try { [IO.File]::WriteAllText($DnsBackup, ($bak | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false)) } catch { }
    }
    $dohOk = Enable-CloudflareDoh
    foreach ($a in $adapters) {
        try {
            $hasV6 = [bool](Get-NetIPAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv6 -ErrorAction SilentlyContinue |
                            Where-Object { $_.PrefixOrigin -ne 'WellKnown' -and $_.IPAddress -notlike 'fe80*' })
            $servers = @('1.1.1.1', '1.0.0.1')
            if ($hasV6) { $servers += @('2606:4700:4700::1111', '2606:4700:4700::1001') }
            Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ServerAddresses $servers -ErrorAction Stop
        } catch {
            Info "$($a.Name) DNS ayarı güncellenemedi: $($_.Exception.Message)"
        }
    }
    Clear-DnsClientCache -ErrorAction SilentlyContinue
    $verified = $false
    for ($i = 0; $i -lt 2 -and -not $verified; $i++) {
        foreach ($testName in @('cloudflare.com', 'google.com')) {
            try {
                $r = Resolve-DnsName -Name $testName -Type A -DnsOnly -ErrorAction Stop
                if ($r) { $verified = $true; break }
            } catch { }
        }
        if (-not $verified) { Start-Sleep -Milliseconds 500 }
    }
    if (-not $verified) {
        Restore-SystemDns
        Info 'Cloudflare sistem DNS bu hatta yanıt vermedi; internet kesilmesin diye eski DNS ayarına dönüldü.'
        return $false
    }
    if ($dohOk) { Ok 'Sistem DNS Cloudflare (1.1.1.1 / 1.0.0.1 + şifreli DoH) olarak ayarlandı.' }
    else { Ok 'Sistem DNS Cloudflare (1.1.1.1 / 1.0.0.1) olarak ayarlandı.' }
    return $true
}

# ---------------- servisler ----------------
function Get-InstalledServices {
    if ($ServiceConf -and (Test-Path -LiteralPath $ServiceConf)) {
        $line = Get-Content -LiteralPath $ServiceConf -ErrorAction SilentlyContinue | Where-Object { $_ -like 'services=*' } | Select-Object -First 1
        if ($line) {
            $selected = ($line.Substring(9) -split ',')
            return @($AllServices | Where-Object { $selected -contains $_ })
        }
    }
    $m = [regex]::Match((Read-Hosts), '# Servisler: ([A-Za-z, ]+)')
    if ($m.Success) {
        $selected = @($m.Groups[1].Value -split '\s*,\s*' | Where-Object { $_ })
        return @($AllServices | Where-Object { $selected -contains $_ })
    }
    if (Hosts-Active) { return @('Discord') }   # v1.0.0 kurulumu
    $r = Get-DnsRules | Where-Object { $_.DisplayName -ne 'EMYDPI:ozel' } | Select-Object -First 1
    if ($r -and $r.DisplayName -match '^EMYDPI:(.+)$') {
        $selected = @($Matches[1] -split ',' | Where-Object { $_ })
        return @($AllServices | Where-Object { $selected -contains $_ })
    }
    return @()
}

function Resolve-Services {
    if ($Services) {
        $list = @($Services -split '\s*,\s*' | Where-Object { $_ })
    } else {
        $list = Get-InstalledServices
        if ($list.Count -eq 0) { $list = @('Discord','Roblox') }
    }
    $wrong = $list | Where-Object { $AllServices -notcontains $_ }
    if ($wrong) { throw "Bilinmeyen servis: $($wrong -join ', '). Geçerli: $($AllServices -join ', ')" }
    return @($AllServices | Where-Object { $list -contains $_ })
}

# ---------------- hosts ----------------
function Read-Hosts { if (Test-Path $HostsPath) { [IO.File]::ReadAllText($HostsPath, $HostsEnc) } else { '' } }
function Hosts-Active { (Read-Hosts) -match [regex]::Escape($Begin) }

function Remove-Block([string]$text) {
    $pattern = '(?s)\r?\n?' + [regex]::Escape($Begin) + '.*?' + [regex]::Escape($End) + '\r?\n?'
    return [regex]::Replace($text, $pattern, "`r`n").TrimEnd() + "`r`n"
}

# Yazabildiyse $true. Antivirüs engellerse $false.
function Write-Hosts([string]$text) {
    $backup = "$HostsPath.emydpi.bak"
    try { if ((Test-Path $HostsPath) -and -not (Test-Path $backup)) { Copy-Item $HostsPath $backup -Force } } catch { }
    try { (Get-Item $HostsPath).IsReadOnly = $false } catch { }
    for ($i = 0; $i -lt 3; $i++) {
        try { [IO.File]::WriteAllText($HostsPath, $text, $HostsEnc); return $true }
        catch [UnauthorizedAccessException] { return $false }
        catch [IO.IOException] { Start-Sleep -Milliseconds 400 }      # dosya o an kullanımda
    }
    return $false
}

function Show-HostsBlocked {
    Bad 'Windows hosts dosyasına yazılamadı.'
    $av = @()
    try { $av = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct |
                  Where-Object { $_.displayName -ne 'Windows Defender' } | ForEach-Object { $_.displayName } | Select-Object -Unique) } catch { }
    if ($av.Count) { Info ('Yüklü güvenlik yazılımları: ' + ($av -join ', ') + '. Koruma geçmişini kontrol et.') }
}

# hosts'ta EMYDPI bloğu dışında aynı alan adları için kayıt (eski araçlardan) varsa EMYDPI'yi ezer
function Remove-ForeignEntries([string]$text, [string[]]$domains) {
    $set = @{}
    $domains | ForEach-Object { $set[$_.ToLower()] = 1 }
    $removed = 0
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($l in ($text -split "`r?`n")) {
        $t = $l.Trim()
        if ($t -and -not $t.StartsWith('#')) {
            $names = @(($t -split '#')[0].Trim() -split '\s+' | Select-Object -Skip 1)
            if (@($names | Where-Object { $set.ContainsKey($_.ToLower()) }).Count -gt 0) { $removed++; continue }
        }
        $out.Add($l)
    }
    return @{ Text = ($out -join "`r`n"); Removed = $removed }
}

# ---------------- proxy ----------------
function Get-ProxyProcs {
    @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
      Where-Object { $_.CommandLine -like '*emydpi-proxy.ps1*' })
}
function Proxy-Running { @(Get-ProxyProcs).Count -gt 0 }

function Get-ProxyService {
    Get-CimInstance Win32_Service -Filter "Name='$ServiceName'" -ErrorAction SilentlyContinue
}

function Get-ProxyPids {
    $ids = @(Get-ProxyProcs | ForEach-Object { [int]$_.ProcessId })
    $service = Get-ProxyService
    if ($service -and $service.ProcessId -gt 0) { $ids += [int]$service.ProcessId }
    return $ids
}

function Proxy-Ready {
    $service = Get-ProxyService
    if ($service) {
        if (-not (Test-ProxyServiceOwner $service) -or $service.State -ne 'Running' -or $service.ProcessId -le 0) { return $false }
        $ids = @([int]$service.ProcessId)
    } else { $ids = @(Get-ProxyPids) }
    if (-not $ids.Count) { return $false }
    $listeners = @(Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort 443 -State Listen -ErrorAction SilentlyContinue)
    return [bool](@($listeners | Where-Object { $ids -contains [int]$_.OwningProcess }).Count)
}

function Test-UpdateBridgeReady {
    $ids = @(Get-ProxyPids)
    if (-not $ids.Count) { return $false }
    $listeners = @(Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort $UpdateBridgePort -State Listen -ErrorAction SilentlyContinue)
    return [bool](@($listeners | Where-Object { $ids -contains [int]$_.OwningProcess }).Count)
}

function Stop-Proxy {
    $service = Get-ProxyService
    if ($service -and -not (Test-ProxyServiceOwner $service)) { throw 'Farklı bir hizmet durdurulmayacak.' }
    if ($service -and $service.State -ne 'Stopped') { Stop-Service -Name $ServiceName -Force -ErrorAction Stop }
    try { Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue } catch { }
    Get-ProxyProcs | ForEach-Object { try { Stop-Process -Id $_.ProcessId -Force } catch { } }
}

function Get-ProxyArgs([string[]]$SelectedServices = @(Get-InstalledServices), [string[]]$CustomList = @(Get-StoredCustomDomains)) {
    if (-not $SelectedServices) { $SelectedServices = @('Discord','Roblox') }
    $line = "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$ProxyPs1`" -Mode $Mode -Services $($SelectedServices -join ',')"
    if ($CustomList -and $CustomList.Count) { $line += " -CustomDomains `"$($CustomList -join ',')`"" }
    return $line
}

function Get-TaskHealth($task, [string]$proxyPath) {
    if ($null -eq $task) { return 'missing' }
    if ([string]$task.State -eq 'Disabled' -or $task.Settings.Enabled -eq $false) { return 'disabled' }
    if (-not (Test-Path -LiteralPath $proxyPath -PathType Leaf)) { return 'files' }
    $actions = @($task.Actions)
    $fileArg = '-File "' + $proxyPath + '"'
    $expectedExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if ($actions.Count -ne 1 -or
        ([string]$actions[0].Execute).Trim('"') -ine $expectedExe -or
        ([string]$actions[0].Arguments).IndexOf($fileArg, [StringComparison]::OrdinalIgnoreCase) -lt 0) { return 'action' }
    $triggers = @($task.Triggers | Where-Object { $_.Enabled -ne $false -and $_.CimClass.CimClassName -eq 'MSFT_TaskLogonTrigger' })
    if (-not $triggers.Count) { return 'trigger' }
    if ($task.Settings.RestartCount -gt 255 -or $task.Settings.ExecutionTimeLimit -ne 'PT0S' -or
        $task.Settings.StopIfGoingOnBatteries -eq $true -or $task.Settings.DisallowStartIfOnBatteries -eq $true) { return 'settings' }
    return ''
}

function New-ProxyTaskSettings {
    New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries `
        -DontStopIfGoingOnBatteries -StartWhenAvailable -RestartCount 5 -RestartInterval (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew
}

function Wait-ProxyTaskStopped {
    for ($i = 0; $i -lt 32; $i++) {
        $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        if (($null -eq $task -or [string]$task.State -notin @('Running', 'Queued')) -and -not (Proxy-Running)) { return $true }
        Start-Sleep -Milliseconds 250
    }
    return $false
}

function Start-Proxy {
    try {
        $service = Get-ProxyService
        if (-not (Test-ProxyServiceHealth $service)) { Bad 'Windows hizmeti eksik veya hatalı. Kur / Onar seçeneğini kullan.'; return $false }
        Start-Service -Name $ServiceName -ErrorAction Stop
    } catch { Bad ("Proxy başlatılamadı: " + $_.Exception.Message); return $false }
    for ($i = 0; $i -lt 40; $i++) {
        Start-Sleep -Milliseconds 500
        if (Proxy-Ready) {
            Ok 'Windows arka plan hizmeti çalışıyor.'
            return $true
        }
    }
    Bad 'Proxy başlamadı.'
    Info 'Windows Güvenliği koruma geçmişini ve 443 portunu kullanan işlemi kontrol et. Paketi resmî sürümün SHA-256 değeriyle doğrula.'
    return $false
}

function Get-InteractiveTaskUser {
    # UAC farklı yönetici kimliğiyle açılmışsa görevi oturumun masaüstü kullanıcısına bağla.
    $session = [Diagnostics.Process]::GetCurrentProcess().SessionId
    $shells = @(Get-CimInstance Win32_Process -Filter "Name='explorer.exe' AND SessionId=$session" -ErrorAction SilentlyContinue)
    foreach ($shell in $shells) {
        try {
            $owner = Invoke-CimMethod -InputObject $shell -MethodName GetOwner -ErrorAction Stop
            if ($owner.ReturnValue -eq 0 -and $owner.User -and $owner.Domain) { return "$($owner.Domain)\$($owner.User)" }
        } catch { }
    }
    return [Security.Principal.WindowsIdentity]::GetCurrent().Name
}

function Register-Task([string[]]$SelectedServices) {
    $act       = New-ScheduledTaskAction -Execute $ProxyExe -Argument (Get-ProxyArgs $SelectedServices) -WorkingDirectory $Dir
    $user      = Get-InteractiveTaskUser
    $trigger   = New-ScheduledTaskTrigger -AtLogOn -User $user
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    $settings  = New-ProxyTaskSettings
    $registered = Register-ScheduledTask -TaskName $TaskName -Action $act -Trigger $trigger -Principal $principal `
        -Settings $settings -Description 'EMYDPI - Discord/Roblox/Steam/Epic/Wattpad erişim proxy''si' -Force -ErrorAction Stop
    $health = Get-TaskHealth $registered $ProxyPs1
    if ($health) { throw "Otomatik başlatma görevi doğrulanamadı ($health). Onar ile yeniden dene." }
    Ok 'Arka plan bağlantısı oturum açıldığında kendiliğinden başlayacak.'
}

# ---------------- uygulamalar ----------------
function Get-DiscordAppDataRoots {
    $roots = New-Object System.Collections.Generic.List[string]
    if ($env:APPDATA -and (Test-Path -LiteralPath $env:APPDATA)) { $roots.Add($env:APPDATA) }
    try {
        $session = [Diagnostics.Process]::GetCurrentProcess().SessionId
        $shells = @(Get-CimInstance Win32_Process -Filter "Name='explorer.exe' AND SessionId=$session" -ErrorAction SilentlyContinue)
        foreach ($shell in $shells) {
            $sidRes = Invoke-CimMethod -InputObject $shell -MethodName GetOwnerSid -ErrorAction SilentlyContinue
            if ($sidRes -and $sidRes.ReturnValue -eq 0 -and $sidRes.Sid) {
                $prof = (Get-ItemProperty -Path ("HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\" + $sidRes.Sid) -Name ProfileImagePath -ErrorAction SilentlyContinue).ProfileImagePath
                if ($prof) {
                    $roaming = Join-Path $prof 'AppData\Roaming'
                    if ((Test-Path -LiteralPath $roaming) -and -not ($roots | Where-Object { $_ -ieq $roaming })) { $roots.Add($roaming) }
                }
            }
        }
    } catch { }
    return @($roots)
}

function Get-DiscordSettingsPaths([string[]]$Roots = @(Get-DiscordAppDataRoots)) {
    $paths = New-Object System.Collections.Generic.List[string]
    foreach ($root in $Roots) {
        foreach ($ch in @('discord', 'discordptb', 'discordcanary')) {
            $dir = Join-Path $root $ch
            if (Test-Path -LiteralPath $dir -PathType Container) {
                $p = Join-Path $dir 'settings.json'
                if (-not ($paths | Where-Object { $_ -ieq $p })) { $paths.Add($p) }
            }
        }
    }
    return @($paths)
}

# Yeni Discord istemcisi (phoenix) ve kurulum programı (updater_bootstrap.exe) settings.json'a bakmaz.
# Güncelleme adresini kurulum kökündeki launcher_settings.toml dosyasından okur.
function Get-DiscordLauncherPaths([string[]]$Roots = @(Get-DiscordAppDataRoots)) {
    $paths = New-Object System.Collections.Generic.List[string]
    foreach ($root in $Roots) {
        $local = Join-Path (Split-Path -Parent $root) 'Local'
        foreach ($ch in @('Discord', 'DiscordPTB', 'DiscordCanary')) {
            $dir = Join-Path $local $ch
            if (Test-Path -LiteralPath $dir -PathType Container) {
                $p = Join-Path $dir 'launcher_settings.toml'
                if (-not ($paths | Where-Object { $_ -ieq $p })) { $paths.Add($p) }
            }
        }
    }
    return @($paths)
}

# Yalnızca new_update_endpoint satırına dokunur. Kullanıcının kendi adresi varsa değiştirmez.
# Döner: yeni içerik, değişiklik gerekmiyorsa $null
function Edit-LauncherSettings([string]$Text, [bool]$UseBridge) {
    $line = '(?m)^[ \t]*new_update_endpoint[ \t]*=[ \t]*(?:"(?<v>[^"\r\n]*)"|''(?<v>[^''\r\n]*)'')[^\r\n]*(?:\r?\n|\z)'
    $m = [regex]::Match($Text, $line)
    if (-not $m.Success -and $Text -match '(?m)^[ \t]*new_update_endpoint\b') { return $null }
    $ours = $m.Success -and $m.Groups['v'].Value -like "http://127.0.0.1:$UpdateBridgePort*"
    $default = $m.Success -and $m.Groups['v'].Value.TrimEnd('/') -ieq 'https://updates.discord.com'
    if (-not $UseBridge) {
        if ($ours) { return $Text.Remove($m.Index, $m.Length) }
        return $null
    }
    if ($m.Success -and -not $ours -and -not $default) { return $null }
    if ($ours -and $m.Groups['v'].Value -eq $UpdateBridgeUrl) { return $null }
    if ($m.Success) { $Text = $Text.Remove($m.Index, $m.Length) }
    # Anahtar, olası bir [tablo] başlığının altına düşmesin diye en üste yazılır.
    return "new_update_endpoint = `"$UpdateBridgeUrl`"`n" + $Text
}

function Set-DiscordLauncherSettings([bool]$UseBridge, [string[]]$LauncherPaths = @(Get-DiscordLauncherPaths)) {
    $updated = 0
    foreach ($path in $LauncherPaths) {
        try {
            $exists = Test-Path -LiteralPath $path -PathType Leaf
            if (-not $exists -and -not $UseBridge) { continue }
            $text = if ($exists) { [IO.File]::ReadAllText($path) } else { '' }
            $new = Edit-LauncherSettings $text $UseBridge
            if ($null -eq $new) { continue }
            if (-not $new.Trim()) { Remove-Item -LiteralPath $path -Force }
            else { [IO.File]::WriteAllText($path, $new, [Text.UTF8Encoding]::new($false)) }
            $updated++
        } catch { Info "Discord başlatıcı ayarı güncellenemedi ($path): $($_.Exception.Message)" }
    }
    return $updated
}

function Update-DiscordSettings {
    $use = Test-UpdateBridgeReady
    $n = Set-DiscordLauncherSettings $use
    if ($n -gt 0 -and $use) { Ok 'Discord yeni istemcisi ve kurulum programı yerel güncelleme köprüsüne bağlandı.' }
    Set-DiscordUpdateSettings -UseBridge $use
}

function Clear-DiscordSettings {
    $null = Set-DiscordLauncherSettings $false
    Restore-DiscordUpdateSettings
}

function Write-DiscordSettingsJson([string]$Path, $Obj) {
    $json = $Obj | ConvertTo-Json -Depth 10
    $tmp = "$Path.emydpi.tmp"
    [IO.File]::WriteAllText($tmp, $json + "`r`n", [Text.UTF8Encoding]::new($false))
    [IO.File]::Copy($tmp, $Path, $true)
    Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
}

function Set-DiscordUpdateSettings([bool]$UseBridge = (Test-UpdateBridgeReady), [string[]]$SettingsPaths = @(Get-DiscordSettingsPaths)) {
    $updated = 0
    foreach ($path in $SettingsPaths) {
        try {
            $obj = $null
            if (Test-Path -LiteralPath $path -PathType Leaf) {
                $raw = [IO.File]::ReadAllText($path, [Text.UTF8Encoding]::new($false))
                if ([string]::IsNullOrWhiteSpace($raw)) { $obj = [pscustomobject]@{} }
                else { $obj = $raw | ConvertFrom-Json }
            } else {
                $obj = [pscustomobject]@{}
            }
            if ($null -eq $obj -or $obj -isnot [PSCustomObject]) { continue }

            $changed = $false
            $curEp = if ($null -ne $obj.PSObject.Properties['NEW_UPDATE_ENDPOINT']) { [string]$obj.NEW_UPDATE_ENDPOINT } else { '' }
            $isDefaultOrOurs = [string]::IsNullOrWhiteSpace($curEp) -or
                               $curEp -ieq 'https://updates.discord.com/' -or
                               $curEp -ieq 'https://updates.discord.com' -or
                               $curEp -like "http://127.0.0.1:$UpdateBridgePort*"

            if ($UseBridge) {
                if ($isDefaultOrOurs -and $curEp -ne $UpdateBridgeUrl) {
                    $obj | Add-Member -NotePropertyName 'NEW_UPDATE_ENDPOINT' -NotePropertyValue $UpdateBridgeUrl -Force
                    $changed = $true
                }
            } else {
                if ($curEp -like "http://127.0.0.1:$UpdateBridgePort*") {
                    $obj.PSObject.Properties.Remove('NEW_UPDATE_ENDPOINT')
                    $changed = $true
                }
            }

            $deadlineTarget = if ($UseBridge) { 8000 } else { 5000 }
            $hasDeadline = $null -ne $obj.PSObject.Properties['DESKTOP_TTI_UPDATE_CHECK_DEADLINE_MS']
            $curDeadline = if ($hasDeadline) { $obj.DESKTOP_TTI_UPDATE_CHECK_DEADLINE_MS } else { 0 }
            $wasManaged = ($null -ne $obj.PSObject.Properties['EMYDPI_MANAGED_UPDATE']) -and [bool]$obj.EMYDPI_MANAGED_UPDATE
            if (-not $hasDeadline -or $curDeadline -le 0 -or ($wasManaged -and $curDeadline -ne $deadlineTarget)) {
                $obj | Add-Member -NotePropertyName 'DESKTOP_TTI_UPDATE_CHECK_DEADLINE_MS' -NotePropertyValue $deadlineTarget -Force
                $obj | Add-Member -NotePropertyName 'EMYDPI_MANAGED_UPDATE' -NotePropertyValue $true -Force
                $changed = $true
            } elseif ($UseBridge -and $curEp -eq $UpdateBridgeUrl -and -not $wasManaged) {
                $obj | Add-Member -NotePropertyName 'EMYDPI_MANAGED_UPDATE' -NotePropertyValue $true -Force
                $changed = $true
            }

            if ($changed) {
                Write-DiscordSettingsJson $path $obj
                $updated++
            }
        } catch {
            Info "Discord ayarı güncellenemedi ($path): $($_.Exception.Message)"
        }
    }
    if ($updated -gt 0) {
        if ($UseBridge) { Ok 'Discord masaüstü güncelleyicisi yerel TLS 1.3 köprüsüne bağlandı.' }
        else { Ok 'Discord masaüstü açılış zaman aşımı (TLS 1.3 fail-open) ayarlandı.' }
    }
}

function Restore-DiscordUpdateSettings([string[]]$SettingsPaths = @(Get-DiscordSettingsPaths)) {
    $restored = 0
    foreach ($path in $SettingsPaths) {
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        try {
            $raw = [IO.File]::ReadAllText($path, [Text.UTF8Encoding]::new($false))
            if ([string]::IsNullOrWhiteSpace($raw)) { continue }
            $obj = $raw | ConvertFrom-Json
            if ($null -eq $obj -or $obj -isnot [PSCustomObject]) { continue }

            $changed = $false
            if ($null -ne $obj.PSObject.Properties['NEW_UPDATE_ENDPOINT'] -and ([string]$obj.NEW_UPDATE_ENDPOINT) -like "http://127.0.0.1:$UpdateBridgePort*") {
                $obj.PSObject.Properties.Remove('NEW_UPDATE_ENDPOINT')
                $changed = $true
            }
            $wasManaged = ($null -ne $obj.PSObject.Properties['EMYDPI_MANAGED_UPDATE']) -and [bool]$obj.EMYDPI_MANAGED_UPDATE
            if ($wasManaged) {
                if ($null -ne $obj.PSObject.Properties['DESKTOP_TTI_UPDATE_CHECK_DEADLINE_MS']) {
                    $obj.PSObject.Properties.Remove('DESKTOP_TTI_UPDATE_CHECK_DEADLINE_MS')
                }
                $obj.PSObject.Properties.Remove('EMYDPI_MANAGED_UPDATE')
                $changed = $true
            }
            if ($changed) {
                Write-DiscordSettingsJson $path $obj
                $restored++
            }
        } catch { }
    }
    if ($restored -gt 0) { Ok 'Discord güncelleme ayarları varsayılana döndürüldü.' }
}

function Restart-Discord {
    $folder = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Discord Inc'
    $running = @(Get-Process -Name 'Discord', 'DiscordCanary', 'DiscordPTB' -ErrorAction SilentlyContinue | ForEach-Object { $_.ProcessName } | Select-Object -Unique)
    Get-Process -Name 'Discord', 'DiscordCanary', 'DiscordPTB', 'Update' -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -like '*Discord*' } | ForEach-Object { try { Stop-Process -Id $_.Id -Force } catch { } }
    if ($running.Count -eq 0) { $running = @('Discord') }
    Start-Sleep 1
    $started = $false
    foreach ($n in $running) {
        $lnk = Join-Path $folder ((@{ Discord = 'Discord'; DiscordCanary = 'Discord Canary'; DiscordPTB = 'Discord PTB' }[$n]) + '.lnk')
        # explorer üzerinden: Discord yönetici olarak değil, normal kullanıcı olarak açılsın
        if (Test-Path $lnk) { Start-Process explorer.exe -ArgumentList "`"$lnk`""; $started = $true }
    }
    if ($started) { Ok 'Discord yeniden açılıyor.' } else { Info 'Discord uygulaması bulunamadı. Kuruluysa kendin aç, tarayıcıdan da girebilirsin.' }
}

function Restart-Apps([string[]]$svc) {
    if ($svc -contains 'Discord') { Restart-Discord }
    if ($svc -contains 'Roblox') {
        if (@(Get-Process -Name 'RobloxPlayerBeta', 'RobloxStudioBeta' -ErrorAction SilentlyContinue).Count) {
            Info 'Roblox açık: kapatıp yeniden aç.'
        } else { Ok 'Roblox hazır, açabilirsin.' }
    }
    $hasSteam = $svc -contains 'Steam'
    $hasEpic  = $svc -contains 'Epic'
    if ($hasSteam -and $hasEpic) { Info 'Steam/Epic açıksa kapatıp yeniden aç.' }
    elseif ($hasSteam) { Info 'Steam açıksa kapatıp yeniden aç.' }
    elseif ($hasEpic) { Info 'Epic açıksa kapatıp yeniden aç.' }
}

# ---------------- ön kontroller ----------------
function Test-Windows {
    $v = [Environment]::OSVersion.Version
    if ($v.Major -lt 10 -or $v.Build -lt 17763) {
        Bad "Bu Windows sürümü desteklenmiyor ($v). Windows 10 (1809 ve sonrası) veya Windows 11 gerekli."
        exit 3
    }
    if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
        Bad 'PowerShell bu bilgisayarda kısıtlanmış (şirket/okul kuralı). EMYDPI burada çalışamaz.'
        exit 3
    }
}

# GoodbyeDPI, zapret vb. aynı anda çalışırsa trafiği ikisi birden değiştirir ve bağlantı bozulur
$ConflictPattern = 'goodbyedpi|zapret|winws|spoofdpi|byedpi|ciadpi|greentunnel|powertunnel|dpiscord|nodpi|splitwire|dpi-?tunnel|windivert'

function Get-Conflicts {
    $list = @()
    Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match $ConflictPattern } |
        ForEach-Object { $list += [pscustomobject]@{ Kind = 'program'; Name = $_.ProcessName; Info = $_.Id } }
    Get-CimInstance Win32_Service -ErrorAction SilentlyContinue |
        Where-Object { ($_.Name -match $ConflictPattern -or $_.DisplayName -match $ConflictPattern) -and ($_.State -eq 'Running' -or $_.StartMode -ne 'Disabled') } |
        ForEach-Object { $list += [pscustomobject]@{ Kind = 'servis'; Name = $_.Name; Info = $_.State } }
    Get-CimInstance Win32_SystemDriver -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match 'windivert' -and $_.State -eq 'Running' } |
        ForEach-Object { $list += [pscustomobject]@{ Kind = 'sürücü'; Name = $_.Name; Info = $_.State } }
    return @($list)
}

function Resolve-Conflicts {
    $c = @(Get-Conflicts)
    if ($c.Count -eq 0) { Ok 'Çakışan program yok.'; return }
    Bad ('Aynı işi yapan başka program çalışıyor: ' + (@($c | ForEach-Object { $_.Name } | Select-Object -Unique) -join ', '))
    Info 'EMYDPI bunlarla aynı anda çalışamaz. Kalıcı çözüm onları kaldırmak.'
    if (-not $StopConflicts) {
        if ($NoPrompt) { Info 'Dokunulmadı, bağlantı sorunu yaşayabilirsin.'; return }
        $ans = Read-Host '    Şimdi durdurup otomatik başlamalarını kapatayım mı? (E/H)'
        if ($ans -notmatch '^[EeYy]') { Info 'Dokunulmadı, bağlantı sorunu yaşayabilirsin.'; return }
    }
    foreach ($x in $c) {
        try {
            switch ($x.Kind) {
                'program' { if (Get-Process -Id $x.Info -ErrorAction SilentlyContinue) { Stop-Process -Id $x.Info -Force -ErrorAction Stop } }
                'servis'  { Stop-Service -Name $x.Name -Force -ErrorAction SilentlyContinue
                            Set-Service -Name $x.Name -StartupType Disabled -ErrorAction Stop }
                'sürücü'  { sc.exe stop $x.Name | Out-Null }
            }
            Ok "$($x.Name) durduruldu."
        } catch { Bad "$($x.Name) durdurulamadı: $($_.Exception.Message)" }
    }
}

function Test-Port443 {
    $own = @(Get-ProxyPids)
    $busy = @(Get-NetTCPConnection -LocalPort 443 -State Listen -ErrorAction SilentlyContinue |
              Where-Object { @('127.0.0.1', '0.0.0.0', '::') -contains $_.LocalAddress -and $own -notcontains $_.OwningProcess })
    if ($busy.Count -eq 0) { return $true }
    $pn = (Get-Process -Id $busy[0].OwningProcess -ErrorAction SilentlyContinue).ProcessName
    Bad "443 portunu başka bir program kullanıyor: $pn (PID $($busy[0].OwningProcess))"
    Info 'Bu programı kapat veya portunu değiştir, sonra tekrar dene. (XAMPP/Apache, IIS, VMware gibi programlar yapar.)'
    return $false
}

# ---------------- bağlantı testi ----------------
function Test-DiscordManifest {
    Step 'Discord masaüstü güncellemesi'
    $proxyIds = @(Get-ProxyPids)
    if (!$proxyIds.Count) {
        Bad 'EMYDPI proxy çalışmıyor. Durum ekranından Kur veya Başlat seçeneğini kullan.'
        return $false
    }
    $listener = Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort 443 -State Listen -ErrorAction SilentlyContinue
    if (!$listener -or $proxyIds -notcontains $listener.OwningProcess) {
        Bad 'EMYDPI işlemi açık ancak yerel 443 portunu dinlemiyor. Günlükteki başlangıç hatasını kontrol et.'
        return $false
    }
    if ([Net.Dns]::GetHostAddresses('updates.discord.com') -notcontains [Net.IPAddress]::Loopback) {
        Bad 'Discord güncelleme adresi EMYDPI''ye yönlenmiyor. Durum ekranında Discord seçimini kontrol edip Onar seçeneğini kullan.'
        return $false
    }
    $lines = [EmyProxy]::CompareUpdateTls()
    foreach ($line in $lines) { Info $line }
    $app = if (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Discord\phoenix\logs\discord-desktop.log')) { 'phoenix' } else { 'app' }
    $arch = if ([Environment]::Is64BitOperatingSystem) { 'x64' } else { 'x86' }
    $bridgeOk = $false
    if (Test-UpdateBridgeReady) {
        Info "Güncelleme listesi isteği · yerel TLS 1.3 köprüsü (127.0.0.1:$UpdateBridgePort)"
        $bReq = [Net.HttpWebRequest]::Create("${UpdateBridgeUrl}distributions/$app/manifests/latest?install_id=0&channel=stable&platform=win&arch=$arch")
        $bReq.Proxy = $null
        $bReq.AllowAutoRedirect = $false
        $bReq.Timeout = 15000
        $bReq.ReadWriteTimeout = 8000
        $bReq.KeepAlive = $false
        $bResp = $null
        try {
            $bResp = $bReq.GetResponse()
            $bReader = [IO.StreamReader]::new($bResp.GetResponseStream())
            try { $bManifest = $bReader.ReadToEnd() | ConvertFrom-Json }
            finally { $bReader.Dispose() }
            if ($bResp.StatusCode -eq 200 -and $bManifest.full.host_version -and $bManifest.full.url -like "${UpdateBridgeUrl}_dl/*") {
                Ok "Yerel TLS 1.3 köprüsü üzerinden Discord güncelleme listesi alındı ($app, $arch)."
                $bridgeOk = $true
            } else {
                Bad "Yerel TLS 1.3 köprüsü geçerli güncelleme listesi döndürmedi ($app, $arch)."
            }
        } catch {
            Bad "Yerel TLS 1.3 güncelleme köprüsü isteği başarısız ($app, $arch) · $($_.Exception.Message)"
        } finally { if ($bResp) { $bResp.Dispose() } }
    }
    Info 'Güncelleme listesi isteği · Windows HTTP · sistem TLS ayarı'
    $request = [Net.HttpWebRequest]::Create("https://updates.discord.com/distributions/$app/manifests/latest?install_id=0&channel=stable&platform=win&arch=$arch")
    $request.Proxy = $null
    $request.AllowAutoRedirect = $false
    $request.Timeout = 15000
    $request.ReadWriteTimeout = 8000
    $request.KeepAlive = $false
    $response = $null
    try {
        $response = $request.GetResponse()
        $reader = [IO.StreamReader]::new($response.GetResponseStream())
        try { $manifest = $reader.ReadToEnd() | ConvertFrom-Json }
        finally { $reader.Dispose() }
        if ($response.StatusCode -eq 200 -and $manifest.full.host_version -and $manifest.full.url -like 'https://*') {
            Ok "Yerel proxy üzerinden Discord güncelleme listesi alındı ($app, $arch)."
            return $true
        }
        Bad "Discord geçerli bir güncelleme listesi döndürmedi ($app, $arch)."
    } catch [Net.WebException] {
        $reason = $_.Exception.Status
        if ($_.Exception.Response) {
            $reason = 'HTTP ' + [int]$_.Exception.Response.StatusCode
            $_.Exception.Response.Dispose()
        }
        if ($bridgeOk) { Info "Sistem HTTPS güncelleme isteği başarısız ($reason), ancak yerel TLS 1.3 köprüsü çalışıyor." }
        else { Bad "Discord güncelleme isteği başarısız ($app, $arch) · $reason" }
    } catch {
        if (-not $bridgeOk) { Bad 'Discord güncelleme yanıtı okunamadı.' }
    } finally { if ($response) { $response.Dispose() } }
    return $bridgeOk
}

function Invoke-LineTest([string[]]$svc) {
    Add-Type -Path $ProxyCs -ReferencedAssemblies 'System.dll', 'System.Core.dll', 'System.Security.dll'
    $custom = @(Get-StoredCustomDomains)
    $result = [EmyProxy]::Diagnose($LogFile, ($svc -join ','), ($custom -join ','))
    if ($svc -contains 'Discord') {
        try { $ok = Test-DiscordManifest }
        catch { Bad 'Discord güncelleme adresi kontrol edilemedi.'; $ok = $false }
        if (-not $ok -and $result -eq 0) { $result = 6 }
    }
    return $result
}

# ---------------- işlemler ----------------
switch ($Action) {
    'install' {
        Test-Windows
        $svc = @(Resolve-Services)
        try {
            $custom = @(if ($PSBoundParameters.ContainsKey('CustomDomains')) { ConvertTo-CustomDomainList $CustomDomains } else { Get-StoredCustomDomains })
        } catch { Bad $_.Exception.Message; exit 1 }
        $domainSeen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        $domains = @()
        foreach ($d in @($svc | ForEach-Object { $ServiceDomains[$_] })) { if ($domainSeen.Add($d)) { $domains += $d } }
        foreach ($d in $custom) {
            if ($domainSeen.Add($d)) { $domains += $d }
            if ($d.Length -le 249 -and $d -notlike 'www.*' -and $domainSeen.Add('www.' + $d)) { $domains += 'www.' + $d }
        }

        Step 'Kontroller'
        Resolve-Conflicts
        if (-not (Test-Port443)) { exit 4 }

        $cdnLinks = ''
        $cdnHosts = @()
        if ($custom.Count) {
            Add-Type -Path $ProxyCs -ReferencedAssemblies 'System.dll', 'System.Core.dll', 'System.Security.dll'
            [EmyProxy]::PreferDns((Resolve-ServiceOption 'dns' $Dns))
            $previous = @(Get-StoredCustomDomains)
            $scanAll = $RefreshAllCdn -or (($custom -join ',') -ne ($previous -join ','))
            $cdnLinks = Resolve-CdnLinks $custom $previous (Get-ServiceOption 'cdn') $RefreshCdn -RefreshAll:$scanAll
            $cdnHosts = @([EmyProxy]::ParseCdnLinks(($custom -join ','), $cdnLinks))
        }
        # Hizmet hazır olmadan yönlendirmeleri değiştirme.
        Step 'Windows hizmeti'
        Install-ProxyService $svc $custom $cdnLinks

        # Otomatik bulunan bir ad kullanıcının kendi hosts satırını kaldıramaz.
        $cur = Read-Hosts
        $outside = Remove-ForeignEntries (Remove-Block $cur) $domains
        $reserved = @{}
        foreach ($line in ($outside.Text -split "`r?`n")) {
            foreach ($name in ((($line -split '#')[0].Trim() -split '\s+') | Select-Object -Skip 1)) {
                $reserved[$name] = $true
            }
        }
        $exact = @($cdnHosts | Where-Object { $_ -and -not $reserved.ContainsKey($_) -and $domainSeen.Add($_) })
        $domains += $exact
        Step ('Yönlendirme: ' + ($svc -join ' ve '))
        if ($custom.Count) { Info ('Özel alan adları: ' + ($custom -join ', ')) }
        $lines = @($domains | ForEach-Object { "127.0.0.1`t$_" })
        $m = [regex]::Match($cur, '(?s)' + [regex]::Escape($Begin) + '(.*?)' + [regex]::Escape($End))
        $curLines = @()
        if ($m.Success) { $curLines = @($m.Groups[1].Value -split "`r?`n" | Where-Object { $_ -like '127.0.0.1*' }) }
        $sameSvc = $m.Success -and ([regex]::Match($cur, '# Servisler: ([A-Za-z,]+)').Groups[1].Value -eq ($svc -join ','))
        $hostsOk = $true
        if ($sameSvc -and $outside.Removed -eq 0 -and (($curLines -join "`n") -eq ($lines -join "`n"))) {
            Ok 'hosts kayıtları zaten doğru, dokunulmadı.'
        } else {
            $block = @($Begin, ('# Servisler: ' + ($svc -join ',')), ('# Kurulum: ' + (Get-Date -Format 'yyyy-MM-dd HH:mm'))) + $lines + @($End)
            $hostsOk = Write-Hosts ($outside.Text.TrimEnd() + "`r`n`r`n" + ($block -join "`r`n") + "`r`n")
            if ($hostsOk) {
                if ($outside.Removed) { Ok "Başka araçlardan kalan $($outside.Removed) eski hosts kaydı temizlendi." }
                Ok "$($domains.Count) adres yönlendirildi."
            }
        }

        if ($Mode -ne 'auto') { Info "Yöntem elle seçildi: $Mode. Sorun yaşarsan Otomatik'e dön." }

        Step 'Servis DNS kuralları'
        $dnsOk = $false
        try { Set-DnsRules $svc $custom $exact; Clear-DnsClientCache -ErrorAction SilentlyContinue; $dnsOk = Test-DnsRules $svc $custom } catch { }
        if ($dnsOk) {
            Ok 'Seçilen servislerin DNS sorguları EMYDPI üzerinden çözülecek.'
            if ($custom.Count) { Ok ('Özel alan adlarının DNS sorguları da EMYDPI üzerinden çözülecek: ' + ($custom -join ', ')) }
        }
        else { Remove-DnsRules; Info 'DNS kuralı bu bilgisayarda kullanılamadı, hosts kayıtlarıyla devam ediliyor.' }
        Info 'Mevcut sistem DNS ayarı korundu. Cloudflare seçeneği Ayarlar bölümünde.'
        ipconfig /flushdns | Out-Null

        if (-not $hostsOk) {
            Show-HostsBlocked
            # Eski sürümden kalan hosts bloğu farklı servis seçimi içeriyorsa DNS kuralı onu tamamlar
            if (-not $dnsOk) { exit 2 }
            Ok 'Sorun değil: yönlendirme DNS kuralıyla yapıldı, hosts dosyası gerekmedi.'
        }

        Step 'Uygulamalar'
        if ($svc -contains 'Discord') { Update-DiscordSettings }
        else { Clear-DiscordSettings }
        if (-not $NoAppRestart) { Restart-Apps $svc }
        Ok 'Kurulum tamam.'
    }

    'uninstall' {
        Step 'Kaldırma'
        # Yönlendirmeler temizlenene kadar çalışan proxy'yi durdurma.
        Remove-DnsRules
        $dnsRemaining = (Get-DnsRules).Count -gt 0
        if (Test-Path $DnsBackup) { Restore-SystemDns }
        else { Info 'Sistem DNS ayarı korundu.' }
        $blocked = $false
        if (Hosts-Active) { $blocked = -not (Write-Hosts (Remove-Block (Read-Hosts))) }
        ipconfig /flushdns | Out-Null
        if ($blocked -or $dnsRemaining) {
            if ($blocked) { Show-HostsBlocked }
            Info 'Yönlendirmeler kaldığı için proxy korundu. Dosya ve DNS kuralı izinlerini kontrol edip kaldırmayı yeniden dene.'
            exit 2
        }
        Stop-Proxy
        Clear-DiscordSettings
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
        Remove-ProxyService
        if ($DataDir -ne $ServiceData) { Remove-Item $StateFile, $DnsCache -ErrorAction SilentlyContinue }
        Remove-Item $ReportFile -ErrorAction SilentlyContinue
        Ok 'hosts kayıtları silindi. EMYDPI tamamen kaldırıldı.'
    }

    'start' {
        Step 'Başlatma'
        if (-not (Test-Port443)) { exit 4 }
        if (-not (Start-Proxy)) { exit 7 }
        $installedSvc = @(Get-InstalledServices)
        if ($installedSvc -contains 'Discord') { Update-DiscordSettings }
        if (-not $NoAppRestart) { Restart-Apps $installedSvc }
    }

    'stop' {
        Step 'Durdurma'
        Stop-Proxy
        Clear-DiscordSettings
        Ok 'Proxy durduruldu.'
        if ((Hosts-Active) -or (Get-DnsRules).Count) { Info 'Proxy kapalıyken Discord/Roblox/Steam/Epic/Wattpad bağlanamaz. Tekrar açmak için Başlat''a bas.' }
    }

    'test' {
        $svc = @(Resolve-Services)
        $code = Invoke-LineTest $svc
        exit ([int]($code | Select-Object -Last 1))
    }

    'fixdiscord' {
        Step 'Discord onarımı'
        if (@(Get-InstalledServices) -notcontains 'Discord' -or -not (Proxy-Ready)) {
            Bad 'Önce Discord seçiliyken EMYDPI''yi kur ve başlat.'
            exit 1
        }
        if (-not (Test-UpdateBridgeReady)) {
            Bad 'Güncelleme köprüsü kapalı. Ayarlar bölümünden açıp Uygula''ya bas.'
            exit 1
        }
        if (-not @(Get-DiscordLauncherPaths).Count) {
            Info 'Discord bu bilgisayarda bulunamadı. discord.com/download adresinden kurulum dosyasını indirip bir kez çalıştır.'
            Info 'Kurulum hata verirse burayı yeniden çalıştır.'
            exit 0
        }
        Update-DiscordSettings
        Restart-Discord
    }

    'clearlog' {
        # Proxy çalışırken dosyayı silmek yerine içini boşalt.
        if (Test-Path -LiteralPath $LogFile) { [IO.File]::WriteAllText($LogFile, '') }
        Ok 'Günlük temizlendi.'
    }

    'cfdns' {
        Step 'Cloudflare DNS'
        Set-CloudflareSystemDns | Out-Null
        ipconfig /flushdns | Out-Null
    }

    'resetdns' {
        Step 'Cloudflare DNS'
        Restore-SystemDns
        ipconfig /flushdns | Out-Null
        Ok 'Sistem DNS ayarı eski (otomatik/DHCP) haline döndürüldü.'
    }

    'status' {
        $h = Hosts-Active; $d = (Get-DnsRules).Count -gt 0; $p = Proxy-Ready; $sd = SystemDns-IsCloudflare
        $service = Get-ProxyService
        $t = Test-ProxyServiceHealth $service
        $s = @(Get-InstalledServices)
        function Row($name, $ok, $text) {
            Write-Host ('  {0,-25}: {1}' -f $name, $text) -ForegroundColor $(if ($ok) { 'Green' } else { 'Yellow' })
        }
        function OnOff($v) { if ($v) { 'AÇIK' } else { 'KAPALI' } }
        Row 'Servisler' ($s.Count) $(if ($s.Count) { $s -join ' + ' } else { '-' })
        Row 'Proxy' $p (OnOff $p)
        Row 'Yönlendirme (hosts)' $h (OnOff $h)
        Row 'Cloudflare DNS kuralı' $d (OnOff $d)
        Row 'Sistem DNS (Cloudflare)' $sd (OnOff $sd)
        Row 'Açılışta başlama' $t (OnOff $t)
        if ($service -and -not $t) { Bad 'Windows hizmeti onarım istiyor.' }
        $c = @(Get-Conflicts)
        if ($c.Count) { Bad ('Çakışan program çalışıyor: ' + (@($c | ForEach-Object { $_.Name } | Select-Object -Unique) -join ', ')) }
        if (($h -or $d) -and -not $p) { Bad 'Proxy kapalı: Discord/Roblox/Steam/Epic/Wattpad bağlanamaz. [3] ile başlat.' }
    }

    'statusjson' {
        # arayüz (emydpi-gui.ps1) için
        $service = Get-ProxyService
        $serviceHealth = Test-ProxyServiceHealth $service
        $legacy = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        $taskMode = ''
        if (Test-Path -LiteralPath $ServiceConf) {
            $line = Get-Content -LiteralPath $ServiceConf | Where-Object { $_ -like 'mode=*' } | Select-Object -First 1
            if ($line) { $taskMode = $line.Substring(5) }
        } elseif ($legacy -and $legacy.Actions) {
            $match = [regex]::Match([string]$legacy.Actions[0].Arguments, '-Mode (\w+)')
            if ($match.Success) { $taskMode = $match.Groups[1].Value }
        }
        $learned = ''
        if (Test-Path $StateFile) { $learned = ([IO.File]::ReadAllText($StateFile)).Trim() -replace '^v\d+:', '' }
        [pscustomobject]@{
            services  = @(Get-InstalledServices)
            custom    = @(Get-StoredCustomDomains)
            cdn       = @((Get-ServiceOption 'cdn') -split ',' | Where-Object { $_ })
            hosts     = [bool](Hosts-Active)
            dns       = [bool]((Get-DnsRules).Count)
            sysdns    = [bool](SystemDns-IsCloudflare)
            proxy     = [bool](Proxy-Ready)
            task      = [bool]$serviceHealth
            taskexists = [bool]($service -or $legacy)
            taskproblem = $(if ($service -and -not $serviceHealth) { 'service' } elseif ($legacy) { 'legacy' } else { '' })
            mode      = $taskMode
            learned   = $learned
            dnspref   = (Get-ServiceOption 'dns')
            bridge    = [bool](Test-UpdateBridgeReady)
            bridgeset = (Get-ServiceOption 'bridge')
            tray      = (Get-ServiceOption 'tray')
            loglevel  = (Get-ServiceOption 'log')
            conflicts = @(@(Get-Conflicts) | ForEach-Object { $_.Name } | Select-Object -Unique)
        } | ConvertTo-Json -Compress
    }

    'log' {
        if (Test-Path $LogFile) { Get-Content $LogFile -Tail 40 -Encoding UTF8 } else { Info 'Henüz kayıt yok.' }
    }
}
