#Requires -RunAsAdministrator
# Registers (or removes with -Uninstall) a scheduled task that runs the cleanup at every boot.
param([switch]$Uninstall)

$taskName = 'RemoveReinstalledComponents'
if ($Uninstall) {
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
    Write-Host "Task removed."; exit
}

# Copy to a stable location so the task survives moving this folder
$dest = Join-Path $env:ProgramData 'BootCleanup'
New-Item -ItemType Directory -Path $dest -Force | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'Remove-ReinstalledComponents.ps1') $dest -Force
foreach ($f in 'remove-list.txt','policies.csv','policies-user.csv') {
    if (-not (Test-Path (Join-Path $dest $f))) { Copy-Item (Join-Path $PSScriptRoot $f) $dest }
}

$action  = New-ScheduledTaskAction -Execute 'powershell.exe' `
           -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$dest\Remove-ReinstalledComponents.ps1`""
$trigger = New-ScheduledTaskTrigger -AtStartup
$trigger.Delay = 'PT2M'   # wait 2 min so servicing/updates settle
$principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
$settings  = New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 30)

Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger `
    -Principal $principal -Settings $settings -Force | Out-Null
Write-Host "Installed. Edit lists at: $dest\remove-list.txt , $dest\policies.csv and $dest\policies-user.csv"
Write-Host "Log file: $dest\boot-cleanup.log"
