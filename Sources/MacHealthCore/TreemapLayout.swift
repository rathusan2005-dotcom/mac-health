import Foundation

public struct TreemapRect: Sendable, Equatable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var area: Double { width * height }

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public func intersects(_ other: TreemapRect, tolerance: Double = 0) -> Bool {
        let overlapX = min(maxX, other.maxX) - max(x, other.x)
        let overlapY = min(maxY, other.maxY) - max(y, other.y)
        return overlapX > tolerance && overlapY > tolerance
    }
}

public struct TreemapTile: Identifiable, Sendable, Equatable {
    public var id: String {
        if let node { return node.url.standardizedFileURL.path }
        return "other-\(colorIndex)-\(label)"
    }

    public let node: DiskNode?
    public let label: String
    public let sizeBytes: Int64
    public let rect: TreemapRect
    public let colorIndex: Int
    public let isOther: Bool
    public let otherCount: Int
    public let subTiles: [TreemapTile]

    public init(
        node: DiskNode?,
        label: String,
        sizeBytes: Int64,
        rect: TreemapRect,
        colorIndex: Int,
        isOther: Bool,
        otherCount: Int,
        subTiles: [TreemapTile]
    ) {
        self.node = node
        self.label = label
        self.sizeBytes = sizeBytes
        self.rect = rect
        self.colorIndex = colorIndex
        self.isOther = isOther
        self.otherCount = otherCount
        self.subTiles = subTiles
    }
}

public enum TreemapLayout {
    private struct LayoutEntry {
        let node: DiskNode?
        let label: String
        let sizeBytes: Int64
        let colorIndex: Int
        let isOther: Bool
        let otherCount: Int
        var scaledArea: Double
    }

    public static func layout(
        root: DiskNode,
        in bounds: TreemapRect,
        maxTopLevel: Int = 14,
        includeNestedChildren: Bool = true
    ) -> [TreemapTile] {
        guard bounds.width > 1, bounds.height > 1 else { return [] }

        let positive = root.children
            .filter { $0.sizeBytes > 0 }
            .sorted { $0.sizeBytes > $1.sizeBytes }
        guard !positive.isEmpty else { return [] }

        var entries: [LayoutEntry] = []
        let limit = max(1, maxTopLevel)
        let primary = positive.prefix(limit)
        for (idx, child) in primary.enumerated() {
            entries.append(
                LayoutEntry(
                    node: child,
                    label: child.name,
                    sizeBytes: child.sizeBytes,
                    colorIndex: idx,
                    isOther: false,
                    otherCount: 0,
                    scaledArea: 0
                )
            )
        }

        if positive.count > limit {
            let rest = positive.dropFirst(limit)
            let otherBytes = rest.reduce(Int64(0)) { $0 + $1.sizeBytes }
            if otherBytes > 0 {
                entries.append(
                    LayoutEntry(
                        node: nil,
                        label: "\(rest.count) smaller items",
                        sizeBytes: otherBytes,
                        colorIndex: limit,
                        isOther: true,
                        otherCount: rest.count,
                        scaledArea: 0
                    )
                )
            }
        }

        let totalBytes = entries.reduce(Int64(0)) { $0 + $1.sizeBytes }
        guard totalBytes > 0 else { return [] }
        let totalArea = bounds.area
        for idx in entries.indices {
            entries[idx].scaledArea = totalArea * (Double(entries[idx].sizeBytes) / Double(totalBytes))
        }

        // Keep layout items ordered largest-first for optimal squarification
        entries.sort { $0.scaledArea > $1.scaledArea }

        var placed: [(LayoutEntry, TreemapRect)] = []
        squarify(remaining: entries, row: [], rect: bounds, into: &placed)

        return placed.map { entry, rect in
            var nested: [TreemapTile] = []
            if includeNestedChildren,
               let dirNode = entry.node,
               dirNode.isDirectory,
               !dirNode.isPackage,
               !dirNode.children.isEmpty,
               rect.width >= 150,
               rect.height >= 120
            {
                let inset = TreemapRect(
                    x: rect.x + 8,
                    y: rect.y + 34,
                    width: rect.width - 16,
                    height: rect.height - 42
                )
                nested = layout(
                    root: dirNode,
                    in: inset,
                    maxTopLevel: 8,
                    includeNestedChildren: false
                )
            }

            return TreemapTile(
                node: entry.node,
                label: entry.label,
                sizeBytes: entry.sizeBytes,
                rect: rect,
                colorIndex: entry.colorIndex,
                isOther: entry.isOther,
                otherCount: entry.otherCount,
                subTiles: nested
            )
        }
    }

    private static func squarify(
        remaining: [LayoutEntry],
        row: [LayoutEntry],
        rect: TreemapRect,
        into output: inout [(LayoutEntry, TreemapRect)]
    ) {
        guard !remaining.isEmpty else {
            if !row.isEmpty {
                placeRow(row, in: rect, into: &output)
            }
            return
        }

        let next = remaining[0]
        let shortSide = min(rect.width, rect.height)
        guard shortSide > 0 else { return }

        if row.isEmpty || worstAspect(row + [next], shortSide: shortSide) <= worstAspect(row, shortSide: shortSide) {
            squarify(
                remaining: Array(remaining.dropFirst()),
                row: row + [next],
                rect: rect,
                into: &output
            )
        } else {
            let leftoverRect = placeRow(row, in: rect, into: &output)
            squarify(
                remaining: remaining,
                row: [],
                rect: leftoverRect,
                into: &output
            )
        }
    }

    private static func worstAspect(_ row: [LayoutEntry], shortSide: Double) -> Double {
        guard !row.isEmpty, shortSide > 0 else { return .infinity }
        let areas = row.map(\.scaledArea)
        let sum = areas.reduce(0, +)
        guard sum > 0 else { return .infinity }
        let maxA = areas.max() ?? 0
        let minA = max(1e-9, areas.min() ?? 1e-9)
        let w2 = shortSide * shortSide
        let sum2 = sum * sum
        return max((w2 * maxA) / sum2, sum2 / (w2 * minA))
    }

    @discardableResult
    private static func placeRow(
        _ row: [LayoutEntry],
        in rect: TreemapRect,
        into output: inout [(LayoutEntry, TreemapRect)]
    ) -> TreemapRect {
        let rowArea = row.reduce(0.0) { $0 + $1.scaledArea }
        guard rowArea > 0, rect.width > 0, rect.height > 0 else { return rect }

        let horizontalStrip = rect.width >= rect.height // strip sits along left edge (vertical column of tiles)
        if horizontalStrip {
            let stripWidth = min(rect.width, rowArea / rect.height)
            var cursorY = rect.y
            for (idx, item) in row.enumerated() {
                let isLast = idx == row.count - 1
                let h = isLast ? max(0, rect.maxY - cursorY) : min(rect.maxY - cursorY, item.scaledArea / max(1e-9, stripWidth))
                let tileRect = TreemapRect(x: rect.x, y: cursorY, width: stripWidth, height: h)
                output.append((item, tileRect))
                cursorY += h
            }
            return TreemapRect(
                x: rect.x + stripWidth,
                y: rect.y,
                width: max(0, rect.width - stripWidth),
                height: rect.height
            )
        } else {
            let stripHeight = min(rect.height, rowArea / rect.width)
            var cursorX = rect.x
            for (idx, item) in row.enumerated() {
                let isLast = idx == row.count - 1
                let w = isLast ? max(0, rect.maxX - cursorX) : min(rect.maxX - cursorX, item.scaledArea / max(1e-9, stripHeight))
                let tileRect = TreemapRect(x: cursorX, y: rect.y, width: w, height: stripHeight)
                output.append((item, tileRect))
                cursorX += w
            }
            return TreemapRect(
                x: rect.x,
                y: rect.y + stripHeight,
                width: rect.width,
                height: max(0, rect.height - stripHeight)
            )
        }
    }
}
