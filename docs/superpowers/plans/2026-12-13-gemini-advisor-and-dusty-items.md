# Mac Health — Gemini Advisor, Detective Mode & Dusty Items Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add an in-app read-only Gemini Advisor (via local `agy` CLI bridge behind `AdvisorProvider`) with Hybrid Fast + code-enforced Swift `PathDetective` Mode, validated clickable Guided Actions (including an Approve & Run Command sheet), Dusty Apps & Stale Downloads discovery, and the Smart Clean stuck-sheet bug fix.

**Architecture:** `MacHealthCore` gains `DustyItemScanner`, `PathDetective`, `AdvisorModels`/`GuidedCommandValidator`/`GuidedActionParser`, `GuidedCommandRunner`, and `AdvisorProvider`/`AgyCLIProvider` with full Swift Testing coverage. `MacHealthApp` gains `AdvisorViewModel`, `AdvisorDrawerView` (`⌘J` slide-over drawer), contextual `"Ask"` buttons across Space Map, Overview, and Smart Clean's new Dusty Apps & Downloads section.

**Tech Stack:** Swift 5.9+, macOS 14+ SwiftUI (`@Observable`), CoreServices Spotlight (`MDItemCopyAttribute`), Foundation `Process` (`agy` NDJSON streaming + `/bin/zsh -lc`), Swift Testing.

**Spec:** [`docs/superpowers/specs/2026-12-13-gemini-advisor-and-dusty-items-design.md`](../specs/2026-12-13-gemini-advisor-and-dusty-items-design.md)

## Global Constraints
- Protected Vault / Tier 3 paths are mathematically unreachable by `PathDetective`, `DustyItemScanner`, `GuidedActionParser`, and `GuidedCommandValidator`.
- Advisor never deletes files or runs commands automatically; every `GuidedAction` requires explicit user click + approval sheet.
- `GuidedCommandValidator` hard-blocks `sudo`, Protected Vault paths, destructive root/home `rm -rf`, and shell chaining on Verified Safe badges.
- Fresh Advisor chat per app launch; Fast (`gemini-4-hydrogen-low`) default + Deep (`gemini-4-neon-medium`) toggle.
- Stale Downloads has **no 100 MB minimum** (default 30d+, sorted largest-first); Unused Apps defaults to 90d+ (`30d / 90d / 6m` pill).

## Review Focus
1. **Command injection / chaining disguised as Verified Safe** (`pnpm store prune && sudo rm -rf /` or `brew cleanup; rm -rf ~/Library/Messages`) — `GuidedCommandValidator` must detect shell control operators (`;`, `&&`, `||`, `|`, `` ` ``, `$(`) and never grant `.verifiedSafe`, and must `.blocked` any `sudo`, Protected Vault reference, or destructive root/home `rm`.
2. **Protected Vault bypass via `PathDetective`** — calling `PathDetective.inspect(url:)` on `~/Library/Messages`, a symlink to it, or a parent folder containing `DT.BlockAdobe.sh` must refuse inspection without leaking child contents.
3. **Non-JSON stderr/stdout noise from `agy`** — `AgyStreamParser` must ignore warning lines before/between NDJSON events and still extract `conversation_id`, `text_delta`, and final `response`.
4. **Malformed or partial `<guided_actions>` tags in Advisor replies** — `GuidedActionParser` must gracefully return the readable prose without crashing or exposing raw broken tags, and drop any invalid/blocked actions.
5. **Smart Clean post-clean `refreshAll()` locking new sheets** — `vm.isApplying` must clear before `refreshAll()` starts, and Smart Clean buttons must disable while `isApplying == true`.

---

### Task 1: Fix Smart Clean Stuck Confirmation Sheet
- Modify: `Sources/MacHealthApp/MacHealthViewModel.swift`, `Sources/MacHealthApp/ContentView.swift`
- Clear `isApplying = false` before `await refreshAll()` (using `defer` for error paths), guard `open*Sheet()` on `!isApplying`, and disable Smart Clean action buttons while `vm.isApplying`.

### Task 2: `DustyItemScanner` + Tests
- Create: `Sources/MacHealthCore/DustyItemScanner.swift`, `Tests/MacHealthCoreTests/DustyItemScannerTests.swift`
- Scans `/Applications` and `~/Downloads` using Spotlight `kMDItemLastUsedDate` (with filesystem date fallback), filters by age days (`30 / 90 / 180`), no size floor on Downloads, excludes `ProtectedVaultGuard` paths, sorts largest-first.

### Task 3: `PathDetective` + Tests
- Create: `Sources/MacHealthCore/PathDetective.swift`, `Tests/MacHealthCoreTests/PathDetectiveTests.swift`
- Hard-gated by `ProtectedVaultGuard` (refuses Vault targets and skips protected children). Collects up to 3 levels of child metadata, `Info.plist` / `package.json` manifests, Spotlight `lastUsedDate`, `/Applications` match, LaunchAgent/Daemon matches, and known package-manager store clues.

### Task 4: `AdvisorModels`, `GuidedCommandValidator`, `GuidedActionParser`, `GuidedCommandRunner` + Tests
- Create: `Sources/MacHealthCore/AdvisorModels.swift`, `Sources/MacHealthCore/GuidedCommandValidator.swift`, `Sources/MacHealthCore/GuidedCommandRunner.swift`, `Tests/MacHealthCoreTests/AdvisorCoreTests.swift`
- Covers Review Focus #1 and #4 with RED→GREEN tests.

### Task 5: `AdvisorProvider` & `AgyCLIProvider` + Tests
- Create: `Sources/MacHealthCore/AdvisorProvider.swift`, `Tests/MacHealthCoreTests/AgyCLIProviderTests.swift`
- Covers Review Focus #3 with RED→GREEN NDJSON parser tests.

### Task 6: `AdvisorViewModel` & `AdvisorDrawerView` + `CommandApprovalSheet`
- Create: `Sources/MacHealthApp/AdvisorViewModel.swift`, `Sources/MacHealthApp/AdvisorDrawerView.swift`
- Right-side slide-over drawer with Fast/Deep toggle, New Chat, attached `DiskNode` chip (auto-engages Detective Mode), starter prompts, streaming bubbles, Guided Action cards, and Approve & Run sheet with live output + Cancel.

### Task 7: Wire Drawer (`⌘J`), Contextual `"Ask"` Buttons & Dusty Apps UI + Final Review
- Modify: `Sources/MacHealthApp/ContentView.swift`, `Sources/MacHealthApp/SpaceMapView.swift`, `Sources/MacHealthApp/MacHealthViewModel.swift`
- Wire `AdvisorDrawerView`, `⌘J` shortcut, `"Ask"` triggers on Space Map rows, Overview, and Dusty Apps & Downloads in Smart Clean; run full `swift test`, `swift build -c release`, fresh whole-branch review, fix pass, and package `~/Applications/Mac Health.app`.
