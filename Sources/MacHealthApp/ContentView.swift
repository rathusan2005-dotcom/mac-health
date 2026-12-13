import MacHealthCore
import SwiftUI

struct ContentView: View {
    @State private var vm = MacHealthViewModel()
    @State private var spaceMapVM = SpaceMapViewModel()
    @State private var advisorVM = AdvisorViewModel()
    @State private var selectedTab: AppTab = .overview
    @Namespace private var tabPillNamespace

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(nsColor: .windowBackgroundColor),
                    selectedTab.ambientTint,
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

                    Divider().opacity(0.2)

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

                                if let report = vm.report {
                                    switch selectedTab {
                                    case .overview:
                                        overviewTab(report: report)
                                    case .smartClean:
                                        smartCleanTab(report: report)
                                    case .vault:
                                        vaultTab(report: report)
                                    case .spaceMap:
                                        EmptyView()
                                    }
                                } else if vm.isScanning {
                                    VStack(spacing: 14) {
                                        ProgressView()
                                            .controlSize(.large)
                                        Text("Running macOS health audit…")
                                            .font(.headline)
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 360)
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
        .frame(minWidth: advisorVM.isOpen ? 1120 : 920, minHeight: 660)
        .task {
            if vm.report == nil {
                await vm.refreshAll()
            }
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
        HStack(alignment: .center, spacing: 16) {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(selectedTab.accent.opacity(0.18))
                        .frame(width: 36, height: 36)
                    Image(systemName: selectedTab.icon)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(selectedTab.accent)
                }
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text("Mac Health")
                            .font(.headline.weight(.bold))
                        Text(APP_VERSION)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.quaternary.opacity(0.6), in: Capsule())
                    }
                    if let date = vm.lastScanDate {
                        Text("Scanned \(date.formatted(date: .omitted, time: .shortened))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Calm, local-first macOS care")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer(minLength: 8)

            // Centered Mole-inspired Top Pastel Pill Bar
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
                                .opacity(isActive ? 1.0 : 0.72)
                            Text(tab.title)
                                .font(.callout.weight(isActive ? .semibold : .medium))
                                .foregroundStyle(isActive ? .primary : .secondary)
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7)
                        .background {
                            if isActive {
                                Capsule()
                                    .fill(tab.accent.opacity(0.18))
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(tab.accent.opacity(0.35), lineWidth: 1)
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
                    .fill(.ultraThinMaterial)
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
            )

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        advisorVM.toggleDrawer()
                    }
                } label: {
                    Label("Advisor", systemImage: "sparkles")
                        .font(.callout.weight(.medium))
                }
                .buttonStyle(.borderedProminent)
                .tint(advisorVM.isOpen ? AppTab.spaceMap.accent : AppTab.spaceMap.accent.opacity(0.75))
                .keyboardShortcut("j", modifiers: .command)
                .help("Toggle Gemini Advisor (⌘J)")

                Button {
                    if selectedTab == .spaceMap {
                        spaceMapVM.startScan()
                    } else {
                        Task { await vm.refreshAll() }
                    }
                } label: {
                    let busy = selectedTab == .spaceMap ? spaceMapVM.isScanning : vm.isScanning
                    Label(busy ? "Scanning…" : "Refresh", systemImage: "arrow.clockwise")
                        .font(.callout.weight(.medium))
                }
                .buttonStyle(.bordered)
                .tint(selectedTab.accent)
                .disabled(selectedTab == .spaceMap ? spaceMapVM.isScanning : vm.isScanning)
            }
        }
    }

    @ViewBuilder
    private func overviewTab(report: AuditReport) -> some View {
        let disk = DiskMetrics.parse(apfsData: report.apfsData)
        let uptime = UptimeMetrics.parse(uptimeRaw: report.uptimeRaw)
        let volumeName = FileManager.default.displayName(atPath: "/")
        let headline = disk.usedRatio > 0.85
            ? "Storage is getting cozy — time for a quick Space Map check."
            : (uptime.recommendRestart ? "Everything looks healthy, though a quick restart would freshen memory." : "Your Mac is looking healthy and happy.")

        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(headline)
                    .font(.title3.weight(.semibold))
                Text(String(format: "%.1f GB available on %@ · %@ reclaimable in safe caches", disk.freeGB, volumeName, vm.cachePreview?.totalFreed ?? "0 B"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 10) {
                Button {
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                        selectedTab = .spaceMap
                    }
                } label: {
                    Label("Explore Space Map", systemImage: "chart.pie.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(AppTab.spaceMap.accent)

                Button {
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                        selectedTab = .smartClean
                    }
                } label: {
                    Label("Smart Clean", systemImage: "sparkles")
                }
                .buttonStyle(.bordered)
                .tint(AppTab.smartClean.accent)

                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        advisorVM.isOpen = true
                    }
                } label: {
                    Label("Ask Gemini", systemImage: "bubble.left.and.sparkles.fill")
                }
                .buttonStyle(.bordered)
                .tint(AppTab.spaceMap.accent)
            }
        }
        .frostedCard(accent: AppTab.overview.accent)

        vitalsRow(report: report)
        topMemoryAppsCard(report: report)
    }

    @ViewBuilder
    private func smartCleanTab(report: AuditReport) -> some View {
        tier1SafeCleanCard(report: report)
        tier2ReviewCard(report: report)
        dustyItemsCard()
    }

    private func dustyItemsCard() -> some View {
        let dusty = vm.dustyReport
        let apps = dusty?.unusedApps ?? []
        let downloads = dusty?.staleDownloads ?? []

        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Label("Dusty Apps & Stale Downloads", systemImage: "clock.arrow.circlepath")
                        .font(.headline)
                        .foregroundStyle(AppTab.spaceMap.accent)
                    Spacer()

                    // Threshold preset pill (30d / 90d / 6m)
                    HStack(spacing: 2) {
                        ForEach(DustyAgePreset.allCases) { preset in
                            let active = vm.dustyPreset == preset
                            Button {
                                Task { await vm.setDustyPreset(preset) }
                            } label: {
                                Text(preset.title)
                                    .font(.caption2.weight(active ? .semibold : .medium))
                                    .foregroundStyle(active ? .primary : .secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(
                                        Capsule().fill(active ? AppTab.spaceMap.accent.opacity(0.22) : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2)
                    .background(Capsule().fill(Color.primary.opacity(0.06)))

                    if !vm.selectedDustyIDs.isEmpty {
                        Button("Trash Selected (\(vm.selectedDustyIDs.count))…") {
                            vm.openDustySheet()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(AppTab.vault.accent)
                        .controlSize(.small)
                        .disabled(vm.isApplying)
                    }
                }

                Divider().opacity(0.35)

                // Unused Apps
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Unused Apps in /Applications (\(apps.count) · \(vm.dustyPreset.appDays)d+ or never opened)")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if !apps.isEmpty {
                            Text(DiskNode.formatBytes(dusty?.totalUnusedAppsBytes ?? 0))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }

                    if apps.isEmpty {
                        Text("No unused apps older than \(vm.dustyPreset.appDays) days.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(apps.prefix(15)) { item in
                            dustyRow(item)
                        }
                    }
                }

                Divider().opacity(0.25)

                // Stale Downloads (no size minimum)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Stale Downloads in ~/Downloads (\(downloads.count) · \(vm.dustyPreset.downloadDays)d+ untouched)")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if !downloads.isEmpty {
                            Text(DiskNode.formatBytes(dusty?.totalStaleDownloadsBytes ?? 0))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }

                    if downloads.isEmpty {
                        Text("No stale items in ~/Downloads older than \(vm.dustyPreset.downloadDays) days.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(downloads.prefix(20)) { item in
                            dustyRow(item)
                        }
                    }
                }
            }
        }
    }

    private func dustyRow(_ item: DustyItem) -> some View {
        HStack(spacing: 8) {
            Toggle(isOn: Binding(
                get: { vm.selectedDustyIDs.contains(item.id) },
                set: { _ in vm.toggleDusty(item.id) }
            )) {
                HStack(spacing: 8) {
                    Text(item.name)
                        .font(.callout)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(item.ageDescription)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                    Spacer()
                    Text(item.sizeHuman)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.checkbox)

            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    advisorVM.attach(item.asDiskNode)
                }
            } label: {
                Image(systemName: "plus.bubble")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Attach to Advisor (ask your own question)")

            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    advisorVM.askAbout(node: item.asDiskNode, report: vm.report, dustyReport: vm.dustyReport)
                }
            } label: {
                Image(systemName: "sparkles")
                    .font(.caption)
                    .foregroundStyle(AppTab.spaceMap.accent)
            }
            .buttonStyle(.plain)
            .help("Quick Ask Gemini Advisor (Detective Mode)")
        }
    }

    @ViewBuilder
    private func vaultTab(report: AuditReport) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AppTab.vault.accent.opacity(0.18))
                    .frame(width: 44, height: 44)
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 21))
                    .foregroundStyle(AppTab.vault.accent)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("Protected Vault")
                    .font(.title3.weight(.bold))
                Text("Hard-locked across both Smart Clean and Space Map. These folders can never be staged or trashed.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .frostedCard(accent: AppTab.vault.accent)

        tier3ProtectedCard(report: report)
    }

    private func vitalsRow(report: AuditReport) -> some View {
        let disk = DiskMetrics.parse(apfsData: report.apfsData)
        let uptime = UptimeMetrics.parse(uptimeRaw: report.uptimeRaw)
        let swap = SwapMetrics.parse(swapUsage: report.swapUsage)

        return HStack(spacing: 14) {
            // Storage Ring Card
            GlassCard {
                HStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .stroke(Color.primary.opacity(0.1), lineWidth: 9)
                        Circle()
                            .trim(from: 0, to: disk.usedRatio)
                            .stroke(
                                disk.usedRatio > 0.85 ? Color.orange : Color.accentColor,
                                style: StrokeStyle(lineWidth: 9, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .animation(.easeOut(duration: 0.6), value: disk.usedRatio)
                        Text("\(Int((disk.usedRatio * 100).rounded()))%")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                    }
                    .frame(width: 64, height: 64)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("APFS Storage")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(String(format: "%.1f GB free", disk.freeGB))
                            .font(.title3.weight(.bold))
                        Text(String(format: "%.1f / %.1f GB used", disk.usedGB, disk.totalGB))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
            }

            // Memory & Swap Card
            GlassCard {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Memory & Swap", systemImage: "memorychip")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text("Swap: \(swap.usedText)")
                        .font(.title3.weight(.bold))
                    Text("Top app: \(report.topMemoryApps.first?.app ?? "—") (\(report.topMemoryApps.first?.ramMb ?? "0 MB"))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Uptime, Battery & Shield Card
            GlassCard {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("System & Shield", systemImage: "shield.checkered")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(report.adobeShield.isProtected ? "Shield OK" : "Check AGM")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                Capsule().fill(report.adobeShield.isProtected ? Color.green.opacity(0.18) : Color.red.opacity(0.2))
                            )
                            .foregroundStyle(report.adobeShield.isProtected ? .green : .red)
                    }
                    Text("Up \(uptime.summary) · Load \(uptime.loadAverage)")
                        .font(.title3.weight(.bold))
                    Text(uptime.recommendRestart ? "Uptime > 14d — restart recommended" : "Battery: \(report.batterySummary)")
                        .font(.caption)
                        .foregroundStyle(uptime.recommendRestart ? .orange : .secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func tier1SafeCleanCard(report: AuditReport) -> some View {
        let cacheSize = vm.cachePreview?.totalFreed ?? "0 B"
        let cacheCount = vm.cachePreview?.items.count ?? 0
        let snapCount = vm.snapshotPreview?.count ?? report.snapshots.count

        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Tier 1 · Safe to Clean", systemImage: "sparkles")
                        .font(.headline)
                        .foregroundStyle(.green)
                    Spacer()
                    Text("Always previews before removing")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Divider().opacity(0.35)

                SafeActionRow(
                    title: "Stale Application Caches",
                    detail: cacheCount > 0 ? "\(cacheCount) cache group(s) · \(cacheSize) reclaimable" : "All safe caches are clean",
                    buttonTitle: "Preview & Clean…",
                    disabled: cacheCount == 0 || vm.isApplying
                ) {
                    Task { await vm.openCachesSheet() }
                }

                SafeActionRow(
                    title: "Local APFS Time Machine Snapshots",
                    detail: snapCount > 0 ? "\(snapCount) local snapshot(s) holding purgeable space" : "No local snapshots pending",
                    buttonTitle: "Preview & Prune…",
                    disabled: snapCount == 0 || vm.isApplying
                ) {
                    Task { await vm.openSnapshotsSheet() }
                }

                SafeActionRow(
                    title: "Finder Trash",
                    detail: "Current Trash size: \(report.trashSizeHuman)",
                    buttonTitle: "Empty Trash…",
                    disabled: report.trashSizeHuman == "0.00 B" || report.trashSizeHuman == "0 B" || vm.isApplying
                ) {
                    vm.openTrashSheet()
                }
            }
        }
    }

    private func tier2ReviewCard(report: AuditReport) -> some View {
        let orphans = vm.orphanPreview?.items ?? []
        let downloads = report.downloadsLarge

        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Tier 2 · Review Before Removing", systemImage: "checklist")
                        .font(.headline)
                        .foregroundStyle(.orange)
                    Spacer()
                }

                Divider().opacity(0.35)

                // Orphaned Application Support
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Orphaned App Support (\(orphans.count))")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if !vm.selectedOrphanTargets.isEmpty {
                            Button("Remove Selected (\(vm.selectedOrphanTargets.count))…") {
                                vm.openOrphansSheet()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(vm.isApplying)
                        }
                    }

                    if orphans.isEmpty {
                        Text("No orphaned Application Support folders found.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(orphans) { item in
                            Toggle(isOn: Binding(
                                get: { vm.selectedOrphanTargets.contains(item.displayName) },
                                set: { _ in vm.toggleOrphan(item.displayName) }
                            )) {
                                HStack {
                                    Text(item.displayName)
                                        .font(.callout)
                                    Spacer()
                                    Text(item.freed)
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .toggleStyle(.checkbox)
                        }
                    }
                }

                Divider().opacity(0.25)

                // Large Downloads
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Large Installers in ~/Downloads (\(downloads.count))")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if !vm.selectedDownloadPaths.isEmpty {
                            Button("Trash Selected (\(vm.selectedDownloadPaths.count))…") {
                                vm.openDownloadsSheet()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(vm.isApplying)
                        }
                    }

                    if downloads.isEmpty {
                        Text("No large .dmg / .pkg / archive installers in Downloads.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(downloads) { dl in
                            Toggle(isOn: Binding(
                                get: { vm.selectedDownloadPaths.contains(dl.path) },
                                set: { _ in vm.toggleDownload(dl.path) }
                            )) {
                                HStack {
                                    Text(dl.fileName)
                                        .font(.callout)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(dl.size)
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .toggleStyle(.checkbox)
                        }
                    }
                }
            }
        }
    }

    private func tier3ProtectedCard(report: AuditReport) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Label("Tier 3 · Protected Vault", systemImage: "lock.shield.fill")
                    .font(.headline)
                    .foregroundStyle(.red)

                Text("Strictly untouchable by any cleanup:")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Divider().opacity(0.35)

                ProtectedRow(icon: "message.fill", title: "iMessage History", subtitle: "~/Library/Messages (iCloud synced)")
                ProtectedRow(icon: "gamecontroller.fill", title: "Game Saves", subtitle: "Minecraft, Terraria, GSE Saves")
                ProtectedRow(icon: "waveform", title: "Voice Memos", subtitle: "Recordings & iCloud Drive")
                ProtectedRow(
                    icon: "checkmark.shield.fill",
                    title: "Adobe Shield",
                    subtitle: report.adobeShield.isProtected ? "DT.BlockAdobe active · AGM off" : "Check AGM status!"
                )
            }
        }
    }

    private func topMemoryAppsCard(report: AuditReport) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Top Memory Consumers", systemImage: "chart.bar.xaxis")
                        .font(.headline)
                    Spacer()
                    Text("iCloud local: \(report.icloud.localSizeHuman)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Divider().opacity(0.35)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(report.topMemoryApps) { proc in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(proc.app)
                                    .font(.callout.weight(.medium))
                                    .lineLimit(1)
                                Text("\(proc.processes) proc · CPU \(proc.cpu)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(proc.ramMb)
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.primary.opacity(0.07)))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.03))
                        )
                    }
                }
            }
        }
    }
}

private struct GlassCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
    }
}

private struct SafeActionRow: View {
    let title: String
    let detail: String
    let buttonTitle: String
    let disabled: Bool
    let action: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(buttonTitle, action: action)
                .buttonStyle(.bordered)
                .disabled(disabled)
        }
    }
}

private struct ProtectedRow: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(.red.opacity(0.85))
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.callout.weight(.medium))
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct StatusBannerView: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text(message)
                .font(.callout.weight(.medium))
            Spacer()
            Button("Dismiss", action: onDismiss)
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.green.opacity(0.12)))
    }
}

private struct ErrorBannerView: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
            Text(message)
                .font(.callout)
            Spacer()
            Button("Dismiss", action: onDismiss)
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.red.opacity(0.12)))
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
