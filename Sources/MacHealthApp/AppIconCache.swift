import AppKit
import Foundation
import UniformTypeIdentifiers

@MainActor
final class AppIconCache {
    static let shared = AppIconCache()

    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 256
    }

    func icon(forFile path: String) -> NSImage {
        let key = "file:\(path)" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        let img = NSWorkspace.shared.icon(forFile: path)
        img.size = NSSize(width: 64, height: 64)
        cache.setObject(img, forKey: key)
        return img
    }

    func icon(forAppName appName: String) -> NSImage {
        let normalized = appName.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = "app:\(normalized.lowercased())" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }

        // 1. Check running applications (handles friendly process names like "Arc Browser", "Google Chrome", "Code")
        let running = NSWorkspace.shared.runningApplications
        let stripped = normalized
            .replacingOccurrences(of: " Helper", with: "")
            .replacingOccurrences(of: " Browser", with: "")
        for app in running {
            guard let localName = app.localizedName else { continue }
            if localName.caseInsensitiveCompare(normalized) == .orderedSame
                || localName.caseInsensitiveCompare(stripped) == .orderedSame
                || (normalized.count >= 4 && localName.localizedCaseInsensitiveContains(stripped))
            {
                if let icon = app.icon {
                    icon.size = NSSize(width: 64, height: 64)
                    cache.setObject(icon, forKey: key)
                    return icon
                }
                if let bundleURL = app.bundleURL {
                    let img = NSWorkspace.shared.icon(forFile: bundleURL.path)
                    img.size = NSSize(width: 64, height: 64)
                    cache.setObject(img, forKey: key)
                    return img
                }
            }
        }

        // 2. Check standard /Applications, /System/Applications, ~/Applications bundles
        let homeApps = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path
        let appRoots = ["/Applications", "/System/Applications", "/System/Applications/Utilities", homeApps]
        let nameCandidates = Array(Set([normalized, stripped]))
        for root in appRoots {
            for candidate in nameCandidates where !candidate.isEmpty {
                let direct = "\(root)/\(candidate).app"
                if FileManager.default.fileExists(atPath: direct) {
                    let img = NSWorkspace.shared.icon(forFile: direct)
                    img.size = NSSize(width: 64, height: 64)
                    cache.setObject(img, forKey: key)
                    return img
                }
            }
        }

        // 3. Fallback generic macOS application icon
        let fallback = NSWorkspace.shared.icon(for: .applicationBundle)
        fallback.size = NSSize(width: 64, height: 64)
        cache.setObject(fallback, forKey: key)
        return fallback
    }
}
