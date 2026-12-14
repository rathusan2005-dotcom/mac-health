import Foundation
import Testing
@testable import MacHealthCore

@Test func pruningTrashedChildRecalculatesAncestorSizesAndPreservesSiblings() {
    let keep = DiskNode(
        name: "keep.bin", url: URL(fileURLWithPath: "/tmp/root/sub/keep.bin"),
        sizeBytes: 300, isDirectory: false, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 1, children: []
    )
    let trash = DiskNode(
        name: "trash.bin", url: URL(fileURLWithPath: "/tmp/root/sub/trash.bin"),
        sizeBytes: 700, isDirectory: false, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 1, children: []
    )
    let sub = DiskNode(
        name: "sub", url: URL(fileURLWithPath: "/tmp/root/sub"),
        sizeBytes: 1000, isDirectory: true, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 2, children: [trash, keep]
    )
    let sibling = DiskNode(
        name: "other.bin", url: URL(fileURLWithPath: "/tmp/root/other.bin"),
        sizeBytes: 500, isDirectory: false, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 1, children: []
    )
    let root = DiskNode(
        name: "root", url: URL(fileURLWithPath: "/tmp/root"),
        sizeBytes: 1500, isDirectory: true, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 3, children: [sub, sibling]
    )

    let updated = DiskTreeMutator.removing(urls: [trash.url], from: root)
    #expect(updated?.sizeBytes == 800)
    #expect(updated?.fileCount == 2)
    #expect(updated?.children.first?.name == "other.bin") // re-sorted descending (500 > 300)
    #expect(updated?.children.last?.sizeBytes == 300)
    #expect(updated?.children.last?.children.count == 1)
}

@Test func pruningDirectoryWorksRegardlessOfHasDirectoryPathFlag() {
    let subDirURL = URL(fileURLWithPath: "/tmp/root/sub", isDirectory: true)
    let nonDirFlaggedURL = URL(fileURLWithPath: "/tmp/root/sub", isDirectory: false)
    let sub = DiskNode(
        name: "sub", url: subDirURL,
        sizeBytes: 1000, isDirectory: true, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 2, children: []
    )
    let root = DiskNode(
        name: "root", url: URL(fileURLWithPath: "/tmp/root", isDirectory: true),
        sizeBytes: 1000, isDirectory: true, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 2, children: [sub]
    )

    let updated = DiskTreeMutator.removing(urls: [nonDirFlaggedURL], from: root)
    #expect(updated?.sizeBytes == 0)
    #expect(updated?.children.isEmpty == true)
}

@Test func shallowDiskNodeEqualityAndMutatorRevisionUpdate() {
    let rev = UUID()
    let child = DiskNode(
        name: "child.bin", url: URL(fileURLWithPath: "/tmp/root/child.bin"),
        sizeBytes: 250, isDirectory: false, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 1, children: []
    )
    let rootA = DiskNode(
        name: "root", url: URL(fileURLWithPath: "/tmp/root"),
        sizeBytes: 250, isDirectory: true, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 1, children: [child],
        revision: rev
    )
    let rootB = DiskNode(
        name: "root", url: URL(fileURLWithPath: "/tmp/root"),
        sizeBytes: 250, isDirectory: true, isPackage: false,
        isProtected: false, protectionReason: nil, fileCount: 1, children: [child],
        revision: rev
    )
    #expect(rootA == rootB)
    #expect(rootA.hashValue == rootB.hashValue)

    let mutated = DiskTreeMutator.removing(urls: [child.url], from: rootA)
    #expect(mutated != rootA)
}
