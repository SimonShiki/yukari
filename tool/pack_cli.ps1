# Packages standalone yukari-cli for Windows (x64) as a portable .zip and
# stages the tree for windows/cli_installer.iss.
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $root

$versionLine = Select-String -Path "pubspec.yaml" -Pattern "^version:\s*([^+]+)" | Select-Object -First 1
if (-not $versionLine) {
  throw "Could not read version from pubspec.yaml"
}
$version = $versionLine.Matches[0].Groups[1].Value

$work = Join-Path $root "build\cli-stage"
$out = Join-Path $root "build\cli-packages"
$raw = Join-Path $work "raw"
$dist = Join-Path $work "dist"

if (Test-Path $work) { Remove-Item -Recurse -Force $work }
if (Test-Path $out) { Remove-Item -Recurse -Force $out }
New-Item -ItemType Directory -Force -Path $raw, $dist, $out | Out-Null

Push-Location (Join-Path $root "packages\yukari_cli")
try {
  dart build cli --target bin/yukari_cli.dart --target-os windows --target-arch x64 --output $raw
  if ($LASTEXITCODE -ne 0) { throw "dart build cli failed" }
} finally {
  Pop-Location
}

$bundle = Join-Path $raw "bundle"
New-Item -ItemType Directory -Force -Path (Join-Path $dist "cli\bin"), (Join-Path $dist "cli\lib") | Out-Null
Copy-Item (Join-Path $bundle "bin\yukari_cli.exe") (Join-Path $dist "cli\bin\yukari_cli.exe")
Copy-Item (Join-Path $bundle "lib\*dartaot*") (Join-Path $dist "cli\lib\")
Copy-Item (Join-Path $root "packages\yukari_cli\packaging\post_install.txt") (Join-Path $dist "post_install.txt")
Copy-Item (Join-Path $root "packages\yukari_cli\README.md") (Join-Path $dist "README.md")

@"
@echo off
"%~dp0cli\bin\yukari_cli.exe" %*
"@ | Set-Content -Encoding ASCII (Join-Path $dist "yukari-cli.cmd")

$zipPath = Join-Path $out "yukari-cli-$version-windows-x64.zip"
Compress-Archive -Path (Join-Path $dist "*") -DestinationPath $zipPath -Force
Write-Host "Packed $zipPath"
