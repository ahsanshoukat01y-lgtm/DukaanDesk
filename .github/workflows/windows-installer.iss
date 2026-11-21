#define MyAppName "DukaanDesk"
#define MyAppVersion "1.0.0"
#define MyAppExeName "mobile_shop.exe"

[Setup]
AppId={{A72C19B4-53F1-4D28-91F0-DAA8B3C61422}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
DefaultDirName={autopf}\DukaanDesk
DefaultGroupName=DukaanDesk
UninstallDisplayName=DukaanDesk
OutputDir=..\..\build\installer
OutputBaseFilename=DukaanDesk_Setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=admin

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\DukaanDesk"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\DukaanDesk"; Filename: "{app}\{#MyAppExeName}"

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch DukaanDesk"; Flags: postinstall nowait skipifsilent