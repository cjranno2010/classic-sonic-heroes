# Paste into tiny11maker.ps1 AFTER the app-removal / registry-tweak section and
# BEFORE the "Cleanup-Image" / "Unmounting image" step (image still mounted).
# $scratchDir = whatever variable your tiny11maker version uses for the mounted
# Windows folder (e.g. "$ScratchDisk\scratchdir"). Put the 3 guard files next to
# tiny11maker.ps1.

Write-Host "Adding BloatwareGuard..."
$guardSrc = $PSScriptRoot
$progData = "$scratchDir\ProgramData\BloatwareGuard"
$setupDir = "$scratchDir\Windows\Setup\Scripts"
New-Item -ItemType Directory -Force -Path $progData, $setupDir | Out-Null
Copy-Item "$guardSrc\BloatwareGuard.ps1","$guardSrc\Install-BloatwareGuard.ps1" $progData -Force

# SetupComplete.cmd runs once as SYSTEM at the end of first-boot setup
$cmd = '@echo off' + "`r`n" +
       'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ProgramData%\BloatwareGuard\Install-BloatwareGuard.ps1"' + "`r`n"
Add-Content -Path "$setupDir\SetupComplete.cmd" -Value $cmd -Encoding ASCII
