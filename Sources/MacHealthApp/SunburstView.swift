import MacHealthCore
import SwiftUI

private struct SunburstSegment: Identifiable {
    let id: String
    let node: DiskNode?
    let startAngle: Double   // radians, 0 at top (-pi/2 in standard coords)
    let endAngle: Double
    let depth: Int           // 0 = inner ring, 1 = middle ring, 2 = outer ring
    let color: Color
    let isOther: Bool
    let otherBytes: Int64
    let otherCount: Int
}

struct SunburstView: View {
    @Environment(\.colorScheme) private var scheme
    let root: DiskNode
    let canZoomOut: Bool
    @Binding var hoveredNodeID: URL?
    let onSelectFolder: (DiskNode) -> Void
    let onZoomOut: () -> Void
    let onAttachAdvisor: (DiskNode) -> Void
    let onQuickAskAdvisor: (DiskNode) -> Void
    let onStageNode: (DiskNode) -> Void

    @State private var segments: [SunburstSegment] = []
    @State private var hoveredSegmentID: String?
    @State private var hoveredCenter = false

    private let maxDepth = 3
    private let minAngleRadians = 2.5 * (.pi / 180.0)

    private var activeHoveredNode: DiskNode? {
        guard let id = hoveredNodeID else { return nil }
        return findNode(id: id, in: root)
    }

    private var activeHoveredOther: SunburstSegment? {
        guard let segID = hoveredSegmentID else { return nil }
        return segments.first { $0.id == segID && $0.isOther }
    }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let outerRadius = max(60, side * 0.47)
            let innerHubRadius = outerRadius * 0.36
            let ringThickness = (outerRadius - innerHubRadius) / CGFloat(maxDepth)

            ZStack {
                Canvas { context, _ in
                    // Subtle backdrop guide ring
                    let guideRect = CGRect(
                        x: center.x - outerRadius,
                        y: center.y - outerRadius,
                        width: outerRadius * 2,
                        height: outerRadius * 2
                    )
                    context.stroke(
                        Path(ellipseIn: guideRect),
                        with: .color(Color.primary.opacity(0.05)),
                        lineWidth: 1
                    )

                    for seg in segments {
                        let rInner = innerHubRadius + CGFloat(seg.depth) * ringThickness + 2
                        let rOuter = innerHubRadius + CGFloat(seg.depth + 1) * ringThickness - 2
                        let isHighlighted = (seg.node?.id != nil && seg.node?.id == hoveredNodeID)
                            || (seg.isOther && seg.id == hoveredSegmentID)

                        let path = arcPath(
                            center: center,
                            innerRadius: rInner,
                            outerRadius: isHighlighted ? rOuter + 3 : rOuter,
                            startAngle: seg.startAngle,
                            endAngle: seg.endAngle
                        )

                        let fillOpacity: Double = {
                            if hoveredNodeID == nil && hoveredSegmentID == nil {
                                return 1.0
                            }
                            return isHighlighted ? 1.0 : 0.42
                        }()

                        context.fill(path, with: .color(seg.color.opacity(fillOpacity)))
                        context.stroke(
                            path,
                            with: .color(MacHealthPalette.windowBackground(for: scheme).opacity(0.75)),
                            lineWidth: 1.4
                        )
                    }
                }
                .shadow(
                    color: AppTab.spaceMap.accent.opacity(scheme == .dark ? 0.24 : 0.08),
                    radius: 18
                )
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location):
                        updateHover(
                            at: location,
                            center: center,
                            innerHubRadius: innerHubRadius,
                            ringThickness: ringThickness
                        )
                    case .ended:
                        hoveredNodeID = nil
                        hoveredSegmentID = nil
                        hoveredCenter = false
                    }
                }
                .gesture(
                    SpatialTapGesture().onEnded { value in
                        handleTap(
                            at: value.location,
                            center: center,
                            innerHubRadius: innerHubRadius,
                            ringThickness: ringThickness
                        )
                    }
                )
                .contextMenu {
                    if let target = activeHoveredNode {
                        Text("\(target.name) (\(target.sizeHuman))")
                        Divider()
                        if !target.isProtected {
                            Button {
                                onAttachAdvisor(target)
                            } label: {
                                Label("Attach to Advisor", systemImage: "plus.bubble")
                            }
                            Button {
                                onQuickAskAdvisor(target)
                            } label: {
                                Label("Quick Ask Advisor", systemImage: "sparkles")
                            }
                            Button {
                                onStageNode(target)
                            } label: {
                                Label("Stage in Collector", systemImage: "plus.circle")
                            }
                            Divider()
                        }
                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting([target.url])
                        } label: {
                            Label("Reveal in Finder", systemImage: "folder")
                        }
                    }
                }

                // Center Hub
                VStack(spacing: 3) {
                    if let other = activeHoveredOther {
                        Text("\(other.otherCount) smaller items")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Text(DiskNode.formatBytes(other.otherBytes))
                            .font(.title3.weight(.bold).monospacedDigit())
                    } else if let hovered = activeHoveredNode {
                        Text(hovered.name)
                            .font(.caption.weight(.semibold))
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                        Text(hovered.sizeHuman)
                            .font(.title3.weight(.bold).monospacedDigit())
                        if hovered.isProtected {
                            Label("Protected", systemImage: "lock.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppTab.vault.accent)
                        } else if hovered.isDirectory && !hovered.isPackage && !hovered.children.isEmpty {
                            Text("Click to open")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Image(systemName: "internaldrive.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(root.sizeHuman)
                            .font(.title2.weight(.bold).monospacedDigit())
                        Text(root.name)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                        if canZoomOut {
                            Label("Up", systemImage: "arrow.uturn.left")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppTab.spaceMap.accent)
                                .padding(.top, 2)
                        }
                    }
                }
                .padding(12)
                .frame(width: innerHubRadius * 1.85, height: innerHubRadius * 1.85)
                .background(
                    Circle()
                        .fill(.ultraThinMaterial)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    hoveredCenter && canZoomOut
                                        ? AppTab.spaceMap.accent.opacity(0.6)
                                        : Color.primary.opacity(0.08),
                                    lineWidth: hoveredCenter && canZoomOut ? 2 : 1
                                )
                        )
                )
                .allowsHitTesting(false)
            }
        }
        .frame(minHeight: 340)
        .onAppear {
            segments = buildSegments(from: root)
        }
        .onChange(of: root) { _, newRoot in
            segments = buildSegments(from: newRoot)
            hoveredSegmentID = nil
            hoveredCenter = false
        }
    }

    private func updateHover(
        at point: CGPoint,
        center: CGPoint,
        innerHubRadius: CGFloat,
        ringThickness: CGFloat
    ) {
        let hit = hitTest(point: point, center: center, innerHubRadius: innerHubRadius, ringThickness: ringThickness)
        switch hit {
        case .center:
            hoveredCenter = true
            hoveredNodeID = nil
            hoveredSegmentID = nil
        case .segment(let seg):
            hoveredCenter = false
            hoveredSegmentID = seg.id
            hoveredNodeID = seg.node?.id
        case .none:
            hoveredCenter = false
            hoveredNodeID = nil
            hoveredSegmentID = nil
        }
    }

    private func handleTap(
        at point: CGPoint,
        center: CGPoint,
        innerHubRadius: CGFloat,
        ringThickness: CGFloat
    ) {
        let hit = hitTest(point: point, center: center, innerHubRadius: innerHubRadius, ringThickness: ringThickness)
        switch hit {
        case .center:
            if canZoomOut {
                hoveredSegmentID = nil
                hoveredCenter = false
                onZoomOut()
            }
        case .segment(let seg):
            if let node = seg.node, node.isDirectory, !node.isPackage, !node.children.isEmpty {
                hoveredSegmentID = nil
                hoveredCenter = false
                onSelectFolder(node)
            }
        case .none:
            break
        }
    }

    private enum HitResult {
        case center
        case segment(SunburstSegment)
        case none
    }

    private func hitTest(
        point: CGPoint,
        center: CGPoint,
        innerHubRadius: CGFloat,
        ringThickness: CGFloat
    ) -> HitResult {
        let dx = point.x - center.x
        let dy = point.y - center.y
        let radius = hypot(dx, dy)

        if radius <= innerHubRadius {
            return .center
        }

        let depth = Int((radius - innerHubRadius) / ringThickness)
        guard depth >= 0, depth < maxDepth else { return .none }

        // Angle measured clockwise from 12 o'clock in [0, 2*pi)
        var angle = atan2(dy, dx) + (.pi / 2.0)
        if angle < 0 { angle += 2.0 * .pi }

        if let match = segments.first(where: {
            $0.depth == depth && angle >= $0.startAngle && angle <= $0.endAngle
        }) {
            return .segment(match)
        }
        return .none
    }

    private func arcPath(
        center: CGPoint,
        innerRadius: CGFloat,
        outerRadius: CGFloat,
        startAngle: Double,
        endAngle: Double
    ) -> Path {
        let gap = min(0.008, (endAngle - startAngle) * 0.15)
        let s = Angle(radians: startAngle - .pi / 2.0 + gap / 2.0)
        let e = Angle(radians: endAngle - .pi / 2.0 - gap / 2.0)
        var path = Path()
        path.addArc(center: center, radius: outerRadius, startAngle: s, endAngle: e, clockwise: false)
        path.addArc(center: center, radius: innerRadius, startAngle: e, endAngle: s, clockwise: true)
        path.closeSubpath()
        return path
    }

    private func buildSegments(from root: DiskNode) -> [SunburstSegment] {
        guard root.sizeBytes > 0 else { return [] }
        var output: [SunburstSegment] = []
        appendChildren(
            of: root,
            startAngle: 0,
            endAngle: 2.0 * .pi,
            depth: 0,
            inheritedColorIndex: nil,
            into: &output
        )
        return output
    }

    private func appendChildren(
        of parent: DiskNode,
        startAngle: Double,
        endAngle: Double,
        depth: Int,
        inheritedColorIndex: Int?,
        into output: inout [SunburstSegment]
    ) {
        guard depth < maxDepth, !parent.children.isEmpty else { return }
        let totalSpan = endAngle - startAngle
        let totalBytes = Double(max(1, parent.children.reduce(Int64(0)) { $0 + $1.sizeBytes }))

        var cursor = startAngle
        var otherBytes: Int64 = 0
        var otherCount = 0

        for (idx, child) in parent.children.enumerated() {
            guard child.sizeBytes > 0 else { continue }
            let span = totalSpan * (Double(child.sizeBytes) / totalBytes)
            if span < minAngleRadians {
                otherBytes += child.sizeBytes
                otherCount += 1
                continue
            }

            let colorIdx = inheritedColorIndex ?? idx
            let color = SunburstPalette.color(at: colorIdx, depth: depth)
            let segEnd = min(endAngle, cursor + span)

            output.append(
                SunburstSegment(
                    id: "\(depth)-\(child.url.path)",
                    node: child,
                    startAngle: cursor,
                    endAngle: segEnd,
                    depth: depth,
                    color: color,
                    isOther: false,
                    otherBytes: 0,
                    otherCount: 0
                )
            )

            if child.isDirectory && !child.isPackage && !child.children.isEmpty {
                appendChildren(
                    of: child,
                    startAngle: cursor,
                    endAngle: segEnd,
                    depth: depth + 1,
                    inheritedColorIndex: colorIdx,
                    into: &output
                )
            }
            cursor = segEnd
        }

        if otherBytes > 0, (endAngle - cursor) > 0.004 {
            output.append(
                SunburstSegment(
                    id: "other-\(depth)-\(parent.url.path)",
                    node: nil,
                    startAngle: cursor,
                    endAngle: endAngle,
                    depth: depth,
                    color: SunburstPalette.otherSlice,
                    isOther: true,
                    otherBytes: otherBytes,
                    otherCount: otherCount
                )
            )
        }
    }

    private func findNode(id: URL, in node: DiskNode) -> DiskNode? {
        if node.id == id { return node }
        for child in node.children {
            if let found = findNode(id: id, in: child) {
                return found
            }
        }
        return nil
    }
}
