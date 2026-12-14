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
    @State private var hoveredTileID: String?

    private var activeHoveredNode: DiskNode? {
        guard let id = hoveredNodeID else { return nil }
        return findNode(id: id, in: root)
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

                if let hovered = activeHoveredNode, hoveredTileID != nil {
                    floatingTooltip(for: hovered, in: size)
                        .allowsHitTesting(false)
                }
            }
            .onAppear {
                recomputeIfNeeded(size: size, key: layoutKey)
            }
            .onChange(of: layoutKey) { _, newKey in
                recomputeIfNeeded(size: size, key: newKey)
            }
            .onChange(of: root) { _, _ in
                hoveredTileID = nil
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
        let w = max(4, CGFloat(tile.rect.width) - gap)
        let h = max(4, CGFloat(tile.rect.height) - gap)
        let x = CGFloat(tile.rect.x) + gap / 2
        let y = CGFloat(tile.rect.y) + gap / 2
        let baseColor = tile.isOther
            ? TreemapPalette.otherColor(for: scheme)
            : TreemapPalette.color(at: tile.colorIndex)
        let isHovered = (tile.node?.id != nil && tile.node?.id == hoveredNodeID) || hoveredTileID == tile.id
        let isProtected = tile.node?.isProtected ?? false

        let card = ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            baseColor.opacity(isHovered ? 1.0 : 0.94),
                            baseColor.opacity(isHovered ? 0.90 : 0.80),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            isHovered ? Color.white.opacity(0.85) : Color.white.opacity(0.28),
                            lineWidth: isHovered ? 2 : 1
                        )
                )
                .shadow(
                    color: isHovered ? baseColor.opacity(0.35) : Color.black.opacity(0.12),
                    radius: isHovered ? 10 : 4,
                    y: isHovered ? 3 : 1
                )

            if !tile.subTiles.isEmpty {
                // Header + Nested bento sub-tiles inside parent container
                VStack(alignment: .leading, spacing: 0) {
                    if w >= 90 && h >= 44 {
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

                // Render nested sub-tiles strictly in parent coordinates
                ForEach(tile.subTiles) { sub in
                    subTileView(sub, parentOrigin: tile.rect, parentColor: baseColor)
                }
            } else {
                // Single leaf or compact tile
                VStack(alignment: .leading, spacing: 3) {
                    if w >= 85 && h >= 36 {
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
                        if h >= 52 {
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
        .frame(width: w, height: h)
        .scaleEffect(isHovered ? 1.012 : 1.0)
        .animation(.spring(response: 0.24, dampingFraction: 0.8), value: isHovered)
        .position(x: x + w / 2, y: y + h / 2)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onHover { hovering in
            if hovering {
                hoveredTileID = tile.id
                hoveredNodeID = tile.node?.id
            } else if hoveredTileID == tile.id {
                hoveredTileID = nil
                if hoveredNodeID == tile.node?.id {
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
        }

        if let node = tile.node, !node.isProtected, tile.subTiles.isEmpty {
            card.draggable(node.url.path)
        } else {
            card
        }
    }

    @ViewBuilder
    private func subTileView(_ sub: TreemapTile, parentOrigin: TreemapRect, parentColor: Color) -> some View {
        let gap: CGFloat = 4
        let sw = max(4, CGFloat(sub.rect.width) - gap)
        let sh = max(4, CGFloat(sub.rect.height) - gap)
        let relX = CGFloat(sub.rect.x - parentOrigin.x) + gap / 2
        let relY = CGFloat(sub.rect.y - parentOrigin.y) + gap / 2
        let subHovered = sub.node?.id != nil && sub.node?.id == hoveredNodeID

        let innerCard = ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.white.opacity(subHovered ? 0.42 : 0.25))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(
                            subHovered ? Color.white.opacity(0.9) : Color.white.opacity(0.32),
                            lineWidth: subHovered ? 1.5 : 0.8
                        )
                )

            if sw >= 74 && sh >= 28 {
                VStack(alignment: .leading, spacing: 2) {
                    Text(sub.label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(TreemapPalette.darkInk)
                        .lineLimit(1)
                        .truncationMode(.middle)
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
        .offset(x: relX, y: relY)
        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .onHover { hovering in
            if hovering {
                hoveredNodeID = sub.node?.id
                hoveredTileID = sub.id
            } else if hoveredTileID == sub.id {
                hoveredTileID = nil
                if hoveredNodeID == sub.node?.id {
                    hoveredNodeID = nil
                }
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
        }

        if let node = sub.node, !node.isProtected {
            innerCard.draggable(node.url.path)
        } else {
            innerCard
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
                        .foregroundStyle(AppTab.vault.accent)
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
