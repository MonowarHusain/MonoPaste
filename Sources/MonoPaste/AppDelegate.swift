import AppKit

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var hudController: HUDPanelController?
    private var settingsController: SettingsWindowController?
    private var menuBarController: MenuBarController?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let hud = HUDPanelController()
        let settings = SettingsWindowController()
        let menuBar = MenuBarController(
            monitor: .shared,
            storage: .shared,
            hudController: hud,
            settingsController: settings
        )

        self.hudController = hud
        self.settingsController = settings
        self.menuBarController = menuBar

        HotkeyManager.shared.onHotKeyPressed = { [weak hud] in
            hud?.toggle()
        }
        HotkeyManager.shared.registerOptionV()

        ClipboardMonitor.shared.start()
    }

    public func applicationWillTerminate(_ notification: Notification) {
        ClipboardMonitor.shared.stop()
        HotkeyManager.shared.unregister()
    }
}
