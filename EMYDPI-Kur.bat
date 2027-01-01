@echo off
setlocal
title EMYDPI - tek tikla kurulum

:: Bu dosya duz yazidir, Not Defteri ile acip okuyabilirsin. Sirayla sunlari yapar:
::   1. Yonetici izni ister (hosts, DNS kurali ve Windows hizmeti icin).
::   2. Yaninda EMYDPI dosyalari yoksa son surumu GitHub'dan indirir
::      ve yayimlanan SHA-256 degeriyle karsilastirir. Uymazsa kurmaz.
::   3. EMYDPI'yi kurar, masaustune kisayol ekler ve paneli acar.

set "SYS=%SystemRoot%\System32"
set "PS=%SYS%\WindowsPowerShell\v1.0\powershell.exe"
set "BASE=https://github.com/yigitislamoglu/EMYDPI/releases/latest/download"
set "WORK="

"%SYS%\net.exe" session >nul 2>&1
if not errorlevel 1 goto basla
echo Yonetici izni isteniyor...
set "SELF=%~f0"
"%PS%" -NoProfile -Command "Start-Process -FilePath $env:SELF -Verb RunAs"
exit /b

:basla
set "SRC=%~dp0"
if exist "%~dp0emydpi.ps1" if exist "%~dp0emydpi-service.cs" goto kur

:: Program Files altina yalnizca yonetici yazabilir: dosyalar dogrulandiktan sonra degistirilemez.
set "WORK=%ProgramFiles%\EMYDPI-Kurulum-%RANDOM%%RANDOM%"
mkdir "%WORK%" || goto hata
echo EMYDPI indiriliyor...
"%SYS%\curl.exe" -fsSL --proto "=https" --retry 2 -o "%WORK%\EMYDPI.zip" "%BASE%/EMYDPI.zip" || goto indirme
"%SYS%\curl.exe" -fsSL --proto "=https" --retry 2 -o "%WORK%\SHA256SUMS.txt" "%BASE%/SHA256SUMS.txt" || goto indirme

set "WANT="
set "GOT="
for /f "usebackq tokens=1,2" %%a in ("%WORK%\SHA256SUMS.txt") do if /i "%%b"=="EMYDPI.zip" set "WANT=%%a"
for /f "usebackq delims=" %%h in (`%SYS%\certutil.exe -hashfile "%WORK%\EMYDPI.zip" SHA256`) do call :ozet "%%h"
if not defined WANT goto dogrulama
if /i not "%WANT%"=="%GOT%" goto dogrulama
echo Dosya dogrulandi.
"%SYS%\tar.exe" -xf "%WORK%\EMYDPI.zip" -C "%WORK%" || goto hata
set "SRC=%WORK%\"

:kur
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%SRC%emydpi.ps1" -Action install -NoPrompt
set "CODE=%errorlevel%"
call :temizle
if not "%CODE%"=="0" goto kurulmadi
if "%~1"=="sessiz" exit /b 0
start "" "%SYS%\conhost.exe" --headless "%PS%" -NoProfile -ExecutionPolicy Bypass -File "%ProgramFiles%\EMYDPI\emydpi-gui.ps1"
exit /b 0

:indirme
echo.
echo Dosya indirilemedi. Internetini kontrol edip yeniden dene.
set "CODE=8"
goto son

:dogrulama
echo.
echo Indirilen dosya yayimlanan SHA-256 degerine uymuyor. Hicbir sey kurulmadi.
set "CODE=9"
goto son

:hata
echo.
echo Dosyalar hazirlanamadi.
set "CODE=1"
goto son

:kurulmadi
echo.
echo Kurulum tamamlanamadi (kod %CODE%). Nedeni yukarida yaziyor.

:son
call :temizle
if not "%~1"=="sessiz" pause
exit /b %CODE%

:: certutil ciktisindaki 64 haneli satiri alir (eski Windows haneleri boslukla ayirir)
:ozet
set "ROW=%~1"
set "ROW=%ROW: =%"
if not "%ROW:~64%"=="" exit /b 0
if "%ROW:~63%"=="" exit /b 0
set "GOT=%ROW%"
exit /b 0

:temizle
if defined WORK if exist "%WORK%\" rmdir /s /q "%WORK%"
set "WORK="
exit /b 0
