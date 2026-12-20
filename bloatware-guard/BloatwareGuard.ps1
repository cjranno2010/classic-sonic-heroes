#Requires -Version 5.1
<#
  BloatwareGuard.ps1
  Runs forever (as SYSTEM, via scheduled task) and re-removes everything the
  Tiny11 builder removes if Windows Update / Store / OEM tools add it back.

  Deliberately NOT touched:  OneDrive,  Microsoft Edge WebView2 (runtime and
  its EdgeUpdate service). Do not add them to any list below.
#>
$IntervalSeconds = 300
$LogFile = "$env:ProgramData\BloatwareGuard\guard.log"
New-Item -ItemType Directory -Force -Path (Split-Path $LogFile) | Out-Null

# ---- 1. Appx / MSIX apps (installed + provisioned), matched as name prefix ----
$Apps = @(
  'AppUp.IntelManagementandSecurityStatus','Clipchamp.Clipchamp',
  'DolbyLaboratories.DolbyAccess','DolbyLaboratories.DolbyDigitalPlusDecoderOEM',
  'Microsoft.549981C3F5F10','Microsoft.BingNews','Microsoft.BingSearch','Microsoft.BingWeather',
  'Microsoft.Copilot','Microsoft.Windows.Copilot','Microsoft.Windows.CrossDevice',
  'Microsoft.GamingApp','Microsoft.GetHelp','Microsoft.Getstarted',
  'Microsoft.Microsoft3DViewer','Microsoft.3DBuilder','Microsoft.MicrosoftOfficeHub',
  'Microsoft.MicrosoftSolitaireCollection','Microsoft.MicrosoftStickyNotes',
  'Microsoft.MixedReality.Portal','Microsoft.MSPaint','Microsoft.Paint',
  'Microsoft.Office.OneNote','Microsoft.OfficePushNotificationUtility',
  'Microsoft.OutlookForWindows','Microsoft.People','Microsoft.PowerAutomateDesktop',
  'Microsoft.SkypeApp','Microsoft.StartExperiencesApp','Microsoft.Todos','Microsoft.Wallet',
  'Microsoft.Windows.DevHome','Microsoft.Windows.Teams','Microsoft.WindowsAlarms',
  'Microsoft.WindowsCamera','microsoft.windowscommunicationsapps',
  'Microsoft.WindowsFeedbackHub','Microsoft.WindowsMaps','Microsoft.WindowsSoundRecorder',
  'Microsoft.WindowsTerminal','Microsoft.Xbox.TCUI','Microsoft.XboxApp',
  'Microsoft.XboxGameOverlay','Microsoft.XboxGamingOverlay','Microsoft.XboxIdentityProvider',
  'Microsoft.XboxSpeechToTextOverlay','Microsoft.YourPhone','Microsoft.ZuneMusic',
  'Microsoft.ZuneVideo','MicrosoftCorporationII.MicrosoftFamily',
  'MicrosoftCorporationII.QuickAssist','MicrosoftTeams','MSTeams',
  'MicrosoftWindows.Client.WebExperience',   # Widgets
  'Microsoft.MicrosoftEdge.Stable',          # Edge browser (NOT WebView2)
  # common OEM / Store junk that gets pushed
  'king.com.','Disney','TikTok','Spotify','Instagram','Facebook','Netflix','LinkedIn','AmazonVideo'
)

# ---- 2. Windows capabilities (Tiny11 strips these) ----
$Capabilities = @(
  'Browser.InternetExplorer*','Hello.Face*','MathRecognizer*','Media.WindowsMediaPlayer*',
  'App.StepsRecorder*','Language.Handwriting*','Language.OCR*','Language.Speech*',
  'Language.TextToSpeech*','Microsoft.Windows.WordPad*','App.Support.QuickAssist*'
)

# ---- 3. Optional features ----
$Features = @('Internet-Explorer-Optional-amd64','MediaPlayback','WindowsMediaPlayer','Recall')

# ---- 4. Telemetry scheduled tasks Tiny11 deletes (path\name) ----
$Tasks = @(
  '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser',
  '\Microsoft\Windows\Application Experience\ProgramDataUpdater',
  '\Microsoft\Windows\Application Experience\StartupAppTask',
  '\Microsoft\Windows\Customer Experience Improvement Program\Consolidator',
  '\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip',
  '\Microsoft\Windows\Customer Experience Improvement Program\KernelCeipTask',
  '\Microsoft\Windows\Chkdsk\Proxy',
  '\Microsoft\Windows\Windows Error Reporting\QueueReporting'
)

# ---- 5. Edge browser folders (WebView2 + EdgeUpdate are kept) ----
$EdgePaths = @(
  "${env:ProgramFiles(x86)}\Microsoft\Edge",
  "${env:ProgramFiles(x86)}\Microsoft\EdgeCore",
  "$env:ProgramFiles\Microsoft\Edge",
)

# ---- 6. Policies Tiny11 sets (re-asserted every sweep) ----
$Policies = @(
  @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent','DisableWindowsConsumerFeatures',1),
  @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent','DisableCloudOptimizedContent',1),
  @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent','DisableWindowsSpotlightFeatures',1),
  @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection','AllowTelemetry',0),
  @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot','TurnOffWindowsCopilot',1),
  @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Chat','ChatIcon',3),
  @('HKLM:\SOFTWARE\Policies\Microsoft\Dsh','AllowNewsAndInterests',0),
  @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI','DisableAIDataAnalysis',1),
  @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search','AllowCortana',0),
  # stop Edge browser being (re)installed; leaves WebView2 {F3017226-...} alone
  @('HKLM:\SOFTWARE\Policies\Microsoft\EdgeUpdate','Install{56EB18F8-B008-4CBD-B6D2-8C97FE7E9062}',0)
)

function Write-Log($m) {
  "$(Get-Date -Format 's')  $m" | Add-Content -Path $LogFile
  if ((Get-Item $LogFile).Length -gt 1MB) { Move-Item $LogFile "$LogFile.old" -Force }
}

function Invoke-Sweep {
  $prov = Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue
  foreach ($n in $Apps) {
    Get-AppxPackage -AllUsers -Name "$n*" -ErrorAction SilentlyContinue | ForEach-Object {
      Write-Log "Removing app: $($_.PackageFullName)"
      try { Remove-AppxPackage -Package $_.PackageFullName -AllUsers -ErrorAction Stop }
      catch { Write-Log "  failed: $($_.Exception.Message)" }
    }
    $prov | Where-Object DisplayName -like "$n*" | ForEach-Object {
      Write-Log "Removing provisioned: $($_.PackageName)"
      try { Remove-AppxProvisionedPackage -Online -PackageName $_.PackageName -ErrorAction Stop | Out-Null }
      catch { Write-Log "  failed: $($_.Exception.Message)" }
    }
  }

  foreach ($c in $Capabilities) {
    Get-WindowsCapability -Online -Name $c -ErrorAction SilentlyContinue |
      Where-Object State -eq 'Installed' | ForEach-Object {
        Write-Log "Removing capability: $($_.Name)"
        try { Remove-WindowsCapability -Online -Name $_.Name -ErrorAction Stop | Out-Null }
        catch { Write-Log "  failed: $($_.Exception.Message)" }
      }
  }

  foreach ($f in $Features) {
    $o = Get-WindowsOptionalFeature -Online -FeatureName $f -ErrorAction SilentlyContinue
    if ($o -and $o.State -eq 'Enabled') {
      Write-Log "Disabling feature: $f"
      try { Disable-WindowsOptionalFeature -Online -FeatureName $f -NoRestart -ErrorAction Stop | Out-Null }
      catch { Write-Log "  failed: $($_.Exception.Message)" }
    }
  }

  foreach ($t in $Tasks) {
    $p = Split-Path $t -Parent; $n = Split-Path $t -Leaf
    $task = Get-ScheduledTask -TaskPath "$p\" -TaskName $n -ErrorAction SilentlyContinue
    if ($task -and $task.State -ne 'Disabled') {
      Write-Log "Disabling task: $t"
      Disable-ScheduledTask -TaskPath "$p\" -TaskName $n -ErrorAction SilentlyContinue | Out-Null
    }
  }

  foreach ($d in $EdgePaths) {
    if (Test-Path $d) {
      Write-Log "Removing Edge folder: $d"
      try { Remove-Item $d -Recurse -Force -ErrorAction Stop }
      catch { Write-Log "  failed (in use?): $($_.Exception.Message)" }
    }
  }
  Get-ChildItem "$env:Public\Desktop","$env:ProgramData\Microsoft\Windows\Start Menu\Programs" `
    -Filter 'Microsoft Edge*.lnk' -Recurse -ErrorAction SilentlyContinue |
    Remove-Item -Force -ErrorAction SilentlyContinue

  foreach ($p in $Policies) {
    if (-not (Test-Path $p[0])) { New-Item -Path $p[0] -Force | Out-Null }
    Set-ItemProperty -Path $p[0] -Name $p[1] -Value $p[2] -Type DWord
  }
}

Write-Log "BloatwareGuard started (interval ${IntervalSeconds}s)"
while ($true) {
  try { Invoke-Sweep } catch { Write-Log "Sweep error: $($_.Exception.Message)" }
  Start-Sleep -Seconds $IntervalSeconds
}
