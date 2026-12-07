import AppKit
import Combine
import Foundation

/// Owns the macOS `NSStatusItem` and native menu bar actions.
@MainActor
public final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private let monitor: ClipboardMonitor
    private let storage: StorageEngine
    private let hudController: HUDPanelController
    private let settingsController: SettingsWindowController

    private var pauseMenuItem: NSMenuItem?
    private var cancellables = Set<AnyCancellable>()

    public init(
        monitor: ClipboardMonitor = .shared,
        storage: StorageEngine = .shared,
        hudController: HUDPanelController,
        settingsController: SettingsWindowController
    ) {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.monitor = monitor
        self.storage = storage
        self.hudController = hudController
        self.settingsController = settingsController
        super.init()

        configureStatusItem()
        observeMonitorState()
    }

    private func configureStatusItem() {
        updateIcon(isPaused: monitor.isPaused)

        let menu = NSMenu()

        let openItem = NSMenuItem(
            title: "Open MonoPaste",
            action: #selector(openHUDAction),
            keyEquivalent: "v"
        )
        openItem.keyEquivalentModifierMask = [.option]
        openItem.target = self
        menu.addItem(openItem)

        let pauseItem = NSMenuItem(
            title: monitor.isPaused ? "Resume Monitoring" : "Pause Monitoring",
            action: #selector(togglePauseAction),
            keyEquivalent: ""
        )
        pauseItem.target = self
        menu.addItem(pauseItem)
        self.pauseMenuItem = pauseItem

        menu.addItem(.separator())

        let clearItem = NSMenuItem(
            title: "Clear Unpinned History",
            action: #selector(clearUnpinnedAction),
            keyEquivalent: ""
        )
        clearItem.target = self
        menu.addItem(clearItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(
            title: "Settings…",
            action: #selector(openSettingsAction),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        let privacyItem = NSMenuItem(
            title: "Privacy & Trust Info",
            action: #selector(openPrivacyAction),
            keyEquivalent: ""
        )
        privacyItem.target = self
        menu.addItem(privacyItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit MonoPaste",
            action: #selector(quitAction),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private func observeMonitorState() {
        monitor.$isPaused
            .receive(on: RunLoop.main)
            .sink { [weak self] paused in
                self?.updateIcon(isPaused: paused)
                self?.pauseMenuItem?.title = paused ? "Resume Monitoring" : "Pause Monitoring"
            }
            .store(in: &cancellables)
    }

    private func updateIcon(isPaused: Bool) {
        guard let button = statusItem.button else { return }
        let symbolName = isPaused ? "pause.circle" : "doc.on.clipboard"
        let image = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: isPaused ? "MonoPaste (Paused)" : "MonoPaste"
        )
        image?.isTemplate = true
        button.image = image
        button.toolTip = isPaused ? "MonoPaste — Monitoring Paused" : "MonoPaste — Option+V"
    }

    @objc private func openHUDAction() {
        hudController.toggle()
    }

    @objc private func togglePauseAction() {
        monitor.togglePause()
    }

    @objc private func clearUnpinnedAction() {
        storage.clearUnpinned()
    }

    @objc private func openSettingsAction() {
        settingsController.show(tab: .general)
    }

    @objc private func openPrivacyAction() {
        settingsController.show(tab: .privacy)
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }
}
