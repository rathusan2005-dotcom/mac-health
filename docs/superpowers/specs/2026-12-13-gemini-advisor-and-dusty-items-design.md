# Mac Health — Gemini Advisor, Detective Mode & Dusty Items Design

- **Date:** 2026-12-13
- **Project:** `mac-health` (`~/Documents/GitHub/mac-health`)
- **Status:** Approved
- **Glossary:** [`GLOSSARY.md`](../../../GLOSSARY.md)
- **ADRs:** [`0001-agy-cli-bridge-for-advisor.md`](../../adr/0001-agy-cli-bridge-for-advisor.md), [`0002-code-enforced-detective-and-guided-actions.md`](../../adr/0002-code-enforced-detective-and-guided-actions.md)

---

## 1. Summary & Shared Understanding

This milestone completes Mac Health's core feature set before the dedicated visual UI polish pass (and Treemap toggle):
1. **In-App Gemini Advisor** powered by the local `agy` CLI bridge behind a swappable `AdvisorProvider` protocol, using the user's existing Google AI Pro subscription.
2. **Hybrid Fast Mode & Detective Mode:**
   - **Fast Mode** (`Gemini 4 Hydrogen (Low)` default): General chat and quick summaries using a lightweight Enriched Metadata Context Packet (~1.5–3s warm replies).
   - **Detective Mode** (`Gemini 4 Neon (Medium)` when Deep is toggled, or auto-engaged whenever clicking **Ask** on a specific file/folder or asking about a concrete path/concern): Runs a native Swift `PathDetective` hard-gated by `ProtectedVaultGuard` to gather deep forensic signals (up to 3 levels deep, `Info.plist` / `package.json` manifests, Spotlight `kMDItemLastUsedDate`, installed `/Applications` match, LaunchAgent/Daemon references, open file handles, and known package-manager store clues) before calling `agy`.
3. **Read-Only Advisor + Clickable `Guided Action` Buttons:**
   - Advisor emits prose + a structured `<guided_actions>[...]</guided_actions>` JSON block parsed into typed action cards (`Stage in Collector`, `Reveal in Finder`, `Run Command`).
   - **Stage in Collector** goes through `ProtectedVaultGuard` + Collector Trash confirmation.
   - **Run Command** opens an **Approve & Run Sheet** showing the exact command verbatim, a **green "Verified Safe Tool"** badge (for `pnpm`, `npm`, `yarn`, `brew`, `pip`, `uv`, `cargo`, `xcrun simctl`, `docker system prune`) or **amber "Review Command Carefully"** warning for other commands, live streaming login-zsh output, and a Cancel button—with a **hard block** refusing `sudo`, Protected Vault paths, or destructive recursive wipes (`rm -rf /`, `rm -rf ~`).
4. **Dusty Apps & Stale Downloads Discovery:**
   - Surfaces `/Applications` bundles untouched for **90+ days** (or never opened) via Spotlight `kMDItemLastUsedDate`, and `~/Downloads` items untouched for **30+ days** with **no size minimum** (sorted largest-first), with a `30d / 90d / 6m` threshold pill on **Smart Clean** + automatic inclusion in the Advisor's Context Packet.
5. **Smart Clean Stuck-Sheet Bug Fix:**
   - Clear `vm.isApplying = false` as soon as a cleanup finishes (before `refreshAll()` runs) and disable Smart Clean trigger buttons / guard `open*Sheet()` while `isApplying == true`.

---

## 2. Core Components

### `MacHealthCore`
- **`DustyItemScanner`**: Scans `/Applications` and `~/Downloads` using `MDItemCopyAttribute` (`kMDItemLastUsedDate`) + fallback `contentAccessDateKey`/`creationDateKey`, computing bundle/file sizes and filtering by configurable age threshold (`30 / 90 / 180` days), skipping Protected Vault items.
- **`PathDetective`**: Hard-gated by `ProtectedVaultGuard` (refuses any Vault path or descendant). Collects up to 3 levels of child metadata, safe ownership manifests (`Info.plist` bundle ID/name, `package.json` name), Spotlight metadata, matching `/Applications` names, LaunchAgent/Daemon filename references, and package-store recognition (`pnpm`, `npm`, `yarn`, `brew`, `pip`, `uv`, `cargo`, `Xcode DerivedData/CoreSimulator`).
- **`AdvisorModels` & `GuidedActionParser`**:
  - `AdvisorMode`: `.fast` (`gemini-4-hydrogen-low`) vs `.deep` (`gemini-4-neon-medium`).
  - `ContextPacket`: system vitals, dusty apps/downloads summary, optional attached `DiskNode` + optional `PathDetective` forensic dossier.
  - `GuidedAction`: `.stageInCollector(path: String, label: String)`, `.revealInFinder(path: String, label: String)`, `.runCommand(command: String, label: String, safety: CommandSafetyTier)`.
  - `GuidedCommandValidator`: Classifies verified safe tools vs amber review commands, and hard-blocks `sudo`, Protected Vault paths, and destructive root/home `rm -rf` patterns.
- **`AdvisorProvider` & `AgyCLIProvider`**:
  - Protocol `AdvisorProvider` (`send(prompt:context:mode:conversationID:onDelta:) async throws -> AdvisorReply`).
  - `AgyCLIProvider`: Launches `/Users/rath/.local/bin/agy` with `--output-format stream-json --disable-slash-commands --model <model>` (reusing `--conversation <id>` for multi-turn continuity and ignoring non-JSON warning lines on stdout/stderr), plus clean recovery guidance if `agy` is missing or logged out.
- **`GuidedCommandRunner`**: Runs user-approved commands via `/bin/zsh -lc <command>` (re-validating with `GuidedCommandValidator` right before execution), streaming stdout/stderr lines live with timeout & cancellation support.

### `MacHealthApp`
- **`AdvisorViewModel`**: Manages fresh-per-launch session messages, `AdvisorMode` (Fast / Deep), active attached `DiskNode` context chip, streaming reply text, pending `GuidedAction` approval sheet, and live command execution state.
- **`AdvisorDrawerView`**: Toggleable right-side slide-over drawer (`⌘J` + header button), Fast/Deep pill toggle, New Chat button, starter prompt chips (*"What unused apps can I ditch?"*, *"What's eating my storage?"*), attached folder chip, markdown message bubbles, and clickable Guided Action cards + `CommandApprovalSheet`.
- **Contextual `"Ask"` Buttons**: Added to every non-protected `SpaceMapItemRow`, Overview hero card, and the new **Dusty Apps & Downloads** section in Smart Clean—clicking opens the Advisor drawer in **Detective Mode** pre-attached to that item.
- **`MacHealthViewModel` Stuck-Sheet Fix**: `isApplying = false` before `await refreshAll()` + button disable guard while `isApplying`.
