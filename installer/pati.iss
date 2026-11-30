; Pati için Windows kurulum programı (Inno Setup 6).
;
; Derleme (Windows, Inno Setup kurulu):
;   iscc /DAppVersion=1.1.0 /DSourceDir=..\build\windows /DOutputDir=..\dist installer\pati.iss
; Çıktı: dist\Pati-v1.1.0-windows-setup.exe
;
; - Yönetici izni gerekmez: varsayılan olarak yalnızca bu kullanıcıya kurulur
;   (%LOCALAPPDATA%\Programs\Pati). İstenirse kurulumda "tüm kullanıcılar" seçilebilir.
; - Başlat menüsü kısayolu her zaman, masaüstü kısayolu isteğe bağlı.
; - Güncellemede Pati kendisi indirip "/SILENT /relaunch=1" ile çalıştırır; kurulum bitince Pati yeniden açılır.
; - Kaldırınca program dosyaları ve "Bilgisayar açılınca başlat" kaydı silinir; Pati'nin anıları
;   (%APPDATA%\Godot\app_userdata\Pati) yeniden kurulursa kaybolmasın diye bırakılır.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\build\windows"
#endif
#ifndef OutputDir
  #define OutputDir "..\dist"
#endif
#define AppName "Pati"
#define AppExe "Pati.exe"
#define RepoUrl "https://github.com/D3XSIM/pati-desktop-pet"

[Setup]
AppId={{8915A2C5-3F80-4F43-858D-18446DC47CC7}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=D3XSIM
AppPublisherURL={#RepoUrl}
AppSupportURL={#RepoUrl}/issues
AppUpdatesURL={#RepoUrl}/releases
VersionInfoVersion={#AppVersion}
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
DisableDirPage=auto
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog commandline
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OutputDir}
OutputBaseFilename=Pati-v{#AppVersion}-windows-setup
SetupIconFile=pati.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ShowLanguageDialog=auto
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "turkish"; MessagesFile: "compiler:Languages\Turkish.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
; Normal kurulum: son sayfada "Pati'yi çalıştır" kutusu
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
; Pati'nin kendi başlattığı sessiz güncelleme: bitince Pati'yi yeniden aç
Filename: "{app}\{#AppExe}"; Flags: nowait; Check: WantsRelaunch

[Code]
const
  RunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';
  RunValue = 'PatiDesktopPet';

function WantsRelaunch: Boolean;
begin
  Result := ExpandConstant('{param:relaunch|0}') = '1';
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Cmd: String;
begin
  { Ayarlardaki "Bilgisayar açılınca başlat" kaydı bu kurulumu gösteriyorsa sil }
  if CurUninstallStep = usPostUninstall then
    if RegQueryStringValue(HKCU, RunKey, RunValue, Cmd) then
      if Pos(Lowercase(ExpandConstant('{app}')), Lowercase(Cmd)) > 0 then
        RegDeleteValue(HKCU, RunKey, RunValue);
end;
