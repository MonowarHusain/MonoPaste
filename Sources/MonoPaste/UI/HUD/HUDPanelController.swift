import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Non-activating borderless `NSPanel` capable of receiving key input without stealing
/// application activation from the user's current foreground app.
public final class FloatingHUDPanel: NSPanel {
    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { false }
}

/// Manages the lifecycle, native `NSVisualEffectView` vibrancy, smart cursor-aware
/// screen positioning, outside-click dismissal, and keyboard navigation of the HUD.
@MainActor
public final class HUDPanelController: NSObject {
    public static let panelSize = NSSize(width: 780, height: 500)

    public let viewModel: HUDViewModel

    private var panel: FloatingHUDPanel?
    private var vibrancyView: NSVisualEffectView?
    private var hostingController: NSHostingController<AnyView>?
    private var globalMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var previousApplication: NSRunningApplication?
    private var rootViewFactory: (HUDViewModel) -> AnyView

    public init(
        viewModel: HUDViewModel? = nil,
        rootViewFactory: ((HUDViewModel) -> AnyView)? = nil
    ) {
        let resolvedVM = viewModel ?? HUDViewModel()
        self.viewModel = resolvedVM
        self.rootViewFactory = rootViewFactory ?? { vm in
            AnyView(HUDView(viewModel: vm))
        }
        super.init()
        self.viewModel.onDismissRequested = { [weak self] in
            self?.hide()
        }
    }

    public var isVisible: Bool {
        panel?.isVisible ?? false
    }

    public func setRootViewFactory(_ factory: @escaping (HUDViewModel) -> AnyView) {
        self.rootViewFactory = factory
        if let hostingController {
            hostingController.rootView = factory(viewModel)
        }
    }

    public func toggle() {
        if isVisible {
            hide()
        } else {
            show()
        }
    }

    public func show() {
        let frontmost = NSWorkspace.shared.frontmostApplication
        if frontmost?.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousApplication = frontmost
        }

        let panel = ensurePanel()
        viewModel.prepareForDisplay()

        let frame = computeSmartFrame(size: Self.panelSize, near: NSEvent.mouseLocation)
        panel.setFrame(frame, display: true)
        panel.alphaValue = 1.0
        panel.makeKeyAndOrderFront(nil)

        installMonitors()
    }

    public func hide() {
        removeMonitors()
        viewModel.isQuickLookPresented = false
        viewModel.isQuickActionsPresented = false
        panel?.orderOut(nil)

        if let prev = previousApplication,
           prev.bundleIdentifier != Bundle.main.bundleIdentifier,
           NSApp.isActive {
            prev.activate(options: [])
        }
    }

    // MARK: - Panel Creation & Native Vibrancy

    private func ensurePanel() -> FloatingHUDPanel {
        if let existing = panel {
            return existing
        }

        let created = FloatingHUDPanel(
            contentRect: NSRect(origin: .zero, size: Self.panelSize),
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        created.level = .floating
        created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        created.isOpaque = false
        created.backgroundColor = .clear
        created.hasShadow = true
        created.hidesOnDeactivate = false
        created.isFloatingPanel = true
        created.becomesKeyOnlyIfNeeded = false
        created.isMovableByWindowBackground = false
        created.animationBehavior = .utilityWindow

        let effectView = NSVisualEffectView(frame: NSRect(origin: .zero, size: Self.panelSize))
        effectView.autoresizingMask = [.width, .height]
        effectView.material = .hudWindow
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 16
        effectView.layer?.cornerCurve = .continuous
        effectView.layer?.masksToBounds = true

        let hosting = NSHostingController(rootView: rootViewFactory(viewModel))
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        hosting.view.wantsLayer = true
        hosting.view.layer?.backgroundColor = NSColor.clear.cgColor

        effectView.addSubview(hosting.view)
        NSLayoutConstraint.activate([
            hosting.view.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            hosting.view.topAnchor.constraint(equalTo: effectView.topAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: effectView.bottomAnchor)
        ])

        created.contentView = effectView

        self.vibrancyView = effectView
        self.hostingController = hosting
        self.panel = created
        return created
    }

    /// Positions the HUD near the mouse cursor while clamping cleanly inside the active screen's visible frame.
    public func computeSmartFrame(size: NSSize, near mouseLocation: NSPoint) -> NSRect {
        let targetScreen = NSScreen.screens.first { NSMouseInRect(mouseLocation, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let screen = targetScreen else {
            return NSRect(origin: NSPoint(x: 200, y: 200), size: size)
        }

        let visible = screen.visibleFrame
        let margin: CGFloat = 16

        var originX = mouseLocation.x - (size.width * 0.5)
        var originY = mouseLocation.y - size.height + 36

        let minX = visible.minX + margin
        let maxX = max(minX, visible.maxX - size.width - margin)
        let minY = visible.minY + margin
        let maxY = max(minY, visible.maxY - size.height - margin)

        originX = min(max(originX, minX), maxX)
        originY = min(max(originY, minY), maxY)

        return NSRect(origin: NSPoint(x: round(originX), y: round(originY)), size: size)
    }

    // MARK: - Event Monitors

    private func installMonitors() {
        removeMonitors()

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isVisible else { return }
                self.hide()
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible else { return event }
            return self.handleLocalKeyDown(event) ? nil : event
        }
    }

    private func removeMonitors() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }

    private var isSearchFieldFocused: Bool {
        panel?.firstResponder is NSTextView
    }

    private func handleLocalKeyDown(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let keyCode = Int(event.keyCode)

        // Escape closes Quick Actions / Quick Look first before dismissing HUD
        if keyCode == kVK_Escape {
            if viewModel.isQuickActionsPresented {
                viewModel.isQuickActionsPresented = false
                return true
            }
            if viewModel.isQuickLookPresented {
                viewModel.isQuickLookPresented = false
                return true
            }
            hide()
            return true
        }

        // Spacebar Quick Look when search field is unfocused (or when Quick Look is already open)
        if keyCode == kVK_Space && flags.isEmpty {
            if viewModel.isQuickLookPresented || !isSearchFieldFocused {
                if viewModel.selectedClip != nil {
                    viewModel.isQuickLookPresented.toggle()
                    return true
                }
            }
        }

        // Up / Down arrows
        if keyCode == kVK_DownArrow {
            viewModel.moveSelection(delta: 1)
            return true
        }
        if keyCode == kVK_UpArrow {
            viewModel.moveSelection(delta: -1)
            return true
        }

        // Enter / Return (Cmd+Enter -> plain text paste)
        if keyCode == kVK_Return || keyCode == kVK_ANSI_KeypadEnter {
            viewModel.pasteSelected(plainTextOnly: flags.contains(.command))
            return true
        }

        // Tab -> cycle filter tabs
        if keyCode == kVK_Tab {
            viewModel.cycleFilter(forward: !flags.contains(.shift))
            return true
        }

        // Command shortcuts
        if flags.contains(.command) {
            if keyCode == kVK_Delete {
                viewModel.deleteSelected()
                return true
            }

            if let chars = event.charactersIgnoringModifiers?.lowercased() {
                switch chars {
                case "k":
                    if viewModel.selectedClip != nil {
                        viewModel.isQuickActionsPresented.toggle()
                    }
                    return true
                case "p":
                    viewModel.togglePinSelected()
                    return true
                case "[":
                    viewModel.cyclePinBoard(forward: false)
                    return true
                case "]":
                    viewModel.cyclePinBoard(forward: true)
                    return true
                case "1", "2", "3", "4", "5", "6", "7":
                    if let num = Int(chars) {
                        viewModel.selectFilter(at: num - 1)
                    }
                    return true
                default:
                    break
                }
            }
        }

        return false
    }
}
