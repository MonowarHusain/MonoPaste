import AppKit
import SwiftUI

/// Presents the 3-step Apple-style first-launch Onboarding Wizard.
@MainActor
public final class OnboardingWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let viewModel = OnboardingViewModel()

    public func show() {
        viewModel.onFinish = { [weak self] in
            self?.window?.close()
        }

        if let existing = window {
            viewModel.currentStep = 0
            viewModel.startPollingAccessibility()
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let created = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 430),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        created.title = "Welcome to MonoPaste"
        created.center()
        created.isReleasedWhenClosed = false
        created.delegate = self
        created.contentViewController = NSHostingController(rootView: OnboardingView(viewModel: viewModel))

        self.window = created
        NSApp.activate(ignoringOtherApps: true)
        created.makeKeyAndOrderFront(nil)
    }

    public func windowWillClose(_ notification: Notification) {
        viewModel.stopPollingAccessibility()
        AppSettings.shared.hasCompletedOnboarding = true
    }
}
