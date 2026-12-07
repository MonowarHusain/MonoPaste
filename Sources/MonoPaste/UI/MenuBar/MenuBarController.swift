import AppKit
import Combine
import Foundation

/// Owns the macOS `NSStatusItem` and native menu bar actions.
@MainActor
public final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private let monitor: ClipboardMonitor
    private let storage: StorageEngine
    private let stackManager: PasteStackManager
    private let hudController: HUDPanelController
    private let settingsController: SettingsWindowController
    private let onboardingController: OnboardingWindowController

    private var pauseMenuItem: NSMenuItem?
    private var stackMenuItem: NSMenuItem?
    private var cancellables = Set<AnyCancellable>()

    public init(
        monitor: ClipboardMonitor = .shared,
        storage: StorageEngine = .shared,
        stackManager: PasteStackManager = .shared,
        hudController: HUDPanelController,
        settingsController: SettingsWindowController,
        onboardingController: OnboardingWindowController
    ) {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.monitor = monitor
        self.storage = storage
        self.stackManager = stackManager
        self.hudController = hudController
        self.settingsController = settingsController
        self.onboardingController = onboardingController
        super.init()

        configureStatusItem()
        observeState()
    }

    private func configureStatusItem() {
        updateIcon(isPaused: monitor.isPaused, stackActive: stackManager.isStackModeActive, stackCount: stackManager.queue.count)

        let menu = NSMenu()

        let openItem = NSMenuItem(
            title: "Open MonoPaste",
            action: #selector(openHUDAction),
            keyEquivalent: "v"
        )
        openItem.keyEquivalentModifierMask = [.option]
        openItem.target = self
        menu.addItem(openItem)

        let stackItem = NSMenuItem(
            title: "Start Paste Stack Mode",
            action: #selector(toggleStackModeAction),
            keyEquivalent: "V"
        )
        stackItem.keyEquivalentModifierMask = [.option, .shift]
        stackItem.target = self
        menu.addItem(stackItem)
        self.stackMenuItem = stackItem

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

        let welcomeItem = NSMenuItem(
            title: "Welcome Guide…",
            action: #selector(openWelcomeGuideAction),
            keyEquivalent: ""
        )
        welcomeItem.target = self
        menu.addItem(welcomeItem)

        let privacyItem = NSMenuItem(
            title: "Privacy & Trust Info",
            action: #selector(openPrivacyAction),
            keyEquivalent: ""
        )
        privacyItem.target = self
        menu.addItem(privacyItem)

        let updateItem = NSMenuItem(
            title: "Check for Updates…",
            action: #selector(checkUpdatesAction),
            keyEquivalent: ""
        )
        updateItem.target = self
        menu.addItem(updateItem)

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

    private func observeState() {
        monitor.$isPaused
            .receive(on: RunLoop.main)
            .sink { [weak self] paused in
                guard let self else { return }
                self.updateIcon(
                    isPaused: paused,
                    stackActive: self.stackManager.isStackModeActive,
                    stackCount: self.stackManager.queue.count
                )
                self.pauseMenuItem?.title = paused ? "Resume Monitoring" : "Pause Monitoring"
            }
            .store(in: &cancellables)

        Publishers.CombineLatest(stackManager.$isStackModeActive, stackManager.$queue)
            .receive(on: RunLoop.main)
            .sink { [weak self] active, queue in
                guard let self else { return }
                self.updateIcon(isPaused: self.monitor.isPaused, stackActive: active, stackCount: queue.count)
                self.stackMenuItem?.state = active ? .on : .off
                self.stackMenuItem?.title = active
                    ? "Stop Paste Stack (\(queue.count) queued)"
                    : "Start Paste Stack Mode"
            }
            .store(in: &cancellables)
    }

    private func updateIcon(isPaused: Bool, stackActive: Bool, stackCount: Int) {
        guard let button = statusItem.button else { return }
        let symbolName: String
        if isPaused {
            symbolName = "pause.circle"
        } else if stackActive {
            symbolName = "square.stack.3d.up.fill"
        } else {
            symbolName = "doc.on.clipboard"
        }

        let image = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: isPaused ? "MonoPaste (Paused)" : "MonoPaste"
        )
        image?.isTemplate = true
        button.image = image

        if isPaused {
            button.title = ""
            button.toolTip = "MonoPaste — Monitoring Paused"
        } else if stackActive {
            button.title = stackCount > 0 ? " \(stackCount)" : ""
            button.toolTip = "MonoPaste — Paste Stack Active (\(stackCount) queued)"
        } else {
            button.title = ""
            button.toolTip = "MonoPaste — Option+V"
        }
    }

    @objc private func openHUDAction() {
        hudController.toggle()
    }

    @objc private func toggleStackModeAction() {
        stackManager.toggleStackMode()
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

    @objc private func openWelcomeGuideAction() {
        onboardingController.show()
    }

    @objc private func openPrivacyAction() {
        settingsController.show(tab: .privacy)
    }

    @objc private func checkUpdatesAction() {
        UpdateChecker.shared.checkForUpdates(userInitiated: true)
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }
}
