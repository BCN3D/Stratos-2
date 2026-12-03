# Prepares a Windows machine to build the Stratos 2.x installer WITHOUT conan.
#
# Why: Stratos 2.x is based on Cura 5.7 + Conan 1 and UltiMaker's Conan 1 remote no longer exists, so
# `conan install` cannot be run on a new machine. BCN3D only changes Python/QML/resources; the native parts
# (CuraEngine, pyArcus, pySavitar, pynest2d, pyDulcificum, GradualFlow) are the official UltiMaker 5.7.0
# builds, which are taken from the official signed UltiMaker Cura 5.7.0 installer.
#
# Idempotent: run it again at any time (it only downloads/creates what is missing).
# Requirements: Windows x64, Python 3.10 (py launcher), Git, NSIS 3. 7-Zip is installed if missing.
#
# Usage (PowerShell, from the repository):
#   powershell -ExecutionPolicy Bypass -File scripts\bcn3d\windows\setup_build_env.ps1 [-BuildRoot C:\stratos-build]
param(
    [string]$BuildRoot = "C:\stratos-build"
)
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$Repo = (Resolve-Path "$PSScriptRoot\..\..\..").Path

$CuraVer = "5.7.0"
$CuraInstaller = "UltiMaker-Cura-$CuraVer-win64-X64.exe"
$CuraSha256 = "2F5B7BFDE13C794F0B1D8A5BD294B8442A22C05391B7576F5A4C6CF824B1F7CB"  # Signed by UltiMaker B.V.
$SevenZip = "C:\Program Files\7-Zip\7z.exe"
$Nsis = "C:\Program Files (x86)\NSIS\makensis.exe"

function Step($msg) { Write-Host ">> $msg" -ForegroundColor Cyan }
function Check($ok, $msg) { if (-not $ok) { throw $msg } }

Write-Host "Repo: $Repo`nBuild root: $BuildRoot"
New-Item -ItemType Directory -Force "$BuildRoot\downloads" | Out-Null

Step "Tools"
Check (Get-Command git -ErrorAction SilentlyContinue) "Git is missing: https://git-scm.com/download/win"
Check (Test-Path $Nsis) "NSIS 3 is missing: https://nsis.sourceforge.io/Download"
& py -3.10 --version | Out-Null
Check ($LASTEXITCODE -eq 0) "Python 3.10 is missing: https://www.python.org/downloads/release/python-31011/ (64-bit)"
if (-not (Test-Path $SevenZip)) {
    Invoke-WebRequest https://www.7-zip.org/a/7z2409-x64.exe -OutFile "$BuildRoot\downloads\7z-x64.exe"
    Start-Process "$BuildRoot\downloads\7z-x64.exe" -ArgumentList "/S" -Wait
}

Step "Official UltiMaker Cura $CuraVer installer"
$inst = "$BuildRoot\downloads\$CuraInstaller"
if (-not (Test-Path $inst)) {
    Invoke-WebRequest "https://github.com/Ultimaker/Cura/releases/download/$CuraVer/$CuraInstaller" -OutFile $inst
}
Check ((Get-FileHash $inst -Algorithm SHA256).Hash -eq $CuraSha256) "SHA256 of $CuraInstaller does not match"
$official = "$BuildRoot\cura-$CuraVer-win"
if (-not (Test-Path "$official\CuraEngine.exe")) {
    & $SevenZip x $inst -o"$official" -y | Out-Null
    Check ($LASTEXITCODE -eq 0) "7-Zip could not extract $CuraInstaller"
}

Step "Python 3.10 virtual environment"
$py = "$BuildRoot\venv\Scripts\python.exe"
if (-not (Test-Path $py)) { & py -3.10 -m venv "$BuildRoot\venv" }
& $py -m pip install -q --upgrade pip
foreach ($req in "requirements.txt", "requirements-ultimaker.txt", "requirements-dev.txt") {
    & $py -m pip install -q -r "$Repo\$req"
    Check ($LASTEXITCODE -eq 0) "pip install -r $req failed"
}
# requirements.txt pins pywin32-ctypes 0.2.0 but PyInstaller 6.3 needs >= 0.2.1 (icon/version resources).
# The published Stratos 2.3.0 shipped 0.2.2 (the conan environment upgraded it the same way).
& $py -m pip install -q "pywin32-ctypes==0.2.2"

Step "Uranium $CuraVer and cura-binary-data $CuraVer"
if (-not (Test-Path "$BuildRoot\Uranium\.git")) {
    git -c advice.detachedHead=false clone -q --depth 1 -b $CuraVer https://github.com/Ultimaker/Uranium.git "$BuildRoot\Uranium"
}
if (-not (Test-Path "$BuildRoot\cura-binary-data\.git")) {
    git -c advice.detachedHead=false clone -q --depth 1 -b $CuraVer https://github.com/Ultimaker/cura-binary-data.git "$BuildRoot\cura-binary-data"
}

Step "Native dependencies (from the official installer)"
& $py "$PSScriptRoot\collect_deps.py" --official $official --binary-data "$BuildRoot\cura-binary-data" `
    --repo $Repo --uranium "$BuildRoot\Uranium" --out "$BuildRoot\deps"
Check ($LASTEXITCODE -eq 0) "collect_deps.py failed"

Step "Check"
$env:PYTHONPATH = "$BuildRoot\Uranium;$BuildRoot\deps\bin;$Repo"
& $py -c "import pyArcus, pySavitar, pynest2d, pyDulcificum, UM, cura, Charon, PyQt6.QtQuick; print('imports OK')"
Check ($LASTEXITCODE -eq 0) "Python imports failed"
& "$BuildRoot\deps\bin\CuraEngine.exe" help 2>&1 | Select-String -Pattern "version" | Select-Object -First 1
Write-Host "Ready. Build with: scripts\bcn3d\windows\build_windows.ps1" -ForegroundColor Green
