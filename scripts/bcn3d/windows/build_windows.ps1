# Builds the Windows distribution (PyInstaller) and installer (NSIS) of Stratos from this repository.
# Requires the environment prepared by setup_build_env.ps1.
#
# Usage (PowerShell, from the repository, on the branch to build):
#   powershell -ExecutionPolicy Bypass -File scripts\bcn3d\windows\build_windows.ps1 [-BuildRoot C:\stratos-build]
#       [-Reference C:\stratos-build\ref-2.3.0] [-SkipInstaller]
# Output: dist\BCN3D-Stratos\ and dist\<INSTALLER_NAME from UltiMaker-Cura.nsi> (unsigned: sign it afterwards).
param(
    [string]$BuildRoot = "C:\stratos-build",
    [string]$Reference = "",
    [switch]$SkipInstaller
)
$ErrorActionPreference = "Stop"
$Repo = (Resolve-Path "$PSScriptRoot\..\..\..").Path
$py = "$BuildRoot\venv\Scripts\python.exe"
$Nsis = "C:\Program Files (x86)\NSIS\makensis.exe"
function Step($msg) { Write-Host ">> $msg" -ForegroundColor Cyan }
function Check($ok, $msg) { if (-not $ok) { throw $msg } }

Check (Test-Path $py) "Run setup_build_env.ps1 first"
Set-Location $Repo
$version = (Select-String -Path cura\CuraVersion.py -Pattern '^CuraVersion = "(.*)"').Matches[0].Groups[1].Value
Write-Host "Stratos $version - $(git rev-parse --abbrev-ref HEAD) @ $(git rev-parse --short HEAD)"
if (git status --porcelain --untracked-files=no) { Write-Warning "The working tree has local changes" }

Step "PyInstaller spec"
$env:PYTHONPATH = "$BuildRoot\Uranium;$BuildRoot\deps\bin;$Repo"
$spec = "$BuildRoot\UltiMaker-Cura.spec"
& $py "$PSScriptRoot\make_spec.py" --repo $Repo --deps "$BuildRoot\deps" --uranium "$BuildRoot\Uranium" `
    --venv "$BuildRoot\venv" --out $spec
Check ($LASTEXITCODE -eq 0) "make_spec.py failed"

Step "PyInstaller"
$dist = "$Repo\dist\BCN3D-Stratos"
if (Test-Path $dist) { Remove-Item -Recurse -Force $dist }
& $py -m PyInstaller --noconfirm --log-level WARN --workpath "$BuildRoot\pyinstaller-work" --distpath "$Repo\dist" $spec
Check ($LASTEXITCODE -eq 0) "PyInstaller failed"
Check (Test-Path "$dist\BCN3D-Stratos.exe") "BCN3D-Stratos.exe was not generated"
& "$dist\CuraEngine.exe" help 2>&1 | Select-String -Pattern "version" | Select-Object -First 1

if ($Reference) {
    Step "Comparison with $Reference"
    & $py "$PSScriptRoot\compare_dist.py" $dist $Reference
}

if (-not $SkipInstaller) {
    Step "NSIS installer"
    & $Nsis /V2 "$Repo\UltiMaker-Cura.nsi"
    Check ($LASTEXITCODE -eq 0) "makensis failed"
    $name = (Select-String -Path UltiMaker-Cura.nsi -Pattern '^!define INSTALLER_NAME "(.*)"').Matches[0].Groups[1].Value
    Move-Item -Force "$Repo\$name" "$Repo\dist\$name"
    Get-Item "$Repo\dist\$name" | Select-Object Name, @{n = "MB"; e = { [int]($_.Length / 1MB) } } | Format-Table -AutoSize
    Write-Host "Installer: $Repo\dist\$name (unsigned)" -ForegroundColor Green
}
