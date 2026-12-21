# Name check against public GitHub projects

Checked read-only against Raphire/Win11Debloat and ntdevlabs/tiny11builder (shallow clones, 2026-12-21).

## Confirmed (found in those repos)
- All 20 appx names in remove-list.txt.
- All capability names (Language.Speech/TextToSpeech/OCR/Handwriting, WordPad, StepsRecorder, MathRecognizer, WindowsMediaPlayer).
- Features: Printing-XPSServices-Features, WorkFolders-Client, Internet-Explorer-Optional-amd64.
- Policies: DisableWindowsConsumerFeatures, DisableCloudOptimizedContent, DisableWindowsSpotlightFeatures,
  TurnOffWindowsCopilot, DisableAIDataAnalysis, AllowNewsAndInterests, DisableSearchBoxSuggestions,
  AllowCloudSearch, EnableDynamicContentInWSB, DisableFileSyncNGSC.

## Not found in those repos (kept; documented Microsoft policy names, harmless if unused)
- DisableSoftLanding, AllowRecallEnablement, DisableWebSearch, ConnectedSearchUseWeb.
  Verify on the installed PC with: .\Remove-ReinstalledComponents.ps1 -DryRun
