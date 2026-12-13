# Mac Health — Status Handoff

- **App**: Mac Health (`~/Documents/GitHub/mac-health`)
- **Remote**: `https://github.com/rathusan2005-dotcom/mac-health`
- **Active Version**: `v1.0.0` (source of truth: `Sources/MacHealthApp/AppVersion.swift`)
- **Stack**: Native macOS 14+ SwiftUI (`MacHealthApp`) + Swift Package (`MacHealthCore`) + `mac_health.py` + local `agy` CLI bridge
- **Distribution**: Local bundle at `~/Applications/Mac Health.app` via `bash scripts/package-app.sh`

## Current State (`v1.0.0` Stable)
- All core features complete and shipped on `main` (14/14 Swift tests passing):
  - Top Pastel Pill Bar (`Overview`, `Space Map`, `Smart Clean`, `Vault`)
  - Parallel native Swift `DiskScanner` + 3-ring `SunburstView` + Trash-based Collector Bin (with Finder Touch ID fallback)
  - Slide-over Gemini Advisor (`⌘J`) with Fast/Deep toggle, code-enforced `PathDetective`, and validated `GuidedAction` / `Approve & Run Command` sheets
  - Dusty Apps & Stale Downloads (`30d / 90d / 6m`, no size floor) + fixed Smart Clean confirmation sheet

## Quick Commands
- `swift test` — run all 14 `MacHealthCoreTests`
- `swift build -c release` — build release binary
- `bash scripts/package-app.sh` — build & install `~/Applications/Mac Health.app`

## Key Safety Rules
- Never bypass `mac_health.py` dry-run previews or Collector Trash confirmation sheets.
- Never touch `~/Library/Messages`, `DT.BlockAdobe.sh`, `/Library/LaunchDaemons/*BlockAdobe*`, game saves (`minecraft`, `Terraria`, `GSE Saves`), or Voice Memos.

## Next Up
- `v1.1.0`: Dedicated "Send / Attach to Advisor" from Space Map rows & Sunburst slices (attach context without auto-prompting) + minor review polish.
- `v2.0.0 BETA 1`: Full visual UI prettification overhaul + GrandPerspective-style Treemap toggle.
