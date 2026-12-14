import AppKit
import MacHealthCore
import SwiftUI

struct SmartCleanTabView: View {
    @Environment(\.colorScheme) private var scheme
    @Bindable var vm: MacHealthViewModel
    let report: AuditReport
    let onAttachDusty: (DustyItem) -> Void
    let onQuickAskDusty: (DustyItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            tier1BentoHeroRow
            dustyAppsAndDownloadsCard
            tier2ReviewCard
        }
    }

    private var tier1BentoHeroRow: some View {
        let cacheSize = vm.cachePreview?.totalFreed ?? "0 B"
        let cacheCount = vm.cachePreview?.items.count ?? 0
        let snapCount = vm.snapshotPreview?.count ?? report.snapshots.count
        let trashEmpty = report.trashSizeHuman == "0.00 B" || report.trashSizeHuman == "0 B"

        return HStack(spacing: 16) {
            tier1Tile(
                icon: "folder.badge.gearshape",
                title: "Stale Caches",
                metric: cacheCount > 0 ? cacheSize : "Clean",
                subtitle: cacheCount > 0 ? "\(cacheCount) cache group\(cacheCount == 1 ? "" : "s") · System & user temp files" : "All safe application caches are clean",
                buttonTitle: "Preview & Clean",
                accent: AppTab.smartClean.accent,
                disabled: cacheCount == 0 || vm.isApplying
            ) {
                Task { await vm.openCachesSheet() }
            }

            tier1Tile(
                icon: "clock.arrow.trianglehead.counterclockwise.rotate.90",
                title: "APFS Snapshots",
                metric: snapCount > 0 ? "\(snapCount) Local" : "0 Local",
                subtitle: snapCount > 0 ? "Local Time Machine backup states holding space" : "No purgeable local snapshots pending",
                buttonTitle: "Prune",
                accent: AppTab.spaceMap.accent,
                disabled: snapCount == 0 || vm.isApplying
            ) {
                Task { await vm.openSnapshotsSheet() }
            }

            tier1Tile(
                icon: "trash",
                title: "Finder Trash",
                metric: report.trashSizeHuman,
                subtitle: trashEmpty ? "Finder Trash is currently empty" : "Items in Trash across your Mac",
                buttonTitle: "Empty",
                accent: MacHealthPalette.coral,
                disabled: trashEmpty || vm.isApplying
            ) {
                vm.openTrashSheet()
            }
        }
    }

    private func tier1Tile(
        icon: String,
        title: String,
        metric: String,
        subtitle: String,
        buttonTitle: String,
        accent: Color,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(accent.opacity(0.18))
                        .frame(width: 30, height: 30)
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(accent)
                }
                Text(title)
                    .font(.headline)
            }

            Text(metric)
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(minHeight: 30, alignment: .topLeading)

            Button(buttonTitle, action: action)
                .buttonStyle(SoftPastelButtonStyle(accent: accent, fullWidth: true))
                .disabled(disabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frostedCard()
    }

    private var dustyAppsAndDownloadsCard: some View {
        let dusty = vm.dustyReport
        let apps = dusty?.unusedApps ?? []
        let downloads = dusty?.staleDownloads ?? []
        let allItems = apps + downloads
        let selectedItems = allItems.filter { vm.selectedDustyIDs.contains($0.id) }
        let selectedBytes = selectedItems.reduce(Int64(0)) { $0 + $1.sizeBytes }

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Dusty Apps & Stale Downloads")
                        .font(.headline)
                    Text("Untouched apps (\(vm.dustyPreset.appDays)d+ or never opened) & stale ~/Downloads (\(vm.dustyPreset.downloadDays)d+)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 2) {
                    ForEach(DustyAgePreset.allCases) { preset in
                        let active = vm.dustyPreset == preset
                        Button {
                            Task { await vm.setDustyPreset(preset) }
                        } label: {
                            Text(preset.title)
                                .font(.caption.weight(active ? .semibold : .medium))
                                .foregroundStyle(active ? .primary : .secondary)
                                .padding(.horizontal, 10)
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
                .background(Capsule().fill(MacHealthPalette.elevatedSubsurface(for: scheme)))
            }

            Divider().opacity(0.22)

            if allItems.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(AppTab.overview.accent)
                    Text("Nothing dusty found for this threshold — your Applications and Downloads look fresh!")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 12)
            } else {
                VStack(spacing: 8) {
                    ForEach(apps.prefix(12)) { item in
                        dustySculptedRow(item, locationHint: "In /Applications")
                    }
                    ForEach(downloads.prefix(15)) { item in
                        dustySculptedRow(item, locationHint: "In ~/Downloads folder")
                    }
                }
            }

            Divider().opacity(0.22)

            HStack {
                Text(
                    selectedItems.isEmpty
                        ? "\(allItems.count) dusty item\(allItems.count == 1 ? "" : "s") found"
                        : "Selected \(selectedItems.count) item\(selectedItems.count == 1 ? "" : "s") · \(DiskNode.formatBytes(selectedBytes))"
                )
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)

                Spacer()

                Button {
                    vm.openDustySheet()
                } label: {
                    Text("Clean Selected")
                }
                .buttonStyle(SoftPastelButtonStyle(accent: AppTab.smartClean.accent))
                .disabled(selectedItems.isEmpty || vm.isApplying)
            }
        }
        .frostedCard()
    }

    private func dustySculptedRow(_ item: DustyItem, locationHint: String) -> some View {
        DustySculptedRowView(
            item: item,
            locationHint: locationHint,
            isSelected: vm.selectedDustyIDs.contains(item.id),
            onToggle: { vm.toggleDusty(item.id) },
            onAttach: { onAttachDusty(item) },
            onQuickAsk: { onQuickAskDusty(item) }
        )
    }

    private var tier2ReviewCard: some View {
        let orphans = vm.orphanPreview?.items ?? []
        let downloads = report.downloadsLarge

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Orphaned App Support & Large Installers", systemImage: "checklist")
                    .font(.headline)
                    .foregroundStyle(MacHealthPalette.readableAccent(MacHealthPalette.honey, for: scheme))
                Spacer()
                Text("Review before removing")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider().opacity(0.22)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Orphaned App Support (\(orphans.count))")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    if !vm.selectedOrphanTargets.isEmpty {
                        Button("Remove Selected (\(vm.selectedOrphanTargets.count))…") {
                            vm.openOrphansSheet()
                        }
                        .buttonStyle(SoftPastelButtonStyle(accent: MacHealthPalette.honey))
                        .disabled(vm.isApplying)
                    }
                }

                if orphans.isEmpty {
                    Text("No orphaned Application Support folders found.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(orphans) { item in
                        selectableReviewRow(
                            title: item.displayName,
                            sizeText: item.freed,
                            filePath: item.target,
                            isSelected: vm.selectedOrphanTargets.contains(item.displayName),
                            accent: MacHealthPalette.honey
                        ) {
                            vm.toggleOrphan(item.displayName)
                        }
                    }
                }
            }

            Divider().opacity(0.18)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Large Installers in ~/Downloads (\(downloads.count))")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    if !vm.selectedDownloadPaths.isEmpty {
                        Button("Trash Selected (\(vm.selectedDownloadPaths.count))…") {
                            vm.openDownloadsSheet()
                        }
                        .buttonStyle(SoftPastelButtonStyle(accent: MacHealthPalette.coral))
                        .disabled(vm.isApplying)
                    }
                }

                if downloads.isEmpty {
                    Text("No large .dmg / .pkg / archive installers in Downloads.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(downloads) { dl in
                        selectableReviewRow(
                            title: dl.fileName,
                            sizeText: dl.size,
                            filePath: dl.path,
                            isSelected: vm.selectedDownloadPaths.contains(dl.path),
                            accent: MacHealthPalette.coral
                        ) {
                            vm.toggleDownload(dl.path)
                        }
                    }
                }
            }
        }
        .frostedCard()
    }

    private func selectableReviewRow(
        title: String,
        sizeText: String,
        filePath: String,
        isSelected: Bool,
        accent: Color,
        onToggle: @escaping () -> Void
    ) -> some View {
        let icon = AppIconCache.shared.icon(forFile: filePath)

        return HStack(spacing: 10) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 24, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            Text(title)
                .font(.callout.weight(.medium))
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer()

            Text(sizeText)
                .font(.caption2.weight(.semibold).monospacedDigit())
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(MacHealthPalette.elevatedSubsurface(for: scheme)))

            Button(action: onToggle) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(
                            isSelected ? accent : Color.secondary.opacity(0.45),
                            lineWidth: 1.5
                        )
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? accent : Color.primary.opacity(0.001))
                        )
                        .frame(width: 20, height: 20)
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(
                    isSelected
                        ? accent.opacity(scheme == .dark ? 0.14 : 0.08)
                        : MacHealthPalette.elevatedSubsurface(for: scheme)
                )
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggle)
    }
}

private struct DustySculptedRowView: View {
    @Environment(\.colorScheme) private var scheme
    @State private var isCheckboxHovered = false

    let item: DustyItem
    let locationHint: String
    let isSelected: Bool
    let onToggle: () -> Void
    let onAttach: () -> Void
    let onQuickAsk: () -> Void

    var body: some View {
        let isNeverOpened = item.daysSinceUsed == nil
        let ageColor = isNeverOpened ? MacHealthPalette.coral : MacHealthPalette.honey
        let icon = AppIconCache.shared.icon(forFile: item.url.path)

        HStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 34, height: 34)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(item.name)
                            .font(.callout.weight(.semibold))
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Text(item.sizeHuman)
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(MacHealthPalette.elevatedSubsurface(for: scheme)))
                            .fixedSize()

                        Text(item.ageDescription)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(ageColor.opacity(scheme == .dark ? 0.24 : 0.16)))
                            .foregroundStyle(MacHealthPalette.readableAccent(ageColor, for: scheme))
                            .fixedSize()
                    }

                    Text(locationHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onToggle)

            Button {
                InstantTooltipPresenter.shared.hideAll()
                onAttach()
            } label: {
                Image(systemName: "plus.bubble")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(6)
                    .background(Circle().fill(MacHealthPalette.elevatedSubsurface(for: scheme)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .hoverScale(1.08)
            .instantTooltip("Attach to Advisor Chat")

            Button {
                InstantTooltipPresenter.shared.hideAll()
                onQuickAsk()
            } label: {
                Label("Ask Advisor", systemImage: "sparkles")
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(MacHealthPalette.elevatedSubsurface(for: scheme))
                            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
                    )
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .hoverScale(1.04)
            .instantTooltip("Quick Ask Gemini Advisor")

            Button {
                InstantTooltipPresenter.shared.hideAll()
                onToggle()
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(
                            isSelected
                                ? AppTab.smartClean.accent
                                : (isCheckboxHovered ? AppTab.smartClean.accent.opacity(0.75) : Color.secondary.opacity(0.45)),
                            lineWidth: 1.5
                        )
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? AppTab.smartClean.accent : Color.primary.opacity(0.001))
                        )
                        .frame(width: 20, height: 20)
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                isCheckboxHovered = hovering
            }
            .instantTooltip(isSelected ? "Deselect for Cleanup" : "Select for Cleanup")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    isSelected
                        ? AppTab.smartClean.accent.opacity(scheme == .dark ? 0.14 : 0.08)
                        : MacHealthPalette.elevatedSubsurface(for: scheme)
                )
        )
    }
}
