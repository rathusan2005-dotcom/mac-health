# Mac Health — Status Handoff

- **App**: Mac Health (`~/Documents/GitHub/mac-health`)
- **Remote**: `https://github.com/rathusan2005-dotcom/mac-health`
- **Active Version**: `v2.0.0 BETA 3` (source of truth: `Sources/MacHealthApp/AppVersion.swift`; branch `feat/v2-ui-overhaul`)
- **Stack**: Native macOS 14+ SwiftUI (`MacHealthApp`) + Swift Package (`MacHealthCore`) + `mac_health.py` + local `agy` CLI bridge
- **Distribution**: Local bundle at `~/Applications/Mac Health.app` via `bash scripts/package-app.sh`

## Current State (`v2.0.0 BETA 3`)
- `v2.0.0` UI Overhaul & Nested Treemap active on `feat/v2-ui-overhaul` (17/17 Swift tests passing):
  - Luminous Hero Overview (segmented donut, amber waveform, real app icons) + instant cached `last-audit.json` startup & skeleton UI
  - Space Map `Sunburst | Treemap` toggle with nested pastel `TreemapView` + O(1) isolated `CollectorBinDockView` (smooth 60fps purple-rose glow, lightweight drag pills)
  - Sculptural Smart Clean Tier 1 hero tiles, instant unclipped floating hover tooltips (`HoverTooltip.swift`) on icon controls, custom `AppIcon.icns`
  - Strict Beta rule active: every incremental beta change increments `BETA N` + `CHANGELOG.md`

## Quick Commands
- `swift test` — run all 17 `MacHealthCoreTests`
- `swift build -c release` — build release binary
- `bash scripts/package-app.sh` — build & install `~/Applications/Mac Health.app`

## Key Safety Rules
- Never bypass `mac_health.py` dry-run previews or Collector Trash confirmation sheets.
- Never touch `~/Library/Messages`, `DT.BlockAdobe.sh`, `/Library/LaunchDaemons/*BlockAdobe*`, game saves (`minecraft`, `Terraria`, `GSE Saves`), or Voice Memos.

## Next Up
- Critique `v2.0.0 BETA 3` in `Mac Health.app`, iterate if needed (`BETA 4`+), or graduate & merge to `v2.0.0` Stable.
