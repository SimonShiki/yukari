; Standalone Inno Setup installer for yukari-cli (separate from Yukari GUI).
; Compiled after tool\pack_cli.ps1, which stages build\cli-stage\dist.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourcePath
  #define SourcePath "..\build\cli-stage\dist"
#endif
#ifndef OutputPath
  #define OutputPath "..\build\cli-packages"
#endif

[Setup]
AppId={{f6c47f19-0a52-4a9c-9a67-2c52b51d9f81}
AppName=Yukari CLI
AppVersion={#AppVersion}
AppPublisher=top.simonshiki
DefaultDirName={autopf}\Yukari CLI
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
OutputDir={#OutputPath}
OutputBaseFilename=yukari-cli-{#AppVersion}-windows-x64-setup
InfoAfterFile=..\packages\yukari_cli\packaging\post_install.txt

[Files]
Source: "{#SourcePath}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
