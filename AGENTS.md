# Mac Health (`~/Documents/GitHub/mac-health`)

Native macOS SwiftUI desktop app wrapping the `mac-health` Python CLI engine (`~/.gemini/config/skills/mac-health/scripts/mac_health.py`).

## Architecture
- `Sources/MacHealthCore/`: `Codable` models, APFS/uptime/swap parsers, and async `Process` runner (`MacHealthRunner`).
- `Sources/MacHealthApp/`: SwiftUI 3-tier dashboard (`ContentView`, `MacHealthViewModel`, `MacHealthApp`).
- `Tests/MacHealthCoreTests/`: Swift Testing suite for JSON & derived metric parsing.
- `scripts/package-app.sh`: Builds release binary and bundles `~/Applications/Mac Health.app`.

## Commands
- Test: `swift test`
- Package & install to `~/Applications/Mac Health.app`: `bash scripts/package-app.sh`

## Safety Invariants
- Never bypass `mac_health.py` dry-run previews—all Tier 1 & Tier 2 removals must show a confirmation sheet before running `--apply`.
- Never touch `~/Library/Messages`, `DT.BlockAdobe.sh`, game saves (`minecraft`, `Terraria`, `GSE Saves`), or Voice Memos.
