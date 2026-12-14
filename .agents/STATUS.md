# Mac Health — Status Handoff

- **App**: Mac Health (`~/Documents/GitHub/mac-health`)
- **Remote**: `https://github.com/rathusan2005-dotcom/mac-health`
- **Active Version**: `v2.0.0` (source of truth: `Sources/MacHealthApp/AppVersion.swift`; branch `main`)
- **Stack**: Native macOS 14+ SwiftUI (`MacHealthApp`) + Swift Package (`MacHealthCore`) + `mac_health.py` + local `agy` CLI bridge
- **Distribution**: Local bundle at `~/Applications/Mac Health.app` via `bash scripts/package-app.sh`

## Current State (`v2.0.0`)
- `v2.0.0` Official Stable graduated on `main` (17/17 Swift tests passing):
  - Luminous Hero Overview (segmented APFS donut, amber waveform, real app icons, instant `last-audit.json` warm startup + skeleton UI)
  - Space Map `Sunburst | Treemap` toggle with nested pastel `TreemapView` + isolated 60fps `CollectorBinDockView` (spinning purple-rose glow, compact drag pills, $O(1)$ staging)
  - Sculptural Smart Clean Tier 1 hero tiles, instant floating tooltips (`HoverTooltip.swift`), inline Markdown Advisor drawer, and custom `AppIcon.icns`

## Quick Commands
- `swift test` — run all 17 `MacHealthCoreTests`
- `swift build -c release` — build release binary
- `bash scripts/package-app.sh` — build & install `~/Applications/Mac Health.app`

## Key Safety Rules
- Never bypass `mac_health.py` dry-run previews or Collector Trash confirmation sheets.
- Never touch `~/Library/Messages`, `DT.BlockAdobe.sh`, `/Library/LaunchDaemons/*BlockAdobe*`, game saves (`minecraft`, `Terraria`, `GSE Saves`), or Voice Memos.

## Next Up
- Post-v2 ideas in `.agents/ROADMAP.md` (custom background tint themes, Swiss editorial typography pass, optional AI Studio API provider toggle).
