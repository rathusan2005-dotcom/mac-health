import AppKit
import SwiftUI

final class MacHealthAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct MacHealthApp: App {
    @NSApplicationDelegateAdaptor(MacHealthAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup("Mac Health") {
            ContentView()
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 980, height: 720)
    }
}
