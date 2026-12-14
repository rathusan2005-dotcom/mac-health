import AppKit
import MacHealthCore
import SwiftUI

struct TreemapView: View {
    @Environment(\.colorScheme) private var scheme
    let root: DiskNode
    @Binding var hoveredNodeID: URL?
    let onSelectFolder: (DiskNode) -> Void
    let onAttachAdvisor: (DiskNode) -> Void
    let onQuickAskAdvisor: (DiskNode) -> Void
    let onStageNode: (DiskNode) -> Void

    @State private var cachedTiles: [TreemapTile] = []
    @State private var lastLayoutKey: String = ""
    @State private var hoveredParentTile: TreemapTile?
    @State private var hoveredSubTile: TreemapTile?

    private var activeHoveredNode: DiskNode? {
        if let subNode = hoveredSubTile?.node { return subNode }
        if let parentNode = hoveredParentTile?.node { return parentNode }
        guard let id = hoveredNodeID else { return nil }
        for tile in cachedTiles {
            if let node = tile.node, node.id == id {
                return node
            }
            if let subMatch = tile.subTiles.first(where: { $0.node?.id == id })?.node {
                return subMatch
            }
        }
        return root.children.first(where: { $0.id == id })
    }

    private var activeHoveredOther: TreemapTile? {
        if let sub = hoveredSubTile, sub.isOther { return sub }
        if let parent = hoveredParentTile, parent.isOther { return parent }
        return nil
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let layoutKey = "\(root.id.path)-\(root.sizeBytes)-\(root.children.count)-\(Int(size.width))x\(Int(size.height))"

            ZStack(alignment: .topLeading) {
                Color.clear

                ForEach(cachedTiles) { tile in
                    tileView(tile)
                }

                if let hovered = activeHoveredNode {
                    floatingTooltip(for: hovered, in: size)
                        .allowsHitTesting(false)
                        .zIndex(10)
                } else if let other = activeHoveredOther {
                    otherTooltip(for: other, in: size)
                        .allowsHitTesting(false)
                        .zIndex(10)
                }
            }
            .clipped()
            .onAppear {
                recomputeIfNeeded(size: size, key: layoutKey)
            }
            .onChange(of: layoutKey) { _, newKey in
                recomputeIfNeeded(size: size, key: newKey)
            }
            .onChange(of: root) { _, _ in
                hoveredParentTile = nil
                hoveredSubTile = nil
                lastLayoutKey = ""
                recomputeIfNeeded(size: size, key: layoutKey)
            }
        }
        .frame(minHeight: 360)
    }

    private func recomputeIfNeeded(size: CGSize, key: String) {
        guard size.width > 10, size.height > 10 else { return }
        if lastLayoutKey == key && !cachedTiles.isEmpty { return }
        lastLayoutKey = key
        let bounds = TreemapRect(x: 0, y: 0, width: Double(size.width), height: Double(size.height))
        cachedTiles = TreemapLayout.layout(root: root, in: bounds, maxTopLevel: 14, includeNestedChildren: true)
    }

    @ViewBuilder
    private func tileView(_ tile: TreemapTile) -> some View {
        let gap: CGFloat = 5
        let rawW = CGFloat(tile.rect.width) - gap
        let rawH = CGFloat(tile.rect.height) - gap

        if rawW >= 4 && rawH >= 4 {
            let x = CGFloat(tile.rect.x) + gap / 2
            let y = CGFloat(tile.rect.y) + gap / 2
            let baseColor = tile.isOther
                ? TreemapPalette.otherColor(for: scheme)
                : TreemapPalette.color(at: tile.colorIndex)
            let isLeafHover = hoveredSubTile == nil && (hoveredParentTile?.id == tile.id || (tile.node?.id != nil && tile.node?.id == hoveredNodeID))
            let isProtected = tile.node?.isProtected ?? false
            let hasNested = !tile.subTiles.isEmpty

            let baseCard = ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                baseColor.opacity(isLeafHover ? 1.0 : 0.94),
                                baseColor.opacity(isLeafHover ? 0.90 : 0.80),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(
                                isLeafHover ? Color.white.opacity(0.85) : Color.white.opacity(0.28),
                                lineWidth: isLeafHover ? 2 : 1
                            )
                    )
                    .shadow(
                        color: isLeafHover ? baseColor.opacity(0.35) : Color.black.opacity(0.12),
                        radius: isLeafHover ? 10 : 4,
                        y: isLeafHover ? 3 : 1
                    )

                if hasNested {
                    VStack(alignment: .leading, spacing: 0) {
                        if rawW >= 90 && rawH >= 44 {
                            HStack(spacing: 5) {
                                Text("\(tile.label) · \(DiskNode.formatBytes(tile.sizeBytes))")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(TreemapPalette.darkInk)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                if isProtected {
                                    Image(systemName: "lock.fill")
                                        .font(.caption2)
                                        .foregroundStyle(TreemapPalette.darkInk.opacity(0.85))
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10)
                            .padding(.top, 8)
                        }
                        Spacer(minLength: 0)
                    }

                    ForEach(tile.subTiles) { sub in
                        subTileView(sub, parentTile: tile, parentGap: gap)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 3) {
                        if rawW >= 85 && rawH >= 36 {
                            HStack(spacing: 4) {
                                if let node = tile.node, !node.isDirectory {
                                    Image(systemName: "doc.fill")
                                        .font(.caption2)
                                        .foregroundStyle(TreemapPalette.darkInk.opacity(0.75))
                                } else if isProtected {
                                    Image(systemName: "lock.fill")
                                        .font(.caption2)
                                        .foregroundStyle(TreemapPalette.darkInk.opacity(0.85))
                                }
                                Text(tile.label)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(TreemapPalette.darkInk)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            if rawH >= 52 {
                                Text(DiskNode.formatBytes(tile.sizeBytes))
                                    .font(.caption2.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(TreemapPalette.darkInk.opacity(0.78))
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                }
            }
            .frame(width: rawW, height: rawH)
            .scaleEffect(isLeafHover && !hasNested ? 1.012 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.8), value: isLeafHover)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .onHover { hovering in
                if hovering {
                    hoveredParentTile = tile
                    if hoveredSubTile == nil {
                        hoveredNodeID = tile.node?.id
                    }
                } else {
                    if hoveredParentTile?.id == tile.id {
                        hoveredParentTile = nil
                    }
                    if hoveredSubTile == nil && hoveredNodeID == tile.node?.id {
                        hoveredNodeID = nil
                    }
                }
            }
            .onTapGesture {
                if let node = tile.node, node.isDirectory, !node.isPackage, !node.children.isEmpty {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        onSelectFolder(node)
                    }
                }
            }
            .contextMenu {
                if let node = tile.node {
                    nodeContextMenu(node)
                }
            }

            if let node = tile.node, !node.isProtected, !hasNested {
                baseCard
                    .draggable(node.url.path) {
                        compactDragPreview(name: node.name, sizeHuman: node.sizeHuman, color: baseColor)
                    }
                    .padding(.leading, x)
                    .padding(.top, y)
                    .zIndex(isLeafHover ? 2 : 0)
            } else {
                baseCard
                    .padding(.leading, x)
                    .padding(.top, y)
                    .zIndex(isLeafHover ? 2 : 0)
            }
        }
    }

    @ViewBuilder
    private func subTileView(_ sub: TreemapTile, parentTile: TreemapTile, parentGap: CGFloat) -> some View {
        let subGap: CGFloat = 4
        let sw = CGFloat(sub.rect.width) - subGap
        let sh = CGFloat(sub.rect.height) - subGap

        if sw >= 4 && sh >= 4 {
            let relX = max(4, CGFloat(sub.rect.x - parentTile.rect.x) - (parentGap / 2) + (subGap / 2))
            let relY = max(28, CGFloat(sub.rect.y - parentTile.rect.y) - (parentGap / 2) + (subGap / 2))
            let subHovered = hoveredSubTile?.id == sub.id || (sub.node?.id != nil && sub.node?.id == hoveredNodeID)
            let isSubProtected = sub.node?.isProtected ?? false

            let innerCard = ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.white.opacity(subHovered ? 0.44 : 0.26))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(
                                subHovered ? Color.white.opacity(0.92) : Color.white.opacity(0.32),
                                lineWidth: subHovered ? 1.5 : 0.8
                            )
                    )

                if sw >= 74 && sh >= 28 {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 3) {
                            if isSubProtected {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 9))
                                    .foregroundStyle(TreemapPalette.darkInk.opacity(0.85))
                            }
                            Text(sub.label)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(TreemapPalette.darkInk)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        if sh >= 42 {
                            Text(DiskNode.formatBytes(sub.sizeBytes))
                                .font(.system(size: 10, weight: .medium).monospacedDigit())
                                .foregroundStyle(TreemapPalette.darkInk.opacity(0.75))
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 6)
                }
            }
            .frame(width: sw, height: sh)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .onHover { hovering in
                if hovering {
                    hoveredParentTile = parentTile
                    hoveredSubTile = sub
                    hoveredNodeID = sub.node?.id
                } else if hoveredSubTile?.id == sub.id {
                    hoveredSubTile = nil
                    // Restore hover highlight & tooltip seamlessly to parent tile if still inside it
                    hoveredNodeID = hoveredParentTile?.node?.id
                }
            }
            .onTapGesture {
                if let node = sub.node, node.isDirectory, !node.isPackage, !node.children.isEmpty {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        onSelectFolder(node)
                    }
                }
            }
            .contextMenu {
                if let node = sub.node {
                    nodeContextMenu(node)
                }
            }

            if let node = sub.node, !node.isProtected {
                innerCard
                    .draggable(node.url.path) {
                        compactDragPreview(
                            name: node.name,
                            sizeHuman: node.sizeHuman,
                            color: TreemapPalette.color(at: parentTile.colorIndex)
                        )
                    }
                    .padding(.leading, relX)
                    .padding(.top, relY)
                    .zIndex(subHovered ? 3 : 1)
            } else {
                innerCard
                    .padding(.leading, relX)
                    .padding(.top, relY)
                    .zIndex(subHovered ? 3 : 1)
            }
        }
    }

    @ViewBuilder
    private func nodeContextMenu(_ node: DiskNode) -> some View {
        Text("\(node.name) (\(node.sizeHuman))")
        Divider()
        if !node.isProtected {
            Button {
                onAttachAdvisor(node)
            } label: {
                Label("Attach to Advisor", systemImage: "plus.bubble")
            }
            Button {
                onQuickAskAdvisor(node)
            } label: {
                Label("Quick Ask Advisor", systemImage: "sparkles")
            }
            Button {
                onStageNode(node)
            } label: {
                Label("Stage in Collector", systemImage: "plus.circle")
            }
            Divider()
        }
        Button {
            NSWorkspace.shared.activateFileViewerSelecting([node.url])
        } label: {
            Label("Reveal in Finder", systemImage: "folder")
        }
    }

    private func floatingTooltip(for node: DiskNode, in size: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text("\(node.name) · \(node.sizeHuman)")
                    .font(.caption.weight(.bold))
                if node.isProtected {
                    Label("Protected", systemImage: "lock.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(MacHealthPalette.readableAccent(AppTab.vault.accent, for: scheme))
                }
            }
            Text(node.isProtected
                 ? (node.protectionReason ?? "Protected Vault")
                 : (node.isDirectory && !node.isPackage && !node.children.isEmpty
                    ? "Click to explore · Right-click for Advisor · Drag to Collector"
                    : "Right-click for Advisor · Drag to Collector"))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.regularMaterial)
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
                .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        )
        .padding(12)
        .frame(maxWidth: size.width, maxHeight: size.height, alignment: .bottomTrailing)
    }

    private func compactDragPreview(name: String, sizeHuman: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(name)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.middle)
            Text(sizeHuman)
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

    private func otherTooltip(for other: TreemapTile, in size: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(other.otherCount) smaller items · \(DiskNode.formatBytes(other.sizeBytes))")
                .font(.caption.weight(.bold))
            Text("Switch to Sunburst or zoom into larger folders to browse")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.regularMaterial)
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
                .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        )
        .padding(12)
        .frame(maxWidth: size.width, maxHeight: size.height, alignment: .bottomTrailing)
    }
}
