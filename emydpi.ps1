# EMYDPI v3.0.1 - Discord, Roblox ve Wattpad için yerel DPI/DNS atlatma
# https://github.com/yigitislamoglu/EMYDPI  (MIT)
# 1) hosts     : seçilen servislerin alan adları -> 127.53.53.55
# 2) DNS kuralı: sadece bu servislerin DNS sorguları EMYDPI'ye gelir, cevap şifreli DNS'ten (önce Cloudflare) verilir
# 3) sistem DNS: yalnızca kullanıcı Ayarlar bölümünden seçerse Cloudflare kullanır
# 4) proxy     : 127.53.53.55:443'te dinler, ClientHello'yu operatörün okuyamayacağı şekilde gönderir

param(
    [ValidateSet('install', 'uninstall', 'start', 'stop', 'status', 'statusjson', 'test', 'log', 'clearlog', 'fixdiscord', 'cfdns', 'resetdns',
                 'sites', 'checksite', 'restore', 'bootclean', 'update', 'devices',
                 'voice', 'related', 'share', 'sharecheck', 'getdiscord', 'ping', 'solve')]
    [string]$Action = 'status',
    # auto: hattına uyan yöntemi kendisi bulur. Diğerleri tek yöntemi zorlar.
    [ValidateSet('auto', 'splitsni', 'split2', 'tlsrec', 'tlsrecmid', 'tlsrec2', 'oob2', 'oob', 'oobmid', 'oobdis', 'disoob', 'disoobsni', 'splitdis', 'oobtls', 'disordersni', 'disordertls', 'disorder', 'recfrag', 'multi', 'frag')]
    [string]$Mode = 'auto',
    # Virgülle ayrılmış: Discord,Roblox,Wattpad. Boş bırakılırsa mevcut kurulum (yoksa Discord ve Roblox) kullanılır.
    [string]$Services = '',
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
    # Windows açılınca: auto = kendisi başlar, manual = sen Başlat'a basana kadar kapalı kalır
    [ValidateSet('', 'auto', 'manual')]
    [string]$Startup = '',
    # sites: yapılacak iş ve site adı (add birden çok adı virgülle alır). checksite: denetlenecek site adı.
    [ValidateSet('list', 'add', 'remove', 'enable', 'disable')]
    [string]$SiteOp = 'list',
    [string]$Site = '',
    # Ev modu: aynı ağdaki telefon ve tabletler bu bilgisayar üzerinden bağlanır
    [ValidateSet('', 'on', 'off')]
    [string]$Lan = '',
    # Kur ve Başlat'tan sonra Discord yeniden açılsın mı?
    [ValidateSet('', 'on', 'off')]
    [string]$AppRestart = '',
    # Operatöre göre önce denenecek yöntemlerin listesi (tarifler.txt) GitHub'dan yenilensin mi?
    [ValidateSet('', 'on', 'off')]
    [string]$Recipes = '',
    # Yalnızca seçilen servisler değil, tarayıcıda açılan tüm siteler EMYDPI'den geçsin mi?
    [ValidateSet('', 'on', 'off')]
    [string]$AllSites = '',
    # Ev Modunda cihazlar kullanırken bilgisayar uyumasın
    [ValidateSet('', 'on', 'off')]
    [string]$Awake = '',
    # Masaüstü kısayolu
    [ValidateSet('', 'on', 'off')]
    [string]$Desktop = '',
    # Wi-Fi güç tasarrufunu kapat (on) ya da eski hâline getir (off)
    [ValidateSet('', 'on', 'off')]
    [string]$WifiBoost = '',
    # solve: çözülecek sorun
    [ValidateSet('discord', 'roblox', 'site', 'device')]
    [string]$Problem = 'discord',
    # sharecheck: içindeki siteler okunacak paylaşım kodu
    [string]$Code = '',
    # devices: Ev Modunu kullanan cihazların listesi (panel, geri alma adımlarını hatırlatmak için tutar)
    [ValidateSet('add', 'remove')]
    [string]$DeviceOp = 'add',
    [ValidateSet('', 'ps5', 'ps4', 'xbox', 'iphone', 'samsung', 'lg', 'googletv', 'other')]
    [string]$Device = '',
    # İşlemden sonra Discord'u yeniden başlatma
    [switch]$NoAppRestart,
    # Çakışan program bulunursa soru sorma
    [switch]$NoPrompt,
    # Çakışan programları sormadan durdur (arayüz onay aldıktan sonra kullanır)
    [switch]$StopConflicts,
    # 443 portunu tutan programı sormadan kapat (arayüz onay aldıktan sonra kullanır)
    [switch]$FreePort,
    # Önceki sürümlerle komut satırı uyumluluğu. Kurulum zaten sistem DNS ayarını korur.
    [switch]$SkipSystemDns
)

# Çıkış kodları: 0 tamam, 1 beklenmeyen hata, 2 hosts engellendi, 3 desteklenmeyen Windows, 4 port dolu,
#                5 internet yok, 6 engel aşılamadı, 7 proxy başlamadı,
#                8 güncelleme indirilemedi, 9 güncelleme doğrulanamadı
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
$BootTask    = 'EMYDPI Boot'
$SitesFile   = Join-Path $ServiceDir 'emydpi-sites.txt'
$DataDir     = if (Test-Path -LiteralPath $ServiceExe) { $ServiceData } else { $Dir }
$LogFile    = Join-Path $DataDir 'emydpi.log'
$StateFile  = Join-Path $DataDir 'emydpi-strategy.txt'
$DnsCache   = Join-Path $DataDir 'emydpi-dns.txt'
$DnsBackup  = Join-Path $Dir 'emydpi-sysdns.json'
$ReportFile = Join-Path $Dir 'emydpi-rapor.txt'
$TaskName   = 'EMYDPI'
$DevicesFile = Join-Path $ServiceDir 'emydpi-devices.txt'
$UpdateBase = 'https://github.com/yigitislamoglu/EMYDPI/releases'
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
    # rbxcdn.com engelli değil, eklenmedi. Oyun sunucuları (UDP) IP ile bağlanır, engelli değil.
    Roblox = @('roblox.com', 'ro.blox.com') + (@(
        'www', 'web', 'apis', 'apis.rcs', 'auth', 'users', 'accountsettings', 'accountinformation',
        'avatar', 'badges', 'catalog', 'chat', 'clientsettings', 'clientsettingscdn', 'contacts',
        'develop', 'economy', 'ecsv2', 'ephemeralcounters.api', 'friends', 'gamejoin', 'games',
        'groups', 'inventory', 'itemconfiguration', 'locale', 'notifications', 'premiumfeatures',
        'presence', 'privatemessages', 'realtime', 'realtime-signalr', 'thumbnails', 'trades',
        'translations', 'twostepverification', 'assetdelivery', 'assetgame', 'data', 'search',
        'followings', 'publish', 'metrics', 'lms', 'client-telemetry',
        'abtesting', 'adconfiguration', 'billing', 'setup', 'create', 'devforum', 'en.help',
        'voice', 'captcha', 'usermoderation', 'gamepersistence', 'share', 'talent', 'corp', 'blog',
        'about', 'careers', 'pulsar', 'silver', 'contentstore', 'chatmoderation', 'groupsmoderation', 'textfilter',
        'gameinternationalization', 'engagementpayouts', 'economycreatorstats', 'midas', 'edge', 'events',
        # Creator ve Studio. İlk üçü sayfanın dosyalarını taşır, yönlenmezse create.roblox.com boş kalır.
        'assets.create', 'cdn.foundation', 'prod.docsiteassets', 'translations-cdn', 'advertise', 'contentdelivery', 'localizationtables', 'ncs', 'tracing', 'csm', 'translationroles'
    ) | ForEach-Object { "$_.roblox.com" })
    Wattpad = @('wattpad.com', 'www.wattpad.com', 'api.wattpad.com', 'img.wattpad.com', 'a.wattpad.com', 'assets.wattpad.com', 'static.wattpad.com', 'covers.wattpad.com')
}
# Ayrı sunucuda duran siteler ikinci yerel adresi kullanır. Aynı adreste olurlarsa tarayıcı www ile tek bağlantıyı
# paylaşıp yanlış sunucuya gider ve 404 gösterir. Liste emydpi-proxy.cs içindeki SiteHosts ile aynı olmalı.
$SiteIp = '127.53.53.54'
# EMYDPI'nin kendi adresi. 127.0.0.1 boş bırakıldığı için yerel web sunucularıyla birlikte çalışır.
$MainIp = '127.53.53.55'
$SiteDomains = @('create.roblox.com', 'devforum.roblox.com', 'events.roblox.com', 'blog.roblox.com', 'corp.roblox.com',
                 'talent.roblox.com', 'about.roblox.com', 'careers.roblox.com', 'en.help.roblox.com', 'support.wattpad.com',
                 'clientsettingscdn.roblox.com', 'translations-cdn.roblox.com', 'advertise.roblox.com', 'setup.roblox.com')
# Her ad kendi adresini alır: ilki $SiteIp, sonrakiler 127.53.53.80 ve üstü. Sıra motorla aynı olmalı, yeni ad sona eklenir.
function Get-HostsLine([string]$Domain) {
    $i = [array]::IndexOf($SiteDomains, $Domain)
    "$(if ($i -lt 0) { $MainIp } elseif ($i -eq 0) { $SiteIp } else { "127.53.53.$(79 + $i)" })`t$Domain"
}
# DNS kuralı: bu adlar ve tüm alt alan adları
$ServiceZones = @{
    Discord = @('discord.com', 'discord.gg', 'discord.media', 'discord.co', 'discord.new', 'discord.gift',
                'discord.dev', 'discordapp.com', 'discordapp.net', 'discordcdn.com')
    Roblox  = @('roblox.com', 'ro.blox.com')
    Wattpad = @('wattpad.com')
}
$AllServices = @($ServiceDomains.Keys)

# ---------------- kullanıcının eklediği siteler ----------------
# Eklenen sitelerin ilk yerel adresi. Alt adlar 127.53.53.57 - .79 arasını DNS cevabıyla alır.
# emydpi-proxy.cs içindeki PoolFirst / PoolCount ile aynı olmalı.
$PoolIp = '127.53.53.56'
$PoolPattern = '^127\.53\.53\.(5[6-9]|6\d|7\d)$'
$MaxSites = 50
# Kayıt altına alınamayan genel ekler. emydpi-proxy.cs (PublicSuffixes) ve linux/emydpi.py (PUBLIC_SUFFIXES) ile aynı olmalı.
$PublicSuffixes = @('com.tr', 'net.tr', 'org.tr', 'gov.tr', 'edu.tr', 'k12.tr', 'av.tr', 'bel.tr', 'gen.tr', 'web.tr', 'name.tr',
                    'info.tr', 'tv.tr', 'biz.tr', 'pol.tr', 'tsk.tr', 'dr.tr', 'bbs.tr', 'tel.tr', 'co.uk', 'org.uk', 'ac.uk',
                    'gov.uk', 'com.au', 'co.jp', 'com.br', 'co.in', 'com.cn', 'co.kr', 'com.mx', 'co.za', 'com.ru')

# "https://www.Ornek.com/sayfa" -> "ornek.com"
function ConvertTo-HostText([string]$text) {
    ([string]$text).Trim().ToLowerInvariant() -replace '^[a-z]+://', '' -replace '[/?#:].*$', '' -replace '^www\.', '' -replace '\.$', ''
}
# Eklenebilir site adı. Geçersizse ya da hazır servislerden birine aitse boş döner.
function ConvertTo-SiteName([string]$text) {
    $s = ConvertTo-HostText $text
    if (-not $s -or $s.Length -gt 253 -or $PublicSuffixes -contains $s) { return '' }
    if ($s -notmatch '^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+([a-z]{2,63}|xn--[a-z0-9-]{1,59})$') { return '' }
    foreach ($zone in @($ServiceZones.Values | ForEach-Object { $_ })) {
        if ($s -eq $zone -or $s.EndsWith(".$zone") -or $zone.EndsWith(".$s")) { return '' }
    }
    return $s
}

# Dosyadaki siteler: @{ Name; On }. Geçersiz satırlar yok sayılır.
function Get-CustomSites([switch]$All) {
    $list = New-Object System.Collections.Generic.List[object]
    if (Test-Path -LiteralPath $SitesFile -PathType Leaf) {
        foreach ($line in [IO.File]::ReadAllLines($SitesFile)) {
            $t = $line.Trim()
            $on = -not $t.StartsWith('#')
            $name = ConvertTo-SiteName ($t.TrimStart('#').Trim())
            if (-not $name -or @($list | Where-Object { $_.Name -eq $name }).Count) { continue }
            $list.Add([pscustomobject]@{ Name = $name; On = $on })
            if ($list.Count -ge $MaxSites) { break }
        }
    }
    if ($All) { return $list.ToArray() }
    return @($list | Where-Object { $_.On } | ForEach-Object { $_.Name })
}
function Save-CustomSites($sites) {
    $lines = @($sites | ForEach-Object { if ($_.On) { $_.Name } else { '# ' + $_.Name } })
    [IO.File]::WriteAllLines($SitesFile, [string[]]$lines, [Text.Encoding]::ASCII)
}
# Paylaşım kodu: EMY1-<adların base64url hâli>-<SHA-256'nın ilk 6 harfi>. Son bölüm eksik kopyalanan kodu yakalar.
function Get-ShortHash([string]$text) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($text)), 0, 3).Replace('-', '').ToLowerInvariant() } finally { $sha.Dispose() }
}
function ConvertTo-ShareCode([string[]]$names) {
    $text = $names -join ','
    $b = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($text)).TrimEnd('=').Replace('+', '-').Replace('/', '_')
    return "EMY1-$b-$(Get-ShortHash $text)"
}
# Geçersizse $null. Geçerliyse içindeki eklenebilir adlar.
function ConvertFrom-ShareCode([string]$text) {
    $m = [regex]::Match(($text -replace '\s', ''), 'EMY1-([A-Za-z0-9_-]{4,20000})-([0-9a-f]{6})', [Text.RegularExpressions.RegexOptions]::CultureInvariant)
    if (-not $m.Success) { return $null }
    $b = $m.Groups[1].Value.Replace('-', '+').Replace('_', '/')
    try { $plain = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b + ('=' * ((4 - $b.Length % 4) % 4)))) } catch { return $null }
    if ((Get-ShortHash $plain) -cne $m.Groups[2].Value) { return $null }
    return , @($plain -split ',' | ForEach-Object { ConvertTo-SiteName $_ } | Where-Object { $_ } | Select-Object -Unique -First $MaxSites)
}
function Get-CustomHostNames { @(Get-CustomSites | ForEach-Object { $_; "www.$_" }) }

# ---------------- DNS kuralı (NRPT) ----------------
function Get-DnsRules { @(Get-DnsClientNrptRule -ErrorAction SilentlyContinue | Where-Object { $_.Comment -eq 'EMYDPI' }) }

function Remove-DnsRules {
    Get-DnsRules | ForEach-Object { try { Remove-DnsClientNrptRule -Name $_.Name -Force -ErrorAction Stop } catch { } }
}

function Set-DnsRules([string[]]$svc) {
    Remove-DnsRules
    $ns = @(@($svc | ForEach-Object { $ServiceZones[$_] }) + @(Get-CustomSites) | ForEach-Object { $_; ".$_" })
    Add-DnsClientNrptRule -Namespace $ns -NameServers $DnsIp -Comment 'EMYDPI' -DisplayName ('EMYDPI:' + ($svc -join ',')) | Out-Null
}

# Kural gerçekten çalışıyor mu? hosts'ta olmayan bir alt alan adı sorulur.
function Test-DnsRules([string[]]$svc) {
    $name = 'emydpi-' + (Get-Random -Maximum 999999) + '.' + $ServiceZones[$svc[0]][0]
    for ($i = 0; $i -lt 6; $i++) {
        try { if (([Net.Dns]::GetHostAddresses($name) | ForEach-Object { "$_" }) -contains $MainIp) { return $true } } catch { }
        Start-Sleep -Milliseconds 500
        Clear-DnsClientCache -ErrorAction SilentlyContinue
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
    if ($m.Success) { return @($m.Groups[1].Value -split '\s*,\s*' | Where-Object { $_ }) }
    if (Hosts-Active) { return @('Discord') }   # v1.0.0 kurulumu
    $r = Get-DnsRules | Select-Object -First 1
    if ($r -and $r.DisplayName -match '^EMYDPI:(.+)$') { return @($Matches[1] -split ',') }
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
$script:HostsError = ''
function Write-Hosts([string]$text) {
    $script:HostsError = ''
    $backup = "$HostsPath.emydpi.bak"
    try { if ((Test-Path $HostsPath) -and -not (Test-Path $backup)) { Copy-Item $HostsPath $backup -Force } } catch { }
    try { (Get-Item $HostsPath).IsReadOnly = $false } catch { }
    for ($i = 0; $i -lt 3; $i++) {
        try { [IO.File]::WriteAllText($HostsPath, $text, $HostsEnc); return $true }
        catch [UnauthorizedAccessException] { $script:HostsError = 'erişim engellendi'; return $false }
        catch [IO.IOException] { $script:HostsError = 'dosya başka bir program tarafından kullanılıyor'; Start-Sleep -Milliseconds 400 }
    }
    return $false
}

function Show-HostsBlocked {
    Bad "Windows hosts dosyasına yazılamadı$(if ($script:HostsError) { ": $($script:HostsError)" })."
    $av = @()
    try { $av = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct |
                  Where-Object { $_.displayName -ne 'Windows Defender' } | ForEach-Object { $_.displayName } | Select-Object -Unique) } catch { }
    if ($av.Count) { Info ('Yüklü güvenlik yazılımları: ' + ($av -join ', ') + '. Koruma geçmişini kontrol et.') }
}

# hosts kayıtları DNS kuralından önce gelir. Dosya yazılamadıysa eski sürümden kalan ve artık yanlış olan kayıtları bulur.
function Get-StaleHosts([string[]]$svc) {
    $expected = @{}
    foreach ($name in $AllServices) {
        foreach ($d in $ServiceDomains[$name]) { $expected[$d] = $(if ($svc -contains $name) { ((Get-HostsLine $d) -split "`t")[0] } else { '' }) }
    }
    $stale = New-Object System.Collections.Generic.List[string]
    $legacyOk = $null
    $custom = @(Get-CustomHostNames)
    foreach ($l in ((Read-Hosts) -split "`r?`n")) {
        $parts = @(($l -split '#')[0].Trim() -split '\s+')
        if ($parts.Count -lt 2) { continue }
        foreach ($d in @($parts | Select-Object -Skip 1)) {
            $d = $d.ToLower()
            # Listeden çıkarılan sitenin satırı kaldıysa o site açılmaz.
            if ($parts[0] -match $PoolPattern) { if ($custom -notcontains $d -and -not $stale.Contains($d)) { $stale.Add($d) }; continue }
            if (-not $expected.ContainsKey($d) -or $parts[0] -eq $expected[$d] -or $stale.Contains($d)) { continue }
            # Hizmet, eski 127.0.0.1 kayıtları durdukça orada da dinler. Adresi başka program tutuyorsa dinleyemez.
            if ($parts[0] -eq '127.0.0.1' -and $expected[$d] -eq $MainIp) {
                if ($null -eq $legacyOk) {
                    $own = @(Get-ProxyPids)
                    $legacyOk = -not @(Get-Listeners 443 | Where-Object { @('127.0.0.1', '0.0.0.0', '::') -contains $_.LocalAddress -and $own -notcontains $_.OwningProcess }).Count
                }
                if ($legacyOk) { continue }
            }
            # Seçilmeyen servisin kaydı yalnızca EMYDPI'ye yönleniyorsa sorundur.
            if ($expected[$d] -or $parts[0] -like '127.*') { $stale.Add($d) }
        }
    }
    return $stale.ToArray()
}
function Get-StaleHostsText([string[]]$stale) {
    $first = @($stale | Select-Object -First 3) -join ', '
    if ($stale.Count -gt 3) { "$first ve $($stale.Count - 3) adres daha" } else { $first }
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

# Durum sorguları aynı bilgiyi birkaç kez ister. Yalnızca okuma yapan işlemlerde tek sorgu yeter.
$script:ServiceCacheOn = $Action -in @('status', 'statusjson')
$script:ServiceCache = $null
function Get-ProxyService {
    if ($script:ServiceCacheOn -and $script:ServiceCache) { return $script:ServiceCache.Value }
    $service = Get-CimInstance Win32_Service -Filter "Name='$ServiceName'" -ErrorAction SilentlyContinue
    if ($script:ServiceCacheOn) { $script:ServiceCache = @{ Value = $service } }
    return $service
}

# Bir portu dinleyen işlemler. netstat, Get-NetTCPConnection'dan yaklaşık on kat hızlıdır.
# Dinleyen satırda karşı adres 0.0.0.0:0 veya [::]:0 olur, durum sözcüğü Windows diline göre değişebilir.
function Get-Listeners([int]$Port) {
    try {
        $exe = Join-Path $env:SystemRoot 'System32\netstat.exe'
        $rows = @(); $seen = 0
        foreach ($proto in 'TCP', 'TCPv6') {
            foreach ($line in @(& $exe -ano -p $proto)) {
                $m = [regex]::Match([string]$line, '^\s*TCP\s+(\S+):(\d+)\s+(?:0\.0\.0\.0|\[::\]):0\s+\S.*?\s(\d+)\s*$')
                if (-not $m.Success) { continue }
                $seen++
                if ([int]$m.Groups[2].Value -eq $Port) {
                    $rows += [pscustomobject]@{ LocalAddress = $m.Groups[1].Value.Trim('[', ']'); OwningProcess = [int]$m.Groups[3].Value }
                }
            }
        }
        if ($seen) { return @($rows) }
    } catch { }
    return @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
        ForEach-Object { [pscustomobject]@{ LocalAddress = [string]$_.LocalAddress; OwningProcess = [int]$_.OwningProcess } })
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
    # 127.0.0.1: henüz Onar'a basılmamış 2.7.1 ve öncesi
    $listeners = @(Get-Listeners 443 | Where-Object { @($MainIp, '127.0.0.1') -contains $_.LocalAddress })
    return [bool](@($listeners | Where-Object { $ids -contains [int]$_.OwningProcess }).Count)
}

function Test-UpdateBridgeReady {
    $ids = @(Get-ProxyPids)
    if (-not $ids.Count) { return $false }
    $listeners = @(Get-Listeners $UpdateBridgePort | Where-Object { $_.LocalAddress -eq '127.0.0.1' })
    return [bool](@($listeners | Where-Object { $ids -contains [int]$_.OwningProcess }).Count)
}

# ---------------- ev modu ----------------
# Dinlenen adres (cihazlara DNS olarak yazılır), ağın Windows'taki türü ve modem bilgisi
function Get-LanState {
    $state = @{ Set = (Get-ServiceOption 'lan'); Ip = ''; Public = $false; Gateway = ''; Mask = ''; Mac = ''; Name = '' }
    if ($state.Set -ne 'on') { return $state }
    $ids = @(Get-ProxyPids)
    $ip = @(Get-Listeners 443 | Where-Object { $ids -contains [int]$_.OwningProcess -and $_.LocalAddress -notlike '127.*' } | Select-Object -First 1)
    if (-not $ip.Count) { return $state }
    $state.Ip = [string]$ip[0].LocalAddress
    try {
        foreach ($nic in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
            $props = $nic.GetIPProperties()
            $mine = @($props.UnicastAddresses | Where-Object { [string]$_.Address -eq $state.Ip })
            if (-not $mine.Count) { continue }
            $state.Name = $nic.Name
            $state.Mask = [string]$mine[0].IPv4Mask
            $state.Mac = ($nic.GetPhysicalAddress().ToString() -replace '(..)(?!$)', '$1:')
            $state.Gateway = [string](@($props.GatewayAddresses | Where-Object { $_.Address.AddressFamily -eq 'InterNetwork' } | Select-Object -First 1).Address)
            $index = $props.GetIPv4Properties().Index
            $state.Public = [string](Get-NetConnectionProfile -InterfaceIndex $index -ErrorAction Stop | Select-Object -First 1).NetworkCategory -eq 'Public'
        }
    } catch { }
    return $state
}

function Show-LanState {
    $lanState = Get-LanState
    if ($lanState.Set -ne 'on') { return }
    if (-not $lanState.Ip) { Bad 'Ev Modu açık ama ev ağında dinlenemiyor. Günlükteki "Ev modu" satırına bak.'; return }
    if ($lanState.Public) { Bad 'Ev Modu: Windows bu ağı "Ortak" sayıyor, cihazlar bağlanamaz. Kendi ev ağınsa Windows ağ ayarlarından "Özel" yap.' }
    Ok "Ev Modu açık. Cihazlarda DNS olarak $($lanState.Ip) yaz."
}

# Satır biçimi: cihaz|yazılan DNS adresi|tarih
$DeviceNames = @('ps5', 'ps4', 'xbox', 'iphone', 'samsung', 'lg', 'googletv', 'other')
function Get-LanDevices {
    if (-not (Test-Path -LiteralPath $DevicesFile)) { return @() }
    return @([IO.File]::ReadAllLines($DevicesFile) | ForEach-Object {
        $p = $_.Split('|')
        if ($p.Count -eq 3 -and $DeviceNames -ccontains $p[0] -and $p[1] -match '^\d{1,3}(\.\d{1,3}){3}$') { [pscustomobject]@{ id = $p[0]; ip = $p[1]; date = $p[2] } }
    })
}
function Set-LanDevice([string]$Id, [bool]$On, [string]$Ip) {
    $list = @(Get-LanDevices | Where-Object { $_.id -cne $Id })
    if ($On) { $list += [pscustomobject]@{ id = $Id; ip = $Ip; date = (Get-Date -Format 'dd.MM.yyyy') } }
    if ($list.Count) { [IO.File]::WriteAllLines($DevicesFile, [string[]]@($list | ForEach-Object { "$($_.id)|$($_.ip)|$($_.date)" })) }
    else { Remove-Item -LiteralPath $DevicesFile -Force -ErrorAction SilentlyContinue }
}

function Stop-Proxy {
    $service = Get-ProxyService
    if ($service -and -not (Test-ProxyServiceOwner $service)) { throw 'Farklı bir hizmet durdurulmayacak.' }
    if ($service -and $service.State -ne 'Stopped') { Stop-Service -Name $ServiceName -Force -ErrorAction Stop }
    try { Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue } catch { }
    Get-ProxyProcs | ForEach-Object { try { Stop-Process -Id $_.ProcessId -Force } catch { } }
}

function Get-ProxyArgs([string[]]$SelectedServices = @(Get-InstalledServices)) {
    if (-not $SelectedServices) { $SelectedServices = @('Discord','Roblox') }
    "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$ProxyPs1`" -Mode $Mode -Services $($SelectedServices -join ',')"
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

$script:StartFailure = ''
function Start-Proxy {
    $script:StartFailure = ''
    if (-not (Test-ProxyServiceHealth (Get-ProxyService))) {
        $script:StartFailure = 'Windows hizmeti eksik veya hatalı'
        Bad 'Windows hizmeti eksik veya hatalı. Panelde Kur ya da Onar düğmesine bas.'; return $false
    }
    # Yeni derlenen program ilk açılışta antivirüs taramasına takılıp gecikebilir. Bir kez daha denenir.
    for ($attempt = 1; $attempt -le 2; $attempt++) {
        $wait = 40
        try { Start-Service -Name $ServiceName -ErrorAction Stop }
        catch {
            $parts = @(); $e = $_.Exception
            while ($e) { $parts += $e.Message.Trim(); $e = $e.InnerException }
            $script:StartFailure = (@($parts | Select-Object -Unique) -join ' · ') -replace '\s+', ' '
            $wait = 10
        }
        for ($i = 0; $i -lt $wait; $i++) {
            Start-Sleep -Milliseconds 500
            if (Proxy-Ready) {
                Ok 'Windows arka plan hizmeti çalışıyor.'
                return $true
            }
        }
        if (-not $script:StartFailure) { $script:StartFailure = 'hizmet açıldı ama 443 portunu dinlemedi' }
        if ($attempt -eq 1) {
            Info "Hizmet ilk denemede başlamadı ($($script:StartFailure)). Yeniden deneniyor."
            Stop-Service -Name $ServiceName -Force -ErrorAction SilentlyContinue
            Start-Sleep -Seconds 3
        }
    }
    Bad "Proxy başlamadı: $($script:StartFailure)"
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
        -Settings $settings -Description 'EMYDPI - Discord/Roblox/Wattpad erişim proxy''si' -Force -ErrorAction Stop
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
    if ($svc -contains 'Discord') {
        if ((Get-ServiceOption 'apprestart') -eq 'off') { Info 'Discord yeniden açılmadı (ayarın böyle). Bağlanamıyorsa Discord''u kapatıp aç.' }
        else { Restart-Discord }
    }
    if ($svc -contains 'Roblox') {
        if (@(Get-Process -Name 'RobloxPlayerBeta', 'RobloxStudioBeta' -ErrorAction SilentlyContinue).Count) {
            Info 'Roblox açık: kapatıp yeniden aç.'
        } else { Ok 'Roblox hazır, açabilirsin.' }
    }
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
    try {
        Add-Type -AssemblyName System.ServiceProcess
        [ServiceProcess.ServiceController]::GetServices() |
            Where-Object { ($_.ServiceName -match $ConflictPattern -or $_.DisplayName -match $ConflictPattern) -and
                           ([string]$_.Status -eq 'Running' -or [string]$_.StartType -ne 'Disabled') } |
            ForEach-Object { $list += [pscustomobject]@{ Kind = 'servis'; Name = $_.ServiceName; Info = [string]$_.Status } }
        [ServiceProcess.ServiceController]::GetDevices() |
            Where-Object { $_.ServiceName -match 'windivert' -and [string]$_.Status -eq 'Running' } |
            ForEach-Object { $list += [pscustomobject]@{ Kind = 'sürücü'; Name = $_.ServiceName; Info = [string]$_.Status } }
    } catch {
        Get-CimInstance Win32_Service -ErrorAction SilentlyContinue |
            Where-Object { ($_.Name -match $ConflictPattern -or $_.DisplayName -match $ConflictPattern) -and ($_.State -eq 'Running' -or $_.StartMode -ne 'Disabled') } |
            ForEach-Object { $list += [pscustomobject]@{ Kind = 'servis'; Name = $_.Name; Info = $_.State } }
        Get-CimInstance Win32_SystemDriver -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match 'windivert' -and $_.State -eq 'Running' } |
            ForEach-Object { $list += [pscustomobject]@{ Kind = 'sürücü'; Name = $_.Name; Info = $_.State } }
    }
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

# 443 portunu EMYDPI dışında tutan program. Yoksa $null döner.
$PortFixHint = 'EMYDPI bunu senin için kapatabilir.'
# EMYDPI önce açılırsa 443'ü Apache gibi programlarla paylaşır. Program önce açıldıysa Windows, LocalService hesabının
# aynı porta yerleşmesine izin vermez. -ForStart: hizmet yeniden başlatılacak, birlikte çalışan programı da bildir.
function Get-PortBlocker([switch]$ForStart) {
    $own = @(Get-ProxyPids)
    $listeners = @(Get-Listeners 443 | Where-Object { @($MainIp, '0.0.0.0', '::') -contains $_.LocalAddress })
    if (-not $ForStart -and @($listeners | Where-Object { $_.LocalAddress -eq $MainIp -and $own -contains $_.OwningProcess }).Count) { return $null }
    $busy = @($listeners | Where-Object { $own -notcontains $_.OwningProcess })
    if ($busy.Count -eq 0) { return $null }
    $id = [int]$busy[0].OwningProcess
    $name = [string](Get-Process -Id $id -ErrorAction SilentlyContinue).ProcessName
    if (-not $name) { $name = 'bilinmeyen işlem' }
    # PID 4 Windows çekirdeğidir: portu IIS gibi bir hizmet adına tutar.
    $filter = if ($id -eq 4) { "State='Running' AND (Name='W3SVC' OR Name='SstpSvc')" } else { "ProcessId=$id" }
    $services = @(Get-CimInstance Win32_Service -Filter $filter -ErrorAction SilentlyContinue)
    $protected = @('System', 'Idle', 'svchost', 'lsass', 'services', 'wininit', 'winlogon', 'csrss', 'smss')
    # Tek hizmet varsa o durdurulur. Hizmeti olmayan sıradan program kapatılır. Ortak Windows işlemlerine dokunulmaz.
    $how = if ($services.Count -eq 1) { 'service' } elseif (-not $services.Count -and $id -gt 4 -and $protected -notcontains $name) { 'process' } else { '' }
    $label = "$name (PID $id)"
    if ($services.Count) { $label += ' · hizmet: ' + (@($services | ForEach-Object { $_.DisplayName }) -join ', ') }
    [pscustomobject]@{ Id = $id; Name = $name; Label = $label; Services = $services; How = $how }
}

function Clear-Port443($blocker) {
    try {
        if ($blocker.How -eq 'service') {
            $service = $blocker.Services[0]
            Stop-Service -Name $service.Name -Force -ErrorAction Stop
            # Açılışta yeniden portu almasın. Silinmez, Hizmetler ekranından elle başlatılabilir.
            if ($service.StartMode -eq 'Auto') { Set-Service -Name $service.Name -StartupType Manual -ErrorAction Stop }
            Ok "$($service.DisplayName) hizmeti durduruldu. Artık Windows açılışında kendiliğinden başlamaz, gerektiğinde Hizmetler ekranından başlatabilirsin."
        } elseif ($blocker.How -eq 'process') {
            Stop-Process -Id $blocker.Id -Force -ErrorAction Stop
            Ok "$($blocker.Name) kapatıldı."
            Info 'EMYDPI çalışmaya başladıktan sonra bu programı yeniden açabilirsin.'
        } else { return $false }
    } catch { Bad ("$($blocker.Name) kapatılamadı: " + $_.Exception.Message); return $false }
    for ($i = 0; $i -lt 20; $i++) {
        if (-not (Get-PortBlocker -ForStart)) { return $true }
        Start-Sleep -Milliseconds 250
    }
    return $false
}

function Test-Port443 {
    $blocker = Get-PortBlocker -ForStart
    if (-not $blocker) { return $true }
    Bad "443 portunu başka bir program kullanıyor: $($blocker.Label)"
    if ($blocker.How) {
        $go = [bool]$FreePort
        if (-not $go -and -not $NoPrompt) {
            $what = if ($blocker.How -eq 'service') { 'Bu hizmeti durdurup açılışta başlamasını kapatayım mı?' } else { 'Bu programı kapatayım mı?' }
            $go = (Read-Host "    $what (E/H)") -match '^[EeYy]'
        }
        if ($go) {
            if (Clear-Port443 $blocker) { Ok '443 portu boşaldı.'; return $true }
            Bad '443 portu boşaltılamadı.'
            return $false
        }
        Info $PortFixHint
    } else {
        Info 'Bu, Windows''un ortak bir işlemi olduğu için EMYDPI kapatmaz. Portu kullanan özelliği (IIS, SSTP VPN sunucusu gibi) kendin kapat, sonra tekrar dene.'
    }
    Info 'EMYDPI önce açılmalı. Çalışmaya başladıktan sonra Apache gibi programların çoğunu yeniden açabilirsin, birlikte çalışırlar.'
    return $false
}

# Son kurulum hatası bağlantı raporuna eklenir. Kurulum başarılı olunca silinir.
$InstallNote = Join-Path $Dir 'emydpi-kurulum.txt'
function Save-InstallNote([string]$text) {
    try {
        if ($text) { [IO.File]::WriteAllText($InstallNote, ((Get-Date -Format 'yyyy-MM-dd HH:mm') + ' · ' + $text), (New-Object Text.UTF8Encoding $false)) }
        else { Remove-Item -LiteralPath $InstallNote -Force -ErrorAction SilentlyContinue }
    } catch { }
}

function Show-InstallState {
    Step 'Kurulum durumu'
    $service = Get-ProxyService
    if (-not $service) { Info 'Windows hizmeti kurulu değil.' }
    elseif (-not (Test-ProxyServiceHealth $service)) { Info "Windows hizmeti onarım istiyor (durum: $($service.State), başlangıç: $($service.StartMode))." }
    elseif (Proxy-Ready) { Ok 'Windows hizmeti çalışıyor.' }
    else { Info "Windows hizmeti kurulu ancak 443 portunu dinlemiyor (durum: $($service.State))." }
    $blocker = Get-PortBlocker
    if ($blocker) { Info "443 portunu kullanan program: $($blocker.Label)" }
    $stale = @(if ($service) { Get-StaleHosts (Get-InstalledServices) })
    if ($stale.Count) { Bad "hosts dosyasında eski kayıtlar var: $(Get-StaleHostsText $stale)" }
    $c = @(Get-Conflicts)
    if ($c.Count) { Info ('Çakışan program: ' + (@($c | ForEach-Object { $_.Name } | Select-Object -Unique) -join ', ')) }
    if (Test-Path -LiteralPath $InstallNote) {
        try { Info ('Son kurulum hatası: ' + ([IO.File]::ReadAllText($InstallNote)).Trim()) } catch { }
    }
}

# ---------------- bağlantı testi ----------------
function Test-DiscordManifest {
    Step 'Discord masaüstü güncellemesi'
    $proxyIds = @(Get-ProxyPids)
    if (!$proxyIds.Count) {
        Bad 'EMYDPI proxy çalışmıyor. Durum sayfasından Kur veya Başlat seçeneğini kullan.'
        return $false
    }
    $listener = Get-NetTCPConnection -LocalAddress $MainIp -LocalPort 443 -State Listen -ErrorAction SilentlyContinue
    if (!$listener -or $proxyIds -notcontains $listener.OwningProcess) {
        Bad 'EMYDPI işlemi açık ancak yerel 443 portunu dinlemiyor. Günlükteki başlangıç hatasını kontrol et.'
        return $false
    }
    # 127.0.0.1: hosts dosyası korunduğu için kalan eski kayıt. Hizmet orada da dinler.
    if (-not @([Net.Dns]::GetHostAddresses('updates.discord.com') | Where-Object { @($MainIp, '127.0.0.1') -contains "$_" }).Count) {
        Bad 'Discord güncelleme adresi EMYDPI''ye yönlenmiyor. Durum sayfasında Discord seçimini kontrol edip Onar seçeneğini kullan.'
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
    $result = [EmyProxy]::Diagnose($LogFile, ($svc -join ','))
    if ($svc -contains 'Discord') {
        try { $ok = Test-DiscordManifest }
        catch { Bad 'Discord güncelleme adresi kontrol edilemedi.'; $ok = $false }
        if (-not $ok -and $result -eq 0) { $result = 6 }
    }
    return $result
}

# ---------------- yönlendirme ----------------
# hosts kayıtlarını ve DNS kuralını seçili servislere ve eklenen sitelere göre yazar.
# İkisi de yazılamadıysa $false döner.
function Set-Routing([string[]]$svc) {
    $domains = @($svc | ForEach-Object { $ServiceDomains[$_] })
    $custom = @(Get-CustomHostNames)
    Step ('Yönlendirme: ' + ($svc -join ' ve ') + $(if ($custom.Count) { " + $($custom.Count / 2) site" }))
    $lines = @($domains | ForEach-Object { Get-HostsLine $_ }) + @($custom | ForEach-Object { "$PoolIp`t$_" })
    $cur = Read-Hosts
    $outside = Remove-ForeignEntries (Remove-Block $cur) ($domains + $custom)
    $m = [regex]::Match($cur, '(?s)' + [regex]::Escape($Begin) + '(.*?)' + [regex]::Escape($End))
    $curLines = @()
    if ($m.Success) { $curLines = @($m.Groups[1].Value -split "`r?`n" | Where-Object { $_ -like '127.*' }) }
    $sameSvc = $m.Success -and ([regex]::Match($cur, '# Servisler: ([A-Za-z,]+)').Groups[1].Value -eq ($svc -join ','))
    $hostsOk = $true
    if ($sameSvc -and $outside.Removed -eq 0 -and (($curLines -join "`n") -eq ($lines -join "`n"))) {
        Ok 'hosts kayıtları zaten doğru, dokunulmadı.'
    } else {
        $block = @($Begin, ('# Servisler: ' + ($svc -join ',')), ('# Kurulum: ' + (Get-Date -Format 'yyyy-MM-dd HH:mm'))) + $lines + @($End)
        $hostsOk = Write-Hosts ($outside.Text.TrimEnd() + "`r`n`r`n" + ($block -join "`r`n") + "`r`n")
        if ($hostsOk) {
            if ($outside.Removed) { Ok "Başka araçlardan kalan $($outside.Removed) eski hosts kaydı temizlendi." }
            Ok "$($lines.Count) adres yönlendirildi."
        }
    }

    Step 'Servis DNS kuralları'
    $dnsOk = $false
    try { Set-DnsRules $svc; Clear-DnsClientCache -ErrorAction SilentlyContinue; $dnsOk = Test-DnsRules $svc } catch { }
    if ($dnsOk) { Ok 'Seçilen servislerin DNS sorguları EMYDPI üzerinden çözülecek.' }
    else { Remove-DnsRules; Info 'DNS kuralı bu bilgisayarda kullanılamadı, hosts kayıtlarıyla devam ediliyor.' }
    Info 'Mevcut sistem DNS ayarı korundu. Cloudflare seçeneği Ayarlar bölümünde.'
    ipconfig /flushdns | Out-Null

    if (-not $hostsOk) {
        Show-HostsBlocked
        # Eski sürümden kalan hosts bloğu farklı servis seçimi içeriyorsa DNS kuralı onu tamamlar
        if (-not $dnsOk) { return $false }
        $stale = @(Get-StaleHosts $svc)
        if ($stale.Count) {
            Bad "hosts dosyasında eski kayıtlar kaldı. Şu adresler açılmayabilir: $(Get-StaleHostsText $stale)"
            Info 'Antivirüsünün raporlarında hosts engeli varsa EMYDPI''ye izin ver, sonra Onar''a bas. Korumayı tamamen kapatma.'
        } else { Ok 'Sorun değil: yönlendirme DNS kuralıyla yapıldı, hosts dosyası gerekmedi.' }
    }
    return $true
}

# Yönlendirmeleri kaldırır. Hepsi kalktıysa $true döner.
function Remove-Routing {
    Remove-DnsRules
    $ok = $true
    if (Hosts-Active) { $ok = Write-Hosts (Remove-Block (Read-Hosts)) }
    ipconfig /flushdns | Out-Null
    return [bool]($ok -and -not @(Get-DnsRules).Count)
}

# Kurulumdan sonra seçili servisler gerçekten EMYDPI üzerinden açılıyor mu? Sertifikayı da doğrular.
$ServiceProbe = [ordered]@{ Discord = 'discord.com'; Roblox = 'www.roblox.com'; Wattpad = 'www.wattpad.com' }
function Test-ThroughHost([string]$HostName, [string]$Ip) {
    for ($try = 0; $try -lt 2; $try++) {
        $client = New-Object Net.Sockets.TcpClient
        try {
            $pending = $client.BeginConnect($Ip, 443, $null, $null)
            if (-not $pending.AsyncWaitHandle.WaitOne(3000)) { continue }
            $client.EndConnect($pending)
            $client.ReceiveTimeout = 9000; $client.SendTimeout = 9000
            $ssl = New-Object Net.Security.SslStream($client.GetStream(), $false)
            $ssl.AuthenticateAsClient($HostName)
            return $true
        } catch { } finally { $client.Close() }
    }
    return $false
}
function Test-Through([string[]]$svc) {
    Step 'Son kontrol'
    $bad = @()
    foreach ($name in $svc) {
        if (Test-ThroughHost $ServiceProbe[$name] $MainIp) { Ok "$name açılıyor." } else { $bad += $name }
    }
    if ($bad.Count) {
        Bad "$($bad -join ', ') şu an EMYDPI üzerinden açılmadı."
        Info "İnternetin açıksa Test sayfasındaki bağlantı testini çalıştır: hattına uyan yöntemi bulur. Olmazsa raporu bize gönder."
    }
}

# ---------------- uygulama içinden güncelleme ----------------
# ---------------- Discord'u indirme ----------------
$DiscordUrl = 'https://discord.com/api/downloads/distributions/app/installers/latest?channel=stable&platform=win&arch=x64'
# Resmî kurulum dosyasını indirir ve Discord'un dijital imzasını doğrular. İmza uymazsa dosya silinir, hata verir.
function Get-DiscordInstaller([string]$To) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]0
    $req = [Net.HttpWebRequest]::Create($DiscordUrl)
    $req.Proxy = $null; $req.Timeout = 20000; $req.ReadWriteTimeout = 30000; $req.UserAgent = 'EMYDPI'
    $resp = $req.GetResponse()
    try {
        if ($resp.ResponseUri.Scheme -ne 'https') { throw 'İndirme adresi güvenli değil.' }
        $size = $resp.ContentLength; $limit = 400MB
        if ($size -gt $limit) { throw 'Dosya beklenenden büyük.' }
        $in = $resp.GetResponseStream(); $out = [IO.File]::Create($To)
        try {
            $buf = New-Object byte[] 262144; $done = 0L; $next = 25
            while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
                $out.Write($buf, 0, $n); $done += $n
                if ($done -gt $limit) { throw 'Dosya beklenenden büyük.' }
                if ($size -gt 0 -and $done * 100 / $size -ge $next) { Info "Yüzde $next indirildi."; $next += 25 }
            }
            if ($size -gt 0 -and $done -ne $size) { throw 'İndirme yarım kaldı.' }
        } finally { $out.Dispose(); $in.Dispose() }
    } finally { $resp.Dispose() }
    $sign = Get-AuthenticodeSignature -LiteralPath $To
    if ($sign.Status -ne 'Valid' -or $sign.SignerCertificate.Subject -cnotmatch '(^|, )O="?Discord Inc\.?"?(,|$)') {
        Remove-Item -LiteralPath $To -Force -ErrorAction SilentlyContinue
        throw 'Dosyanın Discord imzası doğrulanamadı, silindi.'
    }
}

# Son yedi günün toplamı (emydpi-ozet.txt). Dosyayı hizmet yazar, bilgisayardan çıkmaz.
function Get-WeekStats([string]$Path = (Join-Path $DataDir 'emydpi-ozet.txt'), [datetime]$Today = (Get-Date).Date) {
    $sum = @(0, 0, 0, 0, 0, 0); $days = @{}
    if (Test-Path -LiteralPath $Path) {
        foreach ($line in (Get-Content -LiteralPath $Path -ErrorAction SilentlyContinue)) {
            $f = $line -split ';'
            $d = [datetime]::MinValue
            if ($f.Count -ne 7 -or -not [datetime]::TryParseExact($f[0], 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)) { continue }
            $ago = ($Today - $d).Days
            if ($ago -lt 0 -or $ago -gt 6) { continue }
            $n = @($f[1..6] | ForEach-Object { $v = 0; $null = [int]::TryParse($_, [ref]$v); $v })
            for ($i = 0; $i -lt 6; $i++) { $sum[$i] += $n[$i] }
            $days[$ago] = $n[0] + $n[1] + $n[2] + $n[3]
        }
    }
    [pscustomobject]@{ discord = $sum[0]; roblox = $sum[1]; wattpad = $sum[2]; site = $sum[3]; repairs = $sum[4]; home = $sum[5]
                       days = @(6..0 | ForEach-Object { if ($days.ContainsKey($_)) { $days[$_] } else { 0 } }) }
}

$UpdateNames = @('EMYDPI.bat', 'emydpi.ps1', 'emydpi-gui.ps1', 'emydpi-proxy.ps1', 'emydpi-proxy.cs',
                 'emydpi-service.cs', 'emydpi-service-install.ps1', 'emydpi.ico', 'emydpi-dil.txt', 'tarifler.txt')
function Get-PanelVersion([string]$Folder) {
    $text = [IO.File]::ReadAllText((Join-Path $Folder 'emydpi-gui.ps1'))
    $m = [regex]::Match($text, '(?m)^\$Version = \x27(\d+\.\d+\.\d+)\x27')
    if (-not $m.Success) { throw 'Paketin sürümü okunamadı.' }
    return [version]$m.Groups[1].Value
}
function New-UpdateClient {
    Add-Type -AssemblyName System.Net.Http
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]0   # Windows'un kendi TLS ayarı
    $c = [Net.Http.HttpClient]::new()
    $c.Timeout = [TimeSpan]::FromSeconds(90)
    $c.MaxResponseContentBufferSize = 30MB
    $c.DefaultRequestHeaders.UserAgent.ParseAdd('EMYDPI-Updater')
    return $c
}
# GitHub API yerine sayfa yönlendirmesi: API aynı IP'yi paylaşan hatlarda saatlik sınıra takılabilir.
function Get-LatestVersion($Client) {
    $r = $Client.GetAsync("$UpdateBase/latest", [Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
    try {
        $null = $r.EnsureSuccessStatusCode()
        $m = [regex]::Match($r.RequestMessage.RequestUri.AbsolutePath, '/releases/tag/v(\d+\.\d+\.\d+)$')
        if (-not $m.Success) { throw 'Son sürümün numarası okunamadı.' }
        return [version]$m.Groups[1].Value
    } finally { $r.Dispose() }
}
# Paketi indirir, SHA-256 değerini yayımlanan listeyle karşılaştırır. Uymazsa hata verir.
function Get-UpdatePackage($Client, [version]$New) {
    $sums = $Client.GetStringAsync("$UpdateBase/download/v$New/SHA256SUMS.txt").GetAwaiter().GetResult()
    $m = [regex]::Match($sums, '(?m)^([0-9a-fA-F]{64})\s+\*?EMYDPI\.zip\s*$')
    if (-not $m.Success) { throw 'VERIFY:Yayımlanan SHA-256 değeri bulunamadı.' }
    $bytes = $Client.GetByteArrayAsync("$UpdateBase/download/v$New/EMYDPI.zip").GetAwaiter().GetResult()
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hash = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '') } finally { $sha.Dispose() }
    if ($hash -ine $m.Groups[1].Value) { throw 'VERIFY:İndirilen dosyanın SHA-256 değeri yayımlanan değere uymuyor.' }
    return , $bytes
}
# Yalnızca klasörün içine açılan, beklenen dosyaları taşıyan paketi kabul eder. Dosya adlarını döndürür.
function Expand-UpdatePackage([byte[]]$Bytes, [string]$Folder, [version]$New) {
    Add-Type -AssemblyName System.IO.Compression
    $names = @()
    $zip = [IO.Compression.ZipArchive]::new([IO.MemoryStream]::new($Bytes), [IO.Compression.ZipArchiveMode]::Read)
    try {
        $total = 0L
        foreach ($e in $zip.Entries) {
            if ($e.FullName.EndsWith('/')) { continue }
            $total += $e.Length
            # Büyük-küçük harfe duyarlı: Türkçe Windows'ta duyarsız karşılaştırma I harfini tanımıyor.
            if ($e.FullName -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._-]*(/[A-Za-z0-9][A-Za-z0-9._-]*)*\z' -or $total -gt 100MB) {
                throw "VERIFY:Pakette beklenmeyen dosya var: $($e.FullName)"
            }
            $path = Join-Path $Folder ($e.FullName -replace '/', '\')
            $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $path))
            $in = $e.Open(); $out = [IO.File]::Create($path)
            try { $in.CopyTo($out) } finally { $out.Dispose(); $in.Dispose() }
            $names += $e.FullName
        }
    } finally { $zip.Dispose() }
    foreach ($n in $UpdateNames) { if ($names -cnotcontains $n) { throw "VERIFY:Pakette eksik dosya var: $n" } }
    if ((Get-PanelVersion $Folder) -ne $New) { throw 'VERIFY:Paketin sürümü beklenen sürüm değil.' }
    return $names
}
function Get-InstalledVersion {
    try { $v = [version](Get-Item -LiteralPath $ServiceExe -ErrorAction Stop).VersionInfo.FileVersion; return [version]"$($v.Major).$($v.Minor).$($v.Build)" }
    catch { return $null }
}
# Panelin açıldığı klasörü de yeniler. Yoksa oradaki EMYDPI.bat hep "yeni sürüm var" der.
function Copy-UpdateToPanel([string]$From, [string[]]$Names) {
    if ([IO.Path]::GetFullPath($Dir).TrimEnd('\') -ieq [IO.Path]::GetFullPath($ServiceDir).TrimEnd('\')) { return }
    if ((Test-Path -LiteralPath (Join-Path $Dir '.git')) -or (Test-Path -LiteralPath (Join-Path $Dir 'tests'))) {
        Info 'Geliştirme klasöründeki dosyalar değiştirilmedi.'; return
    }
    foreach ($n in $Names) {
        $to = Join-Path $Dir ($n -replace '/', '\')
        $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $to))
        Copy-Item -LiteralPath (Join-Path $From ($n -replace '/', '\')) -Destination $to -Force
    }
}
function Invoke-NewInstaller([string]$Folder, [string[]]$Arguments) {
    & $ProxyExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Folder 'emydpi.ps1') @Arguments | Out-Host
    return $LASTEXITCODE
}
function Update-Emydpi([string]$StageRoot = $env:ProgramFiles) {
    Step 'Yeni sürüm'
    $client = $null; $stage = $null
    try {
        try {
            $client = New-UpdateClient
            $new = Get-LatestVersion $client
            $installed = Get-InstalledVersion
            if ($new -le (Get-PanelVersion $Dir) -and (-not $installed -or $new -le $installed)) { Ok "En yeni sürümü kullanıyorsun: $new"; return 0 }
            Info "EMYDPI $new indiriliyor."
            $bytes = Get-UpdatePackage $client $new
            Ok 'Dosya indirildi ve doğrulandı.'
            # Program Files altına yalnızca yönetici yazabilir: doğrulanan dosyalar kurulana kadar değiştirilemez.
            $stage = Join-Path $StageRoot ('EMYDPI-Update-' + [guid]::NewGuid().ToString('N'))
            $null = New-Item -ItemType Directory -Path $stage -ErrorAction Stop
            $names = @(Expand-UpdatePackage $bytes $stage $new)
        } catch {
            $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
            if ($e.Message.StartsWith('VERIFY:')) { Bad $e.Message.Substring(7); Info 'Hiçbir şey değiştirilmedi.'; return 9 }
            Bad "Yeni sürüm indirilemedi: $($e.Message)"; Info 'Hiçbir şey değiştirilmedi.'; return 8
        }
        $code = 0
        if ($installed -and $installed -lt $new) {
            $mode = 'auto'
            $line = Get-Content -LiteralPath $ServiceConf -ErrorAction SilentlyContinue | Where-Object { $_ -like 'mode=*' } | Select-Object -First 1
            if ($line) { $mode = $line.Substring(5) }
            # Elle başlatmada kapalıysa güncellemeden sonra da kapalı kalsın.
            $wasOff = (Get-ServiceOption 'startup') -eq 'manual' -and -not (Proxy-Ready)
            $code = Invoke-NewInstaller $stage @('-Action', 'install', '-Mode', $mode, '-NoPrompt', '-NoAppRestart')
            if ((Get-InstalledVersion) -ne $new) {
                if ($code -eq 0) { $code = 1 }
                Bad 'Yeni sürüm kurulamadı.'
                return $code
            }
            if ($wasOff) { $null = Invoke-NewInstaller $stage @('-Action', 'stop') }
        }
        try { Copy-UpdateToPanel $stage $names }
        catch { Info "Panel klasörü yenilenemedi: $($_.Exception.Message)" }
        if ($code -eq 0) { Ok "EMYDPI $new hazır." }
        return $code
    } finally {
        if ($client) { $client.Dispose() }
        if ($stage) { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# ---------------- kısayollar ----------------
# Kısayol paneli açar, Windows her zamanki gibi yönetici izni sorar. Kullanıcı masaüstündekini silerse yeniden eklenmez.
$StartLink   = Join-Path ([Environment]::GetFolderPath('CommonPrograms')) 'EMYDPI.lnk'
$DesktopLink = Join-Path ([Environment]::GetFolderPath('CommonDesktopDirectory')) 'EMYDPI.lnk'
function Write-Shortcut([string]$Path) {
    $shell = New-Object -ComObject WScript.Shell
    try {
        $link = $shell.CreateShortcut($Path)
        $link.TargetPath = $ServiceExe; $link.Arguments = '--panel'; $link.WorkingDirectory = $ServiceDir
        $link.IconLocation = (Join-Path $ServiceDir 'emydpi.ico') + ',0'; $link.Description = 'EMYDPI paneli'
        $link.Save()
    } finally { $null = [Runtime.InteropServices.Marshal]::ReleaseComObject($shell) }
}
function Update-Shortcuts {
    try {
        Write-Shortcut $StartLink
        if ((Get-ServiceOption 'desktop') -eq 'on') { Write-Shortcut $DesktopLink }
        else { Remove-Item -LiteralPath $DesktopLink -Force -ErrorAction SilentlyContinue }
    } catch { Info ('Kısayol eklenemedi: ' + $_.Exception.Message) }
}
function Remove-Shortcuts { Remove-Item -LiteralPath $StartLink, $DesktopLink -Force -ErrorAction SilentlyContinue }

# ---------------- tüm siteler ----------------
$AllSitesPort = 44381
$ProxyKey = 'Software\Microsoft\Windows\CurrentVersion\Internet Settings'
function Get-DesktopUserSid {
    try { return ([Security.Principal.NTAccount](Get-InteractiveTaskUser)).Translate([Security.Principal.SecurityIdentifier]).Value }
    catch { return [Security.Principal.WindowsIdentity]::GetCurrent().User.Value }
}
# Windows'un otomatik proxy ayarı masaüstü kullanıcısına yazılır. Başka bir proxy varsa dokunulmaz. $false: uygulanamadı.
function Set-AllSitesProxy([bool]$On) {
    $sid = Get-DesktopUserSid
    $code = 1
    if ($sid -eq [Security.Principal.WindowsIdentity]::GetCurrent().User.Value -and (Test-Path -LiteralPath $ServiceExe)) {
        $p = Start-Process -FilePath $ServiceExe -ArgumentList '--all-sites', $(if ($On) { 'on' } else { 'off' }) -PassThru -Wait
        $code = $p.ExitCode
    } else {
        # Yönetici izni başka bir hesapla verildi: o hesabın değil, masaüstünü kullananın ayarı değişmeli.
        $key = "Registry::HKEY_USERS\$sid\$ProxyKey"
        try {
            $now = Get-ItemProperty -LiteralPath $key -ErrorAction Stop
            $mine = [string]$now.AutoConfigURL -like "http://127.0.0.1:$AllSitesPort/*"
            if (-not $On) { if ($mine) { Remove-ItemProperty -LiteralPath $key -Name AutoConfigURL -ErrorAction Stop }; $code = 0 }
            elseif ($mine) { $code = 0 }
            elseif ($now.ProxyEnable -or $now.AutoConfigURL) { $code = 3 }
            else { Set-ItemProperty -LiteralPath $key -Name AutoConfigURL -Value "http://127.0.0.1:$AllSitesPort/emydpi.pac" -ErrorAction Stop; $code = 0 }
        } catch { }
    }
    if ($On) {
        if ($code -eq 0) { Ok 'Tüm siteler açık: tarayıcıların EMYDPI üzerinden bağlanır.' }
        elseif ($code -eq 3) { Bad 'Windows''ta başka bir proxy ayarlı (VPN, şirket ya da başka bir program). Ona dokunulmadı, Tüm siteler bu yüzden devrede değil.' }
        else { Bad 'Tüm siteler için Windows proxy ayarı yazılamadı.' }
    }
    return $code -eq 0
}
function Test-AllSitesProxy {
    try { return [string](Get-ItemProperty -LiteralPath "Registry::HKEY_USERS\$(Get-DesktopUserSid)\$ProxyKey" -ErrorAction Stop).AutoConfigURL -like "http://127.0.0.1:$AllSitesPort/*" } catch { return $false }
}

# ---------------- Wi-Fi güç tasarrufu ----------------
# Windows'un kablosuz kart güç tasarrufu pingi dalgalandırabilir. Eski değerler saklanır, kapatınca geri yazılır.
$WifiBackup = Join-Path $ServiceDir 'emydpi-wifi.txt'
$WifiGroup = '19cbb8fa-5279-450e-9fac-8a3d5fedd0c1'; $WifiSetting = '12bbebe6-58d6-4636-95bb-3217ef867c1a'
$PowerCfg = Join-Path $env:SystemRoot 'System32\powercfg.exe'
function Get-WifiPower {
    try {
        $scheme = [regex]::Match((& $PowerCfg /getactivescheme | Out-String), '[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}').Value
        $v = @([regex]::Matches((& $PowerCfg /q $scheme $WifiGroup $WifiSetting | Out-String), '0x([0-9a-fA-F]{8})\s') | ForEach-Object { [Convert]::ToInt32($_.Groups[1].Value, 16) })
        if ($scheme -and $v.Count -ge 2) { return [pscustomobject]@{ Scheme = $scheme; Ac = $v[$v.Count - 2]; Dc = $v[$v.Count - 1] } }
    } catch { }
    return $null
}
function Set-WifiPower([bool]$On) {
    if ($On) {
        if (Test-Path -LiteralPath $WifiBackup) { return }
        $now = Get-WifiPower
        if (-not $now) { Info 'Bu bilgisayarda Wi-Fi güç ayarı yok, değiştirilmedi.'; return }
        [IO.File]::WriteAllText($WifiBackup, "$($now.Scheme)|$($now.Ac)|$($now.Dc)")
        $want = @($now.Scheme, 0, 0)
    } else {
        if (-not (Test-Path -LiteralPath $WifiBackup)) { return }
        $want = ([IO.File]::ReadAllText($WifiBackup)).Trim().Split('|')
        Remove-Item -LiteralPath $WifiBackup -Force -ErrorAction SilentlyContinue
        if ($want.Count -ne 3 -or $want[0] -notmatch '^[0-9a-fA-F-]{36}$' -or $want[1] -notmatch '^[0-3]$' -or $want[2] -notmatch '^[0-3]$') { return }
    }
    & $PowerCfg /setacvalueindex $want[0] $WifiGroup $WifiSetting $want[1] | Out-Null
    & $PowerCfg /setdcvalueindex $want[0] $WifiGroup $WifiSetting $want[2] | Out-Null
    $active = Get-WifiPower
    if ($active -and $active.Scheme -eq $want[0]) { & $PowerCfg /setactive $want[0] | Out-Null }
    Ok $(if ($On) { 'Wi-Fi güç tasarrufu kapatıldı.' } else { 'Wi-Fi güç tasarrufu eski hâline getirildi.' })
}

# ---------------- adım adım sorun çözme ----------------
# Sırayla denetler, ilk sorunda durur. Son satır panelin göstereceği düğmedir: COZUM:<iş>
function Show-Fix([string]$Key, [string]$What, [string[]]$Advice) {
    Bad $What
    foreach ($a in $Advice) { Info $a }
    Write-Host "COZUM:$Key"
}
function Test-Port([string]$Ip, [int]$Port, [int]$Ms = 3000) {
    $c = New-Object Net.Sockets.TcpClient
    try { $w = $c.BeginConnect($Ip, $Port, $null, $null); return [bool]($w.AsyncWaitHandle.WaitOne($Ms) -and $c.Connected) } catch { return $false } finally { $c.Close() }
}
# Bilgisayarın saati kaç dakika yanlış? Öğrenilemezse 0.
function Get-ClockError {
    try {
        $q = [Net.WebRequest]::Create('http://www.msftconnecttest.com/connecttest.txt'); $q.Proxy = $null; $q.Timeout = 5000
        $r = $q.GetResponse(); try { $date = [string]$r.Headers['Date'] } finally { $r.Close() }
        return [math]::Abs(([DateTime]::UtcNow - [DateTime]::Parse($date, [Globalization.CultureInfo]::InvariantCulture, 'AdjustToUniversal')).TotalMinutes)
    } catch { return 0 }
}
# Yurt, okul, otel: ağa bağlı ama giriş sayfası doldurulmamış. Windows'un denetim sayfası yerine başka bir şey gelir.
function Test-LoginPage([string]$Url = 'http://www.msftconnecttest.com/connecttest.txt') {
    try {
        $q = [Net.WebRequest]::Create($Url); $q.Proxy = $null; $q.Timeout = 5000; $q.AllowAutoRedirect = $false
        $r = $q.GetResponse()
        try {
            if ([int]$r.StatusCode -ge 300) { return $true }
            return ([IO.StreamReader]::new($r.GetResponseStream())).ReadToEnd().Trim() -ne 'Microsoft Connect Test'
        } finally { $r.Close() }
    } catch [Net.WebException] { return [bool]($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq 511) } catch { return $false }
}
# Ağ, şifreli bağlantıların arasına kendi sertifikasıyla giriyor mu? Engelli olmayan bir siteyle bakılır.
function Test-CertificateSwap([string]$HostName = 'www.microsoft.com', [int]$Port = 443) {
    $client = New-Object Net.Sockets.TcpClient
    try {
        $pending = $client.BeginConnect($HostName, $Port, $null, $null)
        if (-not $pending.AsyncWaitHandle.WaitOne(4000)) { return $false }
        $client.EndConnect($pending); $client.ReceiveTimeout = 6000; $client.SendTimeout = 6000
        (New-Object Net.Security.SslStream($client.GetStream(), $false)).AuthenticateAsClient($HostName)
        return $false
    } catch { return [bool]($_.Exception.GetBaseException() -is [Security.Authentication.AuthenticationException]) } finally { $client.Close() }
}
# Cihazın yaptığını yapar: bilgisayarın ev adresine DNS sorusu sorar.
function Ask-HomeDns([string]$Ip, [string]$Name) {
    $u = New-Object Net.Sockets.UdpClient
    try {
        $u.Client.ReceiveTimeout = 4000
        $q = New-Object Collections.Generic.List[byte]
        $q.AddRange([byte[]]@(0x21, 0x07, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0))
        foreach ($part in $Name.Split('.')) { $q.Add([byte]$part.Length); $q.AddRange([Text.Encoding]::ASCII.GetBytes($part)) }
        $q.AddRange([byte[]]@(0, 0, 1, 0, 1))
        $null = $u.Send($q.ToArray(), $q.Count, $Ip, 53)
        $from = New-Object Net.IPEndPoint ([Net.IPAddress]::Any, 0)
        $a = $u.Receive([ref]$from)
        if ($a[7] -gt 0) { return ($a[-4..-1] -join '.') }
    } catch { } finally { $u.Close() }
    return ''
}
function Solve-Problem([string]$What) {
    Step 'Kontrol ediliyor'
    if (Test-LoginPage) {
        Show-Fix 'login' 'Bu ağda giriş yapman gerekiyor.' 'Yurt, okul ve otel Wi-Fi''ında internet, giriş sayfasından sonra açılır. Giriş sayfasını aç, giriş yap, sonra yeniden kontrol et.'; return 6
    }
    if (-not (@('1.1.1.1', '8.8.8.8', '9.9.9.9') | Where-Object { Test-Port $_ 443 } | Select-Object -First 1)) {
        Show-Fix 'retry' 'İnternet bağlantısı yok.' 'Bu EMYDPI ile ilgili değil. Modemi kapatıp 30 saniye sonra aç, internet gelince yeniden dene.'; return 5
    }
    Ok 'İnternet bağlantısı var.'
    $clock = Get-ClockError
    if ($clock -gt 10) {
        Show-Fix 'clock' "Bilgisayarın saati $([int]$clock) dakika yanlış." 'Saat yanlışken siteler güvenlik hatası verir. Windows saat ayarında "Saati otomatik ayarla"yı aç.'; return 6
    }
    $service = Get-ProxyService
    if (-not $service) { Show-Fix 'install' 'EMYDPI kurulu değil.' 'Kur düğmesine bas, bir dakikadan kısa sürer.'; return 6 }
    if (-not (Test-Path -LiteralPath $ServiceExe)) {
        Show-Fix 'install' 'EMYDPI''nin programı silinmiş. Büyük olasılıkla antivirüs sildi.' @('Antivirüsünün karantina ya da koruma geçmişi sayfasını aç. emy-service.exe dosyasını geri yükle ve izin ver.', 'Sonra Onar''a bas. Antivirüsünü kapatma.'); return 6
    }
    $c = @(Get-Conflicts | ForEach-Object { $_.Name } | Select-Object -Unique)
    if ($c.Count) { Show-Fix 'install' "$($c -join ', ') de çalışıyor." 'EMYDPI ile aynı işi yapıyor, ikisi birlikte bağlantıyı bozar. Onar''a basınca durdurmayı soracağım.'; return 6 }
    Ok 'Çakışan program yok.'
    if (-not (Proxy-Ready)) {
        $b = Get-PortBlocker
        if ($b) { Show-Fix 'install' "443 portunu $($b.Label) kullanıyor." 'EMYDPI bu yüzden başlayamıyor. Onar''a bas, ne yapılacağını sorarım.'; return 6 }
        Show-Fix 'start' 'EMYDPI şu an kapalı.' 'Başlat''a bas.'; return 6
    }
    Ok 'EMYDPI çalışıyor.'
    $svc = @(Get-InstalledServices)
    if ($What -eq 'device') { return (Test-HomeMode $svc) }
    if ($What -eq 'discord' -or $What -eq 'roblox') {
        $name = @{ discord = 'Discord'; roblox = 'Roblox' }[$What]
        if ($svc -notcontains $name) { Show-Fix 'select' "$name seçili değil." "Durum sayfasında $name kutusunu aç ve Değişikliği uygula'ya bas."; return 6 }
        $svc = @($name)
    }
    $stale = @(Get-StaleHosts @(Get-InstalledServices))
    if ($stale.Count) {
        Show-Fix 'hosts' "hosts dosyasında eski kayıtlar kalmış: $(Get-StaleHostsText $stale)" @('Önce Onar''a bas.', 'Aynı uyarı yine gelirse antivirüsün dosyayı koruyordur. Nasıl çözülür sayfasında anlatılıyor.'); return 6
    }
    foreach ($name in $svc) {
        $ip = try { @([Net.Dns]::GetHostAddresses($ServiceProbe[$name]) | ForEach-Object { "$_" }) } catch { @() }
        if (-not @($ip | Where-Object { $_ -like '127.*' }).Count) { Show-Fix 'install' "$name adresi EMYDPI'ye yönlenmiyor." 'Yönlendirme silinmiş. Onar''a basınca yeniden yazılır.'; return 6 }
    }
    Ok 'Yönlendirmeler yerinde.'
    $targets = @($svc | ForEach-Object { $ServiceProbe[$_] })
    if ($What -eq 'roblox') { $targets += 'apis.roblox.com', 'create.roblox.com', 'clientsettingscdn.roblox.com' }
    foreach ($t in $targets) {
        if (Test-ThroughHost $t ((Get-HostsLine $t) -split "`t")[0]) { Ok "$t açılıyor." }
        elseif (Test-CertificateSwap) { Show-Fix 'retry' 'Bu ağ güvenli bağlantıların arasına kendi sertifikasıyla giriyor.' @('Okul ve iş ağlarında olur. EMYDPI burada çalışmaz.', 'Bu ağda şifre yazarken dikkatli ol. Telefonunun internetini paylaşarak dene.'); return 6 }
        else { Show-Fix 'test' "$t açılmıyor." 'Hattına uyan yöntem değişmiş olabilir. Testi başlat''a bas, çalışanı bulup kaydeder.'; return 6 }
    }
    if ($What -eq 'discord') {
        if (-not @(Get-DiscordLauncherPaths).Count) { Show-Fix 'getdiscord' 'Discord bu bilgisayarda kurulu değil.' 'İndir ve kur''a basarsan resmî kurulum dosyası indirilir.'; return 6 }
        if ((Get-ServiceOption 'bridge') -eq 'on' -and -not (Test-UpdateBridgeReady)) { Show-Fix 'install' 'Discord güncelleme köprüsü çalışmıyor.' 'Onar''a bas.'; return 6 }
        Ok 'Discord kurulu.'
    }
    if ((Get-ServiceOption 'allsites') -eq 'on' -and $What -eq 'site') {
        if (-not (Test-AllSitesProxy)) { Show-Fix 'install' 'Tüm siteler açık ama Windows başka bir proxy kullanıyor.' 'VPN ya da proxy programını kapat, sonra Onar''a bas.'; return 6 }
        Ok 'Tüm siteler ayarı devrede.'
    }
    Ok 'EMYDPI tarafında sorun yok.'
    Write-Host 'COZUM:tips'
    return 0
}
function Test-HomeMode([string[]]$svc) {
    $lanState = Get-LanState
    if ($lanState.Set -ne 'on') { Show-Fix 'home' 'Ev Modu kapalı.' 'Ev Modu sayfasından aç, sonra cihazındaki adımları yap.'; return 6 }
    if (-not $lanState.Ip) { Show-Fix 'retry' 'Ev ağında dinlenemiyor.' @('Bilgisayar modeme bağlı mı bak. VPN açıksa kapat.', 'Başka bir program 53 ya da 443 portunu kullanıyor olabilir, ayrıntısı Günlük sayfasında.'); return 6 }
    Ok "Cihazlara yazılacak adres: $($lanState.Ip)"
    if ($lanState.Public) { Show-Fix 'network' 'Windows bu ağı Genel sayıyor ve cihazları engelliyor.' 'Kendi ev ağınsa bağlı ağı aç, ağ profilini "Özel ağ" yap.'; return 6 }
    if (-not (Test-LanFirewall)) { Show-Fix 'install' 'Güvenlik duvarı izni silinmiş.' 'Onar''a basınca yalnızca ev ağına açık izin yeniden eklenir.'; return 6 }
    Ok 'Ağ türü ve güvenlik duvarı uygun.'
    $probe = $ServiceProbe[$svc[0]]
    if ((Ask-HomeDns $lanState.Ip $probe) -ne $lanState.Ip) { Show-Fix 'install' 'Cihazların soracağı DNS cevap vermiyor.' 'Onar''a bas. Sürerse 53 portunu başka bir program kullanıyor olabilir.'; return 6 }
    if (-not (Ask-HomeDns $lanState.Ip 'www.microsoft.com')) { Show-Fix 'test' 'Cihazların diğer siteler için sorduğu DNS soruları cevapsız.' 'Testi başlat''a bas.'; return 6 }
    if (-not (Test-ThroughHost $probe $lanState.Ip)) { Show-Fix 'test' 'Cihazların bağlantısı siteye ulaşmıyor.' 'Testi başlat''a bas, hattına uyan yöntemi bulur.'; return 6 }
    Ok 'Bu bilgisayar cihazlara cevap veriyor.'
    $old = @(Get-LanDevices | Where-Object { $_.ip -ne $lanState.Ip })
    if ($old.Count) { Show-Fix 'home' "Bu bilgisayarın adresi değişmiş. Cihazda $($old[0].ip) yazıyor." "Cihazdaki DNS'i $($lanState.Ip) yap, sonra modemde bu adresi sabitle."; return 6 }
    Write-Host 'COZUM:tips'
    return 0
}

# ---------------- işlemler ----------------
switch ($Action) {
    'devices' {
        if (-not $Device) { Bad 'Cihaz seçilmedi.'; exit 1 }
        $ip = ''
        if ($DeviceOp -eq 'add') {
            $ip = (Get-LanState).Ip
            if (-not $ip) { Bad 'Önce Ev Modunu aç.'; exit 1 }
        }
        Set-LanDevice $Device ($DeviceOp -eq 'add') $ip
        Ok 'Cihaz listesi güncellendi.'
    }

    'update' { exit ([int](Update-Emydpi | Select-Object -Last 1)) }

    'install' {
        Test-Windows
        $svc = @(Resolve-Services)
        $domains = @($svc | ForEach-Object { $ServiceDomains[$_] })

        Step 'Kontroller'
        Resolve-Conflicts
        if (-not (Test-Port443)) { Save-InstallNote '443 portu dolu'; exit 4 }

        # Hizmet hazır olmadan yönlendirmeleri değiştirme.
        Step 'Windows hizmeti'
        try { Install-ProxyService $svc }
        catch {
            $reason = ([string]$_.Exception.Message -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1)
            Bad "Windows hizmeti kurulamadı: $reason"
            Info 'Bağlantı testi ekranından rapor alıp bize gönderirsen nedeni raporda görürüz.'
            Save-InstallNote "hizmet kurulamadı: $reason"
            exit 1
        }
        Save-InstallNote ''
        if ($Mode -ne 'auto') { Info "Yöntem elle seçildi: $Mode. Sorun yaşarsan Otomatik'e dön." }
        if (-not (Set-Routing $svc)) { exit 2 }

        Step 'Uygulamalar'
        if ($svc -contains 'Discord') { Update-DiscordSettings }
        else { Clear-DiscordSettings }
        if (-not $NoAppRestart) { Restart-Apps $svc }
        Test-Through $svc
        Show-LanState
        $null = Set-AllSitesProxy ((Get-ServiceOption 'allsites') -eq 'on')
        if ($WifiBoost) { Set-WifiPower ($WifiBoost -eq 'on') }
        Update-Shortcuts
        if ((Get-ServiceOption 'startup') -eq 'manual') { Info "Windows açılınca EMYDPI kapalı gelir. Kullanmak için Başlat'a basarsın." }
        Ok 'Kurulum tamam.'
    }

    'uninstall' {
        Step 'Kaldırma'
        # Yönlendirmeler temizlenene kadar çalışan proxy'yi durdurma.
        Remove-DnsRules
        $dnsRemaining = @(Get-DnsRules).Count -gt 0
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
        Set-WifiPower $false
        Remove-Shortcuts
        Stop-Proxy
        $null = Set-AllSitesProxy $false      # hizmet durduktan sonra: çalışırken simge ayarı geri yazar
        Clear-DiscordSettings
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
        Remove-ProxyService
        if ($DataDir -ne $ServiceData) { Remove-Item $StateFile, $DnsCache -ErrorAction SilentlyContinue }
        Remove-Item $ReportFile -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath 'HKCU:\Software\EMYDPI' -Recurse -Force -ErrorAction SilentlyContinue      # panelin dil ve renk tercihi
        Ok 'hosts kayıtları silindi. EMYDPI tamamen kaldırıldı.'
    }

    'start' {
        Step 'Başlatma'
        if (-not (Test-Port443)) { exit 4 }
        $manual = (Get-ServiceOption 'startup') -eq 'manual'
        if (-not (Start-Proxy)) {
            # Elle başlatmada yarım kalan yönlendirme bırakma: siteler eskisi gibi kalsın.
            if ($manual) { $null = Remove-Routing }
            exit 7
        }
        $installedSvc = @(Get-InstalledServices)
        # Elle başlatmada yönlendirmeler Durdur ile kaldırılır, burada geri yazılır.
        if ($manual -and -not (Set-Routing $installedSvc)) { exit 2 }
        if ($installedSvc -contains 'Discord') { Update-DiscordSettings }
        if ((Get-ServiceOption 'allsites') -eq 'on') { $null = Set-AllSitesProxy $true }
        if (-not $NoAppRestart) { Restart-Apps $installedSvc }
        Test-Through $installedSvc
    }

    'stop' {
        Step 'Durdurma'
        if ((Get-ServiceOption 'startup') -eq 'manual') {
            # Yönlendirmeler kalırsa kapalıyken seçili siteler hiç açılmaz. Önce onları kaldır.
            if (-not (Remove-Routing)) {
                Show-HostsBlocked
                Info 'Yönlendirmeler kaldırılamadığı için proxy açık bırakıldı.'
                exit 2
            }
            Stop-Proxy
            $null = Set-AllSitesProxy $false
            Clear-DiscordSettings
            Ok 'EMYDPI durduruldu. Seçili siteler normal bağlantını kullanır.'
        } else {
            Stop-Proxy
            $null = Set-AllSitesProxy $false
            Clear-DiscordSettings
            Ok 'Proxy durduruldu.'
            if ((Hosts-Active) -or @(Get-DnsRules).Count) { Info 'Proxy kapalıyken Discord/Roblox/Wattpad bağlanamaz. Tekrar açmak için Başlat''a bas.' }
        }
    }

    # Program kurulu kalır, bilgisayardaki tüm değişiklikler geri alınır.
    'restore' {
        Step 'Eski haline getirme'
        if (Test-Path $DnsBackup) { Restore-SystemDns }
        $clean = Remove-Routing
        if (-not $clean) {
            Show-HostsBlocked
            Info 'Yönlendirmeler kaldırılamadığı için proxy açık bırakıldı. Dosya iznini verip yeniden dene.'
            exit 2
        }
        Set-WifiPower $false
        Stop-Proxy
        $null = Set-AllSitesProxy $false
        Clear-DiscordSettings
        try { if (Get-ProxyService) { Set-Service -Name $ServiceName -StartupType Manual -ErrorAction Stop } } catch { }
        Ok 'Yönlendirmeler, DNS kuralı ve Discord ayarı geri alındı. EMYDPI kapalı.'
        Info "Yeniden kullanmak için Onar'a bas. Ayarların ve eklediğin siteler duruyor."
    }

    # Elle başlatma seçiliyken Windows açılışında çalışır: önceki oturumdan kalan yönlendirmeleri kaldırır.
    'bootclean' {
        if ((Get-ServiceOption 'startup') -ne 'manual') { exit 0 }
        for ($i = 0; $i -lt 6; $i++) {
            if (Proxy-Ready) { exit 0 }      # hızlı başlatmada hizmet açık kalır, dokunma
            if (Remove-Routing) { exit 0 }
            Start-Sleep -Seconds 5
        }
        exit 2
    }

    'checksite' {
        Add-Type -Path $ProxyCs -ReferencedAssemblies 'System.dll', 'System.Core.dll', 'System.Security.dll'
        exit [EmyProxy]::CheckSite($LogFile, (ConvertTo-HostText $Site))
    }

    'related' {
        Add-Type -Path $ProxyCs -ReferencedAssemblies 'System.dll', 'System.Core.dll', 'System.Security.dll'
        exit [EmyProxy]::RelatedSites($LogFile, (ConvertTo-HostText $Site))
    }

    'voice' {
        Add-Type -Path $ProxyCs -ReferencedAssemblies 'System.dll', 'System.Core.dll', 'System.Security.dll'
        exit [EmyProxy]::VoiceCheck($LogFile)
    }

    'ping' {
        Add-Type -Path $ProxyCs -ReferencedAssemblies 'System.dll', 'System.Core.dll', 'System.Security.dll'
        exit [EmyProxy]::PingTest($LogFile)
    }

    'solve' { exit ([int](Solve-Problem $Problem | Select-Object -Last 1)) }

    'share' {
        $names = @(Get-CustomSites)
        if (-not $names.Count) { Info 'Paylaşılacak site yok.'; exit 1 }
        Write-Host (ConvertTo-ShareCode $names)
    }

    'sharecheck' {
        $names = ConvertFrom-ShareCode $Code
        if ($null -eq $names -or -not $names.Count) { Bad 'Bu kod okunamadı. Eksik kopyalanmış olabilir.'; exit 1 }
        Write-Host ('SITES:' + ($names -join ','))
    }

    'getdiscord' {
        Step 'Discord kurulumu'
        # Program klasörüne yalnızca yönetici yazabilir: imzası doğrulanan dosya açılana kadar değiştirilemez.
        if (-not (Test-Path -LiteralPath $ServiceExe)) { Bad "Önce EMYDPI'yi kur."; exit 1 }
        $setup = Join-Path $ServiceDir 'DiscordSetup.exe'
        try {
            Info 'Discord''un kendi sitesinden kurulum dosyası indiriliyor.'
            Get-DiscordInstaller $setup
            Ok 'Dosya indirildi, Discord imzası doğrulandı.'
        } catch {
            $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
            Bad "Discord indirilemedi: $($e.Message)"
            Info 'Durum sayfasında Discord''un açık olduğundan emin ol, sonra yeniden dene.'
            exit 8
        }
        # explorer üzerinden: Discord yönetici olarak değil, normal kullanıcı olarak kurulsun
        Start-Process explorer.exe -ArgumentList "`"$setup`""
        Ok 'Discord kurulumu açıldı.'
        Info 'Discord açılmazsa Ayarlar > Bakım > Discord''u onar''a bas.'
    }

    'sites' {
        $all = New-Object System.Collections.Generic.List[object]
        Get-CustomSites -All | ForEach-Object { $all.Add($_) }
        if ($SiteOp -eq 'list') {
            if (-not $all.Count) { Info 'Eklenmiş site yok.' }
            foreach ($s in $all) { Write-Host ('  {0,-40} {1}' -f $s.Name, $(if ($s.On) { 'açık' } else { 'kapalı' })) }
            exit 0
        }
        if (-not (Test-Path -LiteralPath $ServiceExe)) { Bad "Site eklemeden önce EMYDPI'yi kur."; exit 1 }
        if ($SiteOp -eq 'add' -and $Site.Contains(',')) {
            $names = @($Site -split ',' | ForEach-Object { ConvertTo-SiteName $_ } | Where-Object { $_ } | Select-Object -Unique)
            if (-not $names.Count) { Bad 'Listede eklenebilecek site yok.'; exit 1 }
            foreach ($n in $names) {
                $found = $all | Where-Object { $_.Name -eq $n } | Select-Object -First 1
                if ($found) { $found.On = $true; continue }
                if ($all.Count -ge $MaxSites) { Bad "En fazla $MaxSites site eklenebilir. Kalanlar eklenmedi."; break }
                $all.Add([pscustomobject]@{ Name = $n; On = $true })
            }
            Save-CustomSites $all
            Ok "$($names.Count) site eklendi."
            if ((Hosts-Active) -or @(Get-DnsRules).Count) { if (-not (Set-Routing @(Get-InstalledServices))) { exit 2 } }
            else { Info "Değişiklik, EMYDPI'yi başlattığında geçerli olur." }
            exit 0
        }
        $name = ConvertTo-SiteName $Site
        if (-not $name) {
            Bad "Geçerli bir site adı değil: $Site"
            Info 'Örnek: ornek.com. Discord, Roblox ve Wattpad için Durum sayfasındaki anahtarları kullan.'
            exit 1
        }
        $found = $all | Where-Object { $_.Name -eq $name } | Select-Object -First 1
        switch ($SiteOp) {
            'add' {
                if ($found) { $found.On = $true }
                elseif ($all.Count -ge $MaxSites) { Bad "En fazla $MaxSites site eklenebilir."; exit 1 }
                else { $all.Add([pscustomobject]@{ Name = $name; On = $true }) }
            }
            'remove'  { if ($found) { $null = $all.Remove($found) } }
            'enable'  { if ($found) { $found.On = $true } }
            'disable' { if ($found) { $found.On = $false } }
        }
        if (-not $found -and $SiteOp -ne 'add') { Bad "$name listede yok."; exit 1 }
        Save-CustomSites $all
        Ok $(switch ($SiteOp) { 'add' { "$name eklendi." } 'remove' { "$name listeden çıkarıldı." } 'enable' { "$name açıldı." } 'disable' { "$name kapatıldı." } })
        # Yönlendirme kuruluysa hemen uygula. Elle başlatmada kapalıyken yalnızca liste güncellenir.
        if ((Hosts-Active) -or @(Get-DnsRules).Count) {
            if (-not (Set-Routing @(Get-InstalledServices))) { exit 2 }
            if ($SiteOp -in 'add', 'enable') {
                Start-Sleep -Seconds 6      # hizmet listeyi 5 saniyede bir okur
                if (Test-ThroughHost $name $PoolIp) { Ok "$name açılıyor." }
                else { Info "$name şu an açılmadı. Siteler sayfasındaki Denetle ile nedenini görebilirsin." }
            }
        } else { Info "Değişiklik, EMYDPI'yi başlattığında geçerli olur." }
    }

    'test' {
        $svc = @(Resolve-Services)
        $code = Invoke-LineTest $svc
        try { Show-InstallState } catch { }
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
        $h = Hosts-Active; $d = @(Get-DnsRules).Count -gt 0; $p = Proxy-Ready; $sd = SystemDns-IsCloudflare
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
        if (($h -or $d) -and -not $p) { Bad 'Proxy kapalı: Discord/Roblox/Wattpad bağlanamaz. [3] ile başlat.' }
    }

    'statusjson' {
        # arayüz (emydpi-gui.ps1) için
        $service = Get-ProxyService
        $serviceHealth = Test-ProxyServiceHealth $service
        # Eski sürümün görevi yoksa yavaş görev sorgusunu atla. Kayıtlı her görevin burada bir dosyası olur.
        $legacy = $null
        $legacyFile = $true
        try { $legacyFile = Test-Path -LiteralPath (Join-Path $env:SystemRoot "System32\Tasks\$TaskName") } catch { }
        if ($legacyFile) { $legacy = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue }
        $proxyReady = [bool](Proxy-Ready)
        $portBusy = ''
        if (-not $proxyReady) { try { $blocker = Get-PortBlocker; if ($blocker) { $portBusy = $blocker.Label } } catch { } }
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
        $lanState = Get-LanState
        [pscustomobject]@{
            services  = @(Get-InstalledServices)
            hosts     = [bool](Hosts-Active)
            hostsstale = $(if ($service) { Get-StaleHostsText @(Get-StaleHosts (Get-InstalledServices)) } else { '' })
            dns       = [bool](@(Get-DnsRules).Count)
            sysdns    = [bool](SystemDns-IsCloudflare)
            proxy     = $proxyReady
            portbusy  = $portBusy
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
            startup   = (Get-ServiceOption 'startup')
            apprestart = (Get-ServiceOption 'apprestart')
            recipes   = (Get-ServiceOption 'recipes')
            allsites  = (Get-ServiceOption 'allsites')
            allsitesok = [bool](Test-AllSitesProxy)
            awake     = (Get-ServiceOption 'awake')
            desktop   = (Resolve-Desktop)
            wifiboost = $(if (Test-Path -LiteralPath $WifiBackup) { 'on' } else { 'off' })
            wifi      = [bool]@([Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() | Where-Object { $_.NetworkInterfaceType -eq 'Wireless80211' }).Count
            week      = (Get-WeekStats)
            discordapp = [bool]@(Get-DiscordLauncherPaths).Count
            link      = [bool](Test-Path -LiteralPath $LinkKey)
            # Kurulu hizmetin sürümü: panel daha yeniyse "Güncelle" düğmesini gösterir.
            installed = $(try { [string](Get-Item -LiteralPath $ServiceExe -ErrorAction Stop).VersionInfo.FileVersion } catch { '' })
            sites     = @(Get-CustomSites -All | ForEach-Object { [pscustomobject]@{ name = $_.Name; on = [bool]$_.On } })
            # "Neye dokunuyorum" ekranı
            hostslines = @((Read-Hosts) -split "`r?`n" | Where-Object { $_ -match '^127\.53\.53\.\d+\s' -or ($_ -match '^127\.0\.0\.1\s' -and $_ -match 'discord|roblox|wattpad') }).Count
            dnsnames  = @(Get-DnsRules | ForEach-Object { $_.Namespace } | Where-Object { $_ -and -not ([string]$_).StartsWith('.') }).Count
            sysdnsset = [bool](Test-Path -LiteralPath $DnsBackup)
            traytask  = [bool](Test-Path -LiteralPath (Join-Path $env:SystemRoot "System32\Tasks\$TrayTask"))
            boottask  = [bool](Test-Path -LiteralPath (Join-Path $env:SystemRoot "System32\Tasks\$BootTask"))
            lan       = $lanState.Set
            lanip     = $lanState.Ip
            lanpublic = [bool]$lanState.Public
            langw     = $lanState.Gateway
            lanmask   = $lanState.Mask
            lanmac    = $lanState.Mac
            lanname   = $lanState.Name
            devices   = @(Get-LanDevices)
            lanrules  = [bool](Test-LanFirewall)
            conflicts = @(@(Get-Conflicts) | ForEach-Object { $_.Name } | Select-Object -Unique)
        } | ConvertTo-Json -Compress
    }

    'log' {
        if (Test-Path $LogFile) { Get-Content $LogFile -Tail 40 -Encoding UTF8 } else { Info 'Henüz kayıt yok.' }
    }
}
