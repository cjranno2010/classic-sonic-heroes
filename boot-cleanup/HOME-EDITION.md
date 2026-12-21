# Windows 11 Home notes

- Home has no Group Policy editor, and several machine-wide policies in policies.csv are only honored on
  Pro/Enterprise/Education (e.g. DisableWindowsConsumerFeatures, DisableSoftLanding, DisableCloudOptimizedContent,
  DisableWindowsSpotlightFeatures). They are kept (harmless on Home, useful if you upgrade) but do nothing there.
- policies-user.csv holds the per-user settings that DO work on Home (ContentDeliveryManager, Explorer, Search).
  At boot the script applies them to: logged-in users, other local profiles (hive loaded temporarily),
  and the Default profile (so new accounts inherit them).
- Machine policies that Home honors: TurnOffWindowsCopilot, Dsh\AllowNewsAndInterests, search policies, OneDrive
  DisableFileSyncNGSC. Recall policy only matters on Copilot+ PCs.
- The script logs the edition at the top of each run.
- Removal steps check current state first, so items absent from Home are simply skipped.
