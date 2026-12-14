import MacHealthCore
import SwiftUI

struct ContentView: View {
    @Environment(\.colorScheme) private var scheme
    @State private var vm = MacHealthViewModel()
    @State private var spaceMapVM = SpaceMapViewModel()
    @State private var advisorVM = AdvisorViewModel()
    @State private var selectedTab: AppTab = .overview
    @Namespace private var tabPillNamespace

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    MacHealthPalette.windowBackground(for: scheme),
                    MacHealthPalette.windowBackground(for: scheme),
                    selectedTab.accent.opacity(scheme == .dark ? 0.08 : 0.05),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.35), value: selectedTab)

            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    topHeaderBar
                        .padding(.horizontal, 24)
                        .padding(.top, 18)
                        .padding(.bottom, 14)

                    Divider().opacity(0.15)

                    if selectedTab == .spaceMap {
                        SpaceMapView(
                            vm: spaceMapVM,
                            onAttachAdvisor: { node in
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                    advisorVM.attach(node)
                                }
                            },
                            onAskAdvisor: { node in
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                    advisorVM.askAbout(node: node, report: vm.report, dustyReport: vm.dustyReport)
                                }
                            }
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onAppear {
                            spaceMapVM.startScanIfNeeded()
                        }
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 18) {
                                if let banner = vm.statusBanner {
                                    StatusBannerView(message: banner) {
                                        vm.statusBanner = nil
                                    }
                                }

                                if let err = vm.errorMessage {
                                    ErrorBannerView(message: err) {
                                        vm.errorMessage = nil
                                    }
                                }

                                if vm.isShowingCachedData {
                                    HStack(spacing: 8) {
                                        ProgressView()
                                            .controlSize(.small)
                                        Text("Showing your last scan · Refreshing live macOS vitals in the background…")
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(MacHealthPalette.elevatedSubsurface(for: scheme))
                                    )
                                }

                                if let report = vm.report {
                                    switch selectedTab {
                                    case .overview:
                                        OverviewTabView(
                                            report: report,
                                            reclaimableCachesText: vm.cachePreview?.totalFreed ?? "0 B",
                                            onExploreSpaceMap: {
                                                withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                                                    selectedTab = .spaceMap
                                                }
                                            },
                                            onOpenSmartClean: {
                                                withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                                                    selectedTab = .smartClean
                                                }
                                            },
                                            onAskGemini: {
                                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                                    advisorVM.isOpen = true
                                                }
                                            }
                                        )
                                    case .smartClean:
                                        SmartCleanTabView(
                                            vm: vm,
                                            report: report,
                                            onAttachDusty: { item in
                                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                                    advisorVM.attach(item.asDiskNode)
                                                }
                                            },
                                            onQuickAskDusty: { item in
                                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                                    advisorVM.askAbout(node: item.asDiskNode, report: vm.report, dustyReport: vm.dustyReport)
                                                }
                                            }
                                        )
                                    case .vault:
                                        VaultTabView(report: report)
                                    case .spaceMap:
                                        EmptyView()
                                    }
                                } else if vm.isScanning {
                                    OverviewSkeletonView()
                                }
                            }
                            .padding(24)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if advisorVM.isOpen {
                    AdvisorDrawerView(
                        vm: advisorVM,
                        report: vm.report,
                        dustyReport: vm.dustyReport,
                        onStagePath: { path in
                            spaceMapVM.stageByPath(path)
                        },
                        onCommandSucceeded: {
                            Task { await vm.refreshAll() }
                            if spaceMapVM.rootNode != nil && !spaceMapVM.isScanning {
                                spaceMapVM.startScan()
                            }
                        }
                    )
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        }
        .frame(minWidth: advisorVM.isOpen ? 1200 : 940, minHeight: 680)
        .task {
            await vm.refreshOnLaunchIfNeeded()
        }
        .sheet(item: $vm.activeSheet) { sheet in
            ConfirmationSheet(
                sheet: sheet,
                isApplying: vm.isApplying,
                onCancel: { vm.activeSheet = nil },
                onConfirm: { Task { await vm.confirmActiveSheet() } }
            )
            .interactiveDismissDisabled(vm.isApplying)
        }
    }

    private var topHeaderBar: some View {
        ZStack {
            HStack(alignment: .center) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Mac Health")
                        .font(.title3.weight(.bold))
                        .lineLimit(1)
                    Text(APP_VERSION)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(MacHealthPalette.elevatedSubsurface(for: scheme), in: Capsule())
                        .lineLimit(1)
                }
                .fixedSize()

                Spacer(minLength: 16)

                HStack(spacing: 8) {
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            advisorVM.toggleDrawer()
                        }
                    } label: {
                        Label("Advisor", systemImage: "sparkles")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(
                                advisorVM.isOpen
                                    ? MacHealthPalette.readableAccent(AppTab.spaceMap.accent, for: scheme)
                                    : .primary
                            )
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                Capsule()
                                    .fill(
                                        advisorVM.isOpen
                                            ? AppTab.spaceMap.accent.opacity(scheme == .dark ? 0.24 : 0.16)
                                            : MacHealthPalette.pillBarFill(for: scheme)
                                    )
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(
                                                advisorVM.isOpen
                                                    ? AppTab.spaceMap.accent.opacity(0.45)
                                                    : MacHealthPalette.cardBorder(for: scheme),
                                                lineWidth: 1
                                            )
                                    )
                                    .shadow(color: MacHealthPalette.cardShadow(for: scheme), radius: 6, x: 0, y: 2)
                            )
                    }
                    .buttonStyle(.plain)
                    .hoverScale(1.03)
                    .keyboardShortcut("j", modifiers: .command)
                    .instantTooltip("Toggle Gemini Advisor (⌘J)")

                    let busy = selectedTab == .spaceMap ? spaceMapVM.isScanning : vm.isScanning
                    Button {
                        if selectedTab == .spaceMap {
                            spaceMapVM.startScan()
                        } else {
                            Task { await vm.refreshAll() }
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(busy ? 360 : 0))
                            .animation(
                                busy ? .linear(duration: 1.0).repeatForever(autoreverses: false) : .default,
                                value: busy
                            )
                            .frame(width: 32, height: 32)
                            .background(
                                Circle()
                                    .fill(MacHealthPalette.pillBarFill(for: scheme))
                                    .overlay(Circle().strokeBorder(MacHealthPalette.cardBorder(for: scheme), lineWidth: 1))
                                    .shadow(color: MacHealthPalette.cardShadow(for: scheme), radius: 5, x: 0, y: 2)
                            )
                    }
                    .buttonStyle(.plain)
                    .hoverScale(1.06)
                    .disabled(busy)
                    .instantTooltip(selectedTab == .spaceMap ? "Rescan Space Map" : "Refresh Health Audit")
                }
            }

            // Geometrically dead-center Floating Top Pastel Pill Bar
            HStack(spacing: 4) {
                ForEach(AppTab.allCases) { tab in
                    let isActive = selectedTab == tab
                    Button {
                        withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                            selectedTab = tab
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(tab.accent)
                                .frame(width: 7, height: 7)
                                .opacity(isActive ? 1.0 : 0.78)
                            Text(tab.title)
                                .font(.callout.weight(isActive ? .semibold : .medium))
                                .foregroundStyle(isActive ? .primary : .secondary)
                                .lineLimit(1)
                        }
                        .fixedSize()
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background {
                            if isActive {
                                Capsule()
                                    .fill(tab.accent.opacity(scheme == .dark ? 0.22 : 0.16))
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(tab.accent.opacity(0.36), lineWidth: 1)
                                    )
                                    .matchedGeometryEffect(id: "activeTabPill", in: tabPillNamespace)
                            }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(
                Capsule()
                    .fill(MacHealthPalette.pillBarFill(for: scheme))
                    .overlay(
                        Capsule()
                            .strokeBorder(MacHealthPalette.cardBorder(for: scheme), lineWidth: 1)
                    )
                    .shadow(color: MacHealthPalette.cardShadow(for: scheme), radius: 8, x: 0, y: 2)
            )
        }
    }
}

private struct StatusBannerView: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(AppTab.overview.accent)
            Text(message)
                .font(.callout.weight(.medium))
            Spacer()
            Button("Dismiss", action: onDismiss)
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AppTab.overview.accent.opacity(0.14)))
    }
}

private struct ErrorBannerView: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(MacHealthPalette.coral)
            Text(message)
                .font(.callout)
            Spacer()
            Button("Dismiss", action: onDismiss)
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MacHealthPalette.coral.opacity(0.14)))
    }
}

private struct ConfirmationSheet: View {
    let sheet: CleanupActionSheet
    let isApplying: Bool
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.title3.weight(.bold))

            Text(subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        HStack {
                            Text(row.0)
                                .font(.callout)
                                .lineLimit(1)
                            Spacer()
                            Text(row.1)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
            .frame(maxHeight: 220)

            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                    .disabled(isApplying)
                Button(isApplying ? "Cleaning…" : confirmLabel, role: .destructive, action: onConfirm)
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(isApplying)
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    private var title: String {
        switch sheet {
        case .caches(let res): return "Clean Caches (\(res.totalFreed ?? "0 B"))"
        case .snapshots(let res): return "Prune \(res.count) APFS Snapshot(s)"
        case .trash(let size): return "Empty Finder Trash (\(size))"
        case .orphans(let items): return "Remove \(items.count) Orphaned Folder(s)"
        case .downloads(let items): return "Move \(items.count) Installer(s) to Trash"
        case .dusty(let items): return "Move \(items.count) Dusty Item(s) to Trash"
        }
    }

    private var subtitle: String {
        switch sheet {
        case .caches: return "These temporary caches will be safely purged:"
        case .snapshots: return "These local Time Machine snapshots will be pruned to release purgeable space:"
        case .trash: return "Finder will permanently empty everything currently in Trash."
        case .orphans: return "These selected Application Support leftovers will be removed:"
        case .downloads: return "These selected installers in ~/Downloads will be moved to Trash:"
        case .dusty: return "These unused apps or stale downloads will be moved to macOS Trash (admin apps will prompt for Touch ID via Finder):"
        }
    }

    private var confirmLabel: String {
        switch sheet {
        case .caches: return "Clean Caches"
        case .snapshots: return "Prune Snapshots"
        case .trash: return "Empty Trash"
        case .orphans: return "Remove Selected"
        case .downloads: return "Move to Trash"
        case .dusty: return "Move to Trash"
        }
    }

    private var rows: [(String, String)] {
        switch sheet {
        case .caches(let res): return res.items.map { ($0.displayName, $0.freed) }
        case .snapshots(let res): return res.items.map { ($0.snapshot, "Local snapshot") }
        case .trash(let size): return [("~/.Trash", size)]
        case .orphans(let items): return items.map { ($0.displayName, $0.freed) }
        case .downloads(let items): return items.map { ($0.fileName, $0.size) }
        case .dusty(let items): return items.map { ($0.name, "\($0.sizeHuman) · \($0.ageDescription)") }
        }
    }
}
