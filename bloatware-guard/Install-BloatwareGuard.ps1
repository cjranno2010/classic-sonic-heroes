#Requires -RunAsAdministrator
# Installs BloatwareGuard.ps1 and registers it as a SYSTEM startup task.
# Run on a live Windows install, or at first boot from SetupComplete.cmd.
$dir = "$env:ProgramData\BloatwareGuard"
New-Item -ItemType Directory -Force -Path $dir | Out-Null
if ($PSScriptRoot -ne $dir) { Copy-Item "$PSScriptRoot\BloatwareGuard.ps1" $dir -Force }

$action    = New-ScheduledTaskAction -Execute 'powershell.exe' `
  -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$dir\BloatwareGuard.ps1`""
$trigger   = New-ScheduledTaskTrigger -AtStartup
$principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -RunLevel Highest
$settings  = New-ScheduledTaskSettingsSet -StartWhenAvailable -RestartCount 99 `
  -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit ([TimeSpan]::Zero)
Register-ScheduledTask -TaskName 'BloatwareGuard' -Action $action -Trigger $trigger `
  -Principal $principal -Settings $settings -Force | Out-Null
Start-ScheduledTask -TaskName 'BloatwareGuard'
