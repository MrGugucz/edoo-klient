; Instalátor pro Windows (Inno Setup 6). Instaluje jen pro uživatele, bez
; práv správce. Sestavuje ho GitHub: iscc /DAppVersion=0.1.0 windows\installer.iss
#ifndef AppVersion
  #error Chybi /DAppVersion
#endif

[Setup]
AppId={{6E0E2B0B-8B0B-4F0B-9C55-3D9B6C0F7A41}
AppName=Edoo Klient
AppVersion={#AppVersion}
AppPublisher=MrGugucz
AppPublisherURL=https://github.com/MrGugucz/edoo-klient
DefaultDirName={localappdata}\Programs\Edoo Klient
DisableProgramGroupPage=yes
DisableDirPage=auto
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..
OutputBaseFilename=edoo-klient-{#AppVersion}-setup
SetupIconFile=runner\resources\app_icon.ico
UninstallDisplayIcon={app}\edoo_klient.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=force
RestartApplications=no

[Languages]
Name: "cs"; MessagesFile: "compiler:Languages\Czech.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[InstallDelete]
; Knihovny a data staré verze, které nová už nemusí mít.
Type: files; Name: "{app}\*.dll"
Type: filesandordirs; Name: "{app}\data"

[UninstallDelete]
; Profil webview (cookies Plus4U) vzniká vedle EXE až za běhu.
Type: filesandordirs; Name: "{app}\edoo_klient.exe.WebView2"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{autoprograms}\Edoo Klient"; Filename: "{app}\edoo_klient.exe"
Name: "{autodesktop}\Edoo Klient"; Filename: "{app}\edoo_klient.exe"; Tasks: desktopicon

[Run]
; Po běžné instalaci zaškrtávátko, po tiché aktualizaci spustit rovnou.
Filename: "{app}\edoo_klient.exe"; Description: "{cm:LaunchProgram,Edoo Klient}"; Flags: nowait postinstall skipifsilent
Filename: "{app}\edoo_klient.exe"; Flags: nowait; Check: WizardSilent
