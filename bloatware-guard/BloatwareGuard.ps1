#Requires -Version 5.1
<#
  BloatwareGuard.ps1
  Runs forever (as SYSTEM, via scheduled task) and removes bloatware apps
  that Windows Update / Store / OEM tools add back after install.
  Edit the $Blocklist wildcards to taste.
#>
$IntervalSeconds = 300
$LogFile = "$env:ProgramData\BloatwareGuard\guard.log"
New-Item -ItemType Directory -Force -Path (Split-Path $LogFile) | Out-Null

$Blocklist = @(
  'Microsoft.BingNews','Microsoft.BingWeather','Microsoft.BingSearch',
  'Microsoft.GamingApp','Microsoft.GetHelp','Microsoft.Getstarted',
  'Microsoft.MicrosoftOfficeHub','Microsoft.MicrosoftSolitaireCollection',
  'Microsoft.People','Microsoft.PowerAutomateDesktop','Microsoft.Todos',
  'Microsoft.WindowsFeedbackHub','Microsoft.WindowsMaps','Microsoft.Xbox*',
  'Microsoft.YourPhone','Microsoft.ZuneMusic','Microsoft.ZuneVideo',
  'Microsoft.549981C3F5F10',            # Cortana
  'Microsoft.Copilot','Microsoft.OutlookForWindows','Microsoft.Windows.DevHome',
  'MicrosoftCorporationII.QuickAssist','MicrosoftTeams','MSTeams',
  'Clipchamp.Clipchamp','king.com.*','*Disney*','*TikTok*','*Spotify*',
  '*Instagram*','*Facebook*','*Netflix*','*LinkedIn*','*Amazon*Prime*'
)

function Write-Log($m) {
  "$(Get-Date -Format 's')  $m" | Add-Content -Path $LogFile
  if ((Get-Item $LogFile).Length -gt 1MB) { Move-Item $LogFile "$LogFile.old" -Force }
}

function Invoke-Sweep {
  foreach ($pat in $Blocklist) {
    Get-AppxPackage -AllUsers -Name $pat -ErrorAction SilentlyContinue | ForEach-Object {
      Write-Log "Removing installed: $($_.PackageFullName)"
      try { Remove-AppxPackage -Package $_.PackageFullName -AllUsers -ErrorAction Stop }
      catch { Write-Log "  failed: $($_.Exception.Message)" }
    }
    Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue |
      Where-Object DisplayName -like $pat | ForEach-Object {
        Write-Log "Removing provisioned: $($_.PackageName)"
        try { Remove-AppxProvisionedPackage -Online -PackageName $_.PackageName -ErrorAction Stop | Out-Null }
        catch { Write-Log "  failed: $($_.Exception.Message)" }
      }
  }
  # Keep "suggested apps" / silent reinstall switched off
  $cdm = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'
  New-Item -Path $cdm -Force | Out-Null
  Set-ItemProperty $cdm DisableWindowsConsumerFeatures 1 -Type DWord
  Set-ItemProperty $cdm DisableCloudOptimizedContent 1 -Type DWord
}

Write-Log "BloatwareGuard started (interval ${IntervalSeconds}s)"
while ($true) {
  try { Invoke-Sweep } catch { Write-Log "Sweep error: $($_.Exception.Message)" }
  Start-Sleep -Seconds $IntervalSeconds
}
