import MacHealthCore
import SwiftUI

struct OverviewTabView: View {
    @Environment(\.colorScheme) private var scheme
    let report: AuditReport
    let reclaimableCachesText: String
    let onExploreSpaceMap: () -> Void
    let onOpenSmartClean: () -> Void
    let onAskGemini: () -> Void

    var body: some View {
        let disk = DiskMetrics.parse(apfsData: report.apfsData)
        let uptime = UptimeMetrics.parse(uptimeRaw: report.uptimeRaw)
        let swap = SwapMetrics.parse(swapUsage: report.swapUsage)

        VStack(alignment: .leading, spacing: 18) {
            heroStorageCard(disk: disk, uptime: uptime)

            HStack(alignment: .top, spacing: 16) {
                memoryAndSwapCard(swap: swap)
                systemAndShieldCard(uptime: uptime)
            }

            topMemoryAppsStripCard
        }
    }

    private func heroStorageCard(disk: DiskMetrics, uptime: UptimeMetrics) -> some View {
        let volumeName = FileManager.default.displayName(atPath: "/")
        let subtitle: String = {
            if disk.usedRatio > 0.85 {
                return "Storage is getting cozy — time for a quick Space Map check."
            }
            if uptime.recommendRestart {
                return "Everything looks healthy, though a quick restart would freshen memory."
            }
            return "Your Mac is looking healthy and happy"
        }()

        return HStack(spacing: 28) {
            SegmentedPastelDonutRing(usedRatio: disk.usedRatio)
                .frame(width: 134, height: 134)

            VStack(alignment: .leading, spacing: 6) {
                Text(String(format: "%.1f GB Free", disk.freeGB))
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)

                Text(String(format: "of %.0f GB available · APFS · %@ · %@ in safe caches", disk.totalGB, volumeName, reclaimableCachesText))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.primary.opacity(0.85))
                    .padding(.top, 2)

                HStack(spacing: 10) {
                    Button {
                        onExploreSpaceMap()
                    } label: {
                        Label("Explore Space Map", systemImage: "chart.pie.fill")
                    }
                    .buttonStyle(SoftPastelButtonStyle(accent: AppTab.spaceMap.accent))

                    Button {
                        onOpenSmartClean()
                    } label: {
                        Label("Smart Clean", systemImage: "sparkles")
                    }
                    .buttonStyle(SoftPastelButtonStyle(accent: AppTab.smartClean.accent))

                    Button {
                        onAskGemini()
                    } label: {
                        Label("Ask Advisor", systemImage: "wand.and.stars")
                    }
                    .buttonStyle(SoftPastelButtonStyle(accent: AppTab.overview.accent))
                }
                .padding(.top, 8)
            }

            Spacer(minLength: 0)
        }
        .padding(24)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(MacHealthPalette.cardFill(for: scheme))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    MacHealthPalette.mint.opacity(scheme == .dark ? 0.14 : 0.12),
                                    MacHealthPalette.lavender.opacity(scheme == .dark ? 0.13 : 0.11),
                                    MacHealthPalette.sky.opacity(scheme == .dark ? 0.12 : 0.10),
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            MacHealthPalette.topSpecularStroke(for: scheme),
                            MacHealthPalette.cardBorder(for: scheme, accent: AppTab.overview.accent),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: MacHealthPalette.cardShadow(for: scheme), radius: 14, x: 0, y: 5)
    }

    private func memoryAndSwapCard(swap: SwapMetrics) -> some View {
        let totalRAMGB = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
        let totalMemPct = report.topMemoryApps.prefix(8).reduce(0.0) { acc, item in
            let cleaned = item.memPct.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)
            return acc + (Double(cleaned) ?? 0)
        }
        let pressureRatio = min(0.95, max(0.28, totalMemPct / 100.0 + (swap.usedText.hasPrefix("0") ? 0.18 : 0.35)))
        let isOptimal = swap.usedText.hasPrefix("0") || swap.usedText.contains("0.00M")

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Memory & Swap")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(String(format: "%.0f GB Unified", totalRAMGB))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("Swap: \(swap.usedText)")
                    .font(.title2.weight(.bold).monospacedDigit())
                Text(isOptimal ? "· Optimal" : "· Active")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(
                        MacHealthPalette.readableAccent(
                            isOptimal ? AppTab.overview.accent : MacHealthPalette.honey,
                            for: scheme
                        )
                    )
            }

            MemoryWaveformMeter(ratio: pressureRatio)
                .frame(height: 18)

            HStack {
                if let top = report.topMemoryApps.first {
                    Label("\(top.app) (\(top.ramMb))", systemImage: "memorychip")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Text("iCloud local: \(report.icloud.localSizeHuman)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frostedCard()
    }

    private func systemAndShieldCard(uptime: UptimeMetrics) -> some View {
        let shieldOK = report.adobeShield.isProtected

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("System & Adobe Shield")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Label(shieldOK ? "Shield OK" : "Check AGM", systemImage: shieldOK ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        Capsule().fill((shieldOK ? AppTab.overview.accent : MacHealthPalette.coral).opacity(0.18))
                    )
                    .foregroundStyle(
                        MacHealthPalette.readableAccent(
                            shieldOK ? AppTab.overview.accent : MacHealthPalette.coral,
                            for: scheme
                        )
                    )
            }

            Text(shieldOK ? "Active Protection" : "Shield Attention Needed")
                .font(.title2.weight(.bold))

            Text("Up \(uptime.summary) · Load average \(uptime.loadAverage)")
                .font(.callout)
                .foregroundStyle(.secondary)

            HStack {
                Label(
                    uptime.recommendRestart ? "Uptime > 14d · Restart recommended" : "Battery: \(report.batterySummary)",
                    systemImage: uptime.recommendRestart ? "arrow.clockwise.circle" : "battery.75percent"
                )
                .font(.caption)
                .foregroundStyle(
                    uptime.recommendRestart
                        ? MacHealthPalette.readableAccent(MacHealthPalette.honey, for: scheme)
                        : .secondary
                )
                .lineLimit(1)
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frostedCard()
    }

    private var topMemoryAppsStripCard: some View {
        let apps = Array(report.topMemoryApps.prefix(5))
        let maxMB = max(1.0, apps.map { Self.parseRAMMB($0.ramMb) }.max() ?? 1.0)

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Top Memory Apps")
                    .font(.headline)
                Spacer()
                Text("Live process footprint")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: max(1, min(5, apps.count))),
                spacing: 12
            ) {
                ForEach(apps) { proc in
                    let icon = AppIconCache.shared.icon(forAppName: proc.app)
                    let mb = Self.parseRAMMB(proc.ramMb)
                    let ratio = min(1.0, max(0.12, mb / maxMB))

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(nsImage: icon)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: 28, height: 28)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                            VStack(alignment: .leading, spacing: 1) {
                                Text(proc.app)
                                    .font(.callout.weight(.semibold))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Text("\(proc.processes) proc")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }

                        HStack {
                            Text(proc.ramMb)
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(MacHealthPalette.elevatedSubsurface(for: scheme)))
                            Spacer()
                            Text(proc.cpu)
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(MacHealthPalette.elevatedSubsurface(for: scheme))
                                Capsule()
                                    .fill(AppTab.smartClean.accent.opacity(0.75))
                                    .frame(width: max(6, geo.size.width * ratio))
                            }
                        }
                        .frame(height: 4)
                    }
                    .padding(11)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(MacHealthPalette.elevatedSubsurface(for: scheme))
                    )
                }
            }
        }
        .frostedCard()
    }

    private static func parseRAMMB(_ raw: String) -> Double {
        let lower = raw.lowercased()
        let cleaned = lower
            .replacingOccurrences(of: "gb", with: "")
            .replacingOccurrences(of: "mb", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let val = Double(cleaned) ?? 0
        return lower.contains("gb") ? val * 1024.0 : val
    }
}

private struct SegmentedPastelDonutRing: View {
    @Environment(\.colorScheme) private var scheme
    let usedRatio: Double

    var body: some View {
        let clamped = min(max(usedRatio, 0.05), 0.98)
        let weights: [(Double, Color)] = [
            (0.36, MacHealthPalette.mint),
            (0.27, MacHealthPalette.lavender),
            (0.20, MacHealthPalette.sky),
            (0.17, MacHealthPalette.coral),
        ]
        let gap = 0.025

        var arcs: [(start: Double, end: Double, color: Color)] = []
        var cursor = 0.0
        for (w, color) in weights {
            let span = clamped * w
            if span > gap {
                arcs.append((cursor + gap / 2.0, cursor + span - gap / 2.0, color))
            }
            cursor += span
        }

        return ZStack {
            Circle()
                .stroke(MacHealthPalette.elevatedSubsurface(for: scheme), lineWidth: 14)

            ForEach(Array(arcs.enumerated()), id: \.offset) { _, arc in
                Circle()
                    .trim(from: arc.start, to: arc.end)
                    .stroke(arc.color, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }

            VStack(spacing: 3) {
                Image(systemName: "internaldrive")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.secondary)
                Text("APFS Storage")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct MemoryWaveformMeter: View {
    @Environment(\.colorScheme) private var scheme
    let ratio: Double

    private let barHeights: [CGFloat] = [
        0.55, 0.72, 0.64, 0.85, 0.95, 0.78, 0.60, 0.88,
        0.92, 0.70, 0.82, 0.96, 0.74, 0.66, 0.84, 0.90,
        0.68, 0.76, 0.88, 0.72, 0.62, 0.80, 0.70, 0.58,
        0.74, 0.66, 0.54, 0.62, 0.52, 0.48, 0.56, 0.44,
    ]

    var body: some View {
        let activeBars = Int((Double(barHeights.count) * ratio).rounded())

        GeometryReader { geo in
            HStack(alignment: .center, spacing: 3) {
                ForEach(Array(barHeights.enumerated()), id: \.offset) { idx, h in
                    let active = idx < activeBars
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(
                            active
                                ? MacHealthPalette.honey
                                : MacHealthPalette.elevatedSubsurface(for: scheme)
                        )
                        .frame(height: max(5, geo.size.height * h))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct OverviewSkeletonView: View {
    @Environment(\.colorScheme) private var scheme
    @State private var pulse = false

    var body: some View {
        let block = MacHealthPalette.elevatedSubsurface(for: scheme)
        let cardOpacity = pulse ? 0.55 : 0.92

        VStack(alignment: .leading, spacing: 18) {
            // Hero Skeleton
            HStack(spacing: 28) {
                Circle()
                    .stroke(block, lineWidth: 14)
                    .frame(width: 120, height: 120)
                    .padding(6)

                VStack(alignment: .leading, spacing: 12) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(block)
                        .frame(width: 210, height: 32)
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(block)
                        .frame(width: 310, height: 14)
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(block)
                        .frame(width: 240, height: 14)
                    HStack(spacing: 10) {
                        Capsule().fill(block).frame(width: 145, height: 34)
                        Capsule().fill(block).frame(width: 120, height: 34)
                        Capsule().fill(block).frame(width: 120, height: 34)
                    }
                    .padding(.top, 4)
                }
                Spacer(minLength: 0)
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(MacHealthPalette.cardFill(for: scheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(MacHealthPalette.cardBorder(for: scheme), lineWidth: 1)
                    )
            )

            // 2-column Bento Skeleton
            HStack(spacing: 16) {
                ForEach(0..<2, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 12) {
                        RoundedRectangle(cornerRadius: 6).fill(block).frame(width: 130, height: 14)
                        RoundedRectangle(cornerRadius: 8).fill(block).frame(width: 180, height: 24)
                        RoundedRectangle(cornerRadius: 6).fill(block).frame(height: 18)
                        RoundedRectangle(cornerRadius: 6).fill(block).frame(width: 210, height: 12)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frostedCard()
                }
            }

            // Top Apps Skeleton
            VStack(alignment: .leading, spacing: 14) {
                RoundedRectangle(cornerRadius: 6).fill(block).frame(width: 160, height: 16)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 5), spacing: 12) {
                    ForEach(0..<5, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(block)
                            .frame(height: 76)
                    }
                }
            }
            .frostedCard()
        }
        .opacity(cardOpacity)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.95).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}
