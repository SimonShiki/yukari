param(
  [Parameter(Mandatory)][string]$AppVersion,
  [Parameter(Mandatory)][string]$SourcePath,
  [Parameter(Mandatory)][string]$OutputPath,
  [Parameter(Mandatory)][string]$Script
)
$ErrorActionPreference = 'Stop'

$iscc = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
if (-not (Test-Path $iscc)) { $iscc = (Get-Command iscc.exe).Source }

$source = [IO.Path]::GetFullPath($SourcePath, $PWD.Path)
$output = [IO.Path]::GetFullPath($OutputPath, $PWD.Path)

& $iscc "/DAppVersion=$AppVersion" `
  "/DSourcePath=$source" `
  "/DOutputPath=$output" $Script
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
