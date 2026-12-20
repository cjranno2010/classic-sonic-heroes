#Requires -RunAsAdministrator
<#
 Runs at boot. Removes any component listed in remove-list.txt that has come back
 (e.g. after a Windows update or feature update). Logs to boot-cleanup.log.
 Use -DryRun to see what would be removed without changing anything.
#>
param([switch]$DryRun)

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$list = Join-Path $here 'remove-list.txt'
$log  = Join-Path $here 'boot-cleanup.log'

function Log($m) {
    $line = "{0}  {1}" -f (Get-Date -Format 's'), $m
    Add-Content -Path $log -Value $line
    Write-Host $line
}

# Keep the log from growing forever
if ((Test-Path $log) -and (Get-Item $log).Length -gt 1MB) { Move-Item $log "$log.old" -Force }

if (-not (Test-Path $list)) { Log "Missing $list - nothing to do."; exit 1 }
Log "=== Run started$(if($DryRun){' (DRY RUN)'}) ==="

$entries = Get-Content $list | ForEach-Object { $_.Trim() } |
           Where-Object { $_ -and -not $_.StartsWith('#') }

foreach ($e in $entries) {
    $type, $name = $e -split ':', 2
    if (-not $name) { Log "Skipping malformed line: $e"; continue }
    try {
        switch ($type.ToLower()) {
            'appx' {
                $inst = Get-AppxPackage -AllUsers -Name $name -ErrorAction SilentlyContinue
                $prov = Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue |
                        Where-Object { $_.DisplayName -like $name }
                foreach ($p in $inst) {
                    Log "Reinstalled app found: $($p.PackageFullName)"
                    if (-not $DryRun) { Remove-AppxPackage -Package $p.PackageFullName -AllUsers -ErrorAction Stop }
                }
                foreach ($p in $prov) {
                    Log "Provisioned app found: $($p.PackageName)"
                    if (-not $DryRun) { Remove-AppxProvisionedPackage -Online -PackageName $p.PackageName -ErrorAction Stop | Out-Null }
                }
            }
            'capability' {
                Get-WindowsCapability -Online | Where-Object { $_.Name -like $name -and $_.State -eq 'Installed' } |
                ForEach-Object {
                    Log "Capability found: $($_.Name)"
                    if (-not $DryRun) { Remove-WindowsCapability -Online -Name $_.Name -ErrorAction Stop | Out-Null }
                }
            }
            'feature' {
                Get-WindowsOptionalFeature -Online | Where-Object { $_.FeatureName -like $name -and $_.State -eq 'Enabled' } |
                ForEach-Object {
                    Log "Feature found: $($_.FeatureName)"
                    if (-not $DryRun) { Disable-WindowsOptionalFeature -Online -FeatureName $_.FeatureName -NoRestart -ErrorAction Stop | Out-Null }
                }
            }
            default { Log "Unknown type '$type' in line: $e" }
        }
    } catch {
        Log "ERROR on '$e': $($_.Exception.Message)"
    }
}
Log "=== Run finished ==="
