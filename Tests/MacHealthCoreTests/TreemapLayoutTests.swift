import Foundation
import Testing
@testable import MacHealthCore

@Test func treemapLayoutConservesAreaAvoidsOverlapAndGeneratesNestedChildren() throws {
    let bounds = TreemapRect(x: 0, y: 0, width: 900, height: 540)

    let emptyRoot = DiskNode(
        name: "Empty", url: URL(fileURLWithPath: "/tmp/empty", isDirectory: true),
        sizeBytes: 0, isDirectory: true, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 0, children: []
    )
    #expect(TreemapLayout.layout(root: emptyRoot, in: bounds).isEmpty)

    let child1 = DiskNode(
        name: "Xcode.app", url: URL(fileURLWithPath: "/tmp/root/Apps/Xcode.app", isDirectory: true),
        sizeBytes: 50_000, isDirectory: true, isPackage: true,
        isProtected: false, protectionReason: nil, fileCount: 1, children: []
    )
    let child2 = DiskNode(
        name: "Slack.app", url: URL(fileURLWithPath: "/tmp/root/Apps/Slack.app", isDirectory: true),
        sizeBytes: 10_000, isDirectory: true, isPackage: true,
        isProtected: false, protectionReason: nil, fileCount: 1, children: []
    )
    let apps = DiskNode(
        name: "Applications", url: URL(fileURLWithPath: "/tmp/root/Apps", isDirectory: true),
        sizeBytes: 60_000, isDirectory: true, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 2, children: [child1, child2]
    )
    let bigFile = DiskNode(
        name: "BigArchive.zip", url: URL(fileURLWithPath: "/tmp/root/BigArchive.zip"),
        sizeBytes: 25_000, isDirectory: false, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 1, children: []
    )

    // Skewed small items beyond maxTopLevel to test "Other" collapsing + skewed aspect ratios
    var extras: [DiskNode] = []
    for i in 1...6 {
        extras.append(
            DiskNode(
                name: "tiny-\(i).bin", url: URL(fileURLWithPath: "/tmp/root/tiny-\(i).bin"),
                sizeBytes: Int64(200 - i * 10), isDirectory: false, isPackage: false,
                isProtected: false, protectionReason: nil, fileCount: 1, children: []
            )
        )
    }

    let allChildren = [apps, bigFile] + extras
    let totalBytes = allChildren.reduce(Int64(0)) { $0 + $1.sizeBytes }
    let root = DiskNode(
        name: "Root", url: URL(fileURLWithPath: "/tmp/root", isDirectory: true),
        sizeBytes: totalBytes, isDirectory: true, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: allChildren.count, children: allChildren
    )

    let tiles = TreemapLayout.layout(root: root, in: bounds, maxTopLevel: 4, includeNestedChildren: true)
    #expect(tiles.count == 5) // 4 top items + 1 "Other"
    let otherTile = try #require(tiles.first { $0.isOther })
    #expect(otherTile.otherCount == 4)
    #expect(otherTile.sizeBytes == 170 + 160 + 150 + 140)

    // Area conservation & bounds containment
    let summedArea = tiles.reduce(0.0) { $0 + ($1.rect.width * $1.rect.height) }
    #expect(abs(summedArea - (bounds.width * bounds.height)) < 1e-2)

    for tile in tiles {
        #expect(tile.rect.x >= bounds.x - 1e-6)
        #expect(tile.rect.y >= bounds.y - 1e-6)
        #expect(tile.rect.maxX <= bounds.maxX + 1e-6)
        #expect(tile.rect.maxY <= bounds.maxY + 1e-6)
        #expect(tile.rect.width > 0 && tile.rect.height > 0)
    }

    // Non-overlapping pairwise check
    for i in 0..<tiles.count {
        for j in (i + 1)..<tiles.count {
            #expect(!tiles[i].rect.intersects(tiles[j].rect, tolerance: 1e-4))
        }
    }

    // Applications tile is large enough -> has nested sub-tiles strictly inside inset rect
    let appsTile = try #require(tiles.first { $0.label == "Applications" })
    #expect(appsTile.subTiles.count == 2)
    for sub in appsTile.subTiles {
        #expect(sub.rect.x >= appsTile.rect.x + 8 - 1e-4)
        #expect(sub.rect.y >= appsTile.rect.y + 34 - 1e-4)
        #expect(sub.rect.maxX <= appsTile.rect.maxX - 8 + 1e-4)
        #expect(sub.rect.maxY <= appsTile.rect.maxY - 8 + 1e-4)
    }
}

@Test func treemapLayoutHandlesExtremeSkewedSizesWithoutNegativeOrZeroDims() {
    let bounds = TreemapRect(x: 0, y: 0, width: 900, height: 500)
    let giant = DiskNode(
        name: "giant.iso", url: URL(fileURLWithPath: "/tmp/skew/giant.iso"),
        sizeBytes: 99_000_000_000, isDirectory: false, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 1, children: []
    )
    var tiny: [DiskNode] = []
    for i in 1...10 {
        tiny.append(
            DiskNode(
                name: "tiny-\(i).txt", url: URL(fileURLWithPath: "/tmp/skew/tiny-\(i).txt"),
                sizeBytes: 1_024, isDirectory: false, isPackage: false,
                isProtected: false, protectionReason: nil, fileCount: 1, children: []
            )
        )
    }
    let children = [giant] + tiny
    let root = DiskNode(
        name: "Skew", url: URL(fileURLWithPath: "/tmp/skew", isDirectory: true),
        sizeBytes: children.reduce(0) { $0 + $1.sizeBytes }, isDirectory: true, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: children.count, children: children
    )
    let tiles = TreemapLayout.layout(root: root, in: bounds, maxTopLevel: 12, includeNestedChildren: true)
    #expect(tiles.count == 11)
    let summedArea = tiles.reduce(0.0) { $0 + ($1.rect.width * $1.rect.height) }
    #expect(abs(summedArea - bounds.area) < 1e-2)
    for tile in tiles {
        #expect(tile.rect.width > 0 && tile.rect.height > 0)
    }
}
