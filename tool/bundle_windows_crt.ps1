param([string]$TargetDir = 'build\windows\x64\runner\Release')
$ErrorActionPreference = 'Stop'

$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products * `
  -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 `
  -property installationPath
if (-not $vs) { throw "No Visual Studio with the C++ toolset was found" }

$crt = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory |
  Sort-Object { [version]$_.Parent.Parent.Name } -Descending |
  Select-Object -First 1
if (-not $crt) { throw "No x64 Visual C++ redistributable under $vs" }

Copy-Item "$($crt.FullName)\*.dll" $TargetDir
