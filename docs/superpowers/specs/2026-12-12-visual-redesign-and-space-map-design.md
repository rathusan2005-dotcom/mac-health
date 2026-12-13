# Mac Health 2.0 — Visual Redesign & Interactive Space Map Design

- **Date:** 2026-12-12
- **Project:** `mac-health` (`~/Documents/GitHub/mac-health`)
- **Status:** Approved

---

## 1. Intent & The Why

`mac-health` v1.0.0 works reliably, but it currently looks and feels like a dense developer utility—everything sits in one long vertical scroll of technical cards, and there is no visual way to explore *which* folders or files are actually consuming disk space outside the fixed Tier 1/Tier 2 buckets.

Rath wants `mac-health` to feel **inviting, calm, and tactile**—combining:
- **Mole's visual calm:** Clean macOS surfaces, generous breathing room, and subtle, cute per-tab color accents.
- **DaisyDisk's interactive clarity:** A visual sunburst breakdown of folder sizes where you can click to drill down, see what's eating gigabytes, and stage items into a Collector Bin before safely cleaning them.

This release delivers the visual redesign and interactive Space Map first, establishing a clean architecture so a **Treemap toggle** (GrandPerspective-style largest-files view) and an **in-app Gemini Advisor** (`agy` CLI bridge) can plug in cleanly in subsequent releases.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- Replace the single-scroll technical layout with a **Top Pastel Pill Bar + Full-Width Canvas** (`Overview`, `Space Map`, `Smart Clean`, `Vault`), each with its own subtle pastel/jewel accent color.
- Add a fast, native Swift **Space Map** scanner covering **Home (`~`) + `/Applications` + `/Library`** by default, plus a `"Choose Folder…"` picker for any custom path (e.g., `/opt/homebrew` or external drives).
- Render an **interactive multi-ring Sunburst chart** synced with a ranked folder/file list and clickable breadcrumb trail.
- Provide a **Collector Bin** along the bottom of Space Map where users can drag or click `+` to stage items, then review and move them to **macOS Trash** through a mandatory confirmation sheet.
- Preserve 100% of v1.0.0's `mac_health.py` audit, Tier 1/Tier 2 cleanup, and Protected Vault functionality.

### Non-Goals (Deferred to Future Releases)
- **Treemap visualization toggle** (GrandPerspective-style largest-files view) — explicitly deferred, though `DiskNode` must support it without refactoring.
- **In-app Gemini File Advisor (`agy` bridge / API key)** — next milestone after this visual release.
- **Full-disk (`/`) admin/root scan** — intentionally excluded because `/System` and most of `/private` are SIP-locked and cannot be deleted.
- **Menu bar icon or background daemon** — `Mac Health.app` remains a standard Dock window app.

### Anti-Goals (Must Never Happen)
- **Silent or permanent deletion (`rm -rf`)** from Space Map or Collector Bin. Everything staged in the Collector must go through a confirmation sheet and move to **macOS Trash** (`FileManager.trashItem`).
- **Bypassing the Protected Vault.** Users must never be able to stage or trash anything inside protected paths (`~/Library/Messages`, `DT.BlockAdobe.sh`, `minecraft`, `Terraria`, `GSE Saves`, Voice Memos).
- **UI freezes during disk scans.** Scanning must run off the main actor with live progress and instant cancellation.

---

## 3. Constraints & Safety Invariants

- **Platform:** Native macOS 14+ SwiftUI (`MacHealthApp`) + Swift Package (`MacHealthCore`), zero external SPM dependencies required.
- **Local-First:** No telemetry, no network calls.
- **Existing CLI Engine:** `Smart Clean` and `Overview` continue to invoke `~/.gemini/config/skills/mac-health/scripts/mac_health.py` via `MacHealthRunner`, never bypassing dry-run previews before `--apply`.
- **Protected Vault Enforcement:** A single shared `ProtectedVaultGuard` in `MacHealthCore` enforces protection in both the UI (lock badge, disabled stage/drag) and `CollectorTrashService` (hard refusal right before `trashItem`).
- **Version Source of Truth:** Maintained in `Sources/MacHealthApp/AppVersion.swift`.

---

## 4. Approaches Considered

### A. App Shell & Storage Visualization
1. **Option A — Mole Sidebar + DaisyDisk Sunburst:** Translucent left sidebar with per-tab dots + sunburst + collector bar. Clean, but sacrifices horizontal width on compact windows.
2. **Option B — Top Pastel Pill Bar + Full-Width Canvas (Selected):** Centered floating pastel pill navigation at the top, giving the entire window width to the sunburst, ranked list, and Collector Bin. Best match for Rath's preference for a light, spacious, Mole-like aesthetic.
3. **Option C — Mole Sidebar + Pastel Treemap:** Proportional bento blocks (GrandPerspective style). Great for comparing giant files, but less of the DaisyDisk wheel feel; deferred as a future toggle inside Space Map.

### B. Disk Scanning Scope
1. **Approach 1 — Native Swift Fast Scanner: Home (`~`) + `/Applications` + `/Library` + `"Choose Folder…"` (Selected):** Pure Swift async parallel walker using `URLResourceKey.totalFileAllocatedSizeKey`. Covers ~95% of actionable user/developer disk usage (including `/Library/Developer` Xcode simulators and caches) in ~3–6 seconds without SIP clutter or Full Disk Access blockers.
2. **Approach 2 — Full Disk (`/`) Scanner:** Crawls the entire root volume. Rejected because it takes 15–40s, triggers macOS TCC friction, and fills the chart with untouchable `/System` snapshots.

---

## 5. Detailed Design

### 5.1 Navigation & Visual System (Mole-Inspired)
- **Window Shell:** Hidden title bar with top padding for macOS traffic lights, subtle adaptive ambient background tint that softly shifts with the active tab's pastel accent (mint, lavender, sky, rose).
- **Top Bar:**
  - Left: Compact Mac Health heart badge + title + subtle `APP_VERSION` pill.
  - Center: **Top Pastel Pill Bar** with 4 tabs:
    - **Overview** — Mint accent (`heart.text.square.fill`)
    - **Space Map** — Lavender accent (`circle.hexagongrid.fill` or `chart.pie.fill`)
    - **Smart Clean** — Sky blue accent (`sparkles`)
    - **Vault** — Rose accent (`lock.shield.fill`)
  - Right: Context-aware Refresh/Rescan button (refreshes vitals on Overview/Smart Clean; rescans active scope on Space Map).
- **Surface Style:** Soft frosted cards (`ultraThinMaterial` / subtle hairline borders), generous padding, rounded 16pt corners, and fluid spring transitions (`0.35s–0.45s`) on tab switches and sunburst drill-downs.

### 5.2 Core Data & Scanning (`Sources/MacHealthCore/`)
1. **`DiskNode` (`Sendable`, `Identifiable`, `Hashable`)**
   - Properties: `id: URL`, `name: String`, `url: URL`, `sizeBytes: Int64`, `isDirectory: Bool`, `isProtected: Bool`, `fileCount: Int`, `children: [DiskNode]` (sorted descending by `sizeBytes`).
   - Supports both Sunburst (hierarchical rings) and future Treemap (flat/nested largest-files) without changing the model.
2. **`ProtectedVaultGuard`**
   - Centralizes all non-negotiable protected paths/patterns (builder call: anchored to real vault locations so unrelated files like `~/Downloads/minecraft.dmg` never cause false-positive lockouts):
     - `~/Library/Messages`
     - `DT.BlockAdobe.sh` (exact filename match anywhere) + Adobe Shield LaunchDaemon plists in `/Library/LaunchDaemons` (matching `*BlockAdobe*` / `*dt.blockadobe*`, case-insensitive)
     - Game saves: `~/Library/Application Support/minecraft`, `~/Library/Application Support/Terraria`, `~/Library/Application Support/GSE Saves`
     - Voice Memos: `~/Library/Application Support/com.apple.voicememos`, `~/Library/Group Containers/group.com.apple.VoiceMemos.shared`
   - Resolves symlinks (`resolvingSymlinksInPath()`) and checks both exact matches and ancestor/descendant containment so a user cannot bypass protection by staging a parent folder (e.g., staging `~/Library` or `~/Library/Application Support` is blocked because it contains protected vaults).
   - `DiskScanner` propagates `isProtected` bottom-up across the tree, and `CollectorTrashService` re-validates every staged URL (including checking fixed-path containment and walking staged directories for `DT.BlockAdobe.sh`) right before trashing.
   - *Design decision:* Any folder that **is** or **contains** a Protected Vault path has `isProtected = true` (with a clear tooltip/reason like `"Contains Protected Vault (iMessage)"`) so you can still drill *into* `~/Library` to clean `~/Library/Caches`, while `~/Library` itself cannot be dragged wholesale into the Collector Bin.
3. **`DiskScanner`**
   - `enum ScanScope`: `.keyAreas` (composite virtual root containing `~`, `/Applications`, `/Library`), `.home`, `.applications`, `.library`, `.custom(URL)`.
   - Uses Swift structured concurrency (`withTaskGroup`) to scan top-level children in parallel.
   - Measures real APFS disk usage via `URLResourceKey.totalFileAllocatedSizeKey` (falling back to `fileSizeKey`).
   - **Packages as opaque leaves (builder call):** Treats macOS bundles/packages (`URLResourceKey.isPackageKey == true`, such as `.app`, `.photoslibrary`, `.xcodeproj`, `.xcarchive`) as single leaf `DiskNode`s—summing their full allocated size internally without exposing `Contents/Resources/...` children in the Sunburst, preventing accidental corruption of app internals.
   - Skips symbolic links (`isSymbolicLinkKey`) to prevent infinite loops or double-counting APFS firmlinks.
   - Gracefully skips permission-denied directories, tracking `skippedCount` so the UI can show a subtle non-blocking note if macOS restricted a few system subfolders.
   - Emits throttled progress updates (`scannedBytes`, `scannedItems`, `activePath`) and supports clean `Task` cancellation when switching scopes or rescanning.
4. **`CollectorTrashService`**
   - Accepts `[DiskNode]` (or `[URL]`), re-validates every item against `ProtectedVaultGuard` (refusing any protected path), and moves each allowed item to macOS Trash:
     - **Fast path (user-owned items):** Calls `FileManager.default.trashItem(at:resultingItemURL:)`.
     - **Admin-authenticated fallback (root-owned items in `/Library` or `/Applications`):** When `trashItem` fails with a write/permission error (`NSFileWriteNoPermissionError` / `EACCES` / `EPERM`), falls back to asking Finder to move the item to Trash via AppleScript (`osascript -e 'tell application "Finder" to delete POSIX file ...'`), which triggers macOS's native Touch ID / admin password prompt.
     - **`Info.plist` (`scripts/package-app.sh`):** Adds `NSAppleEventsUsageDescription` explaining why Mac Health asks Finder to trash admin-owned items, and surfaces a clear guidance message if Finder Automation permission was denied.
   - Returns a structured `TrashResult` (`trashed: [URL]`, `reclaimedBytes: Int64`, `failures: [(URL, String)]`).

### 5.3 Tab-by-Tab UI (`Sources/MacHealthApp/`)

#### Tab 1: Overview (Mint)
- Welcoming top summary strip ("Mac Health looks good" / swap or storage callout) + quick action pills to jump into **Explore Space Map** or **Run Smart Clean**.
- Clean 3-card Vitals Row (APFS Storage ring, Memory & Swap, Uptime/Battery/Adobe Shield) and Top Memory Consumers grid—upgraded from v1.0.0 with softer cards, clearer typography, and less visual clutter.

#### Tab 2: Space Map (Lavender)
- **Scope & Breadcrumb Header:**
  - Compact scope selector pills: `Key Areas`, `Home`, `Apps`, `Library`, `Folder…` (opens `NSOpenPanel` for directory selection).
  - Clickable breadcrumb trail (`Key Areas › Home › Downloads`) below the scope bar.
- **Main Split Canvas (Full-Width):**
  - **Left (~48% width): Interactive Multi-Ring Sunburst**
    - Displays 2–3 depth levels radiating from the current zoom root, using a curated pastel/jewel color palette inherited across child rings.
    - Tiny slices below a small angular threshold collapse into a single `"Other small items"` slice so the wheel stays readable and smooth.
    - **Center Hub:** Shows hovered item's name + size (or current root folder + total size when nothing is hovered). Clicking the center hub zooms up one level.
    - **Interactions:** Hover highlights the slice and its matching row in the right-hand list; click a folder slice to zoom in smoothly.
  - **Right (~52% width): Ranked Folder & File List**
    - Displays direct children of the current zoom root sorted largest-first.
    - Each row shows: matching sunburst color dot, SF Symbol (folder/doc/lock), name, proportional inline size bar, formatted size, `Reveal in Finder` icon button, and a `+` (Stage to Collector) button (or a rose lock badge if `isProtected` / contains protected vault).
    - Clicking a folder row zooms in; dragging a non-protected row drops it onto the bottom Collector Bin (via SwiftUI `.draggable` / `.dropDestination`).
- **Bottom Floating Collector Bin Bar:**
  - Persistent frosted capsule/bar at the bottom of Space Map (highlighted gently when dragging a row over it).
  - Shows staged item count + total size (e.g., `Collector · 3 items · 6.4 GB`), a toggle to inspect/remove individual staged items, a `Clear` button, and a primary **`Review & Trash`** button.
  - Clicking **`Review & Trash`** opens a confirmation sheet listing every staged path and total size. Confirming moves items to macOS Trash via `CollectorTrashService`, prunes trashed nodes from the current `DiskNode` tree (recalculating sizes immediately without forcing a full rescan), and displays a status banner (plus a partial-error banner if any item failed).

#### Tab 3: Smart Clean (Sky)
- Houses the existing v1.0.0 **Tier 1 (Safe to Clean)** and **Tier 2 (Review Before Removing)** cards, refreshed to match the new Mole-inspired pastel visual language while keeping all `mac_health.py` dry-run previews and confirmation sheets intact.

#### Tab 4: Vault (Rose)
- Dedicated view for the v1.0.0 **Tier 3 Protected Vault**, displaying every protected category (`iMessage History`, `Game Saves`, `Voice Memos`, `Adobe Shield`) with lock badges, protected paths, and a clear note confirming these paths are hard-locked across both Smart Clean and Space Map.

---

## 6. What's Left to the Builder

- Exact light/dark mode pastel hex values and subtle opacity ramps for the 4 tab accents and sunburst ring palette.
- Exact sunburst minimum-angle threshold for collapsing tiny slices into `"Other"` (e.g., ~2–3 degrees).
- Exact `DiskScanner` progress throttle interval (e.g., 100–150ms) to keep UI smooth without over-publishing.
- Swift Testing unit test fixtures for `ProtectedVaultGuard`, `DiskScanner` (temp directory hierarchy, symlink skipping, size aggregation), and `CollectorTrashService` (refusing protected paths).
- Adding `.superpowers/` to `mac-health/.gitignore` if not already ignored.
