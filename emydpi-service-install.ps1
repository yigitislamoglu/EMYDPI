# Windows hizmeti ve kullanıcı tepsisi kurulumu. Ana betikten yüklenir.
function Test-ProxyServiceOwner($service) {
    return [bool]($service -and ([string]$service.PathName).Trim('"') -ieq $ServiceExe)
}

function Test-ProxyServiceHealth($service) {
    if (-not (Test-ProxyServiceOwner $service)) { return $false }
    $account = ([string]$service.StartName) -replace '\s', ''
    return [bool]($account -ieq 'NTAUTHORITY\LocalService' -and
        $service.StartMode -in @('Auto','Automatic') -and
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
        Start-Sleep -Milliseconds 250
    }
    return $false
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

$ServiceOptionDefaults = @{ dns = 'auto'; bridge = 'on'; tray = 'on'; log = 'normal' }
# Kurulu hizmetin ayarı. Eski sürüm dosyalarında satır yoksa varsayılan döner.
function Get-ServiceOption([string]$Name) {
    if ($ServiceConf -and (Test-Path -LiteralPath $ServiceConf)) {
        $line = Get-Content -LiteralPath $ServiceConf -ErrorAction SilentlyContinue | Where-Object { $_ -like "$Name=*" } | Select-Object -First 1
        if ($line) { return $line.Substring($Name.Length + 1) }
    }
    return $ServiceOptionDefaults[$Name]
}
function Resolve-ServiceOption([string]$Name, [string]$Given) { if ($Given) { $Given } else { Get-ServiceOption $Name } }

# Paketteki hazır program. Sürümü bu betikle uyuşmuyorsa kullanılmaz.
function Get-PackagedExecutable {
    $path = Join-Path $Dir 'emy-service.exe'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    $version = [regex]::Match([IO.File]::ReadAllText($ProxyCs), 'const string Version = "([^"]+)"').Groups[1].Value
    if ((Get-Item -LiteralPath $path).VersionInfo.FileVersion -ne $version) { throw 'emy-service.exe bu sürüme ait değil. Paketi yeniden indirip boş bir klasöre çıkar.' }
    return $path
}

function Get-ServiceConfigLines([string[]]$SelectedServices) {
    [string[]]@("mode=$Mode", ('services=' + ($SelectedServices -join ',')),
        ('dns=' + (Resolve-ServiceOption 'dns' $Dns)), ('bridge=' + (Resolve-ServiceOption 'bridge' $Bridge)),
        ('tray=' + (Resolve-ServiceOption 'tray' $Tray)), ('log=' + (Resolve-ServiceOption 'log' $LogLevel)))
}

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
    Set-ProxyInstallPermissions
    $candidate = Join-Path $ServiceDir ('emy-' + [guid]::NewGuid().ToString('N') + '.exe')
    $backup = Join-Path $ServiceDir ('previous-' + [guid]::NewGuid().ToString('N') + '.exe')
    $hadExe = Test-Path -LiteralPath $ServiceExe
    $oldConfig = if (Test-Path -LiteralPath $ServiceConf) { [IO.File]::ReadAllBytes($ServiceConf) } else { $null }
    $legacy = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    $oldTray = Get-ScheduledTask -TaskName $TrayTask -ErrorAction SilentlyContinue
    $stopped = $false; $created = $false; $replaced = $false; $success = $false; $restored = $false
    try {
        $packaged = Get-PackagedExecutable
        if ($packaged) { [IO.File]::Copy($packaged, $candidate) }
        else {
            # Kaynak koddan çalıştırılıyor: programı burada derle.
            $refs = @('System.dll','System.Core.dll','System.ServiceProcess.dll','System.Windows.Forms.dll','System.Drawing.dll','System.Security.dll')
            Add-Type -Path @($ProxyCs, (Join-Path $Dir 'emydpi-service.cs')) -ReferencedAssemblies $refs `
                -OutputAssembly $candidate -OutputType WindowsApplication -ErrorAction Stop
        }
        $stopped = $true
        if ($oldTray) { Stop-ScheduledTask -TaskName $TrayTask -ErrorAction Stop }
        Stop-Proxy
        if (-not (Wait-ProxyTaskStopped)) { throw 'Eski proxy işlemi durmadı.' }
        if (-not (Wait-ProxyExecutableStopped)) { throw 'Hizmet veya tepsi işlemi hâlâ açık.' }
        if ($hadExe) { [IO.File]::Replace($candidate, $ServiceExe, $backup); $replaced = $true }
        else { [IO.File]::Move($candidate, $ServiceExe); $replaced = $true }
        [IO.File]::WriteAllLines($ServiceConf, (Get-ServiceConfigLines $SelectedServices), [Text.Encoding]::ASCII)
        if (-not $old) {
            $result = Invoke-CimMethod -ClassName Win32_Service -MethodName Create -Arguments @{
                Name = $ServiceName; DisplayName = 'EMYDPI Proxy'; PathName = ('"' + $ServiceExe + '"')
                ServiceType = [byte]16; ErrorControl = [byte]1; StartMode = 'Automatic'
                StartName = 'NT AUTHORITY\LocalService'; DesktopInteract = $false
            } -ErrorAction Stop
            if ($result.ReturnValue -ne 0) { throw "Hizmet oluşturulamadı ($($result.ReturnValue))." }
            $created = $true
        }
        Set-Service -Name $ServiceName -StartupType Automatic -ErrorAction Stop
        & sc.exe failure $ServiceName 'reset=' '86400' 'actions=' 'restart/5000/restart/15000/restart/60000' | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Hizmet kurtarma ayarı yapılamadı.' }
        if (-not (Start-Proxy)) { throw 'Yeni hizmet başlatılamadı.' }
        if ([IO.Path]::GetFullPath($Dir).TrimEnd('\') -ine [IO.Path]::GetFullPath($ServiceDir).TrimEnd('\')) {
            foreach ($file in $files) { Copy-Item -LiteralPath (Join-Path $Dir $file) -Destination (Join-Path $ServiceDir $file) -Force }
        }
        $success = $true
    } catch {
        $failure = $_
        if ($stopped) { try {
            try { if (Get-ProxyService) { Stop-Service -Name $ServiceName -Force -ErrorAction SilentlyContinue } } catch { }
            if ($created) { & sc.exe delete $ServiceName | Out-Null }
            if ($replaced) {
                if ($hadExe -and (Test-Path -LiteralPath $backup)) { [IO.File]::Copy($backup, $ServiceExe, $true) }
                elseif (-not $hadExe) { Remove-Item -LiteralPath $ServiceExe -ErrorAction SilentlyContinue }
            }
            if ($null -ne $oldConfig) { [IO.File]::WriteAllBytes($ServiceConf, $oldConfig) }
            else { Remove-Item -LiteralPath $ServiceConf -ErrorAction SilentlyContinue }
            try {
                if ($old -and $old.State -eq 'Running') { Start-Service -Name $ServiceName -ErrorAction Stop }
                elseif ($legacy -and $legacy.State -eq 'Running') { Start-ScheduledTask -TaskName $TaskName -ErrorAction Stop }
                if ($oldTray -and $oldTray.State -eq 'Running') { Start-ScheduledTask -TaskName $TrayTask -ErrorAction Stop }
            } catch { Bad 'Önceki bağlantı yeniden başlatılamadı. Kur / Onar ile yeniden dene.' }
            $restored = $true
        } catch { Bad ("Önceki hizmet geri yüklenemedi. Yedek korunuyor: $backup · " + $_.Exception.Message) } }
        throw $failure
    } finally {
        Remove-Item -LiteralPath $candidate -Force -ErrorAction SilentlyContinue
        if ($success -or $restored) { Remove-Item -LiteralPath $backup -Force -ErrorAction SilentlyContinue }
    }
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    if ((Get-ServiceOption 'tray') -eq 'off') {
        Unregister-ScheduledTask -TaskName $TrayTask -Confirm:$false -ErrorAction SilentlyContinue
    } else { try { Register-TrayTask } catch { Info ('Tepsi simgesi başlatılamadı. Hizmet çalışıyor. Onar ile yeniden dene. ' + $_.Exception.Message) } }
    Ok 'Windows hizmeti otomatik başlangıç için kuruldu.'
}

function Remove-ProxyService {
    $service = Get-ProxyService
    if ($service -and -not (Test-ProxyServiceOwner $service)) { throw 'Farklı bir hizmet silinmeyecek.' }
    Stop-ScheduledTask -TaskName $TrayTask -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $TrayTask -Confirm:$false -ErrorAction SilentlyContinue
    if (-not (Wait-ProxyExecutableStopped)) { throw 'Tepsi veya hizmet işlemi hâlâ açık. Kaldırmayı yeniden dene.' }
    if ($service) {
        & sc.exe delete $ServiceName | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Windows hizmeti silinemedi.' }
    }
    # Kullanıcı günlüklerini ve bilinmeyen dosyaları koru.
    if (-not (Test-Path -LiteralPath $ServiceExe)) { return }
    foreach ($file in @('emy-service.exe','service.conf','EMYDPI.bat','emydpi.ps1','emydpi-gui.ps1',
                        'emydpi-proxy.ps1','emydpi-proxy.cs','emydpi-service.cs','emydpi-service-install.ps1','emydpi.ico')) {
        Remove-Item -LiteralPath (Join-Path $ServiceDir $file) -Force -ErrorAction SilentlyContinue
    }
}
