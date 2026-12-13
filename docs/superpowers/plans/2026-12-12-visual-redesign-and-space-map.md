# Mac Health 2.0 — Visual Redesign & Interactive Space Map Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Redesign `Mac Health` with a Mole-inspired Top Pastel Pill Bar shell (`Overview`, `Space Map`, `Smart Clean`, `Vault`) and add a native Swift DaisyDisk-style interactive Sunburst Space Map with a safe Trash-based Collector Bin.

**Architecture:** `MacHealthCore` gains four focused modules (`ProtectedVaultGuard`, `DiskNode`/`DiskTreeMutator`, `DiskScanner`, `CollectorTrashService`) with full Swift Testing coverage and zero external dependencies. `MacHealthApp` adopts a full-width pastel-accented tab shell (`Theme.swift`, refactored `ContentView.swift`) hosting `SpaceMapViewModel`, `SunburstView`, and `SpaceMapView`, while preserving 100% of existing `mac_health.py` audit and Tier 1/2/3 flows.

**Tech Stack:** Swift 5.9+, macOS 14+ SwiftUI (`@Observable`, `Canvas`, `.draggable`/`.dropDestination`), Foundation (`FileManager`, `URLResourceKey`), Swift Testing (`import Testing`), `osascript` Finder fallback for admin-owned trash.

**Spec:** [`docs/superpowers/specs/2026-12-12-visual-redesign-and-space-map-design.md`](../specs/2026-12-12-visual-redesign-and-space-map-design.md)

## Global Constraints

- Platform: native macOS 14+ SwiftUI (`MacHealthApp`) + Swift Package (`MacHealthCore`); zero external SPM dependencies.
- Local-first: no telemetry, no external network calls.
- Safety invariant 1: `Smart Clean` never bypasses `mac_health.py` dry-run previews before `--apply`.
- Safety invariant 2: `Space Map` Collector Bin never permanently deletes (`rm -rf`); it always shows a confirmation sheet and moves items to macOS Trash (`FileManager.trashItem` with Finder AppleScript Touch ID fallback for root-owned items).
- Safety invariant 3: `ProtectedVaultGuard` hard-blocks `~/Library/Messages`, `DT.BlockAdobe.sh`, `/Library/LaunchDaemons/*BlockAdobe*` (case-insensitive), `~/Library/Application Support/{minecraft,Terraria,GSE Saves}`, `~/Library/Application Support/com.apple.voicememos`, and `~/Library/Group Containers/group.com.apple.VoiceMemos.shared`.
- Git commits use workspace title-only format: `[Description] — [Version Tag] [scope-tag]` (no `feat:`/`fix:` prefixes).

## Review Focus

1. **Symlink pointing to a Protected Vault or creating a directory cycle** (`~/Downloads/link -> ~/Library/Messages` or `dir/loop -> dir`) — `ProtectedVaultGuard` must resolve symlinks and block it; `DiskScanner` must skip symlinks and never loop infinitely. *(Pinned in Task 1 & Task 3)*
2. **Unrelated file containing a game-save substring** (`~/Downloads/minecraft.dmg`) — must NOT be marked protected and must NOT lock `~/Downloads`. *(Pinned in Task 1)*
3. **Staging a parent folder containing a nested `DT.BlockAdobe.sh` or Protected Vault** — `CollectorTrashService` must hard-refuse it before calling `trashItem`. *(Pinned in Task 1 & Task 4)*
4. **macOS bundle/package (`.app`, `.xcodeproj`, `.photoslibrary`)** — `DiskScanner` must sum its internal file sizes into one opaque leaf `DiskNode` with `children == []`. *(Pinned in Task 3)*
5. **Pruning trashed nodes from an in-memory `DiskNode` tree** — removing a nested child must subtract its bytes and `fileCount` from every ancestor without mutating sibling totals. *(Pinned in Task 2)*

---

## File Map

- Create: `Sources/MacHealthCore/ProtectedVaultGuard.swift`
- Create: `Sources/MacHealthCore/DiskNode.swift`
- Create: `Sources/MacHealthCore/DiskScanner.swift`
- Create: `Sources/MacHealthCore/CollectorTrashService.swift`
- Create: `Sources/MacHealthApp/Theme.swift`
- Create: `Sources/MacHealthApp/SpaceMapViewModel.swift`
- Create: `Sources/MacHealthApp/SunburstView.swift`
- Create: `Sources/MacHealthApp/SpaceMapView.swift`
- Modify: `Sources/MacHealthApp/ContentView.swift`
- Modify: `scripts/package-app.sh`
- Modify: `.gitignore`
- Create: `Tests/MacHealthCoreTests/ProtectedVaultGuardTests.swift`
- Create: `Tests/MacHealthCoreTests/DiskNodeTests.swift`
- Create: `Tests/MacHealthCoreTests/DiskScannerTests.swift`
- Create: `Tests/MacHealthCoreTests/CollectorTrashServiceTests.swift`

---

### Task 1: `ProtectedVaultGuard` (Centralized Vault Lock Rules)

**Files:**
- Create: `Sources/MacHealthCore/ProtectedVaultGuard.swift`
- Test: `Tests/MacHealthCoreTests/ProtectedVaultGuardTests.swift`

**Interfaces:**
- Consumes: `Foundation` (`URL`, `FileManager`)
- Produces:
  - `public struct VaultProtectionMatch: Sendable, Equatable { public let reason: String }`
  - `public struct ProtectedVaultGuard: Sendable`
    - `public init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser)`
    - `public func protectionMatch(for url: URL) -> VaultProtectionMatch?`
    - `public func isProtected(_ url: URL) -> Bool`
    - `public func containsProtectedDescendant(in directory: URL) -> VaultProtectionMatch?`

- [ ] **Step 1: Write failing tests in `Tests/MacHealthCoreTests/ProtectedVaultGuardTests.swift`**

```swift
import Foundation
import Testing
@testable import MacHealthCore

@Test func protectsExactVaultPathsAndAncestorsButNotUnrelatedSubstrings() throws {
    let fakeHome = FileManager.default.temporaryDirectory
        .appendingPathComponent("mh-vault-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: fakeHome, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: fakeHome) }

    let guardRules = ProtectedVaultGuard(homeDirectory: fakeHome)

    #expect(guardRules.isProtected(fakeHome.appendingPathComponent("Library/Messages")))
    #expect(guardRules.isProtected(fakeHome.appendingPathComponent("Library/Messages/chat.db")))
    #expect(guardRules.isProtected(fakeHome.appendingPathComponent("Library"))) // ancestor of Messages
    #expect(guardRules.isProtected(fakeHome.appendingPathComponent("Library/Application Support/minecraft")))
    #expect(guardRules.isProtected(fakeHome.appendingPathComponent("Library/Application Support/Terraria")))
    #expect(guardRules.isProtected(fakeHome.appendingPathComponent("Library/Application Support/GSE Saves")))
    #expect(guardRules.isProtected(fakeHome.appendingPathComponent("Library/Application Support/com.apple.voicememos")))
    #expect(guardRules.isProtected(fakeHome.appendingPathComponent("Library/Group Containers/group.com.apple.VoiceMemos.shared")))
    #expect(guardRules.isProtected(URL(fileURLWithPath: "/usr/local/bin/DT.BlockAdobe.sh")))
    #expect(guardRules.isProtected(URL(fileURLWithPath: "/Library/LaunchDaemons/com.dt.BlockAdobe.plist")))

    // Review Focus #2: unrelated filename containing game-save substring must NOT be locked
    #expect(!guardRules.isProtected(fakeHome.appendingPathComponent("Downloads/minecraft.dmg")))
    #expect(!guardRules.isProtected(fakeHome.appendingPathComponent("Downloads")))
    #expect(!guardRules.isProtected(fakeHome.appendingPathComponent("Library/Caches/Homebrew")))
}

@Test func protectsSymlinkPointingToVaultAndNestedAdobeScript() throws {
    let tempRoot = FileManager.default.temporaryDirectory
        .appendingPathComponent("mh-vault-sym-\(UUID().uuidString)", isDirectory: true)
    let messagesDir = tempRoot.appendingPathComponent("Library/Messages", isDirectory: true)
    let downloadsDir = tempRoot.appendingPathComponent("Downloads", isDirectory: true)
    let nestedScriptDir = downloadsDir.appendingPathComponent("scripts", isDirectory: true)
    try FileManager.default.createDirectory(at: messagesDir, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: nestedScriptDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tempRoot) }

    let symlinkURL = downloadsDir.appendingPathComponent("msg-link")
    try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: messagesDir)
    let scriptURL = nestedScriptDir.appendingPathComponent("DT.BlockAdobe.sh")
    try "#!/bin/sh\n".write(to: scriptURL, atomically: true, encoding: .utf8)

    let guardRules = ProtectedVaultGuard(homeDirectory: tempRoot)
    // Review Focus #1: symlink resolving into vault
    #expect(guardRules.isProtected(symlinkURL))
    // Review Focus #3: directory containing nested DT.BlockAdobe.sh
    #expect(guardRules.containsProtectedDescendant(in: downloadsDir) != nil)
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/rath/Documents/GitHub/mac-health && swift test --filter ProtectedVaultGuardTests`
Expected: FAIL with cannot find `ProtectedVaultGuard` in scope.

- [ ] **Step 3: Implement `ProtectedVaultGuard` in `Sources/MacHealthCore/ProtectedVaultGuard.swift`**

Canonicalize URLs via `standardizedFileURL.resolvingSymlinksInPath()`, compare path components (not naive string prefixes, so `/Library/Messages2` doesn't match `/Library/Messages`), check exact/descendant/ancestor containment for anchored vault paths, check exact filename `DT.BlockAdobe.sh` (case-insensitive) anywhere, and check `/Library/LaunchDaemons/*blockadobe*` (case-insensitive). `containsProtectedDescendant(in:)` checks `protectionMatch(for:)` first, then uses `FileManager.default.enumerator` (skipping package contents) to detect nested `DT.BlockAdobe.sh` or LaunchDaemons.

- [ ] **Step 4: Run test to verify it passes**

Run: `cd /Users/rath/Documents/GitHub/mac-health && swift test --filter ProtectedVaultGuardTests`
Expected: PASS (2/2 tests).

- [ ] **Step 5: Commit**

```bash
cd /Users/rath/Documents/GitHub/mac-health
git add Sources/MacHealthCore/ProtectedVaultGuard.swift Tests/MacHealthCoreTests/ProtectedVaultGuardTests.swift
git commit -m "Add ProtectedVaultGuard vault lock engine — v1.0.0 [feat/core]"
```

---

### Task 2: `DiskNode`, `ScanScope`, `ScanProgress` & `DiskTreeMutator`

**Files:**
- Create: `Sources/MacHealthCore/DiskNode.swift`
- Test: `Tests/MacHealthCoreTests/DiskNodeTests.swift`

**Interfaces:**
- Consumes: `Foundation`
- Produces:
  - `public struct DiskNode: Identifiable, Hashable, Sendable`
    - `public let id: URL`
    - `public let name: String`
    - `public let url: URL`
    - `public let sizeBytes: Int64`
    - `public let isDirectory: Bool`
    - `public let isPackage: Bool`
    - `public let isProtected: Bool`
    - `public let protectionReason: String?`
    - `public let fileCount: Int`
    - `public let children: [DiskNode]`
    - `public var sizeHuman: String` (formatted via `ByteCountFormatter` `.file` style)
  - `public enum ScanScope: Hashable, Sendable` (`case keyAreas`, `case home`, `case applications`, `case library`, `case custom(URL)`) with `public var displayName: String` and `public func rootURLs(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL]`
  - `public struct ScanProgress: Sendable, Equatable` (`scannedBytes: Int64`, `scannedItems: Int`, `skippedCount: Int`, `currentPath: String`)
  - `public enum DiskTreeMutator`
    - `public static func removing(urls: Set<URL>, from root: DiskNode) -> DiskNode?`

- [ ] **Step 1: Write failing tests in `Tests/MacHealthCoreTests/DiskNodeTests.swift`**

```swift
import Foundation
import Testing
@testable import MacHealthCore

@Test func pruningTrashedChildRecalculatesAncestorSizesAndPreservesSiblings() {
    let keep = DiskNode(
        name: "keep.bin", url: URL(fileURLWithPath: "/tmp/root/sub/keep.bin"),
        sizeBytes: 300, isDirectory: false, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 1, children: []
    )
    let trash = DiskNode(
        name: "trash.bin", url: URL(fileURLWithPath: "/tmp/root/sub/trash.bin"),
        sizeBytes: 700, isDirectory: false, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 1, children: []
    )
    let sub = DiskNode(
        name: "sub", url: URL(fileURLWithPath: "/tmp/root/sub"),
        sizeBytes: 1000, isDirectory: true, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 2, children: [trash, keep]
    )
    let sibling = DiskNode(
        name: "other.bin", url: URL(fileURLWithPath: "/tmp/root/other.bin"),
        sizeBytes: 500, isDirectory: false, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 1, children: []
    )
    let root = DiskNode(
        name: "root", url: URL(fileURLWithPath: "/tmp/root"),
        sizeBytes: 1500, isDirectory: true, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 3, children: [sub, sibling]
    )

    let updated = DiskTreeMutator.removing(urls: [trash.url], from: root)
    #expect(updated?.sizeBytes == 800)
    #expect(updated?.fileCount == 2)
    #expect(updated?.children.first?.name == "other.bin") // re-sorted descending (500 > 300)
    #expect(updated?.children.last?.sizeBytes == 300)
    #expect(updated?.children.last?.children.count == 1)
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/rath/Documents/GitHub/mac-health && swift test --filter DiskNodeTests`
Expected: FAIL with cannot find `DiskNode` / `DiskTreeMutator`.

- [ ] **Step 3: Implement `DiskNode`, `ScanScope`, `ScanProgress`, and `DiskTreeMutator` in `Sources/MacHealthCore/DiskNode.swift`**

`DiskTreeMutator.removing(urls:from:)` standardizes URLs, returns `nil` if `root.url` is in `urls`, recursively prunes children, recomputes `sizeBytes` and `fileCount` from surviving children when `isDirectory && !isPackage`, and re-sorts `children` descending by `sizeBytes`.

- [ ] **Step 4: Run test to verify it passes**

Run: `cd /Users/rath/Documents/GitHub/mac-health && swift test --filter DiskNodeTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
cd /Users/rath/Documents/GitHub/mac-health
git add Sources/MacHealthCore/DiskNode.swift Tests/MacHealthCoreTests/DiskNodeTests.swift
git commit -m "Add DiskNode model and DiskTreeMutator pruning — v1.0.0 [feat/core]"
```

---

### Task 3: `DiskScanner` (Parallel Native Swift Walker)

**Files:**
- Create: `Sources/MacHealthCore/DiskScanner.swift`
- Test: `Tests/MacHealthCoreTests/DiskScannerTests.swift`

**Interfaces:**
- Consumes: `ProtectedVaultGuard` (Task 1), `DiskNode`, `ScanScope`, `ScanProgress` (Task 2)
- Produces:
  - `public struct DiskScanResult: Sendable { public let root: DiskNode; public let skippedCount: Int }`
  - `public struct DiskScanner: Sendable`
    - `public init(vaultGuard: ProtectedVaultGuard = ProtectedVaultGuard())`
    - `public func scan(scope: ScanScope, homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser, onProgress: (@Sendable (ScanProgress) -> Void)? = nil) async throws -> DiskScanResult`
    - `public func scanDirectory(_ rootURL: URL, onProgress: (@Sendable (ScanProgress) -> Void)? = nil) async throws -> DiskScanResult`

- [ ] **Step 1: Write failing tests in `Tests/MacHealthCoreTests/DiskScannerTests.swift`**

```swift
import Foundation
import Testing
@testable import MacHealthCore

@Test func scansHierarchyTreatsPackagesAsOpaqueLeavesSkipsSymlinksAndPropagatesProtection() async throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("mh-scan-\(UUID().uuidString)", isDirectory: true)
    let appsDir = root.appendingPathComponent("Apps", isDirectory: true)
    let appBundle = appsDir.appendingPathComponent("Demo.app", isDirectory: true)
    let appContents = appBundle.appendingPathComponent("Contents/MacOS", isDirectory: true)
    let docsDir = root.appendingPathComponent("Docs", isDirectory: true)
    try FileManager.default.createDirectory(at: appContents, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: docsDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }

    // File inside .app bundle (Review Focus #4)
    try Data(repeating: 0xAA, count: 8192).write(to: appContents.appendingPathComponent("Demo"))
    // Regular file + nested DT.BlockAdobe.sh in Docs
    try Data(repeating: 0xBB, count: 4096).write(to: docsDir.appendingPathComponent("big.bin"))
    try "#!/bin/sh\n".write(to: docsDir.appendingPathComponent("DT.BlockAdobe.sh"), atomically: true, encoding: .utf8)
    // Symlink loop back to root (Review Focus #1)
    try FileManager.default.createSymbolicLink(at: docsDir.appendingPathComponent("loop"), withDestinationURL: root)

    let scanner = DiskScanner(vaultGuard: ProtectedVaultGuard(homeDirectory: root))
    let result = try await scanner.scanDirectory(root)

    #expect(result.root.sizeBytes >= 12288)
    let appsNode = try #require(result.root.children.first { $0.name == "Apps" })
    let bundleNode = try #require(appsNode.children.first { $0.name == "Demo.app" })
    #expect(bundleNode.isPackage)
    #expect(bundleNode.children.isEmpty) // opaque leaf
    #expect(bundleNode.sizeBytes >= 8192)

    let docsNode = try #require(result.root.children.first { $0.name == "Docs" })
    #expect(docsNode.isProtected) // propagated bottom-up from DT.BlockAdobe.sh
    #expect(!docsNode.children.contains { $0.name == "loop" }) // symlink skipped
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/rath/Documents/GitHub/mac-health && swift test --filter DiskScannerTests`
Expected: FAIL with cannot find `DiskScanner`.

- [ ] **Step 3: Implement `DiskScanner` in `Sources/MacHealthCore/DiskScanner.swift`**

Use `withThrowingTaskGroup` across top-level roots/children, read `[.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey, .totalFileAllocatedSizeKey, .fileSizeKey]`, skip symlinks, sum bundle internals via `FileManager.default.enumerator` without creating child `DiskNode`s when `isPackage == true` (while still checking `vaultGuard` on bundle root), propagate `isProtected` bottom-up from any protected child, check `Task.checkCancellation()`, ignore unreadable directories (incrementing `skippedCount`), and throttle `onProgress` callbacks (~120ms via an internal actor/lock). For `ScanScope.keyAreas`, create a virtual composite `DiskNode` (`name: "Key Areas"`, `url: URL(fileURLWithPath: "/")`) whose children are the scanned `~`, `/Applications`, and `/Library` nodes sorted descending.

- [ ] **Step 4: Run test to verify it passes**

Run: `cd /Users/rath/Documents/GitHub/mac-health && swift test --filter DiskScannerTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
cd /Users/rath/Documents/GitHub/mac-health
git add Sources/MacHealthCore/DiskScanner.swift Tests/MacHealthCoreTests/DiskScannerTests.swift
git commit -m "Add parallel native Swift DiskScanner — v1.0.0 [feat/core]"
```

---

### Task 4: `CollectorTrashService` (Safe Trash + Finder Admin Fallback)

**Files:**
- Create: `Sources/MacHealthCore/CollectorTrashService.swift`
- Test: `Tests/MacHealthCoreTests/CollectorTrashServiceTests.swift`

**Interfaces:**
- Consumes: `ProtectedVaultGuard` (Task 1), `DiskNode` (Task 2)
- Produces:
  - `public struct TrashFailure: Sendable, Equatable { public let url: URL; public let message: String }`
  - `public struct TrashResult: Sendable, Equatable { public let trashedURLs: [URL]; public let reclaimedBytes: Int64; public let failures: [TrashFailure] }`
  - `public struct CollectorTrashService: Sendable`
    - `public init(vaultGuard: ProtectedVaultGuard = ProtectedVaultGuard(), trashHandler: (@Sendable (URL) throws -> Void)? = nil, adminTrashHandler: (@Sendable (URL) throws -> Void)? = nil)`
    - `public func trash(nodes: [DiskNode]) async -> TrashResult`

- [ ] **Step 1: Write failing tests in `Tests/MacHealthCoreTests/CollectorTrashServiceTests.swift`**

```swift
import Foundation
import Testing
@testable import MacHealthCore

@Test func refusesProtectedVaultAndNestedScriptAndFallsBackToAdminOnPermissionError() async throws {
    let tempHome = FileManager.default.temporaryDirectory
        .appendingPathComponent("mh-trash-\(UUID().uuidString)", isDirectory: true)
    let safeDir = tempHome.appendingPathComponent("Downloads/old", isDirectory: true)
    let scriptDir = tempHome.appendingPathComponent("Downloads/has-shield", isDirectory: true)
    let adminFile = tempHome.appendingPathComponent("Downloads/root-owned.pkg")
    try FileManager.default.createDirectory(at: safeDir, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: scriptDir, withIntermediateDirectories: true)
    try Data(repeating: 1, count: 1024).write(to: adminFile)
    try "#!/bin/sh\n".write(to: scriptDir.appendingPathComponent("DT.BlockAdobe.sh"), atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: tempHome) }

    actor Recorder {
        var fast: [URL] = []
        var admin: [URL] = []
        func addFast(_ u: URL) { fast.append(u) }
        func addAdmin(_ u: URL) { admin.append(u) }
    }
    let rec = Recorder()

    let service = CollectorTrashService(
        vaultGuard: ProtectedVaultGuard(homeDirectory: tempHome),
        trashHandler: { url in
            if url.lastPathComponent == "root-owned.pkg" {
                throw NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError)
            }
            Task { await rec.addFast(url) }
        },
        adminTrashHandler: { url in
            Task { await rec.addAdmin(url) }
        }
    )

    let nodes = [
        DiskNode(name: "old", url: safeDir, sizeBytes: 500, isDirectory: true, isPackage: false, isProtected: false, protectionReason: nil, fileCount: 1, children: []),
        DiskNode(name: "has-shield", url: scriptDir, sizeBytes: 200, isDirectory: true, isPackage: false, isProtected: false, protectionReason: nil, fileCount: 1, children: []),
        DiskNode(name: "root-owned.pkg", url: adminFile, sizeBytes: 1024, isDirectory: false, isPackage: false, isProtected: false, protectionReason: nil, fileCount: 1, children: []),
    ]

    let result = await service.trash(nodes: nodes)
    #expect(result.trashedURLs.count == 2)
    #expect(result.reclaimedBytes == 1524)
    #expect(result.failures.count == 1)
    #expect(result.failures.first?.url == scriptDir)
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/rath/Documents/GitHub/mac-health && swift test --filter CollectorTrashServiceTests`
Expected: FAIL with cannot find `CollectorTrashService`.

- [ ] **Step 3: Implement `CollectorTrashService` in `Sources/MacHealthCore/CollectorTrashService.swift`**

For each node, check `vaultGuard.containsProtectedDescendant(in: node.url)` (or `protectionMatch(for:)` for files) first—if matched, append to `failures` with `"Blocked by Protected Vault: \(match.reason)"` and skip. Otherwise call `trashHandler` (default `FileManager.default.trashItem(at:resultingItemURL:)`). If it throws `NSFileWriteNoPermissionError`, `EACCES`, or `EPERM`, invoke `adminTrashHandler` (default `Process` running `/usr/bin/osascript` with `on run argv` → `tell application "Finder" to delete POSIX file (item 1 of argv)` so filenames with quotes/spaces are passed safely as arguments, never string-interpolated). If Finder Automation is denied (`-1743`), return a clear message pointing to System Settings → Privacy & Security → Automation.

- [ ] **Step 4: Run test to verify it passes**

Run: `cd /Users/rath/Documents/GitHub/mac-health && swift test --filter CollectorTrashServiceTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
cd /Users/rath/Documents/GitHub/mac-health
git add Sources/MacHealthCore/CollectorTrashService.swift Tests/MacHealthCoreTests/CollectorTrashServiceTests.swift
git commit -m "Add CollectorTrashService with Finder admin fallback — v1.0.0 [feat/core]"
```

---

### Task 5: Mole Theme & Top Pastel Pill Bar Shell (`Theme.swift` + `ContentView.swift`)

**Files:**
- Create: `Sources/MacHealthApp/Theme.swift`
- Modify: `Sources/MacHealthApp/ContentView.swift`

**Interfaces:**
- Consumes: `MacHealthViewModel`, `APP_VERSION`, `AuditReport`
- Produces:
  - `enum AppTab: String, CaseIterable, Identifiable` (`.overview`, `.spaceMap`, `.smartClean`, `.vault`) with `title`, `icon`, `accent: Color`, `pastelTint: Color`
  - `enum SunburstPalette { static func color(at index: Int, depth: Int) -> Color }`
  - `struct FrostedCardModifier: ViewModifier` + `.frostedCard(accent:)` helper
  - Refactored `ContentView` with Top Pastel Pill Bar + Full-Width Canvas hosting `Overview`, placeholder `SpaceMap` slot (wired in Task 7), `Smart Clean` (Tier 1 & Tier 2), and `Vault` (Tier 3).

- [ ] **Step 1: Create `Sources/MacHealthApp/Theme.swift`**

Define `AppTab` with Mole-inspired subtle pastel/jewel accents:
- `.overview`: mint (`#34D399` / soft mint tint)
- `.spaceMap`: lavender (`#A78BFA` / soft lavender tint)
- `.smartClean`: sky (`#38BDF8` / soft sky tint)
- `.vault`: rose (`#F472B6` / soft rose tint)
Define `SunburstPalette` (8 harmonious pastel-jewel hues with subtle lightness/saturation step per ring depth) and `.frostedCard(accent:)` using `.ultraThinMaterial`, 16pt continuous corners, and subtle hairline border.

- [ ] **Step 2: Refactor `Sources/MacHealthApp/ContentView.swift` to Top Pastel Pill Bar + 4 Tabs**

Replace the single-scroll stack with:
- Soft ambient background gradient subtly tinted by `selectedTab.pastelTint` (animated with `.spring(response: 0.4, dampingFraction: 0.85)`).
- Top Bar: left Mac Health icon + title + `APP_VERSION` capsule; centered floating **Pastel Pill Bar** (`matchedGeometryEffect` active pill with per-tab color dot); right context-aware Refresh button.
- Tab views:
  - **Overview:** Friendly health summary banner + quick-jump pills ("Explore Space Map", "Open Smart Clean") + refreshed 3-card Vitals Row + Top Memory Consumers card.
  - **Space Map:** Temporary container view (replaced by `SpaceMapView` in Task 7).
  - **Smart Clean:** Existing Tier 1 Safe Clean + Tier 2 Review cards restyled with `.frostedCard()` and sky-accented headers, keeping every confirmation sheet and `mac_health.py` action intact.
  - **Vault:** Dedicated Protected Vault view listing all 4 safeguarded categories (`iMessage History`, `Game Saves`, `Voice Memos`, `Adobe Shield`) with lock badges and a banner noting Space Map & Smart Clean enforce these locks automatically.

- [ ] **Step 3: Build and run tests to verify zero regressions**

Run: `cd /Users/rath/Documents/GitHub/mac-health && swift build && swift test`
Expected: Build complete and all tests PASS.

- [ ] **Step 4: Commit**

```bash
cd /Users/rath/Documents/GitHub/mac-health
git add Sources/MacHealthApp/Theme.swift Sources/MacHealthApp/ContentView.swift
git commit -m "Add Mole-inspired pastel pill navigation and tab shell — v1.0.0 [ui/app]"
```

---

### Task 6: `SpaceMapViewModel` & Interactive Multi-Ring `SunburstView`

**Files:**
- Create: `Sources/MacHealthApp/SpaceMapViewModel.swift`
- Create: `Sources/MacHealthApp/SunburstView.swift`

**Interfaces:**
- Consumes: `DiskScanner`, `DiskNode`, `ScanScope`, `ScanProgress`, `DiskTreeMutator`, `CollectorTrashService` (Tasks 1–4), `SunburstPalette` (Task 5)
- Produces:
  - `@MainActor @Observable final class SpaceMapViewModel`:
    - `var scope: ScanScope = .keyAreas`
    - `var rootNode: DiskNode?`
    - `var zoomStack: [DiskNode] = []` (computed `currentNode`, `breadcrumbs`)
    - `var hoveredNodeID: URL?`
    - `var stagedNodes: [DiskNode] = []` (computed `stagedTotalBytes`, `stagedTotalHuman`)
    - `var isScanning: Bool`, `var progress: ScanProgress?`, `var skippedCount: Int`
    - `var showCollectorSheet: Bool`, `var isTrashing: Bool`
    - `var statusBanner: String?`, `var errorMessage: String?`
    - `func startScan(scope: ScanScope? = nil)`
    - `func cancelScan()`
    - `func zoomIn(to node: DiskNode)`
    - `func zoomOut()` / `func zoomToBreadcrumb(_ node: DiskNode)`
    - `func stage(_ node: DiskNode)` / `func unstage(_ id: URL)` / `func clearStaged()`
    - `func confirmTrashStaged() async`
  - `struct SunburstView: View` (takes `root: DiskNode`, `canZoomOut: Bool`, `hoveredNodeID: Binding<URL?>`, `onSelectFolder: (DiskNode) -> Void`, `onZoomOut: () -> Void`, `onStageNode: (DiskNode) -> Void`)

- [ ] **Step 1: Implement `Sources/MacHealthApp/SpaceMapViewModel.swift`**

Manage scan task lifecycle (cancelling any in-flight `Task` when switching scopes or rescanning), guard `stage(_:)` against `node.isProtected` and duplicates (also preventing staging a child if its ancestor is already staged, or replacing staged children when an ancestor is staged), and after `confirmTrashStaged()` calls `CollectorTrashService.trash(nodes:)`, prune `trashedURLs` from `rootNode` and rebuild `zoomStack` cleanly so sizes update immediately.

- [ ] **Step 2: Implement `Sources/MacHealthApp/SunburstView.swift`**

Compute flattened arc segments (`SunburstSegment`: `node: DiskNode?`, `startAngle`, `endAngle`, `depth: Int`, `color: Color`, `isOther: Bool`) up to 3 rings deep from `root`, grouping slices smaller than `2.5°` per parent into a single muted `"Other"` arc. Render with SwiftUI `Canvas` + hover/tap hit-testing (polar coordinates `r`, `theta` from center) so hovering highlights the arc and updates `hoveredNodeID`, clicking a directory arc calls `onSelectFolder`, and clicking the center hub calls `onZoomOut`. Center hub displays hovered node's name + `sizeHuman` (or `root.name` + `root.sizeHuman` + subtle `"Click to go up"` cue when `canZoomOut`).

- [ ] **Step 3: Build to verify compilation**

Run: `cd /Users/rath/Documents/GitHub/mac-health && swift build`
Expected: Build complete with 0 errors.

- [ ] **Step 4: Commit**

```bash
cd /Users/rath/Documents/GitHub/mac-health
git add Sources/MacHealthApp/SpaceMapViewModel.swift Sources/MacHealthApp/SunburstView.swift
git commit -m "Add SpaceMapViewModel and interactive SunburstView — v1.0.0 [feat/app]"
```

---

### Task 7: `SpaceMapView`, Collector Bin, Confirmation Sheet, Packaging & Final Verification

**Files:**
- Create: `Sources/MacHealthApp/SpaceMapView.swift`
- Modify: `Sources/MacHealthApp/ContentView.swift`
- Modify: `scripts/package-app.sh`
- Modify: `.gitignore`

**Interfaces:**
- Consumes: `SpaceMapViewModel`, `SunburstView` (Task 6), `AppTab`, `SunburstPalette`, `.frostedCard` (Task 5)
- Produces: Complete Space Map tab with scope picker (`Key Areas`, `Home`, `Apps`, `Library`, `Folder…` via `NSOpenPanel`), clickable breadcrumbs, split Sunburst + Ranked Folder/File List (inline size bar, `Reveal in Finder`, `+ Stage` / lock badge, `.draggable(node.url.path)`), floating bottom Collector Bin bar (`.dropDestination(for: String.self)`, expandable staged list popover, `Clear`, `Review & Trash`), and `CollectorConfirmationSheet`.

- [ ] **Step 1: Implement `Sources/MacHealthApp/SpaceMapView.swift`**

Build:
- Scope pill bar + `"Folder…"` button using `NSOpenPanel` (`canChooseDirectories = true`, `canChooseFiles = false`) + clickable breadcrumb trail (`Key Areas › Home › Library`).
- Scanning state view showing live `progress.scannedBytes`, `progress.scannedItems`, truncated `currentPath`, and a `Cancel` button.
- Split view (`HStack(spacing: 20)`): left `SunburstView` (~46% width) + right scrollable ranked list of `currentNode.children` with color dot matching sunburst index, SF Symbol icon, inline proportional bar, formatted size, `Reveal in Finder` (`NSWorkspace.shared.activateFileViewerSelecting([node.url])`), and `+` stage button (or rose lock icon with tooltip if `node.isProtected`). Support `.draggable(node.url.path)` on non-protected rows.
- Floating bottom Collector Bin bar accepting `.dropDestination(for: String.self)` (visual lavender/rose highlight while dragging over), showing staged count + total size, expandable staged-items popover with per-item remove (`×`), `Clear`, and primary `Review & Trash` button opening `CollectorConfirmationSheet`.
- Subtle non-blocking footnote if `skippedCount > 0` (`"Skipped N restricted system folders"`).

- [ ] **Step 2: Wire `SpaceMapView` into `Sources/MacHealthApp/ContentView.swift`**

Hold `@State private var spaceMapVM = SpaceMapViewModel()`, render `SpaceMapView(vm: spaceMapVM)` in the `.spaceMap` tab, trigger initial `.keyAreas` scan lazily the first time the user opens Space Map, and wire the Overview tab's `"Explore Space Map"` quick-action pill to switch `selectedTab = .spaceMap`.

- [ ] **Step 3: Update `scripts/package-app.sh` and `.gitignore`**

In `scripts/package-app.sh`:
- Parse `APP_VERSION` from `Sources/MacHealthApp/AppVersion.swift` (stripping leading `v`) for `CFBundleShortVersionString`.
- Add `<key>NSAppleEventsUsageDescription</key><string>Mac Health asks Finder to move admin-owned items to Trash using macOS authentication.</string>` to `Info.plist`.
In `.gitignore`:
- Append `.superpowers/`.

- [ ] **Step 4: Run full test suite, release build, and package verification**

Run: `cd /Users/rath/Documents/GitHub/mac-health && swift test && swift build -c release`
Expected: All unit tests PASS and release build succeeds with 0 errors.

- [ ] **Step 5: Commit**

```bash
cd /Users/rath/Documents/GitHub/mac-health
git add Sources/MacHealthApp/SpaceMapView.swift Sources/MacHealthApp/ContentView.swift scripts/package-app.sh .gitignore
git commit -m "Add SpaceMapView, Collector Bin, and Finder trash packaging — v1.0.0 [feat/app]"
```
