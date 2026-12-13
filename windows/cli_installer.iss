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
ChangesEnvironment=yes

[Files]
Source: "{#SourcePath}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Code]
const
  EnvKey = 'Environment';

procedure AddToUserPath(const BinDir: string);
var
  CurrentPath: string;
  UpperPath, UpperEntry: string;
begin
  if not RegQueryStringValue(HKEY_CURRENT_USER, EnvKey, 'Path', CurrentPath) then
    CurrentPath := '';
  UpperPath := ';' + Uppercase(CurrentPath) + ';';
  UpperEntry := ';' + Uppercase(BinDir) + ';';
  if Pos(UpperEntry, UpperPath) > 0 then
    exit;
  if (CurrentPath <> '') and (CurrentPath[Length(CurrentPath)] <> ';') then
    CurrentPath := CurrentPath + ';';
  RegWriteExpandStringValue(HKEY_CURRENT_USER, EnvKey, 'Path', CurrentPath + BinDir);
end;

procedure RemoveFromUserPath(const BinDir: string);
var
  CurrentPath, Entry, ResultPath: string;
  P: Integer;
begin
  if not RegQueryStringValue(HKEY_CURRENT_USER, EnvKey, 'Path', CurrentPath) then
    exit;
  ResultPath := '';
  while CurrentPath <> '' do
  begin
    P := Pos(';', CurrentPath);
    if P > 0 then
    begin
      Entry := Copy(CurrentPath, 1, P - 1);
      Delete(CurrentPath, 1, P);
    end else
    begin
      Entry := CurrentPath;
      CurrentPath := '';
    end;
    if (Entry <> '') and (CompareText(Entry, BinDir) <> 0) then
    begin
      if ResultPath <> '' then
        ResultPath := ResultPath + ';';
      ResultPath := ResultPath + Entry;
    end;
  end;
  RegWriteExpandStringValue(HKEY_CURRENT_USER, EnvKey, 'Path', ResultPath);
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
    AddToUserPath(ExpandConstant('{app}\bin'));
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usPostUninstall then
    RemoveFromUserPath(ExpandConstant('{app}\bin'));
end;
