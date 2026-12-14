# Changelog

## 🏆 Official Stable Releases

### 📱 Mac Health v2.0.0 — Mole × Liquid Glass Overhaul, Nested Treemap & Collector 2.0 — *2026-12-14*

Mac Health v1.0.0 and v1.1.0 laid down a rock-solid foundation: parallel native disk scanning, mathematical Vault locks, Finder-authenticated Trash recovery, and a forensic Gemini Advisor you could summon anywhere. Yet beneath that safety engine, the early interface still wore a developer utility skin—flat uniform cards, raw system checkboxes, blank scanning screens, and an austere chrome shell that hid the personality of the app.

Across three rapid `v2.0.0` beta iterations, we rebuilt the visual language from the ground up around **Mole's playful pastel clarity**, **DaisyDisk's tactile spatial polish**, and **Apple Liquid Glass**. Launching the app now feels instant: cached `last-audit.json` snapshots render your Luminous Hero Overview right away under a non-blocking refresh banner (with a pulsing `OverviewSkeletonView` on first launch), beneath a geometrically centered Top Pastel Pill Bar and our custom `AppIcon.icns` dock badge.

Exploration in Space Map has leveled up right alongside it. You can now switch seamlessly between the 3-ring Sunburst and a **GrandPerspective-style nested pastel Treemap** powered by a dedicated squarified layout engine (`TreemapLayout`) that renders individual files as nested bento tiles so multi-gigabyte culprits jump off the screen. And staging those files into **Collector 2.0** finally has both visual delight and zero-hitch speed: an isolated `CollectorBinDockView` drives a spinning purple-rose glow on add and a mint cleanse sweep on clear at a locked 60fps, backed by shallow $O(1)$ `DiskNode` identity checks, compact drag pills, and unclipped floating hover tooltips on every icon control.

- ✨ **Luminous Hero Overview & Instant Startup Caching**: Redesigned Overview around an iridescent mint-lavender-sky hero card with a segmented APFS donut gauge, amber waveform meter in Memory & Swap, `Shield OK` system tile, Top Memory Apps strip with real macOS app icons via `AppIconCache`, and instant `~/Library/Caches/com.rath.MacHealth/last-audit.json` warm boots.
- ✨ **Nested Pastel Treemap & Collector Bin 2.0**: Added a squarified `TreemapLayout` engine and interactive `TreemapView` with nested folder bento tiles and a `Sunburst | Treemap` pill switcher, paired with an isolated `CollectorBinDockView` featuring demand-started spinning purple-rose add bursts, mint cleanse sweeps, mini staged file icons, and compact drag pills.
- 🎨 **Sculptural Smart Clean, Instant Tooltips & Custom Icon**: Replaced dense Tier 1 rows with pastel bento tiles (`Stale Caches`, `APFS Snapshots`, `Finder Trash`), redesigned Dusty Apps & Tier 2 rows with responsive `28×28` hit targets, shipped WCAG-AA darkened Light Mode ink (`MacHealthPalette.readableAccent`), rendered inline Markdown in the Advisor drawer, added unclipped floating tooltips via `HoverTooltip.swift`, and bundled `Resources/AppIcon.icns`.
- ⚙️ **Under the Hood**: Replaced recursive $O(N)$ `DiskNode` comparisons with shallow `revision` UUID equality and $O(1)$ `stagedPaths` tracking, prefix-pruned `stageByPath` lookups, removed hover DFS in `SunburstView`/`TreemapView`, added `TreemapLayoutTests` and `DiskNodeTests` (`17/17` passing), and synced `CFBundleShortVersionString` in `scripts/package-app.sh`.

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

### 📱 Mac Health v2.0.0 BETA 3 — Collector Performance Fix & Instant Icon Tooltips — *2026-12-14*

- **Eliminated Collector Freeze & Stuck Drag Previews**: Replaced recursive $O(N)$ `DiskNode` `Equatable`/`Hashable` diffs with shallow `revision` UUID equality, added $O(1)$ `stagedPaths` lookup and prefix-pruned `stageByPath` lookup in `SpaceMapViewModel`, removed synchronous hover DFS in `SunburstView`/`TreemapView`, added compact capsule `.draggable` previews, and isolated `CollectorBinDockView` so the purple-rose glow animates at 60fps without re-diffing the 100k+ node tree.
- **Instant Floating Icon Tooltips (`HoverTooltip.swift`)**: Added an unclipped non-activating `NSPanel` tooltip presenter (~110ms hover delay) and `ActionIconButton` controls across Space Map rows, Dusty rows, Collector popover, and header actions.

### 📱 Mac Health v2.0.0 BETA 2 — Startup Caching, Skeleton UI, Checkboxes & Hover Polish — *2026-12-14*

- **True Header Centering**: Replaced `HStack` spacers in `ContentView.topHeaderBar` with a layered `ZStack` so the floating Top Pastel Pill Bar sits geometrically dead-center regardless of title/button width differences.
- **Instant Cached Startup & Skeleton UI**: Added local `~/Library/Caches/com.rath.MacHealth/last-audit.json` persistence in `MacHealthViewModel` so subsequent launches render the previous scan immediately beneath a subtle live-refresh banner, plus a pulsing `OverviewSkeletonView` for cold launches with no cache yet.
- **Smart Clean Checkboxes & Button Hover Polish**: Fixed the Dusty Apps & Tier 2 checkbox hitbox (`28×28` `.contentShape(Rectangle())` + row-body click toggle + border hover highlight), added glow/lift hover states to `SoftPastelButtonStyle` and header pills, and swapped the missing macOS 14 SF Symbol on **Ask Advisor** to `wand.and.stars`.

### 📱 Mac Health v2.0.0 BETA 1 — Mole × Liquid Glass Overhaul, Nested Treemap & Custom Icon — *2026-12-14*

`v1.1.0` nailed the core safety and Gemini Advisor mechanics, but the interface still carried flat uniform cards and raw system checkboxes that felt more like a developer utility than an inviting Mac app. Beta 1 brings the entire **Mole × DaisyDisk × Liquid Glass** visual overhaul to life across adaptive Light and Dark modes, pairs the Sunburst with a GrandPerspective-style nested pastel Treemap, and introduces a custom macOS app icon.

- ✨ **Luminous Hero Overview & Real macOS Icons**: Redesigned Overview around an iridescent mint-lavender-sky hero card with a segmented pastel APFS donut ring, bold SF Pro Rounded free-space readout, an amber vertical-bar waveform meter in Memory & Swap, a `Shield OK` system card, and a Top Memory Apps strip displaying real application icons via `AppIconCache`.
- ✨ **Nested Pastel Treemap & Collector Glow**: Added a squarified `TreemapLayout` engine and interactive `TreemapView` (nested folder bento cards, hover tooltips, drag-to-Collector, right-click Advisor menus) alongside a `Sunburst | Treemap` switcher, plus upgraded Collector Bin 2.0 with mini staged file icons and demand-started spinning purple-rose add bursts & mint-lavender cleanse sweeps.
- 🎨 **Sculptural Smart Clean, Adaptive Contrast & Custom Icon**: Replaced dense Tier 1 rows with three pastel bento hero tiles (`Stale Caches`, `APFS Snapshots`, `Finder Trash`), redesigned Dusty Apps & Tier 2 rows with real file icons and pastel age pills, added WCAG-AA darkened Light Mode ink (`MacHealthPalette.readableAccent`), rendered inline Markdown in the Advisor drawer, and bundled `Resources/AppIcon.icns` into `~/Applications/Mac Health.app`.
- ⚙️ **Under the Hood**: Added `TreemapLayoutTests` (area conservation, non-overlap, nested inset bounds, extreme size skew) and synced `CFBundleShortVersionString` + `CFBundleIconFile` in `scripts/package-app.sh`.

### 📱 Mac Health v1.0.0 BETA 2 — Mole Pastel Shell & DaisyDisk Space Map — *2026-12-12*

The initial dashboard made system vitals and Tier 1–3 cleanup safe and visual, but it still felt like a dense vertical stack of developer cards—and it couldn't show *which* specific folders or bundles were actually eating gigabytes of disk space. Beta 2 reframed the app around Mole's clean, pastel-accented calmness and DaisyDisk's interactive visual storage breakdown, giving you a tactile way to drill into Home, `/Applications`, and `/Library` and stage clutter safely into a Trash-backed Collector.

- ✨ **Interactive Space Map & Collector Bin**: Added a parallel native Swift `DiskScanner` (treating `.app`/bundles as opaque leaves and skipping symlinks), a 3-ring interactive `SunburstView` synced with a ranked folder list and clickable breadcrumbs, and a drag-or-click Collector Bin that moves staged items to macOS Trash (with an automatic Finder Touch ID fallback for root-owned items).
- 🎨 **Mole-Inspired Top Pastel Pill Shell**: Replaced the single-scroll layout with a full-width canvas and four color-accented top tabs (**Overview** mint, **Space Map** lavender, **Smart Clean** sky, **Vault** rose) over subtle tab-tinted frosted surfaces.
- ⚙️ **Under the Hood**: Introduced a centralized `ProtectedVaultGuard` enforcing hard locks across nested bundles, symlinks, and unreadable subdirectories, plus `DiskTreeMutator` for instant post-trash size recalculation and cached sunburst geometry for smooth hover performance.

### 📱 Mac Health v1.0.0 BETA 1 — Initial Native SwiftUI App from CLI Skill — *2026-12-11*

Running macOS maintenance through a terminal script is fast, but checking APFS snapshots, swap pressure, and stale caches shouldn't require remembering CLI flags or eyeballing raw terminal output every time your Mac feels sluggish. Beta 1 transformed the `mac-health` Python CLI skill into a dedicated, local-first native SwiftUI Dock app (`~/Applications/Mac Health.app`) with mandatory dry-run confirmation sheets before any file is touched.

- ✨ **Live System Vitals & 3-Tier Cleanup**: Built the core vitals row (APFS storage ring gauge, Memory & Swap card, Uptime/Battery/Adobe Shield status, and Top Memory Consumers), Tier 1 Safe Clean (stale caches, APFS local snapshots, Finder Trash), Tier 2 Review (orphaned Application Support and large Downloads checkboxes), and a read-only Tier 3 Protected Vault card (`iMessage`, Game Saves, Voice Memos, Adobe Shield).
- 🎨 **Native macOS Dashboard**: Shipped a clean hidden-titlebar SwiftUI window with frosted glass cards and explicit preview/confirmation sheets for every cleanup action.
- ⚙️ **Under the Hood**: Decoupled `MacHealthCore` (`Codable` audit models, APFS/uptime/swap parsers, async `MacHealthRunner`), added Swift Testing coverage (`MacHealthCoreTests`), and wired `scripts/package-app.sh` to build and sign `~/Applications/Mac Health.app`.
