import AppKit
import MacHealthCore
import SwiftUI

struct SpaceMapView: View {
    @Bindable var vm: SpaceMapViewModel
    let onAttachAdvisor: (DiskNode) -> Void
    let onAskAdvisor: (DiskNode) -> Void
    @State private var isDropTargeted = false
    @State private var showStagedPopover = false

    var body: some View {
        VStack(spacing: 14) {
            scopeAndBreadcrumbBar

            if let banner = vm.statusBanner {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(AppTab.overview.accent)
                    Text(banner)
                        .font(.callout)
                    Spacer()
                    Button { vm.statusBanner = nil } label: {
                        Image(systemName: "xmark")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(AppTab.overview.accent.opacity(0.14))
                )
            }

            if let err = vm.errorMessage {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(err)
                        .font(.callout)
                        .lineLimit(2)
                    Spacer()
                    Button { vm.errorMessage = nil } label: {
                        Image(systemName: "xmark")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.orange.opacity(0.14))
                )
            }

            if vm.isScanning {
                scanningView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let current = vm.currentNode {
                HStack(alignment: .top, spacing: 18) {
                    // Left: DaisyDisk-style Multi-Ring Sunburst
                    VStack(spacing: 8) {
                        SunburstView(
                            root: current,
                            canZoomOut: vm.canZoomOut,
                            hoveredNodeID: $vm.hoveredNodeID,
                            onSelectFolder: { folder in
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                    vm.zoomIn(to: folder)
                                }
                            },
                            onZoomOut: {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                    vm.zoomOut()
                                }
                            },
                            onAttachAdvisor: onAttachAdvisor,
                            onQuickAskAdvisor: onAskAdvisor,
                            onStageNode: { node in
                                vm.stage(node)
                            }
                        )

                        HStack {
                            Text("\(current.fileCount.formatted()) files")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            if vm.skippedCount > 0 {
                                Text("· Skipped \(vm.skippedCount) restricted system folder\(vm.skippedCount == 1 ? "" : "s")")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("Click slice to zoom · Right-click for Advisor · Drag rows to bin")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frostedCard(accent: AppTab.spaceMap.accent, padding: 16)
                    .frame(minWidth: 340, maxWidth: .infinity, maxHeight: .infinity)

                    // Right: Ranked Folder & File Breakdown
                    rankedListCard(current: current)
                        .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxHeight: .infinity)
            } else {
                emptyPromptView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            collectorBinBar
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .onChange(of: vm.stagedNodes.isEmpty) { _, isEmpty in
            if isEmpty {
                showStagedPopover = false
            }
        }
        .sheet(isPresented: $vm.showCollectorSheet) {
            CollectorConfirmationSheet(
                nodes: vm.stagedNodes,
                totalHuman: vm.stagedTotalHuman,
                isTrashing: vm.isTrashing,
                onCancel: { vm.showCollectorSheet = false },
                onConfirm: { Task { await vm.confirmTrashStaged() } }
            )
        }
    }

    private var scopeAndBreadcrumbBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                scopePill(.keyAreas)
                scopePill(.home)
                scopePill(.applications)
                scopePill(.library)

                if case .custom = vm.scope {
                    scopePill(vm.scope)
                }

                Button {
                    pickCustomFolder()
                } label: {
                    Label("Folder…", systemImage: "folder.badge.plus")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button {
                    vm.startScan()
                } label: {
                    Label(vm.isScanning ? "Scanning…" : "Rescan Scope", systemImage: "arrow.clockwise")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)
                .tint(AppTab.spaceMap.accent)
                .controlSize(.small)
                .disabled(vm.isScanning)
            }

            if !vm.breadcrumbs.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(Array(vm.breadcrumbs.enumerated()), id: \.element.id) { idx, crumb in
                            if idx > 0 {
                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            let isLast = idx == vm.breadcrumbs.count - 1
                            Button {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                    vm.zoomToBreadcrumb(crumb)
                                }
                            } label: {
                                Text(crumb.name)
                                    .font(.caption.weight(isLast ? .semibold : .regular))
                                    .foregroundStyle(isLast ? .primary : .secondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(isLast ? AppTab.spaceMap.accent.opacity(0.16) : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func scopePill(_ target: ScanScope) -> some View {
        let isActive = vm.scope == target
        return Button {
            vm.startScan(scope: target)
        } label: {
            Text(target.displayName)
                .font(.caption.weight(isActive ? .semibold : .medium))
                .foregroundStyle(isActive ? .primary : .secondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(isActive ? AppTab.spaceMap.accent.opacity(0.22) : Color.primary.opacity(0.05))
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    isActive ? AppTab.spaceMap.accent.opacity(0.45) : Color.clear,
                                    lineWidth: 1
                                )
                        )
                )
        }
        .buttonStyle(.plain)
    }

    private func rankedListCard(current: DiskNode) -> some View {
        let maxBytes = Double(max(1, current.children.first?.sizeBytes ?? 1))

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(current.name)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Text(current.sizeHuman)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Divider().opacity(0.25)

            if current.children.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("No files in this folder")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(Array(current.children.enumerated()), id: \.element.id) { idx, child in
                            let color = SunburstPalette.color(at: idx, depth: 0)
                            let isHovered = vm.hoveredNodeID == child.id
                            let isStaged = vm.isStaged(child.url)
                            let ratio = min(1.0, max(0.02, Double(child.sizeBytes) / maxBytes))

                            SpaceMapItemRow(
                                node: child,
                                swatchColor: color,
                                sizeRatio: ratio,
                                isHovered: isHovered,
                                isStaged: isStaged,
                                onOpen: {
                                    if child.isDirectory && !child.isPackage && !child.children.isEmpty {
                                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                            vm.zoomIn(to: child)
                                        }
                                    }
                                },
                                onAttachAdvisor: {
                                    onAttachAdvisor(child)
                                },
                                onAskAdvisor: {
                                    onAskAdvisor(child)
                                },
                                onReveal: {
                                    NSWorkspace.shared.activateFileViewerSelecting([child.url])
                                },
                                onToggleStage: {
                                    if isStaged {
                                        vm.unstage(child.url)
                                    } else {
                                        vm.stage(child)
                                    }
                                }
                            )
                            .onHover { hovering in
                                vm.hoveredNodeID = hovering ? child.id : (vm.hoveredNodeID == child.id ? nil : vm.hoveredNodeID)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .frostedCard(padding: 16)
    }

    private var scanningView: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
                .tint(AppTab.spaceMap.accent)
            Text("Mapping \(vm.scope.displayName)…")
                .font(.headline)
            if let p = vm.progress {
                Text("\(DiskNode.formatBytes(p.scannedBytes)) across \(p.scannedItems.formatted()) items")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
                Text(p.currentPath)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 480)
            }
            Button("Cancel") {
                vm.cancelScan()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .frostedCard(accent: AppTab.spaceMap.accent)
    }

    private var emptyPromptView: some View {
        VStack(spacing: 12) {
            Image(systemName: "chart.pie.fill")
                .font(.system(size: 38))
                .foregroundStyle(AppTab.spaceMap.accent)
            Text("Visualize What's Taking Up Space")
                .font(.headline)
            Text("Scan Home, Applications, and Library in seconds to see your largest folders.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("Scan Key Areas") {
                vm.startScan(scope: .keyAreas)
            }
            .buttonStyle(.borderedProminent)
            .tint(AppTab.spaceMap.accent)
        }
        .frostedCard(accent: AppTab.spaceMap.accent)
    }

    private var collectorBinBar: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(
                        (isDropTargeted ? AppTab.vault.accent : AppTab.spaceMap.accent)
                            .opacity(0.18)
                    )
                    .frame(width: 34, height: 34)
                Image(systemName: vm.stagedNodes.isEmpty ? "trash" : "trash.fill")
                    .foregroundStyle(isDropTargeted ? AppTab.vault.accent : AppTab.spaceMap.accent)
            }

            if vm.stagedNodes.isEmpty {
                VStack(alignment: .leading, spacing: 1) {
                    Text(isDropTargeted ? "Drop to stage in Collector" : "Collector Bin")
                        .font(.callout.weight(.semibold))
                    Text("Click + on any folder/file or drag rows here to stage safely before trashing.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Button {
                    showStagedPopover.toggle()
                } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text("Collector · \(vm.stagedNodes.count) item\(vm.stagedNodes.count == 1 ? "" : "s")")
                                .font(.callout.weight(.semibold))
                            Text(vm.stagedTotalHuman)
                                .font(.caption.weight(.bold).monospacedDigit())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(AppTab.vault.accent.opacity(0.2)))
                                .foregroundStyle(AppTab.vault.accent)
                        }
                        Text("Click to inspect staged items · Moves to macOS Trash (never permanent rm)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showStagedPopover, arrowEdge: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Staged for Trash (\(vm.stagedNodes.count))")
                            .font(.headline)
                        Divider()
                        ScrollView {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(vm.stagedNodes) { item in
                                    HStack(spacing: 8) {
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(item.name)
                                                .font(.callout.weight(.medium))
                                                .lineLimit(1)
                                            Text(item.url.path)
                                                .font(.caption2.monospaced())
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        }
                                        Spacer()
                                        Text(item.sizeHuman)
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                        Button {
                                            vm.unstage(item.url)
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundStyle(.secondary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        .frame(maxHeight: 220)
                    }
                    .padding(14)
                    .frame(width: 380)
                }
            }

            Spacer()

            if !vm.stagedNodes.isEmpty {
                Button("Clear") {
                    vm.clearStaged()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    vm.showCollectorSheet = true
                } label: {
                    Label("Review & Trash", systemImage: "trash")
                }
                .buttonStyle(.borderedProminent)
                .tint(AppTab.vault.accent)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    AppTab.vault.accent.opacity(isDropTargeted ? 0.22 : 0.08),
                                    AppTab.spaceMap.accent.opacity(isDropTargeted ? 0.22 : 0.08),
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    isDropTargeted ? AppTab.vault.accent : AppTab.spaceMap.accent.opacity(0.28),
                    lineWidth: isDropTargeted ? 2 : 1
                )
        )
        .dropDestination(for: String.self) { items, _ in
            var stagedAny = false
            for path in items {
                if vm.stageByPath(path) == nil {
                    stagedAny = true
                }
            }
            return stagedAny
        } isTargeted: { targeted in
            withAnimation(.easeInOut(duration: 0.15)) {
                isDropTargeted = targeted
            }
        }
    }

    private func pickCustomFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Scan Folder"
        if panel.runModal() == .OK, let url = panel.url {
            vm.startScan(scope: .custom(url))
        }
    }
}

private struct SpaceMapItemRow: View {
    let node: DiskNode
    let swatchColor: Color
    let sizeRatio: Double
    let isHovered: Bool
    let isStaged: Bool
    let onOpen: () -> Void
    let onAttachAdvisor: () -> Void
    let onAskAdvisor: () -> Void
    let onReveal: () -> Void
    let onToggleStage: () -> Void

    private var canDrillIn: Bool {
        node.isDirectory && !node.isPackage && !node.children.isEmpty
    }

    var body: some View {
        let rowContent = HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(swatchColor)
                .frame(width: 8, height: 22)

            Image(systemName: iconName)
                .font(.callout)
                .foregroundStyle(node.isProtected ? AppTab.vault.accent : .secondary)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(node.name)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if node.isPackage {
                        Text("App/Bundle")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.primary.opacity(0.06)))
                    }
                }
                GeometryReader { barGeo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.06))
                        Capsule()
                            .fill(swatchColor.opacity(0.72))
                            .frame(width: max(4, barGeo.size.width * sizeRatio))
                    }
                }
                .frame(height: 4)
            }

            Spacer(minLength: 8)

            Text(node.sizeHuman)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 62, alignment: .trailing)

            if !node.isProtected {
                Button {
                    onAttachAdvisor()
                } label: {
                    Image(systemName: "plus.bubble")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Attach to Advisor (ask your own question)")

                Button {
                    onAskAdvisor()
                } label: {
                    Image(systemName: "sparkles")
                        .font(.caption)
                        .foregroundStyle(AppTab.spaceMap.accent)
                }
                .buttonStyle(.plain)
                .help("Quick Ask Gemini Advisor (Detective Mode)")
            }

            Button {
                onReveal()
            } label: {
                Image(systemName: "folder")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Reveal in Finder")

            if node.isProtected {
                Image(systemName: "lock.shield.fill")
                    .font(.callout)
                    .foregroundStyle(AppTab.vault.accent)
                    .help(node.protectionReason ?? "Protected Vault")
            } else {
                Button {
                    onToggleStage()
                } label: {
                    Image(systemName: isStaged ? "checkmark.circle.fill" : "plus.circle")
                        .font(.callout)
                        .foregroundStyle(isStaged ? AppTab.vault.accent : AppTab.spaceMap.accent)
                }
                .buttonStyle(.plain)
                .help(isStaged ? "Remove from Collector" : "Stage in Collector Bin")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(
                    isHovered
                        ? AppTab.spaceMap.accent.opacity(0.14)
                        : (isStaged ? AppTab.vault.accent.opacity(0.08) : Color.primary.opacity(0.03))
                )
        )
        .contentShape(Rectangle())
        .onTapGesture {
            if canDrillIn { onOpen() }
        }
        .contextMenu {
            if !node.isProtected {
                Button {
                    onAttachAdvisor()
                } label: {
                    Label("Attach to Advisor", systemImage: "plus.bubble")
                }
                Button {
                    onAskAdvisor()
                } label: {
                    Label("Quick Ask Advisor", systemImage: "sparkles")
                }
                Button {
                    onToggleStage()
                } label: {
                    Label(isStaged ? "Remove from Collector" : "Stage in Collector", systemImage: isStaged ? "minus.circle" : "plus.circle")
                }
                Divider()
            }
            Button {
                onReveal()
            } label: {
                Label("Reveal in Finder", systemImage: "folder")
            }
        }

        if node.isProtected {
            rowContent
        } else {
            rowContent.draggable(node.url.path)
        }
    }

    private var iconName: String {
        if node.isPackage { return "shippingbox.fill" }
        if node.isDirectory { return "folder.fill" }
        return "doc.fill"
    }
}

private struct CollectorConfirmationSheet: View {
    let nodes: [DiskNode]
    let totalHuman: String
    let isTrashing: Bool
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "trash.circle.fill")
                    .font(.title2)
                    .foregroundStyle(AppTab.vault.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Move \(nodes.count) Item\(nodes.count == 1 ? "" : "s") to Trash?")
                        .font(.title3.weight(.bold))
                    Text("Estimated space to reclaim: \(totalHuman) · Recoverable from macOS Trash")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(nodes) { node in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(node.name)
                                    .font(.callout.weight(.medium))
                                Text(node.url.path)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            Text(node.sizeHuman)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
            .frame(maxHeight: 240)

            Text("Root-owned items in /Library or /Applications will prompt for Touch ID / password via Finder.")
                .font(.caption2)
                .foregroundStyle(.secondary)

            Divider()

            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                    .disabled(isTrashing)
                Button(isTrashing ? "Moving to Trash…" : "Move to Trash", role: .destructive, action: onConfirm)
                    .buttonStyle(.borderedProminent)
                    .tint(AppTab.vault.accent)
                    .disabled(isTrashing || nodes.isEmpty)
            }
        }
        .padding(22)
        .frame(width: 520)
    }
}
