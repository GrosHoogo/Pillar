; Inno Setup script for the Pillar installer (per-user, no administrator rights needed).
; Build:  iscc /DAppVersion=0.2.0 installer\Pillar.iss      (expects the single-file publish in windows\publish)
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

[Setup]
; A fixed id lets a newer installer upgrade an older install in place.
AppId={{6F1B8E52-4C7A-4B0E-9E1D-5A3D2C8B7F41}
AppName=Pillar
AppVersion={#AppVersion}
AppVerName=Pillar {#AppVersion}
AppPublisher=Pillar contributors
AppPublisherURL=https://github.com/GrosHoogo/Pillar
AppSupportURL=https://github.com/GrosHoogo/Pillar/issues
AppUpdatesURL=https://github.com/GrosHoogo/Pillar/releases
DefaultDirName={autopf}\Pillar
DefaultGroupName=Pillar
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputDir=..\dist
OutputBaseFilename=Pillar-Setup-{#AppVersion}
SetupIconFile=..\src\Pillar.App\Assets\Pillar.ico
UninstallDisplayIcon={app}\Pillar.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
; Pillar allows one instance; the installer asks the user to close it instead of replacing a running file.
AppMutex=Local\app.pillar.Pillar
LicenseFile=..\..\LICENSE

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "french"; MessagesFile: "compiler:Languages\French.isl"

[Tasks]
Name: "autostart"; Description: "Start Pillar when I sign in to Windows"; GroupDescription: "Options:"; Flags: unchecked
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Options:"; Flags: unchecked

[Files]
Source: "..\publish\Pillar.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\Pillar"; Filename: "{app}\Pillar.exe"
Name: "{autodesktop}\Pillar"; Filename: "{app}\Pillar.exe"; Tasks: desktopicon

[Registry]
; Same per-user Run entry the app writes itself when "Launch at login" is switched on in Settings.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "Pillar"; ValueData: """{app}\Pillar.exe"""; Tasks: autostart; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueName: "Pillar"; Flags: dontcreatekey uninsdeletevalue

[Run]
Filename: "{app}\Pillar.exe"; Description: "Launch Pillar"; Flags: nowait postinstall skipifsilent

; Settings and history live in %APPDATA%\Pillar and are kept on uninstall on purpose; delete that folder by hand to remove them.
