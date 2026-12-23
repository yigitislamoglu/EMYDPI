; EMYDPI-Kurulum.exe için Inno Setup 6.7+ betiği. Önce build.ps1, sonra: ISCC.exe kurulum\EMYDPI.iss
; Dosyaları Program Files\EMYDPI\Kurulum klasörüne koyar, asıl kurulumu emydpi.ps1'e yaptırır.
#define FullVersion GetVersionNumbersString("..\emy-service.exe")
#define Version Copy(FullVersion, 1, RPos(".", FullVersion) - 1)
#define PanelArgs "--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File """"{app}\Kurulum\emydpi-gui.ps1"""""

[Setup]
AppId={{7E0C2B0B-5B0B-4B52-9E0F-6B7E5D1C26A0}
AppName=EMYDPI
AppVersion={#Version}
AppPublisher=EMYDPI
AppPublisherURL=https://github.com/yigitislamoglu/EMYDPI
AppSupportURL=https://github.com/yigitislamoglu/EMYDPI/issues
VersionInfoVersion={#Version}
DefaultDirName={commonpf64}\EMYDPI
DisableDirPage=yes
UsePreviousAppDir=no
DisableProgramGroupPage=yes
PrivilegesRequired=admin
MinVersion=10.0.17763
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
SetupIconFile=..\emydpi.ico
UninstallDisplayName=EMYDPI
UninstallDisplayIcon={app}\Kurulum\emydpi.ico
UninstallFilesDir={app}\Kurulum
WizardStyle=modern dark
Compression=lzma2
SolidCompression=yes
CloseApplications=no
OutputDir=..
OutputBaseFilename=EMYDPI-Kurulum

[Languages]
Name: "tr"; MessagesFile: "compiler:Languages\Turkish.isl"

[Messages]
tr.FinishedLabel=EMYDPI kuruldu ve arka planda çalışıyor. Bilgisayar açılınca kendiliğinden başlar.%n%nDiscord veya Roblox açıksa kapatıp yeniden aç.

[Tasks]
Name: "masaustu"; Description: "Masaüstüne kısayol koy"

[Files]
Source: "..\emy-service.exe"; DestDir: "{app}\Kurulum"; Flags: ignoreversion
Source: "..\EMYDPI.bat"; DestDir: "{app}\Kurulum"; Flags: ignoreversion
Source: "..\emydpi.ps1"; DestDir: "{app}\Kurulum"; Flags: ignoreversion
Source: "..\emydpi-gui.ps1"; DestDir: "{app}\Kurulum"; Flags: ignoreversion
Source: "..\emydpi-proxy.ps1"; DestDir: "{app}\Kurulum"; Flags: ignoreversion
Source: "..\emydpi-proxy.cs"; DestDir: "{app}\Kurulum"; Flags: ignoreversion
Source: "..\emydpi-service.cs"; DestDir: "{app}\Kurulum"; Flags: ignoreversion
Source: "..\emydpi-service-install.ps1"; DestDir: "{app}\Kurulum"; Flags: ignoreversion
Source: "..\emydpi.ico"; DestDir: "{app}\Kurulum"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}\Kurulum"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\EMYDPI"; Filename: "{sys}\conhost.exe"; Parameters: "{#PanelArgs}"; IconFilename: "{app}\Kurulum\emydpi.ico"
Name: "{autodesktop}\EMYDPI"; Filename: "{sys}\conhost.exe"; Parameters: "{#PanelArgs}"; IconFilename: "{app}\Kurulum\emydpi.ico"; Tasks: masaustu

[Run]
Filename: "{sys}\conhost.exe"; Parameters: "{#PanelArgs}"; Description: "EMYDPI panelini aç"; Flags: postinstall nowait skipifsilent runascurrentuser

[UninstallDelete]
Type: filesandordirs; Name: "{app}\Data"
Type: files; Name: "{app}\Kurulum\emydpi-*.txt"
Type: files; Name: "{app}\Kurulum\emydpi-*.json"
Type: dirifempty; Name: "{app}\Kurulum"
Type: dirifempty; Name: "{app}"

[Code]
var
  Sonuc: Integer;

{ emydpi.ps1 dosyasını çalıştırır, sorun satırlarını döndürür. }
function Calistir(const Secenekler: String; var Sorun: String): Integer;
var
  Cikti: TExecOutput;
  I, Kod: Integer;
begin
  Sorun := '';
  if not ExecAndCaptureOutput(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'),
    '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + ExpandConstant('{app}\Kurulum\emydpi.ps1') + '" ' + Secenekler,
    '', SW_HIDE, ewWaitUntilTerminated, Kod, Cikti) then
  begin
    Sorun := SysErrorMessage(Kod);
    Result := 1;
    exit;
  end;
  for I := 0 to GetArrayLength(Cikti.StdOut) - 1 do
  begin
    Log(Cikti.StdOut[I]);
    if Pos('[!]', Cikti.StdOut[I]) = 1 then
      Sorun := Sorun + #13#10 + Trim(Copy(Cikti.StdOut[I], 4, 1000));
  end;
  for I := 0 to GetArrayLength(Cikti.StdErr) - 1 do
    Log('HATA ' + Cikti.StdErr[I]);
  if (Sorun = '') and (GetArrayLength(Cikti.StdErr) > 0) then
    Sorun := #13#10 + Cikti.StdErr[0];
  Result := Kod;
end;

{ Güncellemede elle seçilmiş yöntem korunur. }
function KayitliYontem: String;
var
  Satirlar: TArrayOfString;
  I: Integer;
begin
  Result := 'auto';
  if LoadStringsFromFile(ExpandConstant('{app}\service.conf'), Satirlar) then
    for I := 0 to GetArrayLength(Satirlar) - 1 do
      if Pos('mode=', Satirlar[I]) = 1 then
        Result := Copy(Satirlar[I], 6, 40);
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Sorun: String;
begin
  if CurStep = ssPostInstall then
  begin
    WizardForm.StatusLabel.Caption := 'EMYDPI hizmeti kuruluyor. Bir dakika kadar sürebilir...';
    Sonuc := Calistir('-Action install -NoPrompt -Mode ' + KayitliYontem, Sorun);
    if Sonuc <> 0 then
      SuppressibleMsgBox('Dosyalar yüklendi ama bağlantı kurulamadı.' + #13#10 + Sorun + #13#10#13#10 +
        'Sorunu giderip EMYDPI panelinden Kur veya Onar düğmesine basabilirsin.', mbError, MB_OK, IDOK);
  end;
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if (CurPageID = wpFinished) and (Sonuc <> 0) then
    WizardForm.FinishedLabel.Caption := 'Kurulum tamamlanamadı. Paneli açıp Kur veya Onar düğmesine bas.';
end;

function GetCustomSetupExitCode: Integer;
begin
  Result := Sonuc;
end;

{ Yönlendirmeler geri alınamazsa dosyaları silme: hizmet çalışmaya devam etmeli. }
function InitializeUninstall: Boolean;
var
  Sorun: String;
begin
  Result := True;
  if FileExists(ExpandConstant('{app}\Kurulum\emydpi.ps1')) then
    if Calistir('-Action uninstall -NoPrompt', Sorun) <> 0 then
    begin
      SuppressibleMsgBox('EMYDPI kaldırılamadı, hiçbir dosya silinmedi.' + #13#10 + Sorun, mbError, MB_OK, IDOK);
      Result := False;
    end;
end;
