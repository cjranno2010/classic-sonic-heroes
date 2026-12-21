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
try { Log "Edition: $((Get-WindowsEdition -Online).Edition)" } catch {}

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
# --- Re-apply registry policies (feature updates can reset these) ---
$polFile = Join-Path $here 'policies.csv'
if (Test-Path $polFile) {
    foreach ($r in (Import-Csv $polFile)) {
        try {
            $cur = (Get-ItemProperty -Path $r.Path -Name $r.Name -ErrorAction SilentlyContinue).($r.Name)
            if ($null -ne $cur -and "$cur" -eq "$($r.Value)") { continue }
            Log "Policy reset: [$($r.Group)] $($r.Name) was '$cur', setting $($r.Value)"
            if (-not $DryRun) {
                if (-not (Test-Path $r.Path)) { New-Item -Path $r.Path -Force | Out-Null }
                New-ItemProperty -Path $r.Path -Name $r.Name -PropertyType $r.Type -Value ([int]$r.Value) -Force | Out-Null
            }
        } catch { Log "ERROR on policy $($r.Name): $($_.Exception.Message)" }
    }
} else { Log "No policies.csv - skipping policy step." }

# --- Per-user settings (Windows 11 Home ignores several machine-wide ad/consumer policies) ---
$userFile = Join-Path $here 'policies-user.csv'
if (Test-Path $userFile) {
    $rows = Import-Csv $userFile
    $targets = @()   # each: @{ Root = 'Registry::HKEY_USERS\...'; Label; Loaded = $bool; Key = 'BC_x' }

    # 1) Users currently loaded (logged in)
    Get-ChildItem 'Registry::HKEY_USERS' -ErrorAction SilentlyContinue |
        Where-Object { $_.PSChildName -match '^S-1-5-21-[\d-]+$' } |
        ForEach-Object { $targets += @{ Root = "Registry::HKEY_USERS\$($_.PSChildName)"; Label = $_.PSChildName; Key = $null; File = $null } }

    # 2) Other local profiles (not logged in) - load their NTUSER.DAT temporarily
    Get-CimInstance Win32_UserProfile -ErrorAction SilentlyContinue |
        Where-Object { -not $_.Special -and -not $_.Loaded -and $_.LocalPath } |
        ForEach-Object {
            $targets += @{ Root = "Registry::HKEY_USERS\BC_$($_.SID)"; Label = $_.LocalPath; Key = "BC_$($_.SID)"; File = Join-Path $_.LocalPath 'NTUSER.DAT' }
        }

    # 3) Default profile, so NEW accounts start with these settings
    $targets += @{ Root = 'Registry::HKEY_USERS\BC_Default'; Label = 'Default user'; Key = 'BC_Default'; File = Join-Path $env:SystemDrive 'Users\Default\NTUSER.DAT' }

    foreach ($t in $targets) {
        $mounted = $false
        try {
            if ($t.Key) {
                if (-not (Test-Path $t.File)) { continue }
                & reg.exe load "HKU\$($t.Key)" $t.File *> $null
                if ($LASTEXITCODE -ne 0) { Log "Could not load hive for $($t.Label) - skipped."; continue }
                $mounted = $true
            }
            foreach ($r in $rows) {
                try {
                    $path = Join-Path $t.Root $r.SubPath
                    $cur = (Get-ItemProperty -Path $path -Name $r.Name -ErrorAction SilentlyContinue).($r.Name)
                    if ($null -ne $cur -and "$cur" -eq "$($r.Value)") { continue }
                    Log "User setting reset [$($t.Label)]: [$($r.Group)] $($r.Name) was '$cur', setting $($r.Value)"
                    if (-not $DryRun) {
                        if (-not (Test-Path $path)) { New-Item -Path $path -Force | Out-Null }
                        New-ItemProperty -Path $path -Name $r.Name -PropertyType $r.Type -Value ([int]$r.Value) -Force | Out-Null
                    }
                } catch { Log "ERROR on user setting $($r.Name) [$($t.Label)]: $($_.Exception.Message)" }
            }
        } finally {
            if ($mounted) {
                [gc]::Collect(); [gc]::WaitForPendingFinalizers(); Start-Sleep -Milliseconds 500
                & reg.exe unload "HKU\$($t.Key)" *> $null
                if ($LASTEXITCODE -ne 0) { Log "Warning: could not unload hive $($t.Key); it will unload at next reboot." }
            }
        }
    }
} else { Log "No policies-user.csv - skipping per-user step." }

Log "=== Run finished ==="
