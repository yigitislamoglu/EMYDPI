@echo off
setlocal
set "VER=2.9.0"
title EMYDPI v%VER% - Discord + Roblox + Wattpad
cd /d "%~dp0"

:: Cift tiklama: arayuz acilir.  "EMYDPI.bat konsol": eski yazi menusu.
set "ARG="
if /i "%~1"=="konsol" set "ARG=konsol"

:: --- Yonetici yetkisi (hosts, DNS ve Windows hizmeti icin gerekli) ---
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Yonetici izni isteniyor...
    if defined ARG (
        powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList 'konsol' -Verb RunAs"
    ) else (
        powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    )
    exit /b
)

if not defined ARG (
    rem conhost --headless: arayuzun arkasinda siyah pencere kalmaz
    start "" conhost.exe --headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0emydpi-gui.ps1"
    exit /b
)

set "PS=powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0emydpi.ps1""

:menu
cls
echo ==================================================
echo          EMYDPI v%VER% - Discord + Roblox + Wattpad
echo   Sadece secilen servislerin trafigini DPI'dan
echo   gecirir. Diger site ve DNS ayarlarina dokunmaz.
echo   github.com/yigitislamoglu/EMYDPI
echo ==================================================
echo.
%PS% -Action status
echo.
echo   [1] Kur / Onar      (ilk kurulumda Discord + Roblox)
echo   [2] Tamamen kaldir
echo   [3] Proxy'yi baslat (Discord'u da yeniden baslatir)
echo   [4] Proxy'yi durdur
echo   [5] Baglanti testi  (hattina uyan yontemi bulur)
echo   [6] Log goster
echo   [7] Yontem sec      (gelismis, normalde gerekmez)
echo   [8] Servis sec      (Discord / Roblox / Wattpad)
echo   [9] Cloudflare DNS  (1.1.1.1 ac / sifirla)
echo   [S] Sitelerim       (baska bir site ekle / cikar)
echo   [A] Acilis          (Windows ile baslasin / ben baslatirim)
echo   [G] Geri al         (tum degisiklikleri eski haline getir)
echo   [U] Guncelle        (yeni surumu indirir ve kurar)
echo   [0] Cikis
echo.
set "secim="
set /p "secim=Seciminiz: "

if "%secim%"=="1" ( %PS% -Action install   & pause & goto menu )
if "%secim%"=="2" ( %PS% -Action uninstall & pause & goto menu )
if "%secim%"=="3" ( %PS% -Action start     & pause & goto menu )
if "%secim%"=="4" ( %PS% -Action stop      & pause & goto menu )
if "%secim%"=="5" ( %PS% -Action test      & pause & goto menu )
if "%secim%"=="6" ( %PS% -Action log       & pause & goto menu )
if "%secim%"=="7" goto yontem
if "%secim%"=="8" goto servis
if "%secim%"=="9" goto cfdns
if /i "%secim%"=="S" goto siteler
if /i "%secim%"=="A" goto acilis
if /i "%secim%"=="G" ( %PS% -Action restore & pause & goto menu )
rem Guncelleme bu dosyayi da yeniler: islem bitince menuye donmeden cik.
if /i "%secim%"=="U" ( %PS% -Action update & pause & exit /b )
if "%secim%"=="0" exit /b
goto menu

:servis
echo.
echo   Hangi servisler icin kurulsun?
echo   [1] Discord + Roblox
echo   [2] Sadece Discord
echo   [3] Sadece Roblox
echo   [4] Sadece Wattpad
echo   [5] Tum servisler
echo   [0] Geri
echo.
set "sv="
set /p "sv=Seciminiz: "
if "%sv%"=="1" ( %PS% -Action install -Services "Discord,Roblox" & pause & goto menu )
if "%sv%"=="2" ( %PS% -Action install -Services "Discord"        & pause & goto menu )
if "%sv%"=="4" ( %PS% -Action install -Services "Wattpad" & pause & goto menu )
if "%sv%"=="5" ( %PS% -Action install -Services "Discord,Roblox,Wattpad" & pause & goto menu )
if "%sv%"=="3" ( %PS% -Action install -Services "Roblox"         & pause & goto menu )
goto menu

:siteler
echo.
%PS% -Action sites
echo.
echo   [1] Site ekle
echo   [2] Siteyi listeden cikar
echo   [3] Site neden acilmiyor? (denetle)
echo   [0] Geri
echo.
set "st="
set /p "st=Seciminiz: "
if "%st%"=="0" goto menu
if "%st%"=="" goto menu
set "site="
set /p "site=Site adresi (ornek: ornek.com): "
if "%site%"=="" goto siteler
if "%st%"=="1" ( %PS% -Action sites -SiteOp add -Site "%site%" & pause & goto siteler )
if "%st%"=="2" ( %PS% -Action sites -SiteOp remove -Site "%site%" & pause & goto siteler )
if "%st%"=="3" ( %PS% -Action checksite -Site "%site%" & pause & goto siteler )
goto siteler

:acilis
echo.
echo   Windows acilinca EMYDPI ne yapsin?
echo   [1] Kendisi baslasin (onerilen)
echo   [2] Ben baslatirim  (kapali gelir, [3] ile acilir)
echo   [0] Geri
echo.
set "ac="
set /p "ac=Seciminiz: "
if "%ac%"=="1" ( %PS% -Action install -Startup auto   & pause & goto menu )
if "%ac%"=="2" ( %PS% -Action install -Startup manual & pause & goto menu )
goto menu

:cfdns
echo.
echo   Sistem DNS ayari (Cloudflare 1.1.1.1 + sifreli DoH)
echo   [1] Cloudflare DNS'e gec (calismazsa otomatik geri alinir)
echo   [2] Otomatik DNS'e (DHCP) don
echo   [0] Geri
echo.
set "cd="
set /p "cd=Seciminiz: "
if "%cd%"=="1" ( %PS% -Action cfdns    & pause & goto menu )
if "%cd%"=="2" ( %PS% -Action resetdns & pause & goto menu )
goto menu

:yontem
echo.
echo   Otomatik mod internet saglayiciniza uyan yontemi kendisi bulur.
echo   Elle secmek sadece sorun giderme icindir.
echo   [1] Otomatik        (onerilen)
echo   [2] splitsni        (Cloudflare + Google Cloud)
echo   [3] split2          (Zapret multisplit)
echo   [4] oob2            (ByeDPI -o1)
echo   [5] oob             (ByeDPI -o1+s)
echo   [6] oobdis          (Vodafone: -o1+s -d3+s)
echo   [7] disoob          (ByeDPI -q1)
echo   [8] disoobsni       (ByeDPI -q1+s)
echo   [9] splitdis        (ByeDPI -s1 -d2+s)
echo   [10] oobtls         (tlsrec + oob)
echo   [11] disorder
echo   [12] tlsrec
echo   [13] frag           (en yavas)
echo   [0] Geri
echo.
set "ym="
set /p "ym=Seciminiz: "
if "%ym%"=="1"  ( %PS% -Action install -Mode auto      & pause & goto menu )
if "%ym%"=="2"  ( %PS% -Action install -Mode splitsni  & pause & goto menu )
if "%ym%"=="3"  ( %PS% -Action install -Mode split2    & pause & goto menu )
if "%ym%"=="4"  ( %PS% -Action install -Mode oob2      & pause & goto menu )
if "%ym%"=="5"  ( %PS% -Action install -Mode oob       & pause & goto menu )
if "%ym%"=="6"  ( %PS% -Action install -Mode oobdis    & pause & goto menu )
if "%ym%"=="7"  ( %PS% -Action install -Mode disoob    & pause & goto menu )
if "%ym%"=="8"  ( %PS% -Action install -Mode disoobsni & pause & goto menu )
if "%ym%"=="9"  ( %PS% -Action install -Mode splitdis  & pause & goto menu )
if "%ym%"=="10" ( %PS% -Action install -Mode oobtls    & pause & goto menu )
if "%ym%"=="11" ( %PS% -Action install -Mode disorder  & pause & goto menu )
if "%ym%"=="12" ( %PS% -Action install -Mode tlsrec    & pause & goto menu )
if "%ym%"=="13" ( %PS% -Action install -Mode frag      & pause & goto menu )
goto menu
