# Changelog

## 🏆 Official Stable Releases

### 📱 Mac Health v1.1.0 — Space Map Attach-to-Advisor & Context Menus — *2026-12-13*

One-click Quick Ask (✨) is great when you just want a fast verdict on a mystery folder, but often you already know what you want to ask—like whether a 14 GB cache is tied to a specific project or if an old app left background daemons behind. Mac Health v1.1.0 adds direct **Attach to Advisor** controls across Space Map rows, Sunburst slices, and Dusty Apps so the Advisor drawer locks onto your exact file or folder in Detective Mode and focuses the prompt box for your own custom question.

- ✨ **Attach to Advisor & Right-Click Context Menus**: Added dedicated `Attach to Advisor` (`+` bubble) buttons alongside 1-click Quick Ask (✨) on Space Map rows and Dusty items, plus right-click context menus on both **Sunburst slices** and **Space Map rows** (`Attach to Advisor`, `Quick Ask Advisor`, `Stage in Collector`, `Reveal in Finder`).
- 🎨 **Smooth Chat Focus & Streaming Polish**: Attaching a folder automatically focuses the Advisor prompt box with a contextual placeholder (`Ask about <name>…`), hides partial `<guided` tags mid-stream, and auto-closes the Collector staged popover when emptied.
- ⚙️ **Under the Hood**: Hardened `ConfirmationSheet` row identity and `.interactiveDismissDisabled` during active cleans, preserved failed Dusty selections on partial Trash errors, refreshed Space Map automatically after approved Guided Commands succeed, and replaced the hardcoded `"Macintosh HD"` label with the live macOS boot volume name.

### 📱 Mac Health v1.0.0 — Native SwiftUI Dashboard, Space Map & Gemini Advisor — *2026-12-13*

Running terminal health scripts works in a pinch, but keeping a Mac lean shouldn't mean memorizing CLI flags, guessing what mystery folders inside `~/Library` belong to, or squinting at raw terminal tables every time storage runs tight. Mac Health v1.0.0 brings the entire `mac-health` workflow into a calm, local-first native macOS SwiftUI desktop app (`~/Applications/Mac Health.app`) built around a strict 3-tier safety model, visual disk exploration, and a read-only Gemini Advisor powered by your existing Google AI Pro subscription.

Every destructive operation in Mac Health is gated by explicit user previews and a centralized `ProtectedVaultGuard` that mathematically locks personal vaults (`~/Library/Messages`, Minecraft/Terraria/GSE Saves, Voice Memos, and Adobe Shield) across Smart Clean, Space Map, Dusty Items, and Detective Mode. Whether you want a 10-second cache prune, a visual sunburst hunt through gigabytes of space, or a forensic explanation of an unfamiliar store folder with one-click approved cleanup commands, v1.0.0 puts the whole toolkit in one clean Dock window.

- ✨ **Mole-Inspired Top Pastel Pill Shell**: Four color-accented tabs (**Overview** mint, **Space Map** lavender, **Smart Clean** sky, **Vault** rose) with adaptive frosted surfaces, live APFS storage ring, Memory & Swap pressure, Uptime/Battery/Adobe Shield status, and Top Memory Consumers.
- ✨ **Interactive DaisyDisk-Style Space Map & Collector Bin**: Parallel native Swift scanner (`Home`, `/Applications`, `/Library`, plus custom folder picker) driving a 3-ring interactive sunburst, clickable breadcrumbs, ranked folder/file breakdown, drag-or-click Collector staging, and macOS Trash confirmation with automatic Finder Touch ID fallback for root-owned items.
- ✨ **Gemini Advisor, Detective Mode & Guided Actions (`⌘J`)**: Slide-over drawer backed by the local `agy` CLI bridge behind a swappable `AdvisorProvider` protocol, with a **Fast / Deep** toggle, code-enforced Swift `PathDetective` forensic inspection (manifests, Spotlight dates, installed app & LaunchAgent matching, ecosystem store recognition), and clickable **Stage in Collector**, **Reveal in Finder**, and **Approve & Run Command** sheets with Verified Safe / Amber Review guardrails.
- ✨ **Smart Clean & Dusty Apps Discovery**: Tier 1 Safe Clean (stale caches, APFS local snapshots, Finder Trash), Tier 2 Review (orphaned App Support, large installers), and **Dusty Apps & Stale Downloads** (`30d / 90d / 6m` threshold pill, no size minimum on Downloads) with Spotlight last-used tracking.
- ⚙️ **Under the Hood**: Zero-dependency `MacHealthCore` Swift package (`ProtectedVaultGuard`, `DiskScanner`, `CollectorTrashService`, `DustyItemScanner`, `PathDetective`, `GuidedCommandValidator`, `GuidedCommandRunner`, `AgyCLIProvider`), 14 passing Swift Testing suites, `GLOSSARY.md` + ADRs, and automated `.app` bundling (`scripts/package-app.sh`).

---

## 🧪 Active Beta & Iterative Updates
<!-- Ongoing vX.Y.0 BETA N entries (archived here after graduation) -->
