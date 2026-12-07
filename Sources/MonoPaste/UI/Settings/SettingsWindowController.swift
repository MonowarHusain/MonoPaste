import AppKit
import SwiftUI

/// Manages a single native macOS Settings window for the menu-bar-only app.
@MainActor
public final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?

    public func show(tab: SettingsTab = .general) {
        if let existing = window {
            existing.contentViewController = NSHostingController(rootView: SettingsView(initialTab: tab))
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let created = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 580, height: 455),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        created.title = "MonoPaste Settings"
        created.center()
        created.isReleasedWhenClosed = false
        created.delegate = self
        created.contentViewController = NSHostingController(rootView: SettingsView(initialTab: tab))

        self.window = created
        NSApp.activate(ignoringOtherApps: true)
        created.makeKeyAndOrderFront(nil)
    }
}
