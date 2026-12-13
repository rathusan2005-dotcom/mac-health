# Mac Health — Status Handoff

- **App**: Mac Health (`~/Documents/GitHub/mac-health`)
- **Remote**: `https://github.com/rathusan2005-dotcom/mac-health`
- **Active Version**: `v1.1.0` (source of truth: `Sources/MacHealthApp/AppVersion.swift`)
- **Stack**: Native macOS 14+ SwiftUI (`MacHealthApp`) + Swift Package (`MacHealthCore`) + `mac_health.py` + local `agy` CLI bridge
- **Distribution**: Local bundle at `~/Applications/Mac Health.app` via `bash scripts/package-app.sh`

## Current State (`v1.1.0` Stable)
- All core v1 features complete and shipped on `main` (14/14 Swift tests passing):
  - Top Pastel Pill Bar (`Overview`, `Space Map`, `Smart Clean`, `Vault`)
  - Parallel native Swift `DiskScanner` + 3-ring `SunburstView` (with right-click Advisor/Collector menu) + Trash-based Collector Bin
  - Slide-over Gemini Advisor (`⌘J`) with Fast/Deep toggle, Attach-to-Advisor & Quick Ask, code-enforced `PathDetective`, and validated `GuidedAction` sheets
  - Dusty Apps & Stale Downloads (`30d / 90d / 6m`, no size floor) + hardened Smart Clean sheets

## Quick Commands
- `swift test` — run all 14 `MacHealthCoreTests`
- `swift build -c release` — build release binary
- `bash scripts/package-app.sh` — build & install `~/Applications/Mac Health.app`

## Key Safety Rules
- Never bypass `mac_health.py` dry-run previews or Collector Trash confirmation sheets.
- Never touch `~/Library/Messages`, `DT.BlockAdobe.sh`, `/Library/LaunchDaemons/*BlockAdobe*`, game saves (`minecraft`, `Terraria`, `GSE Saves`), or Voice Memos.

## Next Up
- `v2.0.0 BETA 1`: Full visual UI prettification overhaul + GrandPerspective-style Treemap toggle inside Space Map.
