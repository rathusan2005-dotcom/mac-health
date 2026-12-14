# Mac Health (`~/Documents/GitHub/mac-health`)

> Inherits the unified workspace constitution at [`~/Documents/GitHub/.agents/AGENTS.md`](file:///Users/rath/Documents/GitHub/.agents/AGENTS.md) (Macha/Machi persona, "The Why" first, strict approval before code edits, token-efficiency rules, 2-Zone `CHANGELOG.md`, and title-only Git commits).

## Vision
Native macOS SwiftUI desktop app wrapping the `mac-health` Python CLI engine (`~/.gemini/config/skills/mac-health/scripts/mac_health.py`), giving Rath a safe, glanceable, privacy-first dashboard for APFS storage, memory/swap pressure, safe cache cleanup, and protected personal vaults.

## Architecture & Source Layout
- `Sources/MacHealthCore/`: `Codable` models, APFS/uptime/swap parsers, and async `Process` runner (`MacHealthRunner`).
- `Sources/MacHealthApp/`: SwiftUI 3-tier dashboard (`ContentView`, `MacHealthViewModel`, `MacHealthApp`, `AppVersion`).
- `Tests/MacHealthCoreTests/`: Swift Testing suite for JSON & derived metric parsing.
- `scripts/package-app.sh`: Builds release binary and bundles `~/Applications/Mac Health.app` (Dock window, no menu-bar icon).

## Version Source of Truth & Strict Beta Cadence
- Code constant: `APP_VERSION` in [`Sources/MacHealthApp/AppVersion.swift`](file:///Users/rath/Documents/GitHub/mac-health/Sources/MacHealthApp/AppVersion.swift) (surfaced in `ContentView.topHeaderBar`).
- Never infer the active version from `CHANGELOG.md`.
- **Strict Beta Increment Rule**: During any active Beta cycle, **every single change—no matter how small—warrants a new Beta increment** (`BETA 1` → `BETA 2` → `BETA 3`, …). Always bump `APP_VERSION` in `AppVersion.swift` and insert a corresponding entry at the top of `## 🧪 Active Beta & Iterative Updates` in `.agents/CHANGELOG.md` for every incremental update.

## Commands
- Test: `swift test`
- Build: `swift build`
- Package & install to `~/Applications/Mac Health.app`: `bash scripts/package-app.sh`

## Safety Invariants (Non-Negotiable)
- Never bypass `mac_health.py` dry-run previews—all Tier 1 & Tier 2 removals must show a confirmation sheet before running `--apply`.
- Never touch `~/Library/Messages`, `DT.BlockAdobe.sh`, game saves (`minecraft`, `Terraria`, `GSE Saves`), or Voice Memos.
- Keep all diagnostics and cleanup strictly local-first; no telemetry or external network calls.
