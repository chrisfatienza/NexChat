; Optional Inno Setup installer. Build the Windows Release bundle first.
#define AppVersion "0.4.11"
[Setup]
AppId={{EFD7F237-2A3C-4E14-A71E-42167F623DE8}
AppName=NexChat
AppVersion={#AppVersion}
AppPublisher=NexSightS
DefaultDirName={localappdata}\Programs\NexChat
DefaultGroupName=NexChat
PrivilegesRequired=lowest
OutputDir=..\..\dist
OutputBaseFilename=NexChat-{#AppVersion}-Windows-Setup-UNSIGNED
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
[Icons]
Name: "{group}\NexChat"; Filename: "{app}\nexchat.exe"
[Run]
Filename: "{app}\nexchat.exe"; Description: "Launch NexChat"; Flags: nowait postinstall skipifsilent
