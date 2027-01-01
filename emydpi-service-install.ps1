# Windows hizmeti ve kullanıcı tepsisi kurulumu. Ana betikten yüklenir.
function Test-ProxyServiceOwner($service) {
    return [bool]($service -and ([string]$service.PathName).Trim('"') -ieq $ServiceExe)
}

function Test-ProxyServiceHealth($service) {
    if (-not (Test-ProxyServiceOwner $service)) { return $false }
    $account = ([string]$service.StartName) -replace '\s', ''
    $modes = if ((Get-ServiceOption 'startup') -eq 'manual') { @('Manual') } else { @('Auto','Automatic') }
    return [bool]($account -ieq 'NTAUTHORITY\LocalService' -and
        $service.StartMode -in $modes -and
        (Test-Path -LiteralPath $ServiceExe -PathType Leaf) -and (Test-Path -LiteralPath $ServiceConf -PathType Leaf))
}

function Set-ProxyInstallPermissions {
    foreach ($path in @($ServiceDir, $ServiceData)) {
        if ((Test-Path -LiteralPath $path) -and ((Get-Item -LiteralPath $path).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Yönlendirilmiş kurulum klasörü kullanılamaz: $path"
        }
    }
    if (-not (Test-Path -LiteralPath $ServiceDir)) { New-Item -ItemType Directory -Path $ServiceDir | Out-Null }
    $admins = [Security.Principal.SecurityIdentifier]::new('S-1-5-32-544')
    $system = [Security.Principal.SecurityIdentifier]::new('S-1-5-18')
    $users = [Security.Principal.SecurityIdentifier]::new('S-1-5-32-545')
    $localService = [Security.Principal.SecurityIdentifier]::new('S-1-5-19')
    $inherit = [Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
    $prop = [Security.AccessControl.PropagationFlags]::None
    $allow = [Security.AccessControl.AccessControlType]::Allow
    $acl = [Security.AccessControl.DirectorySecurity]::new()
    $acl.SetOwner($admins)
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($sid in @($admins, $system)) {
        $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($sid, 'FullControl', $inherit, $prop, $allow))
    }
    $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($users, 'ReadAndExecute', $inherit, $prop, $allow))
    $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($localService, 'ReadAndExecute', $inherit, $prop, $allow))
    Set-Acl -LiteralPath $ServiceDir -AclObject $acl
    if (-not (Test-Path -LiteralPath $ServiceData)) { New-Item -ItemType Directory -Path $ServiceData | Out-Null }
    $dataAcl = Get-Acl -LiteralPath $ServiceData
    $dataAcl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($localService, 'Modify', $inherit, $prop, $allow))
    Set-Acl -LiteralPath $ServiceData -AclObject $dataAcl
}

function Wait-ProxyExecutableStopped {
    for ($i = 0; $i -lt 40; $i++) {
        $running = @(Get-CimInstance Win32_Process -Filter "Name='emy-service.exe'" -ErrorAction SilentlyContinue |
            Where-Object { [string]$_.ExecutablePath -ieq $ServiceExe })
        if (-not $running.Count) { return $true }
        # Tepsi simgesi görev dışında açılmışsa görevi durdurmak onu kapatmaz. İki saniye bekledikten sonra
        # yalnızca kendi kurulum klasörümüzdeki işlemi kapat.
        if ($i -ge 8) { foreach ($p in $running) { try { Stop-Process -Id $p.ProcessId -Force -ErrorAction Stop } catch { } } }
        Start-Sleep -Milliseconds 250
    }
    return $false
}

# Antivirüs yeni derlenen dosyayı tararken birkaç saniye tutar: kilit açılana kadar yeniden dene.
function Invoke-FileWork([scriptblock]$Work, [int]$Seconds = 20) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        try { & $Work; return } catch {
            $cause = $_.Exception.GetBaseException()
            $locked = $cause -is [IO.IOException] -or $cause -is [UnauthorizedAccessException]
            if (-not $locked) { throw }
            if ($clock.Elapsed.TotalSeconds -ge $Seconds) {
                throw ('Program dosyası değiştirilemedi, başka bir program onu tutuyor. Bu çoğunlukla antivirüstür: karantinasına bak, EMYDPI''ye izin ver ve Onar''a bas. Ayrıntı: ' + $cause.Message)
            }
            Start-Sleep -Milliseconds 400
        }
    }
}

# Yarıda kalan bir değiştirme eski programı yedek adına taşımış olabilir: o zaman yeni dosyayı doğrudan yerine koy.
function Set-ServiceExecutable([string]$Candidate, [string]$Backup, [int]$Seconds = 20) {
    Invoke-FileWork {
        if (Test-Path -LiteralPath $ServiceExe) { [IO.File]::Replace($Candidate, $ServiceExe, $Backup) }
        else { [IO.File]::Move($Candidate, $ServiceExe) }
    } $Seconds
}

function Register-TrayTask {
    $user = Get-InteractiveTaskUser
    $action = New-ScheduledTaskAction -Execute $ServiceExe -Argument '--tray' -WorkingDirectory $ServiceDir
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName $TrayTask -Action $action -Trigger $trigger -Principal $principal `
        -Settings (New-ProxyTaskSettings) -Description 'EMYDPI bildirim alanı simgesi' -Force -ErrorAction Stop | Out-Null
    Start-ScheduledTask -TaskName $TrayTask -ErrorAction Stop
}

# Betik, yalnızca yöneticinin yazabildiği program klasöründen çalıştırılır.
function Register-BootTask {
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $script = Join-Path $ServiceDir 'emydpi.ps1'
    $action = New-ScheduledTaskAction -Execute $ps -WorkingDirectory $ServiceDir `
        -Argument "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$script`" -Action bootclean"
    $trigger = New-ScheduledTaskTrigger -AtStartup
    $principal = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
    Register-ScheduledTask -TaskName $BootTask -Action $action -Trigger $trigger -Principal $principal `
        -Settings (New-ProxyTaskSettings) -Description 'EMYDPI açılış temizliği (elle başlatma)' -Force -ErrorAction Stop | Out-Null
}

$ServiceOptionDefaults = @{ dns = 'auto'; bridge = 'on'; tray = 'on'; log = 'normal'; startup = 'auto'; lan = 'off'; apprestart = 'on'; recipes = 'on'; allsites = 'off'; awake = 'on'; desktop = 'on' }
# Kurulu hizmetin ayarı. Eski sürüm dosyalarında satır yoksa varsayılan döner.
function Get-ServiceOption([string]$Name) {
    if ($ServiceConf -and (Test-Path -LiteralPath $ServiceConf)) {
        $line = Get-Content -LiteralPath $ServiceConf -ErrorAction SilentlyContinue | Where-Object { $_ -like "$Name=*" } | Select-Object -First 1
        if ($line) { return $line.Substring($Name.Length + 1) }
    }
    return $ServiceOptionDefaults[$Name]
}
function Resolve-ServiceOption([string]$Name, [string]$Given) { if ($Given) { $Given } else { Get-ServiceOption $Name } }

# Kısayolu kendi silen kullanıcıya onarımda ve güncellemede yeniden ekleme.
function Resolve-Desktop {
    if ($Desktop) { return $Desktop }
    $written = $ServiceConf -and (Test-Path -LiteralPath $ServiceConf) -and @(Get-Content -LiteralPath $ServiceConf | Where-Object { $_ -eq 'desktop=on' }).Count
    if ($written -and $DesktopLink -and -not (Test-Path -LiteralPath $DesktopLink)) { return 'off' }
    return Get-ServiceOption 'desktop'
}

function Get-ServiceConfigLines([string[]]$SelectedServices) {
    [string[]]@("mode=$Mode", ('services=' + ($SelectedServices -join ',')),
        ('dns=' + (Resolve-ServiceOption 'dns' $Dns)), ('bridge=' + (Resolve-ServiceOption 'bridge' $Bridge)),
        ('tray=' + (Resolve-ServiceOption 'tray' $Tray)), ('log=' + (Resolve-ServiceOption 'log' $LogLevel)),
        ('startup=' + (Resolve-ServiceOption 'startup' $Startup)), ('lan=' + (Resolve-ServiceOption 'lan' $Lan)),
        ('apprestart=' + (Resolve-ServiceOption 'apprestart' $AppRestart)), ('recipes=' + (Resolve-ServiceOption 'recipes' $Recipes)),
        ('allsites=' + (Resolve-ServiceOption 'allsites' $AllSites)), ('awake=' + (Resolve-ServiceOption 'awake' $Awake)), ('desktop=' + (Resolve-Desktop)))
}

# Ev Modu için güvenlik duvarı kuralları: yalnızca "Özel" ağda, yalnızca aynı ağdaki cihazlara ve yalnızca bu programa açık.
$LanRules = @(@{ Name = 'EMYDPI-EvModu-TCP'; Protocol = 'TCP'; Ports = @('53', '443') }, @{ Name = 'EMYDPI-EvModu-UDP'; Protocol = 'UDP'; Ports = @('53') })
function Remove-LanFirewall {
    foreach ($rule in $LanRules) { Remove-NetFirewallRule -Name $rule.Name -ErrorAction SilentlyContinue }
}
function Test-LanFirewall { [bool]@(Get-NetFirewallRule -Name $LanRules[0].Name -ErrorAction SilentlyContinue).Count }
function Set-LanFirewall([bool]$On) {
    Remove-LanFirewall
    if (-not $On) { return }
    foreach ($rule in $LanRules) {
        # Tüm siteler de açıksa cihazlar proxy adresini kullanabilir.
        $ports = @($rule.Ports) + @(if ($rule.Protocol -eq 'TCP' -and (Get-ServiceOption 'allsites') -eq 'on') { '44381' })
        New-NetFirewallRule -Name $rule.Name -DisplayName "EMYDPI Ev Modu ($($rule.Protocol))" -Group 'EMYDPI' `
            -Description 'Aynı evdeki konsol, telefon ve TV''lerin EMYDPI kullanmasına izin verir.' `
            -Direction Inbound -Action Allow -Profile Private -RemoteAddress LocalSubnet `
            -Protocol $rule.Protocol -LocalPort $ports -Program $ServiceExe -ErrorAction Stop | Out-Null
    }
}

function Update-LanFirewall {
    try { Set-LanFirewall ((Get-ServiceOption 'lan') -eq 'on') }
    catch { Bad ('Ev Modu için güvenlik duvarı izni eklenemedi. Cihazlar bağlanamaz: ' + $_.Exception.Message) }
}

# emydpi://add/ornek.com bağlantısı (tarayıcı eklentisi). Programı açar, program adı doğrular, eklemeyi kullanıcı panelde onaylar.
$LinkKey = 'HKLM:\SOFTWARE\Classes\emydpi'
function Register-LinkProtocol {
    $null = New-Item -Path "$LinkKey\shell\open\command" -Force -ErrorAction Stop
    Set-Item -LiteralPath $LinkKey -Value 'URL:EMYDPI'
    Set-ItemProperty -LiteralPath $LinkKey -Name 'URL Protocol' -Value ''
    Set-Item -LiteralPath "$LinkKey\shell\open\command" -Value "`"$ServiceExe`" --link `"%1`""
}
function Remove-LinkProtocol { if (Test-Path -LiteralPath $LinkKey) { Remove-Item -LiteralPath $LinkKey -Recurse -Force -ErrorAction SilentlyContinue } }

function Install-ProxyService([string[]]$SelectedServices) {
    $old = Get-ProxyService
    if ($old -and -not (Test-ProxyServiceOwner $old)) { throw 'Aynı adlı farklı bir Windows hizmeti var.' }
    if ($old -and (([string]$old.StartName) -replace '\s', '') -ine 'NTAUTHORITY\LocalService') {
        throw 'Hizmet hesabı beklenen LocalService hesabı değil. Kurulum durduruldu.'
    }
    $files = @('EMYDPI.bat','emydpi.ps1','emydpi-gui.ps1','emydpi-proxy.ps1','emydpi-proxy.cs',
               'emydpi-service.cs','emydpi-service-install.ps1','emydpi.ico')
    foreach ($file in $files) {
        if (-not (Test-Path -LiteralPath (Join-Path $Dir $file) -PathType Leaf)) { throw "Eksik ürün dosyası: $file" }
    }
    # 2.9 ve öncesinden panelle güncellenen klasörde bu ikisi bulunmaz: kurulu kopyaları kullanılır.
    $files += @('emydpi-dil.txt','tarifler.txt' | Where-Object { Test-Path -LiteralPath (Join-Path $Dir $_) -PathType Leaf })
    Set-ProxyInstallPermissions
    $candidate = Join-Path $ServiceDir ('emy-' + [guid]::NewGuid().ToString('N') + '.exe')
    $backup = Join-Path $ServiceDir ('previous-' + [guid]::NewGuid().ToString('N') + '.exe')
    $hadExe = Test-Path -LiteralPath $ServiceExe
    $oldConfig = if (Test-Path -LiteralPath $ServiceConf) { [IO.File]::ReadAllBytes($ServiceConf) } else { $null }
    $legacy = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    $oldTray = Get-ScheduledTask -TaskName $TrayTask -ErrorAction SilentlyContinue
    $stopped = $false; $created = $false; $replaced = $false; $success = $false; $restored = $false
    try {
        # Pakette hazır program yok: hizmet, açık kaynak dosyalarından burada derlenir.
        $refs = @('System.dll','System.Core.dll','System.ServiceProcess.dll','System.Windows.Forms.dll','System.Drawing.dll','System.Security.dll')
        Add-Type -Path @($ProxyCs, (Join-Path $Dir 'emydpi-service.cs')) -ReferencedAssemblies $refs `
            -OutputAssembly $candidate -OutputType WindowsApplication -ErrorAction Stop
        $stopped = $true
        if ($oldTray) { Stop-ScheduledTask -TaskName $TrayTask -ErrorAction Stop }
        Stop-Proxy
        if (-not (Wait-ProxyTaskStopped)) { throw 'Eski proxy işlemi durmadı.' }
        if (-not (Wait-ProxyExecutableStopped)) { throw 'Hizmet veya tepsi işlemi hâlâ açık.' }
        Set-ServiceExecutable $candidate $backup
        $replaced = $true
        $lines = Get-ServiceConfigLines $SelectedServices
        Invoke-FileWork { [IO.File]::WriteAllLines($ServiceConf, [string[]]$lines, [Text.Encoding]::ASCII) }
        if (-not $old) {
            $result = Invoke-CimMethod -ClassName Win32_Service -MethodName Create -Arguments @{
                Name = $ServiceName; DisplayName = 'EMYDPI Proxy'; PathName = ('"' + $ServiceExe + '"')
                ServiceType = [byte]16; ErrorControl = [byte]1; StartMode = 'Automatic'
                StartName = 'NT AUTHORITY\LocalService'; DesktopInteract = $false
            } -ErrorAction Stop
            if ($result.ReturnValue -ne 0) { throw "Hizmet oluşturulamadı ($($result.ReturnValue))." }
            $created = $true
        }
        $manual = (Get-ServiceOption 'startup') -eq 'manual'
        Set-Service -Name $ServiceName -StartupType $(if ($manual) { 'Manual' } else { 'Automatic' }) -ErrorAction Stop
        & sc.exe failure $ServiceName 'reset=' '86400' 'actions=' 'restart/5000/restart/15000/restart/60000' | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Hizmet kurtarma ayarı yapılamadı.' }
        if (-not (Start-Proxy)) { throw ('Yeni hizmet başlatılamadı: ' + $script:StartFailure) }
        if ([IO.Path]::GetFullPath($Dir).TrimEnd('\') -ine [IO.Path]::GetFullPath($ServiceDir).TrimEnd('\')) {
            foreach ($file in $files) { Invoke-FileWork { [IO.File]::Copy((Join-Path $Dir $file), (Join-Path $ServiceDir $file), $true) } }
        }
        $success = $true
    } catch {
        $failure = $_
        if ($stopped) { try {
            try { if (Get-ProxyService) { Stop-Service -Name $ServiceName -Force -ErrorAction SilentlyContinue } } catch { }
            if ($created) { & sc.exe delete $ServiceName | Out-Null }
            # $replaced'a bakma: Windows değiştirmeyi yarıda kestiyse de eski program yalnızca yedektedir.
            if (Test-Path -LiteralPath $backup) { Invoke-FileWork { [IO.File]::Copy($backup, $ServiceExe, $true) } }
            elseif ($replaced -and -not $hadExe) { Remove-Item -LiteralPath $ServiceExe -ErrorAction SilentlyContinue }
            if ($null -ne $oldConfig) { [IO.File]::WriteAllBytes($ServiceConf, $oldConfig) }
            else { Remove-Item -LiteralPath $ServiceConf -ErrorAction SilentlyContinue }
            try {
                if ($old -and $old.State -eq 'Running') { Start-Service -Name $ServiceName -ErrorAction Stop }
                elseif ($legacy -and $legacy.State -eq 'Running') { Start-ScheduledTask -TaskName $TaskName -ErrorAction Stop }
                if ($oldTray -and $oldTray.State -eq 'Running') { Start-ScheduledTask -TaskName $TrayTask -ErrorAction Stop }
            } catch { Bad 'Önceki bağlantı yeniden başlatılamadı. Kur ya da Onar ile yeniden dene.' }
            $restored = $true
        } catch { Bad ("Önceki hizmet geri yüklenemedi. Yedek korunuyor: $backup · " + $_.Exception.Message) } }
        throw $failure
    } finally {
        Remove-Item -LiteralPath $candidate -Force -ErrorAction SilentlyContinue
        # Çalışan program yerinde değilse yedeği asla silme.
        if (($success -or $restored) -and (Test-Path -LiteralPath $ServiceExe)) { Remove-Item -LiteralPath $backup -Force -ErrorAction SilentlyContinue }
    }
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    if ((Get-ServiceOption 'tray') -eq 'off') {
        Unregister-ScheduledTask -TaskName $TrayTask -Confirm:$false -ErrorAction SilentlyContinue
    } else { try { Register-TrayTask } catch { Info ('Tepsi simgesi başlatılamadı. Hizmet çalışıyor. Onar ile yeniden dene. ' + $_.Exception.Message) } }
    Update-LanFirewall
    try { Register-LinkProtocol } catch { Info ('Tarayıcı eklentisinin bağlantısı kurulamadı: ' + $_.Exception.Message) }
    # Elle başlatmada önceki oturumdan kalan yönlendirmeleri Windows açılışında kaldıran görev.
    if ((Get-ServiceOption 'startup') -eq 'manual') {
        try { Register-BootTask } catch { Info ('Açılış temizliği görevi kurulamadı. Bilgisayarı kapatmadan önce Durdur''a bas. ' + $_.Exception.Message) }
        Ok 'Windows hizmeti kuruldu. Açılışta kapalı gelir, Başlat ile açılır.'
    } else {
        Unregister-ScheduledTask -TaskName $BootTask -Confirm:$false -ErrorAction SilentlyContinue
        Ok 'Windows hizmeti otomatik başlangıç için kuruldu.'
    }
}

function Remove-ProxyService {
    $service = Get-ProxyService
    if ($service -and -not (Test-ProxyServiceOwner $service)) { throw 'Farklı bir hizmet silinmeyecek.' }
    Stop-ScheduledTask -TaskName $TrayTask -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $TrayTask -Confirm:$false -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $BootTask -Confirm:$false -ErrorAction SilentlyContinue
    if (-not (Wait-ProxyExecutableStopped)) { throw 'Tepsi veya hizmet işlemi hâlâ açık. Kaldırmayı yeniden dene.' }
    if ($service) {
        & sc.exe delete $ServiceName | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Windows hizmeti silinemedi.' }
    }
    Remove-LanFirewall
    Remove-LinkProtocol
    # Kullanıcı günlüklerini ve bilinmeyen dosyaları koru.
    if (-not (Test-Path -LiteralPath $ServiceExe)) { return }
    foreach ($file in @('emy-service.exe','service.conf','emydpi-sites.txt','emydpi-devices.txt','EMYDPI.bat','emydpi.ps1','emydpi-gui.ps1',
                        'emydpi-proxy.ps1','emydpi-proxy.cs','emydpi-service.cs','emydpi-service-install.ps1','emydpi.ico','emydpi-dil.txt','tarifler.txt','emydpi-wifi.txt',
                        'DiscordSetup.exe')) {
        Remove-Item -LiteralPath (Join-Path $ServiceDir $file) -Force -ErrorAction SilentlyContinue
    }
}
