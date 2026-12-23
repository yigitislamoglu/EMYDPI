# Starts the EMYDPI tray icon and adds it to the user's startup folder.
#   emydpi-tray-setup.ps1           -> create the shortcut, start the icon
#   emydpi-tray-setup.ps1 -Remove   -> close the icon, delete the shortcut
param([switch]$Remove)

$ErrorActionPreference = 'Stop'
$Dir     = Split-Path -Parent $MyInvocation.MyCommand.Path
$Tray    = Join-Path $Dir 'emydpi-tray.ps1'
$Startup = [Environment]::GetFolderPath('Startup')
$Lnk     = Join-Path $Startup 'EMYDPI Simge.lnk'
$TrayArgs = "--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$Tray`""

# Close a running icon
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -like '*emydpi-tray.ps1*' } |
    ForEach-Object { try { Stop-Process -Id $_.ProcessId -Force } catch { } }

if ($Remove) {
    Remove-Item $Lnk -Force -ErrorAction SilentlyContinue
    Write-Host '[+] Simge kapatildi, otomatik baslatma kaldirildi.'
    exit 0
}

$sh = New-Object -ComObject WScript.Shell
$s = $sh.CreateShortcut($Lnk)
$s.TargetPath = Join-Path $env:SystemRoot 'System32\conhost.exe'
$s.Arguments = $TrayArgs
$s.WorkingDirectory = $Dir
$s.Description = 'EMYDPI bildirim alani simgesi'
$s.WindowStyle = 7
$s.Save()
Write-Host "[+] Oturum acilisina eklendi: $Lnk"

Start-Sleep -Milliseconds 500
Start-Process conhost.exe -WindowStyle Hidden -ArgumentList $TrayArgs
Start-Sleep -Seconds 4
$p = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*emydpi-tray.ps1*' })
if ($p.Count) { Write-Host "[+] Simge calisiyor (PID $($p[0].ProcessId))." }
else {
    Write-Host '[!] Simge baslamadi.'
    $log = Join-Path $Dir 'emydpi-tray.log'
    if (Test-Path $log) { Get-Content $log -Tail 10 }
    exit 1
}
