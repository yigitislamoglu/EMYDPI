# emy-service.exe dosyasını kaynak koddan derler. Kurulum yapmaz, yönetici izni gerekmez.
# Çalıştırma: powershell -ExecutionPolicy Bypass -File build.ps1
param([string]$Output = (Join-Path $PSScriptRoot 'emy-service.exe'))
$ErrorActionPreference = 'Stop'
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
$refs = 'System.dll', 'System.Core.dll', 'System.ServiceProcess.dll', 'System.Windows.Forms.dll', 'System.Drawing.dll', 'System.Security.dll'
& $csc /nologo /target:winexe /platform:anycpu /optimize+ /codepage:65001 "/win32icon:$(Join-Path $PSScriptRoot 'emydpi.ico')" "/out:$Output" "/reference:$($refs -join ',')" `
    (Join-Path $PSScriptRoot 'emydpi-proxy.cs') (Join-Path $PSScriptRoot 'emydpi-service.cs')
if ($LASTEXITCODE -ne 0) { throw 'Derleme başarısız.' }
(Get-FileHash -LiteralPath $Output -Algorithm SHA256).Hash + '  ' + (Split-Path -Leaf $Output)
