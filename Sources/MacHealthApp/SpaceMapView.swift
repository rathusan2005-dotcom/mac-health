import AppKit
import MacHealthCore
import SwiftUI

enum SpaceMapVisualizationMode: String, CaseIterable, Identifiable {
    case sunburst
    case treemap

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sunburst: return "Sunburst"
        case .treemap: return "Treemap"
        }
    }
}

struct SpaceMapView: View {
    @Environment(\.colorScheme) private var scheme
    @Bindable var vm: SpaceMapViewModel
    let onAttachAdvisor: (DiskNode) -> Void
    let onAskAdvisor: (DiskNode) -> Void

    @State private var visualizationMode: SpaceMapVisualizationMode = .sunburst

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
                        .foregroundStyle(MacHealthPalette.coral)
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
                        .fill(MacHealthPalette.coral.opacity(0.14))
                )
            }

            if vm.isScanning {
                scanningView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let current = vm.currentNode {
                if visualizationMode == .treemap {
                    treemapCanvas(current: current)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    sunburstSplitCanvas(current: current)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                emptyPromptView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            CollectorBinDockView(
                stagedNodes: vm.stagedNodes,
                stagedTotalHuman: vm.stagedTotalHuman,
                onStagePath: { path in
                    vm.stageByPath(path) == nil
                },
                onUnstage: { url in
                    vm.unstage(url)
                },
                onClear: {
                    vm.clearStaged()
                },
                onReviewTrash: {
                    vm.showCollectorSheet = true
                }
            )
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .sheet(isPresented: $vm.showCollectorSheet) {
            CollectorConfirmationSheet(
                nodes: vm.stagedNodes,
                totalHuman: vm.stagedTotalHuman,
                isTrashing: vm.isTrashing,
                onCancel: { vm.showCollectorSheet = false },
                onConfirm: { Task { await vm.confirmTrashStaged() } }
            )
            .interactiveDismissDisabled(vm.isTrashing)
        }
    }

    private func sunburstSplitCanvas(current: DiskNode) -> some View {
        HStack(alignment: .top, spacing: 18) {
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
            .frame(minWidth: 310, maxWidth: .infinity, maxHeight: .infinity)

            rankedListCard(current: current)
                .frame(minWidth: 330, maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func treemapCanvas(current: DiskNode) -> some View {
        VStack(spacing: 8) {
            TreemapView(
                root: current,
                hoveredNodeID: $vm.hoveredNodeID,
                onSelectFolder: { folder in
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        vm.zoomIn(to: folder)
                    }
                },
                onAttachAdvisor: onAttachAdvisor,
                onQuickAskAdvisor: onAskAdvisor,
                onStageNode: { node in
                    vm.stage(node)
                }
            )

            HStack {
                Text("\(current.name) · \(current.sizeHuman) · \(current.fileCount.formatted()) files")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if vm.canZoomOut {
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            vm.zoomOut()
                        }
                    } label: {
                        Label("Up one level", systemImage: "arrow.uturn.left")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(MacHealthPalette.readableAccent(AppTab.spaceMap.accent, for: scheme))
                }
                Spacer()
                Text("Click block to zoom · Right-click for Advisor · Drag to Collector")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frostedCard(accent: AppTab.spaceMap.accent, padding: 14)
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
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(MacHealthPalette.elevatedSubsurface(for: scheme))
                                .overlay(Capsule().strokeBorder(MacHealthPalette.cardBorder(for: scheme), lineWidth: 1))
                        )
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    vm.startScan()
                } label: {
                    Label(vm.isScanning ? "Scanning…" : "Rescan Scope", systemImage: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(AppTab.spaceMap.accent.opacity(scheme == .dark ? 0.22 : 0.14))
                                .overlay(Capsule().strokeBorder(AppTab.spaceMap.accent.opacity(0.32), lineWidth: 1))
                        )
                }
                .buttonStyle(.plain)
                .disabled(vm.isScanning)
            }

            HStack(spacing: 12) {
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
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(isLast ? AppTab.spaceMap.accent.opacity(0.16) : Color.clear)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                } else {
                    Spacer()
                }

                Spacer(minLength: 8)

                // Sunburst | Treemap segmented pill toggle
                HStack(spacing: 2) {
                    ForEach(SpaceMapVisualizationMode.allCases) { mode in
                        let active = visualizationMode == mode
                        Button {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                                vm.hoveredNodeID = nil
                                visualizationMode = mode
                            }
                        } label: {
                            Text(mode.title)
                                .font(.caption.weight(active ? .semibold : .medium))
                                .foregroundStyle(active ? .primary : .secondary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule()
                                        .fill(active ? MacHealthPalette.pillBarFill(for: scheme) : Color.clear)
                                        .shadow(color: active ? MacHealthPalette.cardShadow(for: scheme) : .clear, radius: 3, y: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(
                    Capsule()
                        .fill(MacHealthPalette.elevatedSubsurface(for: scheme))
                        .overlay(Capsule().strokeBorder(MacHealthPalette.cardBorder(for: scheme), lineWidth: 1))
                )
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
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(isActive ? AppTab.spaceMap.accent.opacity(0.22) : MacHealthPalette.elevatedSubsurface(for: scheme))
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

            Divider().opacity(0.20)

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
            .buttonStyle(SoftPastelButtonStyle(accent: AppTab.spaceMap.accent))
        }
        .frostedCard(accent: AppTab.spaceMap.accent)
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

// MARK: - Isolated Collector Bin Dock 2.0 with Demand-Started Purple-Rose Glow

private struct CollectorBinDockView: View {
    @Environment(\.colorScheme) private var scheme

    let stagedNodes: [DiskNode]
    let stagedTotalHuman: String
    let onStagePath: (String) -> Bool
    let onUnstage: (URL) -> Void
    let onClear: () -> Void
    let onReviewTrash: () -> Void

    @State private var isDropTargeted = false
    @State private var showStagedPopover = false
    @State private var glowSpinAngle: Double = 0
    @State private var addBurstIntensity: Double = 0
    @State private var clearSweepAngle: Double = 0
    @State private var clearBurstIntensity: Double = 0
    @State private var collectorScale: CGFloat = 1.0
    @State private var glowTask: Task<Void, Never>?

    var body: some View {
        let hasStaged = !stagedNodes.isEmpty
        let purpleGlow = Color(red: 0.68, green: 0.50, blue: 0.99)
        let roseGlow = Color(red: 0.96, green: 0.45, blue: 0.78)
        let indigoGlow = Color(red: 0.52, green: 0.65, blue: 0.99)

        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(
                        (isDropTargeted || hasStaged ? roseGlow : AppTab.spaceMap.accent)
                            .opacity(0.20)
                    )
                    .frame(width: 34, height: 34)
                Image(systemName: hasStaged ? "trash.fill" : "trash")
                    .foregroundStyle(isDropTargeted || hasStaged ? roseGlow : AppTab.spaceMap.accent)
            }

            if !hasStaged {
                VStack(alignment: .leading, spacing: 1) {
                    Text(isDropTargeted ? "Drop to stage in Collector" : "Collector")
                        .font(.callout.weight(.semibold))
                    Text("Drag items here to stage · Click + on any folder or file")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 6) {
                    Text(isDropTargeted ? "Release to Stage" : "Drop files to review · 0 items · 0 GB")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(isDropTargeted ? roseGlow : .secondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(
                            style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])
                        )
                        .foregroundStyle(
                            isDropTargeted
                                ? roseGlow.opacity(0.85)
                                : Color.secondary.opacity(0.35)
                        )
                )
            } else {
                Button {
                    showStagedPopover.toggle()
                } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text("Collector · \(stagedNodes.count) item\(stagedNodes.count == 1 ? "" : "s")")
                                    .font(.callout.weight(.semibold))
                                Text(stagedTotalHuman)
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(roseGlow.opacity(0.22)))
                                    .foregroundStyle(MacHealthPalette.readableAccent(AppTab.vault.accent, for: scheme))
                            }
                            Text("Click to inspect · Moves to macOS Trash (recoverable)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        // Mini native file/app icons for up to 5 staged items
                        HStack(spacing: -4) {
                            ForEach(stagedNodes.prefix(5)) { node in
                                Image(nsImage: AppIconCache.shared.icon(forFile: node.url.path))
                                    .resizable()
                                    .interpolation(.high)
                                    .frame(width: 22, height: 22)
                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .strokeBorder(MacHealthPalette.windowBackground(for: scheme), lineWidth: 1)
                                    )
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showStagedPopover, arrowEdge: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Staged for Trash (\(stagedNodes.count))")
                            .font(.headline)
                        Divider()
                        ScrollView {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(stagedNodes) { item in
                                    HStack(spacing: 8) {
                                        Image(nsImage: AppIconCache.shared.icon(forFile: item.url.path))
                                            .resizable()
                                            .interpolation(.high)
                                            .frame(width: 22, height: 22)
                                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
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
                                        ActionIconButton(
                                            systemImage: "xmark.circle.fill",
                                            tooltip: "Remove from Collector",
                                            tint: .secondary
                                        ) {
                                            onUnstage(item.url)
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxHeight: 220)
                    }
                    .padding(14)
                    .frame(width: 400)
                }

                Spacer()

                Button("Clear") {
                    onClear()
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(MacHealthPalette.elevatedSubsurface(for: scheme)))

                Button {
                    onReviewTrash()
                } label: {
                    Label("Review & Trash", systemImage: "trash")
                }
                .buttonStyle(SoftPastelButtonStyle(accent: roseGlow))
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(MacHealthPalette.cardFill(for: scheme))
                .overlay(
                    // Subtle purple-rose bottom ambient wash when staged or drop-targeted
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.clear,
                                    purpleGlow.opacity(hasStaged || isDropTargeted ? (scheme == .dark ? 0.16 : 0.10) : 0.02),
                                    roseGlow.opacity(hasStaged || isDropTargeted ? (scheme == .dark ? 0.20 : 0.12) : 0.02),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                )
        )
        .overlay(
            // Base ambient purple-rose rim when staged / drop-targeted
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: isDropTargeted || hasStaged
                            ? [purpleGlow.opacity(0.70), roseGlow.opacity(0.85), indigoGlow.opacity(0.70)]
                            : [MacHealthPalette.cardBorder(for: scheme), MacHealthPalette.cardBorder(for: scheme)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    lineWidth: isDropTargeted ? 2 : (hasStaged ? 1.5 : 1)
                )
        )
        .overlay(
            // Demand-started spinning purple-rose burst border on item added
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    AngularGradient(
                        colors: [
                            purpleGlow.opacity(0.05),
                            purpleGlow,
                            roseGlow,
                            indigoGlow,
                            purpleGlow.opacity(0.05),
                        ],
                        center: .center,
                        angle: .degrees(glowSpinAngle)
                    ),
                    lineWidth: 2.5
                )
                .opacity(addBurstIntensity)
                .allowsHitTesting(false)
        )
        .overlay(
            // Demand-started counter-clockwise mint-lavender cleanse sweep when cleared/emptied
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    AngularGradient(
                        colors: [
                            MacHealthPalette.mint.opacity(0.05),
                            MacHealthPalette.mint,
                            AppTab.spaceMap.accent,
                            MacHealthPalette.mint.opacity(0.05),
                        ],
                        center: .center,
                        angle: .degrees(clearSweepAngle)
                    ),
                    lineWidth: 2.5
                )
                .opacity(clearBurstIntensity)
                .allowsHitTesting(false)
        )
        .shadow(
            color: (clearBurstIntensity > 0.05
                    ? MacHealthPalette.mint
                    : (isDropTargeted || hasStaged || addBurstIntensity > 0.05 ? roseGlow : Color.clear))
                .opacity(
                    max(
                        clearBurstIntensity * 0.45,
                        max(addBurstIntensity * 0.45, (isDropTargeted || hasStaged) ? (scheme == .dark ? 0.34 : 0.22) : 0)
                    )
                ),
            radius: 16,
            x: 0,
            y: 4
        )
        .scaleEffect(collectorScale)
        .dropDestination(for: String.self) { items, _ in
            var stagedAny = false
            for path in items {
                if onStagePath(path) {
                    stagedAny = true
                }
            }
            return stagedAny
        } isTargeted: { targeted in
            withAnimation(.easeInOut(duration: 0.15)) {
                isDropTargeted = targeted
            }
        }
        .onDisappear {
            glowTask?.cancel()
            glowTask = nil
        }
        .onChange(of: stagedNodes.count) { oldCount, newCount in
            if newCount == 0 {
                showStagedPopover = false
            }

            if newCount > oldCount {
                triggerAddGlowSweep()
            } else if oldCount > 0 && newCount == 0 {
                triggerClearSweep()
            }
        }
    }

    private func triggerAddGlowSweep() {
        glowTask?.cancel()
        clearBurstIntensity = 0.0
        addBurstIntensity = 1.0
        withAnimation(.easeInOut(duration: 0.85)) {
            glowSpinAngle += 360
        }
        withAnimation(.spring(response: 0.24, dampingFraction: 0.58)) {
            collectorScale = 1.014
        }
        glowTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(32))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.82)) {
                addBurstIntensity = 0.0
            }
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                collectorScale = 1.0
            }
        }
    }

    private func triggerClearSweep() {
        glowTask?.cancel()
        addBurstIntensity = 0.0
        clearBurstIntensity = 1.0
        collectorScale = 1.0
        withAnimation(.easeInOut(duration: 0.65)) {
            clearSweepAngle -= 240
        }
        glowTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(32))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.65)) {
                clearBurstIntensity = 0.0
            }
        }
    }
}

private struct SpaceMapItemRow: View {
    @Environment(\.colorScheme) private var scheme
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
        let rowContent = VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 9) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(swatchColor)
                    .frame(width: 9, height: 9)

                Text("\(node.name) · \(node.sizeHuman)")
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)

                if node.isPackage {
                    Text("App")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(MacHealthPalette.elevatedSubsurface(for: scheme)))
                }

                Spacer(minLength: 8)

                HStack(spacing: 4) {
                    if !node.isProtected {
                        ActionIconButton(
                            systemImage: "sparkles",
                            tooltip: "Ask Gemini Advisor",
                            tint: AppTab.spaceMap.accent,
                            action: onAskAdvisor
                        )

                        ActionIconButton(
                            systemImage: "plus.bubble",
                            tooltip: "Attach to Advisor Chat",
                            tint: .secondary,
                            action: onAttachAdvisor
                        )
                    }

                    ActionIconButton(
                        systemImage: "folder",
                        tooltip: "Show in Finder",
                        tint: .secondary,
                        action: onReveal
                    )

                    if node.isProtected {
                        Image(systemName: "lock.shield.fill")
                            .font(.callout)
                            .foregroundStyle(AppTab.vault.accent)
                            .frame(width: 24, height: 24)
                            .contentShape(Circle())
                            .instantTooltip(node.protectionReason ?? "Protected Vault (cannot delete)")
                    } else {
                        ActionIconButton(
                            systemImage: isStaged ? "checkmark.circle.fill" : "plus",
                            tooltip: isStaged ? "Remove from Collector" : "Add to Collector",
                            tint: isStaged ? AppTab.vault.accent : .secondary,
                            iconFont: .callout.weight(.semibold),
                            action: onToggleStage
                        )
                    }
                }
            }

            GeometryReader { barGeo in
                ZStack(alignment: .leading) {
                    Capsule().fill(MacHealthPalette.elevatedSubsurface(for: scheme))
                    Capsule()
                        .fill(swatchColor.opacity(0.88))
                        .frame(width: max(6, barGeo.size.width * sizeRatio))
                }
            }
            .frame(height: 5)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    isHovered
                        ? AppTab.spaceMap.accent.opacity(scheme == .dark ? 0.16 : 0.10)
                        : (isStaged
                           ? AppTab.vault.accent.opacity(scheme == .dark ? 0.12 : 0.08)
                           : MacHealthPalette.elevatedSubsurface(for: scheme))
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
            rowContent.draggable(node.url.path) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(swatchColor)
                        .frame(width: 8, height: 8)
                    Text(node.name)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(node.sizeHuman)
                        .font(.caption2.weight(.medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .frame(maxWidth: 260)
                .background(
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
                )
            }
        }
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
                        HStack(spacing: 10) {
                            Image(nsImage: AppIconCache.shared.icon(forFile: node.url.path))
                                .resizable()
                                .interpolation(.high)
                                .frame(width: 24, height: 24)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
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
