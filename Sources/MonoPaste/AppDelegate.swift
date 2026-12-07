import AppKit

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var hudController: HUDPanelController?
    private var settingsController: SettingsWindowController?
    private var onboardingController: OnboardingWindowController?
    private var menuBarController: MenuBarController?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let hud = HUDPanelController()
        let settings = SettingsWindowController()
        let onboarding = OnboardingWindowController()
        let menuBar = MenuBarController(
            monitor: .shared,
            storage: .shared,
            stackManager: .shared,
            hudController: hud,
            settingsController: settings,
            onboardingController: onboarding
        )

        self.hudController = hud
        self.settingsController = settings
        self.onboardingController = onboarding
        self.menuBarController = menuBar

        PasteStackManager.shared.onStackModeChanged = { active in
            HotkeyManager.shared.setStackPasteControlVEnabled(active)
        }

        HotkeyManager.shared.onHotKeyPressed = { [weak hud] in
            if PasteStackManager.shared.isStackModeActive && !PasteStackManager.shared.queue.isEmpty {
                PasteStackManager.shared.pasteNext(
                    injector: .shared,
                    monitor: .shared,
                    dismissHUD: { hud?.hide() }
                )
            } else {
                hud?.toggle()
            }
        }

        HotkeyManager.shared.onStackTogglePressed = {
            PasteStackManager.shared.toggleStackMode()
        }

        HotkeyManager.shared.onStackPastePressed = { [weak hud] in
            PasteStackManager.shared.pasteNext(
                injector: .shared,
                monitor: .shared,
                dismissHUD: { hud?.hide() }
            )
        }

        HotkeyManager.shared.registerOptionV()
        ClipboardMonitor.shared.start()

        if !AppSettings.shared.hasCompletedOnboarding {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                onboarding.show()
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            UpdateChecker.shared.performWeeklyCheckIfNeeded()
        }
    }

    public func applicationWillTerminate(_ notification: Notification) {
        ClipboardMonitor.shared.stop()
        HotkeyManager.shared.unregister()
    }
}
