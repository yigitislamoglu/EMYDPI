# EMYDPI proxy başlatıcı: emydpi-proxy.cs dosyasını derleyip çalıştırır
param(
    [int]$Port = 443,
    [ValidateSet('auto', 'splitsni', 'split2', 'tlsrec', 'tlsrecmid', 'tlsrec2', 'oob2', 'oob', 'oobmid', 'oobdis', 'disoob', 'disoobsni', 'splitdis', 'oobtls', 'disordersni', 'disordertls', 'disorder', 'recfrag', 'multi', 'frag')]
    [string]$Mode = 'auto',
    [string]$Services = 'Discord,Roblox',
    [string]$CustomDomains = '',
    [string]$DnsIp = '127.53.53.53'
)
$ErrorActionPreference = 'Stop'
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$log = Join-Path $dir 'emydpi.log'
function Write-StartupFailure([string]$stage, [Exception]$failure) {
    $line = (Get-Date -Format 'HH:mm:ss') + " [!] Proxy başlangıcı · $stage · " + $failure.GetType().Name + ": " + $failure.Message
    try {
        if (-not (Test-Path -LiteralPath $log) -or (Get-Item -LiteralPath $log).Length -lt 512KB) {
            [IO.File]::AppendAllText($log, $line + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
        }
    } catch { }
    [Console]::Error.WriteLine($line)
}
try {
    Add-Type -Path (Join-Path $dir 'emydpi-proxy.cs') -ReferencedAssemblies 'System.dll', 'System.Core.dll', 'System.Security.dll'
    [EmyProxy]::SelectServices($Services, $CustomDomains)
} catch {
    Write-StartupFailure 'derleme' $_.Exception
    exit 1
}
# Port geçici olarak meşgulse yeniden dene. Son hata görev zamanlayıcısına iletilir.
for ($i = 0; $i -lt 20; $i++) {
    try { [EmyProxy]::Run($Port, $Mode, $log, $DnsIp) }
    catch {
        if ($i -eq 0 -or $i -eq 19) { Write-StartupFailure 'çalıştırma' $_.Exception }
        if ($i -lt 19) { Start-Sleep -Seconds 3 }
    }
}
exit 1
